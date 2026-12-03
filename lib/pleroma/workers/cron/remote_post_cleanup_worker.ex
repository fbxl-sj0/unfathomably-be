# Unfathomably BE - remote_post_cleanup_worker.ex
# Prunes expired remote cache records while preserving local interactions.
# Owns bounded cleanup progress, not federation admission or user-owned media removal.

# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.Cron.RemotePostCleanupWorker do
  @moduledoc """
  Prunes stale remote public posts that nobody local has kept alive.

  The instance keeps remote posts as a cache. For busy federated timelines this
  can grow without bound, while most old remote posts are never viewed again.
  This worker removes cached object rows and safely detachable remote activity
  envelopes. A persistent database cursor lets orphan cleanup make bounded
  progress across restarts without repeatedly scanning the beginning of the
  activities table.

  Posts are preserved when a local non-group user has interacted with them. That
  includes favourites, reactions, repeats, replies, bookmarks, notifications,
  direct addressing, and, by default, any local activity in the same thread.
  """

  use Oban.Worker, queue: "background", max_attempts: 3

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Config
  alias Pleroma.FollowingRelationship
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Workers.Cron.DatabaseCleanupLock
  alias Pleroma.Workers.Cron.RemoteActorRetention
  alias Pleroma.Workers.Cron.RetainedObjectMarker
  alias Pleroma.Workers.Cron.WorkflowRetention

  require Logger
  require Pleroma.Constants

  @default_max_age_days 365
  @default_batch_size 500
  @default_candidate_scan_limit 5_000
  @default_candidate_query_chunk_size 10
  @default_max_scan_pages 10
  @default_query_timeout_ms 15_000
  @query_checkout_buffer_ms 30_000
  @default_orphan_activity_batch_size 100
  @default_orphan_activity_scan_limit 250
  @default_orphan_activity_full_sweep_days 30
  @default_orphan_activity_continuation_delay_seconds 60
  @orphan_activity_continuation_work_multiplier 12
  @max_orphan_activity_continuation_delay_seconds 600
  @default_remote_cache_continuation_delay_seconds 30
  @default_tombstone_max_age_days 730
  @default_tombstone_batch_size 500
  @default_remote_actor_max_age_days 730
  @default_remote_actor_batch_size 50
  @max_batch_size 2_000
  @max_candidate_scan_limit 20_000
  @max_candidate_query_chunk_size 100
  @max_orphan_activity_batch_size 2_000
  @max_orphan_activity_scan_limit 5_000
  @max_tombstone_batch_size 2_000
  @seconds_per_day 86_400
  @orphan_activity_state_name "remote_orphan_activities"
  @orphan_activity_lock_name "unfathomably_remote_orphan_activities"
  @remote_post_candidate_state_name "remote_post_candidates"
  @prunable_object_types ~w(Note Article Page Question Event Audio Video Photo)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"orphan_activity_continuation" => true}}) do
    cond do
      not enabled?() or not orphan_activity_cleanup_enabled?() ->
        {:ok, 0}

      group_discussion_cleanup_active?() ->
        Logger.debug("Remote activity cleanup is yielding to group discussion cleanup")
        maybe_schedule_orphan_activity_continuation(true, 60)
        {:ok, 0}

      retention_vacuum_active?() ->
        Logger.debug("Remote activity cleanup is yielding to PostgreSQL vacuum")
        maybe_schedule_orphan_activity_continuation(true, 60)
        {:ok, 0}

      true ->
        run_orphan_cleanup_with_lock()
    end
  end

  def perform(%Oban.Job{args: %{"remote_cache_continuation" => true}}) do
    cond do
      not enabled?() or not remote_cache_continuation_enabled?() ->
        {:ok, 0}

      group_discussion_cleanup_active?() ->
        Logger.debug("Remote cache cleanup is yielding to group discussion cleanup")
        maybe_schedule_remote_cache_continuation(true, 60)
        {:ok, 0}

      orphan_activity_sweep_active?() ->
        {:ok, 0}

      retention_vacuum_active?() ->
        Logger.debug("Remote cache cleanup is yielding to PostgreSQL vacuum")
        maybe_schedule_remote_cache_continuation(true, 60)
        {:ok, 0}

      true ->
        run_remote_cache_with_lock()
    end
  end

  def perform(%Oban.Job{}) do
    cond do
      not enabled?() ->
        {:ok, 0}

      group_discussion_cleanup_active?() ->
        yield_scheduled_cleanup("Remote cleanup is yielding to group discussion cleanup")

      retention_vacuum_active?() ->
        yield_scheduled_cleanup("Remote cache cleanup is yielding to PostgreSQL vacuum")

      true ->
        run_scheduled_cleanup_with_lock()
    end
  end

  defp run_orphan_cleanup_with_lock do
    case DatabaseCleanupLock.run(&run_orphan_activity_cleanup/0) do
      {:acquired, result} ->
        result

      :busy ->
        Logger.debug("Remote activity cleanup is yielding to database cleanup")
        maybe_schedule_orphan_activity_continuation(true, 60)
        {:ok, 0}
    end
  end

  defp run_remote_cache_with_lock do
    case DatabaseCleanupLock.run(fn -> {:ok, prune_candidates()} end) do
      {:acquired, result} ->
        result

      :busy ->
        Logger.debug("Remote cache cleanup is yielding to database cleanup")
        maybe_schedule_remote_cache_continuation(true, 60)
        {:ok, 0}
    end
  end

  defp run_scheduled_cleanup_with_lock do
    case DatabaseCleanupLock.run(&run_scheduled_cleanup/0) do
      {:acquired, result} ->
        result

      :busy ->
        result = yield_scheduled_cleanup("Remote cleanup is yielding to database cleanup")
        maybe_schedule_remote_cache_continuation(true, 60)
        result
    end
  end

  defp run_scheduled_cleanup do
    if orphan_activity_cleanup_enabled?(), do: run_orphan_activity_cleanup()
    count = if orphan_activity_sweep_active?(), do: 0, else: prune_candidates()
    {:ok, count}
  end

  defp yield_scheduled_cleanup(message) do
    Logger.debug(message)

    if orphan_activity_cleanup_enabled?(),
      do: maybe_schedule_orphan_activity_continuation(true, 60)

    {:ok, 0}
  end

  @impl Oban.Worker
  def timeout(_job), do: :timer.minutes(10)

  # Autovacuum makes deleted pages reusable and must be allowed to complete.
  # Running another cold historical page at the same time can turn background
  # maintenance into user-visible pool timeouts on very large installations.
  defp retention_vacuum_active? do
    case Repo.query(
           """
           SELECT EXISTS (
             SELECT 1
             FROM pg_locks
             WHERE relation IN ('activities'::regclass, 'objects'::regclass)
               AND mode = 'ShareUpdateExclusiveLock'
               AND granted
           )
           """,
           [],
           timeout: 5_000
         ) do
      {:ok, %{rows: [[active?]]}} -> active?
      _ -> true
    end
  rescue
    _ -> true
  catch
    :exit, _reason -> true
  end

  defp group_discussion_cleanup_active? do
    Oban.Job
    |> where(
      [job],
      job.worker == "Pleroma.Workers.Cron.GroupDiscussionCleanupWorker" and
        job.state == "executing"
    )
    |> Repo.exists?()
  rescue
    _ -> true
  catch
    :exit, _reason -> true
  end

  defp prune_candidates do
    {count, continue_candidate_scan?} =
      prune_candidate_batch(
        cutoff(),
        batch_size(),
        keep_threads_with_local_activity?(),
        keep_direct_or_mentioned?()
      )

    tombstone_count = prune_stale_remote_tombstones()

    if tombstone_count > 0,
      do: Logger.info("Remote post cleanup pruned #{tombstone_count} old remote Tombstones")

    stale_actor_count = prune_stale_remote_actors()

    if stale_actor_count > 0,
      do: Logger.info("Remote post cleanup hid #{stale_actor_count} stale remote actors")

    maybe_schedule_remote_cache_continuation(
      continue_candidate_scan? or tombstone_count >= tombstone_batch_size() or
        stale_actor_count >= remote_actor_batch_size()
    )

    count
  end

  defp prune_candidate_batch(cutoff, batch_size, keep_threads?, keep_direct?) do
    case candidate_objects(cutoff, batch_size, keep_threads?, keep_direct?) do
      {:ok, object_ids, scanned_count, cursor, continue?} ->
        count = object_ids |> objects_by_ids() |> Enum.reduce(0, &safely_prune_object/2)
        if count > 0, do: prune_unused_hashtags()

        Logger.info(
          "Remote post cleanup pruned #{count} objects after scanning #{scanned_count} old remote candidates"
        )

        case save_remote_post_candidate_cursor(cursor) do
          :ok ->
            {count, continue?}

          {:error, reason} ->
            Logger.warning("Remote post cleanup could not save its cursor: #{inspect(reason)}")
            {count, true}
        end

      {:error, reason} ->
        Logger.warning("Remote post cleanup skipped after query failure: #{inspect(reason)}")
        {0, true}
    end
  end

  defp safely_prune_object(object, count) do
    prune_object(object, count)
  rescue
    error ->
      Logger.warning(
        "Remote post cleanup skipped object #{object.id}: #{Exception.message(error)}"
      )

      count
  catch
    kind, reason ->
      Logger.warning(
        "Remote post cleanup skipped object #{object.id}: #{inspect({kind, reason})}"
      )

      count
  end

  defp prune_object(%Object{} = object, count) do
    if WorkflowRetention.object_referenced?(object, timeout: query_timeout_ms()) do
      RetainedObjectMarker.touch([object.id])
      count
    else
      do_prune_object(object, count)
    end
  end

  defp do_prune_object(%Object{} = object, count) do
    object_ap_id = object.data["id"]

    case Object.prune(object) do
      {:ok, _object} ->
        prune_remote_activities_for_object(object_ap_id)
        count + 1

      error ->
        Logger.warning(
          "Could not prune stale remote object #{inspect(object.data["id"])}: #{inspect(error)}"
        )

        count
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.warning(
        "Could not prune stale remote object #{inspect(object.data["id"])}: #{inspect(error)}"
      )

      count
  catch
    :exit, reason ->
      Logger.warning(
        "Could not prune stale remote object #{inspect(object.data["id"])}: #{inspect({:exit, reason})}"
      )

      count
  end

  # Object.prune/1 intentionally operates only on the cached object row. Once
  # the janitor has proved that a remote object is safe to discard, retaining
  # old remote envelopes for that missing object provides no refetch value and
  # multiplies storage through every activities index. Dependencies are checked
  # again here so a bookmark, notification, report, or local interaction wins a
  # race with cleanup.
  defp prune_remote_activities_for_object(object_ap_id) when is_binary(object_ap_id) do
    sql = """
    WITH candidates AS MATERIALIZED (
      SELECT orphan_activity.id
      FROM activities AS orphan_activity
      WHERE orphan_activity.local = false
        AND jsonb_typeof(orphan_activity.data->'object') = 'string'
        AND associated_object_id(orphan_activity.data) = $1
        AND #{orphan_activity_prunable_sql()}
      ORDER BY orphan_activity.id
      LIMIT $2
    )
    SELECT id::text FROM candidates
    """

    case safe_repo_query(sql, [object_ap_id, orphan_activity_batch_size()]) do
      {:ok, %{rows: rows}} when rows != [] ->
        count = delete_orphan_activity_ids(Enum.map(rows, &List.first/1))

        Logger.debug(
          "Remote post cleanup removed #{count} remote activities for pruned object #{inspect(object_ap_id)}"
        )

        count

      {:ok, _result} ->
        0

      {:error, reason} ->
        Logger.warning(
          "Remote post cleanup could not remove activities for #{inspect(object_ap_id)}: #{inspect(reason)}"
        )

        0
    end
  end

  defp prune_remote_activities_for_object(_), do: 0

  defp run_orphan_activity_cleanup do
    started_at = System.monotonic_time()

    case prune_orphaned_activity_page() do
      {:ok, deleted_count, scanned_count, continue?} ->
        if deleted_count > 0 do
          Logger.info(
            "Remote activity cleanup removed #{deleted_count} orphaned activities after checking #{scanned_count} candidates"
          )
        end

        maybe_schedule_orphan_activity_continuation(
          continue?,
          measured_orphan_activity_continuation_delay_seconds(started_at)
        )

        {:ok, deleted_count}

      {:locked} ->
        maybe_schedule_orphan_activity_continuation(true)
        {:ok, 0}

      {:error, reason} ->
        Logger.warning("Remote activity cleanup skipped after query failure: #{inspect(reason)}")
        maybe_schedule_orphan_activity_continuation(true, 60)
        {:ok, 0}
    end
  end

  defp prune_orphaned_activity_page do
    statement_timeout_ms = query_timeout_ms()

    transaction_result =
      Repo.transaction(
        fn ->
          # Let PostgreSQL cancel and roll back a slow page before DBConnection
          # kills the socket. The cursor and deletions remain one transaction.
          Repo.query!("SELECT set_config('statement_timeout', $1, true)", [
            Integer.to_string(statement_timeout_ms)
          ])

          case Repo.query!(
                 "SELECT pg_try_advisory_xact_lock(hashtext($1))",
                 [@orphan_activity_lock_name]
               ).rows do
            [[true]] -> prune_locked_orphaned_activity_page()
            _ -> {:locked}
          end
        end,
        timeout: statement_timeout_ms + @query_checkout_buffer_ms
      )

    case transaction_result do
      {:ok, result} -> result
      {:error, :orphan_activity_rows_busy} -> {:locked}
      {:error, reason} -> {:error, reason}
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, error}
  catch
    :exit, reason -> {:error, {:exit, reason}}
  end

  defp prune_locked_orphaned_activity_page do
    ensure_orphan_activity_state()
    maybe_start_periodic_orphan_activity_sweep()

    [cursor, full_sweep, _cycle_scanned, cycle_deleted] =
      Repo.query!(
        """
        SELECT cursor, full_sweep, cycle_scanned, cycle_deleted
        FROM janitor_states
        WHERE name = $1
        FOR UPDATE
        """,
        [@orphan_activity_state_name]
      ).rows
      |> List.first()

    candidates = orphan_activity_candidates(cursor)

    case candidates do
      [] ->
        finish_orphan_activity_cycle(full_sweep, cycle_deleted)

      candidates ->
        {processed_candidates, orphan_ids} =
          take_orphan_activity_batch(candidates, orphan_activity_batch_size())

        deleted_count = delete_orphan_activity_ids(orphan_ids)
        processed_count = length(processed_candidates)

        [last_processed_id, _activity_ap_id, _object_ap_id, _prunable] =
          List.last(processed_candidates)

        Repo.query!(
          """
          UPDATE janitor_states
          SET cursor = $2,
              cycle_scanned = cycle_scanned + $3,
              cycle_deleted = cycle_deleted + $4,
              updated_at = NOW()
          WHERE name = $1
          """,
          [
            @orphan_activity_state_name,
            last_processed_id,
            processed_count,
            deleted_count
          ]
        )

        {:ok, deleted_count, processed_count, true}
    end
  end

  defp ensure_orphan_activity_state do
    Repo.query!(
      """
      INSERT INTO janitor_states (
        name,
        cursor,
        full_sweep,
        cycle_scanned,
        cycle_deleted,
        cycle_started_at,
        inserted_at,
        updated_at
      )
      VALUES ($1, NULL, true, 0, 0, NOW(), NOW(), NOW())
      ON CONFLICT (name) DO NOTHING
      """,
      [@orphan_activity_state_name]
    )
  end

  defp maybe_start_periodic_orphan_activity_sweep do
    Repo.query!(
      """
      UPDATE janitor_states
      SET cursor = NULL,
          full_sweep = true,
          cycle_scanned = 0,
          cycle_deleted = 0,
          cycle_started_at = NOW(),
          updated_at = NOW()
      WHERE name = $1
        AND full_sweep = false
        AND (
          last_full_sweep_at IS NULL
          OR last_full_sweep_at < NOW() - make_interval(days => $2::integer)
        )
      """,
      [@orphan_activity_state_name, orphan_activity_full_sweep_days()]
    )
  end

  defp orphan_activity_candidates(cursor) do
    sql = """
    SELECT orphan_activity.id::text,
           orphan_activity.data->>'id',
           orphan_activity.data->>'object',
           (#{orphan_activity_prunable_sql()}) AS prunable
    FROM activities AS orphan_activity
    WHERE orphan_activity.local = false
      AND jsonb_typeof(orphan_activity.data->'object') = 'string'
      AND orphan_activity.inserted_at < $1
      AND ($2::text IS NULL OR orphan_activity.id > $2::uuid)
    ORDER BY orphan_activity.id
    LIMIT $3
    """

    Repo.query!(sql, [cutoff(), cursor, orphan_activity_scan_limit()]).rows
  end

  defp orphan_activity_prunable_sql do
    """
    NOT EXISTS (
      SELECT 1
      FROM objects AS target_object
      WHERE target_object.data->>'id' = orphan_activity.data->>'object'
    )
    AND NOT EXISTS (
      SELECT 1
      FROM activities AS target_activity
      WHERE target_activity.data->>'id' = orphan_activity.data->>'object'
    )
    AND NOT EXISTS (
      SELECT 1
      FROM users AS target_actor
      WHERE target_actor.ap_id = orphan_activity.data->>'object'
    )
    AND NOT EXISTS (
      SELECT 1 FROM bookmarks
      WHERE bookmarks.activity_id = orphan_activity.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM notifications
      WHERE notifications.activity_id = orphan_activity.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM report_notes
      WHERE report_notes.activity_id = orphan_activity.id
    )
    AND NOT EXISTS (
      SELECT 1
      FROM janitor_local_references AS local_reference
      WHERE local_reference.reference = orphan_activity.data->>'id'
         OR local_reference.reference = orphan_activity.data->>'object'
    )
    """
  end

  defp take_orphan_activity_batch(candidates, batch_size) do
    candidates
    |> Enum.reduce_while({[], [], 0}, &take_orphan_candidate(&1, &2, batch_size))
    |> then(fn {processed, orphan_ids, _count} ->
      {Enum.reverse(processed), Enum.reverse(orphan_ids)}
    end)
  end

  defp take_orphan_candidate(
         [id, _activity_ap_id, _object_ap_id, prunable] = candidate,
         {processed, orphan_ids, orphan_count},
         batch_size
       ) do
    processed = [candidate | processed]

    {orphan_ids, orphan_count} =
      if prunable, do: {[id | orphan_ids], orphan_count + 1}, else: {orphan_ids, orphan_count}

    result = {processed, orphan_ids, orphan_count}
    if prunable and orphan_count >= batch_size, do: {:halt, result}, else: {:cont, result}
  end

  defp delete_orphan_activity_ids([]), do: 0

  defp delete_orphan_activity_ids(orphan_ids) do
    # Candidate selection can predate a schedule or library insertion. Retain
    # their envelopes even when an older janitor has already lost the object.
    orphan_ids =
      WorkflowRetention.unreferenced_activity_ids(orphan_ids, timeout: query_timeout_ms())

    # The visibility trigger decrements one counter per Create actor host.
    # Claim the activity rows first and then those counters, in stable order.
    # Both sets use SKIP LOCKED, so a busy writer defers the complete page
    # without moving its cursor or waiting long enough to cancel the statement.
    sql = """
    WITH eligible AS MATERIALIZED (
      SELECT orphan_activity.id
      FROM activities AS orphan_activity
      WHERE orphan_activity.id IN (
        SELECT orphan_id::uuid
        FROM unnest($1::text[]) AS orphan_id
      )
        AND orphan_activity.local = false
        AND jsonb_typeof(orphan_activity.data->'object') = 'string'
        AND #{orphan_activity_prunable_sql()}
    ),
    claimed_activities AS MATERIALIZED (
      SELECT orphan_activity.id,
        CASE WHEN orphan_activity.data->>'type' = 'Create'
          THEN split_part(orphan_activity.actor, '/', 3)
        END AS counter_instance
      FROM activities AS orphan_activity
      JOIN eligible USING (id)
      WHERE orphan_activity.local = false
        AND jsonb_typeof(orphan_activity.data->'object') = 'string'
        AND #{orphan_activity_prunable_sql()}
      ORDER BY orphan_activity.id
      FOR UPDATE OF orphan_activity SKIP LOCKED
    ),
    existing_counters AS MATERIALIZED (
      SELECT counters.instance
      FROM counter_cache AS counters
      WHERE counters.instance IN (SELECT counter_instance FROM claimed_activities)
    ),
    claimed_counters AS MATERIALIZED (
      SELECT counters.instance
      FROM counter_cache AS counters
      JOIN existing_counters USING (instance)
      ORDER BY counters.instance
      FOR NO KEY UPDATE OF counters SKIP LOCKED
    ),
    admission AS MATERIALIZED (
      SELECT
        (SELECT count(*) FROM eligible) = (SELECT count(*) FROM claimed_activities)
        AND
        (SELECT count(*) FROM existing_counters) = (SELECT count(*) FROM claimed_counters)
        AS ready
    ),
    removed AS (
      DELETE FROM activities AS orphan_activity
      USING claimed_activities, admission
      WHERE orphan_activity.id = claimed_activities.id AND admission.ready
      RETURNING orphan_activity.id
    )
    SELECT ready, (SELECT count(*) FROM removed) FROM admission
    """

    case Repo.query!(sql, [orphan_ids]).rows do
      [[true, deleted_count]] -> deleted_count
      [[false, 0]] -> Repo.rollback(:orphan_activity_rows_busy)
    end
  end

  defp finish_orphan_activity_cycle(_full_sweep, cycle_deleted) when cycle_deleted > 0 do
    Repo.query!(
      """
      UPDATE janitor_states
      SET cursor = NULL,
          full_sweep = true,
          cycle_scanned = 0,
          cycle_deleted = 0,
          cycle_started_at = NOW(),
          completed_at = NOW(),
          updated_at = NOW()
      WHERE name = $1
      """,
      [@orphan_activity_state_name]
    )

    {:ok, 0, 0, true}
  end

  defp finish_orphan_activity_cycle(full_sweep, _cycle_deleted) do
    Repo.query!(
      """
      UPDATE janitor_states
      SET full_sweep = false,
          last_full_sweep_at = CASE WHEN $2 THEN NOW() ELSE last_full_sweep_at END,
          completed_at = NOW(),
          updated_at = NOW()
      WHERE name = $1
      """,
      [@orphan_activity_state_name, full_sweep]
    )

    {:ok, 0, 0, false}
  end

  defp maybe_schedule_orphan_activity_continuation(continue?, delay_seconds \\ nil)

  defp maybe_schedule_orphan_activity_continuation(false, _delay_seconds), do: :ok

  defp maybe_schedule_orphan_activity_continuation(true, delay_seconds) do
    if orphan_activity_continuation_enabled?() do
      delay_seconds = delay_seconds || configured_orphan_activity_continuation_delay_seconds()

      job =
        __MODULE__.new(
          %{"orphan_activity_continuation" => true},
          schedule_in: delay_seconds,
          unique: [
            period: max(60, delay_seconds * 4),
            states: [:available, :scheduled, :retryable]
          ]
        )

      case Oban.insert(job) do
        {:ok, _job} ->
          :ok

        {:error, reason} ->
          Logger.warning("Could not continue remote activity cleanup: #{inspect(reason)}")
      end
    end
  end

  @doc false
  def orphan_activity_continuation_delay_seconds(elapsed_ms, configured_delay_seconds)
      when is_integer(elapsed_ms) and elapsed_ms >= 0 and is_integer(configured_delay_seconds) and
             configured_delay_seconds >= 1 do
    # Backlog cleanup must remain subordinate to live API and federation work.
    # Waiting twelve times as long as the preceding database page caps sustained
    # janitor activity below one thirteenth of wall-clock time without requiring
    # installation-specific guesses about table size or storage performance.
    measured_delay_seconds =
      div(elapsed_ms * @orphan_activity_continuation_work_multiplier + 999, 1_000)

    configured_delay_seconds
    |> max(measured_delay_seconds)
    |> min(@max_orphan_activity_continuation_delay_seconds)
  end

  defp measured_orphan_activity_continuation_delay_seconds(started_at) do
    elapsed_ms =
      System.monotonic_time()
      |> Kernel.-(started_at)
      |> System.convert_time_unit(:native, :millisecond)

    orphan_activity_continuation_delay_seconds(
      elapsed_ms,
      configured_orphan_activity_continuation_delay_seconds()
    )
  end

  defp maybe_schedule_remote_cache_continuation(continue?, delay_seconds \\ nil)

  defp maybe_schedule_remote_cache_continuation(false, _delay_seconds), do: :ok

  defp maybe_schedule_remote_cache_continuation(true, delay_seconds) do
    if remote_cache_continuation_enabled?() and not orphan_activity_sweep_active?() do
      delay_seconds = delay_seconds || remote_cache_continuation_delay_seconds()

      job =
        __MODULE__.new(
          %{"remote_cache_continuation" => true},
          schedule_in: delay_seconds,
          unique: [
            period: max(120, delay_seconds * 4),
            states: [:available, :scheduled, :retryable]
          ]
        )

      case Oban.insert(job) do
        {:ok, _job} ->
          :ok

        {:error, reason} ->
          Logger.warning("Could not continue remote cache cleanup: #{inspect(reason)}")
      end
    end
  end

  # The old object, Tombstone, and actor lanes wait until the historical
  # activity sweep is idle. Both the hourly root and continuation jobs use
  # this guard so retries cannot make the two historical scans compete for
  # the same database connections, large tables, and storage bandwidth.
  defp orphan_activity_sweep_active? do
    if orphan_activity_cleanup_enabled?() do
      case Repo.query(
             "SELECT full_sweep FROM janitor_states WHERE name = $1",
             [@orphan_activity_state_name],
             timeout: 5_000
           ) do
        {:ok, %{rows: [[active?]]}} -> active?
        {:ok, %{rows: []}} -> false
        _ -> true
      end
    else
      false
    end
  rescue
    _ -> true
  catch
    :exit, _reason -> true
  end

  defp prune_stale_remote_tombstones do
    if tombstone_cleanup_enabled?() do
      sql = """
      SELECT tombstone.id
      FROM objects AS tombstone
      WHERE tombstone.data->>'type' = 'Tombstone'
        AND tombstone.updated_at < $1
        AND ap_id_host(tombstone.data->>'id') IS NOT NULL
        AND ap_id_host(tombstone.data->>'id') <> $2
        AND NOT EXISTS (
          SELECT 1 FROM deliveries
          WHERE deliveries.object_id = tombstone.id
        )
        AND NOT EXISTS (
          SELECT 1
          FROM activities AS local_activity
          WHERE local_activity.local = true
            AND associated_object_id(local_activity.data) = tombstone.data->>'id'
        )
        AND NOT EXISTS (
          SELECT 1
          FROM objects AS local_object
          JOIN users AS local_actor
            ON local_actor.local = true
           AND local_actor.ap_id = local_object.data->>'actor'
          WHERE local_object.data->>'inReplyTo' = tombstone.data->>'id'
             OR local_object.data->>'quoteUrl' = tombstone.data->>'id'
             OR local_object.data->>'quoteUri' = tombstone.data->>'id'
        )
      ORDER BY tombstone.updated_at, tombstone.id
      LIMIT $3
      """

      prune_tombstone_candidates(sql)
    else
      0
    end
  end

  defp prune_tombstone_candidates(sql) do
    case safe_repo_query(sql, [
           tombstone_cleanup_cutoff(),
           Pleroma.Web.Endpoint.host(),
           tombstone_batch_size()
         ]) do
      {:ok, %{rows: rows}} ->
        rows
        |> Enum.map(fn [id] -> id end)
        |> objects_by_ids()
        |> Enum.reduce(0, &safely_prune_object/2)

      {:error, reason} ->
        Logger.warning("Remote Tombstone cleanup skipped after query failure: #{inspect(reason)}")
        0
    end
  end

  defp candidate_objects(cutoff, batch_size, keep_threads?, keep_direct?) do
    with {:ok, cursor} <- load_remote_post_candidate_cursor(cutoff) do
      collect_candidate_objects(
        cutoff,
        batch_size,
        keep_threads?,
        keep_direct?,
        cursor,
        [],
        0,
        max_scan_pages()
      )
    end
  end

  defp load_remote_post_candidate_cursor(cutoff) do
    case Repo.query("SELECT cursor FROM janitor_states WHERE name = $1", [
           @remote_post_candidate_state_name
         ]) do
      {:ok, %{rows: [[nil]]}} ->
        {:ok, nil}

      {:ok, %{rows: []}} ->
        {:ok, nil}

      {:ok, %{rows: [[encoded_cursor]]}} ->
        decode_remote_post_candidate_cursor(encoded_cursor, cutoff)

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp decode_remote_post_candidate_cursor(encoded_cursor, cutoff) do
    result =
      with {:ok, [id, timestamp]} when is_binary(id) and is_binary(timestamp) <-
             Jason.decode(encoded_cursor),
           {:ok, id} <- Ecto.Type.cast(Object.__schema__(:type, :id), id),
           {:ok, updated_at} <- NaiveDateTime.from_iso8601(timestamp),
           :lt <- NaiveDateTime.compare(updated_at, cutoff) do
        {:ok, {id, updated_at}}
      else
        _ -> :invalid
      end

    if result == :invalid do
      Logger.warning("Remote post cleanup is resetting an invalid candidate cursor")
      {:ok, nil}
    else
      result
    end
  end

  defp save_remote_post_candidate_cursor(cursor) do
    encoded_cursor =
      case cursor do
        nil -> nil
        {id, updated_at} -> Jason.encode!([id, NaiveDateTime.to_iso8601(updated_at)])
      end

    case Repo.query(
           """
           INSERT INTO janitor_states (name, cursor, full_sweep, inserted_at, updated_at)
           VALUES ($1, $2, false, NOW(), NOW())
           ON CONFLICT (name) DO UPDATE
           SET cursor = EXCLUDED.cursor,
               completed_at = CASE
                 WHEN EXCLUDED.cursor IS NULL THEN NOW()
                 ELSE janitor_states.completed_at
               END,
               updated_at = NOW()
           """,
           [@remote_post_candidate_state_name, encoded_cursor]
         ) do
      {:ok, _result} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp collect_candidate_objects(_, _, _, _, cursor, objects, scanned_count, 0) do
    {:ok, Enum.reverse(objects), scanned_count, cursor, true}
  end

  defp collect_candidate_objects(_, batch_size, _, _, cursor, objects, scanned_count, _)
       when length(objects) >= batch_size do
    {:ok, Enum.reverse(objects), scanned_count, cursor, true}
  end

  defp collect_candidate_objects(
         cutoff,
         batch_size,
         keep_threads?,
         keep_direct?,
         after_cursor,
         objects,
         scanned_count,
         pages_left
       ) do
    case candidate_object_rows(cutoff, after_cursor) do
      {:ok, []} ->
        {:ok, Enum.reverse(objects), scanned_count, nil, false}

      {:ok, object_rows} ->
        remaining_count = batch_size - length(objects)

        page_result =
          candidate_page_object_ids(
            object_rows,
            cutoff,
            remaining_count,
            keep_threads?,
            keep_direct?
          )

        case page_result do
          {:ok, page_object_ids, scanned_rows} ->
            mark_retained_candidates(Enum.map(scanned_rows, &elem(&1, 0)), page_object_ids)

            collect_candidate_objects(
              cutoff,
              batch_size,
              keep_threads?,
              keep_direct?,
              List.last(scanned_rows),
              Enum.reverse(page_object_ids) ++ objects,
              scanned_count + length(scanned_rows),
              pages_left - 1
            )

          {:error, reason} ->
            {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  # The protection query is deliberately rich because it must not prune posts
  # retained by any local interaction. Run bounded slices of a candidate page
  # so a cold scan cannot hold one database connection for the full timeout.
  defp candidate_page_object_ids(
         object_rows,
         cutoff,
         remaining_count,
         keep_threads?,
         keep_direct?
       ) do
    object_rows
    |> Enum.chunk_every(candidate_query_chunk_size())
    |> Enum.reduce_while({:ok, [], []}, fn row_chunk, {:ok, selected_ids, scanned_rows} ->
      chunk_ids = Enum.map(row_chunk, &elem(&1, 0))

      case candidate_chunk_object_ids(
             chunk_ids,
             cutoff,
             length(chunk_ids),
             keep_threads?,
             keep_direct?
           ) do
        {:ok, prunable_ids} ->
          prunable_set = MapSet.new(prunable_ids)
          ordered_ids = Enum.filter(chunk_ids, &MapSet.member?(prunable_set, &1))
          remaining = remaining_count - length(selected_ids)
          chosen_ids = Enum.take(ordered_ids, remaining)

          processed_rows = processed_candidate_rows(row_chunk, ordered_ids, chosen_ids, remaining)

          result = {:ok, selected_ids ++ chosen_ids, scanned_rows ++ processed_rows}

          candidate_scan_step(
            result,
            length(selected_ids) + length(chosen_ids) >= remaining_count
          )

        {:error, reason} ->
          {:halt, {:error, reason}}
      end
    end)
  end

  defp candidate_scan_step(result, true), do: {:halt, result}
  defp candidate_scan_step(result, false), do: {:cont, result}

  defp processed_candidate_rows(row_chunk, ordered_ids, chosen_ids, remaining) do
    if length(ordered_ids) > remaining do
      last_chosen_id = List.last(chosen_ids)
      {prefix, _rest} = Enum.split_while(row_chunk, fn {id, _} -> id != last_chosen_id end)
      prefix ++ [Enum.at(row_chunk, length(prefix))]
    else
      row_chunk
    end
  end

  defp candidate_chunk_object_ids(
         _object_ids,
         _cutoff,
         remaining_count,
         _keep_threads?,
         _keep_direct?
       )
       when remaining_count <= 0,
       do: {:ok, []}

  defp candidate_chunk_object_ids([], _cutoff, _remaining_count, _keep_threads?, _keep_direct?),
    do: {:ok, []}

  defp candidate_chunk_object_ids(
         object_ids,
         cutoff,
         remaining_count,
         keep_threads?,
         keep_direct?
       ) do
    result =
      object_ids
      |> candidates_query(cutoff, remaining_count, keep_threads?, keep_direct?)
      |> safe_repo_all()

    case result do
      {:error, _reason} when length(object_ids) > 1 ->
        {left_ids, right_ids} = Enum.split(object_ids, div(length(object_ids), 2))

        Logger.debug(
          "Remote post cleanup is splitting a slow candidate query of #{length(object_ids)} objects"
        )

        with {:ok, left_candidates} <-
               candidate_chunk_object_ids(
                 left_ids,
                 cutoff,
                 remaining_count,
                 keep_threads?,
                 keep_direct?
               ),
             right_remaining = remaining_count - length(left_candidates),
             {:ok, right_candidates} <-
               candidate_chunk_object_ids(
                 right_ids,
                 cutoff,
                 right_remaining,
                 keep_threads?,
                 keep_direct?
               ) do
          {:ok, left_candidates ++ right_candidates}
        end

      result ->
        result
    end
  end

  defp candidate_object_rows(cutoff, after_cursor) do
    query =
      Object
      |> maybe_after_object_cursor(after_cursor)

    query
    |> where([object], object.inserted_at < ^cutoff)
    |> where([object], object.updated_at < ^cutoff)
    |> where(
      [object],
      fragment("?->>'type' = ANY (?::text[])", object.data, ^@prunable_object_types)
    )
    |> order_by([object], asc: object.updated_at, asc: object.id)
    |> limit(^candidate_scan_limit())
    |> select([object], {object.id, object.updated_at})
    |> safe_repo_all()
  end

  defp maybe_after_object_cursor(query, nil), do: query

  defp maybe_after_object_cursor(query, {after_id, after_updated_at}) do
    where(
      query,
      [object],
      object.updated_at > ^after_updated_at or
        (object.updated_at == ^after_updated_at and object.id > ^after_id)
    )
  end

  defp candidates_query(object_ids, cutoff, batch_size, keep_threads?, keep_direct?) do
    Object
    |> where([object], object.id in ^object_ids)
    |> join(:inner, [object], activity in Activity,
      on:
        fragment(
          "associated_object_id(?) = ?->>'id'",
          activity.data,
          object.data
        )
    )
    |> where([_object, activity], activity.local == false)
    |> where([_object, activity], activity.inserted_at < ^cutoff)
    |> where([_object, activity], fragment("?->>'type' = 'Create'", activity.data))
    |> where(^public_remote_post?())
    |> where(^not_authored_by_local_user?())
    |> where(^no_local_user_activity?(keep_threads?))
    |> where(^no_local_bookmark?(keep_threads?))
    |> WorkflowRetention.protect_objects(timeout: query_timeout_ms())
    |> maybe_keep_direct_or_mentioned(keep_direct?)
    |> distinct([object, _activity], object.id)
    |> order_by([object, _activity], asc: object.id)
    |> limit(^batch_size)
    |> select([object, _activity], object.id)
  end

  defp objects_by_ids([]), do: []

  defp objects_by_ids(object_ids) do
    Object
    |> where([object], object.id in ^object_ids)
    |> Repo.all(timeout: query_timeout_ms())
  end

  defp mark_retained_candidates(scanned_ids, prunable_ids) do
    RetainedObjectMarker.touch(scanned_ids -- prunable_ids)
  end

  defp maybe_keep_direct_or_mentioned(query, true) do
    query
    |> where(^not_addressed_to_local_user?())
    |> where(^no_local_notification?())
  end

  defp maybe_keep_direct_or_mentioned(query, _), do: query

  defp public_remote_post? do
    public = Pleroma.Constants.as_public()

    dynamic(
      [object, activity],
      fragment(
        """
        (?->'to') \\? ?
        OR (?->'cc') \\? ?
        OR (?->'to') \\? ?
        OR (?->'cc') \\? ?
        """,
        object.data,
        ^public,
        object.data,
        ^public,
        activity.data,
        ^public,
        activity.data,
        ^public
      )
    )
  end

  defp not_authored_by_local_user? do
    dynamic(
      [object, _activity],
      fragment(
        """
        NOT EXISTS (
          SELECT 1
          FROM users AS object_actor
          WHERE object_actor.local = true
            AND object_actor.ap_id = ?->>'actor'
        )
        """,
        object.data
      )
    )
  end

  defp no_local_user_activity?(true) do
    dynamic(
      [object, _activity],
      fragment(
        """
        NOT EXISTS (
          SELECT 1
          FROM janitor_local_references AS local_reference
          LEFT JOIN activities AS local_activity
            ON local_reference.source_kind = 'a'
            AND local_activity.id::text = local_reference.source_id
          LEFT JOIN objects AS local_object
            ON local_reference.source_kind = 'o'
            AND local_object.id::text = local_reference.source_id
          JOIN users AS local_user
            ON local_user.ap_id = COALESCE(local_activity.actor, local_object.data->>'actor')
          WHERE local_reference.reference = ?->>'id'
            AND local_user.local = true
            AND COALESCE(local_user.actor_type, 'Person') <> 'Group'
        )
        AND (
          ?->>'context' IS NULL
          OR NOT EXISTS (
            SELECT 1
            FROM activities AS local_context_activity
            JOIN users AS local_context_user
              ON local_context_user.ap_id = local_context_activity.actor
            WHERE local_context_activity.local = true
              AND local_context_user.local = true
              AND COALESCE(local_context_user.actor_type, 'Person') <> 'Group'
              AND local_context_activity.data->>'context' = ?->>'context'
          )
        )
        """,
        object.data,
        object.data,
        object.data
      )
    )
  end

  defp no_local_user_activity?(_) do
    dynamic(
      [object, _activity],
      fragment(
        """
        NOT EXISTS (
          SELECT 1
          FROM janitor_local_references AS local_reference
          LEFT JOIN activities AS local_activity
            ON local_reference.source_kind = 'a'
            AND local_activity.id::text = local_reference.source_id
          LEFT JOIN objects AS local_object
            ON local_reference.source_kind = 'o'
            AND local_object.id::text = local_reference.source_id
          JOIN users AS local_user
            ON local_user.ap_id = COALESCE(local_activity.actor, local_object.data->>'actor')
          WHERE local_reference.reference = ?->>'id'
            AND local_user.local = true
            AND COALESCE(local_user.actor_type, 'Person') <> 'Group'
        )
        """,
        object.data
      )
    )
  end

  defp no_local_bookmark?(true) do
    dynamic(
      [object, activity],
      fragment(
        """
        NOT EXISTS (
          SELECT 1
          FROM bookmarks AS bookmark
          JOIN users AS bookmark_user ON bookmark_user.id = bookmark.user_id
          JOIN activities AS bookmarked_activity ON bookmarked_activity.id = bookmark.activity_id
          WHERE bookmark_user.local = true
            AND (
              bookmark.activity_id = ?
              OR (
                ?->>'context' IS NOT NULL
                AND bookmarked_activity.data->>'context' = ?->>'context'
              )
            )
        )
        """,
        activity.id,
        object.data,
        object.data
      )
    )
  end

  defp no_local_bookmark?(_) do
    dynamic(
      [_object, activity],
      fragment(
        """
        NOT EXISTS (
          SELECT 1
          FROM bookmarks AS bookmark
          JOIN users AS bookmark_user ON bookmark_user.id = bookmark.user_id
          WHERE bookmark.activity_id = ?
            AND bookmark_user.local = true
        )
        """,
        activity.id
      )
    )
  end

  defp not_addressed_to_local_user? do
    dynamic(
      [object, activity],
      fragment(
        """
        NOT EXISTS (
          SELECT 1
          FROM users AS local_user
          WHERE local_user.local = true
            AND COALESCE(local_user.actor_type, 'Person') <> 'Group'
            AND (
              (?->'to') \\? local_user.ap_id
              OR (?->'cc') \\? local_user.ap_id
              OR (?->'bto') \\? local_user.ap_id
              OR (?->'bcc') \\? local_user.ap_id
              OR (?->'to') \\? local_user.ap_id
              OR (?->'cc') \\? local_user.ap_id
              OR (?->'bto') \\? local_user.ap_id
              OR (?->'bcc') \\? local_user.ap_id
            )
        )
        """,
        object.data,
        object.data,
        object.data,
        object.data,
        activity.data,
        activity.data,
        activity.data,
        activity.data
      )
    )
  end

  defp no_local_notification? do
    dynamic(
      [_object, activity],
      fragment(
        """
        NOT EXISTS (
          SELECT 1
          FROM notifications AS notification
          JOIN users AS notification_user ON notification_user.id = notification.user_id
          WHERE notification.activity_id = ?
            AND notification_user.local = true
        )
        """,
        activity.id
      )
    )
  end

  defp prune_unused_hashtags do
    case safe_repo_query(
           """
           DELETE FROM hashtags AS hashtag
           WHERE NOT EXISTS (
             SELECT 1
             FROM hashtags_objects AS hashtag_object
             WHERE hashtag.id = hashtag_object.hashtag_id
           )
           """,
           []
         ) do
      {:ok, _result} ->
        :ok

      {:error, reason} ->
        Logger.warning("Could not prune unused hashtags: #{inspect(reason)}")
    end
  end

  defp prune_stale_remote_actors do
    if remote_actor_cleanup_enabled?() do
      cutoff = remote_actor_cleanup_cutoff()

      cutoff
      |> stale_remote_actor_ids()
      |> case do
        {:ok, user_ids} ->
          hide_stale_remote_actors(user_ids, cutoff)

        {:error, reason} ->
          Logger.warning("Remote actor cleanup skipped after query failure: #{inspect(reason)}")
          0
      end
    else
      0
    end
  end

  defp stale_remote_actor_ids(cutoff, ap_id \\ nil) do
    sql = """
    SELECT remote_user.id
    FROM users AS remote_user
    WHERE remote_user.local = false
      AND ($4::text IS NULL OR remote_user.ap_id = $4)
      AND remote_user.is_active = true
      AND COALESCE(remote_user.invisible, false) = false
      AND remote_user.updated_at < $1
      AND (
        remote_user.last_refreshed_at IS NULL
        OR remote_user.last_refreshed_at < $1
      )
      AND (
        remote_user.last_status_at IS NULL
        OR remote_user.last_status_at < $1
      )
      AND NOT EXISTS (
        SELECT 1 FROM activities AS retained_activity
        WHERE retained_activity.actor = remote_user.ap_id
      )
      AND NOT EXISTS (
        SELECT 1 FROM objects AS retained_object
        WHERE (retained_object.data->>'type') IS DISTINCT FROM 'Tombstone'
          AND (
            ('[]'::jsonb
              || COALESCE(retained_object.data->'actor', '[]'::jsonb)
              || COALESCE(retained_object.data->'attributedTo', '[]'::jsonb)
              || COALESCE(retained_object.data->'owner', '[]'::jsonb)
              || COALESCE(retained_object.data->'audience', '[]'::jsonb))
              @> jsonb_build_array(remote_user.ap_id)
            OR
            ('[]'::jsonb
              || COALESCE(retained_object.data->'actor', '[]'::jsonb)
              || COALESCE(retained_object.data->'attributedTo', '[]'::jsonb)
              || COALESCE(retained_object.data->'owner', '[]'::jsonb)
              || COALESCE(retained_object.data->'audience', '[]'::jsonb))
              @> jsonb_build_array(jsonb_build_object('id', remote_user.ap_id))
          )
      )
      AND NOT EXISTS (
        SELECT 1
        FROM following_relationships AS relationship
        JOIN users AS local_user
          ON local_user.local = true
         AND (
           local_user.id = relationship.follower_id
           OR local_user.id = relationship.following_id
         )
        WHERE relationship.state = $2
          AND (
            relationship.follower_id = remote_user.id
            OR relationship.following_id = remote_user.id
          )
      )
      AND NOT EXISTS (
        SELECT 1
        FROM activities AS local_activity
        JOIN users AS local_actor ON local_actor.ap_id = local_activity.actor
        WHERE local_activity.local = true
          AND local_actor.local = true
          AND (
            local_activity.data->>'object' = remote_user.ap_id
            OR local_activity.data->'to' ? remote_user.ap_id
            OR local_activity.data->'cc' ? remote_user.ap_id
          )
      )
      AND NOT EXISTS (
        SELECT 1
        FROM notifications AS notification
        JOIN users AS notification_user ON notification_user.id = notification.user_id
        JOIN activities AS notification_activity ON notification_activity.id = notification.activity_id
        WHERE notification_user.local = true
          AND notification_activity.actor = remote_user.ap_id
      )
      AND NOT EXISTS (
        SELECT 1
        FROM bookmarks AS bookmark
        JOIN users AS bookmark_user ON bookmark_user.id = bookmark.user_id
        JOIN activities AS bookmarked_activity ON bookmarked_activity.id = bookmark.activity_id
        WHERE bookmark_user.local = true
          AND bookmarked_activity.actor = remote_user.ap_id
      )
      AND (
        COALESCE(remote_user.actor_type, '') NOT IN ('Group', 'Service', 'Application')
        OR NOT EXISTS (
          SELECT 1
          FROM activities AS group_post
          WHERE group_post.local = false
            AND group_post.recipients @> ARRAY[remote_user.ap_id]
            AND group_post.data->>'type' = 'Create'
        )
      )
    ORDER BY remote_user.updated_at ASC
    LIMIT $3
    """

    case safe_repo_query(sql, [
           cutoff,
           FollowingRelationship.accept_state_code(),
           remote_actor_batch_size(),
           ap_id
         ]) do
      {:ok, %{rows: rows}} ->
        {:ok, Enum.map(rows, fn [id] -> id end)}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp hide_stale_remote_actors([], _cutoff), do: 0

  defp hide_stale_remote_actors(user_ids, cutoff) do
    User
    |> where([user], user.id in ^user_ids)
    |> Repo.all(timeout: query_timeout_ms())
    |> Enum.reduce(0, fn user, count ->
      case hide_stale_remote_actor(user, cutoff) do
        {:ok, _user} -> count + 1
        _ -> count
      end
    end)
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.warning("Remote actor cleanup could not load stale actors: #{inspect(error)}")
      0
  catch
    :exit, reason ->
      Logger.warning(
        "Remote actor cleanup could not load stale actors: #{inspect({:exit, reason})}"
      )

      0
  end

  defp hide_stale_remote_actor(%User{id: id}, cutoff) do
    # Selection is not authorization to strip a later-refreshed profile. Reload
    # under its row lock and reuse the complete candidate policy, including
    # follows, local identity, freshness and retained references. This excludes
    # concurrent profile updates; JSON-only resource writers are still covered
    # by a late reference check, not a universal writer-serialization claim.
    case Repo.transaction(fn ->
           user = User |> where([user], user.id == ^id) |> lock("FOR UPDATE") |> Repo.one()
           hide_locked_remote_actor(user, cutoff)
         end) do
      {:ok, result} -> result
      {:error, reason} -> {:error, reason}
    end
  end

  defp hide_locked_remote_actor(%User{} = user, cutoff) do
    with false <- RemoteActorRetention.referenced?(user),
         {:ok, [_id]} <- stale_remote_actor_ids(cutoff, user.ap_id) do
      user
      |> Ecto.Changeset.change(%{
        invisible: true,
        is_discoverable: false,
        avatar: %{},
        banner: %{},
        tags: [],
        emoji: %{}
      })
      |> User.update_and_set_cache()
    else
      {:error, reason} -> {:error, reason}
      _protected -> {:protected, user}
    end
  end

  defp hide_locked_remote_actor(_user, _cutoff), do: {:protected, nil}

  defp safe_repo_all(query) do
    {:ok, Repo.all(query, timeout: query_timeout_ms())}
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, error}
  catch
    :exit, reason -> {:error, {:exit, reason}}
  end

  defp safe_repo_query(sql, params) do
    Repo.query(sql, params, timeout: query_timeout_ms())
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] -> {:error, error}
  catch
    :exit, reason -> {:error, {:exit, reason}}
  end

  defp enabled? do
    config_boolean(:enabled, true)
  end

  defp keep_threads_with_local_activity? do
    config_boolean(:keep_threads_with_local_activity, true)
  end

  defp keep_direct_or_mentioned? do
    config_boolean(:keep_direct_or_mentioned, true)
  end

  defp remote_actor_cleanup_enabled? do
    config_boolean(:remote_actor_cleanup_enabled, true)
  end

  defp orphan_activity_cleanup_enabled? do
    config_boolean(:orphan_activity_cleanup_enabled, true)
  end

  defp orphan_activity_continuation_enabled? do
    config_boolean(:orphan_activity_continuation_enabled, true)
  end

  defp remote_cache_continuation_enabled? do
    config_boolean(:remote_cache_continuation_enabled, true)
  end

  defp tombstone_cleanup_enabled? do
    config_boolean(:tombstone_cleanup_enabled, true)
  end

  defp cutoff do
    NaiveDateTime.utc_now()
    |> NaiveDateTime.add(-max_age_days() * @seconds_per_day, :second)
  end

  defp max_age_days do
    :max_age_days
    |> config_integer(@default_max_age_days)
    |> max(1)
  end

  defp batch_size do
    :batch_size
    |> config_integer(@default_batch_size)
    |> max(1)
    |> min(@max_batch_size)
  end

  defp candidate_scan_limit do
    :candidate_scan_limit
    |> config_integer(@default_candidate_scan_limit)
    |> max(batch_size())
    |> min(@max_candidate_scan_limit)
  end

  defp candidate_query_chunk_size do
    :candidate_query_chunk_size
    |> config_integer(@default_candidate_query_chunk_size)
    |> max(1)
    |> min(@max_candidate_query_chunk_size)
    |> min(candidate_scan_limit())
  end

  defp max_scan_pages do
    :max_scan_pages
    |> config_integer(@default_max_scan_pages)
    |> max(1)
  end

  defp query_timeout_ms do
    :query_timeout_ms
    |> config_integer(@default_query_timeout_ms)
    |> max(1_000)
  end

  defp orphan_activity_batch_size do
    :orphan_activity_batch_size
    |> config_integer(@default_orphan_activity_batch_size)
    |> max(1)
    |> min(@max_orphan_activity_batch_size)
  end

  defp orphan_activity_scan_limit do
    :orphan_activity_scan_limit
    |> config_integer(@default_orphan_activity_scan_limit)
    |> max(orphan_activity_batch_size())
    |> min(@max_orphan_activity_scan_limit)
  end

  defp orphan_activity_full_sweep_days do
    :orphan_activity_full_sweep_days
    |> config_integer(@default_orphan_activity_full_sweep_days)
    |> max(1)
  end

  defp configured_orphan_activity_continuation_delay_seconds do
    :orphan_activity_continuation_delay_seconds
    |> config_integer(@default_orphan_activity_continuation_delay_seconds)
    |> max(1)
  end

  defp remote_cache_continuation_delay_seconds do
    :remote_cache_continuation_delay_seconds
    |> config_integer(@default_remote_cache_continuation_delay_seconds)
    |> max(5)
    |> min(3_600)
  end

  defp tombstone_cleanup_cutoff do
    NaiveDateTime.utc_now()
    |> NaiveDateTime.add(-tombstone_max_age_days() * @seconds_per_day, :second)
  end

  defp tombstone_max_age_days do
    :tombstone_max_age_days
    |> config_integer(@default_tombstone_max_age_days)
    |> max(max_age_days())
  end

  defp tombstone_batch_size do
    :tombstone_batch_size
    |> config_integer(@default_tombstone_batch_size)
    |> max(1)
    |> min(@max_tombstone_batch_size)
  end

  defp remote_actor_cleanup_cutoff do
    NaiveDateTime.utc_now()
    |> NaiveDateTime.add(-remote_actor_max_age_days() * @seconds_per_day, :second)
  end

  defp remote_actor_max_age_days do
    :remote_actor_max_age_days
    |> config_integer(@default_remote_actor_max_age_days)
    |> max(1)
  end

  defp remote_actor_batch_size do
    :remote_actor_batch_size
    |> config_integer(@default_remote_actor_batch_size)
    |> max(1)
  end

  defp config_integer(key, default) do
    case Config.get([__MODULE__, key], default) do
      value when is_integer(value) -> value
      value when is_binary(value) -> parse_integer(value, default)
      _ -> default
    end
  end

  defp parse_integer(value, default) do
    case Integer.parse(value) do
      {integer, ""} -> integer
      _ -> default
    end
  end

  defp config_boolean(key, default) do
    case Config.get([__MODULE__, key], default) do
      value when is_boolean(value) -> value
      value when is_binary(value) -> String.downcase(value) in ~w(true 1 yes on)
      _ -> default
    end
  end
end

# end of remote_post_cleanup_worker.ex
