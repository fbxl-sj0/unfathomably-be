# Unfathomably BE
# File: web/o_auth/purge_token_lifecycle_test.exs
# Purpose: Keep deleted-account credentials unusable before background cleanup.
# Responsibilities: Cover access, refresh, and authorization-code revocation.
# This file does not delete live accounts or perform network requests.

defmodule Pleroma.Web.OAuth.PurgeTokenLifecycleTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.OAuth.Authorization
  alias Pleroma.Web.OAuth.Token

  test "deleting an account revokes its credentials without revoking other accounts" do
    user = insert(:user)
    token = insert(:oauth_token, user: user)
    authorization = insert(:oauth_authorization, user: user)
    other_token = insert(:oauth_token)

    User.delete(user)

    assert {:error, :not_found} = Token.get_by_token(token.token)

    assert {:error, :not_found} =
             Token.get_by_refresh_token(token.app, token.refresh_token)

    assert {:error, :not_found} =
             Authorization.get_by_token(authorization.app, authorization.token)

    refute Repo.get(Token, token.id)
    assert {:ok, _token} = Token.get_by_token(other_token.token)
  end
end

# end of web/o_auth/purge_token_lifecycle_test.exs
