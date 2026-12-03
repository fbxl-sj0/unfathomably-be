# Unfathomably BE: production-log regression coverage
# File: log_audit_regression_test.exs
# Exercise provisioning pacing and mutation lock planning with isolated test
# records. This file never creates an account or publishes a post to a peer.

defmodule Pleroma.Workers.LogAuditRegressionTest do
  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  alias Pleroma.ATProto
  alias Pleroma.ATProto.Bridge
  alias Pleroma.ATProto.Link
  alias Pleroma.ATProto.Links
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Workers.ATProtoPublishWorker
  alias Pleroma.Workers.ATProtoSyncWorker

  test "database repack isolates its control transaction without killing application backends" do
    script =
      __DIR__
      |> Path.join("../../../build_scripts/unfathomably-database-repack.sh")
      |> Path.expand()
      |> File.read!()

    assert script =~ "PGAPPNAME=pg_repack"
    assert script =~ "PGOPTIONS='-c idle_in_transaction_session_timeout=0'"
    assert script =~ "--no-kill-backend"
  end

  test "permanent provisioning rejection keeps a durable daily retry" do
    clear_config([ATProto, :enabled], true)
    clear_config([ATProto, :auto_provision_local_accounts], true)
    user = insert(:user, actor_type: "Person", is_confirmed: true)

    with_mock Links, [:passthrough],
      provisioning_available?: fn -> true end,
      provision_local: fn _user ->
        {:error, {:http, 400, %{"message" => "unsupported email"}}}
      end do
      ExUnit.CaptureLog.capture_log(fn ->
        assert {:snooze, 86_400} =
                 ATProtoSyncWorker.perform(%Oban.Job{args: %{"provision_user_id" => user.id}})
      end)
    end
  end

  test "PDS email policy rejection is actionable without disclosing account data" do
    clear_config([ATProto, :enabled], true)
    clear_config([ATProto, :auto_provision_local_accounts], true)
    user = insert(:user, actor_type: "Person", is_confirmed: true)

    with_mock Links, [:passthrough],
      provisioning_available?: fn -> true end,
      provision_local: fn _user ->
        {:error,
         {:http, 400,
          %{
            "message" => "This email address is not supported, please use a different email.",
            "email" => user.email,
            "accessJwt" => "must-not-be-logged"
          }}}
      end do
      log =
        ExUnit.CaptureLog.capture_log(fn ->
          assert {:snooze, 86_400} =
                   ATProtoSyncWorker.perform(%Oban.Job{args: %{"provision_user_id" => user.id}})
        end)

      assert log =~ "email_not_supported"
      refute log =~ user.email
      refute log =~ "must-not-be-logged"
    end
  end

  test "a pending provisioning job does not consume the next scheduler batch" do
    clear_config([ATProto, :enabled], true)
    clear_config([ATProto, :auto_provision_local_accounts], true)
    clear_config([ATProto, :auto_provision_batch_size], 1)

    [first, second] =
      [insert(:user, actor_type: "Person"), insert(:user, actor_type: "Person")]
      |> Enum.sort_by(& &1.id)

    assert {:ok, _job} =
             ATProtoSyncWorker.new(%{"provision_user_id" => first.id}, schedule_in: 86_400)
             |> Oban.insert()

    with_mocks [
      {Links, [:passthrough], [provisioning_available?: fn -> true end]},
      {Bridge, [:passthrough], [followed_identities: fn -> [] end]}
    ] do
      assert :ok = ATProtoSyncWorker.perform(%Oban.Job{args: %{}})
    end

    assert_enqueued(worker: ATProtoSyncWorker, args: %{"provision_user_id" => second.id})
    assert length(all_enqueued(worker: ATProtoSyncWorker)) == 2
  end

  test "the scheduler repairs a public base post created before account linking" do
    clear_config([ATProto, :enabled], true)
    clear_config([ATProto, :auto_provision_local_accounts], false)
    user = insert(:user, actor_type: "Person")

    assert {:ok, activity} = CommonAPI.post(user, %{status: "Repair this Bluesky base post"})

    assert_enqueued(worker: ATProtoPublishWorker, args: %{"id" => to_string(activity.id)})

    Repo.delete_all(
      from(job in Oban.Job,
        where: job.worker == "Pleroma.Workers.ATProtoPublishWorker"
      )
    )

    refute_enqueued(worker: ATProtoPublishWorker, args: %{"id" => to_string(activity.id)})

    assert {:ok, %Link{}} =
             %Link{}
             |> Link.changeset(%{
               user_id: user.id,
               did: "did:plc:ewvi7nxzyoun6zhxrhs64oiz",
               handle: "repair.example.com",
               pds_url: "https://pds.example.com",
               access_token_ciphertext: "encrypted-access-token",
               refresh_token_ciphertext: "encrypted-refresh-token",
               session_updated_at: DateTime.utc_now(),
               managed: true,
               auth_method: "password"
             })
             |> Repo.insert()

    with_mock Bridge, [:passthrough], followed_identities: fn -> [] end do
      assert :ok = ATProtoSyncWorker.perform(%Oban.Job{args: %{}})
    end

    assert_enqueued(worker: ATProtoPublishWorker, args: %{"id" => to_string(activity.id)})
  end

  test "reply and quote mutations take a complete sorted lock set" do
    parent = "https://remote.example/objects/a"
    quoted = "https://remote.example/objects/b"
    child = "https://remote.example/objects/c"

    data = %{"id" => child, "inReplyTo" => parent, "quoteUrl" => quoted}

    assert Pipeline.mutation_lock_ids(%{"type" => "Create", "object" => child},
             object_data: data
           ) == [parent, quoted, child]

    object = insert(:note, data: data)

    assert Pipeline.mutation_lock_ids(%{"type" => "Delete", "object" => object.data["id"]}, []) ==
             [parent, quoted, child]
  end

  test "mutation locks deduplicate self references and ignore malformed relationships" do
    id = "https://remote.example/objects/single"
    data = %{"id" => id, "inReplyTo" => id, "quoteUrl" => ["invalid"]}
    assert Pipeline.mutation_lock_ids(%{"type" => "Create", "object" => data}, []) == [id]
  end
end

# end of log_audit_regression_test.exs
