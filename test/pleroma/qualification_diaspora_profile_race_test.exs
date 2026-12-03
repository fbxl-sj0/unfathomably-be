# Project: Unfathomably private diaspora profile qualification
# File: qualification_diaspora_profile_race_test.exs
# Purpose: Preserve profile fields changed while a refresh waits on SQL locks.
# Responsibilities: Native hCard/Profile updates, real blockers and owned users.
# Does not discover external pods, accept unsigned envelopes or publish posts.

defmodule Pleroma.QualificationDiasporaProfileRaceTest do
  use ExUnit.Case, async: false

  alias Pleroma.Diaspora.Identities
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationRelationshipWriter, as: Writer
  alias Pleroma.Repo
  alias Pleroma.User

  @moduletag :ha_qualification

  for operation <- [:hcard, :profile] do
    test "#{operation} refresh preserves concurrently committed profile fields" do
      Cluster.with_cluster(
        fn cluster ->
          profile = %{
            diaspora_id: "owner@diaspora.example",
            guid: "private-#{cluster.schema}-profile",
            pod_url: "https://diaspora.example",
            profile_url: "https://diaspora.example/u/owner",
            receive_url: "https://diaspora.example/receive/private",
            public_key: "Private profile fixture",
            name: "Before refresh",
            nickname: "owner",
            avatar_url: nil
          }

          assert {:ok, user} = Cluster.call(cluster, :a, Identities, :upsert, [profile])
          Cluster.own_user(cluster, user)
          entity = Cluster.call(cluster, :a, Identities, :get_by_guid, [profile.guid])

          {:ok, writer} =
            Cluster.call(cluster, :b, Writer, :start_diaspora_profile_marker, [user, entity])

          backend = Cluster.call(cluster, :b, Writer, :await, [writer])

          {function, params} =
            case unquote(operation) do
              :hcard ->
                {:upsert, %{profile | name: "After refresh"}}

              :profile ->
                {:apply_entity_profile,
                 %{
                   "author" => profile.diaspora_id,
                   "full_name" => "After refresh",
                   "public" => true
                 }}
            end

          task = Task.async(fn -> Cluster.call(cluster, :a, Identities, function, [params]) end)

          try do
            assert waiting_for_writer?(backend)
            assert {:ok, {:ok, _}} = Cluster.call(cluster, :b, Writer, :release, [writer])
            result = Task.await(task, 8_000)
            assert result == :ok or match?({:ok, %User{}}, result)
            updated = Cluster.call(cluster, :a, Repo, :get!, [User, user.id])
            assert updated.name == "After refresh"
            assert updated.actor_extensions["concurrent_fixture"] == "retained"
            updated_entity = Cluster.call(cluster, :a, Identities, :get_by_guid, [profile.guid])
            assert updated_entity.metadata["concurrent_fixture"] == "retained"
          after
            Task.shutdown(task, :brutal_kill)
            Cluster.call(cluster, :b, GenServer, :stop, [writer])
          end
        end,
        streamer: true
      )
    end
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

# end of qualification_diaspora_profile_race_test.exs
