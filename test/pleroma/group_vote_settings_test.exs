# Project: Unfathomably backend
# File: test/pleroma/group_vote_settings_test.exs
# Purpose: Verify local group vote policy persistence and defaults.
# Responsibilities:
#   - prove existing groups retain the all-votes default
#   - reject invalid policy modes and remote/non-group writes
# This file intentionally does not test HTTP or ActivityPub enforcement.

defmodule Pleroma.GroupVoteSettingsTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.GroupVoteSettings

  test "missing settings preserve the current all-votes behavior" do
    group = insert(:user, actor_type: "Group", local: true)

    assert %GroupVoteSettings{
             post_upvotes: "all",
             post_downvotes: "all",
             comment_upvotes: "all",
             comment_downvotes: "all"
           } = GroupVoteSettings.get(group)
  end

  test "settings are persisted independently for each local group" do
    group = insert(:user, actor_type: "Group", local: true)

    assert {:ok, %GroupVoteSettings{} = settings} =
             GroupVoteSettings.update(group, %{
               "post_upvotes" => "local",
               "post_downvotes" => "disabled",
               "comment_upvotes" => "subscribed",
               "comment_downvotes" => "all"
             })

    assert %GroupVoteSettings{
             post_upvotes: "local",
             post_downvotes: "disabled",
             comment_upvotes: "subscribed",
             comment_downvotes: "all"
           } = GroupVoteSettings.get(group)

    assert {:ok, _settings} =
             GroupVoteSettings.update(group, %{"comment_downvotes" => "disabled"})

    assert %GroupVoteSettings{
             post_upvotes: "local",
             post_downvotes: "disabled",
             comment_upvotes: "subscribed",
             comment_downvotes: "disabled"
           } = GroupVoteSettings.get(group)

    assert {:ok, _settings} = GroupVoteSettings.update(group, %{"post_upvotes" => "all"})

    assert %GroupVoteSettings{
             post_upvotes: "all",
             post_downvotes: "disabled",
             comment_upvotes: "subscribed",
             comment_downvotes: "disabled"
           } = GroupVoteSettings.get(group)

    assert settings.group_id == group.id
  end

  test "request attributes cannot redirect a policy update to another group" do
    group = insert(:user, actor_type: "Group", local: true)
    other_group = insert(:user, actor_type: "Group", local: true)

    assert {:ok, _settings} =
             GroupVoteSettings.update(group, %{
               "group_id" => other_group.id,
               "post_upvotes" => "local"
             })

    assert GroupVoteSettings.get(group).post_upvotes == "local"
    assert GroupVoteSettings.get(other_group).post_upvotes == "all"
  end

  test "invalid modes and non-local groups cannot change vote settings" do
    local_group = insert(:user, actor_type: "Group", local: true)
    remote_group = insert(:user, actor_type: "Group", local: false)

    assert {:error, changeset} =
             GroupVoteSettings.update(local_group, %{"post_upvotes" => "friends"})

    assert "is invalid" in errors_on(changeset).post_upvotes

    assert {:error, :not_local_group} =
             GroupVoteSettings.update(remote_group, %{"post_upvotes" => "local"})

    assert {:error, :not_local_group} =
             GroupVoteSettings.update(insert(:user), %{"post_upvotes" => "local"})
  end
end

# end of test/pleroma/group_vote_settings_test.exs
