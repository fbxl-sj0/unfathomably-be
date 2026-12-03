# Unfathomably BE - signature_identity_binding_test.exs
# Verifies that request authentication keeps the owner of the signing key.
# Owns discovery-race regressions, not live requests or portable proof support.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.SignatureIdentityBindingTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Keys
  alias Pleroma.Signature
  alias Pleroma.StubbedHTTPSignaturesMock, as: HTTPSignaturesMock
  alias Pleroma.Web.Plugs.HTTPSignaturePlug
  alias Pleroma.Web.Plugs.MappedSignatureToIdentityPlug
  alias Pleroma.Web.WebFinger

  import Mox
  import Mock
  import Pleroma.Factory
  import Plug.Conn
  import Phoenix.Controller, only: [put_format: 2]

  defp signing_user do
    template = build(:user)
    {:ok, _private_key, public_key} = Keys.keys_from_pem(template.keys)

    public_key_pem =
      [:public_key.pem_entry_encode(:SubjectPublicKeyInfo, public_key)]
      |> :public_key.pem_encode()
      |> IO.iodata_to_binary()

    insert(:user, keys: template.keys, public_key: public_key_pem)
  end

  defp signed_request(signer, key_id) do
    request = build_conn(:get, "/identity-binding")

    headers = %{
      "host" => request.host,
      "date" => Signature.signed_date(),
      "(request-target)" => "get /identity-binding"
    }

    signature =
      signer
      |> Signature.sign(headers)
      |> String.replace(signer.ap_id <> "#main-key", key_id)

    # Plug protects Host from request mutation. Model the server-parsed header
    # directly so this fixture exercises real HTTP signature verification.
    request = %{request | req_headers: [{"host", headers["host"]} | request.req_headers]}

    request
    |> put_req_header("date", headers["date"])
    |> put_req_header("signature", signature)
    |> put_format("activity+json")
  end

  test "a changing WebFinger answer cannot change the authenticated signing identity" do
    signer = signing_user()
    other = insert(:user)
    key_id = "acct:alice@custom.example"
    calls = :atomics.new(1, [])

    expect(HTTPSignaturesMock, :validate_conn, fn conn -> HTTPSignatures.validate_conn(conn) end)

    with_mock WebFinger,
      finger: fn ^key_id ->
        actor_id = if :atomics.add_get(calls, 1, 1) == 1, do: signer.ap_id, else: other.ap_id
        {:ok, %{"ap_id" => actor_id}}
      end do
      conn =
        signer
        |> signed_request(key_id)
        |> HTTPSignaturePlug.call(%{})
        |> MappedSignatureToIdentityPlug.call(%{})

      assert conn.assigns.valid_signature
      assert conn.assigns.user.id == signer.id
      assert conn.assigns.actor_id == signer.ap_id
      assert :atomics.get(calls, 1) == 1
    end
  end

  test "BookWyrm key IDs bind to the declared actor when they add one owner slash" do
    signer = signing_user()
    key_id = signer.ap_id <> "/#main-key"

    signer =
      Pleroma.Repo.update!(
        Ecto.Changeset.change(signer,
          actor_extensions: %{
            "publicKey" => %{
              "id" => key_id,
              "owner" => signer.ap_id,
              "publicKeyPem" => signer.public_key
            }
          }
        )
      )

    request =
      signer
      |> signed_request(key_id)
      |> Map.put(:params, %{"actor" => signer.ap_id})

    expect(HTTPSignaturesMock, :validate_conn, fn conn -> HTTPSignatures.validate_conn(conn) end)

    conn =
      request
      |> HTTPSignaturePlug.call(%{})
      |> MappedSignatureToIdentityPlug.call(%{})

    assert conn.assigns.valid_signature
    assert conn.assigns.actor_id == signer.ap_id
    assert conn.assigns.user.id == signer.id
  end

  test "caller-supplied actor assigns cannot replace the signing key owner" do
    signer = signing_user()
    other = insert(:user)
    key_id = "acct:alice@custom.example"
    request = signed_request(signer, key_id)

    expect(HTTPSignaturesMock, :validate_conn, fn conn -> HTTPSignatures.validate_conn(conn) end)

    with_mock WebFinger, finger: fn ^key_id -> {:ok, %{"ap_id" => signer.ap_id}} end do
      conn =
        request
        |> assign(:actor_id, other.ap_id)
        |> assign(:signature_verification_actor, {key_id, other.ap_id})
        |> HTTPSignaturePlug.call(%{})
        |> MappedSignatureToIdentityPlug.call(%{})

      assert conn.assigns.valid_signature
      assert conn.assigns.user.id == signer.id
      assert conn.assigns.actor_id == signer.ap_id
    end
  end

  test "expired requests do not resolve acct keys before rejection" do
    signer = signing_user()
    key_id = "acct:alice@custom.example"
    request = signed_request(signer, key_id)

    with_mock WebFinger, finger: fn _key -> raise "expired key discovery" end do
      conn =
        request
        |> put_req_header("date", "Wed, 01 Jan 2020 00:00:00 GMT")
        |> HTTPSignaturePlug.call(%{})

      refute conn.assigns.valid_signature
      refute called(WebFinger.finger(:_))
    end
  end
end

# end of signature_identity_binding_test.exs
