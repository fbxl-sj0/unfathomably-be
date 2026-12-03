# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.LogSafe do
  @moduledoc """
  Keeps ActivityPub diagnostics useful without writing remote post bodies to logs.

  Incoming activities may be private, and validation errors may carry the
  rejected object. Log only bounded wire identifiers and error categories.
  """

  # Remote identifiers are untrusted input. Keep each field short enough that
  # one malformed delivery cannot dominate a journal entry.
  @identifier_limit 160

  def activity(%{} = data) do
    ["type", "id", "actor"]
    |> Enum.map_join(" ", fn key ->
      value =
        case Map.get(data, key) do
          value when is_binary(value) -> String.slice(value, 0, @identifier_limit)
          _ -> nil
        end

      "#{key}=#{inspect(value)}"
    end)
  end

  def activity(_), do: "type=nil id=nil actor=nil"

  def reason({:error, reason}), do: reason(reason)
  def reason(%Ecto.Changeset{errors: errors}), do: {:invalid_fields, Keyword.keys(errors)}

  def reason({kind, {:error, %Ecto.Changeset{} = changeset}}) when is_atom(kind),
    do: {kind, reason(changeset)}

  def reason({kind, %Ecto.Changeset{} = changeset}) when is_atom(kind),
    do: {kind, reason(changeset)}

  def reason({kind, value}) when is_atom(kind) and (is_atom(value) or is_integer(value)),
    do: {kind, value}

  def reason({kind, _}) when is_atom(kind), do: kind
  def reason(reason) when is_atom(reason), do: reason
  def reason(_), do: :unclassified
end

# end of log_safe.ex
