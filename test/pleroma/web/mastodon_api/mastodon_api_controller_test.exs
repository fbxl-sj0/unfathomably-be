# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: mastodon_api_controller_test.exs
# Purpose: Exercise legacy-compatible discovery and identity endpoints.
# Responsibilities: Present verified identity statements and filter incomplete ones.
# This file intentionally does NOT accept unverified network identity claims.

defmodule Pleroma.Web.MastodonAPI.MastodonAPIControllerTest do
  use Pleroma.Web.ConnCase, async: true

  import Pleroma.Factory

  alias Pleroma.Tests.IdentityProofFixture
  alias Pleroma.Web.ActivityPub.IdentityProof

  describe "compatibility endpoints" do
    test "GET /api/v1/accounts/:id/identity_proofs" do
      actor_id = "https://remote.example/users/alice"
      proof = IdentityProofFixture.signed_statement(actor_id)
      assert {:ok, ^proof} = IdentityProof.verify(proof, actor_id)

      target = insert(:user, local: false, ap_id: actor_id, identity_proofs: [proof])
      %{conn: conn} = oauth_access(["read:accounts"])

      assert [proof] ==
               conn
               |> get("/api/v1/accounts/#{target.id}/identity_proofs")
               |> json_response(200)
    end

    test "identity_proofs does not expose incomplete legacy statements" do
      target =
        insert(:user,
          identity_proofs: [
            %{"type" => "VerifiableIdentityStatement", "subject" => "did:key:z6Mktest"}
          ]
        )

      %{conn: conn} = oauth_access(["read:accounts"])

      assert [] ==
               conn
               |> get("/api/v1/accounts/#{target.id}/identity_proofs")
               |> json_response(200)
    end

    test "GET /api/v1/endorsements" do
      %{conn: conn} = oauth_access(["read:accounts"])

      assert [] ==
               conn
               |> get("/api/v1/endorsements")
               |> json_response(200)
    end

    test "GET /api/v1/trends", %{conn: conn} do
      assert [] ==
               conn
               |> get("/api/v1/trends")
               |> json_response(200)
    end

    test "GET /api/v1/trends/statuses", %{conn: conn} do
      assert [] ==
               conn
               |> get("/api/v1/trends/statuses")
               |> json_response(200)
    end
  end
end

# end of mastodon_api_controller_test.exs
