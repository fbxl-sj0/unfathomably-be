# Project: Unfathomably block synchronization
# File: inbound.ex
# Purpose: Admit authenticated repair hints after durable primary inbox handoff.
# Responsibilities: Selected-signature coverage, peer scope and bounded scheduling.
# This file does not authenticate raw requests or fetch/mutate remote block sets.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.Inbound do
  alias Pleroma.HTTP.AuthenticatedHeaders
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Requester
  alias Pleroma.Workers.BlockSynchronizationWorker

  require Logger

  @header "block-synchronization"
  @cache :block_synchronization_intake_cache
  @maximum_peers 1_000
  @accepted_ttl 600_000
  @failure_ttl 60_000

  def maybe_enqueue(%Plug.Conn{} = conn) do
    with true <- Policy.enabled?(),
         [header] <- Plug.Conn.get_req_header(conn, @header),
         {:ok, hint} <- Protocol.parse_header(header),
         true <- AuthenticatedHeaders.covered?(conn, @header),
         {:ok, requester} <- Requester.from_verified(conn),
         true <- Policy.receiving_from?(requester.origin),
         true <- Protocol.same_origin?(hint.url, requester.origin) do
      admit(requester.origin, hint.url, hint.digest)
    else
      _ -> :ok
    end
  rescue
    _ -> observe(:intake_unavailable)
  catch
    _, _ -> observe(:intake_unavailable)
  end

  def maybe_enqueue(_conn), do: :ok

  defp admit(peer, url, digest) do
    case Cachex.get(@cache, peer) do
      {:ok, nil} ->
        # One cold admission at a time per node; no request waits behind the
        # optional SQL enqueue. The dedicated cache cannot starve publisher hints.
        :global.trans(
          {{__MODULE__, :admission}, self()},
          fn ->
            admit_locked(peer, url, digest)
          end,
          [node()],
          0
        )

        :ok

      {:ok, _marker} ->
        observe(:cooldown)

      _ ->
        observe(:cache_unavailable)
    end
  end

  defp admit_locked(peer, url, digest) do
    with {:ok, nil} <- Cachex.get(@cache, peer),
         {:ok, size} when size < @maximum_peers <- Cachex.size(@cache),
         {:ok, true} <- Cachex.put(@cache, peer, :pending, expire: @accepted_ttl) do
      case enqueue(peer, url, digest) do
        {:ok, _job} ->
          Cachex.put(@cache, peer, :admitted, expire: @accepted_ttl)
          observe(:admitted)

        {:error, reason} ->
          # Cachex 4 reads :expire, not the older :ttl option. Using :ttl
          # silently keeps the ten-minute default instead of this retry window.
          Cachex.put(@cache, peer, :unavailable, expire: @failure_ttl)

          Logger.warning("Block synchronization hint could not be queued",
            target: peer,
            reason: reason
          )

          observe(:enqueue_failed)
      end
    else
      {:ok, size} when is_integer(size) and size >= @maximum_peers -> observe(:capacity)
      {:ok, marker} when not is_nil(marker) -> observe(:cooldown)
      _ -> observe(:cache_unavailable)
    end
  end

  defp enqueue(peer, url, digest) do
    case BlockSynchronizationWorker.enqueue_peer(peer, url, digest) do
      {:ok, _job} = accepted -> accepted
      {:error, reason} when is_atom(reason) -> {:error, reason}
      _ -> {:error, :queue_unavailable}
    end
  rescue
    exception -> {:error, exception.__struct__}
  catch
    _, _ -> {:error, :queue_unavailable}
  end

  # Optional hint outcomes remain observable without logging actor pairs or
  # private activity bodies. Queue failures additionally emit a cooldown-limited
  # warning; a failed optional repair must never undo the primary durable ACK.
  defp observe(outcome) do
    :telemetry.execute([:pleroma, :federation, :block_synchronization, :hint], %{count: 1}, %{
      outcome: outcome
    })

    :ok
  end
end

# end of inbound.ex
