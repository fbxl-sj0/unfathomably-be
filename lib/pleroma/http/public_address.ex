# Unfathomably: outbound HTTP address policy
#
# File: public_address.ex
#
# Purpose:
#   Resolve Internet destinations and reject addresses that must never be
#   reached by federation, preview, discovery, or provider requests.
#
# Responsibilities:
#   - validate HTTP and HTTPS destination URLs
#   - resolve every A and AAAA answer before an outbound connection
#   - reject local, private, transition, documentation, and special-use ranges
#   - return one validated address so the Gun adapter can pin the connection
#
# This file intentionally does not contain HTTP request or redirect handling.

defmodule Pleroma.HTTP.PublicAddress do
  @moduledoc false

  import Bitwise

  alias Pleroma.Config
  alias Pleroma.HTTP.DNSResolver

  # DNS validation happens before the HTTP adapter starts its own timeout.
  # Both address families must share one caller-wait budget, not two full
  # resolver timeouts. Invalid configuration must never mean an infinite wait.
  @default_dns_timeout 5_000
  @maximum_dns_timeout 30_000

  @type address :: :inet.ip_address()

  @doc "Checks an IP literal without DNS or operator hostname exceptions."
  @spec public_ip_address?(term()) :: boolean()
  def public_ip_address?(address), do: public_address?(address)

  @spec public_url?(String.t()) :: boolean()
  def public_url?(url), do: match?(:ok, check_public_url(url))

  @doc "Validates an outbound HTTP URL while preserving the rejection reason."
  @spec check_public_url(String.t()) :: :ok | {:error, atom()}
  def check_public_url(url) do
    case check_public_url_with_cache_status(url) do
      {:error, {:dns_absence, _host, _status}} -> {:error, :unresolvable_address}
      result -> result
    end
  end

  @doc false
  def check_public_url_with_cache_status(url) when is_binary(url) do
    case URI.new(url) do
      {:ok, %URI{scheme: scheme, host: host, userinfo: nil}}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        cond do
          test_reserved_host?(host) or onion_host?(host) ->
            :ok

          true ->
            case resolve_address(host, :any) do
              {:ok, _address} -> :ok
              {:error, reason} -> {:error, reason}
            end
        end

      _ ->
        {:error, :invalid_address}
    end
  rescue
    URI.Error -> {:error, :invalid_address}
  end

  def check_public_url_with_cache_status(_), do: {:error, :invalid_address}

  @doc """
  Reports whether a federation host is safe to contact.

  Onion services and exact operator allowlist entries are intentional
  federation destinations. Local hostnames and private addresses remain
  blocked by default, including in tests where reserved fixture names are
  otherwise treated as routable.
  """
  @spec federation_host_allowed?(String.t()) :: boolean()
  def federation_host_allowed?(host) when is_binary(host) do
    host = normalize_host(host)

    cond do
      host == "" -> false
      private_address_allowed_host?(host) -> true
      local_name?(host) -> false
      onion_host?(host) -> true
      true -> match?({:ok, _address}, resolve_public_address(host))
    end
  end

  def federation_host_allowed?(_), do: false

  @spec resolve_public_address(String.t()) :: {:ok, address()} | {:error, atom()}
  @spec resolve_public_address(String.t(), :any | :inet | :inet6) ::
          {:ok, address()} | {:error, atom()}
  def resolve_public_address(host, family \\ :any)

  def resolve_public_address(host, family) do
    case resolve_address(host, family) do
      {:error, {:dns_absence, _host, _status}} -> {:error, :unresolvable_address}
      result -> result
    end
  end

  defp resolve_address(host, family)
       when is_binary(host) and family in [:any, :inet, :inet6] do
    host = host |> String.trim() |> String.trim_leading("[") |> String.trim_trailing("]")

    cond do
      test_reserved_host?(host) ->
        {:ok, fixture_address(family)}

      private_address_allowed_host?(host) ->
        resolve_allowed_host(host, family)

      true ->
        resolve_public_host(host, family)
    end
  end

  defp resolve_address(_host, family) when family not in [:any, :inet, :inet6],
    do: {:error, :invalid_address_family}

  defp resolve_address(_host, _family), do: {:error, :invalid_address}

  defp resolve_public_host(host, family) do
    with false <- host == "" or local_name?(host) or onion_host?(host),
         {:ok, addresses} <- resolve_addresses(host, :absolute),
         true <- Enum.all?(addresses, &public_address?/1) do
      # Validate all A and AAAA answers before choosing a family. Filtering
      # first would permit a public IPv6 answer to conceal a private IPv4 one.
      select_address(addresses, family)
    else
      true -> {:error, :private_network_address}
      false -> {:error, :private_network_address}
      {:error, _reason} = error -> error
    end
  end

  defp resolve_allowed_host(host, family) do
    # An exact operator allowlist entry can name an internal native alias.
    case resolve_addresses(host, :configured) do
      {:ok, addresses} -> select_address(addresses, family)
      {:error, _reason} = error -> error
    end
  end

  defp select_address([address | _], :any), do: {:ok, address}

  defp select_address(addresses, family) do
    # OTP represents IPv4 as four octets and IPv6 as eight 16-bit segments.
    width = if family == :inet, do: 4, else: 8

    case Enum.find(addresses, &(is_tuple(&1) and tuple_size(&1) == width)) do
      nil -> {:error, :address_family_unavailable}
      address -> {:ok, address}
    end
  end

  defp fixture_address(:inet6), do: {0x2001, 0xDB8, 0, 0, 0, 0, 0, 1}
  defp fixture_address(_family), do: {192, 0, 2, 1}

  # Private destinations remain denied unless an operator names the exact
  # host in source configuration.  This supports isolated federation labs and
  # deliberate private peers without introducing wildcard or suffix matching.
  defp private_address_allowed_host?(host) do
    normalized_host = normalize_host(host)

    Config.get([:http, :private_address_allowlist], [])
    |> List.wrap()
    |> Enum.any?(fn
      configured_host when is_binary(configured_host) ->
        normalize_host(configured_host) == normalized_host

      _other ->
        false
    end)
  end

  defp normalize_host(host) do
    host
    |> String.trim()
    |> String.trim_leading("[")
    |> String.trim_trailing("]")
    |> String.trim_trailing(".")
    |> String.downcase()
  end

  @spec onion_host?(String.t()) :: boolean()
  def onion_host?(host) when is_binary(host) do
    host
    |> String.downcase()
    |> String.trim_trailing(".")
    |> String.ends_with?(".onion")
  end

  def onion_host?(_), do: false

  defp test_reserved_host?(host) do
    Pleroma.Config.get(:env) == :test and not ip_literal?(host) and
      (test_loopback_fixture?(host) or not local_name?(host))
  end

  defp test_loopback_fixture?(host) do
    host |> String.downcase() |> String.trim_trailing(".") |> Kernel.==("localhost")
  end

  defp ip_literal?(host) do
    host = host |> String.trim_leading("[") |> String.trim_trailing("]")
    match?({:ok, _address}, :inet.parse_address(String.to_charlist(host)))
  end

  defp resolve_addresses(host, scope) do
    case :inet.parse_address(String.to_charlist(host)) do
      {:ok, address} ->
        {:ok, [address]}

      {:error, _reason} ->
        DNSResolver.resolve_with_cache_status(host, dns_timeout(), scope)
    end
  end

  defp dns_timeout do
    case Config.get([:http, :dns_timeout], @default_dns_timeout) do
      timeout when is_integer(timeout) and timeout in 1..@maximum_dns_timeout -> timeout
      _ -> @default_dns_timeout
    end
  end

  defp local_name?(host) do
    host = host |> String.downcase() |> String.trim_trailing(".")

    host in ["localhost", "localhost.localdomain"] or
      Enum.any?(
        [".localhost", ".local", ".internal", ".home", ".lan", ".test"],
        &String.ends_with?(host, &1)
      )
  end

  defp public_address?({a, b, c, d} = address)
       when a in 0..255 and b in 0..255 and c in 0..255 and d in 0..255,
       do: not private_ipv4?(address)

  defp public_address?({a, b, c, d, e, f, g, h} = address)
       when a in 0..0xFFFF and b in 0..0xFFFF and c in 0..0xFFFF and d in 0..0xFFFF and
              e in 0..0xFFFF and f in 0..0xFFFF and g in 0..0xFFFF and h in 0..0xFFFF,
       do: not private_ipv6?(address)

  defp public_address?(_), do: false

  defp private_ipv4?({0, _, _, _}), do: true
  defp private_ipv4?({10, _, _, _}), do: true
  defp private_ipv4?({100, b, _, _}) when b in 64..127, do: true
  defp private_ipv4?({127, _, _, _}), do: true
  defp private_ipv4?({169, 254, _, _}), do: true
  defp private_ipv4?({172, b, _, _}) when b in 16..31, do: true
  defp private_ipv4?({192, 0, 0, _}), do: true
  defp private_ipv4?({192, 0, 2, _}), do: true
  defp private_ipv4?({192, 31, 196, _}), do: true
  defp private_ipv4?({192, 52, 193, _}), do: true
  defp private_ipv4?({192, 88, 99, _}), do: true
  defp private_ipv4?({192, 168, _, _}), do: true
  defp private_ipv4?({192, 175, 48, _}), do: true
  defp private_ipv4?({198, b, _, _}) when b in 18..19, do: true
  defp private_ipv4?({198, 51, 100, _}), do: true
  defp private_ipv4?({203, 0, 113, _}), do: true
  defp private_ipv4?({a, _, _, _}) when a >= 224, do: true
  defp private_ipv4?(_), do: false

  # RFC 6052's well-known prefix carries its IPv4 destination in the last
  # 32 bits. Validate that destination, but keep the original IPv6 address for
  # the transport. The operator-local RFC 8215 prefix is not this encoding.
  defp private_ipv6?({0x64, 0xFF9B, 0, 0, 0, 0, g, h}) do
    private_ipv4?({g >>> 8, g &&& 255, h >>> 8, h &&& 255})
  end

  # IANA's protocol-assignment block is not generally Internet-routable.
  # Preserve its specific public service allocations, not identifier-only
  # ORCHID/DRIP ranges or unassigned addresses.
  defp private_ipv6?({0x2001, 1, 0, 0, 0, 0, 0, service})
       when service in [1, 2, 3],
       do: false

  defp private_ipv6?({0x2001, 3, _, _, _, _, _, _}), do: false
  defp private_ipv6?({0x2001, 4, 0x112, _, _, _, _, _}), do: false

  defp private_ipv6?({0x2001, assignment, _, _, _, _, _, _})
       when assignment < 0x200,
       do: true

  # Dummy addresses and SRv6 SIDs are not public HTTP destinations.
  defp private_ipv6?({0x100, 0, 0, 1, _, _, _, _}), do: true
  defp private_ipv6?({0x5F00, _, _, _, _, _, _, _}), do: true
  defp private_ipv6?(address), do: legacy_private_ipv6?(address)

  defp legacy_private_ipv6?({0, 0, 0, 0, 0, 0, 0, 0}), do: true
  defp legacy_private_ipv6?({0, 0, 0, 0, 0, 0, 0, 1}), do: true

  # Deprecated IPv4-compatible addresses have ambiguous routing semantics.
  # Do not treat a public embedded IPv4 address as proof that ::/96 is safe.
  defp legacy_private_ipv6?({0, 0, 0, 0, 0, 0, _, _}), do: true

  # IPv4-mapped and IPv4-translated addresses inherit the embedded IPv4 policy.
  defp legacy_private_ipv6?({0, 0, 0, 0, 0, 0xFFFF, g, h}) do
    private_ipv4?({g >>> 8, g &&& 0xFF, h >>> 8, h &&& 0xFF})
  end

  defp legacy_private_ipv6?({0, 0, 0, 0, 0xFFFF, 0, g, h}) do
    private_ipv4?({g >>> 8, g &&& 0xFF, h >>> 8, h &&& 0xFF})
  end

  # RFC 6052 and RFC 8215 translation prefixes can conceal an IPv4 target.
  defp legacy_private_ipv6?({0x64, 0xFF9B, 0, 0, 0, 0, _, _}), do: true
  defp legacy_private_ipv6?({0x64, 0xFF9B, 1, _, _, _, _, _}), do: true
  defp legacy_private_ipv6?({0x100, 0, 0, 0, _, _, _, _}), do: true

  defp legacy_private_ipv6?({a, _, _, _, _, _, _, _}) when (a &&& 0xFE00) == 0xFC00, do: true
  defp legacy_private_ipv6?({a, _, _, _, _, _, _, _}) when (a &&& 0xFFC0) == 0xFE80, do: true
  defp legacy_private_ipv6?({a, _, _, _, _, _, _, _}) when (a &&& 0xFFC0) == 0xFEC0, do: true
  defp legacy_private_ipv6?({a, _, _, _, _, _, _, _}) when (a &&& 0xFF00) == 0xFF00, do: true
  defp legacy_private_ipv6?({0x2001, 0, _, _, _, _, _, _}), do: true
  defp legacy_private_ipv6?({0x2001, b, _, _, _, _, _, _}) when b in 0x10..0x1F, do: true
  defp legacy_private_ipv6?({0x2001, b, _, _, _, _, _, _}) when b in 0x20..0x2F, do: true
  defp legacy_private_ipv6?({0x2001, 0xDB8, _, _, _, _, _, _}), do: true
  defp legacy_private_ipv6?({0x2002, _, _, _, _, _, _, _}), do: true
  defp legacy_private_ipv6?({0x3FFF, b, _, _, _, _, _, _}) when b < 0x1000, do: true
  defp legacy_private_ipv6?(_), do: false
end

# end of public_address.ex
