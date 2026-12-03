# Project: Unfathomably connected-node event qualification
# File: qualification_event_test.exs
# Purpose: Exercise warmed event/object projections across independent BEAM VMs.
# Responsibilities: Commit, rollback, removal, restart and exact fixture cleanup.
# Does not replace API tests or prove disconnected-node/durable-outbox recovery.

defmodule Pleroma.QualificationEventTest do
  use ExUnit.Case, async: false

  alias Pleroma.CacheReplication
  alias Pleroma.Object
  alias Pleroma.QualificationCallGate, as: Gate
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationEvents, as: Workflow

  @moduletag :ha_qualification

  test "the HA parent uses a real cache provider and background-readable SQL pool" do
    assert Pleroma.Repo.config()[:pool] == DBConnection.ConnectionPool
    assert Pleroma.Config.get([:cachex, :provider]) == Pleroma.CachexProxy

    assert Pleroma.Config.get([:pipeline, :object_validator]) ==
             Pleroma.Web.ActivityPub.ObjectValidator

    assert Pleroma.Config.get([:pipeline, :side_effects]) ==
             Pleroma.Web.ActivityPub.SideEffects

    assert Pleroma.Config.TransferTask.start_link(false) == :ignore

    assert [[1]] ==
             Task.async(fn -> Pleroma.Repo.query!("SELECT 1", []).rows end)
             |> Task.await(5_000)
  end

  test "native event fixtures are committed and exception cleanup owns exact IDs" do
    owner = self()

    assert_raise RuntimeError, "event fixture cleanup", fn ->
      Cluster.with_cluster(fn cluster ->
        %{source: user} = Cluster.users(cluster, [:source])
        event = Workflow.create(cluster, user)
        assert Enum.any?(event.activities, &(&1.data["type"] == "Join"))
        send(owner, {:event_ids, Enum.map(event.activities, & &1.id), event.object.id})
        assert Cluster.call(cluster, :b, Object, :get_by_ap_id, [event.object.data["id"]])
        raise "event fixture cleanup"
      end)
    end

    assert_receive {:event_ids, activity_ids, object_id}

    Cluster.committed(fn ->
      Enum.each(activity_ids, fn id -> assert Pleroma.Activity.get_by_id(id) == nil end)
      assert Pleroma.Repo.get(Object, object_id) == nil
    end)
  end

  test "committed replacement retires the remote object and calendar projection" do
    with_event(fn cluster, event ->
      assert projection(cluster, event).calendar =~ "LOCATION:Original venue"
      {:ok, _} = Cluster.call(cluster, :a, Workflow, :replace_place, [event.object, "New venue"])
      current = projection(cluster, event)
      assert current.object.data["location"]["name"] == "New venue"
      assert current.calendar =~ "LOCATION:New venue"
      assert current.json =~ "New venue"
      refute current.calendar =~ "Original venue"
    end)
  end

  test "uncommitted replacement and rollback leave warmed peer projections unchanged" do
    with_event(fn cluster, event ->
      before = projection(cluster, event)
      operation = {Workflow, :replace_place, [event.object, "Uncommitted venue"]}
      {:ok, gate} = Cluster.call(cluster, :a, Gate, :start, [operation])
      assert Cluster.call(cluster, :a, Gate, :await, [gate, :parked]) == :parked
      assert projection(cluster, event) == before
      :ok = Cluster.call(cluster, :a, Gate, :release, [gate, :rollback])

      assert Cluster.call(cluster, :a, Gate, :await, [gate, :finished]) ==
               {:error, :controlled_rollback}

      assert projection(cluster, event) == before
    end)
  end

  test "explicit place removal clears remote JSON and calendar location" do
    with_event(fn cluster, event ->
      assert projection(cluster, event).json =~ "Original venue"
      {:ok, _} = Cluster.call(cluster, :a, Workflow, :remove_place, [event.object])
      current = projection(cluster, event)
      refute Map.has_key?(current.object.data, "location")
      refute current.json =~ "Original venue"
      refute current.calendar =~ "LOCATION:"
    end)
  end

  test "replacement retires the other node's cached HTTP response" do
    with_event(fn cluster, event ->
      key = URI.parse(event.object.data["id"]).path
      {:ok, true} = Cluster.call(cluster, :b, Cachex, :put, [:web_resp_cache, key, "Old body"])
      {:ok, _} = Cluster.call(cluster, :a, Workflow, :replace_place, [event.object, "New venue"])
      assert Cluster.call(cluster, :b, Cachex, :get, [:web_resp_cache, key]) == {:ok, nil}
    end)
  end

  test "object invalidation does not evict an unrelated warmed projection" do
    with_event(fn cluster, event ->
      %{other: user} = Cluster.users(cluster, [:other])
      other = Workflow.create(cluster, user)
      before = Cluster.call(cluster, :b, Object, :get_cached_by_ap_id, [other.object.data["id"]])
      {:ok, _} = Cluster.call(cluster, :a, Workflow, :replace_place, [event.object, "New venue"])
      key = "object:" <> other.object.data["id"]
      assert Cluster.call(cluster, :b, Cachex, :get, [:object_cache, key]) == {:ok, before}
    end)
  end

  test "a restarted peer loads the committed native event revision" do
    with_event(fn cluster, event ->
      {:ok, _} = Cluster.call(cluster, :a, Workflow, :replace_place, [event.object, "New venue"])
      Cluster.restart(cluster, :b)
      assert projection(cluster, event).calendar =~ "LOCATION:New venue"
    end)
  end

  test "malformed cache messages cannot transfer an object body" do
    Cluster.with_cluster(fn cluster ->
      for input <- [nil, "", String.duplicate("a", 2_049), %{"id" => "https://example.test/o"}] do
        assert Cluster.call(cluster, :a, CacheReplication, :evict_object_locally, [input]) ==
                 {:error, :invalid_cache_object_id}
      end
    end)
  end

  defp with_event(callback) do
    Cluster.with_cluster(
      fn cluster ->
        %{source: user} = Cluster.users(cluster, [:source])
        event = Workflow.create(cluster, user)

        {:ok, _} =
          Cluster.call(cluster, :a, Workflow, :replace_place, [event.object, "Original venue"])

        projection(cluster, event)
        callback.(cluster, event)
      end,
      streamer: true
    )
  end

  defp projection(cluster, event),
    do: Cluster.call(cluster, :b, Workflow, :project, [event.activity.id])
end

# end of qualification_event_test.exs
