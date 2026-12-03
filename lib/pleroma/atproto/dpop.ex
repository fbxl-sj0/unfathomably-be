# Unfathomably BE
# ----------------
#
# File: atproto/dpop.ex
#
# Purpose:
#   Sign and send AT Protocol OAuth requests bound to a per-session DPoP key.
#
# Responsibilities:
#   - generate private ES256 keys for OAuth sessions
#   - create unique RFC 9449 proof JWTs for HTTP requests
#   - bind resource requests to their access token
#   - accept and rotate mandatory server DPoP nonces
#
# This file intentionally does NOT discover OAuth servers, persist keys, or
# decide which repository permissions a user should grant.

defmodule Pleroma.ATProto.DPoP do
  alias Pleroma.HTTP

  @maximum_key_bytes 8_192
  @coordinate_bytes 32
  @encoded_coordinate_bytes 43

  # SEC 2 defines this group order for secp256r1/P-256. Reject out-of-range
  # private scalars instead of depending on a crypto provider reducing them.
  @p256_order 0xFFFFFFFF_00000000_FFFFFFFF_FFFFFFFF_BCE6FAAD_A7179E84_F3B9CAC2_FC632551
  @foreign_key_parameters ~w(k n e p q dp dq qi oth)

  @doc "Generates a serialized private P-256 key for one OAuth session."
  def generate_key do
    key = JOSE.JWK.generate_key({:ec, "P-256"})
    {_fields, private_map} = JOSE.JWK.to_map(key)
    {:ok, Jason.encode!(private_map)}
  rescue
    _error -> {:error, :dpop_key_generation_failed}
  end

  @doc "Creates one unique DPoP proof for the exact HTTP method and URL."
  def proof(method, url, key_json, nonce \\ nil, access_token \\ nil)

  def proof(method, url, key_json, nonce, access_token)
      when is_binary(url) and is_binary(key_json) and
             byte_size(key_json) <= @maximum_key_bytes do
    with {:ok, private_map} <- Jason.decode(key_json),
         {:ok, key, public_map} <- import_key(private_map) do
      claims =
        %{
          "htm" => method |> to_string() |> String.upcase(),
          "htu" => normalized_htu(url),
          "iat" => System.system_time(:second),
          "jti" => random_token()
        }
        |> maybe_put("nonce", nonce)
        |> maybe_put_ath(access_token)

      signed =
        JOSE.JWT.sign(
          key,
          %{"alg" => "ES256", "typ" => "dpop+jwt", "jwk" => public_map},
          claims
        )

      {_jws, compact} = JOSE.JWS.compact(signed)
      {:ok, compact}
    else
      _error -> {:error, :invalid_dpop_key}
    end
  rescue
    _error -> {:error, :dpop_signing_failed}
  end

  def proof(_method, _url, _key_json, _nonce, _access_token),
    do: {:error, :invalid_dpop_key}

  # RFC 7518 requires full-width EC coordinates and private scalars, including
  # leading zero bytes. JOSE imports are intentionally permissive, so validate
  # our persisted signing key before trusting it or copying fields to the wire.
  defp import_key(%{"kty" => "EC", "crv" => "P-256"} = private_map) do
    with true <- signing_purpose?(private_map),
         false <- Enum.any?(@foreign_key_parameters, &Map.has_key?(private_map, &1)),
         {:ok, x} <- decode_coordinate(private_map["x"]),
         {:ok, y} <- decode_coordinate(private_map["y"]),
         {:ok, private} <- decode_coordinate(private_map["d"]),
         scalar <- :binary.decode_unsigned(private),
         true <- scalar > 0 and scalar < @p256_order,
         {public, _private} <- :crypto.generate_key(:ecdh, :secp256r1, private),
         true <- public == <<4, x::binary, y::binary>>,
         %JOSE.JWK{} = key <-
           private_map |> Map.take(~w(kty crv x y d)) |> JOSE.JWK.from_map() do
      # RFC 9449 requires a public JWK. Do not export arbitrary stored metadata
      # or fields from another key type through the proof header.
      {:ok, key, Map.take(private_map, ~w(kty crv x y))}
    else
      _error -> {:error, :invalid_dpop_key}
    end
  rescue
    _error -> {:error, :invalid_dpop_key}
  end

  defp import_key(_key), do: {:error, :invalid_dpop_key}

  defp decode_coordinate(value)
       when is_binary(value) and byte_size(value) == @encoded_coordinate_bytes do
    with {:ok, coordinate} <- Base.url_decode64(value, padding: false),
         true <- byte_size(coordinate) == @coordinate_bytes,
         ^value <- Base.url_encode64(coordinate, padding: false) do
      {:ok, coordinate}
    else
      _error -> {:error, :invalid_coordinate}
    end
  end

  defp decode_coordinate(_value), do: {:error, :invalid_coordinate}

  defp signing_purpose?(key) do
    optional_value?(key, "alg", "ES256") and optional_value?(key, "use", "sig") and
      signing_operations?(key)
  end

  defp optional_value?(key, field, expected) do
    case Map.fetch(key, field) do
      :error -> true
      {:ok, ^expected} -> true
      _other -> false
    end
  end

  defp signing_operations?(key) do
    case Map.fetch(key, "key_ops") do
      :error -> true
      {:ok, operations} -> operations in [["sign"], ["sign", "verify"], ["verify", "sign"]]
    end
  end

  @doc """
  Sends a DPoP request and retries once when a server rotates its nonce.

  AT Protocol requires a nonce on every response to a DPoP request. Rejecting
  a response without it prevents an OAuth token from silently degrading to a
  bearer token when a PDS or authorization proxy is misconfigured.
  """
  def request(method, url, body, headers, access_token, key_json, nonce, nonce_callback, options)
      when is_function(nonce_callback, 1) do
    do_request(
      method,
      url,
      body,
      headers,
      access_token,
      key_json,
      nonce,
      nonce_callback,
      options,
      false
    )
  end

  defp do_request(
         method,
         url,
         body,
         headers,
         access_token,
         key_json,
         nonce,
         nonce_callback,
         options,
         retried?
       ) do
    with {:ok, proof} <- proof(method, url, key_json, nonce, access_token),
         request_headers <-
           [{"dpop", proof} | maybe_authorization(headers, access_token)],
         {:ok, response} <- HTTP.request(method, url, body, request_headers, options),
         response_nonce when is_binary(response_nonce) <-
           response_header(response.headers, "dpop-nonce") do
      nonce_callback.(response_nonce)

      if not retried? and response.status in [400, 401] and response_nonce != nonce do
        do_request(
          method,
          url,
          body,
          headers,
          access_token,
          key_json,
          response_nonce,
          nonce_callback,
          options,
          true
        )
      else
        {:ok, response, response_nonce}
      end
    else
      nil -> {:error, :missing_dpop_nonce}
      error -> error
    end
  end

  defp normalized_htu(url) do
    url
    |> URI.parse()
    |> Map.put(:query, nil)
    |> Map.put(:fragment, nil)
    |> URI.to_string()
  end

  defp maybe_authorization(headers, token) when is_binary(token),
    do: [{"authorization", "DPoP #{token}"} | headers]

  defp maybe_authorization(headers, _token), do: headers

  defp maybe_put(map, _key, value) when not is_binary(value) or value == "", do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  defp maybe_put_ath(claims, token) when is_binary(token) do
    Map.put(
      claims,
      "ath",
      token |> then(&:crypto.hash(:sha256, &1)) |> Base.url_encode64(padding: false)
    )
  end

  defp maybe_put_ath(claims, _token), do: claims

  defp response_header(headers, name) when is_list(headers) do
    name = String.downcase(name)

    Enum.find_value(headers, fn
      {key, value} when is_binary(key) and is_binary(value) ->
        if String.downcase(key) == name, do: value

      _header ->
        nil
    end)
  end

  defp response_header(_headers, _name), do: nil

  defp random_token do
    24 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
  end
end

# end of atproto/dpop.ex
