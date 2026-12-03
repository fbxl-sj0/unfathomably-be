# Unfathomably BE
#
# File: coordination_response.ex
# Purpose: Share bounded coordination-response terms between rendering and creation.
# Responsibilities: Validate open, single-intent proposals and explicit partial amounts.
# This file does not fetch records, authorize viewers, reserve stock, or deliver activities.

defmodule Pleroma.Web.ActivityPub.CoordinationResponse do
  @moduledoc """
  Pure validation for a private response to one visible coordination proposal.

  A commitment is not acceptance of an entire exchange or a stock reservation.
  Complex or unresolved terms must remain a conversation until the participant
  can explicitly choose them. Rendering and publishing use the same boundary.
  """

  @prefixes [
    "vf:",
    "ValueFlows:",
    "https://w3id.org/valueflows#",
    "https://w3id.org/valueflows/ont/vf#"
  ]
  @closed_states ~w[closed fulfilled completed complete cancelled canceled withdrawn expired rejected]
  @intent_fields ~w[id action resource resourceQuantity hasEnd skills location]
  @request_types ~w[maid:Request https://mutual-aid.app/ns/core#Request]
  @offer_types ~w[maid:Offer https://mutual-aid.app/ns/core#Offer]
  @amount_pattern ~r/\A\d{1,9}(?:\.\d{1,2})?\z/

  @spec terms(map()) :: {:ok, map()} | {:error, String.t()}
  def terms(%{} = data) do
    with :ok <- open(data),
         {:ok, intent} <- proposal_intent(field(data, "publishes")),
         {:ok, quantity} <-
           source_quantity(field(intent, "resourceQuantity") || field(data, "resourceQuantity")) do
      purpose = proposal_purpose(data, intent)
      intent = Map.new(@intent_fields, &{&1, field(intent, &1)})
      {:ok, %{intent: intent, purpose: purpose, quantity: quantity}}
    end
  end

  # Bonfire serializes the organizer on the proposed Intent and does not
  # publish a Proposal purpose. Infer direction only for a single validated
  # term that names the organizer in exactly one role.
  defp proposal_purpose(data, intent) do
    purpose = field(data, "purpose")
    types = List.wrap(data["type"])

    cond do
      purpose in ["offer", "request"] -> purpose
      Enum.any?(types, &(&1 in @request_types)) -> "request"
      Enum.any?(types, &(&1 in @offer_types)) -> "offer"
      true -> participant_purpose(data, intent)
    end
  end

  defp participant_purpose(data, intent) do
    organizer = participant_id(data["actor"]) || participant_id(data["attributedTo"])
    provider = field(intent, "provider")
    receiver = field(intent, "receiver")

    cond do
      is_nil(organizer) -> nil
      is_nil(receiver) and participant_id(provider) == organizer -> "offer"
      is_nil(provider) and participant_id(receiver) == organizer -> "request"
      true -> nil
    end
  end

  defp participant_id(%{"id" => id}) when is_binary(id) and id != "", do: id
  defp participant_id(id) when is_binary(id) and id != "", do: id
  defp participant_id(_value), do: nil

  @spec quantity(map() | nil, term()) :: {:ok, map() | nil} | {:error, String.t()}
  def quantity(nil, nil), do: {:ok, nil}

  def quantity(nil, _requested),
    do: {:error, "This request has no stated quantity. Discuss the amount in your note."}

  def quantity(%{} = source, requested) do
    with {:ok, amount} <- amount(requested),
         {:ok, maximum} <- amount(source["hasNumericalValue"]),
         true <- Decimal.compare(amount, maximum) in [:lt, :eq] do
      # Units come only from the stored proposal, never from the responder.
      {:ok, Map.put(source, "hasNumericalValue", Decimal.to_string(amount, :normal))}
    else
      _ -> {:error, "Choose a positive amount no greater than the quantity in this request."}
    end
  end

  defp source_quantity(nil), do: {:ok, nil}

  defp source_quantity(%{} = value) do
    with {:ok, amount} <- amount(field(value, "hasNumericalValue")) do
      {:ok,
       %{
         "hasNumericalValue" => Decimal.to_string(amount, :normal),
         "hasUnit" => field(value, "hasUnit")
       }}
    else
      _ -> {:error, "Discuss this quantity with the organizer before committing."}
    end
  end

  defp source_quantity(_value),
    do: {:error, "Discuss this quantity with the organizer before committing."}

  # Keep exact decimal arithmetic and the same bounded precision as the author
  # form. Reject NaN, infinity, exponent notation and unbounded remote numbers.
  defp amount(value) when is_number(value), do: amount(to_string(value))

  defp amount(value) when is_binary(value) and byte_size(value) <= 12 do
    with true <- Regex.match?(@amount_pattern, value),
         {decimal, ""} <- Decimal.parse(value),
         true <- Decimal.positive?(decimal) do
      {:ok, decimal}
    else
      _ -> :error
    end
  end

  defp amount(_value), do: :error

  defp proposal_intent(value) when value in [nil, []], do: {:ok, %{}}
  defp proposal_intent(value), do: single_intent(value, 0)

  # Singleton wrappers are common in JSON-LD. Never silently select the first
  # term of a multi-term or reciprocal exchange. Four wrappers bound traversal.
  defp single_intent([value], depth) when depth < 4, do: single_intent(value, depth + 1)

  defp single_intent(%{} = value, depth) when depth < 4 do
    with :ok <- open(value),
         false <- field(value, "reciprocal") in [true, "true"] do
      case field(value, "publishes") do
        nil ->
          if Enum.any?(List.wrap(value["type"]), &intent_type?/1),
            do: {:ok, value},
            else: {:error, "Discuss the proposal's terms with the organizer before committing."}

        nested ->
          single_intent(nested, depth + 1)
      end
    else
      {:error, _} = error -> error
      _ -> {:error, "Discuss exchange terms with the organizer before committing."}
    end
  end

  defp single_intent(_value, _depth),
    do: {:error, "Discuss exchange terms with the organizer before committing."}

  defp intent_type?("Intent"), do: true
  defp intent_type?(value), do: Enum.any?(@prefixes, &(value == &1 <> "Intent"))

  defp open(data) do
    state = data["state"] || data["https://unfathomably.social/ns#state"]

    if state in @closed_states or field(data, "finished") in [true, "true"],
      do: {:error, "This offer or request is closed."},
      else: :ok
  end

  defp field(data, name) do
    Map.get(data, name) || Enum.find_value(@prefixes, &Map.get(data, &1 <> name))
  end
end

# end of coordination_response.ex
