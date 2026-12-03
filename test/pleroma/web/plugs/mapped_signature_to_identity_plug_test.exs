# Unfathomably BE - mapped_signature_to_identity_plug_test.exs
# Covers verified signer reuse and payload identity binding.
# Owns plug regressions, not cryptographic verification or live federation.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.MappedSignatureToIdentityPlugTest do
  use Pleroma.Web.ConnCase
  alias Pleroma.Keys
  alias Pleroma.Signature
  alias Pleroma.User
  alias Pleroma.Web.Plugs.MappedSignatureToIdentityPlug

  import Pleroma.Factory
  import Mock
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
    insert(:user, local: false, ap_id: "https://niu.moe/users/rye")

    conn =
      build_conn(:post, "/doesntmattter", %{"actor" => "http://mastodon.example.org/users/admin"})
      |> set_signature("https://niu.moe/users/rye")
      |> MappedSignatureToIdentityPlug.call(%{})

    assert %{valid_signature: false} == conn.assigns
  end

  test "a verified signer cannot impersonate another actor on the same host" do
    signer = insert(:user, local: false, ap_id: "https://shared.example/users/alice")
    other = insert(:user, local: false, ap_id: "https://shared.example/users/mallory")

    conn =
      build_conn(:post, "/doesntmatter", %{"actor" => other.ap_id})
      |> set_signature(signer.ap_id <> "#main-key")
      |> assign(:actor_id, signer.ap_id)
      |> MappedSignatureToIdentityPlug.call(%{})

    refute conn.assigns.valid_signature
    refute Map.has_key?(conn.assigns, :user)
  end

  test "it leaves a valid signature without a key identity unmapped" do
    conn =
      build_conn(:get, "/doesntmattter")
      |> assign(:valid_signature, true)
      |> MappedSignatureToIdentityPlug.call(%{})

    assert %{valid_signature: true} == conn.assigns
  end

  test "it considers a mapped identity to be invalid when the identity cannot be found" do
    actor_id = "https://missing.example/users/alice"

    with_mock User, [:passthrough],
      get_or_fetch_by_ap_id: fn ^actor_id ->
        {:error, :not_found}
      end do
      request = build_conn(:post, "/doesntmatter", %{"actor" => actor_id})

      conn =
        request
        |> set_signature(actor_id <> "#main-key")
        |> MappedSignatureToIdentityPlug.call(%{})

      assert %{valid_signature: false} == conn.assigns
    end
  end

  test "reuses the verified request signer without repeating key discovery" do
    user = insert(:user, local: false)

    with_mock Signature, get_actor_id: fn _conn -> raise "key discovery repeated" end do
      for method <- [:get, :post] do
        params = if method == :post, do: %{"actor" => %{"id" => user.ap_id}}, else: %{}
        request = build_conn(method, "/doesntmatter", params)

        conn =
          request
          |> set_signature("acct:alice@custom.example")
          |> assign(:actor_id, user.ap_id)
          |> MappedSignatureToIdentityPlug.call(%{})

        assert conn.assigns.user.id == user.id
        assert conn.assigns.valid_signature
      end

      refute called(Signature.get_actor_id(:_))
    end
  end

  test "a verified signer still cannot impersonate another payload actor" do
    signer = insert(:user, local: false)
    other = insert(:user, local: false)
    request = build_conn(:post, "/doesntmatter", %{"actor" => other.ap_id})

    conn =
      request
      |> set_signature(signer.ap_id <> "#main-key")
      |> assign(:actor_id, signer.ap_id)
      |> MappedSignatureToIdentityPlug.call(%{})

    refute conn.assigns.valid_signature
    refute Map.has_key?(conn.assigns, :user)
  end

  test "a claimed actor on a failed or unsigned request is not authenticated" do
    user = insert(:user, local: false)

    for signature <- [nil, false] do
      request = build_conn(:post, "/doesntmatter", %{"actor" => user.ap_id})

      conn =
        request
        |> assign(:actor_id, user.ap_id)
        |> assign(:valid_signature, signature)
        |> MappedSignatureToIdentityPlug.call(%{})

      refute Map.has_key?(conn.assigns, :user)
      refute conn.assigns.valid_signature
    end
  end

  test "request parameters cannot supply the verified signer identity" do
    signer = insert(:user, local: false)
    victim = insert(:user, local: false)

    request =
      build_conn(:post, "/doesntmatter", %{
        "actor" => victim.ap_id,
        "actor_id" => victim.ap_id
      })

    conn =
      request
      |> set_signature(signer.ap_id <> "#main-key")
      |> MappedSignatureToIdentityPlug.call(%{})

    refute conn.assigns.valid_signature
    refute Map.has_key?(conn.assigns, :user)
  end

  test "a missing user does not become authenticated through signer reuse" do
    actor_id = "https://missing.example/users/alice"

    with_mock User, [:passthrough],
      get_or_fetch_by_ap_id: fn ^actor_id ->
        {:error, :not_found}
      end do
      request = build_conn(:get, "/doesntmatter")

      conn =
        request
        |> set_signature(actor_id <> "#main-key")
        |> assign(:actor_id, actor_id)
        |> MappedSignatureToIdentityPlug.call(%{})

      refute conn.assigns.valid_signature
      refute Map.has_key?(conn.assigns, :user)
    end
  end
end

# end of mapped_signature_to_identity_plug_test.exs
