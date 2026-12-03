# Project: Unfathomably block synchronization
# File: policy.ex
# Purpose: Require explicit operator consent before disclosing local blocks.
# Responsibilities: Managed-origin attestation and destination-scoped policy.
# This file does not authenticate requesters, query blocks or enable federation.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.Policy do
  alias Pleroma.Config
  alias Pleroma.FederationStatus
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.Endpoint

  @maximum_peers 256
  @maximum_items 50_000

  def enabled? do
    enabled?(settings())
  end

  defp enabled?(settings) do
    Keyword.get(settings, :enabled) == true and
      Config.get([:instance, :federating]) == true and
      managed_origin(settings) != nil
  end

  # Authentication is deliberately not inferred here. The endpoint must pass
  # the origin of the cryptographically verified key owner, not a query value,
  # an inbox destination, NodeInfo software name or an unverified actor field.
  def disclosing_to?(peer) do
    settings = settings()
    Keyword.get(settings, :disclose) == true and permitted_peer?(settings, peer)
  end

  # Receiving changes local policy state but must not require disclosing our
  # own users' blocks. Both directions require separate literal opt-ins.
  def receiving_from?(peer) do
    settings = settings()
    Keyword.get(settings, :receive) == true and permitted_peer?(settings, peer)
  end

  defp permitted_peer?(settings, peer) do
    local = managed_origin(settings)
    remote = root_origin(peer)

    enabled?(settings) and
      local != nil and remote != nil and local != remote and
      allowed?(remote, Keyword.get(settings, :peer_allowlist, [])) and
      permitted_by_federation_policy?(remote)
  end

  def max_items do
    case Keyword.get(settings(), :max_items, 10_000) do
      value when is_integer(value) and value in 1..@maximum_items -> {:ok, value}
      _ -> {:error, :invalid_item_limit}
    end
  end

  # Root-only configuration prevents a pasted actor or collection URL from
  # silently granting access to its entire origin. Ports and schemes matter;
  # ordinary DNS case and an explicit default port do not change authority.
  defp root_origin(value) when is_binary(value) do
    with origin when not is_nil(origin) <- Protocol.origin(value),
         {:ok, %URI{path: path, query: nil, fragment: nil}} <- URI.new(value),
         true <- path in [nil, "", "/"] do
      origin
    else
      _ -> nil
    end
  end

  defp root_origin(_value), do: nil

  defp managed_origin(settings) do
    configured = root_origin(Keyword.get(settings, :managed_origin))
    actual = root_origin(Endpoint.url())

    if configured != nil and configured == actual, do: configured
  end

  defp allowed?(remote, peers) when is_list(peers) and length(peers) <= @maximum_peers do
    # Fail the entire list closed on malformed entries instead of interpreting
    # a partly broken privacy policy as authorization to disclose.
    Enum.all?(peers, &(&1 == "*" or root_origin(&1) != nil)) and
      Enum.any?(peers, &(&1 == "*" or root_origin(&1) == remote))
  end

  defp allowed?(_remote, _peers), do: false

  defp permitted_by_federation_policy?({_scheme, host, _port}) do
    case FederationStatus.for_host(host) do
      %{severity: "none", defederated: false} -> true
      _ -> false
    end
  end

  defp settings do
    case Config.get(__MODULE__, []) do
      values when is_list(values) ->
        if Keyword.keyword?(values) and
             length(Keyword.keys(values)) == length(Enum.uniq(Keyword.keys(values))) do
          values
        else
          []
        end

      _ ->
        []
    end
  end
end

# end of policy.ex
