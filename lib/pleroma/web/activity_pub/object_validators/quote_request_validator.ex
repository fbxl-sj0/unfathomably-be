# Project: Unfathomably BE
# File: quote_request_validator.ex
# Purpose: Validate QuoteRequest actor, target, and instrument relationships.
# Responsibilities: Ensure the fetched quote belongs to the requesting actor.
# This module does not publish or authorize quote side effects.
#
# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ObjectValidators.QuoteRequestValidator do
  use Ecto.Schema

  import Ecto.Changeset

  alias Pleroma.EctoType.ActivityPub.ObjectValidators
  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.ObjectValidators.CommonValidations

  @primary_key false

  embedded_schema do
    quote do
      unquote do
        import Elixir.Pleroma.Web.ActivityPub.ObjectValidators.CommonFields
        message_fields()
        activity_fields()
      end
    end

    field(:instrument, ObjectValidators.ObjectID)
  end

  def cast_and_validate(data) do
    %__MODULE__{}
    |> cast(data, __schema__(:fields))
    |> validate_required([:id, :type, :actor, :object, :instrument, :to])
    |> validate_inclusion(:type, ["QuoteRequest"])
    |> CommonValidations.validate_actor_presence()
    |> CommonValidations.validate_object_visibility()
    |> validate_relationship()
  end

  defp validate_relationship(changeset) do
    actor = get_field(changeset, :actor)
    target = get_field(changeset, :object)
    instrument = get_field(changeset, :instrument)

    with %Object{} = quote_object <- get_object(instrument),
         %Object{} = quoted_object <- get_object(target),
         true <- quote_object.data["id"] == instrument,
         true <- quote_object_owned_by?(quote_object.data, actor),
         true <- quote_object.data["quoteUrl"] == quoted_object.data["id"],
         true <- quoted_object.data["actor"] in List.wrap(get_field(changeset, :to)) do
      changeset
    else
      _ -> add_error(changeset, :instrument, "does not describe the supplied quote")
    end
  end

  defp get_object(ap_id) do
    Object.get_by_ap_id(ap_id) ||
      case Fetcher.fetch_object_from_id(ap_id) do
        {:ok, object} -> object
        _ -> nil
      end
  end

  # Reject contradictory attributedTo data without excluding co-authored quotes.
  defp quote_object_owned_by?(data, actor) do
    data["actor"] == actor and
      case data["attributedTo"] do
        nil -> true
        authors -> Enum.any?(List.wrap(authors), &attributed_actor?(&1, actor))
      end
  end

  defp attributed_actor?(author, actor) when is_binary(author), do: author == actor

  defp attributed_actor?(%{"id" => author}, actor) when is_binary(author),
    do: author == actor

  defp attributed_actor?(_author, _actor), do: false
end

# end of quote_request_validator.ex
