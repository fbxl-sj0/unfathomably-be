# Project: Unfathomably hashtag quota qualification
# File: qualification_hashtag_follow_test.exs
# Purpose: Prove last-slot subscription behavior across independent BEAM pools.
# Responsibilities: Observe the exact waiting user-row lock and verify committed counts.
# Does not share Sandbox connections, contact peers or create production follows.

defmodule Pleroma.QualificationHashtagFollowTest do
  use ExUnit.Case, async: false

  alias Pleroma.Hashtag
  alias Pleroma.QualificationCallGate, as: Gate
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.User
  alias Pleroma.User.HashtagFollow

  @moduletag :ha_qualification

  for {label, decision, same_tag} <- [
        {"competing different tags", :commit, false},
        {"a rolled-back last slot", :rollback, false},
        {"idempotent competing follows", :commit, true}
      ] do
    @tag decision: decision, same_tag: same_tag
    test "#{label} rechecks the limit after the owning transaction finishes", %{
      decision: decision,
      same_tag: same_tag
    } do
      Cluster.with_cluster(fn cluster ->
        %{reader: reader} = Cluster.users(cluster, [:reader])
        # Cluster.query is raw Postgrex, not an Ecto query. Its UUID parameter
        # must use the schema's dumped storage representation, not a Flake ID.
        assert {:ok, sql_id} = Ecto.Type.dump(User.__schema__(:type, :id), reader.id)
        limit = HashtagFollow.max_follows()
        names = Enum.map(1..(limit + 1), &"quota-#{reader.id}-#{&1}")
        assert {:ok, tags} = Cluster.call(cluster, :a, Hashtag, :get_or_create_by_names, [names])
        {seeded, [first, second]} = Enum.split(tags, limit - 1)
        tag_ids = Enum.map(tags, & &1.id)

        try do
          Cluster.query(
            cluster,
            :a,
            "INSERT INTO user_follows_hashtag (user_id, hashtag_id) " <>
              "SELECT $1, unnest($2::bigint[])",
            [sql_id, Enum.map(seeded, & &1.id)]
          )

          assert {:ok, gate} =
                   Cluster.call(cluster, :a, Gate, :start, [
                     {HashtagFollow, :new, [reader, first]}
                   ])

          try do
            assert :parked = Cluster.call(cluster, :a, Gate, :await, [gate, :parked])
            contender = if same_tag, do: first, else: second

            task =
              Task.async(fn ->
                Cluster.call(cluster, :b, HashtagFollow, :new, [reader, contender])
              end)

            try do
              assert waiting_on_user?(cluster, sql_id)
              assert :ok = Cluster.call(cluster, :a, Gate, :release, [gate, decision])

              if decision == :commit do
                assert {:ok, {:ok, %HashtagFollow{}}} =
                         Cluster.call(cluster, :a, Gate, :await, [gate, :finished])
              else
                assert {:error, :controlled_rollback} =
                         Cluster.call(cluster, :a, Gate, :await, [gate, :finished])
              end

              result = Task.await(task, 8_000)

              if decision == :commit and not same_tag do
                assert {:error, :follow_limit_reached} = result
              else
                assert {:ok, %HashtagFollow{hashtag_id: id}} = result
                assert id == contender.id
              end

              assert [[^limit]] =
                       Cluster.query(
                         cluster,
                         :b,
                         "SELECT count(*) FROM user_follows_hashtag WHERE user_id = $1",
                         [sql_id]
                       )
            after
              Task.shutdown(task, :brutal_kill)
            end
          after
            Cluster.call(cluster, :a, GenServer, :stop, [gate])
          end
        after
          Cluster.query(
            cluster,
            :a,
            "DELETE FROM user_follows_hashtag WHERE user_id = $1 AND hashtag_id = ANY($2::bigint[])",
            [sql_id, tag_ids]
          )

          Cluster.query(cluster, :a, "DELETE FROM hashtags WHERE id = ANY($1::bigint[])", [
            tag_ids
          ])
        end
      end)
    end
  end

  defp waiting_on_user?(cluster, user_id, attempts \\ 100)
  defp waiting_on_user?(_cluster, _user_id, 0), do: false

  defp waiting_on_user?(cluster, user_id, attempts) do
    # A task remaining unfinished is not concurrency proof. PostgreSQL records
    # the contender's tuple lock on this exact user's ctid while it waits for
    # the first transaction ID. No unrelated writer can satisfy this predicate.
    [[waiting]] =
      Cluster.query(
        cluster,
        :b,
        "SELECT EXISTS (SELECT 1 FROM pg_locks t JOIN pg_locks w ON w.pid = t.pid " <>
          "JOIN users u ON u.id = $1 WHERE t.locktype = 'tuple' " <>
          "AND t.relation = 'users'::regclass " <>
          "AND t.page = split_part(trim(both '()' from u.ctid::text), ',', 1)::int " <>
          "AND t.tuple = split_part(trim(both '()' from u.ctid::text), ',', 2)::int " <>
          "AND w.locktype = 'transactionid' AND NOT w.granted)",
        [user_id]
      )

    if waiting do
      true
    else
      Process.sleep(10)
      waiting_on_user?(cluster, user_id, attempts - 1)
    end
  end
end

# end of qualification_hashtag_follow_test.exs
