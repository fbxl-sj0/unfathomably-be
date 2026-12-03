# Unfathomably BE - featured_envelope_test.exs
# Covers featured Create references, pin limits, and authenticated fetch scheduling.
# Does not trust or import collection-embedded content, or contact real peers.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.FeaturedEnvelopeTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Mock
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Workers.RemoteFetcherWorker

  test "featured Create envelopes refer to their embedded post, not the activity" do
    id = "https://snac.example/alice/p/1"
    envelope = %{"type" => "Create", "id" => id <> "/Create", "object" => %{"id" => id}}

    assert {:ok, pins} =
             ActivityPub.fetch_and_prepare_featured_from_ap_id(%{
               "type" => "OrderedCollection",
               "orderedItems" => [envelope]
             })

    assert Map.keys(pins) == [id]
  end

  test "featured Create envelopes may contain an object URI" do
    id = "https://snac.example/alice/p/2"

    pins =
      ActivityPub.pin_data_from_featured_collection(%{
        "type" => "CollectionPage",
        "items" => [%{"type" => "Create", "id" => id <> "/Create", "object" => id}]
      })

    assert Map.keys(pins) == [id]
  end

  test "ordinary URI and embedded object pins keep working" do
    ids = ["https://peer.example/objects/1", "https://peer.example/objects/2"]

    pins =
      ActivityPub.pin_data_from_featured_collection(%{
        "type" => "OrderedCollectionPage",
        "orderedItems" => [hd(ids), %{"type" => "Note", "id" => List.last(ids)}]
      })

    assert Enum.sort(Map.keys(pins)) == ids
  end

  test "malformed Create objects do not fall back to their envelope IDs" do
    items =
      for object <- [nil, "", [], %{}, %{"id" => nil}, %{"id" => ""}] do
        %{"type" => "Create", "id" => "https://peer.example/invalid/Create", "object" => object}
      end

    assert %{} ==
             ActivityPub.pin_data_from_featured_collection(%{
               "type" => "OrderedCollection",
               "orderedItems" => items
             })
  end

  test "duplicate envelopes do not consume the distinct pin budget" do
    first = "https://peer.example/objects/first"
    second = "https://peer.example/objects/second"
    repeated = %{"type" => "Create", "object" => %{"id" => first}}

    pins =
      ActivityPub.pin_data_from_featured_collection(%{
        "type" => "OrderedCollection",
        "orderedItems" => List.duplicate(repeated, 150) ++ [second]
      })

    assert Map.has_key?(pins, first)
    assert Map.has_key?(pins, second)
  end

  test "embedded content is fetched from its own origin instead of being trusted" do
    id = "https://featured-target.example/objects/1"
    envelope_id = "https://collection.example/activities/1"

    pins =
      ActivityPub.pin_data_from_featured_collection(%{
        "type" => "OrderedCollection",
        "orderedItems" => [
          %{
            "type" => "Create",
            "id" => envelope_id,
            "object" => %{"id" => id, "type" => "Note", "content" => "untrusted body"}
          }
        ]
      })

    ActivityPub.enqueue_pin_fetches(%{pinned_objects: pins})

    assert_enqueued(worker: RemoteFetcherWorker, args: %{"op" => "fetch_remote", "id" => id})
    refute_enqueued(worker: RemoteFetcherWorker, args: %{"id" => envelope_id})
    assert is_nil(Object.get_by_ap_id(id))
  end

  test "pin hydration uses batched availability rather than scalar object lookups" do
    known_id = "https://featured-batch.example/objects/known"
    missing_id = "https://featured-batch.example/objects/missing"
    insert(:note, data: %{"id" => known_id, "type" => "Note"})

    with_mock Object, [:passthrough],
      get_cached_by_ap_id: fn _ -> flunk("Unexpected per-pin object lookup") end do
      assert :ok =
               ActivityPub.enqueue_pin_fetches(%{
                 pinned_objects: %{known_id => "old", missing_id => "new"}
               })

      assert_enqueued(worker: RemoteFetcherWorker, args: %{"id" => missing_id})
      refute_enqueued(worker: RemoteFetcherWorker, args: %{"id" => known_id})
    end
  end
end

# end of featured_envelope_test.exs
