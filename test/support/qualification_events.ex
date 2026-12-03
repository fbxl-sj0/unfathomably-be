# Project: Unfathomably event qualification
# File: qualification_events.ex
# Purpose: Seed native events and exercise real persistence and display projections.
# Responsibilities: ID-owned committed fixtures, locked writes and JSON/calendar reads.
# Does not mock SQL/caches, run remote connectors or claim an entire HA API stack.

defmodule Pleroma.QualificationEvents do
  @moduledoc false

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.QualificationCluster
  alias Pleroma.QualificationSafety
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.PleromaAPI.EventView

  def create(cluster, user) do
    QualificationSafety.assert_private!()

    QualificationCluster.committed(fn ->
      {:ok, result} =
        Repo.transact(fn ->
          {:ok, activity} =
            CommonAPI.event(user, %{
              name: "Qualification event",
              status: "Original event description",
              start_time: ~U[2030-01-01 12:00:00Z],
              end_time: ~U[2030-01-01 13:00:00Z],
              join_mode: "restricted"
            })

          object = Object.normalize(activity, fetch: false)
          object_ap_id = object.data["id"]
          actor = user.ap_id

          # Event creation also inserts the organizer's Join. Capture every
          # envelope for this exact new object before commit, never an actor
          # prefix or a broad cleanup scan that could own somebody else's rows.
          activities =
            Repo.all(
              from(item in Activity,
                where:
                  item.actor == ^actor and
                    fragment(
                      "COALESCE(?->'object'->>'id', ?->>'object') = ?",
                      item.data,
                      item.data,
                      ^object_ap_id
                    )
              )
            )

          Enum.each(activities, &QualificationCluster.own_event(cluster, &1, object))
          {:ok, %{activity: activity, activities: activities, object: object}}
        end)

      result
    end)
  end

  def replace_place(object, name) do
    mutate(object, fn data ->
      Map.merge(data, %{
        "location" => %{"type" => "Place", "name" => name},
        "location_id" => name,
        "location_provider" => "qualification"
      })
    end)
  end

  def remove_place(object) do
    mutate(object, &Map.drop(&1, ~w[location location_id location_provider]))
  end

  defp mutate(object, transform) do
    QualificationSafety.assert_private!()

    Object.with_locked_object(object, fn current ->
      current
      |> Object.change(%{data: transform.(current.data)})
      |> Object.update_and_set_cache()
    end)
  end

  def project(activity_id) do
    QualificationSafety.assert_private!()
    activity = Activity.get_by_id(activity_id)
    object = Object.normalize(activity, fetch: false)
    activity = %{activity | object: object}
    {:ok, calendar} = EventView.render("show.ics", %{activity: activity})
    json = StatusView.render("show.json", %{activity: activity}) |> Jason.encode!()
    %{object: object, json: json, calendar: calendar}
  end
end

# end of qualification_events.ex
