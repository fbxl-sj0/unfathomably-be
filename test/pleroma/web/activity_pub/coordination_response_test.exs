# Unfathomably BE
# File: coordination_response_test.exs
# Purpose: Keep single-intent participation and partial amounts explicit.
# Responsibilities: Exercise malformed, closed, reciprocal, and bounded quantity cases.
# This file does not contact federation peers or write social activity.

defmodule Pleroma.Web.ActivityPub.CoordinationResponseTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.CoordinationResponse

  defp proposal(intent_overrides \\ %{}) do
    %{
      "type" => "ValueFlows:Proposal",
      "publishes" => [
        %{
          "type" => "ValueFlows:ProposedIntent",
          "publishes" =>
            Map.merge(
              %{
                "id" => "https://example.test/request#intent",
                "type" => "ValueFlows:Intent",
                "resourceQuantity" => %{"hasNumericalValue" => "100", "hasUnit" => "hours"}
              },
              intent_overrides
            )
        }
      ]
    }
  end

  test "a partial commitment retains the source unit, not the entire request" do
    assert {:ok, terms} = CoordinationResponse.terms(proposal())

    assert {:ok, %{"hasNumericalValue" => "1.25", "hasUnit" => "hours"}} =
             CoordinationResponse.quantity(terms.quantity, "1.25")

    assert terms.intent["id"] == "https://example.test/request#intent"
  end

  test "quantified requests require a deliberate positive bounded amount" do
    {:ok, terms} = CoordinationResponse.terms(proposal())

    for value <- [nil, "", "0", "0.00", "-1", "100.01", "1e2", "NaN", "1.001", %{}] do
      assert {:error, _} = CoordinationResponse.quantity(terms.quantity, value)
    end

    assert {:ok, _} = CoordinationResponse.quantity(terms.quantity, "100")
    assert {:ok, _} = CoordinationResponse.quantity(terms.quantity, "0.01")
  end

  test "unquantified help remains available without inventing amounts" do
    assert {:ok, terms} = CoordinationResponse.terms(%{"type" => "maid:Request"})
    assert {:ok, nil} = CoordinationResponse.quantity(terms.quantity, nil)
    assert {:error, _} = CoordinationResponse.quantity(terms.quantity, "1")
  end

  test "closed roots and finished nested intents reject commitments" do
    for state <- ~w[closed fulfilled completed cancelled withdrawn expired] do
      assert {:error, "This offer or request is closed."} =
               CoordinationResponse.terms(Map.put(proposal(), "state", state))
    end

    assert {:error, _} = CoordinationResponse.terms(proposal(%{"finished" => true}))
    assert {:error, _} = CoordinationResponse.terms(proposal(%{"vf:finished" => true}))

    assert {:error, _} =
             CoordinationResponse.terms(
               Map.put(proposal(), "https://unfathomably.social/ns#state", "closed")
             )
  end

  test "multiple, reciprocal and unresolved terms require a discussion" do
    source = proposal()
    [term] = source["publishes"]
    assert {:error, _} = CoordinationResponse.terms(%{source | "publishes" => [term, term]})

    assert {:error, _} =
             CoordinationResponse.terms(%{
               source
               | "publishes" => [Map.put(term, "reciprocal", true)]
             })

    assert {:error, _} =
             CoordinationResponse.terms(%{
               source
               | "publishes" => ["https://example.test/intent"]
             })
  end

  test "malformed and excessive remote quantities are not copied" do
    for value <- ["NaN", "Infinity", "0", "1000000000", "0.001", %{}] do
      assert {:error, _} =
               CoordinationResponse.terms(
                 proposal(%{"resourceQuantity" => %{"hasNumericalValue" => value}})
               )
    end
  end

  test "infers the organizer's role from a single published Bonfire Intent" do
    organizer = "https://bonfire.example/pub/person/organizer"

    for {role, purpose} <- [{"provider", "offer"}, {"receiver", "request"}] do
      data =
        %{
          "type" => "ValueFlows:Proposal",
          "attributedTo" => organizer,
          "publishes" => [
            %{
              "type" => "ValueFlows:ProposedIntent",
              "reciprocal" => false,
              "publishes" => %{
                "id" => "https://bonfire.example/pub/objects/intent",
                "type" => "ValueFlows:Intent",
                role => %{"id" => organizer, "type" => "Person"}
              }
            }
          ]
        }

      assert {:ok, %{purpose: ^purpose}} = CoordinationResponse.terms(data)

      assert %{fields: %{purpose: ^purpose, response_supported: true}} =
               Pleroma.Web.ActivityPub.CustomObject.presentation(
                 Map.put(data, "id", "https://bonfire.example/pub/objects/proposal")
               )
    end
  end

  test "leaves direction unspecified when the only Intent names another provider" do
    data =
      proposal(%{"provider" => "https://elsewhere.example/users/provider"})
      |> Map.put("actor", "https://example.test/users/organizer")

    assert {:ok, %{purpose: nil}} = CoordinationResponse.terms(data)

    assert {:ok, %{purpose: "request"}} =
             CoordinationResponse.terms(Map.put(data, "purpose", "request"))
  end

  test "current ValueFlows IRIs retain unit identity" do
    uri = "https://w3id.org/valueflows/ont/vf#"

    data = %{
      "type" => uri <> "Proposal",
      (uri <> "publishes") => [
        %{
          "type" => uri <> "Intent",
          (uri <> "resourceQuantity") => %{
            (uri <> "hasNumericalValue") => 2,
            (uri <> "hasUnit") => %{"id" => "https://example.test/unit/hour"}
          }
        }
      ]
    }

    assert {:ok, terms} = CoordinationResponse.terms(data)

    assert {:ok, %{"hasUnit" => %{"id" => "https://example.test/unit/hour"}}} =
             CoordinationResponse.quantity(terms.quantity, "1")
  end
end

# end of coordination_response_test.exs
