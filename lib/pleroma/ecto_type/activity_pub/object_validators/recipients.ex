# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably ActivityPub validation
# File: recipients.ex
# Purpose: Normalize wire recipients into validated, distinct actor identifiers.
# Responsibilities: Cast lists, singleton objects and bounded indexed objects.
# Does not resolve actors, authorize delivery or infer an object's audience.
defmodule Pleroma.EctoType.ActivityPub.ObjectValidators.Recipients do
  use Ecto.Type

  alias Pleroma.EctoType.ActivityPub.ObjectValidators.ObjectID

  # PHP preserves sparse indexes after array_unique(), causing json_encode() to
  # emit an object instead of an array. Bound this compatibility path without
  # allocating an array as large as the highest supplied index.
  @maximum_indexed_recipients 1_024
  @maximum_index_bytes 10

  def type, do: {:array, ObjectID}

  def cast(object) when is_binary(object) do
    cast([object])
  end

  def cast(object) when is_map(object) do
    case ObjectID.cast(object) do
      {:ok, data} -> {:ok, [data]}
      _ -> cast_indexed_recipients(object)
    end
  end

  def cast(data) when is_list(data) do
    data =
      data
      |> Enum.reduce_while([], fn element, list ->
        case ObjectID.cast(element) do
          {:ok, id} ->
            {:cont, [id | list]}

          _ ->
            {:cont, list}
        end
      end)
      |> Enum.sort()
      |> Enum.uniq()

    {:ok, data}
  end

  def cast(data) do
    {:error, data}
  end

  def dump(data) do
    {:ok, data}
  end

  def load(data) do
    {:ok, data}
  end

  defp cast_indexed_recipients(object)
       when map_size(object) > 0 and map_size(object) <= @maximum_indexed_recipients do
    if Enum.all?(object, &valid_indexed_recipient?/1) do
      cast(Map.values(object))
    else
      :error
    end
  end

  defp cast_indexed_recipients(_object), do: :error

  defp valid_indexed_recipient?({index, recipient})
       when is_binary(index) and byte_size(index) <= @maximum_index_bytes do
    # Only canonical decimal array indexes qualify. Named keys, signs, leading
    # zeroes and trailing newlines must not turn an arbitrary object into a list.
    Regex.match?(~r/\A(?:0|[1-9][0-9]*)\z/, index) and
      match?({:ok, _}, ObjectID.cast(recipient))
  end

  defp valid_indexed_recipient?(_entry), do: false
end

# end of recipients.ex
