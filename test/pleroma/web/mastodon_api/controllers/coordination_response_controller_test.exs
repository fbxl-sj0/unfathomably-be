# Unfathomably BE
# File: coordination_response_controller_test.exs
# Purpose: Qualify private, source-derived partial help through the public API.
# Responsibilities: Prove audience, quantity, rendering and closed-source guards.
# This file does not publish production posts or contact remote organizers.

defmodule Pleroma.Web.MastodonAPI.CoordinationResponseControllerTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.NativeObject

  @moduletag needs_streamer: true

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    oauth_access(["read:statuses", "write:statuses"])
  end

  defp proposal do
    organizer = insert(:user)

    {:ok, activity} =
      NativeObject.create(organizer, %{
        "content" => "One hundred hours of help are requested.",
        "fields" => %{
          "purpose" => "request",
          "flow_action" => "work",
          "resource" => "Garden maintenance",
          "quantity" => "100",
          "unit" => "hours"
        },
        "template" => "coordination",
        "title" => "Garden help",
        "visibility" => "public"
      })

    {organizer, activity, Object.normalize(activity, fetch: false)}
  end

  defp respond(conn, object, fields, visibility \\ "direct") do
    post(conn, "/api/v1/discovery/native-objects", %{
      "content" => "I can offer some help.",
      "fields" => Map.merge(%{"response_kind" => "commitment"}, fields),
      "reference_url" => object.data["id"],
      "template" => "coordination",
      "title" => "Help offered for Garden help",
      "visibility" => visibility
    })
  end

  test "status metadata exposes the same nested response amount used by publication", %{
    conn: conn
  } do
    {_organizer, activity, _object} = proposal()
    response = conn |> get("/api/v1/statuses/#{activity.id}") |> json_response(200)
    fields = get_in(response, ["pleroma", "native", "fields"])
    assert fields["response_supported"] == true
    assert fields["response_quantity"] == "100"
    assert fields["response_quantity_unit"] == "hours"
  end

  test "direct response uses an explicit fraction, original unit and sole recipient", %{
    conn: conn,
    user: user
  } do
    {organizer, _activity, object} = proposal()

    response =
      conn |> respond(object, %{"quantity" => "1.25", "unit" => "days"}) |> json_response(200)

    commitment = Object.get_by_ap_id(response["uri"])

    assert commitment.data["resourceQuantity"] == %{
             "hasNumericalValue" => "1.25",
             "hasUnit" => "hours"
           }

    assert commitment.data["to"] == [organizer.ap_id]
    assert commitment.data["cc"] == []
    assert commitment.data["provider"] == user.ap_id
    assert commitment.data["receiver"] == organizer.ap_id
    assert response["visibility"] == "direct"
    assert response["in_reply_to_id"]
  end

  test "an implicit request assigns its organizer as the private response receiver", %{
    conn: conn,
    user: responder
  } do
    {organizer, activity, object} = proposal()
    intent_id = object.data["id"] <> "#intent"

    # Stock ValueFlows Proposals can omit purpose and name the organizer only
    # in the published Intent. Keep this a normal API response to stored data.
    data =
      object.data
      |> Map.delete("purpose")
      |> Map.put("type", "ValueFlows:Proposal")
      |> update_in(["publishes", Access.at(0), "publishes"], fn intent ->
        intent
        |> Map.delete("provider")
        |> Map.put("receiver", %{"id" => organizer.ap_id, "type" => "Person"})
      end)

    {:ok, proposal} = Object.change(object, %{data: data}) |> Pleroma.Repo.update()
    {:ok, _} = Object.invalidate_cache_locally(object.data["id"])

    response =
      conn
      |> get("/api/v1/statuses/#{activity.id}")
      |> json_response(200)

    assert get_in(response, ["pleroma", "native", "fields", "purpose"]) == "request"

    response = conn |> respond(proposal, %{"quantity" => "1"}) |> json_response(200)
    commitment = Object.get_by_ap_id(response["uri"])

    assert response["visibility"] == "direct"
    assert commitment.data["to"] == [organizer.ap_id]
    assert commitment.data["cc"] == []
    assert commitment.data["provider"] == responder.ap_id
    assert commitment.data["receiver"] == organizer.ap_id
    assert commitment.data["satisfies"] == [intent_id]
  end

  test "legacy private callers still create organizer-only responses", %{conn: conn} do
    {organizer, _activity, object} = proposal()
    response = conn |> respond(object, %{"quantity" => "1"}, "private") |> json_response(200)
    assert response["visibility"] == "direct"
    assert Object.get_by_ap_id(response["uri"]).data["to"] == [organizer.ap_id]
  end

  test "missing or excessive response amount is a client error", %{conn: conn} do
    {_organizer, _activity, object} = proposal()

    for fields <- [%{}, %{"quantity" => "0"}, %{"quantity" => "101"}] do
      response = conn |> respond(object, fields) |> json_response(422)
      assert response["error"] =~ "positive amount"
    end
  end

  test "a source closed after viewing cannot receive a structured commitment", %{conn: conn} do
    {_organizer, _activity, object} = proposal()

    {:ok, closed} =
      Object.change(object, %{data: Map.put(object.data, "state", "closed")})
      |> Pleroma.Repo.update()

    response = conn |> respond(closed, %{"quantity" => "1"}) |> json_response(422)
    assert response["error"] == "This offer or request is closed."
  end
end

# end of coordination_response_controller_test.exs
