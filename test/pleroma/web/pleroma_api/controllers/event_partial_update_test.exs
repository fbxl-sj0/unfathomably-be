# Project: Unfathomably event workflow regressions
# File: event_partial_update_test.exs
# Purpose: Exercise partial native event edits through the real authenticated API.
# Responsibilities: Presence, dates, authority, media ownership and stored fields.
# Does not call geospatial providers or create events on production.

defmodule Pleroma.Web.PleromaAPI.EventPartialUpdateTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  setup do
    %{conn: conn, user: user} = oauth_access(["write"])

    {:ok, event} =
      CommonAPI.event(user, %{
        name: "Original title",
        status: "**Original description**",
        content_type: "text/markdown",
        start_time: ~U[2030-01-01 12:00:00Z],
        end_time: ~U[2030-01-01 13:00:00Z],
        join_mode: "restricted"
      })

    object = Object.normalize(event, fetch: false)
    published = DateTime.utc_now() |> DateTime.add(-3600, :second) |> DateTime.to_iso8601()

    {:ok, object} =
      object
      |> Object.change(%{
        data:
          object.data
          |> Map.put("published", published)
          |> Map.put("location", %{"type" => "Place", "name" => "Original venue"})
      })
      |> Object.update_and_set_cache()

    %{conn: conn, user: user, event: Activity.get_by_id_with_object(event.id), object: object}
  end

  test "description-only edit preserves title dates place and restricted attendance", context do
    edit(context, %{"status" => "Revised description"}, 200)
    data = stored(context)
    assert data["content"] =~ "Revised description"

    for field <- ~w[name startTime endTime location joinMode] do
      assert data[field] == context.object.data[field]
    end
  end

  test "name-only edit preserves the original source and rendered description", context do
    edit(context, %{"name" => "Revised title"}, 200)
    data = stored(context)
    assert data["name"] == "Revised title"
    assert data["source"] == context.object.data["source"]
    assert data["content"] == context.object.data["content"]
  end

  test "null description clears only description", context do
    edit(context, %{"status" => nil}, 200)
    data = stored(context)
    assert data["content"] == ""
    assert data["startTime"] == context.object.data["startTime"]
  end

  test "null end time clears only the end time", context do
    edit(context, %{"end_time" => nil}, 200)
    data = stored(context)
    refute Map.has_key?(data, "endTime")
    assert data["startTime"] == context.object.data["startTime"]
  end

  test "start-only edit validates against the preserved end time", context do
    edit(context, %{"start_time" => "2030-01-01T14:00:00Z"}, 422)
    assert stored(context)["startTime"] == context.object.data["startTime"]
  end

  test "a later start and an explicitly cleared end can be updated together", context do
    edit(context, %{"start_time" => "2030-01-01T14:00:00Z", "end_time" => nil}, 200)
    data = stored(context)
    assert data["startTime"] == "2030-01-01T14:00:00Z"
    refute Map.has_key?(data, "endTime")
  end

  test "explicit null start is a client error rather than a pipeline failure", context do
    # Schema rejection is 400; semantic conflicts between valid fields are 422.
    edit(context, %{"start_time" => nil}, 400)

    assert {:error, :invalid_event} =
             CommonAPI.update_event(context.user, context.event, %{start_time: nil})

    assert stored(context)["startTime"] == context.object.data["startTime"]
  end

  test "an empty event name is rejected without changing the stored title", context do
    edit(context, %{"name" => "  "}, 422)
    assert stored(context)["name"] == "Original title"
  end

  test "an explicit attendance-mode edit is persisted", context do
    edit(context, %{"join_mode" => "free"}, 200)
    assert stored(context)["joinMode"] == "free"
  end

  test "unknown attendance modes are rejected", context do
    edit(context, %{"join_mode" => "anything"}, 400)

    assert {:error, :invalid_event} =
             CommonAPI.update_event(context.user, context.event, %{join_mode: "anything"})

    assert stored(context)["joinMode"] == "restricted"
  end

  test "string-keyed partial edits use the same native field-presence rules", context do
    assert {:ok, _} =
             CommonAPI.update_event(context.user, context.event, %{"name" => "String title"})

    assert stored(context)["name"] == "String title"
    assert stored(context)["endTime"] == context.object.data["endTime"]
  end

  test "conflicting atom and string aliases are rejected", context do
    assert {:error, :invalid_event} =
             CommonAPI.update_event(context.user, context.event, %{
               "name" => "Second",
               name: "First"
             })

    assert stored(context)["name"] == "Original title"
  end

  test "a stale preloaded event does not overwrite a prior unrelated edit", context do
    assert {:ok, _} = CommonAPI.update_event(context.user, context.event, %{name: "New title"})

    assert {:ok, _} =
             CommonAPI.update_event(context.user, context.event, %{status: "New description"})

    assert stored(context)["name"] == "New title"
    assert stored(context)["content"] =~ "New description"
  end

  test "ordinary notes cannot be edited through the event endpoint", context do
    {:ok, note} = CommonAPI.post(context.user, %{status: "Ordinary note"})
    edit(%{context | event: note}, %{"name" => "Not an event"}, 404)

    assert Object.normalize(Activity.get_by_id_with_object(note.id), fetch: false).data["type"] ==
             "Note"
  end

  test "another account cannot edit a native event", context do
    %{conn: conn} = oauth_access(["write"], user: insert(:user))
    edit(%{context | conn: conn}, %{"name" => "Not mine"}, 403)
  end

  test "an owned uploaded banner is accepted", context do
    banner = attachment(context.user)
    edit(context, %{"banner_id" => to_string(banner.id)}, 200)
    assert [%{"name" => "Banner", "actor" => actor}] = stored(context)["attachment"]
    assert actor == context.user.ap_id
  end

  test "a foreign uploaded banner cannot be republished", context do
    banner = attachment(insert(:user))
    edit(context, %{"banner_id" => to_string(banner.id)}, 422)
    assert stored(context)["attachment"] == context.object.data["attachment"]
  end

  test "a malformed banner id returns a client error", context do
    edit(context, %{"banner_id" => "undefined"}, 422)
  end

  test "an unknown banner id returns a client error", context do
    edit(context, %{"banner_id" => "9223372036854775807"}, 422)
  end

  test "an oversized banner id cannot reach bigint casting", context do
    edit(context, %{"banner_id" => String.duplicate("9", 200)}, 422)
  end

  test "an ordinary owned event is not an uploaded banner", context do
    edit(context, %{"banner_id" => to_string(context.object.id)}, 422)
  end

  test "null banner clears only the existing attachment", context do
    banner = attachment(context.user)

    {:ok, _} =
      CommonAPI.update_event(context.user, context.event, %{banner_id: to_string(banner.id)})

    # A stale preloaded activity is intentional: current state must be locked.
    edit(context, %{"banner_id" => nil}, 200)
    assert stored(context)["attachment"] == []
    assert stored(context)["endTime"] == context.object.data["endTime"]
  end

  test "an omitted banner is preserved during an unrelated partial edit", context do
    banner = attachment(context.user)

    {:ok, _} =
      CommonAPI.update_event(context.user, context.event, %{banner_id: to_string(banner.id)})

    original_attachment = stored(context)["attachment"]

    edit(context, %{"status" => "Revised description"}, 200)

    assert stored(context)["attachment"] == original_attachment
  end

  test "creation uses the same banner ownership rules as editing", context do
    banner = attachment(insert(:user))

    assert {:error, "Invalid event banner"} =
             CommonAPI.event(context.user, %{
               name: "New event",
               start_time: ~U[2030-01-01 12:00:00Z],
               banner_id: to_string(banner.id)
             })
  end

  defp edit(context, params, status) do
    context.conn
    |> put_req_header("content-type", "application/json")
    |> put("/api/v1/pleroma/events/#{context.event.id}", params)
    |> json_response_and_validate_schema(status)
  end

  defp stored(context), do: Object.get_by_ap_id(context.event.data["object"]).data

  defp attachment(user) do
    {:ok, object} =
      Object.create(%{
        "type" => "Document",
        "actor" => user.ap_id,
        "mediaType" => "image/jpeg",
        "url" => [%{"href" => "https://qualification.invalid/banner.jpg", "type" => "Link"}]
      })

    object
  end
end

# end of event_partial_update_test.exs
