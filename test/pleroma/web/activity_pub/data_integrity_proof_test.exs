# Unfathomably: object integrity proof regression tests
# File: data_integrity_proof_test.exs
# Purpose: verify independent FEP vectors and adversarial key/proof inputs.
# Responsibilities: real Ed25519 signatures, exact key selection, bounded JSON.
# This file does not send live federation or create production user data.

defmodule Pleroma.Web.ActivityPub.DataIntegrityProofTest do
  use ExUnit.Case, async: true

  alias Pleroma.Keys
  alias Pleroma.Web.ActivityPub.DataIntegrityProof
  alias Pleroma.Web.ActivityPub.ForwardedActivityVerifier

  @actor "https://server.example/users/alice"
  @key_id @actor <> "#ed25519-key"
  @activity "https://server.example/activities/1"
  @public "https://www.w3.org/ns/activitystreams#Public"
  @alphabet "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
  @context [
    "https://www.w3.org/ns/activitystreams",
    "https://w3id.org/security/data-integrity/v2"
  ]

  test "verifies the independently published FEP-8b32 coordinate vector" do
    assert {:ok, @actor} =
             DataIntegrityProof.verify(vector(), fn @actor -> {:ok, vector_actor()} end)
  end

  test "rejects tampered coordinates and legacy signature does not hide tampering" do
    tampered = put_in(vector(), ["object", "location", "latitude"], 2)
    assert {:error, :invalid_integrity_proof} = verify_vector(tampered)
    assert {:error, :invalid_integrity_proof} = verify_vector(Map.put(tampered, "signature", %{}))
  end

  test "legacy linked data signature is excluded as required by FEP-8b32" do
    signed = Map.put(vector(), "signature", %{"signatureValue" => "legacy-marker"})
    assert {:ok, @actor} = verify_vector(signed)
  end

  test "proof context can be extended but cannot be replaced or reordered" do
    extended = Map.put(vector(), "@context", @context ++ ["https://example.org/context"])
    assert {:ok, @actor} = verify_vector(extended)

    assert {:error, :invalid_integrity_proof} =
             verify_vector(Map.put(vector(), "@context", Enum.reverse(@context)))
  end

  test "selects the named key rather than the first actor key" do
    actor = vector_actor()

    other =
      actor["assertionMethod"]
      |> hd()
      |> Map.put("id", @actor <> "#other")
      |> Map.put("publicKeyMultibase", multibase(<<0xED, 0x01, 0::256>>))

    actor = Map.put(actor, "assertionMethod", [other | actor["assertionMethod"]])
    assert {:ok, @actor} = DataIntegrityProof.verify(vector(), fn @actor -> {:ok, actor} end)
  end

  test "verificationMethod requires explicit assertion delegation" do
    [key] = vector_actor()["assertionMethod"]
    actor = %{"id" => @actor, "verificationMethod" => [key], "assertionMethod" => [@key_id]}
    assert {:ok, @actor} = DataIntegrityProof.verify(vector(), fn @actor -> {:ok, actor} end)

    for assertions <- [nil, [], [@actor <> "#other"]] do
      unauthorized = Map.put(actor, "assertionMethod", assertions)

      assert {:error, :invalid_integrity_proof} =
               DataIntegrityProof.verify(vector(), fn @actor -> {:ok, unauthorized} end)
    end
  end

  test "verifies ML-DSA-44 JCS proofs when the crypto runtime supports them" do
    document = Map.delete(vector(), "proof")
    created = DateTime.utc_now() |> DateTime.to_iso8601()

    proof_options = %{
      "type" => "DataIntegrityProof",
      "cryptosuite" => "mldsa44-jcs-2024",
      "proofPurpose" => "assertionMethod",
      "verificationMethod" => @key_id,
      "created" => created
    }

    {public_key, private_key} =
      if :mldsa44 in :crypto.supports(:public_keys) do
        :crypto.generate_key(:mldsa44, [])
      else
        {<<0::size(1312 * 8)>>, nil}
      end

    key = %{
      "id" => @key_id,
      "type" => "Multikey",
      "controller" => @actor,
      "publicKeyMultibase" =>
        "u" <> Base.url_encode64(<<0x90, 0x24, public_key::binary>>, padding: false)
    }

    actor = %{
      "id" => @actor,
      "verificationMethod" => [key],
      "assertionMethod" => [@key_id]
    }

    proof_configuration = Map.put(proof_options, "@context", document["@context"])

    hash_data =
      :crypto.hash(:sha256, Jcs.encode(proof_configuration)) <>
        :crypto.hash(:sha256, Jcs.encode(document))

    signature =
      if private_key do
        :crypto.sign(:mldsa44, :none, hash_data, private_key)
      else
        <<0::size(2_420 * 8)>>
      end

    proof =
      Map.put(
        proof_options,
        "proofValue",
        "u" <> Base.url_encode64(signature, padding: false)
      )

    document = Map.put(document, "proof", proof)
    result = DataIntegrityProof.verify(document, fn @actor -> {:ok, actor} end)

    if private_key do
      assert {:ok, @actor} = result
    else
      assert {:error, :invalid_integrity_proof} = result
    end
  end

  test "ambiguous keys and conflicting owner or identifier fail closed" do
    [key] = vector_actor()["assertionMethod"]

    for changed <- [
          Map.put(key, "controller", @actor <> "/other"),
          Map.put(key, "owner", @actor <> "/other"),
          Map.put(key, "@id", @key_id <> "-other"),
          Map.put(key, "secretKeyMultibase", "private")
        ] do
      actor = Map.put(vector_actor(), "assertionMethod", [changed])

      assert {:error, :invalid_integrity_proof} =
               DataIntegrityProof.verify(vector(), fn @actor -> {:ok, actor} end)
    end

    actor =
      Map.put(vector_actor(), "verificationMethod", [
        Map.put(key, "publicKeyMultibase", multibase(<<0xED, 0x01, 0::256>>))
      ])

    assert {:error, :invalid_integrity_proof} =
             DataIntegrityProof.verify(vector(), fn @actor -> {:ok, actor} end)
  end

  test "a fetched document for another actor cannot delegate the key" do
    actor = Map.put(vector_actor(), "id", @actor <> "/other")

    assert {:error, :invalid_integrity_proof} =
             DataIntegrityProof.verify(vector(), fn @actor -> {:ok, actor} end)
  end

  test "remote actor fetch failures retain their transient reason" do
    assert {:error, {:key_fetch, :timeout}} =
             DataIntegrityProof.verify(vector(), fn @actor -> {:error, :timeout} end)
  end

  test "bad proof structure and cross-origin keys are rejected before fetching" do
    for changes <- [
          %{"type" => "Other"},
          %{"proofPurpose" => "authentication"},
          %{"verificationMethod" => "https://evil.example/key"},
          %{"verificationMethod" => "http://server.example/key"},
          %{"proofValue" => String.duplicate("z", 1_000)},
          %{"proofValue" => "z1"},
          %{"created" => nil},
          %{"created" => timestamp(3_600)},
          %{"expires" => nil},
          %{"expires" => timestamp(-60)}
        ] do
      document = Map.update!(vector(), "proof", &Map.merge(&1, changes))
      refute DataIntegrityProof.envelope?(document)

      assert {:error, :invalid_integrity_proof} =
               DataIntegrityProof.verify(document, fn _ ->
                 flunk("invalid proof must not fetch")
               end)
    end
  end

  test "correctly signed expiry and future creation remain enforced" do
    for options <- [
          %{"created" => timestamp(3_600)},
          %{"expires" => timestamp(-60)},
          %{"expires" => nil},
          %{"created" => timestamp(120), "expires" => timestamp(60)}
        ] do
      {document, actor} = signed_activity(options)

      assert {:error, :invalid_integrity_proof} =
               DataIntegrityProof.verify(document, fn @actor -> {:ok, actor} end)
    end

    {document, actor} = signed_activity(%{"expires" => timestamp(3_600)})
    assert {:ok, @actor} = DataIntegrityProof.verify(document, fn @actor -> {:ok, actor} end)
  end

  test "interactive and chained proofs cannot be repurposed as unscoped assertions" do
    for field <- ~w(challenge domain previousProof) do
      {document, _actor} = signed_activity(%{field => "scope"})
      refute DataIntegrityProof.envelope?(document)

      assert {:error, :invalid_integrity_proof} =
               DataIntegrityProof.verify(document, fn _ ->
                 flunk("scoped proof must not fetch")
               end)
    end
  end

  test "JWK key selection is exact and rejects mixed or private key encodings" do
    {document, actor} = signed_activity()
    [key] = actor["assertionMethod"]
    {:ok, decoded} = Keys.decode_multibase_base58btc(key["publicKeyMultibase"], 34)
    <<0xED, 0x01, public_key::binary>> = decoded

    jwk = %{
      "kty" => "OKP",
      "crv" => "Ed25519",
      "x" => Base.url_encode64(public_key, padding: false)
    }

    method = key |> Map.delete("publicKeyMultibase") |> Map.put("publicKeyJwk", jwk)
    actor = Map.put(actor, "assertionMethod", [method])
    assert {:ok, @actor} = DataIntegrityProof.verify(document, fn @actor -> {:ok, actor} end)

    for method <- [
          Map.put(method, "publicKeyMultibase", key["publicKeyMultibase"]),
          put_in(method, ["publicKeyJwk", "d"], "private")
        ] do
      actor = Map.put(actor, "assertionMethod", [method])

      assert {:error, :invalid_integrity_proof} =
               DataIntegrityProof.verify(document, fn @actor -> {:ok, actor} end)
    end
  end

  test "oversized trees, strings and unsafe integers fail before fetching" do
    deep = Enum.reduce(1..20, %{}, fn _, value -> %{"nested" => value} end)

    for value <- [
          deep,
          List.duplicate(nil, 257),
          String.duplicate("A", 65_537),
          9_007_199_254_740_992,
          <<255>>
        ] do
      document = Map.put(vector(), "extra", value)
      refute DataIntegrityProof.envelope?(document)

      assert {:error, :invalid_integrity_proof} =
               DataIntegrityProof.verify(document, fn _ ->
                 flunk("unbounded data must not fetch")
               end)
    end
  end

  test "aggregate string bytes are bounded before serialization or actor fetch" do
    document = Map.put(vector(), "extra", List.duplicate(String.duplicate("A", 65_000), 8))
    refute DataIntegrityProof.envelope?(document)

    assert {:error, :invalid_integrity_proof} =
             DataIntegrityProof.verify(document, fn _ ->
               flunk("aggregate size must not fetch")
             end)
  end

  test "forwarded ML-DSA proofs use integrity verification rather than legacy signatures" do
    proof_value = "u" <> Base.url_encode64(<<0::size(2_420 * 8)>>, padding: false)

    document =
      vector()
      |> Map.put("to", [@public])
      |> put_in(["proof", "cryptosuite"], "mldsa44-jcs-2024")
      |> put_in(["proof", "proofValue"], proof_value)

    key = %{
      "id" => @key_id,
      "type" => "Multikey",
      "controller" => @actor,
      "publicKeyMultibase" =>
        "u" <> Base.url_encode64(<<0x90, 0x24, 0::size(1_312 * 8)>>, padding: false)
    }

    actor = %{
      "id" => @actor,
      "verificationMethod" => [key],
      "assertionMethod" => [@key_id]
    }

    fetcher = fn
      @actor ->
        send(self(), :integrity_actor_fetched)
        {:ok, actor}

      _ ->
        flunk("invalid proof must fail before fetching the canonical activity")
    end

    assert ForwardedActivityVerifier.forwardable?(document)

    assert {:error, :invalid_integrity_proof} =
             ForwardedActivityVerifier.verify_and_fetch(
               document,
               "https://forwarder.example/users/bob",
               fetcher
             )

    assert_received :integrity_actor_fetched
  end

  test "public forwarded modern proof still requires canonical origin content" do
    {document, actor} = signed_activity()

    canonical =
      document |> Map.delete("proof") |> put_in(["object", "content"], "Current origin content")

    assert ForwardedActivityVerifier.forwardable?(document)

    assert {:ok, ^canonical} =
             ForwardedActivityVerifier.verify_and_fetch(
               document,
               "https://forwarder.example/users/bob",
               fn
                 @actor -> {:ok, actor}
                 @activity -> {:ok, canonical}
               end
             )
  end

  test "valid signature cannot authorize private or mismatched canonical content" do
    {document, actor} = signed_activity()
    private = document |> Map.delete("proof") |> Map.put("to", [])
    wrong = Map.put(private, "actor", @actor <> "/other")

    for {canonical, reason} <- [{private, :non_public_activity}, {wrong, :origin_mismatch}] do
      assert {:error, ^reason} =
               ForwardedActivityVerifier.verify_and_fetch(
                 document,
                 "https://forwarder.example/users/bob",
                 fn
                   @actor -> {:ok, actor}
                   @activity -> {:ok, canonical}
                 end
               )
    end
  end

  test "forwarded proof tampering cannot fall back to a legacy marker" do
    {document, actor} = signed_activity()
    tampered = document |> put_in(["object", "content"], "forged") |> Map.put("signature", %{})

    assert {:error, :invalid_integrity_proof} =
             ForwardedActivityVerifier.verify_and_fetch(
               tampered,
               "https://forwarder.example/users/bob",
               fn
                 @actor -> {:ok, actor}
                 _ -> flunk("bad cryptography must not fetch or apply the activity")
               end
             )
  end

  test "forwarded actor lookup timeouts retain retryable origin-fetch classification" do
    {document, _actor} = signed_activity()

    assert {:error, {:origin_fetch, :timeout}} =
             ForwardedActivityVerifier.verify_and_fetch(
               document,
               "https://forwarder.example/users/bob",
               fn @actor -> {:error, :timeout} end
             )
  end

  test "canonical disappearance prevents replay of an old signed Delete or Update" do
    for type <- ["Delete", "Update"] do
      {document, actor} = signed_activity(%{}, %{"type" => type})

      assert {:error, {:origin_fetch, :not_found}} =
               ForwardedActivityVerifier.verify_and_fetch(
                 document,
                 "https://forwarder.example/users/bob",
                 fn
                   @actor -> {:ok, actor}
                   @activity -> {:error, :not_found}
                 end
               )
    end
  end

  defp verify_vector(document),
    do: DataIntegrityProof.verify(document, fn @actor -> {:ok, vector_actor()} end)

  # Published independently of this implementation, including real fractional
  # coordinates: https://fediverse.codeberg.page/fep/fep/8b32/fep-8b32.feature
  defp vector do
    %{
      "@context" => @context,
      "id" => @activity,
      "type" => "Create",
      "actor" => @actor,
      "object" => %{
        "id" => "https://server.example/objects/1",
        "type" => "Note",
        "attributedTo" => @actor,
        "content" => "Hello world",
        "location" => %{"type" => "Place", "longitude" => -71.184902, "latitude" => 25.273962}
      },
      "proof" => %{
        "@context" => @context,
        "type" => "DataIntegrityProof",
        "cryptosuite" => "eddsa-jcs-2022",
        "verificationMethod" => @key_id,
        "proofPurpose" => "assertionMethod",
        "proofValue" =>
          "z42ffGu6AUKPCFcFPiabmUvnGLPJzC7e4DGWC52NUasSSH37UMa9c58tdgVszUcZfytxa4fQ5TYHaJENCxUDe9SdL",
        "created" => "2023-02-24T23:36:38Z"
      }
    }
  end

  defp vector_actor do
    %{
      "id" => @actor,
      "assertionMethod" => [
        %{
          "id" => @key_id,
          "type" => "Multikey",
          "controller" => @actor,
          "publicKeyMultibase" => "z6MkrJVnaZkeFzdQyMZu1cgjg7k1pZZ6pvBQ7XJPt4swbTQ2"
        }
      ]
    }
  end

  defp signed_activity(options \\ %{}, fields \\ %{}) do
    {public_key, private_key} = :crypto.generate_key(:eddsa, :ed25519)
    document = vector() |> Map.delete("proof") |> Map.put("to", [@public]) |> Map.merge(fields)

    proof =
      vector()["proof"]
      |> Map.delete("proofValue")
      |> Map.put("created", timestamp(-60))
      |> Map.merge(options)

    hash = :crypto.hash(:sha256, Jcs.encode(proof)) <> :crypto.hash(:sha256, Jcs.encode(document))
    signature = :crypto.sign(:eddsa, :none, hash, [private_key, :ed25519])

    actor =
      put_in(vector_actor(), ["assertionMethod"], [
        %{
          "id" => @key_id,
          "type" => "Multikey",
          "controller" => @actor,
          "publicKeyMultibase" => multibase(<<0xED, 0x01>> <> public_key)
        }
      ])

    {Map.put(document, "proof", Map.put(proof, "proofValue", multibase(signature))), actor}
  end

  defp timestamp(offset), do: DateTime.utc_now() |> DateTime.add(offset) |> DateTime.to_iso8601()

  defp multibase(bytes) do
    leading = bytes |> :binary.bin_to_list() |> Enum.take_while(&(&1 == 0)) |> length()
    "z" <> String.duplicate("1", leading) <> encode_integer(:binary.decode_unsigned(bytes), "")
  end

  defp encode_integer(0, result), do: result

  defp encode_integer(value, result),
    do: encode_integer(div(value, 58), binary_part(@alphabet, rem(value, 58), 1) <> result)
end

# end of data_integrity_proof_test.exs
