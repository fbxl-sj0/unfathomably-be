# Unfathomably remote-profile retention tests
# File: remote_actor_retention_test.exs
# Purpose: Exercise real SQL retention and late-arrival cleanup protection.
# Uses isolated fixtures, not production actors or federation writes.

defmodule Pleroma.Workers.Cron.RemoteActorRetentionTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Workers.Cron.RemoteActorRetention
  alias Pleroma.Workers.Cron.RemotePostCleanupWorker

  setup do
    clear_config([RemotePostCleanupWorker, :enabled], true)
    clear_config([RemotePostCleanupWorker, :query_timeout_ms], 60_000)
    clear_config([RemotePostCleanupWorker, :max_scan_pages], 1)
    clear_config([RemotePostCleanupWorker, :orphan_activity_cleanup_enabled], false)
    clear_config([RemotePostCleanupWorker, :remote_cache_continuation_enabled], false)
    clear_config([RemotePostCleanupWorker, :tombstone_cleanup_enabled], false)
    clear_config([RemotePostCleanupWorker, :remote_actor_cleanup_enabled], true)
    clear_config([RemotePostCleanupWorker, :remote_actor_max_age_days], 730)
    :ok
  end

  @tag :retained_actor_baseline
  test "a stored remote post preserves its author's profile even without local follows" do
    user = stale_user()
    note = insert(:note, user: user)
    insert(:note_activity, user: user, note: note, local: false)
    assert {:ok, 0} = RemotePostCleanupWorker.perform(%Oban.Job{})
    retained = Repo.get!(User, user.id)
    refute retained.invisible
    assert retained.avatar == user.avatar
  end

  for field <- ~w(actor attributedTo owner audience),
      shape <- [:scalar, :array, :map, :map_array] do
    test "preserves #{field} #{shape} resource authority without a Create envelope" do
      user = stale_user("Group")
      resource(user, unquote(field), unquote(shape))
      assert RemoteActorRetention.referenced?(user)
      assert {:ok, 0} = RemotePostCleanupWorker.perform(%Oban.Job{})
      retained = Repo.get!(User, user.id)
      refute retained.invisible
      assert retained.avatar == user.avatar
    end
  end

  test "empty remote profiles still become cleanup candidates" do
    user = stale_user()
    refute RemoteActorRetention.referenced?(user)
    assert {:ok, 0} = RemotePostCleanupWorker.perform(%Oban.Job{})
    retained = Repo.get!(User, user.id)
    assert retained.invisible
    assert retained.avatar == %{}
  end

  test "only Tombstones do not preserve an otherwise empty actor" do
    user = stale_user()
    resource(user, "actor", :scalar, "Tombstone")
    refute RemoteActorRetention.referenced?(user)
  end

  test "ordinary remote addressing is not resource ownership" do
    user = stale_user()
    resource(user, "to", :array)
    refute RemoteActorRetention.referenced?(user)
  end

  test "local or malformed actor inputs fail closed" do
    assert RemoteActorRetention.referenced?(insert(:user))
    assert RemoteActorRetention.referenced?(%User{local: false, ap_id: nil})
  end

  test "a resource arriving after selection is rechecked before stripping the profile" do
    user = stale_user("Group")
    owner = self()

    query = fn sql, params, options ->
      result = :meck.passthrough([sql, params, options])

      if String.contains?(sql, "SELECT remote_user.id") do
        resource(user, "audience", :scalar)
        send(owner, :late_resource_inserted)
      end

      result
    end

    with_mock Repo, [:passthrough], query: query do
      assert {:ok, 0} = RemotePostCleanupWorker.perform(%Oban.Job{})
    end

    assert_received :late_resource_inserted
    retained = Repo.get!(User, user.id)
    refute retained.invisible
    assert retained.avatar == user.avatar
  end

  test "a refresh after selection preserves the current profile presentation" do
    user = stale_user()
    avatar = %{"url" => [%{"href" => "https://media.example/refreshed.png"}]}

    after_selection(fn ->
      User
      |> where([actor], actor.id == ^user.id)
      |> Repo.update_all(set: [last_refreshed_at: NaiveDateTime.utc_now(), avatar: avatar])
    end)

    retained = Repo.get!(User, user.id)
    refute retained.invisible
    assert retained.avatar == avatar
  end

  test "an accepted local follow after selection protects an otherwise stale profile" do
    user = stale_user()
    follower = insert(:user)

    after_selection(fn ->
      assert {:ok, _, _} = FollowingRelationship.follow(follower, user)

      # Isolate the follow predicate from any counter-update freshness effect.
      User
      |> where([actor], actor.id == ^user.id)
      |> Repo.update_all(
        set: [updated_at: user.updated_at, last_refreshed_at: user.last_refreshed_at]
      )
    end)

    retained = Repo.get!(User, user.id)
    refute retained.invisible
    assert retained.avatar == user.avatar
  end

  test "an actor made local after selection is never stripped as a remote cache" do
    user = stale_user()

    after_selection(fn ->
      User |> where([actor], actor.id == ^user.id) |> Repo.update_all(set: [local: true])
    end)

    retained = Repo.get!(User, user.id)
    assert retained.local
    refute retained.invisible
    assert retained.avatar == user.avatar
  end

  defp after_selection(operation) do
    query = fn sql, params, options ->
      result = :meck.passthrough([sql, params, options])

      if String.contains?(sql, "SELECT remote_user.id") and List.last(params) == nil do
        operation.()
      end

      result
    end

    with_mock Repo, [:passthrough], query: query do
      assert {:ok, 0} = RemotePostCleanupWorker.perform(%Oban.Job{})
    end
  end

  defp stale_user(type \\ "Person") do
    user =
      insert(:user,
        local: false,
        actor_type: type,
        invisible: false,
        avatar: %{"url" => [%{"href" => "https://media.example/profile.png"}]}
      )

    old =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.add(-800 * 86_400)
      |> NaiveDateTime.truncate(:second)

    User
    |> where([actor], actor.id == ^user.id)
    |> Repo.update_all(set: [updated_at: old, last_refreshed_at: old, last_status_at: nil])

    Repo.get!(User, user.id)
  end

  defp resource(user, field, shape, type \\ "Book") do
    authority =
      case shape do
        :scalar -> user.ap_id
        :array -> [user.ap_id]
        :map -> %{"id" => user.ap_id}
        :map_array -> [%{"id" => user.ap_id}]
      end

    insert(:note,
      data: %{
        "id" => "https://resources.example/#{System.unique_integer([:positive])}",
        "type" => type,
        "content" => "retained resource",
        field => authority
      }
    )
  end
end

# end of remote_actor_retention_test.exs
