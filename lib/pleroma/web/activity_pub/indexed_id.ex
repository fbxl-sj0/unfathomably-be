# Unfathomably ActivityPub identifier limits
# -------------------------------------------
# File: indexed_id.ex
# Purpose: Keep new federated identifiers within PostgreSQL B-tree budgets.
# Responsibilities: Check encoded bytes and text safety for object/activity
# IDs and references used by PostgreSQL B-tree indexes.
# Does not shorten remote IDs, alter signed data, or restrict legacy ID reads.

defmodule Pleroma.Web.ActivityPub.IndexedId do
  alias Pleroma.Web.ActivityPub.JSONSafety

  # Leave room for tuple overhead below PostgreSQL's B-tree entry ceiling.
  # Count UTF-8 bytes, not graphemes or the characters in a URI presentation.
  @max_bytes 2_048

  @spec valid?(term()) :: boolean()
  def valid?(id) when is_binary(id),
    do: byte_size(id) <= @max_bytes and JSONSafety.text?(id)

  def valid?(_id), do: false

  @spec validate_field(atom(), term()) :: keyword()
  def validate_field(field, value) do
    if valid?(value),
      do: [],
      else: [{field, "must contain valid text within the 2048-byte identifier limit"}]
  end

  @spec validate_data(atom(), term()) :: keyword()
  def validate_data(field, data), do: validate_data(field, data, :activity)

  @spec validate_data(atom(), term(), :activity | :object) :: keyword()
  def validate_data(:data, data, kind) when is_map(data) and kind in [:activity, :object] do
    # Legacy idless envelopes remain supported. Internal atom keys undergo
    # the same check because JSON encoding would turn them into string keys.
    id_errors =
      case fetch_json_field(data, "id", :id) do
        :missing -> []
        {:ok, nil} -> []
        {:conflict, _value} -> [data: "ActivityPub #{kind} ID has conflicting JSON keys"]
        {:ok, id} when is_binary(id) -> validate_data_id(id, kind)
        {:ok, _invalid} -> [data: "ActivityPub #{kind} ID must be a string"]
      end

    id_errors ++ validate_indexed_references(data, kind)
  end

  def validate_data(:data, _data, _kind), do: []

  defp validate_data_id(id, kind) do
    cond do
      not JSONSafety.text?(id) -> [data: "ActivityPub #{kind} ID contains invalid text"]
      byte_size(id) > @max_bytes -> [data: "ActivityPub #{kind} ID exceeds index limit"]
      true -> []
    end
  end

  defp validate_indexed_references(data, :activity) do
    actor_errors = validate_indexed_reference(data, "actor", :actor)

    object_errors =
      case fetch_json_field(data, "object", :object) do
        {:ok, object} when is_map(object) ->
          validate_indexed_reference(object, "inReplyTo", :inReplyTo)

        {:conflict, _value} ->
          [data: "ActivityPub object has conflicting JSON keys"]

        _other ->
          []
      end

    actor_errors ++ object_errors
  end

  defp validate_indexed_references(data, :object) do
    [{"actor", :actor}, {"attributedTo", :attributedTo}, {"inReplyTo", :inReplyTo}]
    |> Enum.flat_map(fn {key, field} -> validate_indexed_reference(data, key, field) end)
  end

  defp validate_indexed_reference(data, key, field) do
    atom_key =
      case key do
        "actor" -> :actor
        "attributedTo" -> :attributedTo
        "inReplyTo" -> :inReplyTo
      end

    case fetch_json_field(data, key, atom_key) do
      :missing ->
        []

      {:ok, nil} ->
        []

      {:ok, value} ->
        if valid_indexed_reference_value?(value) do
          []
        else
          [
            {:data,
             "ActivityPub #{field} reference must be valid JSON within the 2048-byte index limit"}
          ]
        end

      {:conflict, _value} ->
        [{:data, "ActivityPub #{field} reference has conflicting JSON keys"}]
    end
  end

  defp valid_indexed_reference_value?(value) when is_binary(value), do: valid?(value)

  defp valid_indexed_reference_value?(value) when is_map(value) or is_list(value) do
    with true <- JSONSafety.storable?(value),
         {:ok, encoded} <- Jason.encode(value) do
      byte_size(encoded) + jsonb_spacing(value) <= @max_bytes
    else
      _other -> false
    end
  end

  defp valid_indexed_reference_value?(_value), do: false

  # PostgreSQL's JSONB text form adds separator spaces that Jason's compact
  # encoding omits. Include that small but important difference in the index
  # budget calculation for embedded objects and multi-value references.
  defp jsonb_spacing(value) when is_map(value) do
    key_count = map_size(value)

    nested_spacing =
      value
      |> Map.values()
      |> Enum.reduce(0, fn nested_value, total -> total + jsonb_spacing(nested_value) end)

    key_count + max(key_count - 1, 0) + nested_spacing
  end

  defp jsonb_spacing(value) when is_list(value) do
    Enum.reduce(value, max(length(value) - 1, 0), fn nested_value, total ->
      total + jsonb_spacing(nested_value)
    end)
  end

  defp jsonb_spacing(_value), do: 0

  defp fetch_json_field(data, key, atom_key) do
    case {Map.fetch(data, key), Map.fetch(data, atom_key)} do
      {{:ok, value}, :error} -> {:ok, value}
      {:error, {:ok, value}} -> {:ok, value}
      {{:ok, _string_value}, {:ok, atom_value}} -> {:conflict, atom_value}
      {:error, :error} -> :missing
    end
  end
end

# end of indexed_id.ex
