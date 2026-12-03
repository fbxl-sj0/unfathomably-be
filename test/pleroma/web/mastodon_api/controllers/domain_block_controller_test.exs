# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably Mastodon API
# File: domain_block_controller_test.exs
# Purpose: Verify domain block API responses and persisted account state.
# Uses isolated accounts and does not send federation traffic.

defmodule Pleroma.Web.MastodonAPI.DomainBlockControllerTest do
  # ConnCase boots the application caches used by the controller path.
  use Pleroma.Web.ConnCase

  alias Pleroma.User
  alias Pleroma.Web.Endpoint

  import Pleroma.Factory

  test "blocking / unblocking a domain" do
    %{user: user, conn: conn} = oauth_access(["write:blocks"])
    other_user = insert(:user, %{ap_id: "https://dogwhistle.zone/@pundit"})

    ret_conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/domain_blocks", %{"domain" => "dogwhistle.zone"})

    assert %{} == json_response_and_validate_schema(ret_conn, 200)
    user = User.get_cached_by_ap_id(user.ap_id)
    assert User.blocks?(user, other_user)

    ret_conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> delete("/api/v1/domain_blocks", %{"domain" => "dogwhistle.zone"})

    assert %{} == json_response_and_validate_schema(ret_conn, 200)
    user = User.get_cached_by_ap_id(user.ap_id)
    refute User.blocks?(user, other_user)
  end

  test "blocking a domain via query params" do
    %{user: user, conn: conn} = oauth_access(["write:blocks"])
    other_user = insert(:user, %{ap_id: "https://dogwhistle.zone/@pundit"})

    ret_conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/domain_blocks?domain=dogwhistle.zone")

    assert %{} == json_response_and_validate_schema(ret_conn, 200)
    user = User.get_cached_by_ap_id(user.ap_id)
    assert User.blocks?(user, other_user)
  end

  test "rejects a block of the local host and a wildcard that includes it" do
    %{user: user, conn: conn} = oauth_access(["write:blocks"])
    host = Endpoint.host()

    for domain <- [host, String.upcase(host) <> ".", "*." <> host] do
      response =
        conn
        |> put_req_header("content-type", "application/json")
        |> post("/api/v1/domain_blocks", %{domain: domain})
        |> json_response_and_validate_schema(422)

      assert response["error"] == "Cannot block the local domain"
    end

    assert %{"error" => "Cannot block the local domain"} =
             conn
             |> post("/api/v1/domain_blocks?" <> URI.encode_query(%{domain: host}))
             |> json_response_and_validate_schema(422)

    assert refresh_record(user).domain_blocks == []
  end

  test "can remove a local domain block stored by an older release" do
    host = Endpoint.host()
    user = insert(:user, domain_blocks: [host])
    %{conn: conn} = oauth_access(["write:blocks"], user: user)

    assert %{} ==
             conn
             |> put_req_header("content-type", "application/json")
             |> delete("/api/v1/domain_blocks", %{domain: host})
             |> json_response_and_validate_schema(200)

    assert refresh_record(user).domain_blocks == []
  end

  test "unblocking a domain via query params" do
    %{user: user, conn: conn} = oauth_access(["write:blocks"])
    other_user = insert(:user, %{ap_id: "https://dogwhistle.zone/@pundit"})

    User.block_domain(user, "dogwhistle.zone")
    user = refresh_record(user)
    assert User.blocks?(user, other_user)

    ret_conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> delete("/api/v1/domain_blocks?domain=dogwhistle.zone")

    assert %{} == json_response_and_validate_schema(ret_conn, 200)
    user = User.get_cached_by_ap_id(user.ap_id)
    refute User.blocks?(user, other_user)
  end

  test "getting a list of domain blocks" do
    %{user: user, conn: conn} = oauth_access(["read:blocks"])

    {:ok, user} = User.block_domain(user, "bad.site")
    {:ok, user} = User.block_domain(user, "even.worse.site")

    assert ["even.worse.site", "bad.site"] ==
             conn
             |> assign(:user, user)
             |> get("/api/v1/domain_blocks")
             |> json_response_and_validate_schema(200)
  end
end

# end of domain_block_controller_test.exs
