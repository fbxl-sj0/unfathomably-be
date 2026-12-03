# Project: Unfathomably native key-purpose qualification
# File: key_purpose_lifetime_workload_test.exs
# Purpose: Keep HTTP authentication separate from current author-proof authority.
# Responsibilities: Real wire lookup, signed dates, rotation and cache isolation.
# Does not qualify portable gateways, RDF suites or production readiness.
defmodule Pleroma.Web.ActivityPub.KeyPurposeLifetimeWorkloadTest do
  use Pleroma.DataCase, async: false

  import Mox
  alias Pleroma.NativeActorKeyFixture, as: Transport
  alias Pleroma.NativeDocumentPeer, as: Peer
  alias Pleroma.NativeIntegrityFixture, as: Fixture
  alias Pleroma.Signature
  alias Pleroma.Web.ActivityPub.DataIntegrityProof
  alias Pleroma.Web.ActivityPub.IdentityProof

  setup :set_mox_from_context
  setup :verify_on_exit!

  setup do
    # Only the isolated test VM enables the normal actor-fetch entry point.
    # The production gate remains unchanged and the prior value is restored.
    federating = Pleroma.Config.get([:instance, :federating])
    Pleroma.Config.put([:instance, :federating], true)
    on_exit(fn -> Pleroma.Config.put([:instance, :federating], federating) end)
    assert Pleroma.Federation.enabled?()

    transport = Transport.start()
    source = Fixture.start()
    method = Transport.method(transport, transport.material)

    actor =
      transport.actor
      |> Map.put("assertionMethod", [transport.key_id])
      |> Map.put("verificationMethod", [method])

    proof = %{
      source
      | actor_id: transport.actor_id,
        key_id: transport.key_id,
        public: transport.material.raw_public,
        private: transport.material.private,
        method: method,
        actor: actor
    }

    Fixture.actor(proof, actor)
    Transport.serve(transport, :actor, actor)
    %{transport: transport, proof: proof}
  end

  test "a cached transport key cannot restore a withdrawn assertion", %{transport: t, proof: f} do
    assert Signature.validate_signature(Transport.signed_request(t))
    Transport.serve(t, :actor, Map.put(f.actor, "assertionMethod", []))
    assert {:error, :invalid_integrity_proof} == DataIntegrityProof.verify(Fixture.document(f))
    assert paths(t) == ["/keys/server", "/actors/alice", "/actors/alice"]
    assert Signature.validate_signature(Transport.signed_request(t))
    assert length(paths(t)) == 3
  end

  test "a rejected author proof does not poison a cached transport key", %{transport: t, proof: f} do
    assert Signature.validate_signature(Transport.signed_request(t))
    document = Fixture.document(f) |> put_in(["object", "content"], "Changed after signing")
    assert {:error, :invalid_integrity_proof} == DataIntegrityProof.verify(document)
    assert Signature.validate_signature(Transport.signed_request(t))
    assert paths(t) == ["/keys/server", "/actors/alice", "/actors/alice"]
  end

  test "a verified object proof does not populate the HTTP key cache", %{transport: t, proof: f} do
    assert {:ok, f.actor_id} == DataIntegrityProof.verify(Fixture.document(f))
    assert {:ok, nil} == Cachex.get(Transport.cache(), {f.actor_id, f.key_id})
    assert Signature.validate_signature(Transport.signed_request(t))
    assert paths(t) == ["/actors/alice", "/keys/server", "/actors/alice"]
  end

  test "another actor transport entry cannot lend assertion authority", %{transport: t, proof: f} do
    key = {f.actor_id <> "/other", f.key_id}
    Cachex.put(Transport.cache(), key, {:ed25519, f.public})
    on_exit(fn -> Cachex.del(Transport.cache(), key) end)
    Transport.serve(t, :actor, Map.put(f.actor, "assertionMethod", []))
    assert {:error, :invalid_integrity_proof} == DataIntegrityProof.verify(Fixture.document(f))
    assert paths(t) == ["/actors/alice"]
  end

  test "a previously valid proof does not cache a withdrawn assertion", %{transport: t, proof: f} do
    document = Fixture.document(f)
    assert {:ok, f.actor_id} == DataIntegrityProof.verify(document)
    Transport.serve(t, :actor, Map.put(f.actor, "assertionMethod", []))
    assert {:error, :invalid_integrity_proof} == DataIntegrityProof.verify(document)
    assert paths(t) == ["/actors/alice", "/actors/alice"]
  end

  test "a proof expiring during a real actor lookup cannot authenticate", %{
    transport: t,
    proof: f
  } do
    # The proof is valid at admission, but the actual wire response arrives
    # later than its signed expiry. No verifier result is mocked.
    expires = DateTime.add(DateTime.utc_now(), 1_500, :millisecond)
    document = Fixture.document(f, expires: DateTime.to_iso8601(expires))
    assert DataIntegrityProof.envelope?(document)
    Transport.respond(t, :actor, Map.put(Peer.json(f.actor), :delay_ms, 1_800))
    assert {:error, :invalid_integrity_proof} == DataIntegrityProof.verify(document)
    assert paths(t) == ["/actors/alice"]
  end

  test "a proof expiring during a callback lookup cannot authenticate", %{proof: f} do
    expires = DateTime.add(DateTime.utc_now(), 500, :millisecond)
    document = Fixture.document(f, expires: DateTime.to_iso8601(expires))
    assert DataIntegrityProof.envelope?(document)
    fetch = Fixture.fetcher(f)

    delayed = fn id ->
      wait_for_expiry(expires)
      fetch.(id)
    end

    assert {:error, :invalid_integrity_proof} == DataIntegrityProof.verify(document, delayed)
    assert Fixture.requests(f) == [f.actor_id]
  end

  test "expired object proofs stop before lookup despite a cached transport key", %{
    transport: t,
    proof: f
  } do
    assert Signature.validate_signature(Transport.signed_request(t))

    document =
      Fixture.document(f,
        created: "2020-01-01T00:00:00Z",
        expires: "2021-01-01T00:00:00Z"
      )

    assert {:error, :invalid_integrity_proof} == DataIntegrityProof.verify(document)
    assert paths(t) == ["/keys/server", "/actors/alice"]
    assert Signature.validate_signature(Transport.signed_request(t))
  end

  test "malformed signed expiry values never create actor lookup work", %{transport: t, proof: f} do
    for expires <- [nil, 1, 1.0, "NaN", "not-a-timestamp"] do
      document = Fixture.document(f, expires: expires)
      assert {:error, :invalid_integrity_proof} == DataIntegrityProof.verify(document)
    end

    assert paths(t) == []
  end

  test "future proof creation is rejected before an actor lookup", %{transport: t, proof: f} do
    created = DateTime.add(DateTime.utc_now(), 600, :second) |> DateTime.to_iso8601()

    assert {:error, :invalid_integrity_proof} ==
             DataIntegrityProof.verify(Fixture.document(f, created: created))

    assert paths(t) == []
  end

  test "persistent object proofs do not inherit the HTTP replay window", %{transport: t, proof: f} do
    document = Fixture.document(f, created: "2020-01-01T00:00:00Z")
    assert {:ok, f.actor_id} == DataIntegrityProof.verify(document)
    assert paths(t) == ["/actors/alice"]
  end

  test "an unexpired proof stays valid alongside a cached transport key", %{
    transport: t,
    proof: f
  } do
    assert Signature.validate_signature(Transport.signed_request(t))
    expires = DateTime.add(DateTime.utc_now(), 30, :second) |> DateTime.to_iso8601()
    assert {:ok, f.actor_id} == DataIntegrityProof.verify(Fixture.document(f, expires: expires))
    assert Signature.validate_signature(Transport.signed_request(t))
    assert paths(t) == ["/keys/server", "/actors/alice", "/actors/alice"]
  end

  test "cached identity presentation cannot outlive its signed expiry", %{proof: f} do
    expires = DateTime.add(DateTime.utc_now(), 500, :millisecond)
    statement = Fixture.identity(f, expires: DateTime.to_iso8601(expires))
    assert {:ok, statement} == IdentityProof.verify(statement, f.actor_id)
    assert IdentityProof.current([statement]) == [statement]
    wait_for_expiry(expires)
    assert IdentityProof.current([statement]) == []
    assert {:error, :invalid_identity_proof} == IdentityProof.verify(statement, f.actor_id)
    assert Fixture.requests(f) == []
  end

  test "a changed assertion key is not replaced by a cached HTTP key", %{transport: t, proof: f} do
    assert Signature.validate_signature(Transport.signed_request(t))
    material = Transport.material()
    method = Transport.method(t, material)
    Transport.serve(t, :actor, Map.put(f.actor, "verificationMethod", [method]))
    assert {:error, :invalid_integrity_proof} == DataIntegrityProof.verify(Fixture.document(f))
    rotated = %{f | public: material.raw_public, private: material.private, method: method}
    assert {:ok, f.actor_id} == DataIntegrityProof.verify(Fixture.document(rotated))
    assert paths(t) == ["/keys/server", "/actors/alice", "/actors/alice", "/actors/alice"]
  end

  test "failed actor lookup does not become a cached proof rejection", %{transport: t, proof: f} do
    document = Fixture.document(f)

    assert {:error, {:key_fetch, :timeout}} ==
             DataIntegrityProof.verify(document, fn _ -> {:error, :timeout} end)

    assert {:ok, f.actor_id} == DataIntegrityProof.verify(document)
    assert paths(t) == ["/actors/alice"]
  end

  defp paths(transport), do: Enum.map(Transport.requests(transport), & &1.target)

  defp wait_for_expiry(expires) do
    # Use a monotonic watchdog so a wall-clock adjustment cannot stall the
    # qualification process. Polling is bounded to two seconds per fixture.
    wait_for_expiry(expires, System.monotonic_time(:millisecond) + 2_000)
  end

  defp wait_for_expiry(expires, deadline) do
    remaining = DateTime.diff(expires, DateTime.utc_now(), :millisecond)

    cond do
      remaining < 0 ->
        :ok

      System.monotonic_time(:millisecond) >= deadline ->
        raise "Fixture expiry watchdog exceeded"

      true ->
        Process.sleep(min(remaining + 1, 25))
        wait_for_expiry(expires, deadline)
    end
  end
end

# end of key_purpose_lifetime_workload_test.exs
