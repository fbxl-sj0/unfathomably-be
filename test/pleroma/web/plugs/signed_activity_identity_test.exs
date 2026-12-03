# Unfathomably BE: signed_activity_identity_test.exs
# Verify real signed POST bodies through digest parsing and signer-to-actor binding.
# Covers the authentication boundary, not downstream activity authorization or delivery.

defmodule Pleroma.Web.Plugs.SignedActivityIdentityTest do
  use Pleroma.Web.ConnCase, async: true

  import Mox
  import Pleroma.Factory

  alias Pleroma.Keys
  alias Pleroma.Signature
  alias Pleroma.StubbedHTTPSignaturesMock
  alias Pleroma.Web.Plugs.DigestPlug
  alias Pleroma.Web.Plugs.HTTPSignaturePlug
  alias Pleroma.Web.Plugs.MappedSignatureToIdentityPlug

  setup :verify_on_exit!

  setup do
    template = build(:user)
    {:ok, _, public_key} = Keys.keys_from_pem(template.keys)

    public_pem =
      [:public_key.pem_entry_encode(:SubjectPublicKeyInfo, public_key)]
      |> :public_key.pem_encode()
      |> IO.iodata_to_binary()

    signer = insert(:user, keys: template.keys, public_key: public_pem)
    other = insert(:user)
    %{signer: signer, other: other}
  end

  for type <- ~w(Create Update Delete Follow Undo) do
    test "#{type} accepts an actual signature from its payload actor", %{signer: signer} do
      conn = signer |> signed_activity(activity(unquote(type), signer.ap_id)) |> authenticate()

      assert conn.assigns.valid_signature
      assert conn.assigns.actor_id == signer.ap_id
      assert conn.assigns.user.id == signer.id
      refute conn.halted
    end

    test "#{type} cannot borrow another actor's valid signature", %{
      signer: signer,
      other: other
    } do
      conn = signer |> signed_activity(activity(unquote(type), other.ap_id)) |> authenticate()

      refute conn.assigns.valid_signature
      refute Map.has_key?(conn.assigns, :user)
      assert conn.assigns.actor_id == signer.ap_id
    end
  end

  test "a body changed after signing fails even when its wire Digest is unchanged", %{
    signer: signer,
    other: other
  } do
    original = Jason.encode!(activity("Create", signer.ap_id))
    changed = Jason.encode!(activity("Create", other.ap_id))

    conn = signer |> signed_body(original, changed) |> authenticate()

    refute conn.assigns.valid_signature
    refute Map.has_key?(conn.assigns, :user)
  end

  test "an embedded actor ID is bound to the verified key owner", %{signer: signer} do
    payload = activity("Create", %{"id" => signer.ap_id, "type" => "Person"})
    conn = signer |> signed_activity(payload) |> authenticate()

    assert conn.assigns.valid_signature
    assert conn.assigns.user.id == signer.id
  end

  test "a payload actor_id field cannot replace the authenticated signer", %{
    signer: signer,
    other: other
  } do
    payload = Map.put(activity("Create", other.ap_id), "actor_id", signer.ap_id)
    conn = signer |> signed_activity(payload) |> authenticate()

    refute conn.assigns.valid_signature
    refute Map.has_key?(conn.assigns, :user)
  end

  defp activity(type, actor) do
    %{
      "@context" => "https://www.w3.org/ns/activitystreams",
      "id" => "https://example.test/activities/#{type}",
      "type" => type,
      "actor" => actor,
      "object" => object(type, actor)
    }
  end

  defp object("Follow", _actor), do: "https://example.test/users/recipient"
  defp object("Delete", _actor), do: "https://example.test/objects/deleted"

  defp object("Undo", actor) do
    %{
      "id" => "https://example.test/activities/follow",
      "type" => "Follow",
      "actor" => actor,
      "object" => "https://example.test/users/recipient"
    }
  end

  defp object(_type, actor) do
    %{
      "id" => "https://example.test/objects/note",
      "type" => "Note",
      "attributedTo" => actor,
      "content" => "Signed content"
    }
  end

  defp signed_activity(signer, payload) do
    body = Jason.encode!(payload)
    signed_body(signer, body, body)
  end

  defp signed_body(signer, signed_body, received_body) do
    conn = build_conn(:post, "/inbox", received_body)
    date = Calendar.strftime(DateTime.utc_now(), "%a, %d %b %Y %H:%M:%S GMT")
    digest = "SHA-256=" <> Base.encode64(:crypto.hash(:sha256, signed_body))

    headers = %{
      "(request-target)" => "post /inbox",
      "host" => conn.host,
      "date" => date,
      "digest" => digest
    }

    conn
    |> put_req_header("content-type", "application/activity+json")
    |> put_req_header("date", date)
    |> put_req_header("digest", digest)
    |> put_req_header("signature", Signature.sign(signer, headers))
    |> Map.update!(:req_headers, &[{"host", conn.host} | &1])
  end

  defp authenticate(conn) do
    expect(StubbedHTTPSignaturesMock, :validate_conn, fn request ->
      HTTPSignatures.validate_conn(request)
    end)

    parser =
      Plug.Parsers.init(
        parsers: [:json],
        pass: ["*/*"],
        json_decoder: Jason,
        body_reader: {DigestPlug, :read_body, []}
      )

    conn
    |> Plug.Parsers.call(parser)
    |> Phoenix.Controller.put_format("activity+json")
    |> HTTPSignaturePlug.call([])
    |> MappedSignatureToIdentityPlug.call([])
  end
end

# end of signed_activity_identity_test.exs
