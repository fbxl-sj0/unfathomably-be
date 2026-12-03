# Project: Unfathomably native authentication qualification
# File: signature_document_authority_test.exs
# Purpose: Prove real-wire shared-key authority, lifetime and signature behavior.
# Responsibilities: Exact delegation, material consistency and owned resources.
# Does not qualify TLS, public DNS, portable gateways or production deployment.
defmodule Pleroma.SignatureDocumentAuthorityTest do
  use Pleroma.DataCase, async: false
  alias Pleroma.HTTP.SharedKeyDocument
  alias Pleroma.NativeActorKeyFixture, as: Fixture
  alias Pleroma.NativeDocumentPeer, as: Peer
  alias Pleroma.Signature
  import Mox

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    clear_config([:http, :document_timeout])
    fixture = Fixture.start()
    %{fixture: fixture}
  end

  test "shared server ownership and bare actor delegation resolve", %{fixture: f} do
    assert {:ok, f.material.public} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
    assert targets(f) == ["/keys/server", "/actors/alice"]
  end

  test "publicKey references can name a matching embedded assertion", %{fixture: f} do
    method = Fixture.method(f, f.material)
    Fixture.serve(f, :actor, Map.put(f.actor, "assertionMethod", [method]))
    assert {:ok, f.material.public} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
  end

  test "equal id aliases and reference-only maps retain compatibility", %{fixture: f} do
    Fixture.serve(
      f,
      :actor,
      Map.put(f.actor, "publicKey", %{"id" => f.key_id, "@id" => f.key_id})
    )

    assert {:ok, f.material.public} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
  end

  test "conflicting key document identity aliases stop before actor lookup", %{fixture: f} do
    Fixture.serve(f, :key, Map.put(f.key, "@id", f.origin <> "/keys/other"))
    assert {:error, :invalid_shared_key_document} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
    assert targets(f) == ["/keys/server"]
  end

  test "nonstring key identity cannot hide behind a valid alternate identity", %{fixture: f} do
    Fixture.serve(f, :key, f.key |> Map.put("id", 1) |> Map.put("@id", f.key_id))
    assert {:error, :invalid_shared_key_document} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
    assert targets(f) == ["/keys/server"]
  end

  test "conflicting owner reference aliases cannot choose an authority", %{fixture: f} do
    Fixture.serve(
      f,
      :key,
      Map.put(f.key, "owner", %{
        "id" => f.actor_id,
        "@id" => "https://unrelated.example/actors/server"
      })
    )

    assert {:error, :invalid_shared_key_document} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
    assert targets(f) == ["/keys/server"]
  end

  test "actor document ID must exactly match the requested actor ID", %{fixture: f} do
    Fixture.serve(f, :actor, Map.put(f.actor, "id", f.origin <> "/actors/other"))

    assert {:error, :invalid_shared_key_document} ==
             SharedKeyDocument.fetch(f.key_id, f.actor_id)

    assert targets(f) == ["/keys/server", "/actors/alice"]
  end

  test "a same origin owner cannot mask a foreign controller", %{fixture: f} do
    Fixture.serve(
      f,
      :key,
      Map.put(f.key, "controller", "https://unrelated.example/actors/server")
    )

    assert {:error, :invalid_shared_key_document} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
    assert targets(f) == ["/keys/server"]
  end

  test "all matching delegation identity aliases must agree", %{fixture: f} do
    Fixture.serve(
      f,
      :actor,
      Map.put(f.actor, "publicKey", [
        f.key_id,
        %{"id" => f.key_id, "@id" => f.origin <> "/keys/other"}
      ])
    )

    assert {:error, :invalid_shared_key_document} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
  end

  test "an actor without the exact delegation cannot authorize a key", %{fixture: f} do
    Fixture.serve(f, :actor, Map.put(f.actor, "publicKey", f.origin <> "/keys/other"))
    assert {:error, :invalid_shared_key_document} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
  end

  test "embedded PEM material cannot disagree with the fetched key", %{fixture: f} do
    other = Fixture.material()

    Fixture.serve(
      f,
      :actor,
      Map.put(f.actor, "publicKey", %{
        "id" => f.key_id,
        "owner" => f.actor_id,
        "publicKeyPem" => other.pem
      })
    )

    assert {:error, :invalid_shared_key_document} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
  end

  test "a correct duplicate does not hide a contradictory JWK", %{fixture: f} do
    Fixture.serve(
      f,
      :actor,
      Map.put(f.actor, "assertionMethod", [
        Fixture.method(f, f.material),
        Fixture.method(f, Fixture.material())
      ])
    )

    assert {:error, :invalid_shared_key_document} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
  end

  test "embedded private JWK material never becomes a public delegation", %{fixture: f} do
    method = Fixture.method(f, f.material) |> put_in(["publicKeyJwk", "d"], "private")
    Fixture.serve(f, :actor, Map.put(f.actor, "assertionMethod", [method]))
    assert {:error, :invalid_shared_key_document} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
  end

  test "a JSON media type prefix is not an actual JSON media type", %{fixture: f} do
    response = Peer.json(f.key) |> Map.put(:headers, [{"content-type", "application/jsonp"}])
    Fixture.respond(f, :key, response)
    assert {:error, :invalid_shared_key_document} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
    assert targets(f) == ["/keys/server"]
  end

  test "case insensitive media types retain charset compatibility", %{fixture: f} do
    response =
      Peer.json(f.key)
      |> Map.put(:headers, [{"Content-Type", "Application/Activity+JSON; charset=utf-8"}])

    Fixture.respond(f, :key, response)
    assert {:ok, f.material.public} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
  end

  test "relative redirects work without a response URL", %{fixture: f} do
    Fixture.respond(f, :key, Peer.redirect("/keys/current"))
    response = Peer.json(f.key) |> Map.update!(:headers, &[{"x-fixture-omit-url", "true"} | &1])
    Fixture.route(f, "/keys/current", response)
    assert {:ok, f.material.public} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
    assert targets(f) == ["/keys/server", "/keys/current", "/actors/alice"]
  end

  test "different actor origins are rejected before any request", %{fixture: f} do
    assert {:error, :invalid_shared_key_document} ==
             SharedKeyDocument.fetch(f.key_id, "https://unrelated.example/actors/alice")

    assert targets(f) == []
  end

  test "private key origins never reach the fixture adapter", %{fixture: f} do
    assert {:error, _reason} =
             SharedKeyDocument.fetch(
               "https://127.0.0.1/keys/server",
               "https://127.0.0.1/actors/alice"
             )

    assert targets(f) == []
  end

  test "key and actor requests share one deadline", %{fixture: f} do
    Pleroma.Config.put([:http, :document_timeout], 300)
    Fixture.respond(f, :key, Peer.json(f.key) |> Map.put(:delay_ms, 200))
    Fixture.respond(f, :actor, Peer.json(f.actor) |> Map.put(:delay_ms, 200))
    assert {:error, :timeout} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
    assert targets(f) == ["/keys/server", "/actors/alice"]
  end

  test "a bounded key lookup closes its actual blocked socket", %{fixture: f} do
    Pleroma.Config.put([:http, :document_timeout], 100)
    Fixture.respond(f, :key, %{status: 200, body: "", headers: [], wait_for_client_close: true})
    assert {:error, :timeout} == SharedKeyDocument.fetch(f.key_id, f.actor_id)
    assert wait_closed(f, 100)
    assert targets(f) == ["/keys/server"]
  end

  test "key response body limits hold before actor discovery", %{fixture: f} do
    Fixture.respond(f, :key, %{
      status: 200,
      body: String.duplicate(" ", 65_537),
      headers: [{"content-type", "application/activity+json"}]
    })

    assert {:error, _reason} = SharedKeyDocument.fetch(f.key_id, f.actor_id)
    assert targets(f) == ["/keys/server"]
  end

  test "valid shared key signatures retain their actor and cache", %{fixture: f} do
    conn = Fixture.signed_request(f)
    assert {:ok, f.actor_id} == Signature.validate_signature_identity(conn)
    assert Cachex.get(Fixture.cache(), {f.actor_id, f.key_id}) == {:ok, f.material.public}
    count = length(targets(f))
    assert {:ok, f.actor_id} == Signature.validate_signature_identity(conn)
    assert length(targets(f)) == count
  end

  test "real signature verification rejects contradictory delegation aliases", %{fixture: f} do
    Fixture.serve(
      f,
      :actor,
      Map.put(f.actor, "publicKey", %{"id" => f.key_id, "@id" => f.origin <> "/keys/other"})
    )

    assert {:error, :invalid_signature} ==
             Signature.validate_signature_identity(Fixture.signed_request(f))
  end

  test "real signature verification rejects conflicting embedded key material", %{fixture: f} do
    other = Fixture.material()

    Fixture.serve(
      f,
      :actor,
      Map.put(f.actor, "publicKey", %{
        "id" => f.key_id,
        "owner" => f.actor_id,
        "publicKeyPem" => other.pem
      })
    )

    assert {:error, :invalid_signature} ==
             Signature.validate_signature_identity(Fixture.signed_request(f))
  end

  test "real signature verification rejects a hidden foreign controller", %{fixture: f} do
    Fixture.serve(
      f,
      :key,
      Map.put(f.key, "controller", "https://unrelated.example/actors/server")
    )

    assert {:error, :invalid_signature} ==
             Signature.validate_signature_identity(Fixture.signed_request(f))
  end

  test "shared key rotation rechecks delegation instead of trusting the old cache", %{fixture: f} do
    assert {:ok, f.actor_id} == Signature.validate_signature_identity(Fixture.signed_request(f))
    before = length(targets(f))
    rotated = Fixture.material()
    Fixture.serve(f, :key, Map.put(f.key, "publicKeyPem", rotated.pem))

    assert {:ok, f.actor_id} ==
             Signature.validate_signature_identity(Fixture.signed_request(f, rotated))

    assert length(targets(f)) == before + 2
  end

  defp targets(f), do: Enum.map(Fixture.requests(f), & &1.target)
  defp wait_closed(_f, 0), do: false

  defp wait_closed(f, remaining) do
    if Fixture.closed(f) == 1 do
      true
    else
      Process.sleep(10)
      wait_closed(f, remaining - 1)
    end
  end
end

# end of signature_document_authority_test.exs
