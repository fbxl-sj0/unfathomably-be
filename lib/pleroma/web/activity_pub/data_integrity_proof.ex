# Unfathomably: ActivityPub object integrity
# File: data_integrity_proof.ex
# Purpose: verify bounded FEP-8b32 eddsa-jcs-2022 proofs against their actor.
# Responsibilities: proof dates, JCS hashing, exact assertion-key binding.
# This file does not authorize inbox mutations, resolve DIDs or fetch contexts.

defmodule Pleroma.Web.ActivityPub.DataIntegrityProof do
  alias Pleroma.Keys
  alias Pleroma.Object.Fetcher

  @maximum_depth 16
  @maximum_nodes 4_096
  @maximum_container_items 256
  @maximum_string_bytes 65_536
  @maximum_document_bytes 262_144
  @mldsa44_signature_bytes 2_420
  @maximum_uri_bytes 2_048
  @maximum_timestamp_bytes 64
  @clock_skew_seconds 300
  # JCS uses IEEE-754 numbers. Larger integral identifiers must be strings;
  # accepting arbitrary Erlang integers would disagree with JavaScript peers.
  @maximum_safe_integer 9_007_199_254_740_991

  @type error :: :invalid_integrity_proof | {:key_fetch, term()}

  @doc "Checks proof structure and resource limits without fetching a key."
  @spec envelope?(term()) :: boolean()
  def envelope?(%{"actor" => actor, "proof" => proof} = document) do
    bounded?(document) and valid_proof?(proof, actor)
  end

  def envelope?(_document), do: false

  @doc "Verifies one proof using only the exact actor-authorized assertion key."
  @spec verify(term(), (String.t() -> {:ok, map()} | {:error, term()})) ::
          {:ok, String.t()} | {:error, error()}
  def verify(document, fetcher \\ &Fetcher.fetch_and_contain_remote_object_from_id/1)

  # Actor resolution may outlive a proof. Admission-time checks cannot
  # authorize a result returned after the signed expiration.
  def verify(%{"actor" => actor_id, "proof" => proof} = document, fetcher)
      when is_function(fetcher, 1) do
    with true <- envelope?(document),
         {:ok, actor} <- fetch_actor(fetcher, actor_id),
         true <- actor["id"] == actor_id and bounded?(actor),
         {:ok, public_key} <- assertion_key(actor, proof),
         {:ok, signature} <- decode_proof_signature(proof),
         {:ok, hash_data} <- signature_data(document, proof),
         true <- verify_signature(hash_data, signature, public_key, proof["cryptosuite"]),
         true <- valid_proof?(proof, actor_id) do
      {:ok, actor_id}
    else
      {:error, {:key_fetch, _reason}} = error -> error
      _ -> {:error, :invalid_integrity_proof}
    end
  end

  def verify(_document, _fetcher), do: {:error, :invalid_integrity_proof}

  defp valid_proof?(
         %{
           "type" => "DataIntegrityProof",
           "cryptosuite" => suite,
           "proofPurpose" => "assertionMethod",
           "verificationMethod" => key_id,
           "created" => created,
           "proofValue" => proof_value
         } = proof,
         actor_id
       )
       when suite in ["eddsa-jcs-2022", "mldsa44-jcs-2024"] and is_binary(proof_value) and
              byte_size(proof_value) <= 4_096 do
    with {:ok, actor_uri} <- https_uri(actor_id),
         {:ok, key_uri} <- https_uri(key_id),
         true <- same_origin?(actor_uri, key_uri),
         false <- Enum.any?(~w(challenge domain previousProof), &Map.has_key?(proof, &1)),
         {:ok, signature} <- decode_proof_signature(suite, proof_value),
         true <- byte_size(signature) == signature_size(suite),
         {:ok, created_at, _offset} <- timestamp(created),
         now = DateTime.utc_now(),
         true <- DateTime.compare(created_at, DateTime.add(now, @clock_skew_seconds)) != :gt,
         true <- current_expiry?(proof, created_at, now) do
      true
    else
      _ -> false
    end
  end

  defp valid_proof?(_proof, _actor_id), do: false

  # Persistent object proofs are not short-lived HTTP signatures. Old creation
  # dates remain valid; an explicit expiry is strict and cannot precede creation.
  defp current_expiry?(proof, created_at, now) do
    case Map.fetch(proof, "expires") do
      :error ->
        true

      {:ok, value} ->
        with {:ok, expires_at, _offset} <- timestamp(value) do
          DateTime.compare(expires_at, created_at) == :gt and
            DateTime.compare(expires_at, now) == :gt
        else
          _ -> false
        end
    end
  end

  defp timestamp(value)
       when is_binary(value) and byte_size(value) <= @maximum_timestamp_bytes,
       do: DateTime.from_iso8601(value)

  defp timestamp(_value), do: {:error, :invalid_timestamp}

  defp https_uri(value) when is_binary(value) and byte_size(value) <= @maximum_uri_bytes do
    case URI.parse(value) do
      %URI{scheme: "https", host: host, userinfo: nil} = uri
      when is_binary(host) and host != "" ->
        {:ok, uri}

      _ ->
        {:error, :invalid_uri}
    end
  end

  defp https_uri(_value), do: {:error, :invalid_uri}

  defp same_origin?(left, right) do
    String.downcase(left.host) == String.downcase(right.host) and left.port == right.port
  end

  # Never dereference an arbitrary proof URL or a JSON-LD context. The public
  # origin fetcher retains its SSRF, redirect and identifier containment gates.
  defp fetch_actor(fetcher, actor_id) do
    case fetcher.(actor_id) do
      {:ok, %{} = actor} -> {:ok, actor}
      {:error, reason} -> {:error, {:key_fetch, reason}}
      _ -> {:error, :invalid_integrity_proof}
    end
  end

  defp signature_data(document, proof) do
    unsecured = Map.drop(document, ["proof", "signature"])
    options = Map.delete(proof, "proofValue")

    with {:ok, unsecured, options} <-
           proof_configuration(unsecured, options, proof["cryptosuite"]) do
      {:ok,
       :crypto.hash(:sha256, Jcs.encode(options)) <>
         :crypto.hash(:sha256, Jcs.encode(unsecured))}
    end
  rescue
    _ -> {:error, :invalid_integrity_proof}
  catch
    _, _ -> {:error, :invalid_integrity_proof}
  end

  # The W3C verification algorithm permits contexts appended after signing,
  # but the signed context must remain an exact prefix in the original order.
  defp apply_context(document, options) do
    case Map.fetch(options, "@context") do
      :error ->
        {:ok, document}

      {:ok, context} ->
        signed = context_values(context)
        original = context_values(document["@context"])

        if signed != [] and Enum.take(original, length(signed)) == signed,
          do: {:ok, Map.put(document, "@context", context)},
          else: {:error, :invalid_integrity_proof}
    end
  end

  defp context_values(value) when is_binary(value), do: [value]
  defp context_values(values) when is_list(values), do: values
  defp context_values(_value), do: []

  defp proof_configuration(unsecured, options, "eddsa-jcs-2022") do
    with {:ok, unsecured} <- apply_context(unsecured, options) do
      {:ok, unsecured, options}
    end
  end

  # The quantum-resistant suite binds proof configuration to the document's
  # complete context instead of using the EdDSA suite's signed-prefix rule.
  defp proof_configuration(unsecured, options, "mldsa44-jcs-2024") do
    case Map.fetch(unsecured, "@context") do
      {:ok, context} when is_list(context) or is_binary(context) ->
        {:ok, unsecured, Map.put(options, "@context", context)}

      _ ->
        {:error, :invalid_integrity_proof}
    end
  end

  defp proof_configuration(_unsecured, _options, _suite),
    do: {:error, :invalid_integrity_proof}

  defp assertion_key(actor, %{"cryptosuite" => "eddsa-jcs-2022", "verificationMethod" => key_id}),
    do: Keys.ed25519_assertion_key(actor, key_id)

  defp assertion_key(actor, %{"cryptosuite" => "mldsa44-jcs-2024", "verificationMethod" => key_id}),
       do: Keys.mldsa44_assertion_key(actor, key_id)

  defp assertion_key(_actor, _proof), do: {:error, :invalid_assertion_key}

  defp decode_proof_signature(%{"cryptosuite" => suite, "proofValue" => value}),
    do: decode_proof_signature(suite, value)

  defp decode_proof_signature(_proof), do: {:error, :invalid_integrity_proof}

  defp decode_proof_signature("eddsa-jcs-2022", value),
    do: Keys.decode_multibase_base58btc(value, 64)

  defp decode_proof_signature("mldsa44-jcs-2024", value),
    do: Keys.decode_multibase_base64url(value, @mldsa44_signature_bytes)

  defp decode_proof_signature(_suite, _value), do: {:error, :invalid_integrity_proof}

  defp signature_size("eddsa-jcs-2022"), do: 64
  defp signature_size("mldsa44-jcs-2024"), do: @mldsa44_signature_bytes
  defp signature_size(_suite), do: 0

  defp verify_signature(data, signature, public_key, "eddsa-jcs-2022") do
    :crypto.verify(:eddsa, :none, data, signature, [public_key, :ed25519])
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  defp verify_signature(data, signature, public_key, "mldsa44-jcs-2024") do
    with true <- byte_size(public_key) == 1_312,
         true <- byte_size(signature) == @mldsa44_signature_bytes,
         true <- :mldsa44 in :crypto.supports(:public_keys) do
      :crypto.verify(:mldsa44, :none, data, signature, public_key)
    else
      _ -> false
    end
  rescue
    _ -> false
  catch
    _, _ -> false
  end

  defp verify_signature(_data, _signature, _public_key, _suite), do: false

  defp bounded?(document) do
    with {:ok, _remaining} <- bounded_json(document, 0, {@maximum_nodes, @maximum_document_bytes}),
         {:ok, encoded} <- Jason.encode(document) do
      byte_size(encoded) <= @maximum_document_bytes
    else
      _ -> false
    end
  end

  # Track aggregate bytes while walking, not just individual string sizes.
  # Otherwise many individually bounded strings could allocate hundreds of
  # megabytes before the final serialized-document limit is checked.
  defp bounded_json(_value, depth, {nodes, bytes})
       when depth > @maximum_depth or nodes <= 0 or bytes <= 0,
       do: {:error, :resource_limit}

  defp bounded_json(value, _depth, budget)
       when is_binary(value) and byte_size(value) <= @maximum_string_bytes do
    if String.valid?(value),
      do: consume_budget(budget, byte_size(value) + 2),
      else: {:error, :invalid_string}
  end

  defp bounded_json(value, _depth, budget)
       when is_integer(value) and value >= -@maximum_safe_integer and
              value <= @maximum_safe_integer,
       do: consume_budget(budget, 32)

  defp bounded_json(value, _depth, budget)
       when is_float(value) or is_boolean(value) or is_nil(value), do: consume_budget(budget, 32)

  defp bounded_json(values, depth, budget)
       when is_list(values) and length(values) <= @maximum_container_items,
       do: bounded_children(values, depth, budget, 2 + length(values))

  defp bounded_json(value, depth, budget)
       when is_map(value) and map_size(value) <= @maximum_container_items do
    keys = Map.keys(value)

    if Enum.all?(keys, &(is_binary(&1) and byte_size(&1) <= 256 and String.valid?(&1))) do
      key_bytes = Enum.reduce(keys, 2, &(byte_size(&1) + 4 + &2))
      bounded_children(Map.values(value), depth, budget, key_bytes)
    else
      {:error, :invalid_key}
    end
  end

  defp bounded_json(_value, _depth, _nodes), do: {:error, :invalid_json}

  defp bounded_children(values, depth, budget, bytes) do
    with {:ok, remaining} <- consume_budget(budget, bytes) do
      bounded_values(values, depth, remaining)
    end
  end

  defp bounded_values(values, depth, remaining) do
    Enum.reduce_while(values, {:ok, remaining}, fn value, {:ok, remaining} ->
      case bounded_json(value, depth + 1, remaining) do
        {:ok, _remaining} = result -> {:cont, result}
        error -> {:halt, error}
      end
    end)
  end

  defp consume_budget({nodes, bytes}, cost) when nodes > 0 and bytes >= cost,
    do: {:ok, {nodes - 1, bytes - cost}}

  defp consume_budget(_budget, _cost), do: {:error, :resource_limit}
end

# end of data_integrity_proof.ex
