# Project: Unfathomably account deletion
# File: user_deletion_credential_integrity_test.exs
# Purpose: Revoke local sessions before direct worker cleanup.
# Responsibilities: Credential ownership, streams, pending users and retry failures.
# This file does not publish production Deletes or exercise bridge account teardown.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.UserDeletionCredentialIntegrityTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.OAuth.Authorization
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.Push.Subscription
  alias Pleroma.Web.Streamer

  setup do
    clear_config([:external_user_sync], false)
    :ok
  end

  test "revokes direct worker sessions and closes streams before cleanup" do
    user = insert(:user)
    {token, authorization} = credentials(user)
    parent = self()

    with_mock Streamer, [:passthrough],
      close_streams_by_oauth_token: fn current ->
        send(parent, {:closed_token, current.id})
        :ok
      end do
      assert {:ok, _} = User.perform(:delete, user)
    end

    assert_received {:closed_token, id}
    assert id == token.id
    refute Repo.get(Token, token.id)
    refute Repo.get(Authorization, authorization.id)
    refute Repo.get!(User, user.id).is_active
  end

  test "removes pending users after revoking their credentials" do
    user = insert(:user, is_confirmed: false)
    {token, authorization} = credentials(user)

    with_mock Repo, [:passthrough],
      delete: fn parent_user ->
        refute Repo.get(Token, token.id)
        refute Repo.get(Authorization, authorization.id)
        :meck.passthrough([parent_user])
      end do
      assert {:ok, _} = User.perform(:delete, user)
    end

    refute Repo.get(User, user.id)
  end

  test "does not revoke another user's credentials or the shared application" do
    user = insert(:user)
    other = insert(:user)
    app = insert(:oauth_app)
    token = insert(:oauth_token, user: user, app: app)
    other_token = insert(:oauth_token, user: other, app: app)
    authorization = insert(:oauth_authorization, user: other, app: app)

    assert {:ok, _} = User.perform(:delete, user)
    refute Repo.get(Token, token.id)
    assert Repo.get(Token, other_token.id)
    assert Repo.get(Authorization, authorization.id)
    assert Repo.get(app.__struct__, app.id)
  end

  test "keeps credentials revoked when activity cleanup fails" do
    user = insert(:user)
    {token, authorization} = credentials(user)
    note = insert(:note, user: user)
    insert(:note_activity, user: user, note: note)

    with_mock Pipeline, [:passthrough],
      common_pipeline: fn _payload, _meta ->
        {:error, :cleanup_refused}
      end do
      assert {:error, {:user_activity_delete, _id, :cleanup_refused}} =
               User.perform(:delete, user)
    end

    refute Repo.get(Token, token.id)
    refute Repo.get(Authorization, authorization.id)
    assert %Object{data: %{"type" => "Note"}} = Object.get_by_ap_id(note.data["id"])
  end

  test "propagates credential database failures for worker retry" do
    user = insert(:user)
    {token, _authorization} = credentials(user)

    with_mock Token, [:passthrough],
      delete_user_tokens: fn _user ->
        raise DBConnection.ConnectionError, message: "private revocation failure"
      end do
      assert_raise DBConnection.ConnectionError, "private revocation failure", fn ->
        User.perform(:delete, user)
      end
    end

    assert Repo.get(Token, token.id)
    refute Repo.get!(User, user.id).is_active
  end

  test "does not query local credentials for a remote actor" do
    user = insert(:user, local: false)

    with_mocks [
      {Authorization, [:passthrough],
       [delete_user_authorizations: fn _user -> flunk("remote authorization lookup") end]},
      {Token, [:passthrough], [delete_user_tokens: fn _user -> flunk("remote token lookup") end]}
    ] do
      assert {:ok, _} = User.perform(:delete, user)
    end
  end

  test "repeated direct cleanup remains credential-safe" do
    user = insert(:user)
    {token, authorization} = credentials(user)

    assert {:ok, _} = User.perform(:delete, user)
    assert {:ok, _} = User.perform(:delete, Repo.get!(User, user.id))
    refute Repo.get(Token, token.id)
    refute Repo.get(Authorization, authorization.id)
  end

  test "revocation also removes token-dependent push subscriptions" do
    user = insert(:user)
    {token, _authorization} = credentials(user)
    subscription = insert(:push_subscription, user: user, token: token)

    assert {:ok, _} = User.perform(:delete, user)
    refute Repo.get(Token, token.id)
    refute Repo.get(Subscription, subscription.id)
  end

  defp credentials(user) do
    app = insert(:oauth_app)

    {insert(:oauth_token, user: user, app: app),
     insert(:oauth_authorization, user: user, app: app)}
  end
end

# end of user_deletion_credential_integrity_test.exs
