# Unfathomably group API regression coverage
# File: federated_group_join_idempotence_test.exs
# Purpose: Preserve remote membership when a client repeats Join.
# Owns relationship and publication assertions, not remote peer simulation.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.FederatedGroupJoinIdempotenceTest do
  use Pleroma.Web.ConnCase, async: false

  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User

  import Ecto.Query
  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)

    group =
      insert(:user,
        actor_type: "Group",
        local: false,
        nickname: "join-once@mastodon.example.org",
        ap_id: "http://mastodon.example.org/users/join-once",
        inbox: "http://mastodon.example.org/inbox"
      )

    {:ok, group: group}
  end

  setup do: oauth_access(["follow", "write:follows", "read:follows"])

  test "accepted compatibility memberships do not emit another Follow", context do
    assert_reused_membership(context, :follow_accept, true, false)
  end

  test "pending compatibility memberships do not emit another Follow", context do
    assert_reused_membership(context, :follow_pending, false, true)
  end

  test "a new join still emits its Follow and repeating it preserves that request", %{
    conn: conn,
    user: user,
    group: group
  } do
    for _ <- 1..2 do
      assert %{"member" => false, "requested" => true} =
               conn
               |> post("/api/v1/groups/#{group.id}/join")
               |> json_response(200)
    end

    assert User.get_follow_state(user, group) == :follow_pending
    assert follow_count(user, group) == 1
  end

  test "a rejected relationship can still be retried", %{conn: conn, user: user, group: group} do
    {:ok, _, _} = FollowingRelationship.update(user, group, :follow_pending)
    {:ok, _, _} = FollowingRelationship.update(user, group, :follow_reject)
    assert is_nil(FollowingRelationship.get(user, group))

    assert %{"member" => false, "requested" => true} =
             conn
             |> post("/api/v1/groups/#{group.id}/join")
             |> json_response(200)

    assert User.get_follow_state(user, group) == :follow_pending
    assert follow_count(user, group) == 1
  end

  defp assert_reused_membership(%{conn: conn, user: user, group: group}, state, member, requested) do
    {:ok, _, _} = FollowingRelationship.update(user, group, state)

    for _ <- 1..2 do
      response =
        conn
        |> post("/api/v1/groups/#{group.id}/join")
        |> json_response(200)

      assert response["member"] == member
      assert response["requested"] == requested
      assert User.get_follow_state(user, group) == state
    end

    # These compatibility relationships intentionally have no stored envelope.
    # Even there, another Join must not manufacture a fresh wire request.
    assert follow_count(user, group) == 0
  end

  defp follow_count(user, group) do
    Activity
    |> where([activity], activity.actor == ^user.ap_id)
    |> where([activity], fragment("?->>'type' = 'Follow'", activity.data))
    |> where([activity], fragment("?->>'object' = ?", activity.data, ^group.ap_id))
    |> Repo.aggregate(:count, :id)
  end
end

# end of federated_group_join_idempotence_test.exs
