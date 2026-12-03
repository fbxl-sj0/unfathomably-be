# Project: Unfathomably BE ActivityPub validation tests
# -----------------------------------------------------
#
# File: user_validator_test.exs
#
# Purpose:
#   Verify host-bound remote actor fields stay on the actor's host.
#
# Responsibilities:
#   Cover valid, absent, malformed, and cross-host endpoint values.
#
# This file intentionally does NOT send federation traffic or persist actor
# profiles.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.UserValidatorTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.ObjectValidators.UserValidator

  @actor_id "https://remote.example/actors/alice"

  test "accepts actor fields that use the same normalized host" do
    data =
      actor()
      |> Map.put("inbox", "http://REMOTE.EXAMPLE:8081/actors/alice/inbox")
      |> Map.put("endpoints", %{"sharedInbox" => "https://remote.example/shared/inbox"})
      |> Map.put("publicKey", %{"id" => "https://remote.example/actors/alice#main-key"})

    assert {:ok, ^data, []} = UserValidator.validate(data, [])
  end

  test "treats missing, null, and empty optional fields as absent" do
    data =
      actor()
      |> Map.drop(["followers", "following", "featured"])
      |> Map.merge(%{"inbox" => "", "followers" => nil, "following" => "", "featured" => ""})
      |> Map.put("endpoints", %{"sharedInbox" => ""})
      |> Map.put("publicKey", %{"id" => nil})

    assert {:ok, ^data, []} = UserValidator.validate(data, [])
  end

  test "rejects endpoint, collection, shared inbox, and key IDs on another host" do
    attacker = "https://attacker.example/remote"

    invalid_documents = [
      {"inbox", Map.put(actor(), "inbox", attacker)},
      {"followers", Map.put(actor(), "followers", attacker)},
      {"following", Map.put(actor(), "following", attacker)},
      {"featured", Map.put(actor(), "featured", attacker)},
      {"sharedInbox", Map.put(actor(), "endpoints", %{"sharedInbox" => attacker})},
      {"publicKey.id", Map.put(actor(), "publicKey", %{"id" => attacker})}
    ]

    for {field, data} <- invalid_documents do
      assert {:error, {:actor_endpoint_host_mismatch, ^field}} =
               UserValidator.validate(data, [])
    end
  end

  test "rejects collection references nested under an id key" do
    data = Map.put(actor(), "followers", %{"id" => "https://attacker.example/followers"})

    assert {:error, {:actor_endpoint_host_mismatch, "followers"}} =
             UserValidator.validate(data, [])
  end

  test "rejects malformed endpoint and actor identifiers" do
    data = Map.put(actor(), "inbox", "javascript:alert(1)")

    assert {:error, {:actor_endpoint_host_mismatch, "inbox"}} =
             UserValidator.validate(data, [])

    assert {:error, :invalid_actor_id} = UserValidator.validate(%{"id" => "alice"}, [])
    assert {:error, :actor_id_required} = UserValidator.validate(%{"type" => "Person"}, [])
  end

  defp actor do
    %{
      "id" => @actor_id,
      "type" => "Person",
      "inbox" => @actor_id <> "/inbox",
      "followers" => @actor_id <> "/followers",
      "following" => @actor_id <> "/following",
      "featured" => @actor_id <> "/featured",
      "endpoints" => %{"sharedInbox" => "https://remote.example/inbox"},
      "publicKey" => %{"id" => @actor_id <> "#main-key"}
    }
  end
end

# end of user_validator_test.exs
