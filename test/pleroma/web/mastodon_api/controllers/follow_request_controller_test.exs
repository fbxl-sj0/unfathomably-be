# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: follow_request_controller_test.exs, Unfathomably request regressions.
# FollowRequestControllerTest covers pending-only request decisions and stale
# requests. Federation delivery is exercised through the normal local pipeline.
defmodule Pleroma.Web.MastodonAPI.FollowRequestControllerTest do
  use Pleroma.Web.ConnCase, async: true

  alias Pleroma.Activity
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.CommonAPI

  import Ecto.Query
  import Pleroma.Factory

  defp extract_next_link_header(header) do
    [_, next_link] = Regex.run(~r{<(?<next_link>.*)>; rel="next"}, header)
    next_link
  end

  describe "locked accounts" do
    setup do
      user = insert(:user, is_locked: true)
      %{conn: conn} = oauth_access(["follow"], user: user)
      %{user: user, conn: conn}
    end

    test "/api/v1/follow_requests works", %{user: user, conn: conn} do
      other_user = insert(:user)

      {:ok, _, _, _activity} = CommonAPI.follow(other_user, user)
      {:ok, other_user, user} = User.follow(other_user, user, :follow_pending)

      assert User.following?(other_user, user) == false

      conn = get(conn, "/api/v1/follow_requests")

      assert [relationship] = json_response_and_validate_schema(conn, 200)
      assert to_string(other_user.id) == relationship["id"]
    end

    test "/api/v1/follow_requests paginates", %{user: user, conn: conn} do
      for _ <- 1..21 do
        other_user = insert(:user)
        {:ok, _, _, _activity} = CommonAPI.follow(other_user, user)
        {:ok, _other_user, _user} = User.follow(other_user, user, :follow_pending)
      end

      conn = get(conn, "/api/v1/follow_requests")

      assert length(json_response_and_validate_schema(conn, 200)) == 20
      assert [link_header] = get_resp_header(conn, "link")
      assert link_header =~ "rel=\"next\""

      next_link = extract_next_link_header(link_header)
      assert next_link =~ "/api/v1/follow_requests"

      conn = get(conn, next_link)
      assert length(json_response_and_validate_schema(conn, 200)) == 1
    end

    test "/api/v1/follow_requests/:id/authorize works", %{user: user, conn: conn} do
      other_user = insert(:user)

      {:ok, _, _, _activity} = CommonAPI.follow(other_user, user)
      {:ok, other_user, user} = User.follow(other_user, user, :follow_pending)

      user = User.get_cached_by_id(user.id)
      other_user = User.get_cached_by_id(other_user.id)

      assert User.following?(other_user, user) == false

      conn = post(conn, "/api/v1/follow_requests/#{other_user.id}/authorize")

      assert relationship = json_response_and_validate_schema(conn, 200)
      assert to_string(other_user.id) == relationship["id"]

      user = User.get_cached_by_id(user.id)
      other_user = User.get_cached_by_id(other_user.id)

      assert User.following?(other_user, user) == true
    end

    test "/api/v1/follow_requests/:id/reject works", %{user: user, conn: conn} do
      other_user = insert(:user)

      {:ok, _, _, _activity} = CommonAPI.follow(other_user, user)

      user = User.get_cached_by_id(user.id)

      conn = post(conn, "/api/v1/follow_requests/#{other_user.id}/reject")

      assert relationship = json_response_and_validate_schema(conn, 200)
      assert to_string(other_user.id) == relationship["id"]

      user = User.get_cached_by_id(user.id)
      other_user = User.get_cached_by_id(other_user.id)

      assert User.following?(other_user, user) == false
    end

    test "/api/v1/follow_requests/:id/reject clears requests without a Follow activity", %{
      user: user,
      conn: conn
    } do
      other_user = insert(:user)
      {:ok, _, _} = User.follow(other_user, user, :follow_pending)

      assert User.get_follow_state(other_user, user) == :follow_pending

      conn = post(conn, "/api/v1/follow_requests/#{other_user.id}/reject")

      assert relationship = json_response_and_validate_schema(conn, 200)
      assert relationship["id"] == to_string(other_user.id)
      assert User.get_follow_state(other_user, user) == nil
    end

    test "/api/v1/follow_requests/:id/reject is idempotent", %{user: user, conn: conn} do
      other_user = insert(:user)
      {:ok, _, _, _activity} = CommonAPI.follow(other_user, user)

      conn = post(conn, "/api/v1/follow_requests/#{other_user.id}/reject")
      assert json_response_and_validate_schema(conn, 200)

      %{conn: repeat_conn} = oauth_access(["follow"], user: user)
      repeat_conn = post(repeat_conn, "/api/v1/follow_requests/#{other_user.id}/reject")

      assert relationship = json_response_and_validate_schema(repeat_conn, 200)
      assert relationship["id"] == to_string(other_user.id)
      assert User.get_follow_state(other_user, user) == nil
    end

    test "a stale rejection preserves an accepted follower", %{user: user, conn: conn} do
      follower = insert(:user)
      {:ok, _, _, _} = CommonAPI.follow(follower, user)
      {:ok, _} = CommonAPI.accept_follow_request(follower, user)
      responses = response_count(user)

      conn = post(conn, "/api/v1/follow_requests/#{follower.id}/reject")

      assert json_response_and_validate_schema(conn, 200)["followed_by"]
      assert User.get_follow_state(follower, user) == :follow_accept
      assert response_count(user) == responses
    end

    test "explicit follower removal still removes an accepted follower", %{
      user: user,
      conn: conn
    } do
      follower = insert(:user)
      {:ok, _, _, _} = CommonAPI.follow(follower, user)
      {:ok, _} = CommonAPI.accept_follow_request(follower, user)

      conn = post(conn, "/api/v1/accounts/#{follower.id}/remove_from_followers")

      assert json_response_and_validate_schema(conn, 200)
      assert User.get_follow_state(follower, user) == nil
    end

    test "repeated approval does not publish another response", %{user: user, conn: conn} do
      follower = insert(:user)
      {:ok, _, _, _} = CommonAPI.follow(follower, user)
      {:ok, _} = CommonAPI.accept_follow_request(follower, user)
      responses = response_count(user)

      conn = post(conn, "/api/v1/follow_requests/#{follower.id}/authorize")

      assert json_response_and_validate_schema(conn, 200)["followed_by"]
      assert response_count(user) == responses
    end

    test "approval after rejection is harmless", %{user: user, conn: conn} do
      follower = insert(:user)
      {:ok, _, _, _} = CommonAPI.follow(follower, user)
      {:ok, _} = CommonAPI.reject_follow_request(follower, user)
      responses = response_count(user)

      conn = post(conn, "/api/v1/follow_requests/#{follower.id}/authorize")

      refute json_response_and_validate_schema(conn, 200)["followed_by"]
      assert User.get_follow_state(follower, user) == nil
      assert response_count(user) == responses
    end

    test "a pending compatibility request without a Follow returns a client error", %{
      user: user,
      conn: conn
    } do
      follower = insert(:user)
      {:ok, _, _} = User.follow(follower, user, :follow_pending)

      conn = post(conn, "/api/v1/follow_requests/#{follower.id}/authorize")

      assert json_response(conn, 403)["error"] == "Follow request not found"
      assert User.get_follow_state(follower, user) == :follow_pending
    end

    test "the pipeline rechecks pending state before persisting a stale rejection", %{
      user: user
    } do
      follower = insert(:user)
      {:ok, _, _, follow} = CommonAPI.follow(follower, user)
      {:ok, reject, _} = Builder.reject(user, follow)
      {:ok, _} = CommonAPI.accept_follow_request(follower, user)

      assert {:error, :follow_request_already_handled} =
               Pipeline.common_pipeline(reject, local: true, follow_request_only: true)

      assert Activity.get_by_ap_id(reject["id"]) == nil
      assert User.get_follow_state(follower, user) == :follow_accept
    end

    test "the pipeline does not persist an approval after the request was removed", %{
      user: user
    } do
      follower = insert(:user)
      {:ok, _, _, follow} = CommonAPI.follow(follower, user)
      {:ok, accept, _} = Builder.accept(user, follow)
      {:ok, _} = CommonAPI.reject_follow_request(follower, user)

      assert {:error, :follow_request_already_handled} =
               Pipeline.common_pipeline(accept, local: true, follow_request_only: true)

      assert Activity.get_by_ap_id(accept["id"]) == nil
      assert User.get_follow_state(follower, user) == nil
    end

    test "successful decisions do not leak the private request flag", %{user: user} do
      follower = insert(:user)
      {:ok, _, _, follow} = CommonAPI.follow(follower, user)
      {:ok, accept, _} = Builder.accept(user, follow)

      assert {:ok, %Activity{}, meta} =
               Pipeline.common_pipeline(accept, local: true, follow_request_only: true)

      refute Keyword.has_key?(meta, :follow_request_only)
      assert User.get_follow_state(follower, user) == :follow_accept
    end
  end

  defp response_count(user) do
    Activity
    |> where([activity], activity.actor == ^user.ap_id)
    |> where([activity], fragment("?->>'type' IN ('Accept', 'Reject')", activity.data))
    |> Repo.aggregate(:count, :id)
  end
end

# End of follow_request_controller_test.exs.
