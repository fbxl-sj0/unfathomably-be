# Project: Unfathomably BE
# File: ca_store.ex
# Purpose: Read the selected CA bundle without the affected emSign cross-certificate.
# Responsibilities: PEM parsing, exact certificate filtering and bundle caching.
# Does not contain hostname validation, remote pinning or request override policy.

defmodule Pleroma.HTTP.CAStore do
  @moduledoc """
  Filters the affected emSign ECC Root CA - G3 cross-signed certificate from
  outbound HTTP CA bundles by its exact DER fingerprint. The incident
  compromised eight intermediate CA private keys, not this certificate's key;
  those intermediate SPKIs are rejected separately by `TLSKeyBlocklist`.

  The check is against the SHA-256 fingerprint of the complete DER certificate,
  not a display name, so unaffected emSign roots remain trusted.
  """

  @cache_key {__MODULE__, :selected_bundle}
  @affected_em_sign_cross_certificate_sha256 Base.decode16!(
                                               "86A1ECBA089C4A8D3BBE2734C612BA341D813E043CF9E8A862CD5C57A36BBE6B",
                                               case: :mixed
                                             )

  @spec cacerts(binary() | [char()]) :: [binary()]
  def cacerts(path) when is_binary(path) or is_list(path) do
    path = path |> to_string() |> Path.expand()

    case File.stat(path) do
      {:ok, stat} -> cached_cacerts(path, stat.size, stat.mtime)
      {:error, reason} -> raise ArgumentError, "cannot read CA bundle #{path}: #{inspect(reason)}"
    end
  end

  @doc false
  @spec filter_cacerts([binary()]) :: [binary()]
  def filter_cacerts(certificates) when is_list(certificates) do
    certificates
    |> Enum.reduce([], fn
      der, acc when is_binary(der) ->
        if :crypto.hash(:sha256, der) == @affected_em_sign_cross_certificate_sha256 do
          acc
        else
          [der | acc]
        end

      _invalid_certificate, _acc ->
        raise ArgumentError, "CA list must contain DER certificates"
    end)
    |> Enum.reverse()
  end

  def filter_cacerts(_certificates),
    do: raise(ArgumentError, "CA list must contain DER certificates")

  defp cached_cacerts(path, size, mtime) do
    case :persistent_term.get(@cache_key, :not_loaded) do
      {^path, ^size, ^mtime, certificates} ->
        certificates

      _ ->
        certificates = load_cacerts(path)
        :persistent_term.put(@cache_key, {path, size, mtime, certificates})
        certificates
    end
  end

  defp load_cacerts(path) do
    certificates =
      path
      |> File.read!()
      |> :public_key.pem_decode()
      |> Enum.reduce([], fn
        {:Certificate, der, _encoding}, acc when is_binary(der) ->
          if :crypto.hash(:sha256, der) == @affected_em_sign_cross_certificate_sha256 do
            acc
          else
            [der | acc]
          end

        _other_pem_entry, acc ->
          acc
      end)
      |> Enum.reverse()

    if certificates == [] do
      raise ArgumentError, "CA bundle #{path} contains no usable certificates"
    end

    certificates
  end
end

# end of ca_store.ex
