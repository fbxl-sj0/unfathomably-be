# Unfathomably BE - dns_resolver.ex
# Purpose: Resolve complete address families under one owned caller deadline.
# Responsibilities: Shared lookup budget and explicit missing/error distinction.
# Does not change resolver configuration or authorize a resolved destination.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.DNSResolver do
  alias Pleroma.HTTP.BoundedLookup
  alias Pleroma.HTTP.ResolverBackend

  @negative_cache :dns_negative_cache
  # Bound delay when a previously absent host reappears. Do not apply this to
  # positive answers, timeouts, SERVFAIL, or prohibited addresses.
  @negative_ttl :timer.seconds(30)
  # Native resolution does not expose the negative TTL. Use the DNS lifetime
  # only if the configured recursive resolver corroborates a complete miss.
  @confirmed_negative_limit :timer.minutes(5)
  # A proof from the configured local recursive resolver should be quick.
  # Leave more time for the primary lookup and keep the current fallback TTL.
  @confirmation_limit 150

  def resolve(host, timeout) do
    case resolve_with_cache_status(host, timeout) do
      {:error, {:dns_absence, _host, _status}} -> {:error, :unresolvable_address}
      result -> result
    end
  end

  @doc false
  def resolve_with_cache_status(host, timeout, scope \\ :configured)

  def resolve_with_cache_status(host, timeout, scope)
      when is_binary(host) and byte_size(host) in 1..254 and
             is_integer(timeout) and timeout in 1..30_000 and
             scope in [:absolute, :configured] do
    key = String.downcase(host, :ascii)

    if Cachex.get(@negative_cache, cache_key(key, scope)) == {:ok, :no_address} do
      {:error, {:dns_absence, key, :cached}}
    else
      lookup(host, key, timeout, scope)
    end
  end

  def resolve_with_cache_status(_host, _timeout, _scope), do: {:error, :unresolvable_address}

  defp lookup(host, key, timeout, scope) do
    name = String.to_charlist(host)
    deadline = System.monotonic_time(:millisecond) + timeout

    case BoundedLookup.run(fn -> resolve_families(name, scope) end, timeout) do
      {:ok, {:ok, [_ | _] = addresses}} ->
        {:ok, Enum.uniq(addresses)}

      {:ok, {:absent, methods}} ->
        ttl = negative_ttl(name, methods, deadline)

        if ttl > 0,
          do: Cachex.put(@negative_cache, cache_key(key, scope), :no_address, expire: ttl)

        {:error, {:dns_absence, key, :fresh}}

      _ ->
        {:error, :unresolvable_address}
    end
  end

  # A relative lookup can find a different name under the system search list.
  # Do not share its negative result with exact URL authority resolution.
  defp cache_key(key, :absolute), do: key
  defp cache_key(key, :configured), do: {:configured, key}

  defp negative_ttl(name, methods, deadline) do
    remaining = min(deadline - System.monotonic_time(:millisecond), @confirmation_limit)

    if :native in methods and remaining > 0 do
      case BoundedLookup.run(
             fn -> ResolverBackend.confirmed_negative_ttl(name, remaining) end,
             remaining
           ) do
        {:ok, {:ok, seconds}} -> min(:timer.seconds(seconds), @confirmed_negative_limit)
        _ -> @negative_ttl
      end
    else
      @negative_ttl
    end
  end

  defp resolve_families(name, scope) do
    with {:ok, methods} <- ResolverBackend.methods() do
      case family_addresses(name, methods, scope) do
        {:ok, []} -> {:absent, methods}
        result -> result
      end
    end
  end

  defp family_addresses(name, methods, scope) do
    Enum.reduce_while([:inet, :inet6], {:ok, []}, fn family, {:ok, collected} ->
      case ResolverBackend.lookup(name, family, methods, scope) do
        {:ok, addresses} -> {:cont, {:ok, collected ++ addresses}}
        {:error, :nxdomain} -> {:cont, {:ok, collected}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end
end

# end of dns_resolver.ex
