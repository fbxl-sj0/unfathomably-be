# Unfathomably BE
# File: streaming_object_race_test.exs
# Purpose: Reproduce deletion races at timeline and socket rendering boundaries.
# Responsibilities: Missing targets, Tombstones, empty boosts and stream continuity.
# This file does not contact peers or publish production activity.

defmodule Pleroma.Web.MastodonAPI.StreamingObjectRaceTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.MastodonAPI.WebsocketHandler
  alias Pleroma.Web.Streamer
  alias Pleroma.Web.StreamerView

  setup do
    reader = insert(:user)
    booster = insert(:user)
    activity = insert(:note_activity)
    {:ok, boost} = CommonAPI.repeat(activity.id, booster)
    %{reader: reader, activity: activity, boost: boost}
  end

  test "missing boost objects do not break individual or batch rendering", context do
    missing = missing_target(context.boost)

    assert is_nil(StatusView.render("show.json", %{activity: missing, for: context.reader}))
    assert [] == StatusView.render("index.json", %{activities: [missing], for: context.reader})
  end

  test "boosts without a surviving parent do not render empty status shells", context do
    Repo.delete!(context.activity)
    assert is_nil(StatusView.render("show.json", %{activity: context.boost, for: context.reader}))
  end

  test "Tombstones do not become statuses or boosts", context do
    object = Object.normalize(context.activity, fetch: false)

    {:ok, tombstone} =
      object
      |> Object.change(%{data: %{"id" => object.data["id"], "type" => "Tombstone"}})
      |> Object.update_and_set_cache()

    for activity <- [context.activity, context.boost] do
      deleted = %{activity | object: tombstone}
      assert is_nil(StatusView.render("show.json", %{activity: deleted, for: context.reader}))
      assert is_nil(StreamerView.render("update.json", deleted, context.reader, "user:1"))
    end
  end

  test "missing updates never encode a JSON null payload", context do
    missing = missing_target(context.boost)

    for template <- ["update.json", "status_update.json"] do
      assert is_nil(StreamerView.render(template, missing, "public"))
      assert is_nil(StreamerView.render(template, missing, context.reader, "user:1"))
    end
  end

  test "a socket skips a lost object and still delivers the following update", context do
    missing = missing_target(context.boost)
    state = %{user: context.reader}

    with_mock Streamer, [:passthrough], filtered_by_user?: fn _, _ -> false end do
      assert {:ok, state} =
               WebsocketHandler.handle_info(
                 {:render_with_user, StreamerView, "update.json", missing, "user:1"},
                 state
               )

      assert {:push, {:text, frame}, _state} =
               WebsocketHandler.handle_info(
                 {:render_with_user, StreamerView, "update.json", context.activity, "user:1"},
                 state
               )

      payload = frame |> Jason.decode!() |> Map.fetch!("payload") |> Jason.decode!()
      assert payload["id"] == context.activity.id
    end

    assert {:ok, ^state} = WebsocketHandler.handle_info({:text, nil}, state)
  end

  test "valid boosts retain their original status on public and authenticated streams", context do
    frames = [
      StreamerView.render("update.json", context.boost, "public"),
      StreamerView.render("update.json", context.boost, context.reader, "user:1")
    ]

    for frame <- frames do
      payload = frame |> Jason.decode!() |> Map.fetch!("payload") |> Jason.decode!()
      assert payload["reblog"]["id"] == context.activity.id
    end
  end

  defp missing_target(%Activity{} = boost) do
    boost
    |> Ecto.Changeset.change(
      data: Map.put(boost.data, "object", "https://missing.example/objects/1")
    )
    |> Repo.update!()
    |> Map.put(:object, nil)
  end
end

# end of streaming_object_race_test.exs
