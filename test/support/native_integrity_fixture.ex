# Project: Unfathomably native integrity qualification
# File: native_integrity_fixture.ex
# Purpose: Generate real JCS signatures with counted actor-only discovery.
# Responsibilities: Independent signature bytes, raw documents and owned state.
# Does not mock verification, resolve remote contexts or grant gateway authority.
defmodule Pleroma.NativeIntegrityFixture do
  @alphabet "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"

  def start do
    {public, private} = :crypto.generate_key(:eddsa, :ed25519)
    actor_id = "https://integrity-#{System.unique_integer([:positive])}.example/actors/alice"
    key_id = actor_id <> "#assertion"

    method = %{
      "id" => key_id,
      "controller" => actor_id,
      "type" => "JsonWebKey2020",
      "publicKeyJwk" => %{
        "kty" => "OKP",
        "crv" => "Ed25519",
        "x" => Base.url_encode64(public, padding: false)
      }
    }

    actor = %{
      "id" => actor_id,
      "type" => "Person",
      "assertionMethod" => [key_id],
      "verificationMethod" => [method]
    }

    {:ok, state} = Agent.start(fn -> %{actor: actor, requests: []} end)
    ExUnit.Callbacks.on_exit(fn -> if Process.alive?(state), do: Agent.stop(state) end)

    %{
      actor_id: actor_id,
      key_id: key_id,
      public: public,
      private: private,
      method: method,
      actor: actor,
      state: state
    }
  end

  def fetcher(fixture) do
    fn id ->
      Agent.get_and_update(fixture.state, fn state ->
        result =
          if id == fixture.actor_id,
            do: {:ok, state.actor},
            else: {:error, :unexpected_fixture_target}

        {result, %{state | requests: state.requests ++ [id]}}
      end)
    end
  end

  def requests(fixture), do: Agent.get(fixture.state, & &1.requests)
  def actor(fixture, actor), do: Agent.update(fixture.state, &%{&1 | actor: actor})

  def document(fixture, opts \\ []) do
    context = Keyword.get(opts, :context, "https://www.w3.org/ns/activitystreams")

    document = %{
      "@context" => context,
      "id" => fixture.actor_id <> "/activities/1",
      "type" => "Create",
      "actor" => fixture.actor_id,
      "object" => %{
        "id" => fixture.actor_id <> "/objects/1",
        "type" => "Note",
        "content" => "Native integrity fixture"
      }
    }

    sign(fixture, document, fixture.key_id, opts)
  end

  def identity(fixture, opts \\ []) do
    subject = "did:key:" <> multibase(<<0xED, 0x01, fixture.public::binary>>)

    statement = %{
      "@context" => Keyword.get(opts, :context, "https://www.w3.org/ns/activitystreams"),
      "type" => "VerifiableIdentityStatement",
      "subject" => subject,
      "alsoKnownAs" => fixture.actor_id
    }

    sign(fixture, statement, subject, opts)
  end

  defp sign(fixture, document, key_id, opts) do
    proof = %{
      "type" => "DataIntegrityProof",
      "cryptosuite" => "eddsa-jcs-2022",
      "proofPurpose" => "assertionMethod",
      "verificationMethod" => key_id,
      "created" => Keyword.get(opts, :created, DateTime.utc_now() |> DateTime.to_iso8601())
    }

    # Dates are included before signing, not changed on an already signed
    # document. This lets expiry tests exercise genuine cryptographic bytes.
    proof =
      case Keyword.fetch(opts, :expires) do
        {:ok, expires} -> Map.put(proof, "expires", expires)
        :error -> proof
      end

    proof =
      if Keyword.has_key?(opts, :signed_context),
        do: Map.put(proof, "@context", Keyword.fetch!(opts, :signed_context)),
        else: proof

    unsigned =
      if document["type"] == "VerifiableIdentityStatement",
        do: Map.delete(document, "proof"),
        else: Map.drop(document, ["proof", "signature"])

    unsigned =
      if Map.has_key?(proof, "@context"),
        do: Map.put(unsigned, "@context", proof["@context"]),
        else: unsigned

    data = :crypto.hash(:sha256, Jcs.encode(proof)) <> :crypto.hash(:sha256, Jcs.encode(unsigned))
    signature = :crypto.sign(:eddsa, :none, data, [fixture.private, :ed25519])
    Map.put(document, "proof", Map.put(proof, "proofValue", multibase(signature)))
  end

  # Base58 encoding is deliberately independent of the production decoder.
  # Preserve leading zero bytes as '1', as required by base58-btc Multibase.
  defp multibase(bytes) do
    zeroes = bytes |> :binary.bin_to_list() |> Enum.take_while(&(&1 == 0)) |> length()
    "z" <> String.duplicate("1", zeroes) <> encode(:binary.decode_unsigned(bytes), "")
  end

  defp encode(0, result), do: result

  defp encode(integer, result) do
    character = binary_part(@alphabet, rem(integer, 58), 1)
    encode(div(integer, 58), character <> result)
  end
end

# end of native_integrity_fixture.ex
