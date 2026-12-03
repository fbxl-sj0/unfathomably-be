# Unfathomably backend
# File: follow_request_claim_test.exs
# Purpose: exercise pending request row claims across real SQL connections.
# This file does not send federation traffic or modify a production database.

defmodule Pleroma.FollowRequestClaimTest do
  use Pleroma.DataCase, async: false

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo

  import Ecto.Query
  import Pleroma.Factory

  test "a waiting rejection cannot claim a request that was approved" do
    parent = self()

    {follower, followed, relationship} =
      Sandbox.unboxed_run(Repo, fn ->
        follower = insert(:user)
        followed = insert(:user, is_locked: true)
        {:ok, _, _} = FollowingRelationship.follow(follower, followed, :follow_pending)
        {follower, followed, FollowingRelationship.get(follower, followed)}
      end)

    holder =
      Task.async(fn ->
        Sandbox.unboxed_run(Repo, fn ->
          Repo.transaction(fn ->
            assert %FollowingRelationship{} =
                     FollowingRelationship.lock_pending_request(follower, followed)

            send(parent, :pending_request_locked)

            receive do
              :approve_request ->
                FollowingRelationship
                |> where([row], row.id == ^relationship.id)
                |> Repo.update_all(set: [state: :follow_accept])
            after
              5_000 -> raise "approval synchronization timed out"
            end
          end)
        end)
      end)

    try do
      assert_receive :pending_request_locked, 5_000

      waiter =
        Task.async(fn ->
          Sandbox.unboxed_run(Repo, fn ->
            Repo.transaction(fn ->
              send(parent, :rejection_claim_started)
              FollowingRelationship.lock_pending_request(follower, followed)
            end)
          end)
        end)

      try do
        assert_receive :rejection_claim_started, 5_000
        # The second SQL connection must wait for the first row claim. This is
        # an observation deadline, not a delay used to order the decisions.
        assert Task.yield(waiter, 100) == nil
        send(holder.pid, :approve_request)

        assert {:ok, {1, nil}} = Task.await(holder, 5_000)
        assert {:ok, nil} = Task.await(waiter, 5_000)
      after
        Task.shutdown(waiter, :brutal_kill)
      end
    after
      Task.shutdown(holder, :brutal_kill)

      Sandbox.unboxed_run(Repo, fn ->
        Repo.delete_all(from(row in FollowingRelationship, where: row.id == ^relationship.id))
        Repo.delete!(follower)
        Repo.delete!(followed)
      end)
    end
  end
end

# End of follow_request_claim_test.exs.
