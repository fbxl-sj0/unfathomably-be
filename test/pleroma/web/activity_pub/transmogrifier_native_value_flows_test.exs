# Unfathomably Backend
#
# File: transmogrifier_native_valueflows_test.exs
# Purpose: Protect the outgoing ValueFlows proposal representation.
# Responsibilities: Verify local threading remains local while interoperable
#                   ValueFlows fields are delivered to remote peers.
# This file intentionally does not test the native-object HTTP controller.

defmodule Pleroma.Web.ActivityPub.TransmogrifierNativeValueFlowsTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Constants
  alias Pleroma.Web.ActivityPub.NativeObject
  alias Pleroma.Web.ActivityPub.Transmogrifier

  require Pleroma.Constants

  test "keeps native ValueFlows threading local without exporting it as an economic scope" do
    user = insert(:user)

    {:ok, activity} =
      NativeObject.create(user, %{
        "template" => "coordination",
        "title" => "Cordless drill",
        "content" => "Available for a short local loan.",
        "visibility" => "public",
        "fields" => %{
          "purpose" => "offer",
          "flow_action" => "transfer",
          "resource" => "A cordless drill"
        }
      })

    assert is_binary(activity.object.data["context"])
    assert activity.object.data["summary"] == ""

    {:ok, prepared} = Transmogrifier.prepare_outgoing(activity.data)

    refute Map.has_key?(prepared, "context")
    refute Map.has_key?(prepared, "conversation")
    assert "ValueFlows:Proposal" in prepared["object"]["type"]
    refute Map.has_key?(prepared["object"], "context")
    refute Map.has_key?(prepared["object"], "conversation")
    refute Map.has_key?(prepared["object"], "replies")
    assert prepared["object"]["summary"] == "Available for a short local loan."
    assert Constants.as_public() in prepared["object"]["to"]
    assert user.follower_address in prepared["object"]["cc"]
  end

  test "prepares multi-vocabulary ValueFlows lifecycle updates for federation" do
    user = insert(:user)

    {:ok, activity} =
      NativeObject.create(user, %{
        "template" => "coordination",
        "title" => "Cordless drill",
        "content" => "Available for a short local loan.",
        "visibility" => "public",
        "fields" => %{
          "purpose" => "offer",
          "flow_action" => "transfer",
          "resource" => "A cordless drill"
        }
      })

    updated_object =
      activity.object.data
      |> Map.put("state", "fulfilled")
      |> Map.update!("publishes", fn [proposed_intent | remaining] ->
        finished_intent = put_in(proposed_intent, ["publishes", "finished"], true)
        [finished_intent | remaining]
      end)

    update = %{
      "actor" => user.ap_id,
      "cc" => updated_object["cc"],
      "context" => updated_object["context"],
      "id" => updated_object["id"] <> "/updates/fulfilled",
      "object" => updated_object,
      "to" => updated_object["to"],
      "type" => "Update"
    }

    {:ok, prepared} = Transmogrifier.prepare_outgoing(update)

    assert "ValueFlows:Proposal" in prepared["object"]["type"]
    assert prepared["object"]["state"] == "fulfilled"
    assert get_in(prepared, ["object", "publishes", Access.at(0), "publishes", "finished"])
    assert prepared["object"]["summary"] == "Available for a short local loan."

    assert Enum.any?(prepared["object"]["@context"], fn
             %{
               "finished" => "vf:finished",
               "provider" => %{"@id" => "vf:provider", "@type" => "@id"},
               "publishes" => %{"@id" => "vf:publishes", "@type" => "@id"},
               "vf" => "https://w3id.org/valueflows/ont/vf#"
             } ->
               true

             _context ->
               false
           end)

    refute Map.has_key?(prepared, "context")
    refute Map.has_key?(prepared["object"], "context")
  end
end

# end of transmogrifier_native_valueflows_test.exs
