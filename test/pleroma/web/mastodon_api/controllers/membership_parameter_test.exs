# Unfathomably BE: membership_parameter_test.exs
# Purpose: Exercise scalar member filters and fixed public-field ordering.
# Responsibilities: Client errors and invariance under private-field changes.
# Does not widen group access or add dynamic sorting fields.

defmodule Pleroma.Web.MastodonAPI.MembershipParameterTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.GroupMembership
  alias Pleroma.Repo
  alias Pleroma.User

  import Ecto.Query
  import Pleroma.Factory

  setup do: oauth_access(["read:accounts", "read:follows"])

  test "structured membership roles return client errors", %{conn: conn} do
    group = insert(:user, actor_type: "Group")

    response =
      get(conn, "/api/v1/groups/#{group.id}/memberships", %{
        "role" => %{"field" => "password_hash"}
      })

    assert json_response(response, 400)["error"] == "Invalid membership role"
  end

  test "list membership roles return client errors", %{conn: conn} do
    group = insert(:user, actor_type: "Group")

    response =
      get(conn, "/api/v1/groups/#{group.id}/memberships", %{"role" => ["user", "moderator"]})

    assert json_response(response, 400)["error"] == "Invalid membership role"
  end

  test "private user fields cannot determine member sort order" do
    group = insert(:user, actor_type: "Group")
    first = insert(:user, nickname: "native_member_a", email: "z@owned.example.test")
    second = insert(:user, nickname: "native_member_b", email: "a@owned.example.test")

    for account <- [second, first] do
      Repo.insert!(%GroupMembership{
        group_id: group.id,
        account_id: account.id,
        role: "user",
        state: "active"
      })
    end

    assert Enum.map(GroupMembership.members(group, "user"), & &1.account_id) == [
             first.id,
             second.id
           ]

    Repo.update_all(from(user in User, where: user.id == ^first.id),
      set: [email: "a@changed.example.test"]
    )

    Repo.update_all(from(user in User, where: user.id == ^second.id),
      set: [email: "z@changed.example.test"]
    )

    assert Enum.map(GroupMembership.members(group, "user"), & &1.account_id) == [
             first.id,
             second.id
           ]
  end
end

# end of membership_parameter_test.exs
