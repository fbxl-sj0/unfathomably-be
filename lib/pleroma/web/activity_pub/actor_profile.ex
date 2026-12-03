# Unfathomably BE
#
# File: actor_profile.ex
# Purpose: Classify actor-profile Updates consistently at validation and persistence.
# Responsibilities: Distinguish specialized actors from owned Worlds content.
# This file intentionally does NOT authenticate requests or fetch remote documents.

defmodule Pleroma.Web.ActivityPub.ActorProfile do
  alias Pleroma.EctoType.ActivityPub.ObjectValidators.ObjectID
  alias Pleroma.User

  require Pleroma.Constants

  @standard_types ~w(Application Group Organization Person Service)
  @actor_fields ~w(inbox preferredUsername)

  # Library and Repository can describe either actors or content. Transport
  # fields and an existing actor identity distinguish those cases; a type name
  # alone must not turn an ordinary project's edit into an account mutation.
  def profile?(%{} = object) do
    types = List.wrap(object["type"])

    cond do
      Enum.any?(types, &(&1 in @standard_types)) ->
        true

      types == [] or Enum.any?(types, &(&1 in Pleroma.Constants.actor_types())) ->
        Enum.any?(@actor_fields, &Map.has_key?(object, &1)) or persisted_actor?(object)

      true ->
        false
    end
  end

  def profile?(_object), do: false

  def owned_by?(object, actor) do
    case {ObjectID.cast(object), ObjectID.cast(actor)} do
      {{:ok, id}, {:ok, id}} -> true
      _ -> false
    end
  end

  # User.actor_type is a scalar. Preserve the wire object, but give the actor
  # parser the recognized member of an ActivityStreams type array.
  def normalize_type(%{} = object) do
    case Enum.find(List.wrap(object["type"]), &(&1 in Pleroma.Constants.actor_types())) do
      nil -> object
      type -> Map.put(object, "type", type)
    end
  end

  defp persisted_actor?(object) do
    with {:ok, id} <- ObjectID.cast(object),
         %User{} <- User.get_cached_by_ap_id(id) do
      true
    else
      _ -> false
    end
  end
end

# end of actor_profile.ex
