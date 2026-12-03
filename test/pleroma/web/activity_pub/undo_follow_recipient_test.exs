# Unfathomably ActivityPub: undo_follow_recipient_test.exs
# Verify addressed-inbox routing for Follow withdrawals, without bypassing
# actor matching or fetching inbox-supplied references. Pipeline authorization
# and native wire delivery are covered by their integration suites.
defmodule Pleroma.Web.ActivityPub.UndoFollowRecipientTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.Utils

  import Pleroma.Factory

  require Pleroma.Constants

  setup do
    actor = insert(:user, local: false)
    recipient = insert(:user, actor_type: "Group")

    follow = %{
      "id" => actor.ap_id <> "/follows/1",
      "type" => "Follow",
      "actor" => actor.ap_id,
      "object" => recipient.ap_id
    }

    %{actor: actor, recipient: recipient, follow: follow}
  end

  test "routes a publicly addressed embedded Follow withdrawal", context do
    assert routed?(context, context.follow)
  end

  test "accepts actor and target represented by their IDs", context do
    follow =
      context.follow
      |> Map.put("actor", %{"id" => context.actor.ap_id})
      |> Map.put("object", %{"id" => context.recipient.ap_id})

    assert routed?(context, follow)
  end

  test "routes a stored Follow reference belonging to the sender", context do
    insert(:follow_activity, actor: context.actor.ap_id, data: context.follow)
    assert routed?(context, context.follow["id"])
  end

  test "routes an ID-only reference to a stored Follow", context do
    insert(:follow_activity, actor: context.actor.ap_id, data: context.follow)
    assert routed?(context, %{"id" => context.follow["id"]})
  end

  test "rejects a different embedded Follow actor", context do
    refute routed?(context, Map.put(context.follow, "actor", insert(:user).ap_id))
  end

  test "rejects a different embedded Follow target", context do
    refute routed?(context, Map.put(context.follow, "object", insert(:user).ap_id))
  end

  test "rejects missing and malformed embedded Follow fields", context do
    for field <- ["actor", "object"] do
      refute routed?(context, Map.delete(context.follow, field))
      refute routed?(context, Map.put(context.follow, field, []))
    end
  end

  test "rejects a stored Follow belonging to another sender", context do
    follow = Map.put(context.follow, "actor", insert(:user).ap_id)
    insert(:follow_activity, actor: follow["actor"], data: follow)
    refute routed?(context, follow["id"])
  end

  test "rejects a stored Follow to another target", context do
    follow = Map.put(context.follow, "object", insert(:user).ap_id)
    insert(:follow_activity, actor: context.actor.ap_id, data: follow)
    refute routed?(context, follow["id"])
  end

  test "does not treat other Undo objects as Follows", context do
    insert(:follow_activity, actor: context.actor.ap_id, data: context.follow)

    refute routed?(context, Map.put(context.follow, "type", "Like"))
    refute routed?(context, %{"id" => context.follow["id"], "type" => "Like"})
  end

  test "unknown and malformed references do not identify a recipient", context do
    for reference <- [context.follow["id"], %{"id" => nil}, nil, [], 42] do
      refute routed?(context, reference)
    end
  end

  defp routed?(%{actor: actor, recipient: recipient}, object) do
    Utils.recipient_in_message(recipient, actor, %{
      "type" => "Undo",
      "actor" => actor.ap_id,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [actor.follower_address],
      "object" => object
    })
  end
end

# end of undo_follow_recipient_test.exs
