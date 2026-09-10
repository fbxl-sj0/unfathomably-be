# Project: Unfathomably
# File: marketplace_object_discovery_test.exs
# Purpose: Qualify public marketplace discovery and private owner listings.
#
# Responsibilities:
# - exercise real native creation and compatible received listing shapes
# - enforce object/envelope visibility and trusted owner scope
# - retain pagination across expired records and duplicate envelopes
#
# This file intentionally does not contact peers or mutate production data.

defmodule Pleroma.Web.ActivityPub.MarketplaceObjectDiscoveryTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.MarketplaceObjectDiscovery, as: Discovery
  alias Pleroma.Web.ActivityPub.NativeObject

  @public "https://www.w3.org/ns/activitystreams#Public"
  @family "https://unfathomably.social/ns#family"
  @kind "https://unfathomably.social/ns#kind"

  defp listing(user, changes \\ %{}, activity_changes \\ %{}) do
    data =
      Map.merge(
        %{
          "type" => "maid:Offer",
          @family => "markets",
          @kind => "market_listing",
          "name" => "Useful bicycle",
          "listingName" => "Useful bicycle",
          "actor" => user.ap_id,
          "attributedTo" => user.ap_id,
          "to" => [@public],
          "cc" => [],
          "price" => "25",
          "priceCurrency" => "CAD"
        },
        changes
      )

    object = insert(:note, user: user, data: data)
    envelope = Map.merge(%{"to" => [@public], "cc" => []}, activity_changes)

    activity =
      insert(:note_activity, user: user, note: object, local: user.local, data_attrs: envelope)

    {object, activity}
  end

  defp urls(result), do: Enum.map(result["items"], & &1["activitypub_url"])

  test "a natively created ad is discoverable with its actual price and local seller" do
    user = insert(:user)

    assert {:ok, activity} =
             NativeObject.create(user, %{
               "template" => "markets",
               "title" => "Useful bicycle",
               "content" => "A working bicycle ready for another rider.",
               "visibility" => "public",
               "fields" => %{
                 "listing_mode" => "sell",
                 "price" => "25",
                 "currency" => "CAD",
                 "location" => "Toronto",
                 "condition" => "good"
               }
             })

    assert [item] = Discovery.search(%{})["items"]
    assert item["id"] == activity.id
    assert item["price"] == "25"
    assert item["currency"] == "CAD"
    assert item["location"] == "Toronto"
    assert item["seller_id"] == user.id
    assert is_binary(item["seller_handle"])
  end

  test "stock Flohmarkt remains visible alongside native offers and wanted listings" do
    local = insert(:user)
    {offer, _} = listing(local)
    {wanted, _} = listing(local, %{"type" => "maid:Request", "listingType" => "request"})
    remote = insert(:user, local: false, ap_id: "https://market.example/users/seller")
    object_id = remote.ap_id <> "/items/bicycle"

    object =
      insert(:note,
        user: remote,
        data: %{
          "id" => object_id,
          "type" => "Note",
          "actor" => remote.ap_id,
          "attributedTo" => remote.ap_id,
          "to" => [@public],
          "cc" => [],
          "_unfathomably_native" => %{
            "discoverable" => true,
            "extensionFields" => ["flohmarkt:data"]
          },
          "flohmarkt:data" => %{
            "original_id" => "bicycle",
            "name" => "Bicycle",
            "price" => "50",
            "currency" => "EUR"
          }
        }
      )

    insert(:note_activity, user: remote, note: object, local: false)
    result = Discovery.search(%{})
    assert Enum.sort(urls(result)) == Enum.sort([offer.data["id"], wanted.data["id"], object_id])

    assert Enum.find(result["items"], &(&1["activitypub_url"] == wanted.data["id"]))["purpose"] ==
             "request"
  end

  test "a stale public Create does not expose a now-private object" do
    user = insert(:user)
    {private, _} = listing(user, %{"to" => [user.ap_id], "cc" => []})
    refute private.data["id"] in urls(Discovery.search(%{}))

    assert urls(Discovery.search(%{"scope" => "mine", :reading_user => user})) == [
             private.data["id"]
           ]
  end

  test "scalar public audiences remain compatible on both object and envelope" do
    user = insert(:user)
    {object, activity} = listing(user)
    object |> Ecto.Changeset.change(data: Map.put(object.data, "to", @public)) |> Repo.update!()

    activity
    |> Ecto.Changeset.change(data: Map.put(activity.data, "to", @public))
    |> Repo.update!()

    assert urls(Discovery.search(%{})) == [object.data["id"]]
  end

  test "a private Create envelope cannot expose an otherwise public object" do
    user = insert(:user)
    listing(user, %{}, %{"to" => [user.ap_id], "cc" => []})
    assert Discovery.search(%{})["items"] == []
  end

  test "mine requires the controller's authenticated active local viewer" do
    user = insert(:user)
    listing(user, %{"to" => [user.ap_id]})

    for params <- [
          %{"scope" => "mine"},
          %{"scope" => "mine", "reading_user" => user},
          %{"scope" => "mine", :reading_user => %{ap_id: user.ap_id}},
          %{"scope" => "mine", :reading_user => %{user | local: false}},
          %{"scope" => "mine", :reading_user => %{user | is_active: false}}
        ] do
      result = Discovery.search(params)
      assert result["items"] == []
      assert result["available_scopes"] == ["public"]
    end

    assert Discovery.search(%{:reading_user => user})["available_scopes"] == ["public", "mine"]
  end

  test "mine includes only objects and local envelopes owned by the viewer" do
    owner = insert(:user)
    other = insert(:user)
    {own, _} = listing(owner, %{"to" => [owner.ap_id]})
    listing(other, %{"to" => [other.ap_id]})
    listing(owner, %{"actor" => other.ap_id, "attributedTo" => other.ap_id})
    {_object, remote_envelope} = listing(owner)
    remote_envelope |> Ecto.Changeset.change(local: false) |> Repo.update!()

    assert urls(Discovery.search(%{"scope" => "mine", :reading_user => owner})) == [
             own.data["id"]
           ]
  end

  test "closed and expired ads disappear from public browse but stay manageable by their owner" do
    owner = insert(:user)
    {sold, _} = listing(owner, %{"availability" => "sold"})
    {expired, _} = listing(owner, %{"expires" => Date.to_iso8601(Date.add(Date.utc_today(), -1))})
    {today, _} = listing(owner, %{"expires" => Date.to_iso8601(Date.utc_today())})
    assert urls(Discovery.search(%{})) == [today.data["id"]]

    assert Enum.sort(urls(Discovery.search(%{"scope" => "mine", :reading_user => owner}))) ==
             Enum.sort([sold.data["id"], expired.data["id"], today.data["id"]])
  end

  test "deduplicates legacy Create envelopes before pagination" do
    user = insert(:user)
    {first, _} = listing(user)
    {second, _} = listing(user)

    for _ <- 1..4 do
      insert(:note_activity, user: user, note: second)
    end

    [newer, older] = Enum.sort_by([first, second], & &1.id, :desc)
    page = Discovery.search(%{"limit" => 1})
    assert urls(page) == [newer.data["id"]]
    assert page["has_more"]
    next = Discovery.search(%{"limit" => 1, "offset" => page["next_offset"]})
    assert urls(next) == [older.data["id"]]
    refute next["has_more"]
  end

  test "normalization skips consume raw offsets without hiding older valid ads" do
    user = insert(:user)
    # The schema's internal IDs determine this endpoint's stable order, not
    # insertion timing in a fast factory loop.
    objects = for _ <- 1..22, do: elem(listing(user), 0)
    [oldest | newer] = Enum.sort_by(objects, & &1.id)

    Enum.each(newer, fn object ->
      object
      |> Ecto.Changeset.change(data: Map.put(object.data, "availability", "sold"))
      |> Repo.update!()
    end)

    page = Discovery.search(%{"limit" => 1})
    assert page["items"] == []
    assert page["has_more"]
    assert page["next_offset"] == 20
    next = Discovery.search(%{"limit" => 1, "offset" => page["next_offset"]})
    assert urls(next) == [oldest.data["id"]]
    refute next["has_more"]
  end

  test "malformed native identity cannot masquerade as a listing" do
    user = insert(:user)
    listing(user, %{"id" => "https://different.example/objects/forged"})
    assert Discovery.search(%{})["items"] == []
  end

  test "full text search finds native listing content and seller metadata is bounded to returned items" do
    user = insert(:user)

    {wanted, _} =
      listing(user, %{"name" => "Repairable bicycle", "content" => "Vintage touring bicycle"})

    listing(user, %{
      "name" => "Keyboard",
      "listingName" => "Keyboard",
      "content" => "Mechanical keys"
    })

    assert urls(Discovery.search(%{"q" => "touring"})) == [wanted.data["id"]]
    assert Discovery.search(%{"q" => "a"})["items"] == []
  end
end

# end of marketplace_object_discovery_test.exs
