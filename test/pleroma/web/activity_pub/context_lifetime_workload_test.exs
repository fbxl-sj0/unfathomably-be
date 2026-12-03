# Project: Unfathomably native context qualification
# File: context_lifetime_workload_test.exs
# Purpose: Prove signed context data cannot retain loaders or grant key purpose.
# Responsibilities: Real JCS signatures, exact actor fetches and immutable results.
# Does not qualify RDF suites, portable gateways or full inbox mutation behavior.
defmodule Pleroma.Web.ActivityPub.ContextLifetimeWorkloadTest do
  use ExUnit.Case, async: false
  alias Pleroma.NativeIntegrityFixture, as: Fixture
  alias Pleroma.Web.ActivityPub.DataIntegrityProof
  alias Pleroma.Web.ActivityPub.IdentityProof
  alias Pleroma.Web.ActivityPub.JSONLDContext

  setup do
    %{fixture: Fixture.start()}
  end

  test "outbound context equals the bound maintained schema" do
    expected = "priv/static/schemas/litepub-0.1.jsonld" |> File.read!() |> Jason.decode!()
    assert JSONLDContext.outbound() == expected["@context"]
    assert Enum.any?(JSONLDContext.outbound(), &is_map/1)
  end

  test "a modified outbound context result cannot change later callers" do
    original = JSONLDContext.outbound()

    modified =
      Enum.map(original, fn value ->
        if is_map(value),
          do: Map.put(value, "fixture", "https://invalid.example/fixture"),
          else: value
      end)

    refute modified == original
    assert Enum.all?(1..100, fn _ -> JSONLDContext.outbound() == original end)
  end

  test "private context URLs remain signed data and never discovery targets", %{fixture: f} do
    context = ["https://www.w3.org/ns/activitystreams", "https://127.0.0.1/private-context"]
    document = Fixture.document(f, context: context)
    assert {:ok, f.actor_id} == DataIntegrityProof.verify(document, Fixture.fetcher(f))
    assert Fixture.requests(f) == [f.actor_id]
  end

  test "an unavailable FEP context does not become a native network dependency", %{fixture: f} do
    document =
      Fixture.document(f,
        context: ["https://www.w3.org/ns/activitystreams", "https://w3id.org/fep/7aa9"]
      )

    assert {:ok, f.actor_id} == DataIntegrityProof.verify(document, Fixture.fetcher(f))
    assert Fixture.requests(f) == [f.actor_id]
  end

  test "a signed context prefix permits a later appended context", %{fixture: f} do
    context = ["https://www.w3.org/ns/activitystreams"]

    document =
      Fixture.document(f, context: context, signed_context: context)
      |> Map.put("@context", context ++ [%{"fixture" => "https://example.com/fixture"}])

    assert {:ok, f.actor_id} == DataIntegrityProof.verify(document, Fixture.fetcher(f))
  end

  test "reordering the signed context prefix invalidates the proof", %{fixture: f} do
    context = ["https://www.w3.org/ns/activitystreams", "https://example.com/context"]

    document =
      Fixture.document(f, context: context, signed_context: context)
      |> Map.put("@context", Enum.reverse(context))

    assert {:error, :invalid_integrity_proof} ==
             DataIntegrityProof.verify(document, Fixture.fetcher(f))

    assert Fixture.requests(f) == [f.actor_id]
  end

  test "mutating inline context values invalidates their signed bytes", %{fixture: f} do
    document =
      Fixture.document(f, context: [%{"fixture" => "https://example.com/original"}])
      |> Map.put("@context", [%{"fixture" => "https://example.com/changed"}])

    assert {:error, :invalid_integrity_proof} ==
             DataIntegrityProof.verify(document, Fixture.fetcher(f))
  end

  test "a callback cannot enter an encoded proof result or retained context", %{fixture: f} do
    document = Fixture.document(f) |> Map.put("@context", fn _url -> :untrusted_loader end)

    assert {:error, :invalid_integrity_proof} ==
             DataIntegrityProof.verify(document, Fixture.fetcher(f))

    assert Fixture.requests(f) == []
  end

  test "an unrelated proof key URL is refused before actor discovery", %{fixture: f} do
    document =
      Fixture.document(f)
      |> put_in(
        ["proof", "verificationMethod"],
        "https://unrelated.example/keys/assertion"
      )

    assert {:error, :invalid_integrity_proof} ==
             DataIntegrityProof.verify(document, Fixture.fetcher(f))

    assert Fixture.requests(f) == []
  end

  test "a verification key alone cannot grant assertion purpose", %{fixture: f} do
    Fixture.actor(f, Map.put(f.actor, "assertionMethod", []))

    assert {:error, :invalid_integrity_proof} ==
             DataIntegrityProof.verify(Fixture.document(f), Fixture.fetcher(f))

    assert Fixture.requests(f) == [f.actor_id]
  end

  test "bare publicKey references do not conflict with an embedded assertion", %{fixture: f} do
    actor = f.actor |> Map.put("publicKey", f.key_id) |> Map.put("assertionMethod", [f.method])
    Fixture.actor(f, actor)
    assert {:ok, f.actor_id} == DataIntegrityProof.verify(Fixture.document(f), Fixture.fetcher(f))
  end

  test "conflicting same ID assertion material cannot be selected by order", %{fixture: f} do
    {other, _private} = :crypto.generate_key(:eddsa, :ed25519)
    method = put_in(f.method, ["publicKeyJwk", "x"], Base.url_encode64(other, padding: false))
    Fixture.actor(f, Map.put(f.actor, "verificationMethod", [f.method, method]))

    assert {:error, :invalid_integrity_proof} ==
             DataIntegrityProof.verify(Fixture.document(f), Fixture.fetcher(f))
  end

  test "a same origin different controller cannot grant assertion purpose", %{fixture: f} do
    method = Map.put(f.method, "controller", f.actor_id <> "/other")
    Fixture.actor(f, Map.put(f.actor, "verificationMethod", [method]))

    assert {:error, :invalid_integrity_proof} ==
             DataIntegrityProof.verify(Fixture.document(f), Fixture.fetcher(f))
  end

  test "cached HTTP authentication keys cannot grant assertion purpose", %{fixture: f} do
    key = {f.actor_id, f.key_id}
    Cachex.put(:shared_signature_key_cache, key, {:ed25519, f.public})
    on_exit(fn -> Cachex.del(:shared_signature_key_cache, key) end)
    Fixture.actor(f, Map.put(f.actor, "assertionMethod", []))

    assert {:error, :invalid_integrity_proof} ==
             DataIntegrityProof.verify(Fixture.document(f), Fixture.fetcher(f))

    assert Fixture.requests(f) == [f.actor_id]
  end

  test "compound proof arrays do not silently choose a favorable proof", %{fixture: f} do
    document = Fixture.document(f)
    document = Map.put(document, "proof", [document["proof"], document["proof"]])

    assert {:error, :invalid_integrity_proof} ==
             DataIntegrityProof.verify(document, Fixture.fetcher(f))

    assert Fixture.requests(f) == []
  end

  test "identity proofs return their original context data without loaders", %{fixture: f} do
    statement = Fixture.identity(f, context: ["https://127.0.0.1/private-context"])
    assert {:ok, statement} == IdentityProof.verify(statement, f.actor_id)
    assert Fixture.requests(f) == []
  end

  test "alternating proof operations retain no previous actor or loader state", %{fixture: f} do
    for number <- 1..40 do
      context = ["https://www.w3.org/ns/activitystreams", "https://example.com/context/#{number}"]
      document = Fixture.document(f, context: context)
      assert {:ok, f.actor_id} == DataIntegrityProof.verify(document, Fixture.fetcher(f))
      statement = Fixture.identity(f, context: context)
      assert {:ok, statement} == IdentityProof.verify(statement, f.actor_id)
    end

    assert Fixture.requests(f) == List.duplicate(f.actor_id, 40)
  end

  test "changing a returned identity context cannot alter a later proof", %{fixture: f} do
    original = Fixture.identity(f)
    assert {:ok, original} == IdentityProof.verify(original, f.actor_id)
    altered = Map.put(original, "@context", "https://example.com/changed")
    assert {:error, :invalid_identity_proof} == IdentityProof.verify(altered, f.actor_id)
    assert {:ok, original} == IdentityProof.verify(original, f.actor_id)
  end
end

# end of context_lifetime_workload_test.exs
