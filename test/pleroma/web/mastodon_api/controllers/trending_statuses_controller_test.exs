# Project: Unfathomably BE
# File: trending_statuses_controller_test.exs
# Purpose: Verify authenticated, bounded trending-status visibility.
# Responsibilities: Exercise the API response and its privacy filters.
# This file intentionally does not test: remote fetching or ingestion.

defmodule Pleroma.Web.MastodonAPI.TrendingStatusesControllerTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  alias Pleroma.Web.CommonAPI

  describe "GET /api/v1/trends/statuses" do
    test "keeps anonymous trending requests empty" do
      response =
        build_conn()
        |> get("/api/v1/trends/statuses")
        |> json_response_and_validate_schema(200)

      assert response == []
    end

    test "returns engaged public roots and excludes private, sensitive and reply posts" do
      viewer = insert(:user, is_approved: true, is_confirmed: true)
      assert Pleroma.User.account_status(viewer) == :active
      %{token: token} = oauth_access(["read"], user: viewer)
      conn = build_conn() |> put_req_header("authorization", "Bearer #{token.token}")
      author = insert(:user, is_discoverable: true)
      liker_one = insert(:user)
      liker_two = insert(:user)

      {:ok, trending} =
        CommonAPI.post(author, %{
          status: "A public post with real engagement",
          visibility: "public"
        })

      {:ok, _} = CommonAPI.favorite(liker_one, trending.id)
      {:ok, _} = CommonAPI.favorite(liker_two, trending.id)

      {:ok, private} =
        CommonAPI.post(author, %{status: "A private post", visibility: "private"})

      {:ok, sensitive} =
        CommonAPI.post(author, %{status: "A sensitive post", sensitive: true})

      {:ok, parent} = CommonAPI.post(author, %{status: "A thread parent"})

      {:ok, reply} =
        CommonAPI.post(author, %{
          status: "A reply, not a root trend",
          in_reply_to_status_id: parent.id
        })

      Enum.each([sensitive, reply], fn activity ->
        {:ok, _} = CommonAPI.favorite(liker_one, activity.id)
        {:ok, _} = CommonAPI.favorite(liker_two, activity.id)
      end)

      assert Enum.any?(
               Pleroma.Web.ActivityPub.ActivityPub.fetch_public_activities(%{
                 type: ["Create"],
                 user: viewer,
                 limit: 500
               }),
               &(&1.id == trending.id)
             )

      response_conn =
        conn
        |> get("/api/v1/trends/statuses")

      assert %Pleroma.User{} = response_conn.assigns[:user]
      response = json_response_and_validate_schema(response_conn, 200)

      ids = Enum.map(response, & &1["id"])

      assert to_string(trending.id) in ids
      refute to_string(private.id) in ids
      refute to_string(sensitive.id) in ids
      refute to_string(reply.id) in ids
    end
  end
end

# end of trending_statuses_controller_test.exs
