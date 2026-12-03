# Project: Unfathomably committed privacy repair
# File: cache_privacy_repair_test.exs
# Purpose: Exercise scheduling, rollback, claim boundaries and actual cache clear.
# Responsibilities: Real PostgreSQL state and current withdrawal/delete paths.
# These fixtures do not write production or contact federation peers.

defmodule Pleroma.CachePrivacyRepairTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query
  import Pleroma.Factory

  alias Ecto.Adapters.SQL.Sandbox
  alias Oban.Job
  alias Pleroma.CachePrivacyRepair
  alias Pleroma.CacheRecovery
  alias Pleroma.Object
  alias Pleroma.Object.Updater
  alias Pleroma.Repo
  alias Pleroma.Workers.CachePrivacyRepairWorker

  @worker "Pleroma.Workers.CachePrivacyRepairWorker"
  @public "https://www.w3.org/ns/activitystreams#Public"

  setup do
    clear_config([Pleroma.HighAvailability, :enabled], false)
    if is_nil(Process.whereis(CacheRecovery)), do: start_supervised!(CacheRecovery)
    :ok
  end

  defp jobs do
    Repo.all(from(job in Job, where: job.worker == @worker, order_by: [asc: job.id]))
  end

  defp enqueue do
    {:ok, job} =
      Repo.transaction(fn ->
        {:ok, job} = CachePrivacyRepair.enqueue()
        job
      end)

    job
  end

  test "requires the mutation's owning repository transaction" do
    assert {:error, :unsafe_cache_privacy_repair_transaction} = CachePrivacyRepair.enqueue()
    assert jobs() == []
  end

  test "ordinary or already-private mutations do not create work" do
    public = %{"type" => "Note", "to" => [@public]}
    private = %{"type" => "Note", "to" => ["https://example.test/followers"]}
    assert {:ok, nil} = CachePrivacyRepair.enqueue_public_transition(public, public)
    assert {:ok, nil} = CachePrivacyRepair.enqueue_public_transition(private, private)
    assert {:ok, nil} = CachePrivacyRepair.enqueue_public_transition(private, public)
    assert jobs() == []
  end

  test "coalesces pending jobs without retaining content or identities" do
    first = enqueue()
    second = enqueue()
    assert first.id == second.id
    assert second.state == "scheduled"
    assert second.queue == "cache_repair"
    assert second.args == %{"op" => "recover"}
    assert length(jobs()) == 1
  end

  test "an executing repair cannot absorb a later mutation" do
    first = enqueue()

    first
    |> Ecto.Changeset.change(state: "executing", attempt: 1, attempted_at: DateTime.utc_now())
    |> Repo.update!()

    second = enqueue()
    refute first.id == second.id
    assert length(jobs()) == 2
  end

  test "a rolled-back mutation leaves no repair job" do
    assert {:error, :abort} =
             Repo.transaction(fn ->
               assert {:ok, _job} = CachePrivacyRepair.enqueue()
               Repo.rollback(:abort)
             end)

    assert jobs() == []
  end

  test "public withdrawal schedules repair with the accepted object update" do
    user = insert(:user)
    activity = insert(:note_activity, user: user)
    object = Object.normalize(activity, fetch: false)

    incoming =
      object.data
      |> Map.put("to", [user.follower_address])
      |> Map.put("cc", [])
      |> Map.put(
        "updated",
        DateTime.utc_now() |> DateTime.add(1, :second) |> DateTime.to_iso8601()
      )

    assert {:ok, updated, true} = Updater.do_update_and_invalidate_cache(object, incoming)
    refute @public in updated.data["to"]
    assert [%Job{args: %{"op" => "recover"}}] = jobs()
  end

  test "Tombstones use current addressing and preserve the first deletion" do
    activity = insert(:note_activity)
    stale = Object.normalize(activity, fetch: false)
    current_data = Map.put(stale.data, "cc", [@public, "https://example.test/current"])
    stale |> Ecto.Changeset.change(data: current_data) |> Repo.update!()

    assert {:ok, tombstone} = Object.swap_object_with_tombstone(stale)
    assert tombstone.data["cc"] == current_data["cc"]
    assert tombstone.data["type"] == "Tombstone"
    assert [job] = jobs()
    assert {:ok, repeated} = Object.swap_object_with_tombstone(stale)
    assert repeated.data == Repo.get!(Object, tombstone.id).data
    assert repeated.data["deleted"] == DateTime.to_iso8601(tombstone.data["deleted"])
    assert [same_job] = jobs()
    assert same_job.id == job.id
    assert same_job.state == job.state
  end

  test "outer rollback restores deletion and discards its repair" do
    activity = insert(:note_activity)
    object = Object.normalize(activity, fetch: false)

    assert {:error, :abort} =
             Repo.transaction(fn ->
               assert {:ok, _tombstone} = Object.swap_object_with_tombstone(object)
               Repo.rollback(:abort)
             end)

    assert Repo.get!(Object, object.id).data["type"] == "Note"
    assert jobs() == []
  end

  test "the worker clears actual rebuildable caches" do
    assert {:ok, true} = Cachex.put(:web_resp_cache, "privacy-repair-sentinel", "old response")
    assert :ok = CachePrivacyRepairWorker.perform(%Job{args: %{"op" => "recover"}})
    assert {:ok, nil} = Cachex.get(:web_resp_cache, "privacy-repair-sentinel")
  end

  test "an incomplete HA cluster retains the repair through snoozing" do
    clear_config([Pleroma.HighAvailability, :enabled], true)
    clear_config([Pleroma.HighAvailability, :expected_nodes], length(Node.list()) + 2)
    assert {:snooze, 30} = CachePrivacyRepairWorker.perform(%Job{args: %{"op" => "recover"}})
  end

  test "writer death after SQL commit leaves a repair another worker can execute" do
    Sandbox.unboxed_run(Repo, fn ->
      parent = self()
      assert {:ok, true} = Cachex.put(:web_resp_cache, "committed-writer-death", "old response")

      {pid, monitor} =
        spawn_monitor(fn ->
          Sandbox.unboxed_run(Repo, fn ->
            Repo.transaction(fn ->
              {:ok, job} = CachePrivacyRepair.enqueue()

              Repo.after_commit_cache(:privacy_writer_death_fixture, fn ->
                send(parent, {:privacy_job_committed, job.id})
                Process.sleep(:infinity)
              end)
            end)
          end)
        end)

      try do
        assert_receive {:privacy_job_committed, job_id}, 5_000

        try do
          Process.exit(pid, :kill)
          assert_receive {:DOWN, ^monitor, :process, ^pid, :killed}, 5_000
          job = Repo.get!(Job, job_id)
          assert job.args == %{"op" => "recover"}
          assert :ok = CachePrivacyRepairWorker.perform(job)
          assert {:ok, nil} = Cachex.get(:web_resp_cache, "committed-writer-death")
        after
          Repo.delete_all(from(job in Job, where: job.id == ^job_id))
        end
      after
        if Process.alive?(pid), do: Process.exit(pid, :kill)
      end
    end)
  end

  test "a pending row cannot be claimed before its coalescing transaction commits" do
    Sandbox.unboxed_run(Repo, fn ->
      first = enqueue()

      try do
        assert {:ok, :committed} =
                 Repo.transaction(fn ->
                   assert {:ok, same} = CachePrivacyRepair.enqueue()
                   assert same.id == first.id

                   task =
                     Task.async(fn ->
                       Sandbox.unboxed_run(Repo, fn ->
                         Repo.query!(
                           "SELECT id FROM oban_jobs WHERE id = $1 FOR UPDATE SKIP LOCKED",
                           [first.id]
                         )
                       end)
                     end)

                   assert %{rows: []} = Task.await(task, 5_000)
                   :committed
                 end)

        assert %{rows: [[id]]} =
                 Repo.query!("SELECT id FROM oban_jobs WHERE id = $1 FOR UPDATE SKIP LOCKED", [
                   first.id
                 ])

        assert id == first.id
      after
        Repo.delete_all(from(job in Job, where: job.id == ^first.id))
      end
    end)
  end
end

# end of cache_privacy_repair_test.exs
