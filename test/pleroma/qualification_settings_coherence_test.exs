# Project: Unfathomably application settings qualification
# File: qualification_settings_coherence_test.exs
# Purpose: Prove settings coherence across independent BEAM nodes and SQL pools.
# Responsibilities: Real row contention, cache boundaries and partition reads.
# Does not claim HTTP/browser workflow, full HA deployment or production proof.

defmodule Pleroma.QualificationSettingsCoherenceTest do
  use ExUnit.Case, async: false

  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationSettingsWriter, as: Writer
  alias Pleroma.User
  alias Pleroma.User.ApplicationSettings

  @moduletag :ha_qualification

  test "stale callers on separate nodes preserve sibling apps and current reads" do
    Cluster.with_cluster(fn cluster ->
      %{account: user} = Cluster.users(cluster, [:account])
      stale_a = cached_user(cluster, :a, user)
      stale_b = cached_user(cluster, :b, user)

      assert {:ok, %{"theme" => "dark"}} =
               patch(cluster, :a, stale_a, "reader", %{"theme" => "dark"})

      assert {:ok, %{"volume" => 5}} =
               patch(cluster, :b, stale_b, "player", %{"volume" => 5})

      assert {:ok, %{"theme" => "dark", "size" => 14}} =
               patch(cluster, :b, stale_b, "reader", %{"size" => 14})

      assert fetch(cluster, :a, stale_a, "reader") ==
               {:ok, %{"theme" => "dark", "size" => 14}}

      assert fetch(cluster, :a, stale_a, "player") == {:ok, %{"volume" => 5}}
    end)
  end

  test "no-op patches on either node do not create a new PostgreSQL row version" do
    Cluster.with_cluster(fn cluster ->
      %{account: user} = Cluster.users(cluster, [:account])
      assert {:ok, _} = patch(cluster, :a, user, "reader", %{"theme" => "dark"})
      before = row_version(cluster, user)

      for side <- [:a, :b] do
        assert {:ok, %{"theme" => "dark"}} =
                 patch(cluster, side, user, "reader", %{"theme" => "dark", "absent" => nil})

        assert row_version(cluster, user) == before
      end
    end)
  end

  test "concurrent patches to separate applications preserve both committed writes" do
    Cluster.with_cluster(fn cluster ->
      %{account: user} = Cluster.users(cluster, [:account])

      assert_race(cluster, user, "player", %{"volume" => 5}, "reader", %{"theme" => "dark"},
        decision: :commit,
        expected: %{"player" => %{"volume" => 5}, "reader" => %{"theme" => "dark"}}
      )
    end)
  end

  test "a waiting nested patch preserves concurrent siblings and removes requested keys" do
    Cluster.with_cluster(fn cluster ->
      %{account: user} = Cluster.users(cluster, [:account])

      assert {:ok, _} =
               patch(cluster, :a, user, "reader", %{"nested" => %{"drop" => 1, "keep" => true}})

      assert_race(
        cluster,
        user,
        "reader",
        %{"nested" => %{"winner" => 2}},
        "reader",
        %{"nested" => %{"drop" => nil, "incoming" => 3}},
        decision: :commit,
        expected: %{"reader" => %{"nested" => %{"keep" => true, "winner" => 2, "incoming" => 3}}}
      )
    end)
  end

  test "a waiting patch does not merge another transaction's rolled-back settings" do
    Cluster.with_cluster(fn cluster ->
      %{account: user} = Cluster.users(cluster, [:account])

      assert_race(cluster, user, "player", %{"volume" => 5}, "reader", %{"theme" => "dark"},
        decision: :rollback,
        expected: %{"reader" => %{"theme" => "dark"}}
      )
    end)
  end

  test "an inner settings patch evicts remote profile caches only after the outer commit" do
    with_cached_settings(fn cluster, user ->
      {:ok, writer} =
        Cluster.call(cluster, :b, Writer, :start, [user, "reader", %{"theme" => "new"}])

      try do
        assert is_integer(Cluster.call(cluster, :b, Writer, :await, [writer]))
        assert old_cache(cluster, user) == {:ok, %{"reader" => %{"theme" => "old"}}}
        assert fetch(cluster, :a, user, "reader") == {:ok, %{"theme" => "old"}}

        assert {:ok, %{"theme" => "new"}} =
                 Cluster.call(cluster, :b, Writer, :release, [writer, :commit])

        assert cached_user(cluster, :a, user).pleroma_settings_store ==
                 %{"reader" => %{"theme" => "new"}}
      after
        Cluster.call(cluster, :b, GenServer, :stop, [writer])
      end
    end)
  end

  test "rolling back an outer transaction leaves remote cache and persisted settings unchanged" do
    with_cached_settings(fn cluster, user ->
      {:ok, writer} =
        Cluster.call(cluster, :b, Writer, :start, [user, "reader", %{"theme" => "new"}])

      try do
        assert is_integer(Cluster.call(cluster, :b, Writer, :await, [writer]))

        assert {:error, :qualification_rollback} =
                 Cluster.call(cluster, :b, Writer, :release, [writer, :rollback])

        assert old_cache(cluster, user) == {:ok, %{"reader" => %{"theme" => "old"}}}
        assert fetch(cluster, :a, user, "reader") == {:ok, %{"theme" => "old"}}
      after
        Cluster.call(cluster, :b, GenServer, :stop, [writer])
      end
    end)
  end

  test "a disconnected peer reads authoritative settings despite its stale profile cache" do
    with_cached_settings(fn cluster, user ->
      Cluster.with_partition(cluster, fn ->
        assert {:ok, %{"theme" => "new"}} =
                 patch(cluster, :a, user, "reader", %{"theme" => "new"})

        assert old_cache(cluster, user, :b) == {:ok, %{"reader" => %{"theme" => "old"}}}
        assert fetch(cluster, :b, user, "reader") == {:ok, %{"theme" => "new"}}
      end)
    end)
  end

  defp with_cached_settings(callback) do
    Cluster.with_cluster(fn cluster ->
      %{account: user} = Cluster.users(cluster, [:account])
      assert {:ok, _} = patch(cluster, :a, user, "reader", %{"theme" => "old"})
      cached_user(cluster, :a, user)
      cached_user(cluster, :b, user)
      callback.(cluster, user)
    end)
  end

  defp assert_race(cluster, user, app, patch, incoming_app, incoming_patch, options) do
    {:ok, writer} = Cluster.call(cluster, :b, Writer, :start, [user, app, patch])
    backend = Cluster.call(cluster, :b, Writer, :await, [writer])
    task = Task.async(fn -> patch(cluster, :a, user, incoming_app, incoming_patch) end)

    try do
      assert waiting_for_writer?(cluster, backend)

      result = Cluster.call(cluster, :b, Writer, :release, [writer, options[:decision]])

      if options[:decision] == :commit,
        do: assert(match?({:ok, _}, result)),
        else: assert(result == {:error, :qualification_rollback})

      assert {:ok, _} = Task.await(task, 8_000)

      for side <- [:a, :b] do
        assert cached_user(cluster, side, user).pleroma_settings_store == options[:expected]
      end
    after
      Task.shutdown(task, :brutal_kill)
      Cluster.call(cluster, :b, GenServer, :stop, [writer])
    end
  end

  defp waiting_for_writer?(cluster, backend, attempts \\ 100)
  defp waiting_for_writer?(_cluster, _backend, 0), do: false

  defp waiting_for_writer?(cluster, backend, attempts) do
    [[waiting]] =
      Cluster.query(
        cluster,
        :b,
        "SELECT EXISTS (SELECT 1 FROM pg_stat_activity WHERE datname = current_database() " <>
          "AND wait_event_type = 'Lock' AND $1::int = ANY(pg_blocking_pids(pid)))",
        [backend]
      )

    if waiting do
      true
    else
      Process.sleep(10)
      waiting_for_writer?(cluster, backend, attempts - 1)
    end
  end

  defp row_version(cluster, user) do
    Cluster.query(
      cluster,
      :a,
      "SELECT xmin::text, ctid::text, updated_at FROM users WHERE id::text = $1::text",
      [user.id]
    )
  end

  defp old_cache(cluster, user, side \\ :a) do
    case Cluster.call(cluster, side, Cachex, :get, [:user_cache, "ap_id:#{user.ap_id}"]) do
      {:ok, %User{pleroma_settings_store: store}} -> {:ok, store}
      result -> result
    end
  end

  defp cached_user(cluster, side, user),
    do: Cluster.call(cluster, side, User, :get_cached_by_ap_id, [user.ap_id])

  defp patch(cluster, side, user, app, value),
    do: Cluster.call(cluster, side, ApplicationSettings, :update, [user, app, value])

  defp fetch(cluster, side, user, app),
    do: Cluster.call(cluster, side, ApplicationSettings, :fetch, [user, app])
end

# end of qualification_settings_coherence_test.exs
