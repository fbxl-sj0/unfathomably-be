# Project: Unfathomably block synchronization
# File: outbound.ex
# Purpose: Supply bounded destination-scoped hints to both publisher signers.
# Responsibilities: Fresh policy checks, short hint caching and Block refresh.
# This file does not cache authoritative collections or reconcile relationships.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.Outbound do
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Disclosure
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.Endpoint

  require Logger

  @cache :block_synchronization_hint_cache
  @maximum_entries 1_000
  @maximum_refresh_body 2_097_152

  def outbound_header(actor, inbox, json \\ nil)

  def outbound_header(%User{local: true, ap_id: actor_id}, inbox, json) do
    with true <- Policy.enabled?(),
         true <- Protocol.same_origin?(actor_id, Endpoint.url()),
         {scheme, host, port} <- Protocol.origin(inbox),
         peer = URI.to_string(%URI{scheme: scheme, host: host, port: port}),
         true <- Policy.disclosing_to?(peer),
         {:ok, maximum} <- Policy.max_items() do
      key = {Endpoint.url(), peer, maximum}
      if block_change?(json), do: Cachex.del(@cache, key)

      cached_hint(key, peer)
    else
      _ -> nil
    end
  end

  def outbound_header(_actor, _inbox, _json), do: nil

  defp cached_hint(key, peer) do
    case Cachex.get(@cache, key) do
      {:ok, value} when is_binary(value) -> value
      {:ok, :unavailable} -> nil
      {:ok, nil} -> fill_hint(key, peer)
      _ -> nil
    end
  end

  defp fill_hint(key, peer) do
    # Cachex 4 no longer enforces the legacy numeric limit option. Serialize
    # cold admission on this node, with zero lock retries: optional hints for
    # competing cold peers are skipped, never queued behind a database query.
    # Warm hits do not acquire this lock. Keeping admission through commit
    # makes the slot limit exact even for concurrent different peer origins.
    result =
      :global.trans(
        {{__MODULE__, :hint_fill, node()}, self()},
        fn ->
          case Cachex.size(@cache) do
            {:ok, count} when count < @maximum_entries ->
              Cachex.fetch(@cache, key, fn _key ->
                # nil is a Cachex miss, even when stored. A non-nil marker and
                # the configured 60-second expiration also bound failed lookups.
                {:commit, load(peer) || :unavailable}
              end)

            _ ->
              {:ok, :unavailable}
          end
        end,
        [node()],
        0
      )

    case result do
      {status, value} when status in [:ok, :commit] and is_binary(value) -> value
      _ -> nil
    end
  end

  defp load(peer) do
    with {:ok, document} <- Disclosure.fetch(peer),
         {:ok, value} <-
           Protocol.format_header(document["id"], document["blockSynchronizationDigest"]) do
      value
    else
      _ -> nil
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.warning(
        "Block synchronization hint database unavailable (#{inspect(error.__struct__)})"
      )

      nil
  end

  # Native Undo Block envelopes embed the original Block. Other activity types
  # keep the shared short-lived hint; a hint is never authority to unblock.
  defp block_change?(json) when is_binary(json) and byte_size(json) <= @maximum_refresh_body do
    case Jason.decode(json) do
      {:ok, %{"type" => "Block"}} -> true
      {:ok, %{"type" => "Undo", "object" => %{"type" => "Block"}}} -> true
      _ -> false
    end
  end

  defp block_change?(_json), do: false
end

# end of outbound.ex
