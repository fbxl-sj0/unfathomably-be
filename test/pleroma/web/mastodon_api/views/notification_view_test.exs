# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: notification_view_test.exs
# Purpose: Test reader-specific notification rendering; does not deliver production events.

defmodule Pleroma.Web.MastodonAPI.NotificationViewTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Activity
  alias Pleroma.Bookmark
  alias Pleroma.BookmarkFolder
  alias Pleroma.Chat
  alias Pleroma.Chat.MessageReference
  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.ThreadMute
  alias Pleroma.User
  alias Pleroma.Web.AdminAPI.Report
  alias Pleroma.Web.AdminAPI.ReportView
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.CommonAPI.Utils
  alias Pleroma.Web.MastodonAPI.AccountView
  alias Pleroma.Web.MastodonAPI.NotificationView
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.PleromaAPI.Chat.MessageReferenceView
  alias Pleroma.Workers.PurgeExpiredActivity
  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    :ok
  end

  defp test_notifications_rendering(notifications, user, expected_result) do
    result = NotificationView.render("index.json", %{notifications: notifications, for: user})

    assert_group_keys(notifications, result)
    assert expected_result == without_group_keys(result)

    result =
      NotificationView.render("index.json", %{
        notifications: notifications,
        for: user,
        relationships: nil
      })

    assert_group_keys(notifications, result)
    assert expected_result == without_group_keys(result)
  end

  defp assert_group_keys(notifications, result) do
    expected_group_keys = Enum.map(notifications, &Notification.group_key/1)
    actual_group_keys = Enum.map(result, &Map.fetch!(&1, :group_key))

    assert expected_group_keys == actual_group_keys
  end

  defp without_group_keys(result) do
    Enum.map(result, &Map.delete(&1, :group_key))
  end

  test "notification pages batch viewer state and scheduled expirations" do
    reader = insert(:user)
    author = insert(:user)
    {:ok, saved} = CommonAPI.post(author, %{status: "first"})
    {:ok, other} = CommonAPI.post(author, %{status: "second"})
    {:ok, own} = CommonAPI.post(reader, %{status: "favourite target"})
    {:ok, permanent} = CommonAPI.post(reader, %{status: "without a deadline"})
    {:ok, favourite} = CommonAPI.favorite(author, own.id)
    {:ok, [reaction]} = Notification.create_notifications(favourite)
    {:ok, folder} = BookmarkFolder.create(reader.id, "Saved")
    {:ok, _} = Bookmark.create(reader.id, saved.id, folder.id)
    {:ok, _} = Bookmark.create(author.id, other.id)
    {:ok, _} = ThreadMute.add_mute(reader.id, saved.data["context"])
    {:ok, _} = ThreadMute.add_mute(author.id, other.data["context"])
    {:ok, _} = Bookmark.create(reader.id, own.id)
    {:ok, _} = ThreadMute.add_mute(reader.id, own.data["context"])

    deadline = DateTime.utc_now() |> DateTime.add(3601) |> DateTime.truncate(:second)

    for activity <- [saved, own] do
      {:ok, _} = PurgeExpiredActivity.enqueue(%{activity_id: activity.id}, scheduled_at: deadline)
    end

    permanent = Activity.get_by_id_with_object(permanent.id)

    notifications =
      for activity <- [saved, other, permanent] do
        insert(:notification, user: reader, activity: activity, type: "mention")
      end

    reference = make_ref()
    event = (Repo.config()[:telemetry_prefix] || [:pleroma, :repo]) ++ [:query]

    :ok =
      :telemetry.attach(reference, event, &__MODULE__.observe_reader_state/4, {self(), reference})

    try do
      [first, second, no_deadline, reaction_result] =
        NotificationView.render("index.json", %{
          notifications: notifications ++ [reaction],
          for: reader
        })

      folder_id = folder.id

      assert %{
               bookmarked: true,
               muted: true,
               pleroma: %{thread_muted: true, bookmark_folder: ^folder_id}
             } = first.status

      assert %{
               bookmarked: false,
               muted: false,
               pleroma: %{thread_muted: false, bookmark_folder: nil}
             } = second.status

      assert %{bookmarked: true, muted: true, pleroma: %{thread_muted: true}} =
               reaction_result.status

      assert DateTime.compare(reaction_result.status.pleroma.expires_at, deadline) == :eq
      assert first.status.pleroma.expires_at == nil
      assert no_deadline.status.pleroma.expires_at == nil
      assert_receive {^reference, :expiration_query}
      refute_received {^reference, :expiration_query}
      assert_reader_state_batch(reference)

      %{statuses: statuses} =
        NotificationView.render("grouped_index.json", %{
          notification_groups: Enum.map(notifications, &[&1]),
          for: reader
        })

      states =
        Map.new(statuses, fn status ->
          {status.id, {status.bookmarked, status.pleroma.thread_muted}}
        end)

      assert states == %{
               saved.id => {true, true},
               other.id => {false, false},
               permanent.id => {false, false}
             }

      assert Enum.all?(statuses, &is_nil(&1.pleroma.expires_at))
      assert_receive {^reference, :expiration_query}
      refute_received {^reference, :expiration_query}
      assert_reader_state_batch(reference)
    after
      :telemetry.detach(reference)
    end
  end

  def observe_reader_state(_event, _measurements, metadata, {owner, reference}) do
    if self() == owner do
      cond do
        metadata.source in ["bookmarks", "thread_mutes"] ->
          send(owner, {reference, :per_status_query})

        metadata.source == "oban_jobs" and String.contains?(metadata.query, "->>'activity_id'") ->
          send(owner, {reference, :expiration_query})

        String.contains?(metadata.query, ~s(LEFT OUTER JOIN "bookmarks")) and
            String.contains?(metadata.query, ~s(LEFT OUTER JOIN "thread_mutes")) ->
          send(owner, {reference, :batch_query})

        true ->
          :ok
      end
    end
  end

  defp assert_reader_state_batch(reference) do
    assert_receive {^reference, :batch_query}
    refute_received {^reference, :batch_query}
    refute_received {^reference, :per_status_query}
  end

  for object <- ["https://missing.example/participation", nil, %{"type" => "Join"}] do
    test "retains an accepted participation notification with a missing request #{inspect(object)}" do
      actor = insert(:user)
      reader = insert(:user)
      activity = insert(:note_activity)

      activity = %{
        activity
        | data:
            Map.merge(activity.data, %{
              "type" => "Accept",
              "actor" => actor.ap_id,
              "object" => unquote(Macro.escape(object))
            })
      }

      notification =
        build(:notification,
          type: "pleroma:participation_accepted",
          activity: activity,
          user: reader
        )

      result = NotificationView.render("show.json", %{notification: notification, for: reader})
      assert result.type == "pleroma:participation_accepted"
      assert result.account.id == actor.id
      assert Map.get(result, :status) == nil
      refute Map.has_key?(result, :participation_message)

      assert [%{type: "pleroma:participation_accepted"}] =
               NotificationView.render("index.json", %{notifications: [notification], for: reader})

      grouped =
        NotificationView.render("grouped_index.json", %{
          notifications: [notification],
          for: reader
        })

      assert grouped.statuses == []
      assert length(grouped.notification_groups) == 1
    end
  end

  test "participation notifications retain the request message and resolved status" do
    actor = insert(:user)
    reader = insert(:user)
    {:ok, event} = CommonAPI.post(actor, %{status: "Participation target"})
    request = insert(:note_activity)

    request =
      request
      |> Ecto.Changeset.change(
        data:
          Map.merge(request.data, %{
            "type" => "Join",
            "actor" => reader.ap_id,
            "object" => event.data["object"],
            "participationMessage" => "Please reserve a place"
          })
      )
      |> Repo.update!()

    accepted = insert(:note_activity)

    accepted = %{
      accepted
      | data:
          Map.merge(accepted.data, %{
            "type" => "Accept",
            "actor" => actor.ap_id,
            "object" => %{"id" => request.data["id"]}
          })
    }

    for {type, activity} <- [
          {"pleroma:participation_request", request},
          {"pleroma:participation_accepted", accepted}
        ] do
      notification = build(:notification, type: type, activity: activity, user: reader)
      result = NotificationView.render("show.json", %{notification: notification, for: reader})
      assert result.status.id == event.id
      assert result.participation_message == "Please reserve a place"

      grouped =
        NotificationView.render("grouped_index.json", %{
          notifications: [notification],
          for: reader
        })

      assert [%{id: id}] = grouped.statuses
      assert id == event.id
    end
  end

  test "ChatMessage notification" do
    user = insert(:user)
    recipient = insert(:user)
    {:ok, activity} = CommonAPI.post_chat_message(user, recipient, "what's up my dude")

    {:ok, [notification]} = Notification.create_notifications(activity)

    object = Object.normalize(activity, fetch: false)
    chat = Chat.get(recipient.id, user.ap_id)

    cm_ref = MessageReference.for_chat_and_object(chat, object)

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: false, is_muted: false},
      type: "pleroma:chat_mention",
      account: AccountView.render("show.json", %{user: user, for: recipient}),
      chat_message: MessageReferenceView.render("show.json", %{chat_message_reference: cm_ref}),
      created_at: Utils.to_masto_date(notification.inserted_at)
    }

    test_notifications_rendering([notification], recipient, [expected])
  end

  test "Mention notification" do
    user = insert(:user)
    mentioned_user = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "hey @#{mentioned_user.nickname}"})
    {:ok, [notification]} = Notification.create_notifications(activity)
    user = User.get_cached_by_id(user.id)

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: false, is_muted: false},
      type: "mention",
      account:
        AccountView.render("show.json", %{
          user: user,
          for: mentioned_user
        }),
      status: StatusView.render("show.json", %{activity: activity, for: mentioned_user}),
      created_at: Utils.to_masto_date(notification.inserted_at)
    }

    test_notifications_rendering([notification], mentioned_user, [expected])
  end

  test "Favourite notification" do
    user = insert(:user)
    another_user = insert(:user)
    {:ok, create_activity} = CommonAPI.post(user, %{status: "hey"})
    {:ok, favorite_activity} = CommonAPI.favorite(another_user, create_activity.id)
    {:ok, [notification]} = Notification.create_notifications(favorite_activity)
    create_activity = Activity.get_by_id(create_activity.id)

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: false, is_muted: false},
      type: "favourite",
      account: AccountView.render("show.json", %{user: another_user, for: user}),
      status: StatusView.render("show.json", %{activity: create_activity, for: user}),
      created_at: Utils.to_masto_date(notification.inserted_at)
    }

    test_notifications_rendering([notification], user, [expected])
  end

  test "Reblog notification" do
    user = insert(:user)
    another_user = insert(:user)
    {:ok, create_activity} = CommonAPI.post(user, %{status: "hey"})
    {:ok, reblog_activity} = CommonAPI.repeat(create_activity.id, another_user)
    {:ok, [notification]} = Notification.create_notifications(reblog_activity)
    reblog_activity = Activity.get_by_id(create_activity.id)

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: false, is_muted: false},
      type: "reblog",
      account: AccountView.render("show.json", %{user: another_user, for: user}),
      status: StatusView.render("show.json", %{activity: reblog_activity, for: user}),
      created_at: Utils.to_masto_date(notification.inserted_at)
    }

    test_notifications_rendering([notification], user, [expected])
  end

  test "Follow notification" do
    follower = insert(:user)
    followed = insert(:user)
    {:ok, follower, followed, _activity} = CommonAPI.follow(follower, followed)
    notification = Notification |> Repo.get_by!(user_id: followed.id) |> Repo.preload(:activity)

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: false, is_muted: false},
      type: "follow",
      account: AccountView.render("show.json", %{user: follower, for: followed}),
      created_at: Utils.to_masto_date(notification.inserted_at)
    }

    test_notifications_rendering([notification], followed, [expected])

    User.perform(:delete, follower)
    refute Repo.get_by(Notification, user_id: followed.id)
  end

  @tag :erratic
  test "Move notification" do
    old_user = insert(:user)
    new_user = insert(:user, also_known_as: [old_user.ap_id])
    follower = insert(:user)

    User.follow(follower, old_user)
    Pleroma.Web.ActivityPub.ActivityPub.move(old_user, new_user)
    Pleroma.Tests.ObanHelpers.perform_all()

    old_user = refresh_record(old_user)
    new_user = refresh_record(new_user)

    [notification] = Notification.for_user(follower)

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: false, is_muted: false},
      type: "move",
      account: AccountView.render("show.json", %{user: old_user, for: follower}),
      target: AccountView.render("show.json", %{user: new_user, for: follower}),
      created_at: Utils.to_masto_date(notification.inserted_at)
    }

    test_notifications_rendering([notification], follower, [expected])
  end

  test "EmojiReact notification" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "#cofe"})
    {:ok, _activity} = CommonAPI.react_with_emoji(activity.id, other_user, "☕")

    activity = Repo.get(Activity, activity.id)

    [notification] = Notification.for_user(user)

    assert notification

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: false, is_muted: false},
      type: "pleroma:emoji_reaction",
      emoji: "☕",
      account: AccountView.render("show.json", %{user: other_user, for: user}),
      status: StatusView.render("show.json", %{activity: activity, for: user}),
      created_at: Utils.to_masto_date(notification.inserted_at),
      emoji_url: nil
    }

    test_notifications_rendering([notification], user, [expected])
  end

  test "EmojiReact custom emoji notification" do
    # Emoji loading is runtime-configurable. This test owns its fixture flag,
    # rather than relying on another test or application startup to set it.
    previous_loader = Application.get_env(:pleroma, Pleroma.Emoji.Loader, [])

    Application.put_env(
      :pleroma,
      Pleroma.Emoji.Loader,
      Keyword.put(previous_loader, :test_emoji, true)
    )

    Pleroma.Emoji.reload()

    on_exit(fn ->
      Application.put_env(:pleroma, Pleroma.Emoji.Loader, previous_loader)
      Pleroma.Emoji.reload()
    end)

    user = insert(:user)
    other_user = insert(:user)

    note =
      insert(:note,
        user: user,
        data: %{
          "reactions" => [
            ["👍", [user.ap_id], nil],
            ["external_emoji", [user.ap_id], "https://example.com/emoji.png"]
          ]
        }
      )

    activity = insert(:note_activity, note: note, user: user)

    {:ok, _activity} = CommonAPI.react_with_emoji(activity.id, other_user, "external_emoji")

    activity = Repo.get(Activity, activity.id)

    [notification] = Notification.for_user(user)

    assert notification

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: false, is_muted: false},
      type: "pleroma:emoji_reaction",
      emoji: ":external_emoji:",
      account: AccountView.render("show.json", %{user: other_user, for: user}),
      status: StatusView.render("show.json", %{activity: activity, for: user}),
      created_at: Utils.to_masto_date(notification.inserted_at),
      emoji_url: "https://example.com/emoji.png"
    }

    test_notifications_rendering([notification], user, [expected])
  end

  test "Poll notification" do
    user = insert(:user)
    activity = insert(:question_activity, user: user)
    {:ok, [notification]} = Notification.create_poll_notifications(activity)

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: false, is_muted: false},
      type: "poll",
      account:
        AccountView.render("show.json", %{
          user: user,
          for: user
        }),
      status: StatusView.render("show.json", %{activity: activity, for: user}),
      created_at: Utils.to_masto_date(notification.inserted_at)
    }

    test_notifications_rendering([notification], user, [expected])
  end

  test "Report notification" do
    clear_config([:instance, :moderator_privileges], [:reports_manage_reports])

    reporting_user = insert(:user)
    reported_user = insert(:user)
    moderator_user = insert(:user, is_moderator: true)

    {:ok, activity} = CommonAPI.report(reporting_user, %{account_id: reported_user.id})
    {:ok, [notification]} = Notification.create_notifications(activity)

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: false, is_muted: false},
      type: "pleroma:report",
      account: AccountView.render("show.json", %{user: reporting_user, for: moderator_user}),
      created_at: Utils.to_masto_date(notification.inserted_at),
      report:
        ReportView.render(
          "show.json",
          Map.put(Report.extract_report_info(activity), :for, moderator_user)
        )
    }

    test_notifications_rendering([notification], moderator_user, [expected])
  end

  test "Edit notification" do
    user = insert(:user)
    repeat_user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "mew"})
    {:ok, _} = CommonAPI.repeat(activity.id, repeat_user)
    {:ok, update} = CommonAPI.update(user, activity, %{status: "mew mew"})

    user = Pleroma.User.get_by_ap_id(user.ap_id)
    activity = Pleroma.Activity.normalize(activity)
    update = Pleroma.Activity.normalize(update)

    {:ok, [notification]} = Notification.create_notifications(update)

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: false, is_muted: false},
      type: "update",
      account: AccountView.render("show.json", %{user: user, for: repeat_user}),
      created_at: Utils.to_masto_date(notification.inserted_at),
      status: StatusView.render("show.json", %{activity: activity, for: repeat_user})
    }

    test_notifications_rendering([notification], repeat_user, [expected])
  end

  test "muted notification" do
    user = insert(:user)
    another_user = insert(:user)

    {:ok, _} = Pleroma.UserRelationship.create_mute(user, another_user)
    {:ok, create_activity} = CommonAPI.post(user, %{status: "hey"})
    {:ok, favorite_activity} = CommonAPI.favorite(another_user, create_activity.id)
    {:ok, [notification]} = Notification.create_notifications(favorite_activity)
    create_activity = Activity.get_by_id(create_activity.id)

    expected = %{
      id: to_string(notification.id),
      pleroma: %{is_seen: true, is_muted: true},
      type: "favourite",
      account: AccountView.render("show.json", %{user: another_user, for: user}),
      status: StatusView.render("show.json", %{activity: create_activity, for: user}),
      created_at: Utils.to_masto_date(notification.inserted_at)
    }

    test_notifications_rendering([notification], user, [expected])
  end
end

# end of notification_view_test.exs
