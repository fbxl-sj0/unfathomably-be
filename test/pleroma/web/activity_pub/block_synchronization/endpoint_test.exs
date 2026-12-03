# Project: Unfathomably block synchronization qualification
# File: endpoint_test.exs
# Purpose: Exercise private disclosure through the actual router and verifier.
# Responsibilities: Real signatures, scoped SQL, privacy and request budgets.
# This file does not publish activities or prove a stock peer exchange.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.EndpointTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.Signature
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Requester
  alias Pleroma.Web.Endpoint

  import Pleroma.Factory

  @path "/federation/block-sync"
  @peer "https://block-peer.example"

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:mrf_simple, :reject], [])
    clear_config([:mrf_simple, :accept], [])
    clear_config([:instance, :quarantined_instances], [])
    clear_config([:rate_limit, :block_sync_auth], nil)
    clear_config([:rate_limit, :block_sync_peer], nil)
    configure()

    reader = remote(@peer)
    target = remote(@peer)
    owner = insert(:user)
    insert(:user_relationship, source: owner, target: target.user)
    {:ok, reader: reader, target: target.user, owner: owner}
  end

  defp configure(overrides \\ []) do
    clear_config(
      Policy,
      Keyword.merge(
        [enabled: true, disclose: true, managed_origin: Endpoint.url(), peer_allowlist: [@peer]],
        overrides
      )
    )
  end

  defp remote(origin, options \\ []) do
    actor = origin <> "/users/blockpeer#{System.unique_integer([:positive])}"
    key_id = actor <> "#main-key"
    pem = File.read!("test/fixtures/rsa_keys/key_1.pem")
    [entry] = :public_key.pem_decode(pem)
    rsa = :public_key.pem_entry_decode(entry)
    {:RSAPrivateKey, _, modulus, exponent, _, _, _, _, _, _, _} = rsa

    {private, public, method} =
      if Keyword.get(options, :algorithm) == :ed25519 do
        {public, private} = :crypto.generate_key(:eddsa, :ed25519)

        {private, nil,
         %{
           "id" => key_id,
           "controller" => actor,
           "type" => "JsonWebKey2020",
           "publicKeyJwk" => %{
             "kty" => "OKP",
             "crv" => "Ed25519",
             "x" => Base.url_encode64(public, padding: false)
           }
         }}
      else
        public =
          :public_key.pem_encode([
            :public_key.pem_entry_encode(:RSAPublicKey, {:RSAPublicKey, modulus, exponent})
          ])

        {rsa, public, %{"id" => key_id, "owner" => actor, "publicKeyPem" => public}}
      end

    user =
      insert(:user,
        local: false,
        ap_id: actor,
        keys: pem,
        public_key: public,
        actor_type: Keyword.get(options, :role, "Person"),
        actor_extensions: %{"verificationMethod" => [method], "assertionMethod" => [key_id]}
      )

    %{user: user, private: private, key_id: key_id}
  end

  defp request(signer, format \\ :legacy, extra \\ [], path \\ @path) do
    url = Endpoint.url() <> path
    uri = URI.parse(url)
    host = URI.to_string(%URI{host: uri.host, port: uri.port, scheme: uri.scheme})
    host = String.replace_prefix(host, uri.scheme <> "://", "")

    headers =
      Enum.reduce(
        extra,
        [
          {"host", host},
          {"date", Signature.signed_date()},
          {"accept", "application/activity+json"}
        ],
        fn {key, value}, headers ->
          List.keystore(headers, key, 0, {key, value})
        end
      )

    signatures =
      case format do
        :legacy ->
          signed = Map.new(headers) |> Map.put("(request-target)", "get " <> path)
          [{"signature", Signature.sign(signer.user, signed)}]

        :rsa ->
          {:ok, signatures} =
            MessageSignatures.sign(signer.private, signer.key_id, "GET", url, headers)

          signatures

        :ed25519 ->
          {:ok, signatures} =
            MessageSignatures.sign_ed25519(signer.private, signer.key_id, "GET", url, headers)

          signatures
      end

    conn = Plug.Test.conn("GET", url)

    %{
      conn
      | req_headers:
          headers ++ Enum.map(signatures, fn {key, value} -> {String.downcase(key), value} end)
    }
  end

  defp execute(conn), do: Endpoint.call(conn, Endpoint.init([]))
  defp body(conn), do: Jason.decode!(conn.resp_body)

  test "disabled endpoint does not disclose even to a signed peer", %{reader: reader} do
    configure(enabled: false)
    conn = reader |> request() |> execute()
    assert conn.status == 404
    assert get_resp_header(conn, "cache-control") == ["private, no-store"]
  end

  test "unsigned requests receive 401, not an empty collection" do
    conn = Plug.Test.conn("GET", Endpoint.url() <> @path)
    conn = %{conn | req_headers: [{"accept", "application/activity+json"}]} |> execute()
    assert conn.status == 401
    refute Map.has_key?(body(conn), "orderedItems")
  end

  test "preexisting cookie and verification assigns cannot supply authentication", %{
    reader: reader
  } do
    conn = Plug.Test.conn("GET", Endpoint.url() <> @path)
    conn = conn |> assign(:user, reader.user) |> assign(:valid_signature, true)
    assert Requester.verify(conn) == {:error, :unauthenticated}
  end

  test "legacy signed GET returns the exact destination set and body digest", context do
    conn = context.reader |> request() |> execute()
    assert conn.status == 200
    document = body(conn)
    assert document["type"] == "OrderedCollection"
    assert document["totalItems"] == 1

    assert document["orderedItems"] == [
             %{
               "type" => "Block",
               "actor" => context.owner.ap_id,
               "object" => context.target.ap_id
             }
           ]

    assert {:ok, document["blockSynchronizationDigest"]} ==
             Protocol.digest([{context.owner.ap_id, context.target.ap_id}])

    assert get_resp_header(conn, "cache-control") == ["private, no-store"]
    assert [content_type] = get_resp_header(conn, "content-type")
    assert String.starts_with?(content_type, "application/activity+json")
  end

  test "RFC 9421 RSA signatures use the actual request verifier", %{reader: reader} do
    assert reader |> request(:rsa) |> execute() |> Map.fetch!(:status) == 200
  end

  test "RFC 9421 Ed25519 key owners can fetch their scoped collection" do
    reader = remote(@peer, algorithm: :ed25519)
    assert reader |> request(:ed25519) |> execute() |> Map.fetch!(:status) == 200
  end

  test "valid Person, Group and Application owners are all supported" do
    for role <- ["Person", "Group", "Application"] do
      assert @peer |> remote(role: role) |> request(:rsa) |> execute() |> Map.fetch!(:status) ==
               200
    end
  end

  test "authenticated disclosure denial returns 403 rather than an empty set", %{reader: reader} do
    configure(disclose: false)
    conn = reader |> request() |> execute()
    assert conn.status == 403
    refute Map.has_key?(body(conn), "orderedItems")
    assert get_resp_header(conn, "etag") == []
  end

  test "local federation rejection overrides disclosure consent", %{reader: reader} do
    clear_config([:mrf_simple, :reject], [{"block-peer.example", "blocked"}])
    assert reader |> request() |> execute() |> Map.fetch!(:status) == 403
  end

  test "tampered signed fields cannot fetch blocks", %{reader: reader} do
    conn = request(reader, :rsa)
    conn = %{conn | req_headers: List.keystore(conn.req_headers, "date", 0, {"date", "invalid"})}
    assert execute(conn).status == 401
  end

  test "a signed Host for another server is rejected", %{reader: reader} do
    assert reader
           |> request(:rsa, [{"host", "other.example"}])
           |> execute()
           |> Map.fetch!(:status) == 401
  end

  test "client-selected actor and domain cannot change the disclosure destination", %{
    reader: reader
  } do
    conn =
      reader
      |> request(:rsa, [], @path <> "?actor=https%3A%2F%2Fother.example&domain=other.example")
      |> execute()

    assert conn.status == 200
    assert body(conn)["totalItems"] == 1
  end

  test "a key name from a different origin cannot authorize disclosure", %{reader: reader} do
    reader = %{reader | key_id: "https://unrelated-key.example/keys/foreign"}
    assert reader |> request(:rsa) |> execute() |> Map.fetch!(:status) == 401
  end

  test "conditional requests run authentication and authorization before 304", %{reader: reader} do
    initial = reader |> request(:rsa) |> execute()
    assert initial.status == 200
    [etag] = get_resp_header(initial, "etag")
    conn = reader |> request(:rsa, [{"if-none-match", etag}]) |> execute()
    assert conn.status == 304
    assert conn.resp_body == ""
    strong = String.trim_leading(etag, "W/")

    assert reader
           |> request(:rsa, [{"if-none-match", "\"other\", " <> strong}])
           |> execute()
           |> Map.fetch!(:status) == 304

    configure(disclose: false)

    assert reader |> request(:rsa, [{"if-none-match", etag}]) |> execute() |> Map.fetch!(:status) ==
             403

    unsigned = Plug.Test.conn("GET", Endpoint.url() <> @path)

    unsigned = %{
      unsigned
      | req_headers: [{"accept", "application/activity+json"}, {"if-none-match", "*"}]
    }

    assert execute(unsigned).status == 401
  end

  test "empty snapshots retain destination-specific ETags" do
    configure(peer_allowlist: ["*"])
    left = "https://empty-one.example" |> remote() |> request(:rsa) |> execute()
    right = "https://empty-two.example" |> remote() |> request(:rsa) |> execute()
    assert left.status == 200 and right.status == 200
    assert body(left)["totalItems"] == 0
    assert body(right)["totalItems"] == 0
    assert get_resp_header(left, "etag") != get_resp_header(right, "etag")
  end

  test "SQL scope excludes imports, inactive actors, other origins and expired blocks", context do
    other = remote("https://other.example").user
    local_target = insert(:user)
    inactive = insert(:user, is_active: false)
    expired_target = remote(@peer).user
    future_target = remote(@peer).user
    wrong_port = remote(@peer <> ":8443").user
    wrong_scheme = remote("http://block-peer.example").user

    inactive_target =
      remote(@peer).user |> Ecto.Changeset.change(is_active: false) |> Pleroma.Repo.update!()

    insert(:user_relationship, source: context.owner, target: other)
    insert(:user_relationship, source: context.owner, target: local_target)
    insert(:user_relationship, source: other, target: context.target)
    insert(:user_relationship, source: inactive, target: context.target)
    insert(:user_relationship, source: context.owner, target: inactive_target)
    insert(:user_relationship, source: context.owner, target: wrong_port)
    insert(:user_relationship, source: context.owner, target: wrong_scheme)

    insert(:user_relationship,
      source: context.owner,
      target: expired_target,
      expires_at: DateTime.add(DateTime.utc_now(), -60) |> DateTime.truncate(:second)
    )

    insert(:user_relationship,
      source: context.owner,
      target: future_target,
      expires_at: DateTime.add(DateTime.utc_now(), 60) |> DateTime.truncate(:second)
    )

    conn = context.reader |> request(:rsa) |> execute()
    assert conn.status == 200
    assert body(conn)["totalItems"] == 2

    assert MapSet.new(Enum.map(body(conn)["orderedItems"], & &1["object"])) ==
             MapSet.new([context.target.ap_id, future_target.ap_id])
  end

  test "nondefault peer ports have their own collection", context do
    configure(peer_allowlist: [@peer <> ":8443"])
    peer = remote(@peer <> ":8443")
    insert(:user_relationship, source: context.owner, target: peer.user)
    conn = peer |> request(:rsa) |> execute()
    assert conn.status == 200
    assert Enum.map(body(conn)["orderedItems"], & &1["object"]) == [peer.user.ap_id]
  end

  test "zero-padded default ports remain in the complete set with byte-exact IDs", context do
    padded = remote(@peer <> ":00443").user
    other_port = remote(@peer <> ":4430").user
    insert(:user_relationship, source: context.owner, target: padded)
    insert(:user_relationship, source: context.owner, target: other_port)
    conn = context.reader |> request(:rsa) |> execute()
    assert conn.status == 200
    document = body(conn)
    assert document["totalItems"] == 2

    assert MapSet.new(Enum.map(document["orderedItems"], & &1["object"])) ==
             MapSet.new([context.target.ap_id, padded.ap_id])

    assert {:ok, document["blockSynchronizationDigest"]} ==
             Protocol.digest([
               {context.owner.ap_id, context.target.ap_id},
               {context.owner.ap_id, padded.ap_id}
             ])
  end

  test "zero-padded nondefault ports do not omit an equivalent actor", context do
    configure(peer_allowlist: [@peer <> ":8443"])
    reader = remote(@peer <> ":8443")
    padded = remote(@peer <> ":08443").user
    insert(:user_relationship, source: context.owner, target: padded)
    conn = reader |> request(:rsa) |> execute()
    assert conn.status == 200
    assert body(conn)["totalItems"] == 1
    assert Enum.map(body(conn)["orderedItems"], & &1["object"]) == [padded.ap_id]

    assert {:ok, body(conn)["blockSynchronizationDigest"]} ==
             Protocol.digest([{context.owner.ap_id, padded.ap_id}])
  end

  test "invalid cached actor IDs fail instead of producing an incomplete set", context do
    configure(peer_allowlist: [@peer <> ":8443"])
    reader = remote(@peer <> ":8443")
    valid = remote(@peer <> ":8443").user
    # SQL selects this authority, but literal whitespace invalidates the actor URL.
    invalid =
      valid
      |> Ecto.Changeset.change(ap_id: valid.ap_id <> "/invalid actor")
      |> Pleroma.Repo.update!()

    insert(:user_relationship, source: context.owner, target: invalid)
    conn = reader |> request(:rsa) |> execute()
    assert conn.status == 503
    refute Map.has_key?(body(conn), "orderedItems")
    assert get_resp_header(conn, "etag") == []
  end

  test "over-budget snapshots fail instead of silently truncating", context do
    configure(max_items: 1)
    insert(:user_relationship, source: context.owner, target: remote(@peer).user)
    conn = context.reader |> request(:rsa) |> execute()
    assert conn.status == 503
    refute Map.has_key?(body(conn), "orderedItems")
    assert get_resp_header(conn, "etag") == []
  end

  test "invalid item budgets fail explicitly", %{reader: reader} do
    configure(max_items: 0)
    assert reader |> request(:rsa) |> execute() |> Map.fetch!(:status) == 503
  end

  test "an old ETag cannot hide a changed SQL snapshot", context do
    initial = context.reader |> request(:rsa) |> execute()
    assert initial.status == 200
    [etag] = get_resp_header(initial, "etag")
    insert(:user_relationship, source: context.owner, target: remote(@peer).user)
    changed = context.reader |> request(:rsa, [{"if-none-match", etag}]) |> execute()
    assert changed.status == 200
    assert body(changed)["totalItems"] == 2
    refute get_resp_header(changed, "etag") == [etag]
  end

  test "per-peer rate budgets cannot be multiplied by rotating actor keys" do
    origin = "https://rate-block-peer.example"
    configure(peer_allowlist: [origin])
    clear_config([:rate_limit, :block_sync_peer], {60_000, 1})
    assert origin |> remote() |> request(:rsa) |> execute() |> Map.fetch!(:status) == 200
    assert origin |> remote() |> request(:rsa) |> execute() |> Map.fetch!(:status) == 429
  end

  test "inactive signing owners cannot retrieve private snapshots" do
    signer = remote(@peer)
    Pleroma.Repo.update!(Ecto.Changeset.change(signer.user, is_active: false))
    assert signer |> request(:rsa) |> execute() |> Map.fetch!(:status) == 401
  end
end

# end of endpoint_test.exs
