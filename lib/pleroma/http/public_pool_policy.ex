# Project: Unfathomably Backend
# File: public_pool_policy.ex
# Purpose:
#   Apply public-address restrictions to HTTP pools and the narrow local peer
#   exception used by isolated development and test federation stacks.
# Responsibilities:
#   - Keep federation, rich-media, and media requests public-only by default.
#   - Permit configured .test peers or exact HTTP/HTTPS origins in dev/test federation.
#   - Reapply the policy to each redirected request URI.
# This file intentionally does not contain:
#   HTTP transport calls, DNS resolution, or runtime environment loading.

defmodule Pleroma.HTTP.PublicPoolPolicy do
  @moduledoc false

  @protected_pools [:federation, :rich_media, :media]
  @test_environments ["dev", "test"]

  def enforce(options, %URI{} = uri, mix_env, configured_peers) when is_list(options) do
    pool = Keyword.get(options, :pool) || :federation

    cond do
      pool == :federation and private_test_peer?(uri, mix_env, configured_peers) ->
        Keyword.put(options, :public_only, false)

      pool in @protected_pools ->
        Keyword.put(options, :public_only, true)

      true ->
        options
    end
  end

  # Resolver admission and transport must agree on the same explicit origins.
  # This exception changes address eligibility only; HTTPS still verifies TLS.
  def test_origin?(%URI{scheme: scheme, host: host, userinfo: nil} = uri, mix_env, origins)
      when scheme in ["http", "https"] and mix_env in @test_environments and
             is_binary(host) and is_list(origins) do
    Enum.any?(origins, &exact_test_origin?(&1, uri))
  end

  def test_origin?(_uri, _mix_env, _origins), do: false

  defp private_test_peer?(uri, mix_env, configured_peers) do
    test_origin?(uri, mix_env, configured_peers) or
      legacy_private_test_peer?(uri, mix_env, configured_peers)
  end

  defp legacy_private_test_peer?(
         %URI{scheme: "http", host: host, userinfo: nil} = uri,
         mix_env,
         configured_peers
       )
       when mix_env in @test_environments and is_binary(host) and is_list(configured_peers) do
    hostname = String.downcase(host)

    Enum.any?(configured_peers, fn peer ->
      is_binary(peer) and legacy_test_peer?(String.trim(peer), hostname, uri.port)
    end)
  end

  defp legacy_private_test_peer?(_uri, _mix_env, _configured_peers), do: false

  defp legacy_test_peer?(configured_peer, hostname, port) when port in [nil, 80] do
    String.downcase(configured_peer) == hostname and String.ends_with?(hostname, ".test")
  end

  defp legacy_test_peer?(_configured_peer, _hostname, _port), do: false

  defp exact_test_origin?(configured_origin, %URI{scheme: scheme, host: hostname} = uri)
       when is_binary(configured_origin) do
    case URI.new(String.trim(configured_origin)) do
      {:ok,
       %URI{
         scheme: ^scheme,
         host: configured_hostname,
         userinfo: nil,
         path: path,
         query: nil,
         fragment: nil
       } = configured_uri}
      when is_binary(configured_hostname) and path in [nil, "", "/"] ->
        String.downcase(configured_hostname) == String.downcase(hostname) and
          effective_port(uri) in 1..65_535 and
          effective_port(configured_uri) == effective_port(uri)

      _uri ->
        false
    end
  end

  defp exact_test_origin?(_configured_origin, _uri), do: false

  # A manually constructed URI can omit the port; normalize it by scheme.
  defp effective_port(%URI{scheme: scheme, port: nil}), do: URI.default_port(scheme)
  defp effective_port(%URI{port: port}), do: port
end

# end of public_pool_policy.ex
