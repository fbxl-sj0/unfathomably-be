# Project: Unfathomably backend
# File: test/pleroma/group_vote_settings_remote_test.exs
# Purpose: Verify Lemmy vote settings received on remote Group actors.
# Responsibilities: Check wire-value mapping, defaults, and fail-closed parsing.
# This file intentionally does not exercise HTTP, federation delivery, or Repo.

defmodule Pleroma.GroupVoteSettingsRemoteTest do
  use ExUnit.Case, async: true

  alias Pleroma.GroupVotePolicy
  alias Pleroma.GroupVoteSettings
  alias Pleroma.User

  test "maps Lemmy Group vote settings into the shared vote policy" do
    group = %User{
      local: false,
      actor_type: "Group",
      actor_extensions: %{
        "postUpvotes" => "Disable",
        "postDownvotes" => "Local",
        "commentUpvotes" => "Subscribed",
        "commentDownvotes" => "All"
      }
    }

    settings = GroupVoteSettings.get(group)

    assert settings.post_upvotes == "disabled"
    assert settings.post_downvotes == "local"
    assert settings.comment_upvotes == "subscribed"
    assert settings.comment_downvotes == "all"

    refute GroupVotePolicy.allows_vote?(settings, :post, :upvote, true, true)
    assert GroupVotePolicy.allows_vote?(settings, :post, :downvote, true, false)
    refute GroupVotePolicy.allows_vote?(settings, :post, :downvote, false, true)
    assert GroupVotePolicy.allows_vote?(settings, :comment, :upvote, false, true)
    refute GroupVotePolicy.allows_vote?(settings, :comment, :upvote, true, false)
    assert GroupVotePolicy.allows_vote?(settings, :comment, :downvote, false, false)
  end

  test "defaults missing remote settings to All and rejects unknown values" do
    defaults =
      GroupVoteSettings.get(%User{local: false, actor_type: "Group", actor_extensions: %{}})

    assert defaults.post_upvotes == "all"
    assert defaults.post_downvotes == "all"
    assert defaults.comment_upvotes == "all"
    assert defaults.comment_downvotes == "all"

    malformed =
      GroupVoteSettings.get(%User{
        local: false,
        actor_type: "Group",
        actor_extensions: %{"postUpvotes" => "FutureMode"}
      })

    refute GroupVotePolicy.allows_vote?(malformed, :post, :upvote, true, true)
  end
end

# end of test/pleroma/group_vote_settings_remote_test.exs
