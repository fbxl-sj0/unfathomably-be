# Unfathomably backend local-state maintenance tests
#
# File: local_state_cleanup_worker_test.exs
#
# Purpose:
#
#   Prove that local lifecycle repair is bounded and preserves active records.
#
# Responsibilities:
#
#   * verify OAuth credential retention boundaries
#   * verify safe abandoned-registration classification
#   * verify deduplicated backup deletion reconciliation
#
# This file intentionally does NOT test remote-object or media retention.

defmodule Pleroma.Workers.Cron.LocalStateCleanupWorkerTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.BookShelfEntry
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.User.Backup
  alias Pleroma.Web.OAuth.Authorization
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Workers.BackupWorker
  alias Pleroma.Workers.Cron.LocalStateCleanupWorker
  alias Pleroma.Workers.DeleteWorker

  require Pleroma.Constants

  setup do
    clear_config(LocalStateCleanupWorker,
      enabled: true,
      oauth_batch_size: 10,
      used_authorization_retention_hours: 24,
      unconfirmed_account_max_age_days: 30,
      unconfirmed_account_batch_size: 10,
      backup_batch_size: 10
    )

    clear_config([Backup, :purge_after_days], 30)
    :ok
  end

  test "removes expired OAuth records while retaining active and recently used credentials" do
    now = NaiveDateTime.utc_now()
    expired_token = insert(:oauth_token, valid_until: NaiveDateTime.add(now, -60))
    active_token = insert(:oauth_token, valid_until: NaiveDateTime.add(now, 60))

    expired_authorization =
      insert(:oauth_authorization, valid_until: NaiveDateTime.add(now, -60))

    old_used_authorization =
      insert(:oauth_authorization,
        used: true,
        valid_until: NaiveDateTime.add(now, 60),
        updated_at: NaiveDateTime.add(now, -25 * 3_600)
      )

    recent_used_authorization =
      insert(:oauth_authorization,
        used: true,
        valid_until: NaiveDateTime.add(now, 60),
        updated_at: NaiveDateTime.add(now, -60)
      )

    assert %{tokens: 1, authorizations: 2} =
             LocalStateCleanupWorker.prune_oauth_records(now)

    refute Repo.get(Token, expired_token.id)
    assert Repo.get(Token, active_token.id)
    refute Repo.get(Authorization, expired_authorization.id)
    refute Repo.get(Authorization, old_used_authorization.id)
    assert Repo.get(Authorization, recent_used_authorization.id)
  end

  test "retires only old unconfirmed registrations that are not awaiting approval" do
    now = NaiveDateTime.utc_now()
    old = NaiveDateTime.add(now, -31 * 86_400)

    abandoned = insert(:user, is_confirmed: false, inserted_at: old)
    recent = insert(:user, is_confirmed: false)
    approval_pending = insert(:user, is_confirmed: false, is_approved: false, inserted_at: old)
    confirmed = insert(:user, is_confirmed: true, inserted_at: old)

    assert LocalStateCleanupWorker.prune_unconfirmed_accounts(now) == 1

    assert_enqueued(
      worker: DeleteWorker,
      args: %{"op" => "delete_user", "user_id" => abandoned.id}
    )

    assert Repo.get(User, recent.id)
    assert Repo.get(User, approval_pending.id)
    assert Repo.get(User, confirmed.id)
  end

  test "restores one unique deletion job for an expired account backup" do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
    user = insert(:user)

    expired =
      %Backup{
        user_id: user.id,
        file_name: "expired.zip",
        content_type: "application/zip",
        state: :complete
      }
      |> Repo.insert!()
      |> Ecto.Changeset.change(inserted_at: NaiveDateTime.add(now, -31 * 86_400))
      |> Repo.update!()

    current =
      %Backup{
        user_id: user.id,
        file_name: "current.zip",
        content_type: "application/zip",
        state: :complete
      }
      |> Repo.insert!()

    assert LocalStateCleanupWorker.reconcile_expired_backups(now) == 1
    assert LocalStateCleanupWorker.reconcile_expired_backups(now) == 1

    jobs =
      all_enqueued(worker: BackupWorker, args: %{"op" => "delete", "backup_id" => expired.id})

    assert length(jobs) == 1
    refute_enqueued(worker: BackupWorker, args: %{"op" => "delete", "backup_id" => current.id})
  end

  test "registration cleanup never deletes native actors" do
    clear_config([LocalStateCleanupWorker, :unconfirmed_account_batch_size], 50)
    old = NaiveDateTime.add(NaiveDateTime.utc_now(), -40 * 86_400)

    users =
      for type <- Pleroma.Constants.actor_types(), type != "Person" do
        insert(:user, actor_type: type, is_confirmed: false, inserted_at: old)
      end

    assert LocalStateCleanupWorker.prune_unconfirmed_accounts() == 0
    assert Enum.all?(users, &Repo.get!(User, &1.id).is_active)
    refute_enqueued(worker: DeleteWorker)
  end

  test "registration cleanup preserves an account with a quiet library" do
    old = NaiveDateTime.add(NaiveDateTime.utc_now(), -40 * 86_400)
    user = insert(:user, is_confirmed: false, inserted_at: old)

    Repo.insert!(%BookShelfEntry{
      user_id: user.id,
      book_uri: "https://books.example/book/quiet",
      shelf: "read"
    })

    assert LocalStateCleanupWorker.prune_unconfirmed_accounts() == 0
    assert Repo.get!(User, user.id).is_active
    refute_enqueued(worker: DeleteWorker)
  end

  test "registration cleanup preserves owned native resources without activities" do
    old = NaiveDateTime.add(NaiveDateTime.utc_now(), -40 * 86_400)

    for field <- ["actor", "attributedTo", "owner"] do
      user = insert(:user, is_confirmed: false, inserted_at: old)
      ownership = if field == "attributedTo", do: [user.ap_id], else: user.ap_id

      insert(:note,
        user: user,
        data: %{
          "type" => "EconomicResource",
          "actor" => nil,
          "attributedTo" => nil,
          "owner" => nil,
          field => ownership
        }
      )
    end

    assert LocalStateCleanupWorker.prune_unconfirmed_accounts() == 0
    refute_enqueued(worker: DeleteWorker)
  end

  test "unchanged accounts advance the rotating counter batch without posting" do
    clear_config([LocalStateCleanupWorker, :account_counter_batch_size], 1)
    old = NaiveDateTime.add(NaiveDateTime.utc_now(), -86_400)
    users = for _ <- 1..3, do: insert(:user, updated_at: old)

    for _ <- users do
      assert LocalStateCleanupWorker.reconcile_local_account_counters() == 1
    end

    assert Enum.all?(users, fn user ->
             NaiveDateTime.compare(Repo.get!(User, user.id).updated_at, old) == :gt
           end)

    assert Repo.aggregate(Pleroma.Activity, :count) == 0
  end
end

# end of local_state_cleanup_worker_test.exs
