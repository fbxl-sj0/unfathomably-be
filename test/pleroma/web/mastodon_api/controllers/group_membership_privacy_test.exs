# Unfathomably BE: group_membership_privacy_test.exs
# Exercise member-directory privacy through the authenticated HTTP route.
# This file does not test membership mutation or remote federation delivery.

defmodule Pleroma.Web.MastodonAPI.GroupMembershipPrivacyTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.GroupMembership
  alias Pleroma.Repo

  import Pleroma.Factory

  setup do: oauth_access(["read:accounts", "read:follows"])

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)

    group = insert(:user, actor_type: "Group", hide_followers: true)
    member = insert(:user)
    add_membership(group, member, "user")
    %{group: group, member: member}
  end

  test "read scopes do not expose hidden member identities", %{conn: conn, group: group} do
    assert conn |> get("/api/v1/groups/#{group.id}/memberships") |> json_response(200) == []
  end

  test "hidden counts alone do not hide a public member directory", %{
    conn: conn,
    group: group,
    member: member
  } do
    {:ok, group} =
      Pleroma.User.update_and_set_cache(group, %{
        hide_followers: false,
        hide_followers_count: true
      })

    assert member_ids(conn, group) == [member.id]
  end

  test "owners retain access to their hidden member directory", %{
    conn: conn,
    user: user,
    group: group,
    member: member
  } do
    add_membership(group, user, "owner")
    assert member_ids(conn, group) == [member.id]
  end

  test "moderators retain access to their hidden member directory", %{
    conn: conn,
    user: user,
    group: group,
    member: member
  } do
    add_membership(group, user, "moderator")
    assert member_ids(conn, group) == [member.id]
  end

  defp add_membership(group, account, role) do
    Repo.insert!(%GroupMembership{
      group_id: group.id,
      account_id: account.id,
      role: role,
      state: "active"
    })
  end

  defp member_ids(conn, group) do
    conn
    |> get("/api/v1/groups/#{group.id}/memberships")
    |> json_response(200)
    |> Enum.map(& &1["account"]["id"])
  end
end

# end of group_membership_privacy_test.exs
