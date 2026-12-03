# Unfathomably BE - user_refresh_exhaustion_test.exs
# Purpose: Verify that automatic actor refresh failures survive Oban pruning.
# Responsibilities: Exercise the real scheduler, worker, and persisted deadlines.
# Network responses are stubbed. This suite does not contact federation peers.

defmodule Pleroma.Workers.UserRefreshExhaustionTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Mock
  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Workers.UserRefreshWorker

  setup do
    clear_config([:instance, :federating], true)
    :ok
  end

  test "a stale actor does not enqueue a new recovery cycle after a terminal timeout" do
    actor = actor()

    with_mock User, [:passthrough],
      fetch_by_ap_id: fn _ -> {:error, :recv_response_timeout} end do
      assert UserRefreshWorker.perform(job(actor, 1)) == {:error, :recv_response_timeout}
      assert Repo.reload!(actor).last_actor_refresh_failure_at == nil

      assert UserRefreshWorker.perform(job(actor, 6)) == {:error, :recv_response_timeout}
      assert %NaiveDateTime{} = Repo.reload!(actor).last_actor_refresh_failure_at

      # The failure is attached to the actor, so it does not depend on a
      # retained Oban row when the next profile read tries to queue work.
      assert {:ok, %User{id: id}} = User.get_or_fetch_by_ap_id(actor.ap_id)
      assert id == actor.id
      refute_enqueued(worker: UserRefreshWorker, args: refresh_args(actor))

      assert UserRefreshWorker.perform(job(actor, 1)) == {:cancel, :actor_refresh_deferred}
      assert :meck.num_calls(User, :fetch_by_ap_id, [actor.ap_id]) == 2
      assert Repo.reload!(actor).last_refreshed_at == nil
    end
  end

  for status <- [502, 503] do
    @tag upstream_status: status
    test "exhausted HTTP #{status} retries defer background refresh", %{upstream_status: status} do
      actor = actor()
      reason = {:http, status}

      with_mock User, [:passthrough], fetch_by_ap_id: fn _ -> {:error, reason} end do
        assert UserRefreshWorker.perform(job(actor, 1)) == {:error, reason}
        assert Repo.reload!(actor).last_actor_refresh_failure_at == nil

        assert UserRefreshWorker.perform(job(actor, 6)) == {:error, reason}
        assert %NaiveDateTime{} = Repo.reload!(actor).last_actor_refresh_failure_at

        assert {:ok, %User{}} = User.get_or_fetch_by_ap_id(actor.ap_id)
        refute_enqueued(worker: UserRefreshWorker, args: refresh_args(actor))

        assert UserRefreshWorker.perform(job(actor, 1)) == {:cancel, :actor_refresh_deferred}
        assert :meck.num_calls(User, :fetch_by_ap_id, [actor.ap_id]) == 2
      end
    end
  end

  test "HTTP 429 leaves the actor cooldown timestamp alone" do
    actor = actor()
    reason = {:http, 429}

    with_mock User, [:passthrough], fetch_by_ap_id: fn _ -> {:error, reason} end do
      assert UserRefreshWorker.perform(job(actor, 6)) == {:error, reason}
      assert Repo.reload!(actor).last_actor_refresh_failure_at == nil
    end
  end

  test "a stale actor can enqueue again after the cooldown" do
    actor =
      actor()
      |> set_refresh_times(
        last_actor_refresh_failure_at: NaiveDateTime.add(NaiveDateTime.utc_now(), -7 * 60 * 60)
      )

    assert {:ok, %User{}} = User.get_or_fetch_by_ap_id(actor.ap_id)
    assert_enqueued(worker: UserRefreshWorker, args: refresh_args(actor))
  end

  test "a direct actor fetch can succeed during a background cooldown" do
    actor =
      actor()
      |> set_refresh_times(
        last_actor_refresh_failure_at: NaiveDateTime.add(NaiveDateTime.utc_now(), -60, :second)
      )

    assert User.automatic_actor_refresh_deferred?(actor)

    with_mock ActivityPub, [:passthrough],
      make_user_from_ap_id: fn _ ->
        {:ok, set_refresh_times(actor, last_refreshed_at: NaiveDateTime.utc_now())}
      end do
      assert {:ok, %User{last_refreshed_at: %NaiveDateTime{}}} = User.fetch_by_ap_id(actor.ap_id)
      refute User.automatic_actor_refresh_deferred?(Repo.reload!(actor))
    end
  end

  test "an old terminal worker cannot defer an actor refreshed after the job was queued" do
    actor =
      actor()
      |> set_refresh_times(
        last_refreshed_at: NaiveDateTime.add(NaiveDateTime.utc_now(), -30, :second)
      )

    with_mock User, [:passthrough], fetch_by_ap_id: fn _ -> {:error, :timeout} end do
      assert UserRefreshWorker.perform(job(actor, 6)) == {:error, :timeout}
      assert Repo.reload!(actor).last_actor_refresh_failure_at == nil
    end
  end

  test "a cancelled certificate refusal defers a stale actor after Oban pruning" do
    actor = actor()
    reason = {:tls_alert, {:bad_certificate, "peer presented a different hostname"}}

    with_mock User, [:passthrough], fetch_by_ap_id: fn _ -> {:error, reason} end do
      assert UserRefreshWorker.perform(job(actor, 1)) == {:cancel, reason}
      assert %NaiveDateTime{} = Repo.reload!(actor).last_actor_refresh_failure_at

      # No job row remains to enforce queue uniqueness when a stale profile
      # is read again. Only the actor's timestamp can defer the refresh.
      assert {:ok, %User{id: id}} = User.get_or_fetch_by_ap_id(actor.ap_id)
      assert id == actor.id
      refute_enqueued(worker: UserRefreshWorker, args: refresh_args(actor))
      assert UserRefreshWorker.perform(job(actor, 1)) == {:cancel, :actor_refresh_deferred}
      assert :meck.num_calls(User, :fetch_by_ap_id, [actor.ap_id]) == 1
      assert Repo.reload!(actor).last_refreshed_at == nil
    end
  end

  test "a mismatched remote actor identity cancels the first automatic refresh" do
    actor = actor()
    reason = :object_identifier_mismatch

    with_mock User, [:passthrough], fetch_by_ap_id: fn _ -> {:error, reason} end do
      assert UserRefreshWorker.perform(job(actor, 1)) == {:cancel, reason}
      assert %NaiveDateTime{} = Repo.reload!(actor).last_actor_refresh_failure_at

      assert {:ok, %User{id: id}} = User.get_or_fetch_by_ap_id(actor.ap_id)
      assert id == actor.id
      refute_enqueued(worker: UserRefreshWorker, args: refresh_args(actor))

      assert UserRefreshWorker.perform(job(actor, 1)) == {:cancel, :actor_refresh_deferred}
      assert :meck.num_calls(User, :fetch_by_ap_id, [actor.ap_id]) == 1
      assert Repo.reload!(actor).last_refreshed_at == nil
    end
  end

  test "other terminal refresh failures leave the cooldown timestamp alone" do
    actor = actor()

    for reason <- [
          :private_network_address,
          :actor_id_conflict,
          {:http, 404},
          {:tls_alert, {:handshake_failure, "peer ended the handshake"}}
        ] do
      with_mock User, [:passthrough], fetch_by_ap_id: fn _ -> {:error, reason} end do
        assert UserRefreshWorker.perform(job(actor, 1)) == {:cancel, reason}
        assert Repo.reload!(actor).last_actor_refresh_failure_at == nil
      end
    end
  end

  defp actor do
    insert(:user,
      local: false,
      ap_id: "https://remote.example/users/exhausted",
      last_refreshed_at: nil
    )
  end

  defp refresh_args(actor), do: %{"op" => "refresh", "ap_id" => actor.ap_id}

  defp job(actor, attempt) do
    %Oban.Job{
      args: refresh_args(actor),
      attempt: attempt,
      max_attempts: 6,
      inserted_at: DateTime.add(DateTime.utc_now(), -60, :second)
    }
  end

  defp set_refresh_times(actor, values) do
    actor
    |> Ecto.Changeset.change(values)
    |> Repo.update!()
  end
end

# end of user_refresh_exhaustion_test.exs
