# Unfathomably BE
# ----------------
#
# File: test/pleroma/atproto/links_test.exs
#
# Purpose:
#   Verify local AT Protocol account provisioning and managed-link behavior.
#
# Responsibilities:
#   - map local usernames onto valid service handles
#   - authenticate account creation with the local PDS administrator secret
#   - retain encrypted sessions without retaining generated passwords
#   - prevent managed repositories from being orphaned through disconnect
#
# This file intentionally does NOT contact a live PDS or publish records.

defmodule Pleroma.ATProto.LinksTest do
  use Pleroma.DataCase

  import Pleroma.Factory
  import Tesla.Mock

  alias Pleroma.ATProto.Link
  alias Pleroma.ATProto.Links
  alias Pleroma.Repo

  @did "did:plc:managedexample"
  @handle "fixture-user.social.example"
  @pds_url "https://pds.example"
  @admin_password "test-admin-password"

  setup do
    clear_config([Pleroma.ATProto, :local_pds_enabled], true)
    clear_config([Pleroma.ATProto, :local_pds_url], @pds_url)
    clear_config([Pleroma.ATProto, :local_handle_domain], "social.example")
    clear_config([Pleroma.ATProto, :local_managed_email_address], nil)
    clear_config([Pleroma.ATProto, :local_pds_admin_password], @admin_password)

    mock(fn env ->
      case {env.method, env.url} do
        {:post, "#{@pds_url}/xrpc/com.atproto.server.createInviteCode"} ->
          expected = "Basic " <> Base.encode64("admin:#{@admin_password}")
          assert {"authorization", expected} in env.headers
          assert Jason.decode!(env.body) == %{"useCount" => 1}
          json(%{"code" => "invite-code"})

        {:post, "#{@pds_url}/xrpc/com.atproto.server.createAccount"} ->
          body = Jason.decode!(env.body)

          assert body["handle"] == @handle
          assert body["email"] == "fixture-user@example.com"
          assert body["inviteCode"] == "invite-code"
          assert is_binary(body["password"])
          assert byte_size(body["password"]) >= 24

          json(%{
            "did" => @did,
            "handle" => @handle,
            "accessJwt" => "access-token",
            "refreshJwt" => "refresh-token"
          })

        _request ->
          %Tesla.Env{status: 404, body: Jason.encode!(%{"error" => "NotFound"})}
      end
    end)

    :ok
  end

  test "provisions a managed PDS identity and translates underscores in the handle" do
    user = managed_user(nickname: "fixture_user", email: "fixture-user@example.com")

    assert {:ok, state} = Links.provision_local(user)
    assert state.connected
    assert state.managed
    assert state.did == @did
    assert state.handle == @handle
    assert state.pds == @pds_url
    assert state.password_shown_once
    assert is_binary(state.account_password)

    assert %Link{managed: true, handle: @handle, did: @did} =
             Repo.get_by(Link, user_id: user.id)

    assert {:ok, existing_state} = Links.provision_local(user)
    refute Map.has_key?(existing_state, :account_password)
    assert {:error, :managed_identity} = Links.disconnect(user)
  end

  test "retries managed provisioning with an operator recovery alias" do
    test_process = self()
    handle = "email-fallback.social.example"
    clear_config([Pleroma.ATProto, :local_managed_email_address], "atproto@example.net")

    mock(fn env ->
      case {env.method, env.url} do
        {:post, "#{@pds_url}/xrpc/com.atproto.server.createInviteCode"} ->
          json(%{"code" => "invite-code"})

        {:post, "#{@pds_url}/xrpc/com.atproto.server.createAccount"} ->
          body = Jason.decode!(env.body)
          assert body["handle"] == handle
          assert body["inviteCode"] == "invite-code"

          if body["email"] == "fallback@example.com" do
            send(test_process, {:provision_attempt, :with_email})

            %Tesla.Env{
              status: 400,
              body:
                Jason.encode!(%{
                  "error" => "InvalidRequest",
                  "message" =>
                    "This email address is not supported, please use a different email."
                })
            }
          else
            send(test_process, {:provision_attempt, body["email"]})

            json(%{
              "did" => @did,
              "handle" => handle,
              "accessJwt" => "access-token",
              "refreshJwt" => "refresh-token"
            })
          end
      end
    end)

    user = managed_user(nickname: "email_fallback", email: "fallback@example.com")

    assert {:ok, state} = Links.provision_local(user)
    assert state.connected
    assert state.managed
    assert state.handle == handle
    assert_received {:provision_attempt, :with_email}

    suffix =
      user.id
      |> to_string()
      |> String.downcase()
      |> String.replace(~r/[^a-z0-9]/, "")

    expected_email = "atproto+#{suffix}@example.net"
    assert_received {:provision_attempt, ^expected_email}
  end

  test "does not refresh an expired session after the account is disconnected" do
    user = managed_user(nickname: "fixture_user", email: "fixture-user@example.com")
    assert {:ok, _state} = Links.provision_local(user)
    link = Links.get(user)
    link |> Ecto.Changeset.change(managed: false) |> Repo.update!()

    assert {:error, :not_linked} =
             Links.with_session(user, fn _session ->
               assert :ok = Links.disconnect(user)
               {:error, {:http, 401, %{"error" => "ExpiredToken"}}}
             end)

    assert {:error, :not_linked} =
             Links.with_session(user, fn _session ->
               flunk("a disconnected account must not publish with cached credentials")
             end)
  end

  test "repairs a revoked managed session without retaining the replacement password" do
    user = managed_user(nickname: "fixture_user", email: "fixture-user@example.com")
    assert {:ok, _state} = Links.provision_local(user)

    mock(fn env ->
      case {env.method, env.url} do
        {:post, "#{@pds_url}/xrpc/com.atproto.server.refreshSession"} ->
          %Tesla.Env{
            status: 400,
            body: Jason.encode!(%{"error" => "ExpiredToken", "message" => "Token revoked"})
          }

        {:post, "#{@pds_url}/xrpc/com.atproto.admin.updateAccountPassword"} ->
          expected = "Basic " <> Base.encode64("admin:#{@admin_password}")
          assert {"authorization", expected} in env.headers
          body = Jason.decode!(env.body)
          assert body["did"] == @did
          assert is_binary(body["password"])
          assert byte_size(body["password"]) >= 24
          send(self(), {:replacement_password, body["password"]})
          json(%{})

        {:post, "#{@pds_url}/xrpc/com.atproto.server.createSession"} ->
          body = Jason.decode!(env.body)
          assert body["identifier"] == @did
          assert_received {:replacement_password, password}
          assert body["password"] == password

          json(%{
            "did" => @did,
            "handle" => @handle,
            "accessJwt" => "replacement-access-token",
            "refreshJwt" => "replacement-refresh-token"
          })
      end
    end)

    assert :published =
             Links.with_session(user, fn session ->
               if session.access_token == "access-token" do
                 {:error, {:http, 400, %{"error" => "ExpiredToken"}}}
               else
                 assert session.access_token == "replacement-access-token"
                 :published
               end
             end)

    repaired = Links.get(user)
    refute repaired.access_token_ciphertext == Links.get(user).refresh_token_ciphertext
    assert repaired.session_updated_at
  end

  test "advertises the deterministic handle before the user opts in" do
    user = managed_user(nickname: "fixture_user", email: "fixture-user@example.com")

    assert %{
             connected: false,
             provisioning_available: true,
             suggested_handle: @handle
           } = Links.state(user)
  end

  # These PDS tests keep fixed usernames to assert deterministic handles.
  # The shared factory derives ap_id before applying that username override;
  # a unique actor URI avoids collisions with retained isolated QA fixtures.
  # No database constraint or application authorization is relaxed.
  defp managed_user(attrs) do
    attrs = Keyword.put_new(attrs, :ap_id, "https://local.example/users/#{Ecto.UUID.generate()}")
    insert(:user, attrs)
  end
end

# end of test/pleroma/atproto/links_test.exs
