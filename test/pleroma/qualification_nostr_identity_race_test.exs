# Project: Unfathomably private Nostr identity qualification
# File: qualification_nostr_identity_race_test.exs
# Purpose: Exercise competing native mirror allocations and actual job insertion.
# Responsibilities: SQL blocker evidence, authoritative winner and owned cleanup.
# Does not execute backfill jobs, contact relays or use production identities.

defmodule Pleroma.QualificationNostrIdentityRaceTest do
  use ExUnit.Case, async: false

  import Ecto.Query

  alias Pleroma.Nostr.Entity
  alias Pleroma.Nostr.Identity
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationRelationshipWriter, as: Writer
  alias Pleroma.Repo
  alias Pleroma.User

  @moduletag :ha_qualification

  test "concurrent discovery commits one mirror and one private backfill job" do
    Cluster.with_cluster(
      fn cluster ->
        pubkey = :crypto.hash(:sha256, cluster.schema) |> Base.encode16(case: :lower)
        request = %{type: :profile, pubkey: pubkey, relays: []}
        Cluster.own_nostr_jobs(cluster, pubkey)
        {:ok, writer} = Cluster.call(cluster, :b, Writer, :start_nostr, [request])
        backend = Cluster.call(cluster, :b, Writer, :await, [writer])

        assert {:ok, winner, [job_id]} =
                 Cluster.call(cluster, :b, Writer, :parked_result, [writer])

        Cluster.own_user(cluster, winner)
        task = Task.async(fn -> Cluster.call(cluster, :a, Identity, :resolve, [request]) end)

        try do
          assert waiting_for_writer?(backend)

          assert {:ok, {:ok, committed, [^job_id]}} =
                   Cluster.call(cluster, :b, Writer, :release, [writer])

          assert committed.id == winner.id
          assert {:ok, resolved} = Task.await(task, 8_000)
          assert resolved.id == winner.id
          assert Cluster.call(cluster, :a, Writer, :nostr_job_ids, [pubkey]) == [job_id]

          Cluster.committed(fn ->
            assert Repo.aggregate(from(entity in Entity, where: entity.pubkey == ^pubkey), :count) ==
                     1

            assert Repo.aggregate(from(user in User, where: user.ap_id == ^winner.ap_id), :count) ==
                     1

            assert Identity.get_profile(pubkey).user_id == winner.id
            assert Repo.get!(Oban.Job, job_id).attempt == 0
          end)
        after
          Task.shutdown(task, :brutal_kill)
          Cluster.call(cluster, :b, GenServer, :stop, [writer])
        end
      end,
      streamer: true,
      jobs: true
    )
  end

  defp waiting_for_writer?(backend, remaining \\ 300)
  defp waiting_for_writer?(_backend, 0), do: false

  defp waiting_for_writer?(backend, remaining) do
    %{rows: [[waiting]]} =
      Repo.query!(
        "SELECT EXISTS (SELECT 1 FROM pg_stat_activity WHERE datname = current_database() " <>
          "AND wait_event_type = 'Lock' AND $1::int = ANY(pg_blocking_pids(pid)))",
        [backend]
      )

    if waiting do
      true
    else
      Process.sleep(10)
      waiting_for_writer?(backend, remaining - 1)
    end
  end
end

# end of qualification_nostr_identity_race_test.exs
