# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.BuilderTest do
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.CommonAPI.ActivityDraft
  use Pleroma.DataCase

  import Pleroma.Factory
  require Pleroma.Constants

  describe "note/1" do
    test "returns note data" do
      user = insert(:user)
      note = insert(:note)
      user2 = insert(:user)
      user3 = insert(:user)

      draft = %ActivityDraft{
        user: user,
        to: [user2.ap_id],
        context: "2hu",
        content_html: "<h1>This is :moominmamma: note</h1>",
        in_reply_to: note.id,
        tags: [name: "jimm"],
        summary: "test summary",
        cc: [user3.ap_id],
        extra: %{"custom_tag" => "test"}
      }

      expected = %{
        "actor" => user.ap_id,
        "attachment" => [],
        "cc" => [user3.ap_id],
        "content" => "<h1>This is :moominmamma: note</h1>",
        "context" => "2hu",
        "interactionPolicy" => %{
          "canQuote" => %{
            "automaticApproval" => ["https://www.w3.org/ns/activitystreams#Public"],
            "manualApproval" => []
          }
        },
        "sensitive" => false,
        "summary" => "test summary",
        "tag" => ["jimm"],
        "to" => [user2.ap_id],
        "type" => "Note",
        "custom_tag" => "test"
      }

      assert {:ok, ^expected, []} = Builder.note(draft)
    end

    test "quote post" do
      user = insert(:user)
      note = insert(:note)

      draft = %ActivityDraft{
        user: user,
        context: "2hu",
        content_html: "<h1>This is :moominmamma: note</h1>",
        quote_post: note,
        extra: %{}
      }

      expected = %{
        "actor" => user.ap_id,
        "attachment" => [],
        "content" => "<h1>This is :moominmamma: note</h1>",
        "context" => "2hu",
        "sensitive" => false,
        "type" => "Note",
        "quote" => note.data["id"],
        "quoteUrl" => note.data["id"],
        "interactionPolicy" => %{
          "canQuote" => %{
            "automaticApproval" => ["https://www.w3.org/ns/activitystreams#Public"],
            "manualApproval" => []
          }
        },
        "cc" => [],
        "summary" => nil,
        "tag" => [],
        "to" => []
      }

      assert {:ok, ^expected, []} = Builder.note(draft)
    end
  end

  describe "quote_request/3" do
    test "inlines a federation-ready local quote instrument" do
      actor = insert(:user)
      quoted_object = insert(:note)

      quote_object =
        insert(:note,
          user: actor,
          data: %{
            "id" => "https://local.example/objects/quote",
            "type" => "Note",
            "actor" => actor.ap_id,
            "content" => "Quoted commentary",
            "quoteUrl" => quoted_object.data["id"],
            "likes" => [actor.ap_id]
          }
        )

      assert {:ok, data, []} = Builder.quote_request(actor, quote_object, quoted_object)
      assert data["type"] == "QuoteRequest"
      assert data["object"] == quoted_object.data["id"]
      assert data["instrument"]["id"] == quote_object.data["id"]
      assert data["instrument"]["quoteUrl"] == quoted_object.data["id"]
      refute Map.has_key?(data["instrument"], "likes")
    end
  end

  describe "emoji_react/3" do
    test "does not crash when the target object has malformed addressing" do
      actor = insert(:user)

      object = %Pleroma.Object{
        data: %{
          "id" => "https://remote.example/objects/bad-addressing",
          "actor" => "https://remote.example/users/missing",
          "type" => "Note",
          "to" => nil,
          "cc" => %{"bad" => "shape"}
        }
      }

      assert {:ok, data, []} = Builder.emoji_react(actor, object, "\u{1F44D}")
      assert data["type"] == "EmojiReact"
      assert data["object"] == object.data["id"]
      assert data["to"] == [object.data["actor"]]
      assert data["cc"] == []
    end

    test "does not address the Public collection" do
      actor = insert(:user)
      remote_author = "https://remote.example/users/alice"

      object = %Pleroma.Object{
        data: %{
          "id" => "https://remote.example/objects/public-note",
          "actor" => remote_author,
          "type" => "Note",
          "to" => [Pleroma.Constants.as_public()],
          "cc" => []
        }
      }

      assert {:ok, data, []} = Builder.emoji_react(actor, object, "\u{1F44D}")
      refute Pleroma.Constants.as_public() in (data["to"] ++ data["cc"])
      assert remote_author in data["to"]
    end
  end

  describe "like/2" do
    test "uses the object identifier as context for a contextless native resource" do
      actor = insert(:user)

      object = %Pleroma.Object{
        data: %{
          "id" => "https://activitypods.example/alice/data/project-1",
          "actor" => "https://activitypods.example/alice",
          "type" => "pair:Project",
          "to" => [actor.ap_id],
          "cc" => [Pleroma.Constants.as_public()]
        }
      }

      assert {:ok, data, []} = Builder.like(actor, object)
      assert data["context"] == object.data["id"]
      refute Pleroma.Constants.as_public() in (data["to"] ++ data["cc"])
    end

    test "uses the canonical object ID instead of the human-facing URL" do
      actor = insert(:user)
      canonical_id = "https://activitypods.example/alice/objects/offer-2"

      object = %Pleroma.Object{
        data: %{
          "id" => canonical_id,
          "url" => "https://activitypods.example/alice/offers/offer-2",
          "actor" => "https://activitypods.example/alice",
          "type" => "Offer",
          "to" => [actor.ap_id],
          "cc" => [Pleroma.Constants.as_public()]
        }
      }

      assert {:ok, data, []} = Builder.like(actor, object)
      assert data["object"] == canonical_id
    end

    test "addresses an alien resource authority when it has no actor field" do
      actor = insert(:user)
      remote_author = "https://activitypods.example/alice"

      object = %Pleroma.Object{
        data: %{
          "id" => "https://activitypods.example/alice/data/offer-1",
          "attributedTo" => remote_author,
          "type" => "maid:Offer",
          "to" => [actor.ap_id],
          "cc" => [Pleroma.Constants.as_public()]
        }
      }

      assert {:ok, data, []} = Builder.like(actor, object)
      assert remote_author in data["to"]
    end
  end

  describe "event/1" do
    test "omits absent optional properties from a sparse Event" do
      user = insert(:user)

      draft = %ActivityDraft{
        user: user,
        params: %{name: "Community picnic"},
        content_html: "Bring lunch",
        context: "picnic-context",
        to: [Pleroma.Constants.as_public()],
        cc: []
      }

      assert {:ok, data, []} = Builder.event(draft)
      assert data["type"] == "Event"
      assert data["name"] == "Community picnic"
      assert data["to"] == [Pleroma.Constants.as_public()]
      assert data["cc"] == []
      refute Map.has_key?(data, "location")
      refute Map.has_key?(data, "location_id")
      refute Map.has_key?(data, "location_provider")
      refute Map.has_key?(data, "startTime")
      refute Map.has_key?(data, "endTime")
    end

    test "retains supplied Event location and schedule properties" do
      user = insert(:user)
      location = %{"type" => "Place", "name" => "Riverside Park"}

      draft = %ActivityDraft{
        user: user,
        params: %{name: "Community picnic", timezone: "America/Toronto"},
        location: location,
        location_id: "place-7",
        location_provider: "openstreetmap",
        start_time: "2026-08-28T16:00:00Z",
        end_time: "2026-08-28T18:00:00Z"
      }

      assert {:ok, data, []} = Builder.event(draft)
      assert data["location"] == location
      assert data["location_id"] == "place-7"
      assert data["location_provider"] == "openstreetmap"
      assert data["startTime"] == "2026-08-28T16:00:00Z"
      assert data["endTime"] == "2026-08-28T18:00:00Z"
      assert data["timezone"] == "America/Toronto"
    end
  end

  describe "delete/2" do
    test "event joins explicitly address a remote organizer" do
      attendee = insert(:user)
      organizer = "https://friendica.example/profile/organizer"

      event = %Pleroma.Object{
        data: %{
          "id" => "https://friendica.example/events/community-picnic",
          "actor" => %{"id" => organizer, "type" => "Person"},
          "type" => "Event",
          "to" => [Pleroma.Constants.as_public()],
          "cc" => []
        }
      }

      assert {:ok, data, []} = Builder.join(attendee, event, "Going")
      assert data["type"] == "Join"
      assert data["participationMessage"] == "Going"
      assert organizer in data["to"]
    end

    test "does not crash when the deleted object has malformed addressing" do
      actor = insert(:user)
      mentioned = insert(:user)

      {:ok, object} =
        Pleroma.Object.create(%{
          "id" => "https://remote.example/objects/delete-with-bad-addressing",
          "actor" => "https://remote.example/users/alice",
          "type" => "Note",
          "to" => %{"bad" => "shape"},
          "cc" => [mentioned.ap_id, nil, %{"id" => "https://ignored.example/users/bob"}]
        })

      assert {:ok, data, []} = Builder.delete(actor, object.data["id"])
      assert data["type"] == "Delete"
      assert data["object"] == object.data["id"]
      assert data["to"] == [mentioned.ap_id]
    end
  end
end
