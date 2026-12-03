# Unfathomably BE: admin_user_email_contract_test.exs
# Exercise nullable actor emails and keep private member fields out of ordering.
# This file does not relax registration, staff authorization or public visibility.

defmodule Pleroma.Web.AdminAPI.AdminUserEmailContractTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.GroupMembership
  alias Pleroma.Repo
  alias Pleroma.User

  import Ecto.Query
  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], false)
    clear_config([:instance, :admin_privileges], [:users_read])
    clear_config([Pleroma.Nostr, :enabled], false)
    clear_config([Pleroma.ATProto, :enabled], false)
    clear_config([Pleroma.Diaspora, :enabled], false)
    admin = insert(:user, is_admin: true)
    token = insert(:oauth_admin_token, user: admin)
    %{conn: build_conn() |> assign(:user, admin) |> assign(:token, token)}
  end

  test "admin list accepts a remote actor without an email", %{conn: conn} do
    account = insert(:user, local: false, email: nil)
    id = account.id

    assert %{"count" => 1, "users" => [%{"id" => ^id, "email" => nil}]} =
             conn
             |> get("/api/pleroma/admin/users", %{"query" => account.nickname})
             |> json_response_and_validate_schema(200)
  end

  test "admin detail accepts a group actor without an email", %{conn: conn} do
    account = insert(:user, actor_type: "Group", email: nil)
    id = account.id

    assert %{"id" => ^id, "email" => nil} =
             conn
             |> get("/api/pleroma/admin/users/#{account.nickname}")
             |> json_response_and_validate_schema(200)
  end

  test "a real local email remains present and schema-validated", %{conn: conn} do
    account = insert(:user, email: "contract-reader@example.test")
    id = account.id

    assert %{"id" => ^id, "email" => "contract-reader@example.test"} =
             conn
             |> get("/api/pleroma/admin/users/#{account.nickname}")
             |> json_response_and_validate_schema(200)
  end

  test "an administrative OAuth scope does not make an ordinary account staff" do
    user = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["admin:read:accounts"])

    assert build_conn()
           |> assign(:user, user)
           |> assign(:token, token)
           |> get("/api/pleroma/admin/users", %{"email" => "hidden@example.test"})
           |> json_response(403)
  end

  test "HTTP member ordering ignores private-field selectors and value changes" do
    %{conn: conn} = oauth_access(["read:accounts", "read:follows"])
    group = insert(:user, actor_type: "Group")
    first = insert(:user, nickname: "contract_member_a", email: "z@private.example.test")
    second = insert(:user, nickname: "contract_member_b", email: "a@private.example.test")

    for account <- [second, first] do
      Repo.insert!(%GroupMembership{
        group_id: group.id,
        account_id: account.id,
        role: "user",
        state: "active"
      })
    end

    for swap <- [false, true] do
      if swap do
        Repo.update_all(from(user in User, where: user.id == ^first.id),
          set: [email: "a@changed.example.test"]
        )

        Repo.update_all(from(user in User, where: user.id == ^second.id),
          set: [email: "z@changed.example.test"]
        )
      end

      for field <- ["email", "password_hash", "registration_reason"],
          ascending <- ["true", "false"] do
        rows =
          conn
          |> get("/api/v1/groups/#{group.id}/memberships", %{
            "order" => "custom_field",
            "order_field" => field,
            "asc" => ascending,
            "include_custom_fields" => "true"
          })
          |> json_response(200)

        assert Enum.map(rows, & &1["account"]["id"]) == [first.id, second.id]

        refute Enum.any?(rows, fn row ->
                 Enum.any?(
                   ~w[email password_hash registration_reason],
                   &Map.has_key?(row["account"], &1)
                 )
               end)
      end
    end
  end
end

# end of admin_user_email_contract_test.exs
