# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.MappedSignatureToIdentityPlugTest do
  use Pleroma.Web.ConnCase
  alias Pleroma.Keys
  alias Pleroma.Web.Plugs.MappedSignatureToIdentityPlug

  import Pleroma.Factory
  import Tesla.Mock
  import Plug.Conn

  setup do
    clear_config([:instance, :federating], true)
    mock(fn env -> apply(HttpRequestMock, :request, [env]) end)
    :ok
  end

  defp set_signature(conn, key_id) do
    conn
    |> put_req_header("signature", "keyId=\"#{key_id}\"")
    |> assign(:valid_signature, true)
  end

  test "it successfully maps a valid identity with a valid signature" do
    conn =
      build_conn(:get, "/doesntmattter")
      |> set_signature("http://mastodon.example.org/users/admin")
      |> MappedSignatureToIdentityPlug.call(%{})

    refute is_nil(conn.assigns.user)
  end

  test "it successfully maps a valid identity with a valid signature with payload" do
    conn =
      build_conn(:post, "/doesntmattter", %{"actor" => "http://mastodon.example.org/users/admin"})
      |> set_signature("http://mastodon.example.org/users/admin")
      |> MappedSignatureToIdentityPlug.call(%{})

    refute is_nil(conn.assigns.user)
  end

  test "it maps an identity when the payload spells the default HTTP port explicitly" do
    conn =
      build_conn(:post, "/doesntmattter", %{
        "actor" => "http://mastodon.example.org:80/users/admin"
      })
      |> set_signature("http://mastodon.example.org/users/admin")
      |> MappedSignatureToIdentityPlug.call(%{})

    refute is_nil(conn.assigns.user)
  end

  test "it maps a resource actor through a signed same-origin shared key" do
    actor_id = "https://vervis.example/decks/a9Gw9"
    key_id = "https://vervis.example/akey1"
    user = insert(:user, local: false, ap_id: actor_id)
    {public_key, _private_key} = :crypto.generate_key(:eddsa, :ed25519)

    mock(fn
      %{method: :get, url: ^key_id} ->
        %Tesla.Env{
          method: :get,
          status: 200,
          url: key_id,
          headers: [{"content-type", "application/ld+json"}],
          body:
            Jason.encode!(%{
              "@context" => "https://w3id.org/security/v2",
              "@id" => key_id,
              "isShared" => true,
              "owner" => "https://vervis.example",
              "publicKeyPem" => Keys.ed25519_public_key_to_pem(public_key)
            })
        }

      env ->
        apply(HttpRequestMock, :request, [env])
    end)

    conn =
      build_conn(:post, "/doesntmattter", %{"actor" => actor_id})
      |> put_req_header("activitypub-actor", actor_id)
      |> put_req_header(
        "signature",
        ~s|keyId="#{key_id}",headers="(request-target) host date digest activitypub-actor",signature="ignored"|
      )
      |> assign(:valid_signature, true)
      |> MappedSignatureToIdentityPlug.call(%{})

    assert conn.assigns.user.id == user.id
  end

  test "it considers a mapped identity to be invalid when it mismatches a payload" do
    conn =
      build_conn(:post, "/doesntmattter", %{"actor" => "http://mastodon.example.org/users/admin"})
      |> set_signature("https://niu.moe/users/rye")
      |> MappedSignatureToIdentityPlug.call(%{})

    assert %{valid_signature: false} == conn.assigns
  end

  test "it leaves a valid signature without a key identity unmapped" do
    conn =
      build_conn(:get, "/doesntmattter")
      |> assign(:valid_signature, true)
      |> MappedSignatureToIdentityPlug.call(%{})

    assert %{valid_signature: true} == conn.assigns
  end

  @tag skip: "known breakage; the testsuite presently depends on it"
  test "it considers a mapped identity to be invalid when the identity cannot be found" do
    conn =
      build_conn(:post, "/doesntmattter", %{"actor" => "http://mastodon.example.org/users/admin"})
      |> set_signature("http://niu.moe/users/rye")
      |> MappedSignatureToIdentityPlug.call(%{})

    assert %{valid_signature: false} == conn.assigns
  end
end
