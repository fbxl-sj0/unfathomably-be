# Unfathomably BE
# ----------------
#
# File: marketplace_test.exs
#
# Purpose:
#   Cover the opt-in boundary for specialised marketplace federation.
#
# Responsibilities:
#   - require explicit author consent before a local offer becomes a
#     Flohmarkt-compatible delivery payload
#   - preserve the normal public-offer metadata required by the adapter
#
# This file intentionally does NOT contact a remote marketplace server.

defmodule Pleroma.Web.ActivityPub.MarketplaceTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.FederationConnectorPeer
  alias Pleroma.FollowingRelationship
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.Marketplace

  @native_family "https://unfathomably.social/ns#family"

  test "requires explicit marketplace delivery consent" do
    seller = insert(:user)
    object = %Object{data: listing_data(seller, false)}

    assert {:error, :not_marketplace_listing} = Marketplace.flohmarkt_object(object, seller)

    object = %Object{data: listing_data(seller, true)}

    assert {:ok, listing} = Marketplace.flohmarkt_object(object, seller)
    assert listing["flohmarkt:data"]["currency"] == "CAD"
    assert listing["flohmarkt:data"]["price"] == "25.00"
    assert listing["tag"] == [%{"name" => "#radio", "type" => "Hashtag"}]

    assert %{
             "publishes" => %{
               "resourceQuantity" => %{"hasNumericalValue" => "1", "hasUnit" => "one"}
             },
             "type" => "Proposal"
           } = List.last(listing["attachment"])
  end

  test "translates listing revisions and closes sold listings for Flohmarkt peers" do
    seller = insert(:user)
    listing = listing_data(seller, true)

    update = %{
      "actor" => seller.ap_id,
      "bcc" => ["https://market.example/users/instance"],
      "cc" => ["https://market.example/users/instance"],
      "id" => seller.ap_id <> "/activities/update-marketplace-test-item",
      "object" => Map.put(listing, "price", "30.00"),
      "to" => [seller.ap_id <> "/followers"],
      "type" => "Update"
    }

    assert {:ok, translated} = Marketplace.prepare_activity_for_marketplace(update)
    assert translated["type"] == "Update"
    assert translated["to"] == ["https://www.w3.org/ns/activitystreams#Public"]
    assert translated["cc"] == []
    refute Map.has_key?(translated, "bcc")
    assert translated["object"]["flohmarkt:data"]["price"] == "30.00"

    assert translated["object"]["flohmarkt:data"]["coordinates"] == %{
             "lat" => 43.6532,
             "lng" => -79.3832
           }

    proposal = Enum.find(translated["object"]["attachment"], &(&1["type"] == "Proposal"))

    assert proposal["publishes"]["id"] == proposal["id"] <> "#primary"
    assert proposal["reciprocal"]["id"] == proposal["id"] <> "#reciprocal"
    assert proposal["reciprocal"]["resourceQuantity"]["hasUnit"] == "one"

    assert proposal["reciprocal"]["resourceConformsTo"] ==
             "https://www.wikidata.org/entity/Q1104069"

    assert proposal["location"] == %{
             "latitude" => 43.6532,
             "longitude" => -79.3832,
             "type" => "Place"
           }

    sold = put_in(update, ["object", "state"], "sold")

    assert {:ok, translated} = Marketplace.prepare_activity_for_marketplace(sold)
    assert translated["type"] == "Delete"
    assert translated["to"] == ["https://www.w3.org/ns/activitystreams#Public"]
    assert translated["cc"] == []
    assert translated["object"]["type"] == "Tombstone"
    assert translated["object"]["id"] =~ "/users/#{seller.nickname}/items/"

    delete = %{
      "actor" => seller.ap_id,
      "bcc" => ["https://market.example/users/instance"],
      "cc" => ["https://market.example/users/instance"],
      "object" => %{
        "formerType" => "maid:Offer",
        "id" => listing["id"],
        "type" => "Tombstone"
      },
      "to" => [seller.follower_address],
      "type" => "Delete"
    }

    assert {:ok, translated} = Marketplace.prepare_activity_for_marketplace(delete)
    assert translated["to"] == ["https://www.w3.org/ns/activitystreams#Public"]
    assert translated["cc"] == []
    refute Map.has_key?(translated, "bcc")
    assert translated["object"]["type"] == "Tombstone"
    assert translated["object"]["id"] =~ "/users/#{seller.nickname}/items/"
  end

  test "uses explicit global currency URLs in FEP-0837 proposals" do
    seller = insert(:user)
    currency_uri = "https://market.example/currencies/community-token"
    object = %Object{data: Map.put(listing_data(seller, true), "priceCurrency", currency_uri)}

    assert {:ok, listing} = Marketplace.flohmarkt_object(object, seller)
    proposal = Enum.find(listing["attachment"], &(&1["type"] == "Proposal"))

    assert proposal["reciprocal"]["resourceConformsTo"] == currency_uri
    assert proposal["reciprocal"]["resourceQuantity"]["hasUnit"] == "one"
    assert proposal["reciprocal"]["id"] == proposal["id"] <> "#reciprocal"
  end

  test "does not promote an unknown currency label to a global resource URL" do
    seller = insert(:user)

    object = %Object{
      data: Map.put(listing_data(seller, true), "priceCurrency", "community tokens")
    }

    assert {:ok, listing} = Marketplace.flohmarkt_object(object, seller)
    refute Enum.any?(listing["attachment"], &(&1["type"] == "Proposal"))
  end

  test "keeps marketplace delivery pending until both service actors accept" do
    {:ok, service_actor} = Marketplace.service_actor()

    remote_actor =
      insert(:user,
        local: false,
        ap_id: "https://market.example/users/instance",
        follower_address: "https://market.example/users/instance/followers"
      )

    assert {:ok, _peer} =
             FederationConnectorPeer.upsert("marketplace", remote_actor.ap_id)

    assert {:ok, _, _} =
             FollowingRelationship.follow(service_actor, remote_actor, :follow_accept)

    assert %{marketplace: %{pending_peers: 1, ready: false}} =
             Marketplace.connector_status()

    assert {:ok, _, _} =
             FollowingRelationship.follow(remote_actor, service_actor, :follow_accept)

    assert %{marketplace: %{connected_peers: 1, pending_peers: 0, ready: true}} =
             Marketplace.connector_status()
  end

  test "routes listing withdrawals to active marketplace connectors" do
    {:ok, service_actor} = Marketplace.service_actor()

    remote_actor =
      insert(:user,
        local: false,
        ap_id: "https://market.example/users/instance",
        follower_address: "https://market.example/users/instance/followers"
      )

    assert {:ok, _peer} =
             FederationConnectorPeer.upsert("marketplace", remote_actor.ap_id)

    assert {:ok, _, _} =
             FollowingRelationship.follow(service_actor, remote_actor, :follow_accept)

    assert {:ok, _, _} =
             FollowingRelationship.follow(remote_actor, service_actor, :follow_accept)

    delete = %{
      "actor" => insert(:user).ap_id,
      "cc" => [],
      "object" => "https://local.example/objects/listing",
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "type" => "Delete"
    }

    assert {:ok, routed} =
             Marketplace.add_peer_recipients(delete, listing_data(service_actor, true))

    assert routed["bcc"] == [remote_actor.ap_id]
    refute remote_actor.ap_id in routed["to"]
    refute remote_actor.ap_id in routed["cc"]
  end

  defp listing_data(seller, marketplace_delivery) do
    %{
      @native_family => "markets",
      "actor" => seller.ap_id,
      "content" => "A reliable shortwave radio with a working speaker.",
      "id" => seller.ap_id <> "/objects/marketplace-test-item",
      "latitude" => "43.653200",
      "listingType" => "offer",
      "longitude" => "-79.383200",
      "marketplaceDelivery" => marketplace_delivery,
      "name" => "Shortwave radio",
      "price" => "25.00",
      "priceCurrency" => "CAD",
      "published" => "2026-07-21T12:00:00Z",
      "quantity" => "1",
      "tag" => [%{"name" => "#radio", "type" => "Hashtag"}]
    }
  end
end

# end of test/pleroma/web/activity_pub/marketplace_test.exs
