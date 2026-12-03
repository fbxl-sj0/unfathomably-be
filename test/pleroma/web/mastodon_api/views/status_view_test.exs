# Unfathomably BE
# File: status_view_test.exs
# Purpose: Qualify current API authority and workflow contracts.
# Responsibilities: Private fixtures and explicit security regressions.
# Does not bypass privacy checks or operate on production test data.

# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.StatusViewTest do
  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo

  @moduletag capture_log: true

  alias Pleroma.Activity
  alias Pleroma.Bookmark
  alias Pleroma.Conversation.Participation
  alias Pleroma.HTML
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.ThreadMute
  alias Pleroma.UnstubbedConfigMock, as: ConfigMock
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.AccountView
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.RichMedia.Card

  import Mox
  import Mock, only: [mock_modules: 1, with_mock: 4]
  import OpenApiSpex.TestAssertions
  import Pleroma.Factory
  import Tesla.Mock

  require Pleroma.Constants

  setup do
    mock(fn env -> apply(HttpRequestMock, :request, [env]) end)
    clear_config([:instance, :federating], true)
    :ok
  end

  test "an index page renders the same author once for its reader" do
    author = insert(:user)
    {:ok, first} = CommonAPI.post(author, %{status: "First"})
    {:ok, second} = CommonAPI.post(author, %{status: "Second"})
    {:ok, private} = CommonAPI.post(author, %{status: "Private", visibility: "private"})

    with_mock AccountView, [:passthrough],
      render: fn template, assigns -> :meck.passthrough([template, assigns]) end do
      assert [%{id: first_id, account: account}, %{id: second_id, account: second_account}] =
               StatusView.render("index.json", %{
                 activities: [first, private, second],
                 as: :activity
               })

      assert first_id == first.id
      assert second_id == second.id
      assert second_account == account
      assert account.id == author.id
      assert :meck.num_calls(AccountView, :render, ["show.json", :_]) == 1
    end
  end

  test "an author batch retains visibility for missing actors and checks both stored authors" do
    reader = insert(:user)
    author = insert(:user)
    suspended = insert(:user, is_active: false)
    absent_actor = "https://absent.example/users/archived"
    {:ok, first} = CommonAPI.post(author, %{status: "Visible"})
    {:ok, second} = CommonAPI.post(author, %{status: "Also visible"})
    {:ok, private} = CommonAPI.post(author, %{status: "Restricted", visibility: "private"})
    first = Activity.get_by_id_with_object(first.id)
    second = Activity.get_by_id_with_object(second.id)
    private = Activity.get_by_id_with_object(private.id)
    owner_object = %{first.object | data: Map.put(first.object.data, "actor", suspended.ap_id)}
    wrapped = %{first | object: owner_object}
    remote_object = %{first.object | data: Map.put(first.object.data, "actor", absent_actor)}
    retained = %{first | object: remote_object}
    private_wrapper = %{first | object: private.object}

    reference = make_ref()
    event = (Repo.config()[:telemetry_prefix] || [:pleroma, :repo]) ++ [:query]
    ids = [author.ap_id, suspended.ap_id, absent_actor]

    :ok =
      :telemetry.attach(
        reference,
        event,
        &__MODULE__.observe_author_batch/4,
        {self(), reference, ids}
      )

    try do
      authors = Visibility.load_publication_authors([first, second, wrapped, retained])
      assert %{^absent_actor => nil} = authors
      assert Visibility.visible_for_user?(retained, reader, [], authors)
      refute Visibility.visible_for_user?(wrapped, reader, [], authors)
      assert Visibility.visible_for_user?(wrapped, suspended, [], authors)
      refute Visibility.visible_for_user?(private_wrapper, reader, [], authors)
      assert_receive {^reference, :batch_author_query}
      refute_received {^reference, :batch_author_query}
      refute_received {^reference, :single_author_query}

      rendered =
        StatusView.render("index.json", %{
          activities: [first, wrapped, second, private_wrapper],
          for: reader,
          following: [],
          as: :activity
        })

      assert Enum.map(rendered, & &1.id) == [first.id, second.id]
      assert_receive {^reference, :batch_author_query}
      refute_received {^reference, :batch_author_query}
      refute_received {^reference, :single_author_query}
    after
      :telemetry.detach(reference)
    end
  end

  def observe_author_batch(_event, _measurements, metadata, {owner, reference, ids}) do
    if self() == owner and metadata.source == "users" do
      case metadata.params do
        [values] when is_list(values) ->
          if Enum.any?(ids, &(&1 in values)) and
               String.contains?(metadata.query, ~s|u0."ap_id" = ANY|) do
            send(owner, {reference, :batch_author_query})
          end

        [value] when is_binary(value) ->
          if value in ids and String.contains?(metadata.query, ~s|WHERE (u0."ap_id" = $|) do
            send(owner, {reference, :single_author_query})
          end

        _ ->
          :ok
      end
    end
  end

  test "a timeline batches missing reader state and reuses already loaded fields" do
    reader = insert(:user)
    author = insert(:user)
    {:ok, saved} = CommonAPI.post(author, %{status: "Saved"})
    {:ok, other} = CommonAPI.post(author, %{status: "Other"})
    {:ok, _} = Bookmark.create(reader.id, saved.id)
    {:ok, _} = ThreadMute.add_mute(reader.id, saved.data["context"])
    {:ok, _} = Bookmark.create(author.id, other.id)
    activities = Enum.map([saved, other], &Activity.get_by_id_with_object(&1.id))
    prefetched = Activity.status_reader_state(activities, reader)
    loaded = Enum.map(activities, &Activity.apply_status_reader_state(&1, prefetched))

    reference = make_ref()
    event = (Repo.config()[:telemetry_prefix] || [:pleroma, :repo]) ++ [:query]

    :ok =
      :telemetry.attach(
        reference,
        event,
        &__MODULE__.observe_timeline_reader_state/4,
        {self(), reference}
      )

    try do
      options = %{activities: activities, for: reader, following: [], as: :activity}
      [first, second] = StatusView.render("index.json", options)
      assert %{bookmarked: true, pleroma: %{thread_muted: true}} = first
      assert %{bookmarked: false, pleroma: %{thread_muted: false}} = second
      assert_receive {^reference, :reader_state_batch}
      refute_received {^reference, :reader_state_batch}
      refute_received {^reference, :per_status_reader_state}
      assert StatusView.render("index.json", %{options | activities: loaded}) == [first, second]
      refute_received {^reference, :reader_state_batch}
      refute_received {^reference, :per_status_reader_state}
    after
      :telemetry.detach(reference)
    end
  end

  def observe_timeline_reader_state(_event, _measurements, metadata, {owner, reference}) do
    if self() == owner do
      cond do
        metadata.source in ["bookmarks", "thread_mutes"] ->
          send(owner, {reference, :per_status_reader_state})

        String.contains?(metadata.query, ~s(LEFT OUTER JOIN "bookmarks")) and
            String.contains?(metadata.query, ~s(LEFT OUTER JOIN "thread_mutes")) ->
          send(owner, {reference, :reader_state_batch})

        true ->
          :ok
      end
    end
  end

  test "renders named objects with non-string url values and nil content" do
    object = %Object{
      data: %{
        "type" => "Page",
        "name" => "Remote page",
        "id" => "https://remote.example/objects/page",
        "url" => %{"href" => "https://remote.example/pages/page"},
        "content" => nil
      }
    }

    assert StatusView.render_content(object) ==
             "<p><a href=\"https://remote.example/pages/page\">Remote page</a></p>"
  end

  test "falls back to object id when rendering named objects with malformed urls" do
    object = %Object{
      data: %{
        "type" => "Article",
        "name" => "Remote article",
        "id" => "https://remote.example/objects/article",
        "url" => [%{"href" => nil}, 1],
        "content" => "body"
      }
    }

    assert StatusView.render_content(object) ==
             "<p><a href=\"https://remote.example/objects/article\">Remote article</a></p>body"
  end

  test "has an emoji reaction list" do
    user = insert(:user)
    other_user = insert(:user)
    third_user = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "dae cofe??"})

    {:ok, _} = CommonAPI.react_with_emoji(activity.id, user, "☕")
    {:ok, _} = CommonAPI.react_with_emoji(activity.id, user, ":dinosaur:")
    {:ok, _} = CommonAPI.react_with_emoji(activity.id, third_user, "🍵")
    {:ok, _} = CommonAPI.react_with_emoji(activity.id, other_user, "☕")
    {:ok, _} = CommonAPI.react_with_emoji(activity.id, other_user, ":dinosaur:")

    activity = Repo.get(Activity, activity.id)
    status = StatusView.render("show.json", activity: activity)

    assert_schema(status, "Status", Pleroma.Web.ApiSpec.spec())

    assert status[:pleroma][:emoji_reactions] == [
             %{name: "☕", count: 2, me: false, url: nil, account_ids: [other_user.id, user.id]},
             %{
               count: 2,
               me: false,
               name: "dinosaur",
               url: "http://localhost:4001/emoji/dino%20walking.gif",
               account_ids: [other_user.id, user.id]
             },
             %{name: "🍵", count: 1, me: false, url: nil, account_ids: [third_user.id]}
           ]

    status = StatusView.render("show.json", activity: activity, for: user)

    assert_schema(status, "Status", Pleroma.Web.ApiSpec.spec())

    assert status[:pleroma][:emoji_reactions] == [
             %{name: "☕", count: 2, me: true, url: nil, account_ids: [other_user.id, user.id]},
             %{
               count: 2,
               me: true,
               name: "dinosaur",
               url: "http://localhost:4001/emoji/dino%20walking.gif",
               account_ids: [other_user.id, user.id]
             },
             %{name: "🍵", count: 1, me: false, url: nil, account_ids: [third_user.id]}
           ]
  end

  test "works with legacy-formatted reactions" do
    user = insert(:user)
    other_user = insert(:user)

    note =
      insert(:note,
        user: user,
        data: %{
          "reactions" => [["😿", [other_user.ap_id]]]
        }
      )

    activity = insert(:note_activity, user: user, note: note)

    status = StatusView.render("show.json", activity: activity, for: user)

    assert status[:pleroma][:emoji_reactions] == [
             %{name: "😿", count: 1, me: false, url: nil, account_ids: [other_user.id]}
           ]
  end

  test "works correctly with badly formatted emojis" do
    user = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "yo"})

    activity
    |> Object.normalize(fetch: false)
    |> Object.update_data(%{"reactions" => %{"☕" => [user.ap_id], "x" => 1}})

    activity = Activity.get_by_id(activity.id)
    status = StatusView.render("show.json", activity: activity, for: user)

    assert status[:pleroma][:emoji_reactions] == [
             %{name: "☕", count: 1, me: true, url: nil, account_ids: [user.id]}
           ]
  end

  test "ignores emoji reactions from unknown or malformed users" do
    user = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "yo"})

    activity
    |> Object.normalize(fetch: false)
    |> Object.update_data(%{
      "reactions" => [
        ["x", ["https://remote.example/users/missing", nil], nil],
        ["bad", nil, nil],
        [1, ["https://remote.example/users/missing"], nil]
      ]
    })

    activity = Activity.get_by_id(activity.id)
    status = StatusView.render("show.json", activity: activity, for: user)

    assert status[:pleroma][:emoji_reactions] == []
  end

  test "handles string with_muted values while rendering emoji reactions" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "yo"})
    {:ok, _} = User.mute(user, other_user)
    {:ok, _} = CommonAPI.react_with_emoji(activity.id, other_user, ":dinosaur:")

    activity = Repo.get(Activity, activity.id)

    status = StatusView.render("show.json", activity: activity, for: user, with_muted: "false")
    assert status[:pleroma][:emoji_reactions] == []

    status = StatusView.render("show.json", activity: activity, for: user, with_muted: "true")

    assert status[:pleroma][:emoji_reactions] == [
             %{
               name: "dinosaur",
               count: 1,
               me: false,
               url: "http://localhost:4001/emoji/dino%20walking.gif",
               account_ids: [other_user.id]
             }
           ]
  end

  test "doesn't show reactions from muted and blocked users" do
    user = insert(:user)
    other_user = insert(:user)
    third_user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "dae cofe??"})

    {:ok, _} = User.mute(user, other_user)
    {:ok, _} = User.block(other_user, third_user)

    {:ok, _} = CommonAPI.react_with_emoji(activity.id, other_user, "☕")

    activity = Repo.get(Activity, activity.id)
    status = StatusView.render("show.json", activity: activity)

    assert status[:pleroma][:emoji_reactions] == [
             %{name: "☕", count: 1, me: false, url: nil, account_ids: [other_user.id]}
           ]

    status = StatusView.render("show.json", activity: activity, for: user)

    assert status[:pleroma][:emoji_reactions] == []

    {:ok, _} = CommonAPI.react_with_emoji(activity.id, third_user, "☕")

    status = StatusView.render("show.json", activity: activity)

    assert status[:pleroma][:emoji_reactions] == [
             %{
               name: "☕",
               count: 2,
               me: false,
               url: nil,
               account_ids: [third_user.id, other_user.id]
             }
           ]

    status = StatusView.render("show.json", activity: activity, for: user)

    assert status[:pleroma][:emoji_reactions] == [
             %{name: "☕", count: 1, me: false, url: nil, account_ids: [third_user.id]}
           ]

    status = StatusView.render("show.json", activity: activity, for: other_user)

    assert status[:pleroma][:emoji_reactions] == [
             %{name: "☕", count: 1, me: true, url: nil, account_ids: [other_user.id]}
           ]
  end

  test "loads and returns the direct conversation id when given the `with_direct_conversation_id` option" do
    user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "Hey @shp!", visibility: "direct"})
    [participation] = Participation.for_user(user)

    status =
      StatusView.render("show.json",
        activity: activity,
        with_direct_conversation_id: true,
        for: user
      )

    assert status[:pleroma][:direct_conversation_id] == participation.id

    status = StatusView.render("show.json", activity: activity, for: user)
    assert status[:pleroma][:direct_conversation_id] == nil
    assert_schema(status, "Status", Pleroma.Web.ApiSpec.spec())
  end

  test "returns the direct conversation id when given the `direct_conversation_id` option" do
    user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "Hey @shp!", visibility: "direct"})
    [participation] = Participation.for_user(user)

    status =
      StatusView.render("show.json",
        activity: activity,
        direct_conversation_id: participation.id,
        for: user
      )

    assert status[:pleroma][:direct_conversation_id] == participation.id
    assert_schema(status, "Status", Pleroma.Web.ApiSpec.spec())
  end

  @tag capture_log: true
  test "returns a temporary ap_id based user for activities missing db users" do
    user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "Hey @shp!", visibility: "public"})

    Repo.delete(user)
    User.invalidate_cache(user)

    finger_url =
      "https://localhost/.well-known/webfinger?resource=acct:#{user.nickname}@localhost"

    Tesla.Mock.mock(fn
      %{method: :get, url: "http://localhost/.well-known/host-meta"} ->
        %Tesla.Env{status: 404, body: ""}

      %{method: :get, url: "https://localhost/.well-known/host-meta"} ->
        %Tesla.Env{status: 404, body: ""}

      %{
        method: :get,
        url: ^finger_url
      } ->
        %Tesla.Env{status: 404, body: ""}
    end)

    %{account: ms_user} = StatusView.render("show.json", activity: activity)

    assert ms_user.acct == "erroruser@example.com"
  end

  test "tries to get a user by nickname if fetching by ap_id doesn't work" do
    user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "Hey @shp!", visibility: "public"})

    {:ok, user} =
      user
      |> Ecto.Changeset.change(%{ap_id: "#{user.ap_id}/extension/#{user.nickname}"})
      |> Repo.update()

    User.invalidate_cache(user)

    result = StatusView.render("show.json", activity: activity)

    assert result[:account][:id] == to_string(user.id)
    assert_schema(result, "Status", Pleroma.Web.ApiSpec.spec())
  end

  test "a note with null content" do
    note = insert(:note_activity)
    note_object = Object.normalize(note, fetch: false)

    data =
      note_object.data
      |> Map.put("content", nil)

    Object.change(note_object, %{data: data})
    |> Object.update_and_set_cache()

    User.get_cached_by_ap_id(note.data["actor"])

    status = StatusView.render("show.json", %{activity: note})

    assert status.content == ""
    assert_schema(status, "Status", Pleroma.Web.ApiSpec.spec())
  end

  test "a note activity" do
    note = insert(:note_activity)
    object_data = Object.normalize(note, fetch: false).data
    user = User.get_cached_by_ap_id(note.data["actor"])

    convo_id = :erlang.crc32(object_data["context"]) |> Bitwise.band(Bitwise.bnot(0x8000_0000))

    status = StatusView.render("show.json", %{activity: note})

    created_at =
      (object_data["published"] || "")
      |> String.replace(~r/\.\d+Z/, ".000Z")

    expected = %{
      id: to_string(note.id),
      uri: object_data["id"],
      url: Pleroma.Web.Router.Helpers.o_status_url(Pleroma.Web.Endpoint, :notice, note),
      account: AccountView.render("show.json", %{user: user, skip_visibility_check: true}),
      in_reply_to_id: nil,
      in_reply_to_account_id: nil,
      card: nil,
      reblog: nil,
      content: HTML.filter_tags(object_data["content"]),
      text: nil,
      created_at: created_at,
      edited_at: nil,
      reblogs_count: 0,
      replies_count: 0,
      favourites_count: 0,
      dislikes_count: 0,
      reblogged: false,
      bookmarked: false,
      favourited: false,
      disliked: false,
      muted: false,
      pinned: false,
      sensitive: false,
      poll: nil,
      spoiler_text: HTML.filter_tags(object_data["summary"]),
      visibility: "public",
      media_attachments: [],
      mentions: [],
      tags: [
        %{
          name: "#{hd(object_data["tag"])}",
          url: "http://localhost:4001/tag/#{hd(object_data["tag"])}"
        }
      ],
      application: nil,
      language: nil,
      filtered: [],
      group: nil,
      emojis: [
        %{
          shortcode: "2hu",
          url: "corndog.png",
          static_url: "corndog.png",
          visible_in_picker: false
        }
      ],
      quotes_count: 0,
      pleroma: %{
        local: true,
        local_references: %{},
        native: nil,
        nostr: nil,
        atproto: nil,
        diaspora: nil,
        distinguished: false,
        answer: false,
        conversation_id: convo_id,
        context: object_data["context"],
        in_reply_to_account_acct: nil,
        quote: nil,
        quote_id: nil,
        quote_url: nil,
        quote_visible: false,
        quote_state: nil,
        quote_authorization: nil,
        quote_approval_required: false,
        quote_approval_policy: "legacy",
        quote_manageable: false,
        quote_allowed: true,
        interaction_policy: nil,
        content: %{"text/plain" => HTML.strip_tags(object_data["content"])},
        spoiler_text: %{"text/plain" => HTML.strip_tags(object_data["summary"])},
        expires_at: nil,
        direct_conversation_id: nil,
        thread_muted: false,
        emoji_reactions: [],
        parent_visible: false,
        pinned_at: nil,
        content_type: nil,
        quotes_count: 0,
        comments_enabled: true,
        event: nil,
        bookmark_folder: nil
      }
    }

    assert Map.take(status, Map.keys(expected)) == expected
    assert_schema(status, "Status", Pleroma.Web.ApiSpec.spec())
  end

  test "tells if the message is muted for some reason" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, _user_relationships} = User.mute(user, other_user)

    {:ok, activity} = CommonAPI.post(other_user, %{status: "test"})

    relationships_opt = UserRelationship.view_relationships_option(user, [other_user])

    opts = %{activity: activity}
    status = StatusView.render("show.json", opts)
    assert status.muted == false
    assert_schema(status, "Status", Pleroma.Web.ApiSpec.spec())

    status = StatusView.render("show.json", Map.put(opts, :relationships, relationships_opt))
    assert status.muted == false

    for_opts = %{activity: activity, for: user}
    status = StatusView.render("show.json", for_opts)
    assert status.muted == true

    status = StatusView.render("show.json", Map.put(for_opts, :relationships, relationships_opt))
    assert status.muted == true
    assert_schema(status, "Status", Pleroma.Web.ApiSpec.spec())
  end

  test "tells if the message is thread muted" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, _user_relationships} = User.mute(user, other_user)

    {:ok, activity} = CommonAPI.post(other_user, %{status: "test"})
    status = StatusView.render("show.json", %{activity: activity, for: user})

    assert status.pleroma.thread_muted == false

    {:ok, activity} = CommonAPI.add_mute(user, activity)

    status = StatusView.render("show.json", %{activity: activity, for: user})

    assert status.pleroma.thread_muted == true
  end

  test "tells if the status is bookmarked" do
    user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "Cute girls doing cute things"})
    status = StatusView.render("show.json", %{activity: activity})

    assert status.bookmarked == false

    status = StatusView.render("show.json", %{activity: activity, for: user})

    assert status.bookmarked == false

    {:ok, _bookmark} = Bookmark.create(user.id, activity.id)

    activity = Activity.get_by_id_with_object(activity.id)

    status = StatusView.render("show.json", %{activity: activity, for: user})

    assert status.bookmarked == true
  end

  test "a reply" do
    note = insert(:note_activity)
    user = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "he", in_reply_to_status_id: note.id})

    status = StatusView.render("show.json", %{activity: activity})

    assert status.in_reply_to_id == to_string(note.id)

    [status] = StatusView.render("index.json", %{activities: [activity], as: :activity})

    assert status.in_reply_to_id == to_string(note.id)
  end

  test "status history includes a viewer-visible cached quote from an earlier revision" do
    author = insert(:user)
    viewer = insert(:user)
    quote_activity = insert(:note_activity)
    quote_object = Object.normalize(quote_activity, fetch: false)
    activity = insert(:note_activity, user: author)
    object = Object.normalize(activity, fetch: false)

    earlier_revision =
      object.data
      |> Map.put("content", "<p>Earlier revision</p>")
      |> Map.put("quoteUrl", quote_object.data["id"])

    updated_data =
      Map.put(object.data, "formerRepresentations", %{
        "type" => "OrderedCollection",
        "orderedItems" => [earlier_revision],
        "totalItems" => 1
      })

    object
    |> Ecto.Changeset.change(data: updated_data)
    |> Repo.update!()

    activity = Activity.get_by_id_with_object(activity.id)
    history = StatusView.render("history.json", %{activity: activity, for: viewer})

    assert Enum.any?(history, fn
             %{content: content, quote: %{id: quote_id}} ->
               String.contains?(content, "Earlier revision") and
                 quote_id == to_string(quote_activity.id)

             _ ->
               false
           end)
  end

  test "status history omits inaccessible and unresolved quotes without fetching them" do
    viewer = insert(:user)
    private_quote = insert(:followers_only_note_activity)
    private_object = Object.normalize(private_quote, fetch: false)
    activity = insert(:note_activity)
    object = Object.normalize(activity, fetch: false)

    earlier_revisions =
      [private_object.data["id"], "https://missing.example/objects/history-quote"]
      |> Enum.map(fn quote_url ->
        object.data
        |> Map.put("content", "<p>Earlier private quote revision</p>")
        |> Map.put("quoteUrl", quote_url)
      end)

    updated_data =
      Map.put(object.data, "formerRepresentations", %{
        "type" => "OrderedCollection",
        "orderedItems" => earlier_revisions,
        "totalItems" => length(earlier_revisions)
      })

    object
    |> Ecto.Changeset.change(data: updated_data)
    |> Repo.update!()

    activity = Activity.get_by_id_with_object(activity.id)
    history = StatusView.render("history.json", %{activity: activity, for: viewer})

    assert Enum.count(history, fn item ->
             String.contains?(item.content, "Earlier private quote revision") and
               is_nil(item.quote)
           end) == 2

    refute_enqueued(worker: Pleroma.Workers.RemoteFetcherWorker)
  end

  test "a quote post" do
    post = insert(:note_activity)
    user = insert(:user)

    {:ok, quote_post} = CommonAPI.post(user, %{status: "he", quote_id: post.id})
    {:ok, quoted_quote_post} = CommonAPI.post(user, %{status: "yo", quote_id: quote_post.id})

    status = StatusView.render("show.json", %{activity: quoted_quote_post})

    assert status.pleroma.quote.id == to_string(quote_post.id)
    assert status.pleroma.quote_id == to_string(quote_post.id)
    assert status.pleroma.quote_url == Object.normalize(quote_post).data["id"]
    assert status.pleroma.quote_visible

    # Quotes don't go more than one level deep
    refute status.pleroma.quote.pleroma.quote
    assert status.pleroma.quote.pleroma.quote_id == to_string(post.id)
    assert status.pleroma.quote.pleroma.quote_url == Object.normalize(post).data["id"]
    assert status.pleroma.quote.pleroma.quote_visible

    # In an index
    [status] = StatusView.render("index.json", %{activities: [quoted_quote_post], as: :activity})

    assert status.pleroma.quote.id == to_string(quote_post.id)
  end

  test "requeues a quote whose Create activity has no cached object" do
    clear_config([:instance, :federating], true)

    user = insert(:user)
    quote_url = "https://remote.example/objects/status-view-missing-quote"

    quote_post =
      insert(:note_activity,
        user: user,
        note: insert(:note, data: %{"quoteUrl" => quote_url})
      )

    status = StatusView.render("show.json", %{activity: quote_post})

    refute status.pleroma.quote

    assert_enqueued(
      worker: Pleroma.Workers.RemoteFetcherWorker,
      args: %{"op" => "fetch_quote", "id" => quote_url, "depth" => 1}
    )
  end

  test "quoted private post" do
    user = insert(:user)

    # Insert a private post
    private = insert(:followers_only_note_activity, user: user)
    private_object = Object.normalize(private)

    # Create a public post quoting the private post
    quote_private =
      insert(:note_activity,
        note: insert(:note, data: %{"quoteUrl" => private_object.data["id"]})
      )

    status = StatusView.render("show.json", %{activity: quote_private})

    # The quote isn't rendered
    refute status.pleroma.quote
    assert status.pleroma.quote_url == private_object.data["id"]
    refute status.pleroma.quote_visible

    # After following the user, the quote is rendered
    follower = insert(:user)
    CommonAPI.follow(follower, user)

    status = StatusView.render("show.json", %{activity: quote_private, for: follower})
    assert status.pleroma.quote.id == to_string(private.id)
    assert status.pleroma.quote_visible
  end

  test "does not expose a private quoted object through a public Create envelope" do
    author = insert(:user)
    viewer = insert(:user)
    private = insert(:followers_only_note_activity, user: author)
    private_object = Object.normalize(private)

    private
    |> Ecto.Changeset.change(data: Map.put(private.data, "to", [Pleroma.Constants.as_public()]))
    |> Repo.update!()

    quote =
      insert(:note_activity,
        note: insert(:note, data: %{"quoteUrl" => private_object.data["id"]})
      )

    for reader <- [nil, viewer] do
      status = StatusView.render("show.json", %{activity: quote, for: reader})

      refute status.pleroma.quote
      refute status.pleroma.quote_visible
      assert is_nil(status.pleroma.quote_id)
    end

    status = StatusView.render("show.json", %{activity: quote, for: author})
    assert status.pleroma.quote.id == to_string(private.id)
    assert status.pleroma.quote_visible
  end

  test "quoted direct message" do
    # Insert a direct message
    direct = insert(:direct_note_activity)
    direct_object = Object.normalize(direct)

    # Create a public post quoting the direct message
    quote_direct =
      insert(:note_activity, note: insert(:note, data: %{"quoteUrl" => direct_object.data["id"]}))

    status = StatusView.render("show.json", %{activity: quote_direct})

    # The quote isn't rendered
    refute status.pleroma.quote
    assert status.pleroma.quote_url == direct_object.data["id"]
    refute status.pleroma.quote_visible
  end

  test "repost of quote post" do
    post = insert(:note_activity)
    user = insert(:user)

    {:ok, quote_post} = CommonAPI.post(user, %{status: "he", quote_id: post.id})
    {:ok, repost} = CommonAPI.repeat(quote_post.id, user)

    [status] = StatusView.render("index.json", %{activities: [repost], as: :activity})

    assert status.reblog.pleroma.quote.id == to_string(post.id)
  end

  test "contains mentions" do
    user = insert(:user)
    mentioned = insert(:user)

    {:ok, activity} = CommonAPI.post(user, %{status: "hi @#{mentioned.nickname}"})

    status = StatusView.render("show.json", %{activity: activity})

    assert status.mentions ==
             Enum.map([mentioned], fn u -> AccountView.render("mention.json", %{user: u}) end)

    assert_schema(status, "Status", Pleroma.Web.ApiSpec.spec())
  end

  test "create mentions from the 'to' field" do
    %User{ap_id: recipient_ap_id} = recipient = insert(:user)
    cc = insert_pair(:user) |> Enum.map(& &1.ap_id)

    object =
      insert(:note, %{
        data: %{
          "to" => [recipient_ap_id],
          "cc" => cc
        }
      })

    activity =
      insert(:note_activity, %{
        note: object,
        recipients: [recipient_ap_id | cc]
      })

    assert length(activity.recipients) == 3

    %{mentions: [mention] = mentions} =
      StatusView.render("show.json", %{activity: activity, for: recipient})

    assert length(mentions) == 1
    assert mention.url == recipient_ap_id
  end

  test "does not create mentions from group audience addresses" do
    author = insert(:user)
    parent_author = insert(:user)
    mentioned = insert(:user)

    group =
      insert(:user,
        actor_type: "Group",
        local: false,
        nickname: "main@lemmy.example",
        ap_id: "https://lemmy.example/c/main"
      )

    {:ok, parent} = CommonAPI.post(parent_author, %{status: "parent"})

    {:ok, activity} =
      CommonAPI.post(author, %{
        status: "reply @#{mentioned.nickname}",
        in_reply_to_id: parent.id,
        group_id: group.ap_id
      })

    %{mentions: mentions} = StatusView.render("show.json", %{activity: activity})
    mention_urls = Enum.map(mentions, & &1.url)

    assert mention_urls == [mentioned.ap_id]
    refute group.ap_id in mention_urls
    refute parent_author.ap_id in mention_urls
  end

  test "keeps explicitly tagged group actors as typed mentions" do
    group =
      insert(:user,
        local: false,
        actor_type: "Group",
        nickname: "news@forum.example",
        ap_id: "https://forum.example/c/news"
      )

    object =
      insert(:note,
        data: %{
          "to" => [Pleroma.Constants.as_public()],
          "tag" => [
            %{
              "type" => "Mention",
              "href" => group.ap_id,
              "name" => "@news@forum.example"
            }
          ]
        }
      )

    activity = insert(:note_activity, note: object)
    status = StatusView.render("show.json", %{activity: activity})

    assert [mention] = status.mentions
    assert mention.actor_type == "Group"
    assert mention.url == group.ap_id
  end

  test "create mentions from the 'tag' field" do
    recipient = insert(:user)
    cc = insert_pair(:user) |> Enum.map(& &1.ap_id)

    object =
      insert(:note, %{
        data: %{
          "cc" => cc,
          "tag" => [
            %{
              "href" => recipient.ap_id,
              "name" => recipient.nickname,
              "type" => "Mention"
            },
            %{
              "href" => "https://example.com/search?tag=test",
              "name" => "#test",
              "type" => "Hashtag"
            }
          ]
        }
      })

    activity =
      insert(:note_activity, %{
        note: object,
        recipients: [recipient.ap_id | cc]
      })

    assert length(activity.recipients) == 3

    %{mentions: [mention] = mentions} = StatusView.render("show.json", %{activity: activity})

    assert length(mentions) == 1
    assert mention.url == recipient.ap_id
  end

  test "attachments" do
    object = %{
      "type" => "Image",
      "url" => [
        %{
          "mediaType" => "image/png",
          "href" => "someurl",
          "width" => 200,
          "height" => 100
        }
      ],
      "blurhash" => "UJJ8X[xYW,%Jtq%NNFbXB5j]IVM|9GV=WHRn",
      "license" => %{"spdx:licenseId" => "CC-BY-4.0"},
      "uuid" => 6
    }

    expected = %{
      id: "1638338801",
      type: "image",
      url: "someurl",
      remote_url: "someurl",
      preview_url: "someurl",
      text_url: "someurl",
      description: "",
      pleroma: %{mime_type: "image/png", license: "CC-BY-4.0"},
      meta: %{
        width: 200,
        height: 100,
        aspect: 2,
        original: %{width: 200, height: 100, aspect: 2}
      },
      blurhash: "UJJ8X[xYW,%Jtq%NNFbXB5j]IVM|9GV=WHRn"
    }

    api_spec = Pleroma.Web.ApiSpec.spec()

    assert expected == StatusView.render("attachment.json", %{attachment: object})
    assert_schema(expected, "Attachment", api_spec)

    # If theres a "id", use that instead of the generated one
    object = Map.put(object, "id", 2)
    result = StatusView.render("attachment.json", %{attachment: object})

    assert %{id: "2"} = result
    assert_schema(result, "Attachment", api_spec)
  end

  test "attachments do not calculate aspect for zero height media" do
    object = %{
      "type" => "Video",
      "url" => [
        %{
          "mediaType" => "video/mp4",
          "href" => "someurl",
          "width" => 200,
          "height" => 0
        }
      ]
    }

    assert %{meta: %{width: 200, height: 0, original: %{width: 200, height: 0}}} =
             StatusView.render("attachment.json", %{attachment: object})
  end

  test "honkerific attachments use summary as description" do
    object = %{
      "type" => "Image",
      "url" => [
        %{
          "mediaType" => "image/png",
          "href" => "someurl"
        }
      ],
      "name" => "fool.jpeg",
      "summary" => "they have played us for absolute fools."
    }

    expected = %{
      blurhash: nil,
      description: "they have played us for absolute fools.",
      id: "1638338801",
      pleroma: %{mime_type: "image/png", name: "fool.jpeg"},
      preview_url: "someurl",
      remote_url: "someurl",
      text_url: "someurl",
      type: "image",
      url: "someurl"
    }

    api_spec = Pleroma.Web.ApiSpec.spec()

    assert expected == StatusView.render("attachment.json", %{attachment: object})
    assert_schema(expected, "Attachment", api_spec)
  end

  test "attachments infer image type from image URL when remote MIME is generic" do
    object = %{
      "type" => "Document",
      "url" => [
        %{
          "mediaType" => "application/octet-stream",
          "href" => "https://lemmy.example/pictrs/image/file.jpeg"
        }
      ]
    }

    result = StatusView.render("attachment.json", %{attachment: object})

    assert result.type == "image"
    assert result.pleroma.mime_type == "image/jpeg"
  end

  test "nested ActivityPub Link attachments render as preview cards instead of media" do
    clear_config([:rich_media, :enabled], false)

    user = insert(:user)
    destination = "https://articles.example/link-post"
    preview = "https://articles.example/preview.png"

    object =
      insert(:note,
        user: user,
        data: %{
          "type" => "Page",
          "name" => "A linked article",
          "summary" => "A useful article summary",
          "attachment" => [
            %{
              "type" => "Link",
              "mediaType" => "text/html",
              "url" => [
                %{"type" => "Link", "mediaType" => "text/html", "href" => destination}
              ]
            }
          ],
          "image" => %{"type" => "Image", "url" => preview}
        }
      )

    activity = insert(:note_activity, user: user, note: object)
    represented = StatusView.render("show.json", %{activity: activity})

    assert represented.media_attachments == []
    assert represented.card.url == destination
    assert represented.card.title == "A linked article"
    assert represented.card.description == "A useful article summary"
    assert represented.card.image == preview
  end

  test "renders Link attachments with a declared image, video or audio MIME type as media" do
    user = insert(:user)
    image_url = "https://media.example/image.png"
    video_url = "https://videos.example/video.mp4"
    audio_url = "https://audio.example/track.ogg"

    object =
      insert(:note,
        user: user,
        data: %{
          "attachment" => [
            %{
              "type" => "Link",
              "url" => [%{"type" => "Link", "href" => image_url, "mediaType" => "image/png"}]
            },
            %{
              "type" => "Link",
              "url" => [%{"type" => "Link", "href" => video_url, "mimeType" => "video/mp4"}]
            },
            %{"type" => "Link", "href" => audio_url, "mediaType" => "audio/ogg"}
          ]
        }
      )

    activity = insert(:note_activity, user: user, note: object)
    represented = StatusView.render("show.json", %{activity: activity})

    assert Enum.map(represented.media_attachments, &{&1.type, &1.remote_url}) == [
             {"image", image_url},
             {"video", video_url},
             {"audio", audio_url}
           ]
  end

  test "prefers an attachment URL matching its declared media type" do
    user = insert(:user)
    html_url = "https://music.example/track"
    audio_url = "https://cdn.music.example/track.mp3"

    object =
      insert(:note,
        user: user,
        data: %{
          "attachment" => [
            %{
              "type" => "Document",
              "mediaType" => "audio/mpeg",
              "url" => [
                %{"type" => "Link", "mediaType" => "text/html", "href" => html_url},
                %{"type" => "Link", "mediaType" => "audio/mpeg", "href" => audio_url}
              ]
            }
          ]
        }
      )

    activity = insert(:note_activity, user: user, note: object)
    represented = StatusView.render("show.json", %{activity: activity})
    [attachment] = represented.media_attachments

    assert attachment.remote_url == audio_url
    assert attachment.pleroma.mime_type == "audio/mpeg"
  end

  test "ignores malformed entries in a legacy object's attachment list" do
    user = insert(:user)

    object =
      insert(:note,
        user: user,
        data: %{
          "attachment" => [
            nil,
            "not an attachment",
            %{
              "type" => "Document",
              "url" => [%{"href" => "https://example.com/image.jpg", "mediaType" => "image/jpeg"}]
            }
          ]
        }
      )

    activity = insert(:note_activity, user: user, note: object)
    represented = StatusView.render("show.json", %{activity: activity})

    assert length(represented.media_attachments) == 1
  end

  test "put the url advertised in the Activity in to the url attribute" do
    id = "https://wedistribute.org/wp-json/pterotype/v1/object/85810"
    [activity] = Activity.search(nil, id, resolve: true)

    status = StatusView.render("show.json", %{activity: activity})

    assert status.uri == id
    assert status.url == "https://wedistribute.org/2019/07/mastodon-drops-ostatus/"
  end

  test "a reblog" do
    user = insert(:user)
    activity = insert(:note_activity)

    {:ok, reblog} = CommonAPI.repeat(activity.id, user)

    represented = StatusView.render("show.json", %{for: user, activity: reblog})

    assert represented[:id] == to_string(reblog.id)
    assert represented[:reblog][:id] == to_string(activity.id)
    assert represented[:emojis] == []
    assert_schema(represented, "Status", Pleroma.Web.ApiSpec.spec())
  end

  test "a reblog keeps the original content warning on its envelope" do
    author = insert(:user)
    sharer = insert(:user)

    {:ok, activity} =
      CommonAPI.post(author, %{
        status: "Sensitive content",
        sensitive: true,
        spoiler_text: "spoiler"
      })

    {:ok, reblog} = CommonAPI.repeat(activity.id, sharer)
    represented = StatusView.render("show.json", %{for: sharer, activity: reblog})

    assert represented[:sensitive]
    assert represented[:spoiler_text] == "spoiler"
    assert represented[:reblog][:sensitive]
    assert represented[:reblog][:spoiler_text] == "spoiler"
  end

  test "a peertube video" do
    user = insert(:user)

    {:ok, object} =
      Pleroma.Object.Fetcher.fetch_object_from_id(
        "https://peertube.moe/videos/watch/df5f464b-be8d-46fb-ad81-2d4c2d1630e3"
      )

    %Activity{} = activity = Activity.get_create_by_object_ap_id(object.data["id"])

    represented = StatusView.render("show.json", %{for: user, activity: activity})

    assert represented[:id] == to_string(activity.id)
    assert length(represented[:media_attachments]) == 1
    assert_schema(represented, "Status", Pleroma.Web.ApiSpec.spec())
  end

  test "funkwhale audio" do
    user = insert(:user)

    {:ok, object} =
      Pleroma.Object.Fetcher.fetch_object_from_id(
        "https://channels.tests.funkwhale.audio/federation/music/uploads/42342395-0208-4fee-a38d-259a6dae0871"
      )

    %Activity{} = activity = Activity.get_create_by_object_ap_id(object.data["id"])

    represented = StatusView.render("show.json", %{for: user, activity: activity})

    assert represented[:id] == to_string(activity.id)
    assert length(represented[:media_attachments]) == 1
  end

  test "a Mobilizon event" do
    user = insert(:user)

    {:ok, object} =
      Pleroma.Object.Fetcher.fetch_object_from_id(
        "https://mobilizon.org/events/252d5816-00a3-4a89-a66f-15bf65c33e39"
      )

    %Activity{} = activity = Activity.get_create_by_object_ap_id(object.data["id"])

    represented = StatusView.render("show.json", %{for: user, activity: activity})

    assert represented[:id] == to_string(activity.id)

    assert represented[:url] ==
             "https://mobilizon.org/events/252d5816-00a3-4a89-a66f-15bf65c33e39"

    assert represented[:content] ==
             "<p>Mobilizon is now federated! 🎉</p><p></p><p>You can view this event from other instances if they are subscribed to mobilizon.org, and soon directly from Mastodon and Pleroma. It is possible that you may see some comments from other instances, including Mastodon ones, just below.</p><p></p><p>With a Mobilizon account on an instance, you may <strong>participate</strong> at events from other instances and <strong>add comments</strong> on events.</p><p></p><p>Of course, it&#39;s still <u>a work in progress</u>: if reports made from an instance on events and comments can be federated, you can&#39;t block people right now, and moderators actions are rather limited, but this <strong>will definitely get fixed over time</strong> until first stable version next year.</p><p></p><p>Anyway, if you want to come up with some feedback, head over to our forum or - if you feel you have technical skills and are familiar with it - on our Gitlab repository.</p><p></p><p>Also, to people that want to set Mobilizon themselves even though we really don&#39;t advise to do that for now, we have a little documentation but it&#39;s quite the early days and you&#39;ll probably need some help. No worries, you can chat with us on our Forum or though our Matrix channel.</p><p></p><p>Check our website for more informations and follow us on Twitter or Mastodon.</p>"
  end

  describe "build_tags/1" do
    test "it returns a a dictionary tags" do
      object_tags = [
        "fediverse",
        "mastodon",
        "nextcloud",
        %{
          "href" => "https://kawen.space/users/lain",
          "name" => "@lain@kawen.space",
          "type" => "Mention"
        }
      ]

      assert StatusView.build_tags(object_tags) == [
               %{name: "fediverse", url: "http://localhost:4001/tag/fediverse"},
               %{name: "mastodon", url: "http://localhost:4001/tag/mastodon"},
               %{name: "nextcloud", url: "http://localhost:4001/tag/nextcloud"}
             ]
    end
  end

  describe "rich media cards" do
    test "a rich media card without a site name renders correctly" do
      page_url = "https://example.com"

      {:ok, card} =
        Card.create(page_url, %{
          "image" => page_url <> "/example.jpg",
          "title" => "Example website"
        })

      %{provider_name: "example.com"} = StatusView.render("card.json", card)
    end

    test "a rich media card without a site name or image renders correctly" do
      page_url = "https://example.com"

      fields = %{
        "url" => page_url,
        "title" => "Example website"
      }

      {:ok, card} = Card.create(page_url, fields)

      %{provider_name: "example.com"} = StatusView.render("card.json", card)
    end

    test "a rich media card without an image renders correctly" do
      page_url = "https://example.com"

      fields = %{
        "url" => page_url,
        "site_name" => "Example site name",
        "title" => "Example website"
      }

      {:ok, card} = Card.create(page_url, fields)

      %{provider_name: "example.com"} = StatusView.render("card.json", card)
    end

    test "a rich media card with all relevant data renders correctly" do
      page_url = "https://example.com"

      fields = %{
        "url" => page_url,
        "site_name" => "Example site name",
        "title" => "Example website",
        "image" => page_url <> "/example.jpg",
        "description" => "Example description"
      }

      {:ok, card} = Card.create(page_url, fields)

      %{provider_name: "example.com"} = StatusView.render("card.json", card)
    end

    test "a rich media card has all media proxied" do
      clear_config([:media_proxy, :enabled], true)
      clear_config([:media_preview_proxy, :enabled])

      ConfigMock
      |> stub_with(Pleroma.Test.StaticConfig)

      page_url = "https://example.com"

      fields = %{
        "url" => page_url,
        "site_name" => "Example site name",
        "title" => "Example website",
        "image" => page_url <> "/example.jpg",
        "audio" => page_url <> "/example.ogg",
        "video" => page_url <> "/example.mp4",
        "description" => "Example description"
      }

      {:ok, card} = Card.create(page_url, fields)

      %{
        provider_name: "example.com",
        image: image,
        pleroma: %{opengraph: og}
      } = StatusView.render("card.json", card)

      assert String.match?(image, ~r/\/proxy\//)
      assert String.match?(og["image"], ~r/\/proxy\//)
      assert String.match?(og["audio"], ~r/\/proxy\//)
      assert String.match?(og["video"], ~r/\/proxy\//)
    end

    test "a rich media card proxies whitelisted browser media" do
      clear_config([:media_proxy, :enabled], true)
      clear_config([:media_proxy, :whitelist], ["https://cdn.example.com"])
      clear_config([:media_preview_proxy, :enabled])

      ConfigMock
      |> stub_with(Pleroma.Test.StaticConfig)

      page_url = "https://publisher.example.com/story"
      image_url = "https://cdn.example.com/image.jpg"
      thumbnail_url = "https://cdn.example.com/thumbnail.jpg"
      audio_url = "https://cdn.example.com/audio.ogg"
      video_url = "https://cdn.example.com/video.mp4"

      {:ok, card} =
        Card.create(page_url, %{
          "url" => page_url,
          "image" => image_url,
          "thumbnail_url" => thumbnail_url,
          "audio" => audio_url,
          "video" => video_url
        })

      %{image: image, pleroma: %{opengraph: og}} = StatusView.render("card.json", card)

      assert String.match?(image, ~r/\/proxy\//)
      assert String.match?(og["image"], ~r/\/proxy\//)
      assert String.match?(og["thumbnail_url"], ~r/\/proxy\//)
      assert String.match?(og["audio"], ~r/\/proxy\//)
      assert String.match?(og["video"], ~r/\/proxy\//)
      refute og["thumbnail_url"] == thumbnail_url
      refute image == image_url
    end
  end

  test "does not embed a relationship in the account" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, activity} =
      CommonAPI.post(user, %{
        status: "drink more water"
      })

    result = StatusView.render("show.json", %{activity: activity, for: other_user})

    assert result[:account][:pleroma][:relationship] == %{}
    assert_schema(result, "Status", Pleroma.Web.ApiSpec.spec())
  end

  test "does not embed a relationship in the account in reposts" do
    user = insert(:user)
    other_user = insert(:user)

    {:ok, activity} =
      CommonAPI.post(user, %{
        status: "˙˙ɐʎns"
      })

    {:ok, activity} = CommonAPI.repeat(activity.id, other_user)

    result = StatusView.render("show.json", %{activity: activity, for: user})

    assert result[:account][:pleroma][:relationship] == %{}
    assert result[:reblog][:account][:pleroma][:relationship] == %{}
    assert_schema(result, "Status", Pleroma.Web.ApiSpec.spec())
  end

  test "visibility/list" do
    user = insert(:user)

    {:ok, list} = Pleroma.List.create("foo", user)

    {:ok, activity} = CommonAPI.post(user, %{status: "foobar", visibility: "list:#{list.id}"})

    assert is_nil(StatusView.render("show.json", activity: activity))
    status = StatusView.render("show.json", activity: activity, for: user)

    assert status.visibility == "list"
  end

  test "has a field for parent visibility" do
    user = insert(:user)
    poster = insert(:user)

    {:ok, invisible} = CommonAPI.post(poster, %{status: "hey", visibility: "private"})

    {:ok, visible} =
      CommonAPI.post(poster, %{
        status: "hey @#{user.nickname}",
        visibility: "private",
        in_reply_to_id: invisible.id
      })

    # A local private reply cannot enlarge its protected parent audience.
    assert is_nil(StatusView.render("show.json", activity: visible, for: user))

    # A remote public child can still refer to an inaccessible parent.
    # Model that envelope without bypassing the local composer safeguards.
    {:ok, public_child} = CommonAPI.post(poster, %{status: "Public child"})
    object = Pleroma.Object.normalize(public_child, fetch: false)
    object = %{object | data: Map.put(object.data, "inReplyTo", invisible.data["object"])}
    visible = %{public_child | object: object}

    status = StatusView.render("show.json", activity: visible, for: user)
    refute status.pleroma.parent_visible

    status = StatusView.render("show.json", activity: visible, for: poster)
    assert status.pleroma.parent_visible
  end

  test "it shows edited_at" do
    poster = insert(:user)

    {:ok, post} = CommonAPI.post(poster, %{status: "hey"})

    status = StatusView.render("show.json", activity: post)
    refute status.edited_at

    {:ok, _} = CommonAPI.update(poster, post, %{status: "mew mew"})
    edited = Pleroma.Activity.normalize(post)

    status = StatusView.render("show.json", activity: edited)
    assert status.edited_at
  end

  test "with a source object" do
    note =
      insert(:note,
        data: %{"source" => %{"content" => "object source", "mediaType" => "text/markdown"}}
      )

    activity = insert(:note_activity, note: note)

    status = StatusView.render("show.json", activity: activity, with_source: true)
    assert status.text == "object source"
  end

  describe "source.json" do
    test "with a source object, renders both source and content type" do
      note =
        insert(:note,
          data: %{"source" => %{"content" => "object source", "mediaType" => "text/markdown"}}
        )

      activity = insert(:note_activity, note: note)

      status = StatusView.render("source.json", activity: activity)
      assert status.text == "object source"
      assert status.content_type == "text/markdown"
    end

    test "with a source string, renders source and put text/plain as the content type" do
      note = insert(:note, data: %{"source" => "string source"})
      activity = insert(:note_activity, note: note)

      status = StatusView.render("source.json", activity: activity)
      assert status.text == "string source"
      assert status.content_type == "text/plain"
    end
  end
end

# End of status_view_test.exs

# end of status_view_test.exs
