# Project: Unfathomably committed privacy repair
# File: cache_privacy_repair.ex
# Purpose: Retain cache repair when a privacy writer dies after committing SQL.
# Responsibilities: Transactional scheduling, claim-safe coalescing and HA repair.
# This module does not authorize mutations, retain bodies or publish activities.

defmodule Pleroma.CachePrivacyRepair do
  import Ecto.Query

  alias Oban.Job
  alias Pleroma.CacheRecovery
  alias Pleroma.Config
  alias Pleroma.Object.PublicAudienceWithdrawal
  alias Pleroma.Repo
  alias Pleroma.Workers.CachePrivacyRepairWorker

  @worker "Pleroma.Workers.CachePrivacyRepairWorker"
  @pending_states ~w[available scheduled retryable]
  @peer_timeout 10_000

  def enqueue_public_transition(previous, current) when is_map(previous) and is_map(current) do
    if previous["type"] != "Tombstone" and PublicAudienceWithdrawal.public?(previous) and
         (current["type"] == "Tombstone" or not PublicAudienceWithdrawal.public?(current)) do
      enqueue()
    else
      {:ok, nil}
    end
  end

  def enqueue_public_transition(_previous, _current), do: {:ok, nil}

  @doc "Queue repair inside the same repository transaction as its privacy mutation."
  def enqueue do
    if Repo.in_transaction?() and Oban.config().repo == Repo do
      # Serialize enqueue decisions across BE nodes. Unlike a timer or an Oban
      # uniqueness lookup alone, the pending row lock also fences the claimant.
      # Basic.fetch_jobs uses FOR UPDATE SKIP LOCKED: it cannot claim this row
      # until every mutation represented by this scheduling transaction commits.
      with {:ok, _} <-
             Repo.query("SELECT pg_advisory_xact_lock(hashtextextended($1, 0))", [
               "pleroma:committed-privacy-cache-repair"
             ]) do
        schedule_pending()
      end
    else
      {:error, :unsafe_cache_privacy_repair_transaction}
    end
  end

  defp schedule_pending do
    # Unknown engines receive one durable job per privacy transition rather
    # than relying on an unverified claim-lock contract. Ordinary creates and
    # edits never reach this scheduler.
    pending = if Oban.config().engine == Oban.Engines.Basic, do: lock_pending()

    case pending do
      %Job{} = job ->
        # Stage it again after commit, ensuring a fresh producer notification
        # even if its previous available notification arrived while locked.
        job
        |> Ecto.Changeset.change(state: "scheduled", scheduled_at: DateTime.utc_now())
        |> Repo.update()

      nil ->
        %{"op" => "recover"}
        |> CachePrivacyRepairWorker.new()
        |> Oban.insert(retry: false)
    end
  end

  defp lock_pending do
    worker = @worker
    states = @pending_states

    Repo.one(
      from(job in Job,
        where: job.worker == ^worker and job.state in ^states,
        order_by: [asc: job.id],
        limit: 1,
        lock: "FOR UPDATE"
      )
    )
  end

  @doc "Retire missed projections on every connected node without sending cached data."
  def recover_cluster do
    peers = Node.list()

    with :ok <- CacheRecovery.recover() do
      {results, unavailable} =
        :rpc.multicall(peers, CacheRecovery, :recover, [], @peer_timeout)

      cond do
        unavailable != [] or not Enum.all?(results, &(&1 == :ok)) ->
          {:error, :cache_privacy_peer_recovery_failed}

        length(peers) + 1 < expected_nodes() ->
          {:error, :cache_privacy_cluster_incomplete}

        true ->
          :ok
      end
    end
  catch
    :exit, _reason -> {:error, :cache_privacy_recovery_unavailable}
  end

  defp expected_nodes do
    if Config.get([Pleroma.HighAvailability, :enabled], false) == true do
      case Config.get([Pleroma.HighAvailability, :expected_nodes], 1) do
        value when is_integer(value) and value > 0 -> value
        _ -> 1
      end
    else
      1
    end
  end
end

# end of cache_privacy_repair.ex
