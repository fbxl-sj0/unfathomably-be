# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ForgeFedOffer do
  @moduledoc """
  Applies the terminal result of a local ForgeFed Ticket Offer.

  A forge answers an Offer with an Accept whose `result` identifies the
  authoritative remote ticket, or with a Reject. This module links that
  response to the visible local Ticket without treating an arbitrary incoming
  URL as trusted state.

  It intentionally does not validate or persist ActivityPub activities. The
  normal validator and pipeline remain responsible for those jobs.
  """

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.User

  @native_namespace "https://unfathomably.social/ns#"
  @remote_ticket_field @native_namespace <> "remote_ticket"
  @submission_state_field @native_namespace <> "submission_state"

  @doc "Records an authoritative ticket returned by the target of a local Offer."
  @spec accept(Activity.t(), String.t(), String.t()) ::
          {:ok, Object.t()} | {:error, Ecto.Changeset.t()} | :ignore
  def accept(%Activity{} = offer, actor, result)
      when is_binary(actor) and is_binary(result) do
    with {:ok, ticket} <- offered_ticket(offer, actor),
         true <- same_web_origin?(actor, result),
         true <- accept_transition?(ticket, result) do
      update_ticket(ticket, %{
        @remote_ticket_field => result,
        @submission_state_field => "accepted"
      })
    else
      _reason -> :ignore
    end
  end

  def accept(_offer, _actor, _result), do: :ignore

  @doc "Records that the target tracker rejected a local Ticket Offer."
  @spec reject(Activity.t(), String.t()) ::
          {:ok, Object.t()} | {:error, Ecto.Changeset.t()} | :ignore
  def reject(%Activity{} = offer, actor) when is_binary(actor) do
    with {:ok, ticket} <- offered_ticket(offer, actor),
         true <- reject_transition?(ticket) do
      update_ticket(ticket, %{@submission_state_field => "rejected"})
    else
      _reason -> :ignore
    end
  end

  def reject(_offer, _actor), do: :ignore

  defp offered_ticket(
         %Activity{
           local: true,
           data: %{
             "actor" => offer_actor,
             "context" => ticket_id,
             "target" => target,
             "type" => "Offer"
           }
         },
         response_actor
       ) do
    with ^response_actor <- reference_id(target),
         ticket_id when is_binary(ticket_id) <- reference_id(ticket_id),
         %User{local: true} <- User.get_cached_by_ap_id(offer_actor),
         %Object{data: %{"type" => "Ticket"} = ticket_data} = ticket <-
           Object.get_cached_by_ap_id(ticket_id),
         ^offer_actor <- reference_id(ticket_data["actor"] || ticket_data["attributedTo"]),
         ^response_actor <- reference_id(ticket_data["context"]) do
      {:ok, ticket}
    else
      _reason -> :ignore
    end
  end

  defp offered_ticket(_offer, _response_actor), do: :ignore

  defp accept_transition?(%Object{data: data}, result) do
    case {data[@submission_state_field], data[@remote_ticket_field]} do
      {nil, nil} -> true
      {"pending", nil} -> true
      {"accepted", ^result} -> true
      _state -> false
    end
  end

  defp reject_transition?(%Object{data: data}) do
    data[@submission_state_field] in [nil, "pending", "rejected"] and
      is_nil(data[@remote_ticket_field])
  end

  defp update_ticket(%Object{data: data} = ticket, attributes) do
    if Map.take(data, Map.keys(attributes)) == attributes do
      {:ok, ticket}
    else
      Object.update_data(ticket, attributes)
    end
  end

  defp same_web_origin?(left, right), do: web_origin(left) == web_origin(right)

  defp web_origin(value) when is_binary(value) do
    case URI.parse(value) do
      %URI{scheme: scheme, host: host, port: port, userinfo: nil}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        {scheme, String.downcase(host), port || default_port(scheme)}

      _uri ->
        nil
    end
  rescue
    URI.Error -> nil
  end

  defp web_origin(_value), do: nil

  defp default_port("http"), do: 80
  defp default_port("https"), do: 443

  defp reference_id(value) when is_binary(value), do: value
  defp reference_id(%{"id" => value}) when is_binary(value), do: value
  defp reference_id(_value), do: nil
end
