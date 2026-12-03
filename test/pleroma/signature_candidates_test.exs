# Unfathomably BE - signature_candidates_test.exs
# Purpose: authenticate independent RFC 9421 labels without borrowing identity.
# Responsibilities: real cryptography, inbox identity mapping and header coverage.
# Does not contact live peers or replace stock-platform federation qualification.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.SignatureCandidatesTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.NativeSignatureFixture, as: Fixture
  alias Pleroma.Signature
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.Plugs.HTTPSignaturePlug
  alias Pleroma.Web.Plugs.MappedSignatureToIdentityPlug

  import Mox
  import Plug.Conn
  import Phoenix.Controller, only: [put_format: 2]

  setup do
    clear_config([:instance, :federating], true)
    set_mox_global()
    {:ok, fixture: Fixture.start()}
  end

  test "a valid second RSA signature authenticates independently", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    request = combine(corrupt(Fixture.request(f, f.rsa)), Fixture.request(f, f.rsa))
    assert {:ok, actor, verified} = Signature.validate_signature_identity_with_request(request)
    assert actor == f.actor_id
    assert [input] = get_req_header(verified, "signature-input")
    assert String.starts_with?(input, "sig2=")
    assert {:ok, ^actor} = Signature.validate_signature_identity(request)
    assert Fixture.requests(f) == []
  end

  test "a valid second Ed25519 signature authenticates independently", %{fixture: f} do
    Fixture.persist_actor(f, f.ed25519)
    request = combine(corrupt(Fixture.request(f, f.ed25519)), Fixture.request(f, f.ed25519))
    assert {:ok, actor} = Signature.validate_signature_identity(request)
    assert actor == f.actor_id
    assert Fixture.requests(f) == []
  end

  test "arbitrary labels retain wire order when sig1 is absent", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)

    request =
      combine(corrupt(Fixture.request(f, f.rsa)), Fixture.request(f, f.rsa), "alpha", "beta")

    assert {:ok, actor, verified} = Signature.validate_signature_identity_with_request(request)
    assert actor == f.actor_id
    assert [input] = get_req_header(verified, "signature-input")
    assert String.starts_with?(input, "beta=")
  end

  test "a valid preferred signature remains selected", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    request = combine(Fixture.request(f, f.rsa), Fixture.request(f, f.rsa), "sig2", "sig1")
    assert {:ok, _actor, verified} = Signature.validate_signature_identity_with_request(request)
    assert [input] = get_req_header(verified, "signature-input")
    assert String.starts_with?(input, "sig1=")
  end

  test "two invalid signatures cannot authenticate", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    request = combine(corrupt(Fixture.request(f, f.rsa)), corrupt(Fixture.request(f, f.rsa)))
    assert {:error, :invalid_signature} = Signature.validate_signature_identity(request)
    assert Fixture.requests(f) == []
  end

  test "a later signature cannot bypass verified body digest failure", %{fixture: f} do
    request = combine(Fixture.request(f, f.rsa), Fixture.request(f, f.rsa))
    request = assign(request, :content_digest_valid, false)
    assert {:error, :invalid_content_digest} = Signature.validate_signature_identity(request)
    assert Fixture.requests(f) == []
  end

  test "an expired first member does not invalidate a current second one", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    old = Fixture.request(f, f.rsa, created: System.system_time(:second) - 7_200)

    assert {:ok, actor} =
             Signature.validate_signature_identity(combine(old, Fixture.request(f, f.rsa)))

    assert actor == f.actor_id
    assert Fixture.requests(f) == []
  end

  test "inbox identity mapping uses the second verified actor, not the first key", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    host = "bob." <> f.host
    actor_id = "https://#{host}/users/bob"
    other = %{f | host: host, actor_id: actor_id, key_id: actor_id <> "#main-key"}
    user = Fixture.persist_actor(other, f.ed25519)

    conn =
      combine(corrupt(Fixture.request(f, f.rsa)), Fixture.request(other, f.ed25519))
      |> assign(:actor_id, f.actor_id)
      |> assign(:signature_verification_actor, {other.key_id, f.actor_id})
      |> put_format("activity+json")
      |> HTTPSignaturePlug.call(%{})
      |> MappedSignatureToIdentityPlug.call(%{})

    assert conn.assigns.valid_signature
    assert conn.assigns.actor_id == actor_id
    assert conn.assigns.user.id == user.id
    assert MessageSignatures.key_id(conn) == {:ok, other.key_id}
    assert Fixture.requests(f) == []
  end

  test "an invalid first member cannot lend synchronization coverage", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    request = combine(corrupt(sync_request(f, true)), sync_request(f, false))
    verified = authenticate(request)
    assert {:ok, components} = MessageSignatures.selected_components(verified)
    refute "collection-synchronization" in components
  end

  test "a valid later member retains its own synchronization coverage", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    verified = authenticate(combine(corrupt(sync_request(f, false)), sync_request(f, true)))
    assert {:ok, components} = MessageSignatures.selected_components(verified)
    assert "collection-synchronization" in components
  end

  test "a valid unselected member still cannot lend synchronization coverage", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    verified = authenticate(combine(sync_request(f, false), sync_request(f, true)))
    assert {:ok, components} = MessageSignatures.selected_components(verified)
    refute "collection-synchronization" in components
  end

  test "duplicate dictionary labels fail before key discovery", %{fixture: f} do
    request = combine(Fixture.request(f, f.rsa), Fixture.request(f, f.rsa), "sig1", "sig1")
    assert {:error, :malformed_signature} = Signature.validate_signature_identity(request)
    assert Fixture.requests(f) == []
  end

  test "unmatched members still consume the eight-label budget", %{fixture: f} do
    request = Fixture.request(f, f.rsa) |> Fixture.dictionary(Enum.map(1..9, &"sig#{&1}"))
    assert {:error, :malformed_signature} = Signature.validate_signature_identity(request)
    assert Fixture.requests(f) == []
  end

  test "quoted commas and parentheses do not split dictionary members", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    first = Fixture.request(f, f.rsa)
    [input] = get_req_header(first, "signature-input")
    first = put_req_header(first, "signature-input", input <> ~s|;nonce="comma, (text)"|)

    assert {:ok, actor} =
             Signature.validate_signature_identity(combine(first, Fixture.request(f, f.rsa)))

    assert actor == f.actor_id
  end

  test "oversized fields are rejected before discovery", %{fixture: f} do
    request = Fixture.request(f, f.rsa)
    [input] = get_req_header(request, "signature-input")
    request = put_req_header(request, "signature-input", input <> String.duplicate("x", 16_384))
    assert {:error, :malformed_signature} = Signature.validate_signature_identity(request)
    assert Fixture.requests(f) == []
  end

  test "malformed dictionaries return an ordinary error", %{fixture: f} do
    for value <- [<<255>>, "sig1=(", "sig1=", ",", "sig1=foo, sig1=bar"] do
      request = Fixture.request(f, f.rsa) |> put_req_header("signature-input", value)
      assert {:error, _} = Signature.validate_signature_identity(request)
    end

    assert Fixture.requests(f) == []
  end

  test "legacy requests retain the existing identity and wire headers", %{fixture: f} do
    Fixture.persist_actor(f, f.rsa)
    request = Fixture.legacy_request(f, f.rsa)
    assert {:ok, actor, verified} = Signature.validate_signature_identity_with_request(request)
    assert actor == f.actor_id
    assert verified.req_headers == request.req_headers
  end

  defp authenticate(request) do
    conn = request |> put_format("activity+json") |> HTTPSignaturePlug.call(%{})
    assert conn.assigns.valid_signature
    conn
  end

  defp corrupt(conn), do: put_req_header(conn, "signature", "sig1=:AAAAAA==:")

  defp combine(first, second, first_label \\ "sig1", second_label \\ "sig2") do
    [first_input] = get_req_header(first, "signature-input")
    [first_signature] = get_req_header(first, "signature")
    [second_input] = get_req_header(second, "signature-input")
    [second_signature] = get_req_header(second, "signature")

    second
    |> put_req_header(
      "signature-input",
      String.replace_prefix(first_input, "sig1=", first_label <> "=") <>
        ", " <>
        String.replace_prefix(second_input, "sig1=", second_label <> "=")
    )
    |> put_req_header(
      "signature",
      String.replace_prefix(first_signature, "sig1=", first_label <> "=") <>
        ", " <>
        String.replace_prefix(second_signature, "sig1=", second_label <> "=")
    )
  end

  defp sync_request(f, covered) do
    conn = Fixture.request(f, f.rsa)

    header =
      ~s(collectionId="#{f.actor_id}/followers", url="#{f.actor_id}/sync", digest="#{String.duplicate("0", 64)}")

    headers = [{"content-digest", hd(get_req_header(conn, "content-digest"))}]
    headers = if covered, do: headers ++ [{"collection-synchronization", header}], else: headers
    scheme = Endpoint.url() |> URI.parse() |> Map.fetch!(:scheme)

    {:ok, signed} =
      MessageSignatures.sign(
        f.rsa.private,
        f.key_id,
        "POST",
        scheme <> "://www.example.com/signature-policy",
        headers
      )

    Enum.reduce(signed, put_req_header(conn, "collection-synchronization", header), fn {name,
                                                                                        value},
                                                                                       request ->
      put_req_header(request, String.downcase(name), value)
    end)
  end
end

# end of signature_candidates_test.exs
