# Unfathomably event editing regressions
# File: event_location_edit_test.exs.
# Purpose: Distinguish omitted, cleared and replaced event locations.
# Responsibilities: Exercise validated local updates and stored object state.
# Does not contact a geospatial provider or create production events.

defmodule Pleroma.Web.CommonAPI.EventLocationEditTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  @location_fields ~w[location location_id location_provider]

  setup do
    user = insert(:user)

    params = %{
      name: "Meetup",
      status: "Original description",
      start_time: ~U[2030-01-01 12:00:00Z]
    }

    assert {:ok, activity} = CommonAPI.event(user, params)
    object = Object.normalize(activity, fetch: false)

    location = %{
      "location" => %{"type" => "Place", "name" => "Original venue"},
      "location_id" => "original-place",
      "location_provider" => "nominatim"
    }

    # Keep update ordering deterministic even when creation and editing happen
    # inside one clock tick; these tests concern location presence, not clocks.
    published = DateTime.utc_now() |> DateTime.add(-3600, :second) |> DateTime.to_iso8601()
    data = object.data |> Map.merge(location) |> Map.put("published", published)

    assert {:ok, _object} =
             object |> Object.change(%{data: data}) |> Object.update_and_set_cache()

    %{
      user: user,
      activity: Activity.get_by_id_with_object(activity.id),
      params: params,
      location: location
    }
  end

  test "an unrelated edit preserves all existing place fields", context do
    assert {:ok, _update} =
             CommonAPI.update_event(context.user, context.activity, %{
               context.params
               | status: "Edited description"
             })

    object = Object.get_by_ap_id(context.activity.data["object"])
    assert Map.take(object.data, @location_fields) == context.location
    assert object.data["content"] =~ "Edited description"
  end

  test "an explicit atom-keyed null clears the place", context do
    params = Map.put(context.params, :location_id, nil)
    assert {:ok, _update} = CommonAPI.update_event(context.user, context.activity, params)

    object = Object.get_by_ap_id(context.activity.data["object"])
    assert Map.take(object.data, @location_fields) == %{}
  end

  test "an explicit string-keyed null also clears the place", context do
    params = Map.put(context.params, "location_id", nil)
    assert {:ok, _update} = CommonAPI.update_event(context.user, context.activity, params)

    object = Object.get_by_ap_id(context.activity.data["object"])
    assert Map.take(object.data, @location_fields) == %{}
  end

  test "a resolved replacement is not overwritten by the original place", context do
    replacement = %Geospatial.Address{
      description: "New venue",
      url: "https://places.example/new",
      origin_id: "new-place",
      origin_provider: "nominatim"
    }

    assert {:ok, _update} =
             CommonAPI.update_event(context.user, context.activity, context.params, replacement)

    object = Object.get_by_ap_id(context.activity.data["object"])
    assert object.data["location"]["name"] == "New venue"
    assert object.data["location_id"] == "new-place"
    assert object.data["location_provider"] == "nominatim"
  end

  test "a typed Nominatim origin becomes a canonical OpenStreetMap Place ID", context do
    address = %Geospatial.Address{
      description: "Ottawa",
      origin_id: "R4136816",
      origin_provider: "nominatim"
    }

    assert {:ok, activity} = CommonAPI.event(context.user, context.params, address)
    object = Object.normalize(activity, fetch: false)

    assert object.data["location"]["id"] == "https://www.openstreetmap.org/relation/4136816"
  end

  test "an untyped Nominatim origin uses its stable search URL", context do
    address = %Geospatial.Address{
      description: "Ottawa",
      origin_id: "251399743",
      origin_provider: "nominatim"
    }

    assert {:ok, activity} = CommonAPI.event(context.user, context.params, address)
    object = Object.normalize(activity, fetch: false)

    assert object.data["location"]["id"] == "https://www.openstreetmap.org/search?query=251399743"
  end

  test "a provider without a usable URI does not emit a null Place ID", context do
    address = %Geospatial.Address{
      description: "New venue",
      url: "javascript:alert(1)",
      origin_id: "place-7",
      origin_provider: "custom"
    }

    assert {:ok, activity} = CommonAPI.event(context.user, context.params, address)
    object = Object.normalize(activity, fetch: false)

    refute Map.has_key?(object.data["location"], "id")
  end
end

# end of event_location_edit_test.exs
