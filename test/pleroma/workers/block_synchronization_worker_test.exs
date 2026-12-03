# Project: Unfathomably durable block repair qualification
# File: block_synchronization_worker_test.exs
# Purpose: Exercise actual SQL jobs, revision guards and Oban acknowledgements.
# Responsibilities: Admission, periodic cursors, expiry and bounded actor lookup.
# This file does not contact peers or authenticate caller-supplied hints.
defmodule Pleroma.Workers.BlockSynchronizationWorkerTest do
  use Pleroma.DataCase, async: false

  alias Oban.Job
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Fetcher
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.ActivityPub.BlockSynchronization.State
  alias Pleroma.Web.Endpoint
  alias Pleroma.Workers.BlockSynchronizationWorker, as: Worker

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  @peer "https://repair-block.example"
  @url @peer <> "/blocks"

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:mrf_simple, :reject], [])
    clear_config([:mrf_simple, :accept], [])
    clear_config([:instance, :quarantined_instances], [])

    clear_config(Policy,
      enabled: true,
      receive: true,
      managed_origin: Endpoint.url(),
      peer_allowlist: [@peer]
    )

    source = insert(:user, local: false, ap_id: @peer <> "/users/alice")
    target = insert(:user)
    %{source: source, target: target}
  end

  defp enqueue do
    assert {:ok, job} = Worker.enqueue_peer(@peer, @url)
    job
  end

  defp snapshot(pairs \\ [], complete \\ true) do
    {:ok, digest} = Protocol.digest(pairs)

    items =
      Enum.map(pairs, fn {actor, object} ->
        %{"type" => "Block", "actor" => actor, "object" => object}
      end)

    {:ok, snapshot} =
      Protocol.snapshot(items, @peer, Endpoint.url(),
        complete: complete,
        digest: digest,
        total_items: length(items)
      )

    snapshot
  end

  defp pair(context), do: {context.source.ap_id, context.target.ap_id}

  defp update_job(job, changes), do: job |> Ecto.Changeset.change(changes) |> Repo.update!()
  defp progress(job), do: Repo.get!(Job, job.id).args["progress"]

  defp old_block(context) do
    {:ok, _} = User.block(context.source, context.target)
    old = NaiveDateTime.add(NaiveDateTime.utc_now(), -1_200, :second)

    relationships =
      from(r in UserRelationship,
        where: r.source_id == ^context.source.id and r.target_id == ^context.target.id
      )

    markers =
      from(s in State,
        where: s.source_id == ^context.source.id and s.target_id == ^context.target.id
      )

    Repo.update_all(relationships, set: [inserted_at: old])
    Repo.update_all(markers, set: [changed_at: old])
  end

  test "disabled receiving cannot enqueue work" do
    clear_config(Policy, [])
    assert {:error, :receiving_disabled} = Worker.enqueue_peer(@peer, @url)
    assert Repo.aggregate(Job, :count) == 0
  end

  test "cross-origin and fragment links cannot enqueue work" do
    for url <- [
          "https://foreign.example/blocks",
          @url <> "#bad",
          "https://u:p@repair-block.example/blocks",
          nil
        ] do
      assert {:error, :receiving_disabled} = Worker.enqueue_peer(@peer, url)
    end

    assert Repo.aggregate(Job, :count) == 0
  end

  test "fresh hints replace the destination but preserve durable progress" do
    job = enqueue()
    old_generation = job.args["generation"]
    saved = %{"cursor" => [@peer <> "/users/a", Endpoint.url() <> "/users/b"], "failures" => 2}
    update_job(job, args: Map.put(job.args, "progress", saved))
    assert {:ok, refreshed} = Worker.enqueue_peer(@peer, @peer <> "/new-blocks")
    assert refreshed.id == job.id
    assert refreshed.args["progress"] == saved
    assert refreshed.args["url"] == @peer <> "/new-blocks"
    refute refreshed.args["generation"] == old_generation
  end

  test "every incomplete state remains unique without resuming suspended work" do
    job = enqueue()

    for state <- ~w(available scheduled executing retryable suspended) do
      update_job(Repo.get!(Job, job.id), state: state)
      assert {:ok, refreshed} = Worker.enqueue_peer(@peer, @url)
      assert refreshed.id == job.id
      assert refreshed.state == state
    end

    assert {:cancel, :inactive_repair_job} = Worker.perform(Repo.get!(Job, job.id))
  end

  test "completed repair can be reactivated by a new authenticated hint" do
    job = enqueue()
    update_job(job, state: "completed")
    assert {:ok, fresh} = Worker.enqueue_peer(@peer, @url)
    refute fresh.id == job.id
  end

  test "fresh hints wake delayed scheduled repairs" do
    job = enqueue()
    digest = String.duplicate("a", 64)
    changed_digest = String.duplicate("b", 64)
    saved = Map.put(job.args["progress"], "remote_digest", digest)

    update_job(job,
      state: "scheduled",
      scheduled_at: DateTime.add(DateTime.utc_now(), 3_600, :second),
      args: Map.put(job.args, "progress", saved)
    )

    assert {:ok, refreshed} = Worker.enqueue_peer(@peer, @url, changed_digest)
    assert refreshed.id == job.id
    assert DateTime.diff(refreshed.scheduled_at, DateTime.utc_now(), :second) in -10..5
  end

  test "a verified unchanged digest does not replace or wake existing work" do
    job = enqueue()
    digest = String.duplicate("a", 64)
    saved = Map.put(job.args["progress"], "remote_digest", digest)
    scheduled_at = DateTime.add(DateTime.utc_now(), 3_600, :second)

    job =
      update_job(job,
        state: "scheduled",
        scheduled_at: scheduled_at,
        args: Map.put(job.args, "progress", saved)
      )

    assert {:ok, same} = Worker.enqueue_peer(@peer, @url, String.upcase(digest))
    assert same.id == job.id
    assert same.args["generation"] == job.args["generation"]
    assert same.scheduled_at == scheduled_at
  end

  test "expired peers stop without a network request" do
    job = enqueue()
    update_job(job, args: Map.put(job.args, "seen_at", System.system_time(:second) - 86_401))

    with_mock Fetcher, [:passthrough], fetch: fn _, _ -> flunk("expired peer fetched") end do
      assert :ok = Worker.perform(job)
    end
  end

  test "future or malformed admission timestamps cannot keep a job alive" do
    job = enqueue()

    for seen <- [System.system_time(:second) + 3_600, "now", nil] do
      update_job(Repo.get!(Job, job.id), args: Map.put(job.args, "seen_at", seen))

      with_mock Fetcher, [:passthrough],
        fetch: fn _, _ -> flunk("invalid timestamp fetched") end do
        assert :ok = Worker.perform(job)
      end
    end
  end

  test "revoking policy stops already queued work" do
    job = enqueue()
    clear_config(Policy, [])
    assert {:cancel, :receiving_disabled} = Worker.perform(job)
  end

  test "complete empty snapshots keep a durable periodic job" do
    job = enqueue()

    with_mock Fetcher, [:passthrough], fetch: fn @url, @peer -> {:ok, snapshot()} end do
      assert {:snooze, 900} = Worker.perform(job)
    end

    assert progress(job)["failures"] == 0
    assert progress(job)["error"] == nil
  end

  test "explicit refusal cancels rather than treating it as an empty collection", context do
    old_block(context)
    job = enqueue()

    with_mock Fetcher, [:passthrough], fetch: fn _, _ -> {:error, :peer_refused} end do
      assert {:cancel, :peer_refused} = Worker.perform(job)
    end

    assert User.blocks?(context.source, context.target)
  end

  test "temporary failures back off and saturate without resetting" do
    job = enqueue()

    with_mock Fetcher, [:passthrough], fetch: fn _, _ -> {:error, :temporary_fetch_failure} end do
      for delay <- [60, 120, 240, 480, 960, 1_920, 3_600, 3_600, 3_600] do
        assert {:snooze, ^delay} = Worker.perform(job)
      end
    end

    assert progress(job)["failures"] == 8
  end

  test "successful repair resets the failure budget" do
    job = enqueue()

    update_job(job,
      args:
        Map.put(job.args, "progress", %{"failures" => 7, "error" => "temporary_fetch_failure"})
    )

    with_mock Fetcher, [:passthrough], fetch: fn _, _ -> {:ok, snapshot()} end do
      assert {:snooze, 900} = Worker.perform(job)
    end

    assert progress(job)["failures"] == 0
    assert progress(job)["remote_digest"] == snapshot().digest
  end

  test "valid desired pairs use the native block lifecycle", context do
    job = enqueue()

    with_mock Fetcher, [:passthrough], fetch: fn _, _ -> {:ok, snapshot([pair(context)])} end do
      assert {:snooze, 900} = Worker.perform(job)
    end

    assert User.blocks?(context.source, context.target)
  end

  test "complete absence removes an old block", context do
    old_block(context)
    job = enqueue()

    with_mock Fetcher, [:passthrough], fetch: fn _, _ -> {:ok, snapshot()} end do
      assert {:snooze, 900} = Worker.perform(job)
    end

    refute User.blocks?(context.source, context.target)
  end

  test "partial absence cannot remove an old block", context do
    old_block(context)
    job = enqueue()

    with_mock Fetcher, [:passthrough], fetch: fn _, _ -> {:ok, snapshot([], false)} end do
      assert {:snooze, _} = Worker.perform(job)
    end

    assert User.blocks?(context.source, context.target)
  end

  test "an Undo during the fetch cannot be resurrected", context do
    old_block(context)
    job = enqueue()

    with_mock Fetcher, [:passthrough],
      fetch: fn _, _ ->
        {:ok, _} = User.unblock(context.source, context.target)
        {:ok, snapshot([pair(context)])}
      end do
      assert {:snooze, 900} = Worker.perform(job)
    end

    refute User.blocks?(context.source, context.target)
  end

  test "a changed collection destination prevents stale reconciliation", context do
    old_block(context)
    job = enqueue()

    with_mock Fetcher, [:passthrough],
      fetch: fn _, _ ->
        assert {:ok, _} = Worker.enqueue_peer(@peer, @peer <> "/new-blocks")
        {:ok, snapshot()}
      end do
      assert {:snooze, 30} = Worker.perform(job)
    end

    assert User.blocks?(context.source, context.target)
    assert Repo.get!(Job, job.id).args["url"] == @peer <> "/new-blocks"
  end

  test "cancellation during fetching prevents reconciliation", context do
    old_block(context)
    job = enqueue()

    with_mock Fetcher, [:passthrough],
      fetch: fn _, _ ->
        update_job(Repo.get!(Job, job.id), state: "cancelled")
        {:ok, snapshot()}
      end do
      assert {:snooze, 30} = Worker.perform(job)
    end

    assert User.blocks?(context.source, context.target)
  end

  test "actual Oban snooze acknowledgement preserves the newly stored progress" do
    job =
      enqueue() |> update_job(state: "executing", attempt: 1, attempted_at: DateTime.utc_now())

    with_mock Fetcher, [:passthrough], fetch: fn _, _ -> {:error, :temporary_fetch_failure} end do
      assert {:snooze, 60} = Worker.perform(job)
    end

    assert :ok = Oban.Engines.Basic.snooze_job(Oban.config(), job, 60)
    stored = Repo.get!(Job, job.id)
    assert stored.state == "scheduled"
    assert stored.attempt == 0
    assert stored.args["progress"]["failures"] == 1
  end

  test "unknown source resolution is bounded, rotates and never fetches local targets", context do
    job = enqueue()
    pairs = for i <- 1..5, do: {@peer <> "/users/missing-#{i}", context.target.ap_id}
    counter = start_supervised!({Agent, fn -> [] end})

    with_mocks [
      {Fetcher, [:passthrough], [fetch: fn _, _ -> {:ok, snapshot(pairs)} end]},
      {User, [:passthrough],
       [
         get_or_fetch_by_ap_id: fn id ->
           Agent.update(counter, &(&1 ++ [id]))
           {:error, :not_found}
         end
       ]}
    ] do
      assert {:snooze, _} = Worker.perform(job)
      first = Agent.get(counter, & &1)
      assert length(first) == 4
      assert Enum.all?(first, &String.starts_with?(&1, @peer <> "/users/"))
      assert {:snooze, _} = Worker.perform(job)
      assert length(Agent.get(counter, & &1)) == 8
      assert (@peer <> "/users/missing-5") in Agent.get(counter, & &1)
    end
  end

  test "two occupied node-local slots snooze without fetching" do
    job = enqueue()
    parent = self()

    tasks =
      for number <- 1..2 do
        Task.async(fn ->
          lock = {{Worker, :slot, number}, self()}
          true = :global.set_lock(lock, [node()], 0)
          send(parent, {:slot_ready, number})

          receive do
            :release -> :global.del_lock(lock, [node()])
          end
        end)
      end

    try do
      assert_receive {:slot_ready, 1}
      assert_receive {:slot_ready, 2}

      with_mock Fetcher, [:passthrough], fetch: fn _, _ -> flunk("occupied slot fetched") end do
        assert {:snooze, 30} = Worker.perform(job)
      end
    after
      for task <- tasks, do: send(task.pid, :release)
      for task <- tasks, do: Task.await(task)
    end
  end

  test "capacity bounds new peers without blocking an existing peer refresh" do
    existing = enqueue()
    now = DateTime.utc_now()

    rows =
      for number <- 1..999 do
        %{
          worker: "Pleroma.Workers.BlockSynchronizationWorker",
          queue: "background",
          state: "available",
          args: %{"peer" => "https://capacity-#{number}.example"},
          meta: %{},
          tags: [],
          priority: 0,
          attempt: 0,
          max_attempts: 6,
          scheduled_at: now,
          inserted_at: now
        }
      end

    assert {999, _} = Repo.insert_all(Job, rows)

    clear_config(Policy,
      enabled: true,
      receive: true,
      managed_origin: Endpoint.url(),
      peer_allowlist: ["*"]
    )

    assert {:error, :peer_capacity} =
             Worker.enqueue_peer(
               "https://capacity-new.example",
               "https://capacity-new.example/blocks"
             )

    assert {:ok, refreshed} = Worker.enqueue_peer(@peer, @url)
    assert refreshed.id == existing.id
    assert Repo.aggregate(Job, :count) == 1_000
  end
end

# end of block_synchronization_worker_test.exs
