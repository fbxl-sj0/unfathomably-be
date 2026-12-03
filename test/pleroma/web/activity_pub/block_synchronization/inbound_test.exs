# Project: Unfathomably authenticated block repair qualification
# File: inbound_test.exs
# Purpose: Exercise real signature admission and durable inbox ordering.
# Responsibilities: Key ownership, covered hints, cooldowns and optional failures.
# This file does not contact peers or run queued production activities.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.InboundTest do
  use Pleroma.Web.ConnCase, async: false

  alias Oban.Job
  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.Repo
  alias Pleroma.Signature
  alias Pleroma.Web.ActivityPub.ActivityPubController
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Inbound
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Requester
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.Federator
  alias Pleroma.Web.Plugs.EnsureHostMatchesPlug
  alias Pleroma.Web.Plugs.HTTPSignaturePlug
  alias Pleroma.Workers.BlockSynchronizationWorker, as: Worker

  import Ecto.Query
  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory

  @peer "https://intake-block.example"
  @url @peer <> "/blocks"
  @cache :block_synchronization_intake_cache

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:mrf_simple, :reject], [])
    clear_config([:mrf_simple, :accept], [])
    clear_config([:instance, :quarantined_instances], [])
    clear_config([:activitypub, :authorized_fetch_mode], :disabled)
    configure()
    Cachex.clear(@cache)
    on_exit(fn -> Cachex.clear(@cache) end)
    %{signer: signer()}
  end

  defp configure(overrides \\ []) do
    clear_config(
      Policy,
      Keyword.merge(
        [
          enabled: true,
          receive: true,
          disclose: false,
          managed_origin: Endpoint.url(),
          peer_allowlist: [@peer]
        ],
        overrides
      )
    )
  end

  defp signer(options \\ []) do
    pem = File.read!("test/fixtures/rsa_keys/key_1.pem")
    [entry] = :public_key.pem_decode(pem)
    rsa = :public_key.pem_entry_decode(entry)
    {:RSAPrivateKey, _, modulus, exponent, _, _, _, _, _, _, _} = rsa
    actor = @peer <> "/users/signer#{System.unique_integer([:positive])}"
    key_id = actor <> "#main-key"

    {private, public, method} =
      if options[:ed25519] do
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
        is_active: Keyword.get(options, :active, true),
        actor_type: Keyword.get(options, :role, "Person"),
        actor_extensions: %{"verificationMethod" => [method], "assertionMethod" => [key_id]}
      )

    %{user: user, private: private, key_id: key_id}
  end

  defp activity(signer) do
    %{
      "id" => signer.user.ap_id <> "/activities/hint",
      "type" => "Create",
      "actor" => signer.user.ap_id,
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "object" => %{
        "id" => signer.user.ap_id <> "/posts/hint",
        "type" => "Note",
        "attributedTo" => signer.user.ap_id,
        "content" => "private fixture, not published",
        "to" => ["https://www.w3.org/ns/activitystreams#Public"]
      }
    }
  end

  defp request(signer, format \\ :legacy, options \\ []) do
    body = Jason.encode!(activity(signer))
    url = Endpoint.url() <> "/inbox"
    uri = URI.parse(url)

    host =
      URI.to_string(%URI{scheme: uri.scheme, host: uri.host, port: uri.port})
      |> String.replace_prefix(uri.scheme <> "://", "")

    {:ok, hint} =
      Protocol.format_header(Keyword.get(options, :url, @url), String.duplicate("0", 64))

    hint = Keyword.get(options, :header, hint)
    digest = "SHA-256=" <> Base.encode64(:crypto.hash(:sha256, body))
    content_digest = MessageSignatures.content_digest(body)

    base = [
      {"host", host},
      {"date", Keyword.get(options, :date, Signature.signed_date())},
      {"digest", digest},
      {"content-type", "application/activity+json"},
      {"content-digest", content_digest}
    ]

    signed =
      if Keyword.get(options, :covered, true),
        do: base ++ [{"block-synchronization", hint}],
        else: base

    signatures =
      case format do
        :legacy ->
          [
            {"signature",
             Signature.sign(
               signer.user,
               Map.put(Map.new(signed), "(request-target)", "post /inbox")
             )}
          ]

        :rsa ->
          {:ok, headers} =
            MessageSignatures.sign(signer.private, signer.key_id, "POST", url, signed)

          headers

        :ed25519 ->
          {:ok, headers} =
            MessageSignatures.sign_ed25519(signer.private, signer.key_id, "POST", url, signed)

          headers
      end

    conn = Plug.Test.conn("POST", url, body)

    headers =
      base ++
        [{"block-synchronization", hint}] ++
        Enum.map(signatures, fn {name, value} -> {String.downcase(name), value} end)

    %{conn | req_headers: headers}
    |> Phoenix.Controller.put_format("json")
    |> assign(:digest, digest)
    |> assign(:content_digest, content_digest)
    |> assign(:content_digest_valid, true)
  end

  defp authenticate(conn) do
    conn |> HTTPSignaturePlug.call([]) |> EnsureHostMatchesPlug.call([])
  end

  defp jobs,
    do: Repo.all(from(j in Job, where: j.worker == "Pleroma.Workers.BlockSynchronizationWorker"))

  defp admit(signer, format \\ :legacy, options \\ []) do
    conn = signer |> request(format, options) |> authenticate()
    assert conn.assigns[:valid_signature] == true
    assert conn.assigns[:actor_id] == signer.user.ap_id
    assert :ok = Inbound.maybe_enqueue(conn)
    conn
  end

  test "covered legacy POST schedules the verified key owner's peer", %{signer: signer} do
    admit(signer)
    assert [job] = jobs()
    assert job.args["peer"] == @peer
    assert job.args["url"] == @url
  end

  test "covered RFC 9421 RSA schedules a durable peer repair", %{signer: signer} do
    admit(signer, :rsa)
    assert [_] = jobs()
  end

  test "covered RFC 9421 Ed25519 schedules a durable peer repair" do
    admit(signer(ed25519: true), :ed25519)
    assert [_] = jobs()
  end

  for role <- ["Group", "Application"] do
    test "#{role} key owners do not require a Person role" do
      admit(signer(role: unquote(role)))
      assert [_] = jobs()
    end
  end

  test "an uncovered legacy extension does not authorize a fetch", %{signer: signer} do
    admit(signer, :legacy, covered: false)
    assert jobs() == []
  end

  test "an uncovered RFC extension does not authorize a fetch", %{signer: signer} do
    admit(signer, :rsa, covered: false)
    assert jobs() == []
  end

  test "a valid unselected RFC signature cannot lend coverage", %{signer: signer} do
    conn = request(signer, :rsa, covered: false)
    [date] = get_req_header(conn, "date")
    covering = request(signer, :rsa, date: date)
    assert authenticate(covering).assigns[:valid_signature] == true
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
      |> authenticate()

    assert conn.assigns[:valid_signature] == true
    assert :ok = Inbound.maybe_enqueue(conn)
    assert jobs() == []
  end

  test "tampering with a signed hint fails real authentication", %{signer: signer} do
    conn =
      signer |> request() |> put_req_header("block-synchronization", "tampered") |> authenticate()

    refute conn.assigns[:valid_signature] == true
    assert :ok = Inbound.maybe_enqueue(conn)
    assert jobs() == []
  end

  test "cookies and a boolean assign cannot replace the verified owner", %{signer: signer} do
    conn = signer |> request() |> assign(:user, signer.user) |> assign(:valid_signature, true)
    assert Requester.from_verified(conn) == {:error, :unauthenticated}
    assert :ok = Inbound.maybe_enqueue(conn)
    assert jobs() == []
  end

  test "an unrelated cookie user does not change a verified key's origin", %{signer: signer} do
    conn = signer |> request() |> authenticate() |> assign(:user, insert(:user))
    assert :ok = Inbound.maybe_enqueue(conn)
    assert [job] = jobs()
    assert job.args["peer"] == @peer
  end

  test "a signing key from another origin cannot delegate server-wide trust", %{signer: signer} do
    conn = request(signer, :rsa)
    # The common signature verifier can legitimately resolve an externally
    # hosted key. Verify the bytes, then exercise the stricter FEP owner boundary.
    foreign = "https://external-key.example/keys/main"
    body = Jason.encode!(activity(signer))

    headers =
      Enum.reject(conn.req_headers, fn {key, _} -> key in ["signature", "signature-input"] end)

    {:ok, signatures} =
      MessageSignatures.sign(signer.private, foreign, "POST", Endpoint.url() <> "/inbox", headers)

    headers =
      headers ++ Enum.map(signatures, fn {key, value} -> {String.downcase(key), value} end)

    conn = %{conn | req_headers: headers}
    {:RSAPrivateKey, _, modulus, exponent, _, _, _, _, _, _, _} = signer.private

    assert :ok =
             MessageSignatures.validate_result(
               %{
                 method: "POST",
                 target_uri: Endpoint.url() <> "/inbox",
                 req_headers: headers,
                 body: body
               },
               {:RSAPublicKey, modulus, exponent}
             )

    conn = conn |> assign(:valid_signature, true) |> assign(:actor_id, signer.user.ap_id)
    assert Requester.from_verified(conn) == {:error, :unauthenticated}
    assert :ok = Inbound.maybe_enqueue(conn)
    assert jobs() == []
  end

  test "foreign collection origins cannot borrow the activity actor or cookie", %{signer: signer} do
    configure(peer_allowlist: ["*"])
    admit(signer, :legacy, url: "https://foreign.example/blocks")
    assert jobs() == []
  end

  test "wrong scheme and port remain different peer authorities", %{signer: signer} do
    for url <- ["http://intake-block.example/blocks", "https://intake-block.example:8443/blocks"] do
      admit(signer, :legacy, url: url)
    end

    assert jobs() == []
  end

  test "duplicate extension fields never enqueue", %{signer: signer} do
    conn = signer |> request() |> authenticate()
    [header] = get_req_header(conn, "block-synchronization")
    conn = %{conn | req_headers: [{"block-synchronization", header} | conn.req_headers]}
    assert :ok = Inbound.maybe_enqueue(conn)
    assert jobs() == []
  end

  test "signed malformed and oversized hints do not enqueue", %{signer: signer} do
    for header <- ["garbage", "url=\"x\"", String.duplicate("x", 2_049)] do
      admit(signer, :legacy, header: header)
    end

    assert jobs() == []
  end

  test "inactive owners cannot authorize repairs" do
    signer = signer(active: false)
    conn = signer |> request() |> authenticate()
    assert :ok = Inbound.maybe_enqueue(conn)
    assert jobs() == []
  end

  test "policy is checked before using a warm cooldown", %{signer: signer} do
    conn = admit(signer)
    [job] = jobs()
    configure(receive: false)
    Cachex.del(@cache, @peer)
    assert :ok = Inbound.maybe_enqueue(conn)
    assert [same] = jobs()
    assert same.args["generation"] == job.args["generation"]
    assert Cachex.get(@cache, @peer) == {:ok, nil}
  end

  test "repeated hints share a real ten-minute entry without replacing work", %{signer: signer} do
    conn = admit(signer)
    [job] = jobs()
    for _ <- 1..10, do: assert(:ok == Inbound.maybe_enqueue(conn))
    assert [same] = jobs()
    assert same.args["generation"] == job.args["generation"]
    assert Cachex.get(@cache, @peer) == {:ok, :admitted}
    assert {:ok, ttl} = Cachex.ttl(@cache, @peer)
    assert ttl > 0 and ttl <= 600_000
  end

  test "the authenticated block digest reaches durable peer admission", %{signer: signer} do
    digest = String.duplicate("a", 64)
    {:ok, header} = Protocol.format_header(@url, digest)
    conn = signer |> request(:legacy, header: header) |> authenticate()

    with_mock Worker, [:passthrough],
      enqueue_peer: fn @peer, @url, received_digest ->
        send(self(), {:block_sync_digest, received_digest})
        {:ok, %Oban.Job{id: 1}}
      end do
      assert :ok = Inbound.maybe_enqueue(conn)
      assert_received {:block_sync_digest, ^digest}
    end
  end

  test "queue failures are negative-cached without exposing payloads", %{signer: signer} do
    conn = signer |> request() |> authenticate()
    counter = start_supervised!({Agent, fn -> 0 end})

    log =
      capture_log(fn ->
        with_mock Worker, [:passthrough],
          enqueue_peer: fn @peer, @url, _digest ->
            Agent.update(counter, &(&1 + 1))
            {:error, %Ecto.Changeset{changes: %{args: "private diagnostic secret"}}}
          end do
          assert :ok = Inbound.maybe_enqueue(conn)
          assert :ok = Inbound.maybe_enqueue(conn)
        end
      end)

    assert Agent.get(counter, & &1) == 1
    assert log =~ "hint could not be queued"
    refute log =~ "private diagnostic secret"
    assert Cachex.get(@cache, @peer) == {:ok, :unavailable}
    assert {:ok, ttl} = Cachex.ttl(@cache, @peer)
    assert ttl > 0 and ttl <= 60_000
    assert jobs() == []
  end

  test "enqueue exceptions cannot escape optional intake", %{signer: signer} do
    conn = signer |> request() |> authenticate()

    with_mock Worker, [:passthrough],
      enqueue_peer: fn _, _, _ -> raise "private queue failure" end do
      log = capture_log(fn -> assert :ok = Inbound.maybe_enqueue(conn) end)
      assert log =~ "hint could not be queued"
      refute log =~ "private queue failure"
      assert Cachex.get(@cache, @peer) == {:ok, :unavailable}
    end
  end

  test "an unavailable admission cache cannot start unthrottled SQL work", %{signer: signer} do
    conn = signer |> request() |> authenticate()

    with_mock Cachex, [:passthrough],
      get: fn
        @cache, _ -> {:error, :no_cache}
        cache, key -> :meck.passthrough([cache, key])
      end do
      assert :ok = Inbound.maybe_enqueue(conn)
      assert jobs() == []
    end
  end

  test "a full admission cache does not grow past one thousand peers", %{signer: signer} do
    conn = signer |> request() |> authenticate()
    for number <- 1..1_000, do: Cachex.put(@cache, {:fixture, number}, :admitted)
    assert :ok = Inbound.maybe_enqueue(conn)
    assert Cachex.size(@cache) == {:ok, 1_000}
    assert jobs() == []
  end

  test "a busy cold-admission lock does not block the inbox", %{signer: signer} do
    conn = signer |> request() |> authenticate()
    parent = self()

    task =
      Task.async(fn ->
        lock = {{Inbound, :admission}, self()}
        true = :global.set_lock(lock, [node()], 0)
        send(parent, :admission_locked)

        receive do
          :release -> :global.del_lock(lock, [node()])
        end
      end)

    try do
      assert_receive :admission_locked
      assert :ok = Inbound.maybe_enqueue(conn)
      assert jobs() == []
    after
      send(task.pid, :release)
      Task.await(task)
    end
  end

  test "missing hints do not perform identity lookups", %{signer: signer} do
    conn = signer |> request() |> authenticate() |> delete_req_header("block-synchronization")

    with_mock Requester, [:passthrough],
      from_verified: fn _ -> flunk("missing hint looked up identity") end do
      assert :ok = Inbound.maybe_enqueue(conn)
    end
  end

  test "shared inbox queues primary work before admitting repair", %{signer: signer} do
    conn = signer |> request() |> authenticate() |> assign(:user, signer.user)

    with_mock Federator, [:passthrough],
      incoming_ap_doc: fn _ ->
        assert jobs() == []
        {:ok, %Job{id: 73}}
      end do
      response = ActivityPubController.inbox(conn, activity(signer))
      assert json_response(response, 200) == "ok"
      assert [_] = jobs()
    end
  end

  test "a rejected primary handoff cannot initiate repair", %{signer: signer} do
    conn = signer |> request() |> authenticate() |> assign(:user, signer.user)

    with_mock Federator, [:passthrough],
      incoming_ap_doc: fn _ -> {:error, :queue_unavailable} end do
      response = ActivityPubController.inbox(conn, activity(signer))
      assert response.status == 503
      assert jobs() == []
      assert Cachex.get(@cache, @peer) == {:ok, nil}
    end
  end

  test "optional repair failure leaves an accepted primary response intact", %{signer: signer} do
    conn = signer |> request() |> authenticate() |> assign(:user, signer.user)

    with_mocks [
      {Federator, [:passthrough], [incoming_ap_doc: fn _ -> {:ok, %Job{id: 74}} end]},
      {Worker, [:passthrough], [enqueue_peer: fn _, _, _ -> raise "optional failure" end]}
    ] do
      response = ActivityPubController.inbox(conn, activity(signer))
      assert json_response(response, 200) == "ok"
    end
  end

  test "actual router verifies a signed primary delivery before repair", %{signer: signer} do
    conn = request(signer, :rsa)

    with_mock Federator, [:passthrough], incoming_ap_doc: fn _ -> {:ok, %Job{id: 75}} end do
      response = Endpoint.call(conn, Endpoint.init([]))
      assert json_response(response, 200) == "ok"
      assert [_] = jobs()
    end
  end

  test "an independent SQL peer lock cannot delay or reject a durable inbox ACK", %{
    signer: signer
  } do
    conn = signer |> request() |> authenticate() |> assign(:user, signer.user)

    options =
      Repo.config()
      |> Keyword.take([
        :hostname,
        :port,
        :database,
        :username,
        :password,
        :socket_dir,
        :ssl,
        :ssl_opts,
        :parameters
      ])

    {:ok, peer} = Postgrex.start_link(options)

    try do
      Postgrex.query!(peer, "BEGIN", [])

      assert %{rows: [[true]]} =
               Postgrex.query!(
                 peer,
                 "SELECT pg_try_advisory_xact_lock(hashtext($1), hashtext($2))",
                 ["pleroma:block-sync:peer", @peer]
               )

      with_mock Federator, [:passthrough], incoming_ap_doc: fn _ -> {:ok, %Job{id: 76}} end do
        response = ActivityPubController.inbox(conn, activity(signer))
        assert json_response(response, 200) == "ok"
        assert jobs() == []
        assert Cachex.get(@cache, @peer) == {:ok, :unavailable}
      end
    after
      Postgrex.query!(peer, "ROLLBACK", [])
      GenServer.stop(peer)
    end
  end
end

# end of inbound_test.exs
