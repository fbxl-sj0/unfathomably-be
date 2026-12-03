# Unfathomably conversation visibility
# File: visible_inbox_contract_test.exs
# Purpose: Keep inbox pages, counts and live events on the same visibility policy.
# Responsibilities: Exercise deletion, blocking, pagination and service-alarm DMs.
# Does not connect to peers or create production messages.

defmodule Pleroma.Conversation.VisibleInboxContractTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Conversation
  alias Pleroma.Conversation.Participation
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.StreamerView

  import Pleroma.Factory

  defp message(sender, recipient) do
    {:ok, activity} =
      CommonAPI.post(sender, %{
        status: "Private fixture @#{recipient.nickname}",
        visibility: "direct"
      })

    conversation = Conversation.get_for_ap_id(activity.data["context"])
    participation = Participation.for_user_and_conversation(recipient, conversation)
    {activity, participation}
  end

  defp query_count(user) do
    %{count: count} = user |> Participation.unread_conversation_count_for_user() |> Repo.one!()
    count
  end

  test "deleting the only message removes its unread badge and live projection" do
    sender = insert(:user)
    recipient = insert(:user)
    {activity, participation} = message(sender, recipient)
    assert Participation.unread_count(recipient) == 1

    assert {:ok, _} = CommonAPI.delete(activity.id, sender)
    assert Repo.get(Participation, participation.id)
    assert Participation.for_user_with_last_activity_id(recipient) == []
    assert Participation.unread_count(recipient) == 0
    assert query_count(recipient) == 0

    assert StreamerView.render("conversation.json", participation, "direct:#{recipient.id}") ==
             nil
  end

  test "hidden recent threads cannot consume an inbox page" do
    recipient = insert(:user)
    sender = insert(:user)
    {visible, visible_participation} = message(sender, recipient)
    {deleted, deleted_participation} = message(sender, recipient)
    assert {:ok, _} = CommonAPI.delete(deleted.id, sender)

    Repo.update!(
      Ecto.Changeset.change(deleted_participation,
        updated_at: NaiveDateTime.add(visible_participation.updated_at, 60)
      )
    )

    assert [participation] =
             Participation.for_user_with_last_activity_id(recipient, %{"limit" => 1})

    assert participation.last_activity_id == visible.id
    assert Participation.unread_count(recipient) == 1
  end

  test "an unread hidden conversation cannot reappear through its aggregate or stream" do
    sender = insert(:user)
    recipient = insert(:user)
    {_activity, participation} = message(sender, recipient)
    assert {:ok, _} = Pleroma.User.block(recipient, sender)
    assert {:ok, participation} = Participation.mark_as_unread(participation)

    assert Participation.for_user_with_last_activity_id(recipient) == []
    assert Participation.unread_count(recipient) == 0
    assert query_count(recipient) == 0

    assert StreamerView.render("conversation.json", participation, "direct:#{recipient.id}") ==
             nil
  end

  test "service and invisible alarm senders remain visible in private conversations" do
    sender = insert(:user, actor_type: "Service", invisible: true)
    recipient = insert(:user)
    {activity, participation} = message(sender, recipient)

    assert [shown] = Participation.for_user_with_last_activity_id(recipient)
    assert shown.last_activity_id == activity.id
    assert Participation.unread_count(recipient) == 1
    assert query_count(recipient) == 1
    event = StreamerView.render("conversation.json", participation, "direct:#{recipient.id}")
    assert %{"event" => "conversation"} = Jason.decode!(event)
  end

  test "replies do not multiply the unread count and the latest visible message wins" do
    sender = insert(:user)
    recipient = insert(:user)
    {first, _participation} = message(sender, recipient)

    {:ok, reply} =
      CommonAPI.post(sender, %{
        status: "Reply @#{recipient.nickname}",
        visibility: "direct",
        in_reply_to_status_id: first.id
      })

    assert [shown] = Participation.for_user_with_last_activity_id(recipient)
    assert shown.last_activity_id == reply.id
    assert Participation.unread_count(recipient) == 1
    assert query_count(recipient) == 1

    assert {:ok, _} = CommonAPI.delete(reply.id, sender)
    assert [shown] = Participation.for_user_with_last_activity_id(recipient)
    assert shown.last_activity_id == first.id
    assert Participation.unread_count(recipient) == 1
  end

  test "a participation's live projection cannot be read as another recipient" do
    sender = insert(:user)
    recipient = insert(:user)
    stranger = insert(:user)
    {_activity, participation} = message(sender, recipient)
    assert Participation.latest_visible_activity_id(participation, stranger) == nil
    assert Participation.unread_count(stranger) == 0
  end
end

# end of visible_inbox_contract_test.exs
