# Project: Unfathomably native authority qualification
# File: native_actor_key_fixture.ex
# Purpose: Serve independently mutable key and actor documents over a real wire.
# Responsibilities: Real signatures, exact request capture and owned cache cleanup.
# Does not prove TLS, public DNS, portable identities or production readiness.
defmodule Pleroma.NativeActorKeyFixture do
  alias Pleroma.Keys
  alias Pleroma.NativeDocumentPeer, as: Peer
  alias Pleroma.Signature

  import Mox
  @cache :shared_signature_key_cache

  def start do
    {:ok, state} = Agent.start(fn -> %{routes: %{}, keys: MapSet.new()} end)

    peer =
      Peer.start(fn request ->
        Agent.get(
          state,
          &Map.get(&1.routes, request.target, %{status: 404, body: "", headers: []})
        )
      end)

    origin = "https://8.8.8.8:#{peer.port}"
    actor_id = origin <> "/actors/alice"
    key_id = origin <> "/keys/server"
    material = material()

    key = %{
      "id" => key_id,
      "owner" => origin <> "/actors/server",
      "isShared" => true,
      "publicKeyPem" => material.pem
    }

    actor = %{
      "id" => actor_id,
      "type" => "Person",
      "preferredUsername" => "alice",
      "name" => "Native authority fixture",
      "inbox" => actor_id <> "/inbox",
      "outbox" => actor_id <> "/outbox",
      "publicKey" => key_id
    }

    fixture = %{
      state: state,
      peer: peer,
      origin: origin,
      actor_id: actor_id,
      key_id: key_id,
      key: key,
      actor: actor,
      material: material
    }

    serve(fixture, :key, key)
    serve(fixture, :actor, actor)
    wire_cache(fixture)
    stub(Pleroma.StubbedHTTPSignaturesMock, :validate_conn, &HTTPSignatures.validate_conn/1)

    old_adapter = Application.get_env(:tesla, :adapter)
    Application.put_env(:tesla, :adapter, Peer.Adapter)

    ExUnit.Callbacks.on_exit(fn ->
      if is_nil(old_adapter),
        do: Application.delete_env(:tesla, :adapter),
        else: Application.put_env(:tesla, :adapter, old_adapter)

      if Process.alive?(state) do
        Agent.get(state, & &1.keys) |> Enum.each(fn {cache, key} -> Cachex.del(cache, key) end)
        Agent.stop(state)
      end
    end)

    fixture
  end

  def material do
    {public, private} = :crypto.generate_key(:eddsa, :ed25519)

    %{
      public: {:ed25519, public},
      raw_public: public,
      private: private,
      pem: Keys.ed25519_public_key_to_pem(public)
    }
  end

  def method(fixture, material) do
    %{
      "id" => fixture.key_id,
      "controller" => fixture.actor_id,
      "type" => "JsonWebKey2020",
      "publicKeyJwk" => %{
        "kty" => "OKP",
        "crv" => "Ed25519",
        "x" => Base.url_encode64(material.raw_public, padding: false)
      }
    }
  end

  def serve(fixture, role, document), do: respond(fixture, role, Peer.json(document))

  def respond(fixture, role, response) do
    target = if role == :key, do: "/keys/server", else: "/actors/alice"
    route(fixture, target, response)
  end

  def route(fixture, target, response) do
    Agent.update(fixture.state, &%{&1 | routes: Map.put(&1.routes, target, response)})
    :ok
  end

  def requests(fixture), do: Peer.requests(fixture.peer)
  def closed(fixture), do: Peer.closed(fixture.peer)
  def cache, do: @cache

  def signed_request(fixture, material \\ nil) do
    material = material || fixture.material
    conn = Plug.Test.conn("GET", "/native-key-authority")

    headers = %{
      "host" => conn.host,
      "date" => Signature.signed_date(),
      "(request-target)" => "get /native-key-authority",
      "activitypub-actor" => fixture.actor_id
    }

    names = ["(request-target)", "host", "date", "activitypub-actor"]
    base = HTTPSignatures.build_signing_string(headers, names)
    signature = :crypto.sign(:eddsa, :none, base, [material.private, :ed25519])

    value =
      "keyId=\"#{fixture.key_id}\",algorithm=\"ed25519\",headers=\"#{Enum.join(names, " ")}\",signature=\"#{Base.encode64(signature)}\""

    %{
      conn
      | req_headers: [
          {"host", conn.host},
          {"date", headers["date"]},
          {"activitypub-actor", fixture.actor_id},
          {"signature", value}
        ]
    }
  end

  defp wire_cache(fixture) do
    stub(Pleroma.CachexMock, :get, fn cache, key ->
      own(fixture, cache, key)
      Cachex.get(cache, key)
    end)

    stub(Pleroma.CachexMock, :put, fn cache, key, value ->
      own(fixture, cache, key)
      Cachex.put(cache, key, value)
    end)

    stub(Pleroma.CachexMock, :put, fn cache, key, value, opts ->
      own(fixture, cache, key)
      Cachex.put(cache, key, value, opts)
    end)

    stub(Pleroma.CachexMock, :del, fn cache, key ->
      own(fixture, cache, key)
      Cachex.del(cache, key)
    end)
  end

  defp own(fixture, cache, key) do
    if owned?(key, fixture.origin),
      do:
        Agent.update(
          fixture.state,
          &%{&1 | keys: MapSet.put(&1.keys, {cache, key})}
        )

    :ok
  end

  defp owned?(value, origin) when is_binary(value), do: String.contains?(value, origin)

  defp owned?(value, origin) when is_tuple(value),
    do: value |> Tuple.to_list() |> Enum.any?(&owned?(&1, origin))

  defp owned?(_value, _origin), do: false
end

# end of native_actor_key_fixture.ex
