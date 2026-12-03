# Unfathomably BE - common_fixes_test.exs
# Covers shared ActivityPub normalization without remote network requests.
# Owns input-shape regressions, not HTTP authentication or frontend rendering.
# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ObjectValidators.CommonFixesTest do
  use Pleroma.DataCase, async: true

  require Pleroma.Constants

  alias Pleroma.Constants
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ObjectValidators.ArticleNotePageValidator
  alias Pleroma.Web.ActivityPub.ObjectValidators.CommonFixes

  import Pleroma.Factory

  describe "cast_and_filter_recipients/4" do
    test "preserves sparse-index recipients before object schema validation" do
      alice = "https://remote.example/users/alice"
      bob = "https://remote.example/users/bob"
      data = %{"to" => %{"0" => bob, "2" => alice, "9" => bob}}

      assert %{"to" => [^alice, ^bob]} =
               CommonFixes.cast_and_filter_recipients(data, "to", nil)
    end

    test "still filters unrelated follower collections from indexed recipients" do
      followers = "https://remote.example/users/alice/followers"
      reader = "https://remote.example/users/reader"

      data = %{
        "cc" => %{
          "0" => followers,
          "2" => "https://remote.example/users/other/followers",
          "4" => reader
        }
      }

      fixed = CommonFixes.cast_and_filter_recipients(data, "cc", followers)
      assert fixed["cc"] == Enum.sort([followers, reader])
    end

    test "does not reinterpret malformed recipient objects" do
      actor = "https://remote.example/users/alice"

      for value <- [%{"audience" => actor}, %{"0" => actor, "2" => nil}] do
        assert %{"to" => []} =
                 CommonFixes.cast_and_filter_recipients(%{"to" => value}, "to", nil)
      end
    end

    test "drops non-string list members and preserves embedded recipient references" do
      actor = "https://remote.example/users/alice"
      group = "https://remote.example/groups/reading"

      data = %{
        "to" => [nil, 17, false, %{"id" => actor}, %{"href" => group}]
      }

      assert %{"to" => recipients} =
               CommonFixes.cast_and_filter_recipients(data, "to", nil)

      assert Enum.sort(recipients) == Enum.sort([actor, group])
    end
  end

  describe "fix_quote_url/1" do
    test "normalizes supported JSON-LD quote IRI representations" do
      url = "https://remote.example/objects/quoted"

      for value <- [url, %{"@id" => url}, %{"@value" => url}, %{"id" => url}] do
        assert CommonFixes.fix_quote_url(%{"quoteUrl" => value})["quoteUrl"] == url
      end
    end

    test "drops malformed optional quote references instead of rejecting the post" do
      for value <- [
            "",
            "/",
            "not a URL",
            "https://remote.example:bad/quote",
            42,
            [],
            %{"@id" => "/"},
            %{"@value" => false},
            "https://remote.example/" <> String.duplicate("x", 2_048)
          ] do
        fixed = CommonFixes.fix_quote_url(%{"quoteUrl" => value, "content" => "Keep this."})
        refute Map.has_key?(fixed, "quoteUrl")
        assert fixed["content"] == "Keep this."
      end
    end

    test "does not reinterpret explicit quote withdrawal as missing metadata" do
      data = %{"quoteUrl" => nil, "quoteUri" => "https://remote.example/old-quote"}
      assert CommonFixes.fix_quote_url(data) == data
    end

    test "validates legacy quote aliases and Link targets by the same rules" do
      for key <- ["quoteUri", "quoteURL", "_misskey_quote", "quote"] do
        refute Map.has_key?(CommonFixes.fix_quote_url(%{key => "/"}), "quoteUrl")
      end

      data = %{
        "tag" => [
          %{
            "type" => "Link",
            "mediaType" => "application/activity+json",
            "rel" => "https://misskey-hub.net/ns#_misskey_quote",
            "href" => "/"
          }
        ]
      }

      refute Map.has_key?(CommonFixes.fix_quote_url(data), "quoteUrl")
    end

    test "an incoming Note remains valid when its optional quote URI is malformed" do
      actor = insert(:user, local: false)

      data = %{
        "id" => actor.ap_id <> "/notes/malformed-quote",
        "type" => "Note",
        "attributedTo" => actor.ap_id,
        "content" => "<p>This post still matters.</p>",
        "published" => DateTime.to_iso8601(DateTime.utc_now()),
        "to" => [Constants.as_public()],
        "cc" => [],
        "quoteUrl" => "https://remote.example:bad/quote"
      }

      changeset = ArticleNotePageValidator.cast_and_validate(data)
      assert changeset.valid?
      assert Ecto.Changeset.get_field(changeset, :content) == data["content"]
      assert is_nil(Ecto.Changeset.get_field(changeset, :quoteUrl))
    end

    test "does not treat BookWyrm quotation text as an object reference" do
      quotation = %{
        "id" => "https://books.example/user/alice/quotation/123",
        "type" => "Quotation",
        "quote" => "A passage from the book."
      }

      assert ^quotation = CommonFixes.fix_quote_url(quotation)
      refute Map.has_key?(CommonFixes.fix_quote_url(quotation), "quoteUrl")
    end

    test "continues to normalize Hubzilla quote object references" do
      quote_url = "https://social.example/objects/quoted"

      fixed =
        CommonFixes.fix_quote_url(%{
          "id" => "https://hub.example/item/123",
          "type" => "Note",
          "quote" => quote_url
        })

      assert fixed["quoteUrl"] == quote_url
    end

    test "normalizes an FEP-e232 quote Link tag" do
      quote_url = "https://remote.example/objects/quoted"

      fixed =
        CommonFixes.fix_quote_url(%{
          "tag" => [
            %{
              "type" => "Link",
              "mediaType" => "application/activity+json",
              "rel" => ["alternate", "https://misskey-hub.net/ns#_misskey_quote"],
              "href" => quote_url
            }
          ]
        })

      assert fixed["quoteUrl"] == quote_url
    end

    test "does not treat an unrelated ActivityPub Link tag as a quote" do
      data = %{
        "tag" => [
          %{
            "type" => "Link",
            "mediaType" => "application/activity+json",
            "rel" => "alternate",
            "href" => "https://remote.example/objects/unrelated"
          }
        ]
      }

      assert ^data = CommonFixes.fix_quote_url(data)
    end
  end

  describe "fix_activity_addressing/1" do
    test "normalizes embedded actor objects before recipient fixing" do
      user = insert(:user, local: false)

      activity = %{
        "id" => "https://remote.example/activities/1",
        "type" => "Like",
        "actor" => %{"id" => user.ap_id, "type" => "Person"},
        "to" => ["Public"],
        "cc" => []
      }

      fixed = CommonFixes.fix_activity_addressing(activity)

      assert fixed["actor"] == user.ap_id
      assert Pleroma.Constants.as_public() in fixed["to"]
    end

    test "leaves unknown malformed actors for validation instead of raising" do
      activity = %{
        "id" => "https://remote.example/activities/2",
        "type" => "Like",
        "actor" => %{"type" => "Person"},
        "to" => ["Public"],
        "cc" => []
      }

      assert ^activity = CommonFixes.fix_activity_addressing(activity)
    end
  end

  describe "fix_object_action_recipients/2" do
    test "normalizes malformed to values before removing the object actor" do
      actor = "https://remote.example/users/alice"

      data = %{
        "type" => "Like",
        "actor" => actor,
        "to" => %{"id" => actor}
      }

      object = %Object{data: %{"actor" => actor}}

      assert %{"to" => []} = CommonFixes.fix_object_action_recipients(data, object)
    end

    test "normalizes malformed to values before adding the object actor" do
      actor = "https://remote.example/users/alice"
      object_actor = "https://remote.example/users/bob"
      existing = "https://remote.example/users/carol"

      data = %{
        "type" => "Like",
        "actor" => actor,
        "to" => [%{"href" => existing}, nil, %{"bad" => "shape"}]
      }

      object = %Object{data: %{"actor" => object_actor}}

      assert %{"to" => to} = CommonFixes.fix_object_action_recipients(data, object)
      assert Enum.sort(to) == Enum.sort([existing, object_actor])
    end

    test "leaves recipients unchanged when the target object has no actor" do
      data = %{
        "actor" => "https://lemmy.example/u/alice",
        "object" => "https://lemmy.example/post/1",
        "to" => [],
        "type" => "EmojiReact"
      }

      object = %Object{
        data: %{
          "deleted" => "2026-07-02T07:31:16Z",
          "formerType" => "Page",
          "id" => "https://lemmy.example/post/1",
          "type" => "Tombstone"
        }
      }

      assert ^data = CommonFixes.fix_object_action_recipients(data, object)
    end
  end

  describe "fix_activity_context/2" do
    test "uses the object id as context when the object has no explicit context" do
      data = %{
        "id" => "https://lemmy.world/activities/announce/like/1",
        "type" => "Like",
        "actor" => "https://remote.example/users/alice",
        "object" => "https://lemmy.example/post/1",
        "to" => [],
        "cc" => []
      }

      object = %Object{
        data: %{
          "id" => "https://lemmy.example/post/1",
          "type" => "Tombstone",
          "deleted" => "2026-06-29T10:44:17.964389Z"
        }
      }

      assert %{"context" => "https://lemmy.example/post/1"} =
               CommonFixes.fix_activity_context(data, object)
    end
  end

  describe "fix_object_defaults/1" do
    test "leaves malformed attributedTo values for validation instead of raising" do
      data = %{
        "id" => "https://remote.example/objects/1",
        "type" => "Note",
        "attributedTo" => %{"type" => "Person"},
        "to" => ["Public"],
        "cc" => [%{"id" => "https://remote.example/users/alice/followers"}]
      }

      fixed = CommonFixes.fix_object_defaults(data)

      assert fixed["context"] == data["id"]
      assert Pleroma.Constants.as_public() in fixed["to"]
      assert "https://remote.example/users/alice/followers" in fixed["cc"]
    end

    test "normalizes recipients even when the attributed actor is unknown" do
      data = %{
        "id" => "https://unknown-actor.example/objects/1",
        "type" => "Note",
        "attributedTo" => "https://unknown-actor.example/users/alice",
        "to" => [%{"href" => "Public"}],
        "cc" => [%{"id" => "https://unknown-actor.example/users/alice/followers"}]
      }

      fixed = CommonFixes.fix_object_defaults(data)

      assert fixed["to"] == [Pleroma.Constants.as_public()]
      assert fixed["cc"] == ["https://unknown-actor.example/users/alice/followers"]
    end

    test "inherits group context from the replied-to object" do
      group =
        insert(:user,
          actor_type: "Group",
          local: true,
          ap_id: "https://local.example/users/group"
        )

      parent =
        insert(:note,
          data: %{
            "id" => "https://local.example/objects/group-root",
            "type" => "Page",
            "actor" => "https://remote.example/users/alice",
            "audience" => group.ap_id,
            "to" => [Pleroma.Constants.as_public(), group.ap_id],
            "cc" => []
          }
        )

      data = %{
        "id" => "https://remote.example/objects/reply",
        "type" => "Note",
        "attributedTo" => "https://remote.example/users/pat",
        "inReplyTo" => parent.data["id"],
        "to" => [Pleroma.Constants.as_public()],
        "cc" => ["https://remote.example/users/pat/followers"]
      }

      fixed = CommonFixes.fix_object_defaults(data)

      assert fixed["audience"] == [group.ap_id]
      assert fixed["pleroma_internal"]["addressed_groups"] == [group.ap_id]
    end

    test "treats a group mention tag as group addressing" do
      group =
        insert(:user,
          actor_type: "Group",
          local: true,
          ap_id: "https://local.example/users/group"
        )

      data = %{
        "id" => "https://remote.example/objects/group-mention",
        "type" => "Note",
        "attributedTo" => "https://remote.example/users/pat",
        "to" => [Pleroma.Constants.as_public()],
        "cc" => ["https://remote.example/users/pat/followers"],
        "tag" => [
          %{
            "type" => "Mention",
            "href" => group.ap_id,
            "name" => "@group@local.example"
          }
        ]
      }

      fixed = CommonFixes.fix_object_defaults(data)

      assert fixed["audience"] == [group.ap_id]
      assert fixed["pleroma_internal"]["addressed_groups"] == [group.ap_id]
    end

    test "treats a bare group WebFinger mention as group addressing" do
      group =
        insert(:user,
          actor_type: "Group",
          local: true,
          nickname: "group_text_addressing",
          ap_id: "https://local.example/users/group_text_addressing"
        )

      data = %{
        "id" => "https://remote.example/objects/group-content-mention",
        "type" => "Note",
        "attributedTo" => "https://remote.example/users/pat",
        "to" => [Pleroma.Constants.as_public()],
        "cc" => ["https://remote.example/users/pat/followers"],
        "content" => "@group_text_addressing@#{Pleroma.Web.Endpoint.host()} hello group"
      }

      fixed = CommonFixes.fix_object_defaults(data)

      assert fixed["audience"] == [group.ap_id]
      assert fixed["pleroma_internal"]["addressed_groups"] == [group.ap_id]
    end
  end
end

# end of common_fixes_test.exs
