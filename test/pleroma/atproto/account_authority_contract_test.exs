# Unfathomably BE
# ----------------
#
# File: test/pleroma/atproto/account_authority_contract_test.exs
#
# Purpose:
#   Qualify current SQL ownership across AT Protocol linking and publication.
#
# Responsibilities:
#   - revoke public callback state and in-flight completion tickets
#   - deny stale cached authority without destroying cleanup credentials
#   - preserve repository identity across session refresh and record removal
#
# This file intentionally does NOT contact a live provider or create production
# content. Provider responses are mocked and all fixtures use private SQL.

defmodule Pleroma.ATProto.AccountAuthorityContractTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory
  import Tesla.Mock, only: [mock: 1]

  alias Pleroma.Activity
  alias Pleroma.ATProto.Client
  alias Pleroma.ATProto.Crypto
  alias Pleroma.ATProto.DPoP
  alias Pleroma.ATProto.Link
  alias Pleroma.ATProto.Links
  alias Pleroma.ATProto.OAuth
  alias Pleroma.ATProto.OAuthRequest
  alias Pleroma.ATProto.Publisher
  alias Pleroma.ATProto.Record
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Utils

  @did "did:plc:abcdefghijklmnopqrstuvwx"
  @other_did "did:plc:zyxwvutsrqponmlkjihgfedc"
  @handle "reader.example.org"
  @pds "https://pds.example.org"
  @issuer "https://auth.example.org"
  @nonce "authority-nonce"
  @collection "app.bsky.feed.post"

  setup do
    {:ok, key} = DPoP.generate_key()
    mock(fn _env -> flunk("No provider request is authorized by this case") end)
    {:ok, key: key}
  end

  test "stale active cache cannot start OAuth for a disabled SQL owner" do
    user = insert(:user)
    disable_in_sql(user)
    User.set_cache(user)
    assert {:error, :inactive_user} == OAuth.start(user, @handle)
  end

  test "OAuth cannot start for a missing persisted owner" do
    user = insert(:user)
    Repo.delete!(user)
    assert {:error, :user_not_found} == OAuth.start(user, @handle)
  end

  test "spoofing the local flag does not authorize a remote SQL owner" do
    user = insert(:user, local: false)
    assert {:error, :not_local} == OAuth.start(%{user | local: true}, @handle)
  end

  test "disabled owners cannot exchange an app password" do
    user = insert(:user)
    disable_in_sql(user)
    assert {:error, :inactive_user} == Links.connect(user, @handle, "fake-app-password")
  end

  test "disabled owners cannot provision a managed repository" do
    user = insert(:user)
    disable_in_sql(user)
    assert {:error, :inactive_user} == Links.provision_local(user)
  end

  test "active persisted owners retain ordinary session access" do
    user = insert(:user)
    link_fixture(user)

    assert :authorized ==
             Links.with_session(user, fn session ->
               assert session.did == @did
               :authorized
             end)
  end

  test "session access uses current SQL activation rather than cached flags" do
    user = insert(:user)
    link_fixture(user)
    disable_in_sql(user)
    User.set_cache(user)
    assert {:error, :inactive_user} == Links.with_session(user, fn _ -> flunk("stale owner") end)
  end

  test "remote owners cannot use a linked local session" do
    user = insert(:user, local: false)
    link_fixture(user)

    assert {:error, :not_local} ==
             Links.with_session(%{user | local: true}, fn _ -> flunk("remote owner") end)
  end

  test "missing owners cannot use retained credentials" do
    user = insert(:user)
    link_fixture(user)

    assert {:error, :user_not_found} ==
             Links.with_session(%{user | id: nil}, fn _ -> flunk("missing owner") end)
  end

  test "disabled local owners retain the explicit cleanup session" do
    user = insert(:user)
    link = link_fixture(user)
    disable_in_sql(user)

    assert :cleanup ==
             Links.with_cleanup_session(user, fn session ->
               assert session.did == @did
               :cleanup
             end)

    assert Repo.get!(Link, link.id).access_token_ciphertext == link.access_token_ciphertext
  end

  test "cleanup does not grant credentials to remote owners" do
    user = insert(:user, local: false)
    link_fixture(user)

    assert {:error, :not_local} ==
             Links.with_cleanup_session(user, fn _ -> flunk("remote cleanup") end)
  end

  test "a failed accepted request cannot refresh after deactivation" do
    user = insert(:user)
    link = link_fixture(user)

    assert {:error, :inactive_user} ==
             Links.with_session(user, fn _session ->
               disable_in_sql(user)
               {:error, {:http, 401, %{"error" => "ExpiredToken"}}}
             end)

    assert Repo.get!(Link, link.id).refresh_token_ciphertext == link.refresh_token_ciphertext
  end

  test "inactive authority is checked before decrypting malformed ciphertext" do
    user = insert(:user)
    link = link_fixture(user)
    Repo.update!(Ecto.Changeset.change(link, access_token_ciphertext: "malformed"))
    disable_in_sql(user)

    assert {:error, :inactive_user} ==
             Links.with_session(user, fn _ -> flunk("decrypted inactive credentials") end)
  end

  test "global sign-out revokes pending state without deleting linked credentials", context do
    user = insert(:user)
    request = request_fixture(user, context.key)
    link = link_fixture(user)
    User.global_sign_out(user)
    refute Repo.get(OAuthRequest, request.state)
    assert Repo.get!(Link, link.id).access_token_ciphertext == link.access_token_ciphertext
  end

  test "deactivation revokes pending callback state", context do
    user = insert(:user)
    request = request_fixture(user, context.key)
    deactivate(user)
    refute Repo.get(OAuthRequest, request.state)
    assert {:error, :oauth_request_not_found} == OAuth.finish(callback_params(request))
  end

  test "inactive owners are rejected before any code exchange", context do
    user = insert(:user)
    request = request_fixture(user, context.key)
    disable_in_sql(user)
    assert {:error, :inactive_user} == OAuth.finish(callback_params(request))
    assert Repo.get(OAuthRequest, request.state)
  end

  test "valid link completion consumes its private ticket and returns no secrets", context do
    user = insert(:user)
    request = request_fixture(user, context.key)
    assert {:ok, state} = finish_link(request)
    assert state.connected
    assert state.did == @did
    refute Map.has_key?(state, :request_state)
    refute Map.has_key?(state, :access_token)
    refute Repo.get_by(OAuthRequest, user_id: user.id)
    assert User.get_by_id(user.id).actor_extensions["atproto"]["did"] == @did
  end

  test "a callback rotates public state into one revocable private ticket", context do
    user = insert(:user)
    request = request_fixture(user, context.key)
    mock_oauth()

    with_mock Client, [:passthrough], identity_mocks() do
      assert {:ok, credentials} = OAuth.finish(callback_params(request))
      refute credentials.request_state == request.state
      assert Repo.get!(OAuthRequest, credentials.request_state).user_id == user.id
      refute Repo.get(OAuthRequest, request.state)
      assert {:error, :oauth_request_not_found} == OAuth.finish(callback_params(request))
    end
  end

  test "deactivation during exchange prevents link installation", context do
    user = insert(:user)
    request = request_fixture(user, context.key)
    assert {:error, :inactive_user} == finish_link(request, fn -> deactivate(user) end)
    refute Links.get(user)
    refute Repo.get_by(OAuthRequest, user_id: user.id)
  end

  test "reactivation cannot resurrect a completion ticket revoked in flight", context do
    user = insert(:user)
    request = request_fixture(user, context.key)

    assert {:error, :oauth_request_not_found} ==
             finish_link(request, fn ->
               deactivate(user)
               assert {:ok, _} = User.set_activation(User.get_by_id(user.id), true)
             end)

    assert User.get_by_id(user.id).is_active
    refute Links.get(user)
  end

  test "sign-out during exchange prevents linking even while the owner stays active", context do
    user = insert(:user)
    request = request_fixture(user, context.key)

    assert {:error, :oauth_request_not_found} ==
             finish_link(request, fn ->
               User.global_sign_out(user)
             end)

    assert User.get_by_id(user.id).is_active
    refute Links.get(user)
  end

  test "a new authorization supersedes an older in-flight completion ticket", context do
    user = insert(:user)
    request = request_fixture(user, context.key)

    assert {:error, :oauth_request_not_found} ==
             finish_link(request, fn ->
               assert {:ok, _} = OAuth.start(user, @handle)
             end)

    replacement = Repo.get_by!(OAuthRequest, user_id: user.id)
    refute replacement.state == request.state
    refute Links.get(user)
  end

  test "expiry during exchange prevents installing credentials", context do
    user = insert(:user)
    request = request_fixture(user, context.key)

    assert {:error, :oauth_request_not_found} ==
             finish_link(request, fn ->
               OAuthRequest
               |> where(user_id: ^user.id)
               |> Repo.update_all(set: [expires_at: DateTime.add(DateTime.utc_now(), -1)])
             end)

    refute Links.get(user)
  end

  test "a managed repository installed during exchange cannot be overwritten", context do
    user = insert(:user)
    request = request_fixture(user, context.key)

    assert {:error, :managed_identity} ==
             finish_link(request, fn ->
               link_fixture(user, managed: true, did: @other_did)
             end)

    assert Links.get(user).managed
    assert Links.get(user).did == @other_did
  end

  test "app-password installation rechecks activation after network exchange" do
    user = insert(:user)

    with_mock Client,
              [:passthrough],
              identity_mocks() ++
                [
                  create_session: fn @pds, @handle, "fake-app-password" ->
                    deactivate(user)

                    {:ok,
                     %{
                       "did" => @did,
                       "handle" => @handle,
                       "accessJwt" => "access",
                       "refreshJwt" => "refresh"
                     }}
                  end
                ] do
      assert {:error, :inactive_user} == Links.connect(user, @handle, "fake-app-password")
    end

    refute Links.get(user)
  end

  test "PAR cannot persist a request after the owner is deactivated" do
    user = insert(:user)
    mock_oauth(during_par: fn -> deactivate(user) end)

    with_mock Client, [:passthrough], identity_mocks() do
      assert {:error, :inactive_user} == OAuth.start(user, @handle)
    end

    refute Repo.get_by(OAuthRequest, user_id: user.id)
  end

  test "one owner's new authorization preserves another owner's valid request", context do
    other = insert(:user)
    other_request = request_fixture(other, context.key)
    user = insert(:user)
    mock_oauth()

    with_mock Client, [:passthrough], identity_mocks() do
      assert {:ok, _} = OAuth.start(user, @handle)
    end

    assert Repo.get!(OAuthRequest, other_request.state).user_id == other.id
  end

  test "inactive queued Creates do not export posts" do
    user = insert(:user)
    link_fixture(user)
    {_object, activity} = post_fixture(user)
    disable_in_sql(user)
    User.set_cache(user)
    assert :ok == Publisher.publish(activity)
    refute Repo.get_by(Record, ap_activity_id: activity.id)
  end

  test "inactive queued Updates do not mutate a mapped post" do
    user = insert(:user)
    link_fixture(user)
    {record, object, _activity} = record_fixture(user)
    disable_in_sql(user)
    assert :ok == Publisher.publish(action(user, "Update", object.data))
    assert Repo.get!(Record, record.uri).cid == record.cid
  end

  test "inactive queued Likes do not create provider interactions" do
    user = insert(:user)
    link_fixture(user)
    {_record, object, _activity} = record_fixture(user)
    activity = action(user, "Like", object.data["id"])
    disable_in_sql(user)
    assert :ok == Publisher.publish(activity)
    refute Repo.get_by(Record, ap_activity_id: activity.id)
  end

  test "inactive queued boosts do not create provider reposts" do
    user = insert(:user)
    link_fixture(user)
    {_record, object, _activity} = record_fixture(user)
    activity = action(user, "Announce", object.data["id"])
    disable_in_sql(user)
    assert :ok == Publisher.publish(activity)
    refute Repo.get_by(Record, ap_activity_id: activity.id)
  end

  test "inactive owners can still delete their own exported records" do
    user = insert(:user)
    link_fixture(user)
    {record, object, _activity} = record_fixture(user)
    disable_in_sql(user)
    mock_delete(record)
    assert :ok == Publisher.publish(action(user, "Delete", object.data["id"]))
    refute Repo.get(Record, record.uri)
  end

  test "inactive owners can still undo their own exported interactions" do
    user = insert(:user)
    link_fixture(user)
    {record, _object, activity} = record_fixture(user)
    disable_in_sql(user)
    mock_delete(record)
    assert :ok == Publisher.publish(action(user, "Undo", activity.data["id"]))
    refute Repo.get(Record, record.uri)
  end

  test "Delete cannot remove another repository's mapping" do
    user = insert(:user)
    link_fixture(user)
    other = insert(:user)
    {record, object, _activity} = record_fixture(other, did: @other_did)
    disable_in_sql(user)

    assert {:error, :atproto_record_owner_mismatch} ==
             Publisher.publish(action(user, "Delete", object.data["id"]))

    assert Repo.get!(Record, record.uri).author_did == @other_did
  end

  test "Undo cannot remove another repository's mapping" do
    user = insert(:user)
    link_fixture(user)
    other = insert(:user)
    {record, _object, activity} = record_fixture(other, did: @other_did)
    disable_in_sql(user)

    assert {:error, :atproto_record_owner_mismatch} ==
             Publisher.publish(action(user, "Undo", activity.data["id"]))

    assert Repo.get!(Record, record.uri).author_did == @other_did
  end

  test "Update cannot replace a mapped post in another repository" do
    user = insert(:user)
    link_fixture(user)
    other = insert(:user)
    {record, object, _activity} = record_fixture(other, did: @other_did)

    assert {:error, :atproto_record_owner_mismatch} ==
             Publisher.publish(action(user, "Update", object.data))

    assert Repo.get!(Record, record.uri).cid == record.cid
  end

  test "a stale inactive struct cannot suppress a reactivated SQL owner" do
    user = insert(:user)
    link_fixture(user)
    assert :authorized == Links.with_session(%{user | is_active: false}, fn _ -> :authorized end)
  end

  test "global sign-out preserves the token-deletion return contract" do
    user = insert(:user)
    insert(:oauth_token, user: user)
    assert {1, nil} == User.global_sign_out(user)
  end

  test "local sign-out does not destroy an active linked provider session" do
    user = insert(:user)
    link_fixture(user)
    User.global_sign_out(user)
    assert :authorized == Links.with_session(user, fn _ -> :authorized end)
  end

  test "link uniqueness failure rolls back consumption of the private ticket", context do
    other = insert(:user)
    existing = link_fixture(other)
    user = insert(:user)
    request = request_fixture(user, context.key)
    assert {:error, %Ecto.Changeset{}} = finish_link(request)
    refute Links.get(user)
    assert Repo.get!(Link, existing.id).user_id == other.id
    ticket = Repo.get_by!(OAuthRequest, user_id: user.id)
    refute ticket.state == request.state
    refute User.get_by_id(user.id).actor_extensions["atproto"]
  end

  test "refresh cannot replay an old operation under a replacement identity" do
    user = insert(:user)
    link = link_fixture(user)

    assert {:error, :identity_mismatch} ==
             Links.with_session(user, fn _ ->
               Repo.update!(Ecto.Changeset.change(link, did: @other_did))
               {:error, {:http, 401, %{"error" => "ExpiredToken"}}}
             end)

    assert Links.get(user).did == @other_did
    assert Links.get(user).refresh_token_ciphertext == link.refresh_token_ciphertext
  end

  defp disable_in_sql(user),
    do: Repo.update!(Ecto.Changeset.change(user, is_active: false))

  defp deactivate(user) do
    assert {:ok, inactive} = User.set_activation(user, false)
    inactive
  end

  defp link_fixture(user, options \\ []) do
    {:ok, access} = Crypto.encrypt("access-sentinel")
    {:ok, refresh} = Crypto.encrypt("refresh-sentinel")

    %Link{}
    |> Link.changeset(%{
      user_id: user.id,
      did: Keyword.get(options, :did, @did),
      handle: @handle,
      pds_url: @pds,
      access_token_ciphertext: access,
      refresh_token_ciphertext: refresh,
      session_updated_at: DateTime.utc_now(),
      auth_method: "password",
      managed: Keyword.get(options, :managed, false)
    })
    |> Repo.insert!()
  end

  defp request_fixture(user, key) do
    {:ok, verifier} = Crypto.encrypt("verifier-sentinel")
    {:ok, private_key} = Crypto.encrypt(key)

    %OAuthRequest{}
    |> OAuthRequest.changeset(%{
      state: Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false),
      user_id: user.id,
      did: @did,
      handle: @handle,
      pds_url: @pds,
      issuer: @issuer,
      authorization_endpoint: @issuer <> "/authorize",
      token_endpoint: @issuer <> "/token",
      scope: OAuth.client_metadata()["scope"],
      pkce_verifier_ciphertext: verifier,
      dpop_key_ciphertext: private_key,
      authorization_dpop_nonce: @nonce,
      expires_at: DateTime.add(DateTime.utc_now(), 600)
    })
    |> Repo.insert!()
  end

  defp callback_params(request),
    do: %{"state" => request.state, "iss" => @issuer, "code" => "code-sentinel"}

  defp finish_link(request, hook \\ nil) do
    mock_oauth(during_exchange: hook)

    with_mock Client, [:passthrough], identity_mocks() do
      Links.finish_oauth(callback_params(request))
    end
  end

  defp identity_mocks do
    [
      resolve_handle: fn @handle -> {:ok, %{"did" => @did}} end,
      pds_url: fn @did -> {:ok, @pds} end,
      verified_handle: fn @did, @handle -> {:ok, @handle} end
    ]
  end

  defp mock_oauth(options \\ []) do
    mock(fn env ->
      case {env.method, env.url} do
        {:post, @issuer <> "/token"} ->
          run_hook(Keyword.get(options, :during_exchange))

          json(%{
            "token_type" => "DPoP",
            "access_token" => "access-sentinel",
            "refresh_token" => "refresh-sentinel",
            "scope" => OAuth.client_metadata()["scope"],
            "sub" => @did
          })

        {:post, @issuer <> "/par"} ->
          run_hook(Keyword.get(options, :during_par))

          json(%{
            "request_uri" => "urn:ietf:params:oauth:request_uri:fixture",
            "expires_in" => 600
          })

        {:get, @pds <> "/.well-known/oauth-protected-resource"} ->
          json(%{"authorization_servers" => [@issuer]})

        {:get, @issuer <> "/.well-known/oauth-authorization-server"} ->
          json(%{
            "issuer" => @issuer,
            "response_types_supported" => ["code"],
            "grant_types_supported" => ["authorization_code", "refresh_token"],
            "code_challenge_methods_supported" => ["S256"],
            "token_endpoint_auth_methods_supported" => ["none"],
            "scopes_supported" => ["atproto"],
            "authorization_response_iss_parameter_supported" => true,
            "require_pushed_authorization_requests" => true,
            "client_id_metadata_document_supported" => true,
            "dpop_signing_alg_values_supported" => ["ES256"],
            "authorization_endpoint" => @issuer <> "/authorize",
            "token_endpoint" => @issuer <> "/token",
            "pushed_authorization_request_endpoint" => @issuer <> "/par"
          })

        _request ->
          flunk("Unexpected mocked provider request")
      end
    end)
  end

  defp run_hook(nil), do: :ok
  defp run_hook(hook), do: hook.()

  defp json(body),
    do: %Tesla.Env{
      status: 200,
      headers: [
        {"content-type", "application/json"},
        {"dpop-nonce", @nonce}
      ],
      body: Jason.encode!(body)
    }

  defp post_fixture(user) do
    public = "https://www.w3.org/ns/activitystreams#Public"

    object =
      Repo.insert!(%Object{
        data: %{
          "id" => Utils.generate_object_id(),
          "type" => "Note",
          "actor" => user.ap_id,
          "attributedTo" => user.ap_id,
          "content" => "Private qualification fixture",
          "to" => [public],
          "cc" => [],
          "published" => DateTime.to_iso8601(DateTime.utc_now())
        }
      })

    {object, action(user, "Create", object.data["id"])}
  end

  defp action(user, type, object) do
    # Activity SQL triggers read these columns, not only the wire JSON actor.
    Repo.insert!(%Activity{
      actor: user.ap_id,
      recipients: ["https://www.w3.org/ns/activitystreams#Public"],
      local: true,
      data: %{
        "id" => Utils.generate_activity_id(),
        "type" => type,
        "actor" => user.ap_id,
        "object" => object
      }
    })
  end

  defp record_fixture(user, options \\ []) do
    {object, activity} = post_fixture(user)
    did = Keyword.get(options, :did, @did)
    rkey = Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)

    record =
      %Record{}
      |> Record.changeset(%{
        uri: "at://#{did}/#{@collection}/#{rkey}",
        cid: "fixture-cid",
        author_did: did,
        collection: @collection,
        rkey: rkey,
        data: %{"record" => %{"text" => "Private fixture"}},
        source: "local",
        local: true,
        ap_activity_id: activity.id,
        ap_activity_uri: activity.data["id"],
        ap_object_id: object.data["id"],
        indexed_at: DateTime.utc_now()
      })
      |> Repo.insert!()

    {record, object, activity}
  end

  defp mock_delete(record) do
    mock(fn env ->
      assert env.method == :post
      assert env.url == @pds <> "/xrpc/com.atproto.repo.deleteRecord"
      body = Jason.decode!(env.body)
      assert body["repo"] == @did
      assert body["collection"] == record.collection
      assert body["rkey"] == record.rkey
      json(%{})
    end)
  end
end

# end of test/pleroma/atproto/account_authority_contract_test.exs
