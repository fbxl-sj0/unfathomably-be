# Unfathomably authenticated synchronization headers
# File: follower_sync_header_authentication_test.exs
# Purpose: Bind synchronization claims to the signature actually verified.
# Responsibilities: Real RFC signatures, format/label isolation and malformed wire input.
# This suite does not prove actor key discovery, block-list synchronization or wire delivery.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.FollowerSyncHeaderAuthenticationTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory
  import Plug.Conn

  alias Pleroma.HTTP.AuthenticatedHeaders
  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.Signature
  alias Pleroma.Web.ActivityPub.FollowersSynchronization
  alias Pleroma.Web.Endpoint
  alias Pleroma.Workers.FollowersSynchronizationWorker

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([FollowersSynchronization, :enabled], true)
    clear_config([FollowersSynchronization, :managed_origin], Endpoint.url())

    owner = insert(:user)
    [entry] = :public_key.pem_decode(owner.keys)
    private_key = :public_key.pem_entry_decode(entry)

    # ASN.1 RSA private-key tuples carry the modulus and public exponent before
    # the private fields. Keep the test verifier on the corresponding public key.
    {:RSAPrivateKey, _version, modulus, exponent, _private_exponent, _prime1, _prime2, _exponent1,
     _exponent2, _coefficient, _other_primes} = private_key

    public_key = {:RSAPublicKey, modulus, exponent}
    public_pem = :public_key.pem_encode([:public_key.pem_entry_encode(:RSAPublicKey, public_key)])

    sender =
      insert(:user,
        local: false,
        ap_id: "https://sender.example/users/signer",
        follower_address: "https://sender.example/users/signer/followers",
        keys: owner.keys,
        public_key: public_pem
      )

    digest = FollowersSynchronization.digest([Endpoint.url() <> "/users/probe"])
    url = sender.ap_id <> "/followers_synchronization"
    header = ~s(collectionId="#{sender.follower_address}", url="#{url}", digest="#{digest}")

    %{
      sender: sender,
      private_key: private_key,
      public_key: public_key,
      header: header,
      url: url,
      digest: digest,
      params: %{"type" => "Create", "actor" => sender.ap_id}
    }
  end

  test "accepts coverage from the selected and verified RSA signature", context do
    conn = rfc_request(context, true)
    assert :ok = enqueue(conn, context.params)

    assert_enqueued(
      worker: FollowersSynchronizationWorker,
      args: %{"actor" => context.sender.ap_id, "url" => context.url, "digest" => context.digest}
    )
  end

  test "accepts coverage from the selected and verified Ed25519 signature", context do
    {public_key, private_key} = :crypto.generate_key(:eddsa, :ed25519)
    context = %{context | private_key: private_key, public_key: {:ed25519, public_key}}
    conn = rfc_request(context, true, :ed25519)
    assert :ok = enqueue(conn, context.params)
    assert_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "does not accept an authenticated signature lacking synchronization coverage", context do
    conn = rfc_request(context, false)
    assert :ok = enqueue(conn, context.params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "an unverified dictionary member cannot lend coverage", context do
    conn = rfc_request(context, false)
    [input] = get_req_header(conn, "signature-input")

    extra =
      ~s|ignored=("collection-synchronization");created=#{System.system_time(:second)};keyid="#{context.sender.ap_id}#unused"|

    conn =
      conn |> put_req_header("signature-input", input <> ", " <> extra) |> authenticate(context)

    assert :ok = enqueue(conn, context.params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "even a valid unselected signature cannot lend its components", context do
    conn = rfc_request(context, false)
    covering = rfc_request(context, true)
    [input] = get_req_header(conn, "signature-input")
    [signature] = get_req_header(conn, "signature")
    [extra_input] = get_req_header(covering, "signature-input")
    [extra_signature] = get_req_header(covering, "signature")

    conn =
      conn
      |> put_req_header(
        "signature-input",
        input <> ", " <> String.replace_prefix(extra_input, "sig1=", "sig2=")
      )
      |> put_req_header(
        "signature",
        signature <> ", " <> String.replace_prefix(extra_signature, "sig1=", "sig2=")
      )
      |> authenticate(context)

    assert :ok = enqueue(conn, context.params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "malformed RFC input cannot borrow declared legacy coverage", context do
    conn = legacy_request(context, true)
    conn = put_req_header(conn, "signature-input", ~s|fake=("collection-synchronization")|)

    assert :ok = enqueue(conn, context.params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "legacy signatures without RFC input retain synchronization coverage", context do
    assert :ok = enqueue(legacy_request(context, true), context.params)
    assert_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "legacy signatures without covered synchronization do not enqueue", context do
    assert :ok = enqueue(legacy_request(context, false), context.params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "a false authentication result cannot enqueue", context do
    conn = rfc_request(context, true)
    conn = assign(conn, :valid_signature, false)
    assert :ok = enqueue(conn, context.params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "a verified sender does not authorize another activity actor", context do
    params = Map.put(context.params, "actor", "https://sender.example/users/another")
    assert :ok = enqueue(rfc_request(context, true), params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "embedded actor references preserve verified coverage", context do
    context = %{
      context
      | params: Map.put(context.params, "actor", %{"id" => context.sender.ap_id})
    }

    assert :ok = enqueue(rfc_request(context, true), context.params)
    assert_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "a signed cross-origin synchronization URL does not enqueue", context do
    context = %{
      context
      | header: String.replace(context.header, context.url, "https://other.example/sync")
    }

    assert :ok = enqueue(rfc_request(context, true), context.params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "a signed malformed port returns normally without enqueue", context do
    context = %{
      context
      | header: String.replace(context.header, context.url, "https://sender.example:bad/sync")
    }

    assert :ok = enqueue(rfc_request(context, true), context.params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "a signed collection must still match the sender's followers", context do
    context = %{
      context
      | header:
          String.replace(
            context.header,
            context.sender.follower_address,
            context.sender.ap_id <> "/other"
          )
    }

    assert :ok = enqueue(rfc_request(context, true), context.params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "disabled synchronization remains a no-op", context do
    clear_config([FollowersSynchronization, :enabled], false)
    assert :ok = enqueue(rfc_request(context, true), context.params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "duplicate synchronization fields cannot enqueue", context do
    conn = rfc_request(context, true)

    conn = %{
      conn
      | req_headers: [{"collection-synchronization", context.header} | conn.req_headers]
    }

    assert :ok = enqueue(conn, context.params)
    refute_enqueued(worker: FollowersSynchronizationWorker)
  end

  test "trailing newline is not part of a valid header", context do
    assert {:error, :invalid_header} =
             FollowersSynchronization.parse_header(context.header <> "\n")
  end

  test "line breaks are not optional separator whitespace", context do
    header = String.replace(context.header, ", url", ",\nurl")
    assert {:error, :invalid_header} = FollowersSynchronization.parse_header(header)
  end

  test "horizontal separator whitespace remains supported", context do
    header = String.replace(context.header, ", url", ",\turl")
    assert {:ok, %{url: url}} = FollowersSynchronization.parse_header(header)
    assert url == context.url
  end

  test "malformed URL ports return an ordinary parse error", context do
    header = String.replace(context.header, context.url, "https://sender.example:bad/sync")
    assert {:error, :invalid_url} = FollowersSynchronization.parse_header(header)
  end

  test "origin checks fail closed for malformed URL ports" do
    refute FollowersSynchronization.same_origin?(
             "https://sender.example:bad",
             "https://sender.example"
           )
  end

  test "credentialed origins do not claim ordinary origin ownership" do
    refute FollowersSynchronization.same_origin?(
             "https://user@sender.example",
             "https://sender.example"
           )
  end

  test "oversized headers are rejected by the public parser", context do
    header =
      String.replace(
        context.header,
        context.url,
        "https://sender.example/" <> String.duplicate("x", 2_049)
      )

    assert {:error, :invalid_header} = FollowersSynchronization.parse_header(header)
  end

  for header <- [nil, false, 42, %{}, [], <<255>>] do
    test "malformed header #{inspect(header)} returns an ordinary error" do
      assert {:error, :invalid_header} =
               FollowersSynchronization.parse_header(unquote(Macro.escape(header)))
    end
  end

  test "shared coverage accepts the actually signed Block field", context do
    context = Map.put(context, :synchronization_header, "block-synchronization")
    conn = rfc_request(context, true)
    assert AuthenticatedHeaders.covered?(conn, "Block-Synchronization")
    refute AuthenticatedHeaders.covered?(conn, "collection-synchronization")
  end

  test "shared Block coverage supports verified Ed25519", context do
    {public_key, private_key} = :crypto.generate_key(:eddsa, :ed25519)
    context = %{context | private_key: private_key, public_key: {:ed25519, public_key}}
    context = Map.put(context, :synchronization_header, "block-synchronization")

    assert AuthenticatedHeaders.covered?(
             rfc_request(context, true, :ed25519),
             "block-synchronization"
           )
  end

  test "a valid signature without Block coverage cannot authorize its field", context do
    context = Map.put(context, :synchronization_header, "block-synchronization")
    refute AuthenticatedHeaders.covered?(rfc_request(context, false), "block-synchronization")
  end

  test "an unselected valid signature cannot lend Block coverage", context do
    context = Map.put(context, :synchronization_header, "block-synchronization")
    conn = rfc_request(context, false)
    covering = rfc_request(context, true)
    [input] = get_req_header(conn, "signature-input")
    [signature] = get_req_header(conn, "signature")
    [extra_input] = get_req_header(covering, "signature-input")
    [extra_signature] = get_req_header(covering, "signature")

    conn =
      conn
      |> put_req_header(
        "signature-input",
        input <> ", " <> String.replace_prefix(extra_input, "sig1=", "sig2=")
      )
      |> put_req_header(
        "signature",
        signature <> ", " <> String.replace_prefix(extra_signature, "sig1=", "sig2=")
      )
      |> authenticate(context)

    refute AuthenticatedHeaders.covered?(conn, "block-synchronization")
  end

  test "shared Block coverage retains verified legacy signatures", context do
    context = Map.put(context, :synchronization_header, "block-synchronization")
    assert AuthenticatedHeaders.covered?(legacy_request(context, true), "block-synchronization")
  end

  test "malformed RFC input cannot borrow legacy Block coverage", context do
    context = Map.put(context, :synchronization_header, "block-synchronization")
    conn = legacy_request(context, true)
    conn = put_req_header(conn, "signature-input", ~s|fake=("block-synchronization")|)
    refute AuthenticatedHeaders.covered?(conn, "block-synchronization")
  end

  test "duplicate Block fields and false authentication fail closed", context do
    context = Map.put(context, :synchronization_header, "block-synchronization")
    conn = rfc_request(context, true)

    refute AuthenticatedHeaders.covered?(
             assign(conn, :valid_signature, false),
             "block-synchronization"
           )

    duplicate = %{
      conn
      | req_headers: [{"block-synchronization", context.header} | conn.req_headers]
    }

    refute AuthenticatedHeaders.covered?(duplicate, "block-synchronization")
  end

  test "a removed field cannot reuse its previous verified declaration", context do
    context = Map.put(context, :synchronization_header, "block-synchronization")
    conn = rfc_request(context, true) |> delete_req_header("block-synchronization")
    refute AuthenticatedHeaders.covered?(conn, "block-synchronization")
  end

  test "shared coverage rejects malformed field names and request shapes", context do
    conn = rfc_request(context, true)

    for name <- [nil, false, 42, "bad name", "bad\nname", String.duplicate("x", 129), <<255>>] do
      refute AuthenticatedHeaders.covered?(conn, name)
    end

    refute AuthenticatedHeaders.covered?(%{}, "collection-synchronization")
  end

  defp enqueue(conn, params) do
    Oban.Testing.with_testing_mode(:manual, fn ->
      FollowersSynchronization.maybe_enqueue(conn, params)
    end)
  end

  defp rfc_request(context, covered, algorithm \\ :rsa) do
    name = Map.get(context, :synchronization_header, "collection-synchronization")
    body = Jason.encode!(context.params)
    headers = [{"host", authority()}, {"content-digest", MessageSignatures.content_digest(body)}]

    signed_headers =
      if covered, do: headers ++ [{name, context.header}], else: headers

    signed = sign_headers(context, signed_headers, algorithm)

    context
    |> request(body, headers ++ signed)
    |> put_req_header(name, context.header)
    |> authenticate(context)
  end

  defp sign_headers(context, headers, :rsa) do
    {:ok, signed} =
      MessageSignatures.sign(
        context.private_key,
        context.sender.ap_id <> "#main-key",
        "POST",
        Endpoint.url() <> "/inbox",
        headers
      )

    signed
  end

  defp sign_headers(context, headers, :ed25519) do
    {:ok, signed} =
      MessageSignatures.sign_ed25519(
        context.private_key,
        context.sender.ap_id <> "#ed25519",
        "POST",
        Endpoint.url() <> "/inbox",
        headers
      )

    signed
  end

  defp request(context, body, headers) do
    # The HTTP adapter supplies Host. Plug.Test owns conn.host and rejects
    # put_req_header/3 for Host, so install the adapter's wire headers here.
    conn = Plug.Test.conn("POST", Endpoint.url() <> "/inbox", body)
    headers = Enum.map(headers, fn {name, value} -> {String.downcase(name), value} end)
    conn = %{conn | req_headers: headers}

    conn
    |> assign(:content_digest_valid, true)
    |> assign(:user, context.sender)
  end

  defp authenticate(conn, context) do
    assert :ok = MessageSignatures.validate_result(conn, context.public_key)
    assign(conn, :valid_signature, true)
  end

  defp legacy_request(context, covered) do
    name = Map.get(context, :synchronization_header, "collection-synchronization")
    body = Jason.encode!(context.params)
    date = Signature.signed_date()
    digest = "SHA-256=" <> Base.encode64(:crypto.hash(:sha256, body))

    signed_headers = %{
      "(request-target)" => "post /inbox",
      "host" => authority(),
      "date" => date,
      "digest" => digest
    }

    signed_headers =
      if covered,
        do: Map.put(signed_headers, name, context.header),
        else: signed_headers

    signature = Signature.sign(context.sender, signed_headers)

    conn =
      request(context, body, [
        {"host", authority()},
        {"date", date},
        {"digest", digest},
        {"signature", signature},
        {name, context.header}
      ])

    conn = put_req_header(conn, "(request-target)", "post /inbox")

    assert is_list(HTTPSignatures.signature_for_conn(conn)["headers"])
    assert HTTPSignatures.validate_conn(conn, context.public_key)
    assign(conn, :valid_signature, true)
  end

  defp authority do
    uri = URI.parse(Endpoint.url())
    if uri.port == URI.default_port(uri.scheme), do: uri.host, else: "#{uri.host}:#{uri.port}"
  end
end

# end of follower_sync_header_authentication_test.exs
