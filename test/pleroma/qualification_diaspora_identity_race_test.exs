# Project: Unfathomably protocol mapping qualification
# File: qualification_diaspora_identity_race_test.exs
# Purpose: Resolve concurrent diaspora allocation to one owned mapping.
# Responsibilities: Exact fixture registration, actual SQL waits and winner identity.
# Does not discover live pods or exercise signed envelope authentication.

defmodule Pleroma.QualificationDiasporaIdentityRaceTest do
  use ExUnit.Case, async: false

  import Ecto.Query

  alias Pleroma.Diaspora.Entity
  alias Pleroma.Diaspora.Identities
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationRelationshipWriter, as: Writer
  alias Pleroma.Repo
  alias Pleroma.User

  @moduletag :ha_qualification

  test "a competing allocator returns the committed winner without orphan users" do
    # Identity allocation builds its local actor URI through the real endpoint.
    # This profile starts Phoenix state with the HTTP listener disabled.
    Cluster.with_cluster(
      fn cluster ->
        profile = %{
          diaspora_id: "#{cluster.schema}@diaspora.example",
          guid: "private-#{cluster.schema}-identity",
          pod_url: "https://diaspora.example",
          profile_url: "https://diaspora.example/u/private",
          receive_url: "https://diaspora.example/receive/private",
          public_key: "Private concurrent mapping fixture",
          name: "Private fixture",
          nickname: "private",
          avatar_url: nil
        }

        {:ok, writer} = Cluster.call(cluster, :b, Writer, :start_diaspora, [profile])
        backend = Cluster.call(cluster, :b, Writer, :await, [writer])
        assert {:ok, winner} = Cluster.call(cluster, :b, Writer, :parked_result, [writer])
        Cluster.own_user(cluster, winner)
        task = Task.async(fn -> Cluster.call(cluster, :a, Identities, :upsert, [profile]) end)

        try do
          assert waiting_for_writer?(backend)
          assert {:ok, {:ok, committed}} = Cluster.call(cluster, :b, Writer, :release, [writer])
          assert committed.id == winner.id
          assert {:ok, resolved} = Task.await(task, 8_000)
          assert resolved.id == winner.id

          Cluster.committed(fn ->
            assert Repo.aggregate(
                     from(entity in Entity, where: entity.guid == ^profile.guid),
                     :count
                   ) == 1

            assert Repo.aggregate(from(user in User, where: user.ap_id == ^winner.ap_id), :count) ==
                     1

            assert Identities.get_by_guid(profile.guid).user_id == winner.id
          end)
        after
          Task.shutdown(task, :brutal_kill)
          Cluster.call(cluster, :b, GenServer, :stop, [writer])
        end
      end,
      streamer: true
    )
  end

  defp waiting_for_writer?(backend, retries \\ 300)
  defp waiting_for_writer?(_backend, 0), do: false

  defp waiting_for_writer?(backend, retries) do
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
      waiting_for_writer?(backend, retries - 1)
    end
  end
end

# end of qualification_diaspora_identity_race_test.exs
