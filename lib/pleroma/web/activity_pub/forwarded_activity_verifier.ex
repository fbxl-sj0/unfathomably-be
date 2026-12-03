# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: forwarded_activity_verifier.ex
# Purpose: authenticate public inbox-forwarded activities at their origin.
# Responsibilities: validate forwarding envelopes, bound legacy proof markers,
# and compare the fetched canonical activity before it enters the inbox pipeline.
# This file does not verify legacy JSON-LD signatures or ingest activities.

defmodule Pleroma.Web.ActivityPub.ForwardedActivityVerifier do
  @moduledoc """
  Authenticates narrowly scoped inbox-forwarded public activities.

  Legacy `RsaSignature2017` proofs require obsolete JSON-LD processing whose
  behavior differs between implementations. The embedded proof is therefore
  used only as a forwarding marker. Authorization comes from fetching the
  canonical activity from its HTTPS origin and applying strict actor, object,
  and audience checks before that canonical document is processed.

  Destructive activities are accepted only when the origin still exposes the
  canonical activity document. The embedded proof never authorizes a mutation
  by itself.

  Modern `eddsa-jcs-2022` proofs are verified against the actor's exact
  assertion method before the same canonical-origin checks. Their persistent
  creation dates do not authorize replay of an unavailable edit or deletion.
  """

  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.DataIntegrityProof
  alias Pleroma.Web.ActivityPub.Utils

  require Logger

  @legacy_signature_type "RsaSignature2017"
  @public "https://www.w3.org/ns/activitystreams#Public"
  @forwarded_reaction_types ["Like", "Announce"]
  @allowed_types ["Create", "Delete", "Update" | @forwarded_reaction_types]
  @updatable_object_types ~w(Note Article Page Event Question Audio Video Image Document)
  @clock_skew_seconds 300
  @maximum_age_seconds 7 * 24 * 60 * 60
  @maximum_uri_bytes 2_048
  @minimum_rsa_signature_bytes 128
  @maximum_rsa_signature_bytes 1_024
  @maximum_encoded_rsa_signature_bytes 4 * div(@maximum_rsa_signature_bytes + 2, 3)
  @rsa_signature_size_range @minimum_rsa_signature_bytes..@maximum_rsa_signature_bytes
  @integrity_cryptosuites ~w(eddsa-jcs-2022 mldsa44-jcs-2024)

  @type verification_error ::
          :invalid_forwarded_activity
          | :invalid_legacy_signature
          | :invalid_integrity_proof
          | :non_public_activity
          | :origin_mismatch
          | {:origin_fetch, term()}

  @doc """
  Returns whether an activity is safe to pass through an inbox forwarder.

  This is deliberately only an envelope check. The receiving server must
  still authenticate the canonical activity at its origin before applying it.
  """
  @spec forwardable?(map()) :: boolean()
  def forwardable?(%{} = data) do
    with :ok <- validate_forwarded_envelope(data),
         :ok <- validate_forwarded_proof(data),
         true <- public_activity?(data) do
      true
    else
      _ -> false
    end
  end

  def forwardable?(_data), do: false

  @spec verify_and_fetch(map(), String.t(), (String.t() -> {:ok, map()} | {:error, term()})) ::
          {:ok, map()} | {:error, verification_error()}
  def verify_and_fetch(
        data,
        signature_actor_id,
        fetcher \\ &Fetcher.fetch_and_contain_remote_object_from_id/1
      )

  def verify_and_fetch(%{} = data, signature_actor_id, fetcher)
      when is_binary(signature_actor_id) and is_function(fetcher, 1) do
    with :ok <- validate_forwarded_envelope(data),
         :ok <- validate_forwarded_proof(data, fetcher),
         {:ok, canonical} <- fetch_origin(fetcher, data["id"]),
         canonical = canonical_update(data, canonical),
         :ok <- validate_canonical_activity(data, canonical) do
      Logger.info(
        "Accepted origin-authenticated forwarded activity " <>
          "activity_id=#{inspect(canonical["id"])} " <>
          "actor=#{inspect(canonical["actor"])} " <>
          "forwarder=#{inspect(signature_actor_id)}"
      )

      {:ok, Map.delete(canonical, "signature")}
    end
  end

  def verify_and_fetch(_, _, _), do: {:error, :invalid_forwarded_activity}

  defp validate_forwarded_envelope(%{
         "id" => activity_id,
         "type" => type,
         "actor" => actor_id,
         "object" => object
       })
       when type in @allowed_types do
    object_id = Utils.get_ap_id(object)

    with :ok <- validate_https_uri(activity_id),
         :ok <- validate_https_uri(actor_id),
         :ok <- validate_https_uri(object_id),
         true <- same_origin?(activity_id, actor_id),
         :ok <- validate_object_origin(type, activity_id, object_id),
         :ok <- validate_object_actor(type, object, actor_id) do
      :ok
    else
      _ -> {:error, :origin_mismatch}
    end
  end

  defp validate_forwarded_envelope(_), do: {:error, :invalid_forwarded_activity}

  # A modern proof is cryptographically verified before refetching content.
  # Origin authentication remains mandatory, including for deletes and edits:
  # an old valid signature must not replay state the origin no longer exposes.
  defp validate_forwarded_proof(
         %{"proof" => %{"cryptosuite" => suite}} = data,
         fetcher
       )
       when suite in @integrity_cryptosuites do
    case DataIntegrityProof.verify(data, fetcher) do
      {:ok, _actor} -> :ok
      {:error, {:key_fetch, reason}} -> {:error, {:origin_fetch, reason}}
      error -> error
    end
  end

  defp validate_forwarded_proof(data, _fetcher), do: validate_forwarded_proof(data)

  defp validate_forwarded_proof(%{"proof" => %{"cryptosuite" => suite}} = data)
       when suite in @integrity_cryptosuites do
    if DataIntegrityProof.envelope?(data), do: :ok, else: {:error, :invalid_integrity_proof}
  end

  # Origin refetch authenticates public non-destructive interactions even when
  # an inbox forwarder cannot attach the original actor's legacy proof. If a
  # proof is supplied, it must still pass the existing envelope checks.
  defp validate_forwarded_proof(%{"type" => type} = data)
       when type in @forwarded_reaction_types do
    case Map.get(data, "signature") do
      nil -> :ok
      signature -> validate_legacy_signature(signature, data["actor"])
    end
  end

  defp validate_forwarded_proof(data),
    do: validate_legacy_signature(data["signature"], data["actor"])

  defp validate_object_origin(type, _activity_id, _object_id)
       when type in @forwarded_reaction_types,
       do: :ok

  defp validate_object_origin(_type, activity_id, object_id) do
    if same_origin?(activity_id, object_id), do: :ok, else: {:error, :origin_mismatch}
  end

  defp validate_legacy_signature(
         %{
           "type" => @legacy_signature_type,
           "creator" => creator,
           "created" => created,
           "signatureValue" => signature_value
         } = signature,
         actor_id
       )
       when is_binary(creator) and is_binary(created) and is_binary(signature_value) and
              is_binary(actor_id) do
    with true <- creator_for_actor?(creator, actor_id),
         :ok <- validate_verification_method(signature["verificationMethod"], creator),
         :ok <- validate_proof_purpose(signature["proofPurpose"]),
         true <- byte_size(signature_value) <= @maximum_encoded_rsa_signature_bytes,
         {:ok, decoded_signature} <- Base.decode64(signature_value),
         true <- byte_size(decoded_signature) in @rsa_signature_size_range,
         {:ok, created_at, _offset} <- DateTime.from_iso8601(created),
         :ok <- validate_created_at(created_at),
         :ok <- validate_expiry(signature["expires"]) do
      :ok
    else
      _ -> {:error, :invalid_legacy_signature}
    end
  end

  defp validate_legacy_signature(_, _), do: {:error, :invalid_legacy_signature}

  defp validate_verification_method(nil, _creator), do: :ok
  defp validate_verification_method(creator, creator), do: :ok

  defp validate_verification_method(_verification_method, _creator),
    do: {:error, :invalid_legacy_signature}

  defp validate_proof_purpose(nil), do: :ok
  defp validate_proof_purpose(value) when is_binary(value), do: :ok
  defp validate_proof_purpose(_value), do: {:error, :invalid_legacy_signature}

  defp validate_created_at(created_at) do
    now = DateTime.utc_now()
    age = DateTime.diff(now, created_at, :second)

    if age >= -@clock_skew_seconds and age <= @maximum_age_seconds do
      :ok
    else
      {:error, :invalid_legacy_signature}
    end
  end

  defp validate_expiry(nil), do: :ok

  defp validate_expiry(expires) when is_binary(expires) do
    with {:ok, expires_at, _offset} <- DateTime.from_iso8601(expires),
         true <- DateTime.diff(expires_at, DateTime.utc_now(), :second) >= -@clock_skew_seconds do
      :ok
    else
      _ -> {:error, :invalid_legacy_signature}
    end
  end

  defp validate_expiry(_), do: {:error, :invalid_legacy_signature}

  defp fetch_origin(fetcher, activity_id) do
    case fetcher.(activity_id) do
      {:ok, %{} = canonical} -> {:ok, canonical}
      {:error, reason} -> {:error, {:origin_fetch, reason}}
      _ -> {:error, {:origin_fetch, :invalid_response}}
    end
  end

  defp validate_canonical_activity(forwarded, canonical) do
    forwarded_object_id = Utils.get_ap_id(forwarded["object"])
    canonical_object = canonical["object"]
    canonical_object_id = Utils.get_ap_id(canonical_object)
    actor_id = canonical["actor"]

    with true <- canonical["id"] == forwarded["id"],
         true <- canonical["type"] == forwarded["type"],
         true <- actor_id == forwarded["actor"],
         true <- canonical_object_id == forwarded_object_id,
         :ok <- validate_object_actor(canonical["type"], canonical_object, actor_id),
         true <- same_origin?(canonical["id"], actor_id),
         :ok <- validate_object_origin(canonical["type"], canonical["id"], canonical_object_id) do
      if public_activity?(canonical), do: :ok, else: {:error, :non_public_activity}
    else
      _ -> {:error, :origin_mismatch}
    end
  end

  # Mastodon uses object URLs with fragments for Update identifiers. HTTP does
  # not send the fragment, so the origin returns the current object, not the
  # Update envelope. Only an exact object URL anchor permits reconstruction;
  # content, attribution and audience all come from the fetched document.
  defp canonical_update(
         %{"type" => "Update", "id" => activity_id, "actor" => actor_id} = forwarded,
         %{"id" => object_id, "type" => type} = object
       )
       when type in @updatable_object_types do
    uri = URI.parse(activity_id)

    if is_binary(uri.fragment) and uri.fragment != "" and
         URI.to_string(%{uri | fragment: nil}) == object_id and
         Utils.get_ap_id(forwarded["object"]) == object_id do
      object
      |> Map.take(~w(to cc audience))
      |> Map.merge(%{
        "id" => activity_id,
        "type" => "Update",
        "actor" => actor_id,
        "object" => Map.delete(object, "signature")
      })
    else
      object
    end
  end

  defp canonical_update(_forwarded, canonical), do: canonical

  defp validate_object_actor("Create", %{} = object, actor_id) do
    if actor_id in ids(object["attributedTo"] || object["actor"]),
      do: :ok,
      else: {:error, :origin_mismatch}
  end

  defp validate_object_actor("Update", %{} = object, actor_id) do
    object_actor_ids = ids(object["attributedTo"] || object["actor"])

    if Utils.get_ap_id(object) == actor_id or actor_id in object_actor_ids,
      do: :ok,
      else: {:error, :origin_mismatch}
  end

  defp validate_object_actor("Delete", object, _actor_id) do
    if is_binary(Utils.get_ap_id(object)),
      do: :ok,
      else: {:error, :origin_mismatch}
  end

  defp validate_object_actor(type, object, _actor_id)
       when type in @forwarded_reaction_types do
    if is_binary(Utils.get_ap_id(object)),
      do: :ok,
      else: {:error, :origin_mismatch}
  end

  defp validate_object_actor(_type, _object, _actor_id),
    do: {:error, :origin_mismatch}

  # Public addressing does not override an explicit direct-message marker.
  # Check both the envelope and embedded object without excluding public
  # Delete/Tombstone documents that legitimately have no post content.
  defp public_activity?(activity) do
    object = if is_map(activity["object"]), do: activity["object"], else: %{}

    activity["directMessage"] != true and object["directMessage"] != true and
      @public in delivery_targets(activity)
  end

  defp delivery_targets(activity) do
    object = if is_map(activity["object"]), do: activity["object"], else: %{}

    [activity, object]
    |> Enum.flat_map(fn container ->
      Enum.flat_map(~w(to cc audience), &ids(container[&1]))
    end)
    |> Enum.uniq()
  end

  defp ids(nil), do: []
  defp ids(values) when is_list(values), do: Enum.flat_map(values, &ids/1)
  defp ids(%{"id" => id}) when is_binary(id), do: [id]
  defp ids(%{"href" => href}) when is_binary(href), do: [href]
  defp ids(id) when is_binary(id), do: [id]
  defp ids(_), do: []

  defp creator_for_actor?(creator, actor_id) do
    byte_size(creator) <= @maximum_uri_bytes and
      (creator == actor_id or creator == actor_id <> "#main-key" or
         (String.starts_with?(creator, actor_id <> "#") and same_origin?(creator, actor_id)))
  end

  defp validate_https_uri(value)
       when is_binary(value) and byte_size(value) <= @maximum_uri_bytes do
    case URI.parse(value) do
      %URI{scheme: "https", host: host, userinfo: nil} when is_binary(host) and host != "" -> :ok
      _ -> {:error, :invalid_forwarded_activity}
    end
  end

  defp validate_https_uri(_), do: {:error, :invalid_forwarded_activity}

  defp same_origin?(left, right) when is_binary(left) and is_binary(right) do
    left_uri = URI.parse(left)
    right_uri = URI.parse(right)

    left_uri.scheme == right_uri.scheme and
      normalize_host(left_uri.host) == normalize_host(right_uri.host) and
      effective_port(left_uri) == effective_port(right_uri)
  end

  defp same_origin?(_, _), do: false

  defp normalize_host(host) when is_binary(host), do: String.downcase(host)
  defp normalize_host(_), do: nil

  defp effective_port(%URI{port: nil, scheme: scheme}), do: URI.default_port(scheme)
  defp effective_port(%URI{port: port}), do: port
end

# end of forwarded_activity_verifier.ex

# end of forwarded_activity_verifier.ex
