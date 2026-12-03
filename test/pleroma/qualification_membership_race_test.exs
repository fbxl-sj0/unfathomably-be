# Project: Unfathomably group policy qualification
# File: qualification_membership_race_test.exs
# Purpose: Preserve winning policy across concurrent membership writes.
# Responsibilities: Real two-VM SQL races, bans and accepted manager/member state.
# Does not claim signed-peer, notification or browser workflow qualification.

defmodule Pleroma.QualificationMembershipRaceTest do
  use ExUnit.Case, async: false

  alias Pleroma.GroupMembership
  alias Pleroma.QualificationCluster, as: Cluster
  alias Pleroma.QualificationMembershipWriter, as: Writer
  alias Pleroma.Repo

  @moduletag :ha_qualification

  for {operation, role, winner_state, incoming_state} <- [
        {:follow, "user", "banned", "active"},
        {:follow, "user", "banned", "pending"},
        {:follow, "owner", "active", "pending"},
        {:follow, "moderator", "active", "pending"},
        {:follow, "user", "active", "pending"},
        {:directory, "user", "banned", "active"},
        {:unfollow, "user", "banned", "active"},
        {:unfollow, "owner", "active", "active"},
        {:unfollow, "moderator", "active", "active"},
        {:leave, "user", "banned", "active"},
        {:leave, "owner", "active", "active"}
      ] do
    test "#{operation} preserves concurrent #{role}/#{winner_state} against #{incoming_state}" do
      Cluster.with_cluster(fn cluster ->
        users = Cluster.users(cluster, [:group, :account])

        group =
          Cluster.committed(fn ->
            users.group |> Ecto.Changeset.change(actor_type: "Group") |> Repo.update!()
          end)

        writer_function =
          if unquote(operation) in [:unfollow, :leave], do: :start_update, else: :start

        if unquote(operation) in [:unfollow, :leave] do
          assert {:ok, _} =
                   Cluster.committed(fn ->
                     GroupMembership.sync_federated_follow(group, users.account, "active")
                   end)
        end

        {:ok, writer} =
          Cluster.call(cluster, :b, Writer, writer_function, [
            group,
            users.account,
            %{role: unquote(role), state: unquote(winner_state)}
          ])

        backend = Cluster.call(cluster, :b, Writer, :await, [writer])

        {function, arguments} =
          case unquote(operation) do
            :follow -> {:sync_federated_follow, [group, users.account, unquote(incoming_state)]}
            :directory -> {:sync_directory_member, [group, users.account, "user"]}
            :unfollow -> {:sync_federated_unfollow, [group, users.account]}
            :leave -> {:leave, [users.account, group]}
          end

        task =
          Task.async(fn ->
            Cluster.call(cluster, :a, GroupMembership, function, arguments)
          end)

        try do
          # Observe PostgreSQL's actual lock wait, not a guessed scheduling delay.
          assert waiting_for_writer?(backend)
          assert {:ok, :ok} = Cluster.call(cluster, :b, Writer, :release, [writer])
          result = Task.await(task, 8_000)

          cond do
            unquote(operation) == :follow and unquote(winner_state) == "banned" ->
              assert result == {:error, :banned}

            unquote(operation) == :leave and unquote(role) == "owner" ->
              assert result == {:error, :owner}

            unquote(operation) == :leave ->
              assert {:ok, _} = result

            true ->
              assert {:ok, %GroupMembership{}} = result
          end

          assert %GroupMembership{role: unquote(role), state: unquote(winner_state)} =
                   Cluster.call(cluster, :a, GroupMembership, :get, [group, users.account])
        after
          Task.shutdown(task, :brutal_kill)
          Cluster.call(cluster, :b, GenServer, :stop, [writer])
        end
      end)
    end
  end

  defp waiting_for_writer?(backend, retries \\ 100)
  defp waiting_for_writer?(_backend, 0), do: false

  defp waiting_for_writer?(backend, retries) do
    %{rows: [[waiting]]} =
      Repo.query!(
        "SELECT EXISTS (SELECT 1 FROM pg_stat_activity WHERE datname = current_database() " <>
          "AND wait_event_type = 'Lock' AND $1::int = ANY(pg_blocking_pids(pid)))",
        [backend]
      )

    if waiting,
      do: true,
      else:
        (
          Process.sleep(10)
          waiting_for_writer?(backend, retries - 1)
        )
  end
end

# end of qualification_membership_race_test.exs
