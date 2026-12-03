# Project: Unfathomably CommonAPI
# File: group_reply_visibility_test.exs
# Purpose: Keep inherited reply privacy independent of group-feed preferences.
# Responsibilities: Persisted parent visibility and atom/string request coverage.
# This file does not test group membership, remote delivery or Bonfire ACL storage.

defmodule Pleroma.Web.CommonAPI.GroupReplyVisibilityTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  for visibility <- ["private", "direct", "local", "unlisted"],
      {key_style, flag} <- [
        {:atom, true},
        {:atom, "true"},
        {:string, true},
        {:string, "true"}
      ] do
    test "group-feed opt-in preserves #{visibility} parent privacy with #{key_style} keys and #{inspect(flag)}" do
      user = insert(:user)
      group = insert(:user, actor_type: "Group")

      {:ok, parent} =
        CommonAPI.post(user, %{status: "A restricted parent", visibility: unquote(visibility)})

      params =
        case unquote(key_style) do
          :atom -> %{group_id: group.id, group_timeline_visible: unquote(flag)}
          :string -> %{"group_id" => group.id, "group_timeline_visible" => unquote(flag)}
        end

      assert CommonAPI.get_visibility(params, parent, nil) ==
               {unquote(visibility), unquote(visibility)}
    end
  end

  for visibility <- ["private", "direct", "local", "unlisted"] do
    test "ordinary group defaults preserve #{visibility} parent privacy" do
      user = insert(:user)
      group = insert(:user, actor_type: "Group")

      {:ok, parent} =
        CommonAPI.post(user, %{status: "A restricted parent", visibility: unquote(visibility)})

      assert CommonAPI.get_visibility(%{group_ids: [group.id]}, parent, nil) ==
               {unquote(visibility), unquote(visibility)}
    end
  end

  test "a new group post can still opt into the public timeline with atom keys" do
    group = insert(:user, actor_type: "Group")

    assert CommonAPI.get_visibility(%{group_id: group.id, group_timeline_visible: true}, nil, nil) ==
             {"public", nil}
  end

  test "a new group post can still opt into the public timeline with string keys" do
    group = insert(:user, actor_type: "Group")

    assert CommonAPI.get_visibility(
             %{"group_id" => group.id, "group_timeline_visible" => "true"},
             nil,
             nil
           ) == {"public", nil}
  end

  test "explicit private visibility remains private despite a group-feed opt-in" do
    group = insert(:user, actor_type: "Group")

    assert CommonAPI.get_visibility(
             %{visibility: "private", group_id: group.id, group_timeline_visible: true},
             nil,
             nil
           ) == {"private", nil}
  end
end

# End of group_reply_visibility_test.exs.
