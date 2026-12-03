# Project: Unfathomably ActivityPub relationship collections
# File: relationship_owner_contract_test.exs
# Purpose: Use authenticated account identity across cached profile snapshots.
# Responsibilities: Owner access, denied enumeration and counter privacy.
# This file does not override follow visibility or create federation traffic.

defmodule Pleroma.Web.ActivityPub.RelationshipOwnerContractTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Web.ActivityPub.ActivityPubController
  alias Pleroma.Web.ActivityPub.UserView

  setup do
    owner =
      insert(:user,
        hide_follows: true,
        hide_followers: true,
        hide_follows_count: true,
        hide_followers_count: true
      )

    member = insert(:user)
    Fixture.follow(owner, member)
    Fixture.follow(member, owner)

    %{
      owner: owner,
      member: member,
      viewer: insert(:user),
      snapshot: %{owner | name: "Earlier token snapshot", follower_count: 99}
    }
  end

  for {action, template} <- [{:followers, "followers.json"}, {:following, "following.json"}] do
    test "#{action} root recognizes the owner despite changed profile fields", context do
      rendered = UserView.render(unquote(template), %{user: context.owner, for: context.snapshot})
      assert context.member.ap_id in rendered["results"]
      assert rendered["totalItems"] == 1
    end

    test "#{action} root does not reveal hidden entries to another account", context do
      rendered = UserView.render(unquote(template), %{user: context.owner, for: context.viewer})
      assert rendered["results"] == []
      assert rendered["totalItems"] in [nil, 0]
    end

    test "#{action} root does not reveal hidden entries anonymously", context do
      rendered = UserView.render(unquote(template), %{user: context.owner, for: nil})
      assert rendered["results"] == []
      assert rendered["totalItems"] in [nil, 0]
    end

    test "#{action} page retains authenticated owner access with a stale snapshot", context do
      conn =
        apply(ActivityPubController, unquote(action), [
          Fixture.conn(context.snapshot, UserView),
          %{"nickname" => context.owner.nickname, "page" => "1"}
        ])

      assert conn.status == 200
      assert context.member.ap_id in Jason.decode!(conn.resp_body)["orderedItems"]
    end

    test "#{action} page still refuses another authenticated account", context do
      conn =
        apply(ActivityPubController, unquote(action), [
          Fixture.conn(context.viewer, UserView),
          %{"nickname" => context.owner.nickname, "page" => "1"}
        ])

      assert conn.status == 403
    end
  end
end

# End of relationship_owner_contract_test.exs.
