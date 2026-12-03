# Project: Unfathomably block synchronization
# File: block_synchronization_worker.ex
# Purpose: Maintain bounded, durable repair work for explicitly trusted peers.
# Responsibilities: Peer admission, fresh collection capture, cursors and expiry.
# This file does not authenticate inbound hints or enable peer trust implicitly.
defmodule Pleroma.Workers.BlockSynchronizationWorker do
  use Pleroma.Workers.WorkerHelper,
    queue: "background",
    max_attempts: 6,
    unique: [period: :infinity, states: :incomplete, keys: [:peer]],
    replace: [
      available: [:args],
      scheduled: [:args, :scheduled_at],
      retryable: [:args, :scheduled_at],
      executing: [:args],
      suspended: [:args]
    ]

  alias Pleroma.HTTP.BoundedLookup
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Fetcher
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Reconciler

  import Ecto.Query

  require Logger

  @incomplete ~w(available scheduled executing retryable suspended)
  @maximum_peers 1_000
  @peer_lifetime 86_400
  @periodic_interval 900
  @continuation_interval 120
  @maximum_resolutions 4
  @resolution_timeout 5_000
  @worker_name "Pleroma.Workers.BlockSynchronizationWorker"

  @doc "Schedules an already-authenticated peer hint; this is not an authentication API."
  def enqueue_peer(peer, url), do: enqueue_peer(peer, url, nil)

  def enqueue_peer(peer, url, digest) do
    with {:ok, digest} <- normalize_hint_digest(digest),
         {:ok, peer, url} <- destination(peer, url) do
      transaction(fn ->
        # Serialize capacity admission across both HA nodes, without waiting
        # behind unrelated repair work in a signed-inbox request.
        lock!("admission", "all")
        lock!("peer", peer)
        existing = Repo.one(peer_jobs(peer))

        if is_nil(existing) and Repo.aggregate(pending_jobs(), :count) >= @maximum_peers,
          do: Repo.rollback(:peer_capacity)

        # A matching digest suppresses duplicate admission only; scheduled
        # periodic repairs continue fetching the peer's collection.
        if same_verified_digest?(existing, url, digest) do
          {:ok, existing}
        else
          progress = if existing, do: Map.get(existing.args, "progress", %{}), else: %{}

          args = %{
            "peer" => peer,
            "url" => url,
            "seen_at" => System.system_time(:second),
            "generation" => Ecto.UUID.generate(),
            "progress" => progress
          }

          # Replacement only copies explicit changeset fields. Without this
          # timestamp a fresh hint would retain an old hour-long failure delay.
          args |> new(scheduled_at: DateTime.utc_now()) |> Oban.insert(retry: false)
        end
      end)
    end
  end

  @impl Oban.Worker
  def perform(%Job{id: id}) when is_integer(id) do
    case Repo.get(Job, id) do
      %Job{worker: @worker_name, state: state, args: args} = current
      when state in @incomplete and state != "suspended" ->
        with {:ok, _peer, _url} <- destination(args["peer"], args["url"]),
             true <- fresh?(args) do
          with_slot(fn -> repair(current) end)
        else
          false -> :ok
          {:error, reason} -> {:cancel, reason}
        end

      _ ->
        {:cancel, :inactive_repair_job}
    end
  end

  def perform(%Job{}), do: {:cancel, :invalid_repair_job}

  defp fresh?(%{"seen_at" => seen_at, "generation" => generation})
       when is_integer(seen_at) and is_binary(generation) do
    now = System.system_time(:second)

    seen_at <= now + 60 and seen_at >= now - @peer_lifetime and
      match?({:ok, _}, Ecto.UUID.cast(generation))
  end

  defp fresh?(_), do: false

  defp repair(%Job{args: args} = job) do
    # Capture before all network and actor-resolution work. Ordinary Block and
    # Undo operations continue recording revisions while requests are in flight.
    with {:ok, capture} <- Reconciler.capture(args["peer"]),
         {:ok, snapshot} <- Fetcher.fetch(args["url"], args["peer"]) do
      cursor = resolve_missing(snapshot.pairs, progress(job)["resolve_cursor"])

      finish(job, fn ->
        case Reconciler.reconcile(capture, snapshot, cursor: progress(job)["cursor"]) do
          {:ok, result} ->
            error = snapshot[:fetch_error]
            verified_digest = verified_digest(snapshot, result, error, progress(job))

            next = %{
              "cursor" => result[:next_cursor],
              "resolve_cursor" => cursor,
              "failures" => if(error, do: failure_count(job), else: 0),
              "error" => if(error, do: Atom.to_string(error), else: nil),
              "remote_digest" => verified_digest
            }

            seconds =
              cond do
                error -> failure_delay(next["failures"])
                result[:deferred] > 0 -> @continuation_interval
                true -> @periodic_interval
              end

            {:save, next, seconds}

          {:error, reason} ->
            {:failure, reason}
        end
      end)
    else
      {:error, :peer_refused} -> {:cancel, :peer_refused}
      {:error, reason} -> failure(job, reason)
    end
  end

  # Oban 2.24 snoozes restore meta from the executor's original Job struct.
  # Durable cursors therefore live in args, which the snooze acknowledgement
  # does not replace. Admission preserves progress while changing generation.
  defp finish(%Job{args: args} = job, action) do
    result =
      transaction(fn ->
        lock!("peer", args["peer"])

        case Repo.get(Job, job.id) do
          %Job{args: latest, state: state} when state in @incomplete and state != "suspended" ->
            if latest["generation"] != args["generation"] do
              :stale
            else
              with {:ok, _, _} <- destination(latest["peer"], latest["url"]) do
                case action.() do
                  {:save, next, seconds} ->
                    changed = Map.put(latest, "progress", next)

                    {1, _} =
                      Repo.update_all(from(j in Job, where: j.id == ^job.id),
                        set: [args: changed]
                      )

                    {:saved, next, seconds}

                  {:failure, reason} ->
                    Repo.rollback(reason)
                end
              end
            end

          _ ->
            :stale
        end
      end)

    case result do
      {:saved, next, seconds} ->
        report_transition(args["peer"], progress(job)["error"], next["error"])
        {:snooze, seconds}

      :stale ->
        {:snooze, 30}

      {:error, :busy} ->
        {:snooze, 30}

      {:error, :receiving_disabled} ->
        {:cancel, :receiving_disabled}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp failure(job, reason) do
    finish(job, fn ->
      failures = failure_count(job)
      next = Map.merge(progress(job), %{"failures" => failures, "error" => failure_name(reason)})
      {:save, next, failure_delay(failures)}
    end)
  end

  defp failure_name(reason) when is_atom(reason), do: Atom.to_string(reason)
  defp failure_name(_), do: "repair_failed"

  defp failure_count(job) do
    case progress(job)["failures"] do
      value when is_integer(value) and value in 0..8 -> min(value + 1, 8)
      _ -> 1
    end
  end

  defp failure_delay(failures), do: min(3_600, 60 * Integer.pow(2, min(failures - 1, 6)))

  defp progress(%Job{args: args}) do
    case args["progress"] do
      value when is_map(value) -> value
      _ -> %{}
    end
  end

  defp verified_digest(snapshot, result, nil, previous) do
    if result[:removals_allowed] == true and result[:deferred] == 0 and
         result[:unresolved] == 0 do
      case snapshot[:digest] do
        digest when is_binary(digest) -> digest
        _ -> previous["remote_digest"]
      end
    else
      previous["remote_digest"]
    end
  end

  defp verified_digest(_snapshot, _result, _error, previous), do: previous["remote_digest"]

  defp same_verified_digest?(%Job{args: args}, url, digest) when is_binary(digest) do
    is_map(args["progress"]) and args["url"] == url and
      args["progress"]["remote_digest"] == digest
  end

  defp same_verified_digest?(_job, _url, _digest), do: false

  defp normalize_hint_digest(nil), do: {:ok, nil}

  defp normalize_hint_digest(digest) when is_binary(digest) do
    if String.match?(digest, ~r/\A[0-9a-fA-F]{64}\z/),
      do: {:ok, String.downcase(digest)},
      else: {:error, :invalid_digest}
  end

  defp normalize_hint_digest(_digest), do: {:error, :invalid_digest}

  defp resolve_missing(pairs, previous) do
    ids = pairs |> Enum.map(&elem(&1, 0)) |> Enum.uniq() |> Enum.sort()

    known =
      ids
      |> Enum.chunk_every(500)
      |> Enum.flat_map(fn chunk ->
        Repo.all(from(u in User, where: u.ap_id in ^chunk, select: u.ap_id))
      end)
      |> MapSet.new()

    missing = Enum.reject(ids, &MapSet.member?(known, &1))
    {before, after_cursor} = Enum.split_while(missing, &(is_binary(previous) and &1 <= previous))
    selected = Enum.take(after_cursor ++ before, @maximum_resolutions)

    for id <- selected do
      # Only validated remote source actors reach this list. Local target
      # accounts are never fetched, and a failed source does not starve others.
      BoundedLookup.run(fn -> User.get_or_fetch_by_ap_id(id) end, @resolution_timeout)
    end

    List.last(selected)
  end

  defp with_slot(action) do
    slot =
      Enum.find(1..2, fn number ->
        :global.set_lock({{__MODULE__, :slot, number}, self()}, [node()], 0)
      end)

    if slot do
      try do
        action.()
      after
        :global.del_lock({{__MODULE__, :slot, slot}, self()}, [node()])
      end
    else
      {:snooze, 30}
    end
  end

  defp destination(peer, url)
       when is_binary(peer) and is_binary(url) and byte_size(url) <= 2_048 do
    with true <- Policy.receiving_from?(peer),
         {:ok, uri} <- URI.new(url),
         true <- is_nil(uri.fragment) and Protocol.same_origin?(url, peer) do
      origin = URI.parse(peer)

      canonical =
        URI.to_string(%URI{
          scheme: String.downcase(origin.scheme),
          host: String.downcase(origin.host),
          port: origin.port
        })

      {:ok, canonical, URI.to_string(uri)}
    else
      _ -> {:error, :receiving_disabled}
    end
  end

  defp destination(_, _), do: {:error, :receiving_disabled}

  defp transaction(action) do
    case Repo.transaction(action) do
      {:ok, value} -> value
      {:error, reason} -> {:error, reason}
    end
  end

  defp lock!(scope, peer) do
    %{rows: [[locked]]} =
      Repo.query!(
        "SELECT pg_try_advisory_xact_lock(hashtext($1), hashtext($2))",
        ["pleroma:block-sync:" <> scope, peer]
      )

    if not locked, do: Repo.rollback(:busy)
  end

  defp pending_jobs,
    do: from(j in Job, where: j.worker == @worker_name and j.state in @incomplete)

  defp peer_jobs(peer),
    do: from(j in pending_jobs(), where: fragment("?->>'peer'", j.args) == ^peer)

  defp report_transition(_peer, error, error), do: :ok

  defp report_transition(peer, _old, nil),
    do: Logger.info("Block synchronization recovered", target: peer)

  defp report_transition(peer, _old, error),
    do: Logger.warning("Block synchronization deferred", target: peer, reason: error)

  @impl Oban.Worker
  def timeout(_job), do: 120_000
end

# end of block_synchronization_worker.ex
