# Project: Unfathomably administration qualification
# File: rule_mutation_contract_test.exs
# Purpose: Exercise persisted rule identity, validation and authorization.
# Responsibilities: Client errors and custom numeric IDs without magic ranges.
# Excludes: Production rules and foreign built-in flag registries.

defmodule Pleroma.Web.AdminAPI.RuleMutationContractTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.Rule

  @path "/api/v1/pleroma/admin/rules"

  setup do
    admin = insert(:user, is_admin: true)
    token = insert(:oauth_admin_token, user: admin)
    conn = build_conn() |> assign(:user, admin) |> assign(:token, token)
    {:ok, conn: conn, admin: admin}
  end

  test "custom rule 1001 is editable and deletable", %{conn: conn} do
    Repo.insert!(%Rule{id: "1001", text: "Original", priority: 0})

    assert %{"id" => "1001", "text" => "Edited"} =
             conn
             |> put_req_header("content-type", "application/json")
             |> patch(@path <> "/1001", %{text: "Edited"})
             |> json_response_and_validate_schema(:ok)

    conn |> delete(@path <> "/1001") |> json_response_and_validate_schema(:ok)
    assert Rule.get("1001") == nil
  end

  @tag :counterfactual
  test "blank creation returns a client error instead of a match failure", %{conn: conn} do
    for text <- ["", "   "] do
      conn
      |> put_req_header("content-type", "application/json")
      |> post(@path, %{text: text})
      |> json_response_and_validate_schema(:bad_request)
    end

    assert Repo.aggregate(Rule, :count, :id) == 0
  end

  test "blank edits preserve the stored rule", %{conn: conn} do
    rule = Rule.create(%{text: "Original"})

    conn
    |> put_req_header("content-type", "application/json")
    |> patch(@path <> "/#{rule.id}", %{text: " "})
    |> json_response_and_validate_schema(:bad_request)

    assert Rule.get(rule.id).text == "Original"
  end

  @tag :counterfactual
  test "malformed numeric aliases cannot mutate another rule", %{conn: conn} do
    Repo.insert!(%Rule{id: "1001", text: "Original", priority: 0})

    for id <- ["1001suffix", "01001", "undefined", "-1", "0", "9223372036854775808"] do
      conn
      |> put_req_header("content-type", "application/json")
      |> patch(@path <> "/" <> id, %{text: "Wrong row"})
      |> json_response_and_validate_schema(:not_found)

      conn |> delete(@path <> "/" <> id) |> json_response_and_validate_schema(:not_found)
      assert Rule.get("1001").text == "Original"
    end
  end

  test "missing resources return not found for edits and deletes", %{conn: conn} do
    path = @path <> "/9223372036854775807"

    conn
    |> put_req_header("content-type", "application/json")
    |> patch(path, %{text: "Missing"})
    |> json_response_and_validate_schema(:not_found)

    conn |> delete(path) |> json_response_and_validate_schema(:not_found)
  end

  test "ordinary accounts cannot mutate persisted rules" do
    Repo.insert!(%Rule{id: "1001", text: "Original", priority: 0})
    user = insert(:user, is_admin: false)
    token = insert(:oauth_admin_token, user: user)
    conn = build_conn() |> assign(:user, user) |> assign(:token, token)

    conn
    |> put_req_header("content-type", "application/json")
    |> patch(@path <> "/1001", %{text: "Forbidden"})
    |> json_response(403)

    conn |> delete(@path <> "/1001") |> json_response(403)
    assert Rule.get("1001").text == "Original"
  end

  test "a read-only administrator token cannot mutate rules", %{admin: admin} do
    Repo.insert!(%Rule{id: "1001", text: "Original", priority: 0})
    token = insert(:oauth_token, user: admin, scopes: ["admin:read"])
    conn = build_conn() |> assign(:user, admin) |> assign(:token, token)

    conn
    |> put_req_header("content-type", "application/json")
    |> patch(@path <> "/1001", %{text: "Forbidden"})
    |> json_response(403)

    conn |> delete(@path <> "/1001") |> json_response(403)
    assert Rule.get("1001").text == "Original"
  end
end

# end of rule_mutation_contract_test.exs
