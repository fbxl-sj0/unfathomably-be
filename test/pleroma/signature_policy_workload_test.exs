# Unfathomably BE - signature_policy_workload_test.exs
# Qualifies bounded signature discovery, key-family rotation and real key proof.
# Responsibilities: real wire signatures, SQL actors, cache claims and fetch counts.
# Does not replace portable actor proofs, stock peers or multi-node qualification.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.SignaturePolicyWorkloadTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.NativeSignatureFixture, as: Fixture
  alias Pleroma.Signature
  alias Pleroma.User
  alias Pleroma.Web.Plugs.HTTPSignaturePlug
  alias Pleroma.Web.Plugs.MappedSignatureToIdentityPlug

  import Mox
  import Plug.Conn
  import Phoenix.Controller, only: [put_format: 2]

  setup do
    # Ordinary tests disable federation. These recovery controls need its guard
    # enabled while every outbound response remains inside the counted fixture.
    clear_config([:instance, :federating], true)
    set_mox_global()
    fixture = Fixture.start()
    {:ok, fixture: fixture}
  end

  test "RSA requests verify with an explicit matching algorithm", %{fixture: f} do
    conn = Fixture.request(f, f.rsa)
    assert MessageSignatures.validate_result(conn, f.rsa.public) == :ok
  end

  test "Ed25519 requests verify with an explicit matching algorithm", %{fixture: f} do
    conn = Fixture.request(f, f.ed25519)
    assert MessageSignatures.validate_result(conn, f.ed25519.public) == :ok
  end

  test "omitted algorithms retain key-directed verification", %{fixture: f} do
    for material <- [f.rsa, f.ed25519] do
      conn = Fixture.request(f, material, algorithm: nil)
      assert MessageSignatures.validate_result(conn, material.public) == :ok
    end
  end

  test "the legacy RSA algorithm label remains compatible", %{fixture: f} do
    conn = Fixture.request(f, f.rsa, algorithm: "rsa-sha256")
    assert MessageSignatures.validate_result(conn, f.rsa.public) == :ok
  end

  test "a genuinely signed RSA request cannot claim Ed25519", %{fixture: f} do
    conn = Fixture.request(f, f.rsa, algorithm: "ed25519")

    assert {:error, :algorithm_key_mismatch} =
             MessageSignatures.validate_result(conn, f.rsa.public)
  end

  test "a genuinely signed Ed25519 request cannot claim RSA", %{fixture: f} do
    conn = Fixture.request(f, f.ed25519, algorithm: "rsa-v1_5-sha256")

    assert {:error, :algorithm_key_mismatch} =
             MessageSignatures.validate_result(conn, f.ed25519.public)
  end

  test "parsed components do not authenticate corrupt signature bytes", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)

    conn =
      Fixture.request(f, f.rsa)
      |> put_req_header("signature", "sig1=:#{Base.encode64(:binary.copy(<<0>>, 256))}:")

    assert {:ok, ["@method", "@target-uri", "content-digest"]} =
             MessageSignatures.selected_components(conn)

    assert {:error, :invalid_signature} = Signature.validate_signature_identity(conn)
    assert Fixture.requests(f) == []
  end

  test "expired modern requests are rejected before actor discovery", %{fixture: f} do
    conn = Fixture.request(f, f.rsa, created: System.system_time(:second) - 7_200)
    assert {:error, :expired} = Signature.validate_signature_identity(conn)
    assert Fixture.requests(f) == []
  end

  test "future modern requests are rejected before actor discovery", %{fixture: f} do
    conn = Fixture.request(f, f.rsa, created: System.system_time(:second) + 7_200)
    assert {:error, :created_in_future} = Signature.validate_signature_identity(conn)
    assert Fixture.requests(f) == []
  end

  test "bad verified body digests do not trigger discovery", %{fixture: f} do
    conn = Fixture.request(f, f.rsa, digest_valid: false)
    assert {:error, :invalid_content_digest} = Signature.validate_signature_identity(conn)
    assert Fixture.requests(f) == []
  end

  test "userinfo in authority is rejected before discovery", %{fixture: f} do
    conn = Fixture.request(f, f.rsa, authority: "alice@www.example.com")
    assert {:error, :invalid_target_uri} = Signature.validate_signature_identity(conn)
    assert Fixture.requests(f) == []
  end

  test "URL delimiters in authority are rejected before discovery", %{fixture: f} do
    for authority <- [
          "www.example.com?query",
          "www.example.com#fragment",
          "www.example.com\\path"
        ] do
      conn = Fixture.request(f, f.rsa, authority: authority)
      assert {:error, :invalid_target_uri} = Signature.validate_signature_identity(conn)
    end

    assert Fixture.requests(f) == []
  end

  test "the supported eight-member dictionary retains its selected identity", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    conn = Fixture.request(f, f.rsa) |> Fixture.dictionary(Enum.map(1..8, &"sig#{&1}"))
    assert {:ok, actor} = Signature.validate_signature_identity(conn)
    assert actor == f.actor_id
    assert Fixture.requests(f) == []
  end

  test "a ninth member cannot lend a late selected signature any trust", %{fixture: f} do
    conn =
      Fixture.request(f, f.rsa) |> Fixture.dictionary(Enum.map(2..9, &"sig#{&1}") ++ ["sig1"])

    assert {:error, :malformed_signature} = Signature.validate_signature_identity(conn)
    assert Fixture.requests(f) == []
  end

  test "invalid member key IDs still consume the dictionary budget", %{fixture: f} do
    conn = Fixture.request(f, f.rsa) |> Fixture.dictionary(Enum.map(1..9, &"sig#{&1}"))
    [input] = get_req_header(conn, "signature-input")

    conn =
      put_req_header(
        conn,
        "signature-input",
        String.replace(input, f.key_id, "not a URL", global: false)
      )

    assert {:error, :malformed_signature} = Signature.validate_signature_identity(conn)
    assert Fixture.requests(f) == []
  end

  test "oversized signature inputs are refused before discovery", %{fixture: f} do
    conn = Fixture.request(f, f.rsa)
    [input] = get_req_header(conn, "signature-input")

    conn =
      put_req_header(
        conn,
        "signature-input",
        input <> ";nonce=\"#{String.duplicate("x", 16_384)}\""
      )

    assert {:error, :malformed_signature} = Signature.validate_signature_identity(conn)
    assert Fixture.requests(f) == []
  end

  test "oversized signature bytes are refused before discovery", %{fixture: f} do
    conn =
      Fixture.request(f, f.rsa)
      |> put_req_header("signature", "sig1=:#{Base.encode64(:binary.copy(<<0>>, 16_384))}:")

    assert {:error, :malformed_signature} = Signature.validate_signature_identity(conn)
    assert Fixture.requests(f) == []
  end

  test "malformed UTF-8 signature input returns a client error", %{fixture: f} do
    conn = Fixture.request(f, f.rsa) |> put_req_header("signature-input", <<255>>)
    assert {:error, :malformed_signature} = Signature.validate_signature_identity(conn)
    assert Fixture.requests(f) == []
  end

  test "excess component lists are refused before discovery", %{fixture: f} do
    conn = Fixture.request(f, f.rsa)
    [input] = get_req_header(conn, "signature-input")
    components = Enum.map_join(1..33, " ", &"\"x-#{&1}\"")

    conn =
      put_req_header(
        conn,
        "signature-input",
        String.replace(input, ~r/\([^)]*\)/, "(#{components})")
      )

    assert {:error, :malformed_signature} = Signature.validate_signature_identity(conn)
    assert Fixture.requests(f) == []
  end

  test "excess signature parameters are refused before discovery", %{fixture: f} do
    conn = Fixture.request(f, f.rsa)
    [input] = get_req_header(conn, "signature-input")
    input = input <> Enum.map_join(1..17, "", &";extension#{&1}=\"value\"")

    assert {:error, :malformed_signature} =
             Signature.validate_signature_identity(put_req_header(conn, "signature-input", input))

    assert Fixture.requests(f) == []
  end

  test "modern signature identity ignores caller-supplied actor candidates", %{fixture: f} do
    user = Fixture.persist_actor(f, f.rsa)

    conn =
      Fixture.request(f, f.rsa)
      |> assign(:actor_id, "https://other.example/users/bob")
      |> assign(:signature_verification_actor, {f.key_id, "https://other.example/users/bob"})
      |> put_format("activity+json")
      |> HTTPSignaturePlug.call(%{})
      |> MappedSignatureToIdentityPlug.call(%{})

    assert conn.assigns.valid_signature
    assert conn.assigns.actor_id == f.actor_id
    assert conn.assigns.user.id == user.id
  end

  test "legacy RSA requests retain actual cryptographic verification", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    assert {:ok, actor} = Signature.validate_signature_identity(Fixture.legacy_request(f, f.rsa))
    assert actor == f.actor_id
    assert Fixture.requests(f) == []
  end

  test "legacy Ed25519 requests retain actual cryptographic verification", %{fixture: f} do
    Fixture.persist_actor(f, f.ed25519)

    assert {:ok, actor} =
             Signature.validate_signature_identity(Fixture.legacy_request(f, f.ed25519))

    assert actor == f.actor_id
    assert Fixture.requests(f) == []
  end

  test "fresh cached RSA keys recover a genuine Ed25519 rotation", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    Fixture.serve_actor(f, f.ed25519)
    assert {:ok, actor} = Signature.validate_signature_identity(Fixture.request(f, f.ed25519))
    assert actor == f.actor_id
    assert Fixture.actor_fetches(f) == 1
    assert {:ed25519, _} = User.public_key(User.get_by_ap_id(f.actor_id)) |> elem(1)
  end

  test "fresh cached Ed25519 keys recover a genuine RSA rotation", %{fixture: f} do
    Fixture.persist_actor(f, f.ed25519)
    Fixture.serve_actor(f, f.rsa)
    assert {:ok, actor} = Signature.validate_signature_identity(Fixture.request(f, f.rsa))
    assert actor == f.actor_id
    assert Fixture.actor_fetches(f) == 1
  end

  test "a recovered actor verifies repeated requests without another fetch", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    Fixture.serve_actor(f, f.ed25519)
    conn = Fixture.request(f, f.ed25519)
    assert {:ok, actor} = Signature.validate_signature_identity(conn)
    assert {:ok, ^actor} = Signature.validate_signature_identity(conn)
    assert Fixture.actor_fetches(f) == 1
  end

  test "a failed family refresh cannot be amplified by repeated requests", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    Fixture.fail_actor(f, 503)
    conn = Fixture.request(f, f.ed25519)
    assert {:error, _} = Signature.validate_signature_identity(conn)
    attempts = Fixture.actor_fetches(f)
    assert attempts > 0
    for _ <- 1..4, do: assert({:error, _} = Signature.validate_signature_identity(conn))
    assert Fixture.actor_fetches(f) == attempts
  end

  test "family refresh claims have a real bounded cache lifetime", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    Fixture.fail_actor(f, 404)
    assert {:error, _} = Signature.validate_signature_identity(Fixture.request(f, f.ed25519))
    assert {:ok, expiry} = Cachex.ttl(Fixture.claim_cache(), Fixture.claim_key(f))
    assert is_integer(expiry) and expiry > 0 and expiry <= 300_000
  end

  test "retiring an owned claim permits a later recovery attempt", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    Fixture.fail_actor(f, 404)
    conn = Fixture.request(f, f.ed25519)
    assert {:error, _} = Signature.validate_signature_identity(conn)
    assert {:ok, true} = Cachex.expire(Fixture.claim_cache(), Fixture.claim_key(f), 0)
    Fixture.serve_actor(f, f.ed25519)
    assert {:ok, actor} = Signature.validate_signature_identity(conn)
    assert actor == f.actor_id
    assert Fixture.actor_fetches(f) == 2
  end

  test "cache errors do not grant an unbounded family refresh", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    stub(Pleroma.CachexMock, :fetch, fn _cache, _key, _fallback -> {:error, :unavailable} end)

    assert {:error, :invalid_signature} =
             Signature.validate_signature_identity(Fixture.request(f, f.ed25519))

    assert Fixture.requests(f) == []
  end

  test "valid historical keys do not force a family refresh", %{fixture: f} do
    Fixture.persist_actor(f, f.ed25519, history: [f.rsa.pem])
    assert {:ok, actor} = Signature.validate_signature_identity(Fixture.request(f, f.rsa))
    assert actor == f.actor_id
    assert Fixture.requests(f) == []
  end

  test "keys beyond the native verification budget cannot lend trust", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa, pem: String.duplicate(f.rsa.pem, 16) <> f.ed25519.pem)
    assert {:error, _} = Signature.validate_signature_identity(Fixture.request(f, f.ed25519))
    assert Fixture.actor_fetches(f) <= 1
  end

  test "Courier waiters cannot share one family's refresh permission", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    Fixture.serve_actor(f, f.ed25519)
    parent = self()
    cache = Fixture.claim_cache()
    key = Fixture.claim_key(f)

    stub(Pleroma.CachexMock, :fetch, fn
      ^cache, ^key, fallback ->
        Fixture.own_key(f, cache, key)
        send(parent, {:claim_entered, self()})

        Cachex.fetch(cache, key, fn ->
          send(parent, {:courier_claim, self()})

          receive do
            :release_claim -> fallback.()
          after
            10_000 -> raise "Signature claim barrier timed out"
          end
        end)

      other_cache, other_key, fallback ->
        Pleroma.CachexProxy.fetch(other_cache, other_key, fallback)
    end)

    conn = Fixture.request(f, f.ed25519)

    tasks =
      Enum.map(1..8, fn _ -> Task.async(fn -> Signature.validate_signature_identity(conn) end) end)

    on_exit(fn ->
      Enum.each(tasks, fn task ->
        if Process.alive?(task.pid), do: Process.exit(task.pid, :kill)
      end)
    end)

    for _ <- tasks, do: assert_receive({:claim_entered, _}, 10_000)
    assert_receive {:courier_claim, courier}, 10_000
    send(courier, :release_claim)
    results = Enum.map(tasks, &Task.await(&1, 30_000))
    assert Enum.any?(results, &match?({:ok, _}, &1))
    assert Fixture.actor_fetches(f) == 1
    assert {:ok, actor} = Signature.validate_signature_identity(conn)
    assert actor == f.actor_id
  end
end

# end of signature_policy_workload_test.exs
