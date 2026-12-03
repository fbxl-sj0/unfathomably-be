# Unfathomably ActivityPub - blind_recipients_test.exs
# Verifies that blind addressing remains internal in externally encoded data.
# Covers recursive copies and JSON-equivalent key representations, not inbox
# selection, cryptographic signatures or transport authorization.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.BlindRecipientsTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.BlindRecipients

  test "removes string addressing recursively without changing the stored copy" do
    recipient = "https://private.example/users/alice"

    original = %{
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "bto" => [recipient],
      "object" => %{"content" => "ordinary bcc text", "bcc" => [recipient]},
      "items" => [%{"bcc" => [recipient], "name" => "retained"}]
    }

    result = BlindRecipients.omit(original)
    refute Map.has_key?(result, "bto")
    refute Map.has_key?(result["object"], "bcc")
    assert result["object"]["content"] == "ordinary bcc text"
    assert result["items"] == [%{"name" => "retained"}]
    assert result["to"] == original["to"]
    assert original["bto"] == [recipient]
    assert original["object"]["bcc"] == [recipient]
  end

  test "atom addressing cannot reappear as blind recipient fields in encoded JSON" do
    recipient = "https://private.example/users/bob"

    original = %{
      bto: [recipient],
      object: %{bcc: [recipient], content: "retained"},
      items: [%{"bcc" => [recipient], bto: [recipient], name: "retained"}]
    }

    encoded = original |> BlindRecipients.omit() |> Jason.encode!()
    decoded = Jason.decode!(encoded)
    refute String.contains?(encoded, recipient)
    refute Map.has_key?(decoded, "bto")
    assert decoded["object"] == %{"content" => "retained"}
    assert decoded["items"] == [%{"name" => "retained"}]
    assert original.bto == [recipient]
    assert original.object.bcc == [recipient]
  end

  test "mixed key forms and list roots are sanitized at every level" do
    original = [
      %{"bto" => ["hidden"], bto: ["hidden"], bcc: ["hidden"], cc: ["visible"]},
      [%{"bcc" => ["hidden"], "bcc_count" => 1}]
    ]

    assert BlindRecipients.omit(original) == [%{cc: ["visible"]}, [%{"bcc_count" => 1}]]
  end

  test "scalar values and ordinary fields retain their meaning" do
    for value <- [nil, false, true, 7, "bcc"] do
      assert BlindRecipients.omit(value) == value
    end

    assert BlindRecipients.omit(%{"content" => "bto/bcc", "recipient_count" => 2}) ==
             %{"content" => "bto/bcc", "recipient_count" => 2}
  end
end

# end of blind_recipients_test.exs
