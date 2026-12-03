# Unfathomably group-creation API limits
# File: local_group_creation_limit_test.exs
# Purpose: Check explicit client failures and ordinary group creation at capacity.
# This suite does not implement admission policy or protocol publication.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.LocalGroupCreationLimitTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  alias Pleroma.GroupMembership
  alias Pleroma.Repo
  alias Pleroma.User

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :max_owned_groups], 1)
    oauth_access(["write", "write:accounts", "read:accounts", "read:follows"])
  end

  test "returns 422 at the account's active ownership cap", %{user: user, conn: conn} do
    group = insert(:user, actor_type: "Group")
    assert {:ok, _} = GroupMembership.ensure_owner(group, user)

    response = conn |> post("/api/v1/groups", %{display_name: "No room"}) |> json_response(422)
    assert response["error"] =~ "limit of 1 owned groups"
  end

  test "returns 503 for an invalid configured cap", %{conn: conn} do
    clear_config([:instance, :max_owned_groups], "invalid")

    response =
      conn |> post("/api/v1/groups", %{display_name: "Misconfigured"}) |> json_response(503)

    assert response["error"] =~ "configuration"
  end

  test "creation still returns owner and joined state below capacity", %{conn: conn, user: user} do
    response = conn |> post("/api/v1/groups", %{display_name: "Available"}) |> json_response(200)
    assert response["relationship"]["member"]
    assert response["relationship"]["role"] == "owner"
    assert User.following?(user, Repo.get!(User, response["id"]))
  end
end

# end of local_group_creation_limit_test.exs
