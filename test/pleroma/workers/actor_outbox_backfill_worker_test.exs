# Unfathomably: bounded post-follow ActivityPub backfill tests
#
# File: actor_outbox_backfill_worker_test.exs
#
# Purpose:
#   Verify that outbox item selection is bounded, canonical, and same-origin
#   before any durable remote-fetch jobs are scheduled.
#
# This file intentionally does not contact a remote ActivityPub server.

defmodule Pleroma.Workers.ActorOutboxBackfillWorkerTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Workers.ActorOutboxBackfillWorker

  test "selects bounded same-origin canonical identifiers" do
    actor = "https://social.example/users/alice"

    collection = %{
      "orderedItems" => [
        %{"id" => "https://social.example/activities/1"},
        "https://social.example/activities/2",
        %{"href" => "https://social.example/activities/3"},
        "https://other.example/activities/4",
        "javascript:alert(1)",
        nil
      ]
    }

    assert ActorOutboxBackfillWorker.collection_item_ids(collection, actor, 2) == [
             "https://social.example/activities/1",
             "https://social.example/activities/2"
           ]
  end

  test "does not collapse scheme or port when checking actor authority" do
    actor = "https://social.example/users/alice"

    collection = %{
      "items" => [
        "http://social.example/activities/http",
        "https://social.example:8443/activities/alternate-port",
        "https://social.example/activities/valid"
      ]
    }

    assert ActorOutboxBackfillWorker.collection_item_ids(collection, actor, 20) == [
             "https://social.example/activities/valid"
           ]
  end

  test "rejects local recursive references and credential-bearing URLs" do
    collection = %{
      "items" => [
        "https://user:password@remote.example/activities/1",
        "https://local.example/activities/2"
      ]
    }

    assert ActorOutboxBackfillWorker.collection_item_ids(
             collection,
             "https://remote.example/users/alice",
             20
           ) == []
  end

  test "excludes explicitly advertised control activities and tombstones" do
    actor = "https://social.example/users/alice"

    for type <-
          ~w(Accept Reject TentativeAccept TentativeReject Follow Undo Like Dislike EmojiReact Delete Block Flag Read View Tombstone),
        wire_type <- [
          type,
          "as:" <> type,
          "https://www.w3.org/ns/activitystreams#" <> type,
          ["https://extension.example/Control", type]
        ] do
      collection = %{"items" => [%{"id" => actor <> "/control", "type" => wire_type}]}
      assert ActorOutboxBackfillWorker.collection_item_ids(collection, actor, 20) == []
    end
  end

  test "excludes nested controls inside advertised post wrappers" do
    actor = "https://social.example/users/alice"

    for wrapper <- ~w(Announce Create Update Add) do
      collection = %{
        "orderedItems" => [
          %{
            "id" => actor <> "/wrapped-control",
            "type" => wrapper,
            "object" => %{
              "type" => "Announce",
              "object" => %{
                "type" => "Undo",
                "object" => %{"type" => "Like", "object" => %{"type" => "Tombstone"}}
              }
            }
          }
        ]
      }

      assert ActorOutboxBackfillWorker.collection_item_ids(collection, actor, 20) == []
    end
  end

  test "rejects null wrapper objects before the budget but keeps compact references" do
    actor = "https://social.example/users/alice"

    null_wrappers =
      Enum.map(~w(Announce Create Update Add), fn wrapper ->
        %{
          "id" => actor <> "/null-" <> String.downcase(wrapper),
          "type" => wrapper,
          "object" => nil
        }
      end)

    collection = %{
      "orderedItems" =>
        null_wrappers ++
          [
            %{
              "id" => actor <> "/nested-null-object",
              "type" => "Announce",
              "object" => %{"type" => "Create", "object" => nil}
            },
            %{
              "id" => actor <> "/compact-reference",
              "type" => "Create",
              "object" => actor <> "/objects/compact"
            },
            %{"id" => actor <> "/absent-object", "type" => "Update"}
          ]
    }

    assert ActorOutboxBackfillWorker.collection_item_ids(collection, actor, 1) ==
             [actor <> "/compact-reference"]

    assert ActorOutboxBackfillWorker.collection_item_ids(collection, actor, 2) ==
             [actor <> "/compact-reference", actor <> "/absent-object"]
  end

  test "control activities do not consume the recent post budget" do
    actor = "https://social.example/users/alice"

    collection = %{
      "orderedItems" => [
        %{"id" => actor <> "/follow", "type" => "Follow"},
        %{"id" => actor <> "/delete", "type" => "Delete", "object" => nil},
        %{
          "id" => actor <> "/undo-announce",
          "type" => "Announce",
          "object" => %{"type" => "Undo"}
        },
        %{
          "id" => actor <> "/post",
          "type" => "Announce",
          "object" => %{"type" => "Create", "object" => %{"type" => "Note"}}
        },
        %{"id" => actor <> "/later-post", "type" => "Create"}
      ]
    }

    assert ActorOutboxBackfillWorker.collection_item_ids(collection, actor, 1) ==
             [actor <> "/post"]
  end

  test "retains specialized and unknown objects without trusting inline bodies" do
    actor = "https://social.example/users/alice"

    for type <-
          ~w(Note Article Page Question Event Book Edition Review Audio Video Document Offer Move Listen Repository Trail CustomObject) do
      collection = %{
        "items" => [
          %{
            "id" => actor <> "/envelope",
            "type" => "Announce",
            "object" => %{"type" => type, "id" => "https://other.example/object"}
          }
        ]
      }

      assert ActorOutboxBackfillWorker.collection_item_ids(collection, actor, 20) ==
               [actor <> "/envelope"]
    end
  end

  test "retains opaque and compact references for contained fetching" do
    actor = "https://social.example/users/alice"

    collection = %{
      "items" => [
        actor <> "/opaque",
        %{"href" => actor <> "/link", "type" => "Link"},
        %{"id" => actor <> "/compact", "type" => "Announce", "object" => actor <> "/object"},
        %{"id" => actor <> "/id-only"},
        %{"id" => actor <> "/unknown-type", "type" => %{"unexpected" => "value"}}
      ]
    }

    assert ActorOutboxBackfillWorker.collection_item_ids(collection, actor, 20) ==
             Enum.map(~w(opaque link compact id-only unknown-type), &(actor <> "/" <> &1))
  end

  test "bounds inline inspection without recursing through arbitrary remote data" do
    actor = "https://social.example/users/alice"

    nested =
      Enum.reduce(1..100, %{"type" => "Note"}, fn _, object ->
        %{"type" => "Announce", "object" => object}
      end)

    collection = %{"items" => [Map.put(nested, "id", actor <> "/deep")]}

    assert ActorOutboxBackfillWorker.collection_item_ids(collection, actor, 20) ==
             [actor <> "/deep"]
  end
end

# end of actor_outbox_backfill_worker_test.exs
