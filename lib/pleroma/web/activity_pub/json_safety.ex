# Unfathomably: ActivityPub storage boundary
# File: json_safety.ex
# Purpose: Check decoded text and nesting before PostgreSQL storage.
# Responsibilities: Reject unsafe UTF-8/NUL text, bound container traversal,
# and provide changeset callbacks and safe identifier-lookup checks.
# Does not rewrite signed documents, truncate identities, or validate AP semantics.

defmodule Pleroma.Web.ActivityPub.JSONSafety do
  @moduledoc false

  # This is a storage resource budget, not an ActivityPub vocabulary rule.
  # Sixty-four containers allow deeply embedded metadata while preventing
  # untrusted JSON from exhausting the validator or PostgreSQL stack. Width
  # is not capped here: geographic coordinates and model files can be large.
  @maximum_nesting 64

  # JSON allows U+0000, but PostgreSQL text and JSONB do not. Direct model
  # callers can also supply invalid UTF-8 without passing through Jason.
  @spec text?(term()) :: boolean()
  def text?(value) when is_binary(value),
    do: String.valid?(value) and :binary.match(value, <<0>>) == :nomatch

  def text?(_value), do: false

  @spec storable?(term()) :: boolean()
  def storable?(value), do: check_value(value, 0) == :ok

  @spec validate_field(atom(), term()) :: keyword()
  def validate_field(field, value) do
    case check_value(value, 0) do
      :ok -> []
      :invalid_text -> [{field, "contains invalid PostgreSQL text"}]
      :too_deep -> [{field, "exceeds the PostgreSQL data nesting limit"}]
      :invalid_container -> [{field, "contains an invalid PostgreSQL data container"}]
    end
  end

  defp check_value(value, _depth) when is_binary(value) do
    if text?(value), do: :ok, else: :invalid_text
  end

  defp check_value(value, depth)
       when (is_map(value) or is_list(value)) and depth >= @maximum_nesting,
       do: :too_deep

  defp check_value(value, depth) when is_map(value) do
    # Ecto timestamps are structs without Enumerable. Inspect their map
    # representation; the unsigned preview layer separately rejects structs.
    check_pairs(Map.to_list(value), depth + 1)
  end

  defp check_value(value, depth) when is_list(value), do: check_items(value, depth + 1)

  # Jason writes atom names as strings. Inspecting existing atoms must never
  # create atoms from untrusted input. Other typed Ecto scalars remain intact.
  defp check_value(value, _depth) when is_atom(value) do
    if text?(Atom.to_string(value)), do: :ok, else: :invalid_text
  end

  defp check_value(_value, _depth), do: :ok

  defp check_pairs([], _depth), do: :ok

  defp check_pairs([{key, value} | rest], depth) do
    with :ok <- check_value(key, depth),
         :ok <- check_value(value, depth) do
      check_pairs(rest, depth)
    end
  end

  # Walk the list tail explicitly. Improper lists supplied by direct callers
  # are rejected rather than raising through Enumerable or the JSON encoder.
  defp check_items([], _depth), do: :ok

  defp check_items([value | rest], depth) do
    with :ok <- check_value(value, depth) do
      check_items(rest, depth)
    end
  end

  defp check_items(_tail, _depth), do: :invalid_container
end

# end of json_safety.ex
