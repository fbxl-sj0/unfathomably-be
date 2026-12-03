# Project: Unfathomably block synchronization maintenance qualification
# File: block_synchronization_state_cleanup_worker_test.exs
# Purpose: Prove marker retention does not expire actual relationship policy.
# Responsibilities: Fresh-row retention, bounded batches and ABA protection.
# This file does not prune production data or run a peer reconciliation worker.
defmodule Pleroma.Workers.Cron.BlockSynchronizationStateCleanupWorkerTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Repo
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.BlockSynchronization.State
  alias Pleroma.Workers.Cron.BlockSynchronizationStateCleanupWorker

  import Ecto.Query
  import Pleroma.Factory

  defp pair do
    source = insert(:user, local: false)
    target = insert(:user)
    assert {:ok, _} = UserRelationship.create_block(source, target)
    {source, target}
  end

  defp age(source, target) do
    old = NaiveDateTime.add(NaiveDateTime.utc_now(), -31 * 24 * 60 * 60, :second)

    from(state in State, where: state.source_id == ^source.id and state.target_id == ^target.id)
    |> Repo.update_all(set: [changed_at: old])
  end

  test "hourly cleanup retains recent markers and all actual blocks" do
    {old_source, old_target} = pair()
    {fresh_source, fresh_target} = pair()
    age(old_source, old_target)
    assert :ok = BlockSynchronizationStateCleanupWorker.perform(%Oban.Job{})
    assert State.marker(old_source, old_target) == nil
    assert is_binary(State.marker(fresh_source, fresh_target))
    assert UserRelationship.block_exists?(old_source, old_target)
    assert UserRelationship.block_exists?(fresh_source, fresh_target)
  end

  test "a cleanup invocation deletes no more than its selected batch" do
    for _ <- 1..3 do
      {source, target} = pair()
      age(source, target)
    end

    cutoff = NaiveDateTime.add(NaiveDateTime.utc_now(), -30 * 24 * 60 * 60, :second)
    assert {:ok, 2} = State.prune(cutoff, 2)
    assert Repo.aggregate(State, :count, :revision) == 1
    assert Repo.aggregate(UserRelationship, :count, :id) == 3
  end

  test "pruning and recreating a marker cannot match an old revision" do
    {source, target} = pair()
    old = State.marker(source, target)
    age(source, target)
    assert :ok = BlockSynchronizationStateCleanupWorker.perform(%Oban.Job{})
    assert State.marker(source, target) == nil
    assert {:ok, _} = UserRelationship.delete_block(source, target)
    refute State.unchanged?(source, target, old)
    assert is_binary(State.marker(source, target))
  end
end

# end of block_synchronization_state_cleanup_worker_test.exs
