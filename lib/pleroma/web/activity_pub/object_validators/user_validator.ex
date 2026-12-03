# Project: Unfathomably BE ActivityPub validation
# -----------------------------------------------
#
# File: user_validator.ex
#
# Purpose:
#   Keep remote actor delivery and collection references on the actor's host.
#
# Responsibilities:
#   Validate actor identifiers and the hosts of security-sensitive actor fields.
#
# This file intentionally does NOT authenticate requests, fetch endpoints, or
# persist actors.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.UserValidator do
  @moduledoc """
  Checks that remote actor endpoints, collections, and public-key identifiers
  use the actor's host. These fields control signed delivery, addressing, and
  the key ID used to identify the actor during signature verification.

  Empty optional values remain absent. URI validation and HTTP request policy
  stay with the fetcher and remote-document transport.
  """

  @behaviour Pleroma.Web.ActivityPub.ObjectValidator.Validating

  alias Pleroma.Object.Containment

  @host_bound_fields ["inbox", "followers", "following", "featured"]

  @impl true
  def validate(%{"id" => id} = data, meta) when is_binary(id) do
    if Containment.same_host?(id, id) do
      fields =
        Enum.map(@host_bound_fields, &{&1, data[&1]}) ++
          [
            {"sharedInbox", get_in_map(data, ["endpoints", "sharedInbox"])},
            {"publicKey.id", get_in_map(data, ["publicKey", "id"])}
          ]

      case Enum.find(fields, fn {_field, value} -> not same_host?(id, value) end) do
        nil -> {:ok, data, meta}
        {field, _value} -> {:error, {:actor_endpoint_host_mismatch, field}}
      end
    else
      {:error, :invalid_actor_id}
    end
  end

  def validate(_data, _meta), do: {:error, :actor_id_required}

  defp same_host?(_id, value) when value in [nil, ""], do: true
  defp same_host?(id, %{"id" => value}), do: same_host?(id, value)
  defp same_host?(id, value) when is_binary(value), do: Containment.same_host?(id, value)
  defp same_host?(_id, _value), do: false

  defp get_in_map(data, [key | rest]) do
    case data do
      %{^key => value} when rest == [] -> value
      %{^key => value} -> get_in_map(value, rest)
      _ -> nil
    end
  end
end

# end of user_validator.ex
