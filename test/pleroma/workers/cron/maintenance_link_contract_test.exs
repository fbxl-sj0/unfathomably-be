# Unfathomably maintenance relationship contracts
# File: maintenance_link_contract_test.exs
# Purpose: Verify indexed native cleanup and preservation of unrelated links.
# Does not translate PHP polymorphic aliases into native object identifiers.

defmodule Pleroma.Workers.Cron.MaintenanceLinkContractTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Chat
  alias Pleroma.Chat.MessageReference
  alias Pleroma.Notification
  alias Pleroma.Repo

  test "reply, notification and chat object lookup indexes are present and valid" do
    names = [
      "objects_in_reply_to_index",
      "notifications_activity_id_index",
      "chat_message_references_object_id_chat_id_index",
      "objects_authority_reference_index"
    ]

    %{rows: rows} =
      Repo.query!(
        "SELECT indexrelid::regclass::text, indisvalid FROM pg_index WHERE indexrelid::regclass::text = ANY($1)",
        [names]
      )

    assert Map.new(rows, fn [name, valid] -> {name, valid} end) == Map.new(names, &{&1, true})
  end

  test "bulk activity notification cleanup preserves another activity's notifications" do
    activity = insert(:note_activity)
    other = insert(:note_activity)
    first = insert(:notification, activity: activity)
    second = insert(:notification, activity: activity)
    keep = insert(:notification, activity: other)
    assert {:ok, nil} = Notification.dismiss(activity)
    refute Repo.get(Notification, first.id)
    refute Repo.get(Notification, second.id)
    assert Repo.get(Notification, keep.id)
  end

  test "typed chat reference cleanup preserves unrelated references and object rows" do
    owner = insert(:user)
    recipient = insert(:user)
    chat = Repo.insert!(%Chat{user_id: owner.id, recipient: recipient.ap_id})
    removed_object = insert(:note)
    kept_object = insert(:note)

    removed =
      Repo.insert!(%MessageReference{
        chat_id: chat.id,
        object_id: removed_object.id,
        unread: true
      })

    keep =
      Repo.insert!(%MessageReference{chat_id: chat.id, object_id: kept_object.id, unread: true})

    assert {1, nil} = MessageReference.delete_for_object(removed_object)
    refute Repo.get(MessageReference, removed.id)
    assert Repo.get(MessageReference, keep.id)
    assert Repo.get!(Pleroma.Object, removed_object.id)
  end
end

# end of maintenance_link_contract_test.exs
