# Project: Unfathomably ActivityPub interaction reconciliation
# File: remote_like_state_test.exs
# Purpose: Verify bounded public evidence for reused native Like identifiers.
# Responsibilities: Check exact actor/target bindings and conservative failure.
# Does not contact remote peers or replace activity authentication tests.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.RemoteLikeStateTest do
  use ExUnit.Case, async: true

  alias Pleroma.Activity
  alias Pleroma.Web.ActivityPub.RemoteLikeState

  @actor "https://nodebb.example/uid/7"
  @object "https://local.example/objects/a!'()*"

  defp activity(actor \\ @actor) do
    %Activity{
      local: false,
      data: %{
        "type" => "Like",
        "actor" => actor,
        "object" => @object,
        "id" => actor <> "#activity/like/https%3A%2F%2Flocal.example%2Fobjects%2Fa!'()*"
      }
    }
  end

  defp voters(list, count \\ nil) do
    %{
      "showUpvotes" => true,
      "upvoteCount" => count || length(list),
      "upvoters" => list
    }
  end

  defp fetcher(votes, post \\ %{"pid" => @object, "deleted" => 0}) do
    fn url ->
      root = "https://nodebb.example/api/v3/posts/" <> URI.encode_www_form(@object)
      assert url in [root, root <> "/voters"]
      response = if url == root, do: post, else: votes
      {:ok, %{"status" => %{"code" => "ok"}, "response" => response}}
    end
  end

  test "identifies the exact native local voter without matching display names" do
    for uid <- [7, "7"] do
      votes = voters([%{"isLocal" => true, "uid" => uid, "username" => "renamed"}])
      assert RemoteLikeState.lookup(activity(), fetcher(votes)) == :liked
    end
  end

  test "presence in a partial public list still proves a current vote" do
    votes = voters([%{"isLocal" => true, "uid" => 7}], 40)
    assert RemoteLikeState.lookup(activity(), fetcher(votes)) == :liked
  end

  test "a complete empty list proves no current vote" do
    assert RemoteLikeState.lookup(activity(), fetcher(voters([]))) == :unliked
  end

  test "a different local voter with the same username is not the actor" do
    votes = voters([%{"isLocal" => true, "uid" => 8, "username" => "admin"}])
    assert RemoteLikeState.lookup(activity(), fetcher(votes)) == :unliked
  end

  test "remote voter IDs cannot impersonate the peer's local numeric ID" do
    votes = voters([%{"isLocal" => false, "uid" => "https://other.example/uid/7"}])
    assert RemoteLikeState.lookup(activity(), fetcher(votes)) == :unliked
  end

  test "absence from a partial or hidden list remains unknown" do
    votes = voters([%{"isLocal" => true, "uid" => 8}], 2)
    assert RemoteLikeState.lookup(activity(), fetcher(votes)) == :unknown

    assert RemoteLikeState.lookup(
             activity(),
             fetcher(Map.put(votes, "showUpvotes", false))
           ) == :unknown
  end

  test "malformed post or voter envelopes fail closed instead of raising" do
    for malformed <- [nil, false, 7, "post", [], ["pid"]] do
      assert RemoteLikeState.lookup(activity(), fetcher(voters([]), malformed)) == :unknown
      assert RemoteLikeState.lookup(activity(), fetcher(malformed)) == :unknown
    end
  end

  test "a mismatched or deleted native post cannot authorize a reaction" do
    votes = voters([%{"isLocal" => true, "uid" => 7}])

    for post <- [
          %{"pid" => "https://other.example/objects/a", "deleted" => 0},
          %{"pid" => @object, "deleted" => 1},
          %{"pid" => @object},
          %{"pid" => 12, "deleted" => 0}
        ] do
      assert RemoteLikeState.lookup(activity(), fetcher(votes, post)) == :unknown
    end
  end

  test "oversized or inconsistent voter lists fail closed" do
    local = %{"isLocal" => true, "uid" => 7}

    assert RemoteLikeState.lookup(activity(), fetcher(voters(List.duplicate(local, 201)))) ==
             :unknown

    assert RemoteLikeState.lookup(activity(), fetcher(voters([local], 0))) == :unknown
  end

  test "unidentifiable voters cannot prove absence" do
    for row <- [
          nil,
          "admin",
          %{},
          %{"isLocal" => true, "uid" => "07"},
          %{"isLocal" => false, "uid" => "7"}
        ] do
      assert RemoteLikeState.lookup(activity(), fetcher(voters([row]))) == :unknown
    end
  end

  test "unavailable, private, or unsuccessful native API responses remain unknown" do
    for result <- [
          {:error, :timeout},
          {:error, :forbidden},
          {:ok, %{"status" => %{"code" => "forbidden"}, "response" => %{}}}
        ] do
      assert RemoteLikeState.lookup(activity(), fn _ -> result end) == :unknown
    end
  end

  test "ordinary actors and nondefault origins never trigger the native probe" do
    for actor <- [
          "http://nodebb.example/uid/7",
          "https://nodebb.example:8443/uid/7",
          "https://nodebb.example/users/admin",
          "https://nodebb.example/uid/07",
          "https://nodebb.example/uid/7?key=x",
          "https://u@nodebb.example/uid/7",
          "https://nodebb.example/uid/9007199254740992"
        ] do
      assert RemoteLikeState.lookup(activity(actor), fn _ -> flunk("unexpected probe") end) ==
               :unknown
    end
  end

  test "a changed activity identifier is not the supported deterministic Like" do
    like = activity()
    like = %{like | data: Map.put(like.data, "id", @actor <> "#different")}
    assert RemoteLikeState.lookup(like, fn _ -> flunk("unexpected probe") end) == :unknown
  end

  test "local and non-Like activities never trigger a native probe" do
    like = activity()

    assert RemoteLikeState.lookup(%{like | local: true}, fn _ -> flunk("unexpected probe") end) ==
             :unknown

    assert RemoteLikeState.lookup(
             %{like | data: Map.put(like.data, "type", "Announce")},
             fn _ -> flunk("unexpected probe") end
           ) == :unknown
  end
end

# end of remote_like_state_test.exs
