# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: keys.ex
# Purpose: generate and decode supported actor key material.
# Responsibilities: bounded public Ed25519 encodings and exact assertion delegation.
# This file does not authenticate inbox requests or fetch remote key documents.

defmodule Pleroma.Keys do
  @base58btc_alphabet "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
  @ed25519_multicodec <<0xED, 0x01>>
  @mldsa44_multicodec <<0x90, 0x24>>
  @mldsa44_public_key_bytes 1_312
  @ed25519_spki_prefix <<0x30, 0x2A, 0x30, 0x05, 0x06, 0x03, 0x2B, 0x65, 0x70, 0x03, 0x21, 0x00>>
  @maximum_actor_key_methods 16
  # Match the bounded key-document budget, including serialized history.
  @maximum_signature_key_bytes 65_536
  @maximum_signature_key_id_bytes 2048
  # Preserve the existing five-rotation retention policy.
  @maximum_signature_key_history 5
  @signature_pem_boundaries [
    {"-----BEGIN PUBLIC KEY-----", "-----END PUBLIC KEY-----"},
    {"-----BEGIN RSA PUBLIC KEY-----", "-----END RSA PUBLIC KEY-----"}
  ]
  # A 2,420-byte ML-DSA-44 signature encodes to 3,227 base64url characters.
  @maximum_multibase_bytes 4_096
  # A 32-byte Ed25519 public key occupies 43 unpadded base64url characters.
  @ed25519_jwk_x_chars 43

  # Native generation of RSA keys is only available since OTP 20+ and in default build conditions
  # We try at compile time to generate natively an RSA key otherwise we fallback on the old way.
  try do
    _ = :public_key.generate_key({:rsa, 2048, 65_537})

    def generate_rsa_pem do
      key = :public_key.generate_key({:rsa, 2048, 65_537})
      entry = :public_key.pem_entry_encode(:RSAPrivateKey, key)
      pem = :public_key.pem_encode([entry]) |> String.trim_trailing()
      {:ok, pem}
    end
  rescue
    _ ->
      def generate_rsa_pem do
        port = Port.open({:spawn, "openssl genrsa"}, [:binary])

        {:ok, pem} =
          receive do
            {^port, {:data, pem}} -> {:ok, pem}
          end

        Port.close(port)

        if Regex.match?(~r/RSA PRIVATE KEY/, pem) do
          {:ok, pem}
        else
          :error
        end
      end
  end

  def keys_from_pem(pem) when is_binary(pem) do
    with [private_key_code] <- :public_key.pem_decode(pem),
         private_key <- :public_key.pem_entry_decode(private_key_code),
         {:RSAPrivateKey, _, modulus, exponent, _, _, _, _, _, _, _} <- private_key do
      {:ok, private_key, {:RSAPublicKey, modulus, exponent}}
    else
      error -> {:error, error}
    end
  rescue
    _ -> {:error, :invalid_pem}
  catch
    _, _ -> {:error, :invalid_pem}
  end

  def keys_from_pem(_pem), do: {:error, :invalid_pem}

  @doc "Decodes every supported public key in a PEM bundle."
  def public_keys_from_pem(pem) when is_binary(pem) do
    pem
    |> :public_key.pem_decode()
    |> Enum.flat_map(fn entry ->
      case public_key_from_pem_entry(entry) do
        {:ok, public_key} -> [public_key]
        _ -> []
      end
    end)
  rescue
    _ -> []
  catch
    _, _ -> []
  end

  def public_keys_from_pem(_), do: []

  @doc "Encodes a raw Ed25519 public key as SubjectPublicKeyInfo PEM."
  def ed25519_public_key_to_pem(public_key)
      when is_binary(public_key) and byte_size(public_key) == 32 do
    encoded = Base.encode64(@ed25519_spki_prefix <> public_key)
    "-----BEGIN PUBLIC KEY-----\n#{encoded}\n-----END PUBLIC KEY-----"
  end

  @doc "Extracts bounded, actor-controlled Ed25519 verification methods."
  def ed25519_public_key_pems(%{"id" => actor_id} = actor) when is_binary(actor_id) do
    actor
    |> actor_key_methods(actor_id)
    |> Enum.flat_map(fn method ->
      case ed25519_public_key_from_method(method) do
        {:ok, public_key} -> [ed25519_public_key_to_pem(public_key)]
        _ -> []
      end
    end)
    |> Enum.uniq()
  end

  def ed25519_public_key_pems(_), do: []

  @doc "Resolves exactly one Ed25519 key explicitly delegated for assertions."
  def ed25519_assertion_key(%{"id" => actor_id} = actor, key_id)
      when is_binary(actor_id) and is_binary(key_id) do
    assertions =
      actor
      |> Map.get("assertionMethod", [])
      |> List.wrap()
      |> Enum.take(@maximum_actor_key_methods)

    methods =
      assertions ++
        (actor
         |> Map.get("verificationMethod", [])
         |> List.wrap()
         |> Enum.take(@maximum_actor_key_methods)) ++
        (actor
         |> Map.get("publicKey", [])
         |> List.wrap()
         |> Enum.take(@maximum_actor_key_methods))

    matches =
      methods
      |> Enum.filter(fn
        %{"id" => ^key_id} = method ->
          Map.has_key?(method, "publicKeyMultibase") or Map.has_key?(method, "publicKeyJwk")

        _ ->
          false
      end)
      |> Enum.uniq()

    with true <- Enum.any?(assertions, &(assertion_id(&1) == key_id)),
         [method] <- matches,
         true <- method["controller"] == actor_id,
         true <- not Map.has_key?(method, "owner") or method["owner"] == actor_id,
         true <- not Map.has_key?(method, "@id") or method["@id"] == key_id,
         false <- Map.has_key?(method, "secretKeyMultibase"),
         false <- is_map(method["publicKeyJwk"]) and Map.has_key?(method["publicKeyJwk"], "d"),
         true <-
           Map.has_key?(method, "publicKeyMultibase") != Map.has_key?(method, "publicKeyJwk"),
         {:ok, key} <- ed25519_public_key_from_method(method) do
      {:ok, key}
    else
      _ -> {:error, :invalid_assertion_key}
    end
  end

  def ed25519_assertion_key(_actor, _key_id), do: {:error, :invalid_assertion_key}

  @doc "Resolves exactly one ML-DSA-44 key explicitly delegated for assertions."
  def mldsa44_assertion_key(%{"id" => actor_id} = actor, key_id)
      when is_binary(actor_id) and is_binary(key_id) do
    assertion_methods = actor |> Map.get("assertionMethod", []) |> List.wrap()

    methods =
      (actor_key_methods(actor, actor_id) ++ Enum.filter(assertion_methods, &is_map/1))
      |> Enum.filter(&(assertion_id(&1) == key_id))
      |> Enum.uniq()

    with true <- Enum.any?(assertion_methods, &(assertion_id(&1) == key_id)),
         [method] <- methods,
         true <- actor_controls_key_method?(method, actor_id),
         true <- method["type"] == "Multikey",
         false <- Map.has_key?(method, "secretKeyMultibase"),
         {:ok, public_key} <- mldsa44_public_key_from_method(method) do
      {:ok, public_key}
    else
      _ -> {:error, :invalid_assertion_key}
    end
  end

  def mldsa44_assertion_key(_actor, _key_id), do: {:error, :invalid_assertion_key}

  @doc "Selects the exact actor-controlled key named by an HTTP signature."
  @spec signature_public_keys(map(), binary()) :: {:ok, [term()]} | {:error, atom()}
  def signature_public_keys(%{ap_id: actor_id} = user, key_id) when is_binary(key_id) do
    case signature_key_methods(Map.get(user, :actor_extensions), actor_id) do
      :legacy ->
        available_signature_keys(bounded_public_keys(Map.get(user, :public_key)))

      {:ok, methods} ->
        case exact_signature_keys(methods, key_id) do
          {:ok, _keys} = result ->
            result

          error when key_id == actor_id ->
            case actor_uri_signature_key(user) do
              {:ok, _keys} = result -> result
              _error -> error
            end

          error ->
            error
        end

      :error ->
        {:error, :invalid_signature}
    end
  end

  def signature_public_keys(_user, _key_id), do: {:error, :invalid_signature}

  @doc "Extracts bounded named RSA and Ed25519 keys without losing their material."
  @spec actor_public_key_pems(map()) :: [binary()]
  def actor_public_key_pems(%{"id" => actor_id} = actor) when is_binary(actor_id) do
    case signature_key_methods(actor, actor_id) do
      {:ok, methods} ->
        methods
        |> Enum.map(& &1["publicKeyPem"])
        |> Enum.filter(&is_binary/1)

      _ ->
        []
    end
  end

  def actor_public_key_pems(_actor), do: []

  @doc "Retains key identifiers and ownership for one previous actor-key snapshot."
  @spec public_key_history_entry(map()) :: binary() | nil
  def public_key_history_entry(%{ap_id: actor_id} = user) when is_binary(actor_id) do
    case signature_key_methods(Map.get(user, :actor_extensions), actor_id) do
      {:ok, [_ | _] = methods} ->
        entry =
          Jason.encode!(%{
            "type" => "UnfathomablyNamedSigningKeys",
            "actor" => actor_id,
            "methods" => Enum.sort_by(methods, & &1["id"])
          })

        if byte_size(entry) <= @maximum_signature_key_bytes, do: entry

      :legacy ->
        pem = Map.get(user, :public_key)
        if bounded_public_keys(pem) != [], do: pem

      _ ->
        nil
    end
  end

  def public_key_history_entry(_user), do: nil

  @doc "Decodes previous keys, preserving compatibility with existing PEM-only rows."
  @spec public_key_history_keys(term(), term()) :: [term()]
  def public_key_history_keys(entry, actor_id) do
    case historical_key_methods(entry, actor_id) do
      {:ok, methods} -> Enum.flat_map(methods, &signature_method_public_keys/1)
      :legacy -> bounded_public_keys(entry)
      :error -> []
    end
  end

  @doc "Selects historical keys by their original name, not the current PEM bundle."
  @spec historical_signature_public_keys(map(), binary()) :: [term()]
  def historical_signature_public_keys(%{ap_id: actor_id} = user, key_id)
      when is_binary(actor_id) and is_binary(key_id) do
    allow_legacy = legacy_history_key_allowed?(user, key_id)

    user
    |> Map.get(:public_key_history, [])
    |> List.wrap()
    |> Enum.take(@maximum_signature_key_history)
    |> Enum.flat_map(fn entry ->
      case historical_key_methods(entry, actor_id) do
        {:ok, methods} ->
          case exact_signature_keys(methods, key_id) do
            {:ok, public_keys} -> public_keys
            _ -> []
          end

        :legacy ->
          if allow_legacy, do: bounded_public_keys(entry), else: []

        :error ->
          []
      end
    end)
    |> Enum.uniq()
    |> Enum.take(@maximum_actor_key_methods)
  end

  def historical_signature_public_keys(_user, _key_id), do: []

  # The existing JSONB extensions retain original key records while normalized
  # actor rendering still owns publicKey. An empty legacy cache has no names
  # to bind; once a peer declares names, a different name cannot borrow a key.
  defp signature_key_methods(extensions, actor_id) when is_map(extensions) do
    fields = ["publicKey", "verificationMethod", "assertionMethod"]
    declarations = Enum.flat_map(fields, &List.wrap(extensions[&1]))

    named? =
      Enum.any?(declarations, fn
        method when is_map(method) ->
          is_binary(method["id"]) or is_binary(method["@id"])

        reference when is_binary(reference) ->
          true

        _ ->
          false
      end)

    cond do
      length(declarations) > @maximum_actor_key_methods * 3 ->
        :error

      not named? ->
        :legacy

      true ->
        assertion_ids =
          extensions
          |> Map.get("assertionMethod", [])
          |> List.wrap()
          |> Enum.map(&assertion_id/1)
          |> Enum.reject(&is_nil/1)
          |> MapSet.new()

        methods =
          extensions
          |> actor_key_methods(actor_id)
          |> Enum.flat_map(&normalized_signature_method(&1, actor_id, assertion_ids))
          |> Enum.uniq()

        {:ok, methods}
    end
  end

  defp signature_key_methods(_extensions, _actor_id), do: :legacy

  defp normalized_signature_method(method, actor_id, assertion_ids) do
    id = method["id"] || method["@id"]

    with true <- is_binary(id) and byte_size(id) in 1..@maximum_signature_key_id_bytes,
         {:ok, public_key} <- signature_method_public_key(method) do
      case public_key do
        {:mldsa44, _key} ->
          if MapSet.member?(assertion_ids, id) do
            [
              %{
                "id" => id,
                "owner" => actor_id,
                "type" => "Multikey",
                "algorithm" => "ml-dsa-44",
                "publicKeyMultibase" => method["publicKeyMultibase"]
              }
            ]
          else
            []
          end

        _other_key ->
          [
            %{
              "id" => id,
              "owner" => actor_id,
              "publicKeyPem" => signature_public_key_pem(public_key)
            }
          ]
      end
    else
      _ -> []
    end
  end

  defp signature_method_public_key(%{"publicKeyPem" => pem} = method) do
    conflicting = ["publicKeyJwk", "publicKeyMultibase", "secretKeyMultibase", "privateKeyPem"]

    with false <- Enum.any?(conflicting, &Map.has_key?(method, &1)),
         [public_key] <- pem |> normalize_signature_pem() |> bounded_public_keys(),
         true <- supported_signature_public_key?(public_key) do
      {:ok, public_key}
    else
      _ -> {:error, :invalid_public_key}
    end
  end

  defp signature_method_public_key(method) do
    case mldsa44_public_key_from_method(method) do
      {:ok, key} ->
        forbidden = [
          "publicKeyJwk",
          "secretKeyMultibase",
          "privateKeyMultibase",
          "privateKeyPem"
        ]

        with true <- method["type"] == "Multikey",
             false <- Enum.any?(forbidden, &Map.has_key?(method, &1)) do
          {:ok, {:mldsa44, key}}
        else
          _ -> {:error, :invalid_public_key}
        end

      _ ->
        with {:ok, key} <- ed25519_public_key_from_method(method) do
          {:ok, {:ed25519, key}}
        end
    end
  end

  defp supported_signature_public_key?({:RSAPublicKey, modulus, exponent}),
    do: is_integer(modulus) and modulus > 0 and is_integer(exponent) and exponent > 0

  defp supported_signature_public_key?({:ed25519, key}),
    do: is_binary(key) and byte_size(key) == 32

  defp supported_signature_public_key?({:mldsa44, key}),
    do: is_binary(key) and byte_size(key) == @mldsa44_public_key_bytes

  defp supported_signature_public_key?(_key), do: false

  defp signature_public_key_pem({:ed25519, key}), do: ed25519_public_key_to_pem(key)

  defp signature_public_key_pem({:RSAPublicKey, _modulus, _exponent} = key) do
    :public_key.pem_encode([:public_key.pem_entry_encode(:SubjectPublicKeyInfo, key)])
  end

  # snac can append descriptive text after one PEM block. Retain that harmless
  # compatibility case, but do not normalize a second public/private key away.
  defp normalize_signature_pem(pem)
       when is_binary(pem) and byte_size(pem) <= @maximum_signature_key_bytes do
    pem = String.trim(pem)

    Enum.find_value(@signature_pem_boundaries, fn {begin_marker, end_marker} ->
      with true <- String.starts_with?(pem, begin_marker),
           {offset, size} <- :binary.match(pem, end_marker),
           length = offset + size,
           remainder = binary_part(pem, length, byte_size(pem) - length),
           false <- String.contains?(remainder, "-----BEGIN ") do
        binary_part(pem, 0, length)
      else
        _ -> nil
      end
    end)
  rescue
    _ -> nil
  end

  defp normalize_signature_pem(_pem), do: nil

  defp bounded_public_keys(pem)
       when is_binary(pem) and byte_size(pem) <= @maximum_signature_key_bytes do
    pem
    |> public_keys_from_pem()
    |> Enum.filter(&supported_signature_public_key?/1)
    |> Enum.take(@maximum_actor_key_methods)
  end

  defp bounded_public_keys(_pem), do: []

  defp available_signature_keys([_ | _] = keys), do: {:ok, keys}
  defp available_signature_keys([]), do: {:error, :key_unavailable}

  # Some ActivityPub servers use the actor URI itself as the HTTP signing key
  # ID and expose its RSA PEM through linked key resources. Keep this alias
  # actor-scoped and unambiguous: only the actor's single current PEM key may
  # stand in for that exact URI. Named and historical keys remain exact-match.
  defp actor_uri_signature_key(%{public_key: pem}) when is_binary(pem) do
    # Actors may publish several current keys under one actor-URI key ID.
    # Keep candidate verification bounded to prevent signature CPU amplification.
    case bounded_public_keys(pem) do
      [_ | _] = public_keys when length(public_keys) <= 8 -> {:ok, public_keys}
      _ -> {:error, :invalid_signature}
    end
  end

  defp actor_uri_signature_key(_user), do: {:error, :invalid_signature}

  defp exact_signature_keys(methods, key_id) do
    keys =
      methods
      |> Enum.filter(&(&1["id"] == key_id))
      |> Enum.flat_map(&signature_method_public_keys/1)
      |> Enum.uniq()

    # One identifier naming contradictory keys is not a rotation snapshot.
    # Reject that ambiguous document rather than selecting its first key.
    case keys do
      [key] -> {:ok, [key]}
      _ -> {:error, :invalid_signature}
    end
  end

  defp signature_method_public_keys(method) do
    case signature_method_public_key(method) do
      {:ok, public_key} -> [public_key]
      _ -> []
    end
  end

  defp historical_key_methods(entry, actor_id)
       when is_binary(entry) and byte_size(entry) <= @maximum_signature_key_bytes do
    case Jason.decode(entry) do
      {:ok,
       %{"type" => "UnfathomablyNamedSigningKeys", "actor" => ^actor_id, "methods" => methods}}
      when is_list(methods) ->
        assertion_methods =
          methods
          |> Enum.filter(&(&1["algorithm"] == "ml-dsa-44"))
          |> Enum.map(& &1["id"])

        signature_key_methods(
          %{"publicKey" => methods, "assertionMethod" => assertion_methods},
          actor_id
        )

      {:ok, _document} ->
        :error

      {:error, _reason} ->
        :legacy
    end
  end

  defp historical_key_methods(_entry, _actor_id), do: :error

  # Old rows stored only PEM, not a key ID. Do not invent identifiers for those
  # rows. Keep them for unnamed legacy actors and a sole, explicitly declared
  # conventional main key; multiple/custom named keys need actual named history.
  defp legacy_history_key_allowed?(%{ap_id: actor_id} = user, key_id) do
    case signature_key_methods(Map.get(user, :actor_extensions), actor_id) do
      :legacy ->
        true

      {:ok, [%{"id" => ^key_id}]} ->
        key_id in [actor_id <> "#main-key", actor_id <> "/main-key", actor_id <> "/publickey"]

      _ ->
        false
    end
  end

  defp assertion_id(value) when is_binary(value), do: value
  defp assertion_id(%{"id" => id}) when is_binary(id), do: id
  defp assertion_id(_value), do: nil

  @doc "Decodes an Ed25519 did:key identifier into its raw 32-byte public key."
  @spec ed25519_public_key_from_did_key(String.t()) ::
          {:ok, binary()} | {:error, :invalid_ed25519_did_key}
  def ed25519_public_key_from_did_key("did:key:z" <> encoded)
      when byte_size(encoded) > 0 and byte_size(encoded) <= @maximum_multibase_bytes do
    with {:ok, decoded} <- decode_base58btc(encoded),
         <<@ed25519_multicodec::binary, public_key::binary-size(32)>> <- decoded do
      {:ok, public_key}
    else
      _ -> {:error, :invalid_ed25519_did_key}
    end
  end

  def ed25519_public_key_from_did_key(_did_key),
    do: {:error, :invalid_ed25519_did_key}

  @doc "Decodes a bounded base58-btc Multibase value."
  @spec decode_multibase_base58btc(String.t(), pos_integer()) ::
          {:ok, binary()} | {:error, :invalid_base58btc_multibase}
  def decode_multibase_base58btc("z" <> encoded, maximum_decoded_bytes)
      when byte_size(encoded) > 0 and byte_size(encoded) <= @maximum_multibase_bytes and
             is_integer(maximum_decoded_bytes) and maximum_decoded_bytes > 0 and
             maximum_decoded_bytes <= 4_096 do
    with {:ok, decoded} <- decode_base58btc(encoded),
         true <- byte_size(decoded) <= maximum_decoded_bytes do
      {:ok, decoded}
    else
      _ -> {:error, :invalid_base58btc_multibase}
    end
  end

  def decode_multibase_base58btc(_value, _maximum_decoded_bytes),
    do: {:error, :invalid_base58btc_multibase}

  @doc "Decodes a bounded base64url-no-pad Multibase value."
  @spec decode_multibase_base64url(String.t(), pos_integer()) ::
          {:ok, binary()} | {:error, :invalid_base64url_multibase}
  def decode_multibase_base64url("u" <> encoded, maximum_decoded_bytes)
      when byte_size(encoded) > 0 and byte_size(encoded) <= @maximum_multibase_bytes and
             is_integer(maximum_decoded_bytes) and maximum_decoded_bytes > 0 and
             maximum_decoded_bytes <= 4_096 do
    with {:ok, decoded} <- Base.url_decode64(encoded, padding: false),
         true <- byte_size(decoded) <= maximum_decoded_bytes,
         true <- Base.url_encode64(decoded, padding: false) == encoded do
      {:ok, decoded}
    else
      _ -> {:error, :invalid_base64url_multibase}
    end
  end

  def decode_multibase_base64url(_value, _maximum_decoded_bytes),
    do: {:error, :invalid_base64url_multibase}

  defp public_key_from_pem_entry(
         {:SubjectPublicKeyInfo, <<@ed25519_spki_prefix::binary, public_key::binary-size(32)>>,
          :not_encrypted}
       ) do
    {:ok, {:ed25519, public_key}}
  end

  defp public_key_from_pem_entry(entry) do
    {:ok, :public_key.pem_entry_decode(entry)}
  rescue
    _ -> {:error, :invalid_public_key}
  catch
    _, _ -> {:error, :invalid_public_key}
  end

  defp actor_key_methods(actor, actor_id) do
    assertions = actor |> Map.get("assertionMethod", []) |> List.wrap()

    assertion_ids =
      assertions
      |> Enum.filter(&is_binary/1)
      |> MapSet.new()

    inline_assertions = Enum.filter(assertions, &is_map/1)
    verification_methods = actor |> Map.get("verificationMethod", []) |> List.wrap()

    referenced_methods =
      if MapSet.size(assertion_ids) == 0 do
        verification_methods
      else
        Enum.filter(verification_methods, fn
          %{"id" => id} when is_binary(id) -> MapSet.member?(assertion_ids, id)
          _ -> false
        end)
      end

    actor
    |> Map.get("publicKey", [])
    |> List.wrap()
    |> Kernel.++(inline_assertions)
    |> Kernel.++(referenced_methods)
    |> Enum.filter(&actor_controls_key_method?(&1, actor_id))
    |> Enum.take(@maximum_actor_key_methods)
  end

  defp actor_controls_key_method?(method, actor_id) when is_map(method) do
    controller = method["controller"] || method["owner"]

    # The historical owner spelling remains supported, but a contradictory
    # controller/owner pair must not acquire authority through field precedence.
    controller == actor_id and
      optional_member?(method, "controller", [actor_id]) and
      optional_member?(method, "owner", [actor_id]) and
      consistent_method_id?(method)
  end

  defp actor_controls_key_method?(_method, _actor_id), do: false

  defp ed25519_public_key_from_method(
         %{
           "publicKeyJwk" => %{"kty" => "OKP", "crv" => "Ed25519", "x" => encoded} = jwk
         } = method
       )
       when is_binary(encoded) do
    unpadded =
      case encoded do
        <<key::binary-size(@ed25519_jwk_x_chars), "=">> -> key
        key when byte_size(key) == @ed25519_jwk_x_chars -> key
        _ -> nil
      end

    with false <- Map.has_key?(method, "publicKeyMultibase"),
         false <- Map.has_key?(method, "secretKeyMultibase"),
         true <- public_verification_jwk?(jwk),
         key when is_binary(key) <- unpadded,
         {:ok, public_key} <- Base.url_decode64(key, padding: false),
         true <- byte_size(public_key) == 32,
         ^key <- Base.url_encode64(public_key, padding: false) do
      {:ok, public_key}
    else
      _ -> {:error, :invalid_ed25519_jwk}
    end
  end

  defp ed25519_public_key_from_method(%{"publicKeyMultibase" => "z" <> encoded} = method)
       when byte_size(encoded) > 0 and byte_size(encoded) <= @maximum_multibase_bytes do
    with false <- Map.has_key?(method, "publicKeyJwk"),
         false <- Map.has_key?(method, "secretKeyMultibase"),
         {:ok, decoded} <- decode_base58btc(encoded),
         <<@ed25519_multicodec::binary, public_key::binary-size(32)>> <- decoded do
      {:ok, public_key}
    else
      _ -> {:error, :invalid_ed25519_multikey}
    end
  end

  defp ed25519_public_key_from_method(_method), do: {:error, :unsupported_public_key}

  defp mldsa44_public_key_from_method(%{"publicKeyMultibase" => multibase} = method)
       when is_binary(multibase) and byte_size(multibase) <= @maximum_multibase_bytes do
    with false <- Map.has_key?(method, "publicKeyJwk"),
         false <- Map.has_key?(method, "privateKeyMultibase"),
         {:ok, decoded} <- decode_mldsa44_multibase(multibase),
         <<@mldsa44_multicodec::binary, public_key::binary-size(@mldsa44_public_key_bytes)>> <-
           decoded do
      {:ok, public_key}
    else
      _ -> {:error, :invalid_mldsa44_multikey}
    end
  end

  defp mldsa44_public_key_from_method(_method), do: {:error, :invalid_mldsa44_multikey}

  defp decode_mldsa44_multibase("u" <> _encoded = multibase),
    do: decode_multibase_base64url(multibase, @mldsa44_public_key_bytes + 2)

  defp decode_mldsa44_multibase("z" <> _encoded = multibase),
    do: decode_multibase_base58btc(multibase, @mldsa44_public_key_bytes + 2)

  defp decode_mldsa44_multibase(_multibase), do: {:error, :invalid_mldsa44_multikey}

  # RFC 7517 allows these purpose fields to be omitted. When supplied, they
  # must agree with verification, not silently turn an encryption/sign-only key
  # into an actor verifier. RFC 9864's Ed25519 label has the same key encoding
  # as the older EdDSA label; neither label selects a different verifier here.
  defp public_verification_jwk?(jwk) do
    not Map.has_key?(jwk, "d") and
      optional_member?(jwk, "use", ["sig"]) and
      optional_member?(jwk, "alg", ["EdDSA", "Ed25519"]) and
      optional_member?(jwk, "key_ops", [
        ["verify"],
        ["sign", "verify"],
        ["verify", "sign"]
      ])
  end

  defp optional_member?(map, key, allowed) do
    case Map.fetch(map, key) do
      :error -> true
      {:ok, value} -> value in allowed
    end
  end

  defp consistent_method_id?(%{"id" => id, "@id" => alternate_id}), do: id == alternate_id
  defp consistent_method_id?(_method), do: true

  defp decode_base58btc(encoded) do
    characters = :binary.bin_to_list(encoded)
    leading_zeroes = Enum.count(Enum.take_while(characters, &(&1 == ?1)))

    with {:ok, integer} <- decode_base58btc_integer(characters) do
      decoded = if integer == 0, do: <<>>, else: :binary.encode_unsigned(integer)
      {:ok, :binary.copy(<<0>>, leading_zeroes) <> decoded}
    end
  end

  defp decode_base58btc_integer(characters) do
    Enum.reduce_while(characters, {:ok, 0}, fn character, {:ok, accumulator} ->
      case :binary.match(@base58btc_alphabet, <<character>>) do
        {value, 1} -> {:cont, {:ok, accumulator * 58 + value}}
        :nomatch -> {:halt, {:error, :invalid_base58btc}}
      end
    end)
  end
end

# end of keys.ex
