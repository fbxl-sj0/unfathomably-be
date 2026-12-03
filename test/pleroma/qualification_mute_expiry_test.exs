# Project: Unfathomably timed-mute qualification
# File: qualification_mute_expiry_test.exs
# Purpose: Prove expiry respects a renewal committed by another BEAM node.
# Responsibilities: Real SQL lock observation, commit, rollback and fixture cleanup.
# Does not create production mutes or replace expiry with a mock.

defmodule Pleroma.QualificationMuteExpiryTest do
  use ExUnit.Case, async: false

  alias Pleroma.QualificationCallGate, as: Gate
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Workers.MuteExpireWorker

  @moduletag :ha_qualification

  for {label, duration, decision, retained} <- [
        {"permanent renewal", 0, :commit, true},
        {"timed renewal", 3_600, :commit, true},
        {"rolled-back renewal", 0, :rollback, false}
      ] do
    @tag duration: duration, decision: decision, retained: retained
    test "expiry waits for a #{label} and rechecks committed policy", %{
      duration: duration,
      decision: decision,
      retained: retained
    } do
      Cluster.with_cluster(
        fn cluster ->
          %{source: source, target: target} = Cluster.users(cluster, [:source, :target])
          deadline = DateTime.utc_now() |> DateTime.add(-60) |> DateTime.truncate(:second)

          assert {:ok, _} =
                   Cluster.call(cluster, :a, UserRelationship, :create_mute, [
                     source,
                     target,
                     deadline
                   ])

          assert {:ok, renewal} =
                   Cluster.call(cluster, :a, Gate, :start, [
                     {User, :mute, [source, target, %{duration: duration}]}
                   ])

          try do
            assert :parked = Cluster.call(cluster, :a, Gate, :await, [renewal, :parked])

            job = %Oban.Job{
              args: %{"op" => "unmute_user", "muter_id" => source.id, "mutee_id" => target.id}
            }

            task =
              Task.async(fn -> Cluster.call(cluster, :b, MuteExpireWorker, :perform, [job]) end)

            try do
              # Observe PostgreSQL waiting on this exact pair, not merely an
              # unfinished task or an arbitrary delay between two calls.
              assert waiting?(cluster, source.id <> ":" <> target.id)
              assert :ok = Cluster.call(cluster, :a, Gate, :release, [renewal, decision])

              case decision do
                :commit ->
                  assert {:ok, {:ok, _}} =
                           Cluster.call(cluster, :a, Gate, :await, [renewal, :finished])

                :rollback ->
                  assert {:error, :controlled_rollback} =
                           Cluster.call(cluster, :a, Gate, :await, [renewal, :finished])
              end

              assert :ok = Task.await(task, 8_000)
              assert Cluster.call(cluster, :b, User, :mutes?, [source, target]) == retained
              assert :ok = Cluster.call(cluster, :b, MuteExpireWorker, :perform, [job])
              assert Cluster.call(cluster, :b, User, :mutes?, [source, target]) == retained
            after
              Task.shutdown(task, :brutal_kill)
            end
          after
            Cluster.call(cluster, :a, GenServer, :stop, [renewal])

            # Only this pair's real scheduling work belongs to the fixture.
            # Keep teardown independent of private database reset behavior.
            Cluster.query(
              cluster,
              :a,
              "DELETE FROM oban_jobs WHERE worker = $1 AND args->>'muter_id' = $2 " <>
                "AND args->>'mutee_id' = $3",
              [inspect(MuteExpireWorker), source.id, target.id]
            )
          end
        end,
        jobs: true
      )
    end
  end

  defp waiting?(cluster, pair, attempts \\ 100)
  defp waiting?(_cluster, _pair, 0), do: false

  defp waiting?(cluster, pair, attempts) do
    [[waiting]] =
      Cluster.query(
        cluster,
        :b,
        "SELECT EXISTS (SELECT 1 FROM pg_locks WHERE locktype = 'advisory' " <>
          "AND NOT granted AND classid = hashtext($1)::oid AND objid = hashtext($2)::oid " <>
          "AND objsubid = 2)",
        ["pleroma:account-mute", pair]
      )

    if waiting do
      true
    else
      Process.sleep(10)
      waiting?(cluster, pair, attempts - 1)
    end
  end
end

# end of qualification_mute_expiry_test.exs
