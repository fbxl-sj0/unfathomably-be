# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ForgeFedOfferTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.ActivityPub.Utils

  @native_namespace "https://unfathomably.social/ns#"
  @remote_ticket_field @native_namespace <> "remote_ticket"
  @submission_state_field @native_namespace <> "submission_state"

  setup do
    user = insert(:user)
    tracker = "https://vervis.example/decks/native-issues"
    ticket_id = Utils.generate_object_id()

    ticket =
      insert(:note,
        user: user,
        data: %{
          "_unfathomably_native" => %{
            "canonicalId" => ticket_id,
            "localAuthored" => true,
            "type" => "Ticket"
          },
          "actor" => user.ap_id,
          "attributedTo" => user.ap_id,
          "context" => tracker,
          "id" => ticket_id,
          "type" => "Ticket",
          (@native_namespace <> "family") => "software",
          (@native_namespace <> "kind") => "issue"
        }
      )

    offer =
      insert(:activity,
        local: true,
        user: user,
        data: %{
          "actor" => user.ap_id,
          "context" => ticket_id,
          "id" => Utils.generate_activity_id(),
          "object" => %{"context" => tracker, "type" => "Ticket"},
          "target" => tracker,
          "to" => [tracker],
          "type" => "Offer"
        }
      )

    %{offer: offer, ticket: ticket, tracker: tracker}
  end

  test "an authorized Accept attaches the remote ticket to the local status", %{
    offer: offer,
    ticket: ticket,
    tracker: tracker
  } do
    result = tracker <> "/tickets/42"
    accept = response_activity("Accept", offer, tracker, result)

    assert {:ok, _accept, _meta} = SideEffects.handle(accept)

    updated = Object.get_by_ap_id(ticket.data["id"])
    assert updated.data[@submission_state_field] == "accepted"
    assert updated.data[@remote_ticket_field] == result

    assert %{fields: %{remote_ticket: ^result, submission_state: "accepted"}} =
             CustomObject.presentation(updated.data)
  end

  test "an invalid actor or cross-origin result cannot mutate the local ticket", %{
    offer: offer,
    ticket: ticket,
    tracker: tracker
  } do
    wrong_actor = response_activity("Accept", offer, "https://other.example/decks/1", tracker)
    cross_origin = response_activity("Accept", offer, tracker, "https://other.example/tickets/1")

    assert {:ok, _accept, _meta} = SideEffects.handle(wrong_actor)
    assert {:ok, _accept, _meta} = SideEffects.handle(cross_origin)

    unchanged = Object.get_by_ap_id(ticket.data["id"])
    refute Map.has_key?(unchanged.data, @submission_state_field)
    refute Map.has_key?(unchanged.data, @remote_ticket_field)
  end

  test "a Reject records a terminal state that a later Accept cannot replace", %{
    offer: offer,
    ticket: ticket,
    tracker: tracker
  } do
    reject = response_activity("Reject", offer, tracker)
    late_accept = response_activity("Accept", offer, tracker, tracker <> "/tickets/late")

    assert {:ok, _reject, _meta} = SideEffects.handle(reject)
    assert {:ok, _accept, _meta} = SideEffects.handle(late_accept)

    updated = Object.get_by_ap_id(ticket.data["id"])
    assert updated.data[@submission_state_field] == "rejected"
    refute Map.has_key?(updated.data, @remote_ticket_field)
  end

  defp response_activity(type, offer, actor, result \\ nil) do
    data = %{
      "actor" => actor,
      "id" => Utils.generate_activity_id(),
      "object" => offer.data["id"],
      "type" => type
    }

    data = if is_binary(result), do: Map.put(data, "result", result), else: data
    insert(:activity, data: data)
  end
end
