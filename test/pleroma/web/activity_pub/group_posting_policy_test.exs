# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: test/pleroma/web/activity_pub/group_posting_policy_test.exs
# Purpose: Verify inbound moderator-only group authorization.
# Responsibilities: Cover group target extraction, manager access, and
# compatibility for unrestricted groups and non-Create activity types.
# This file does not exercise HTTP signatures or remote network delivery.
defmodule Pleroma.Web.ActivityPub.GroupPostingPolicyTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.GroupMembership
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.GroupPostingPolicy

  describe "check/2" do
    test "rejects an unprivileged remote Create addressed to a restricted group" do
      group =
        insert(:user,
          actor_type: "Group",
          local: true,
          posting_restricted_to_mods: true
        )

      author = insert(:user, local: false)

      activity = %{
        "type" => "Create",
        "actor" => author.ap_id,
        "object" => %{
          "type" => "Page",
          "audience" => [group.ap_id]
        }
      }

      assert {:reject, {:group_posting_restricted, group_id}} =
               GroupPostingPolicy.check(activity, local: false, activity_actor: author)

      assert group_id == group.ap_id
    end

    test "accepts a remote owner or moderator for a restricted group" do
      group =
        insert(:user,
          actor_type: "Group",
          local: true,
          posting_restricted_to_mods: true
        )

      author = insert(:user, local: false)

      %GroupMembership{}
      |> GroupMembership.changeset(%{
        group_id: group.id,
        account_id: author.id,
        role: "moderator",
        state: "active"
      })
      |> Repo.insert!()

      activity = %{
        "type" => "Create",
        "actor" => author.ap_id,
        "object" => %{
          "type" => "Note",
          "cc" => [group.ap_id],
          "attributedTo" => [%{"type" => "Group", "id" => group.ap_id}]
        }
      }

      assert :ok = GroupPostingPolicy.check(activity, local: false, activity_actor: author)
    end

    test "does not restrict unrestricted groups or non-Create activities" do
      group = insert(:user, actor_type: "Group", local: true)
      author = insert(:user, local: false)

      assert :ok =
               GroupPostingPolicy.check(
                 %{"type" => "Create", "actor" => author.ap_id, "audience" => group.ap_id},
                 local: false,
                 activity_actor: author
               )

      assert :ok =
               GroupPostingPolicy.check(
                 %{"type" => "Like", "actor" => author.ap_id, "object" => group.ap_id},
                 local: false,
                 activity_actor: author
               )
    end
  end
end

# End of test/pleroma/web/activity_pub/group_posting_policy_test.exs.
