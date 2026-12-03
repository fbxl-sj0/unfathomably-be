# Project: Unfathomably outbound HTTP
# File: tls.ex
# Purpose: Build a verified TLS option list from the configured CA bundle.
# Responsibilities: Filter trust roots and preserve safe caller TLS settings.
# Does not contain request routing, hostname-specific verification or pinning.

defmodule Pleroma.HTTP.TLS do
  @default_depth 20

  @doc false
  @spec ssl_options(keyword()) :: keyword()
  def ssl_options(options \\ [])

  def ssl_options(options) when is_list(options) do
    unless Keyword.keyword?(options) do
      raise ArgumentError, "TLS options must be a keyword list"
    end

    cacerts = configured_cacerts(options)

    options
    |> Keyword.delete(:cacertfile)
    |> Keyword.put(:cacerts, cacerts)
    |> Keyword.put(:verify, :verify_peer)
    |> Keyword.put_new(:depth, @default_depth)
    |> Keyword.put(:partial_chain, &Pleroma.HTTP.HackneyTLS.reject_partial_chain/1)
  end

  def ssl_options(_options),
    do: raise(ArgumentError, "TLS options must be a keyword list")

  defp configured_cacerts(options) do
    case {Keyword.fetch(options, :cacerts), Keyword.fetch(options, :cacertfile)} do
      {{:ok, _cacerts}, {:ok, _path}} ->
        raise ArgumentError, "configure either cacerts or cacertfile, not both"

      {{:ok, cacerts}, :error} ->
        Pleroma.HTTP.CAStore.filter_cacerts(cacerts)

      {:error, {:ok, path}} ->
        Pleroma.HTTP.CAStore.cacerts(path)

      {:error, :error} ->
        Pleroma.HTTP.CAStore.cacerts(default_bundle_path())
    end
  end

  defp default_bundle_path do
    case System.get_env("SSL_CERT_FILE") do
      path when is_binary(path) and path != "" -> path
      _ -> CAStore.file_path()
    end
  end
end

# end of tls.ex
