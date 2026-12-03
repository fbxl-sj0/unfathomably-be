# Unfathomably BE - resolver_backend.ex
# Purpose: Preserve resolution failures across the configured OTP lookup order.
# Responsibilities: Native, hosts-file and DNS dispatch with typed absence/errors.
# Does not change resolver configuration or decide address admissibility.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.ResolverBackend do
  @native_methods [:native, :yp, :nis, :nisplus, :wins]
  # Kernel configuration is trusted, but a malformed method list must not turn
  # one validation into an unbounded sequence of backend requests.
  @maximum_methods 16

  def methods do
    case :inet_db.res_option(:lookup) do
      methods when is_list(methods) and length(methods) <= @maximum_methods ->
        if Enum.any?(methods, &(&1 in [:native, :string, :nostring])),
          do: {:ok, methods},
          else: {:ok, [:string | methods]}

      _ ->
        {:error, :invalid_lookup_methods}
    end
  end

  def lookup(name, family, methods, scope \\ :configured)
      when is_list(name) and family in [:inet, :inet6] and scope in [:absolute, :configured] do
    lookup_methods(name, family, methods, scope)
  end

  @doc false
  def confirmed_negative_ttl(name, timeout)
      when is_list(name) and is_integer(timeout) and timeout > 0 do
    # The normal native lookup already found both address families missing.
    # An exact NXDOMAIN from the recursive resolver applies to the name. Never
    # take addresses from this check or follow an alias reported in the answer.
    with {:error, {:nxdomain, message}} <-
           :inet_res.resolve(absolute_name(name), :in, :a, [nxdomain_reply: true], timeout),
         [] <- :inet_dns.msg(message, :anlist),
         seconds when is_integer(seconds) <- negative_soa_ttl(message, dns_labels(name)) do
      {:ok, seconds}
    else
      _ -> :unconfirmed
    end
  end

  defp negative_soa_ttl(message, host) do
    message
    |> :inet_dns.msg(:nslist)
    |> Enum.reduce(nil, fn record, current ->
      case soa_ttl(record, host) do
        nil -> current
        seconds when is_nil(current) -> seconds
        seconds -> min(seconds, current)
      end
    end)
  end

  defp soa_ttl(record, host) do
    with :soa <- :inet_dns.rr(record, :type),
         :in <- :inet_dns.rr(record, :class),
         ttl when is_integer(ttl) and ttl >= 0 <- :inet_dns.rr(record, :ttl),
         {_, _, _, _, _, _, minimum} when is_integer(minimum) and minimum >= 0 <-
           :inet_dns.rr(record, :data) do
      zone = record |> :inet_dns.rr(:domain) |> dns_labels()
      if Enum.take(host, -length(zone)) == zone, do: min(ttl, minimum)
    else
      _ -> nil
    end
  end

  defp dns_labels(name) do
    name
    |> List.to_string()
    |> String.downcase(:ascii)
    |> String.trim_trailing(".")
    |> String.split(".", trim: true)
  end

  # inet.getaddrs/gethostbyname replace all exhausted backend errors with
  # NXDOMAIN, including SERVFAIL and native try_again. These Kernel exports
  # are deliberately isolated here so an OTP upgrade can qualify the binding.
  # Preserve configured order; only an actual missing name/family falls through.
  defp lookup_methods(name, family, [], _scope) do
    :inet.gethostbyname_self(name, family) |> addresses(family)
  end

  defp lookup_methods(name, family, [:nostring | rest], scope),
    do: lookup_methods(name, family, rest, scope)

  defp lookup_methods(name, family, [method | rest], scope) do
    # libc may retry an absent name with an OS search suffix even when the
    # original name contains dots. An HTTP authority is already a DNS name.
    lookup_name =
      if scope == :absolute and method in @native_methods,
        do: absolute_name(name),
        else: name

    case backend(method, lookup_name, family) do
      {:error, reason} when reason in [:nxdomain, :notfound, :no_data] ->
        lookup_methods(name, family, rest, scope)

      result ->
        result
    end
  end

  defp backend(:string, name, family) do
    case :inet.parse_address(name) do
      {:ok, address} when family == :inet and tuple_size(address) == 4 -> {:ok, [address]}
      {:ok, address} when family == :inet6 and tuple_size(address) == 8 -> {:ok, [address]}
      _ -> {:error, :nxdomain}
    end
  end

  defp backend(:file, name, family),
    do: :inet_hosts.gethostbyname(name, family) |> addresses(family)

  defp backend(:dns, name, family) do
    # URL authorities identify absolute hosts, not local search-path aliases.
    # A trailing dot prevents a failed public lookup being replaced by a query
    # for host.local-domain, or its error being replaced by that alias' miss.
    name |> absolute_name() |> :inet_res.gethostbyname(family) |> addresses(family)
  end

  defp backend(method, name, family) when method in @native_methods,
    do: :inet_gethost_native.gethostbyname(name, family) |> addresses(family)

  defp backend(_method, _name, _family), do: {:error, :unsupported_lookup_method}

  defp absolute_name(name), do: if(List.last(name) == ?., do: name, else: name ++ ~c".")

  defp addresses(result, family) do
    case result do
      {:ok, {:hostent, _name, _aliases, ^family, _width, [_ | _] = addresses}} ->
        {:ok, addresses}

      {:ok, {:hostent, _name, _aliases, ^family, _width, []}} ->
        {:error, :nxdomain}

      {:error, _} = error ->
        error

      _ ->
        {:error, :invalid_lookup_result}
    end
  end
end

# end of resolver_backend.ex
