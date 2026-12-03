# Project: Unfathomably featured-group qualification
# File: federated_target_curation_contract_test.exs
# Purpose: Exercise published IDs, sparse ordering and admin authorization.
# Responsibilities: Actual API mutations without federation side effects.
# Excludes: Production curations, remote follows and browser rendering.

defmodule Pleroma.Web.AdminAPI.FederatedTargetCurationContractTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.FederatedTargetCuration
  alias Pleroma.Repo

  @path "/api/v1/pleroma/admin/federation/curated_groups"

  setup do
    admin = insert(:user, is_admin: true)
    token = insert(:oauth_admin_token, user: admin)
    conn = build_conn() |> assign(:user, admin) |> assign(:token, token)
    {:ok, conn: conn, admin: admin}
  end

  @tag :counterfactual
  test "the published ID can update and delete the same entry", %{conn: conn} do
    entry = curate(10)
    [rendered] = conn |> get(@path) |> json_response(200)
    assert rendered["id"] == entry.id

    updated =
      conn
      |> put_req_header("content-type", "application/json")
      |> patch(@path <> "/" <> rendered["id"], %{position: 30})
      |> json_response(200)

    assert updated["position"] == 30
    conn |> delete(@path <> "/" <> rendered["id"]) |> response(204)
    assert FederatedTargetCuration.get(entry.id) == nil
  end

  test "reordering and middle deletion preserve remaining sparse positions", %{conn: conn} do
    last = curate(30)
    first = curate(10)
    middle = curate(20)

    conn
    |> put_req_header("content-type", "application/json")
    |> patch(@path <> "/#{last.id}", %{position: 5})
    |> json_response(200)

    assert Enum.map(conn |> get(@path) |> json_response(200), & &1["id"]) ==
             [last.id, first.id, middle.id]

    conn |> delete(@path <> "/#{first.id}") |> response(204)

    assert Enum.map(FederatedTargetCuration.list(), &{&1.id, &1.position}) ==
             [{last.id, 5}, {middle.id, 20}]
  end

  test "disable and reenable use the published identity", %{conn: conn} do
    entry = curate(10)

    conn
    |> put_req_header("content-type", "application/json")
    |> patch(@path <> "/#{entry.id}", %{enabled: false})
    |> json_response(200)

    assert FederatedTargetCuration.active_targets() == []

    conn
    |> put_req_header("content-type", "application/json")
    |> patch(@path <> "/#{entry.id}", %{enabled: true})
    |> json_response(200)

    assert Enum.map(FederatedTargetCuration.active_targets(), & &1.id) == [entry.target_id]
  end

  test "malformed, overflow and missing IDs cannot affect existing entries", %{conn: conn} do
    entry = curate(10)

    for id <- [
          "undefined",
          "not-a-flake",
          Ecto.UUID.generate(),
          String.duplicate("Z", 22),
          FlakeId.get()
        ] do
      conn
      |> put_req_header("content-type", "application/json")
      |> patch(@path <> "/" <> id, %{position: 99})
      |> json_response(404)

      conn |> delete(@path <> "/" <> id) |> json_response(404)
      assert FederatedTargetCuration.get(entry.id).position == 10
    end
  end

  test "invalid or missing reorder fields leave the entry unchanged", %{conn: conn} do
    entry = curate(10)

    for position <- [-1, 1_000_001, "invalid"] do
      conn
      |> put_req_header("content-type", "application/json")
      |> patch(@path <> "/#{entry.id}", %{position: position})
      |> json_response(422)
    end

    conn
    |> put_req_header("content-type", "application/json")
    |> patch(@path <> "/#{entry.id}", %{})
    |> json_response(400)

    assert FederatedTargetCuration.get(entry.id).position == 10
  end

  @tag :counterfactual
  test "a read-only administrator token cannot create or mutate curations", %{admin: admin} do
    target = group()
    token = insert(:oauth_token, user: admin, scopes: ["admin:read"])
    conn = build_conn() |> assign(:user, admin) |> assign(:token, token)

    conn
    |> put_req_header("content-type", "application/json")
    |> post(@path, %{identifier: target.ap_id})
    |> json_response(403)

    assert Repo.aggregate(FederatedTargetCuration, :count, :id) == 0
    entry = curate(10)

    conn
    |> put_req_header("content-type", "application/json")
    |> patch(@path <> "/#{entry.id}", %{position: 99})
    |> json_response(403)

    conn |> delete(@path <> "/#{entry.id}") |> json_response(403)
    assert FederatedTargetCuration.get(entry.id).position == 10
  end

  test "ordinary accounts cannot reorder or delete staff curations" do
    entry = curate(10)
    user = insert(:user, is_admin: false)
    token = insert(:oauth_admin_token, user: user)
    conn = build_conn() |> assign(:user, user) |> assign(:token, token)

    conn
    |> put_req_header("content-type", "application/json")
    |> patch(@path <> "/#{entry.id}", %{position: 99})
    |> json_response(403)

    conn |> delete(@path <> "/#{entry.id}") |> json_response(403)
    assert FederatedTargetCuration.get(entry.id).position == 10
  end

  defp group do
    insert(:user,
      local: false,
      actor_type: "Group",
      is_active: true,
      invisible: false,
      ap_id: "https://curation.example/groups/#{Ecto.UUID.generate()}"
    )
  end

  defp curate(position) do
    assert {:ok, entry} = FederatedTargetCuration.put(group())
    assert {:ok, entry} = FederatedTargetCuration.update(entry, %{position: position})
    entry
  end
end

# end of federated_target_curation_contract_test.exs
