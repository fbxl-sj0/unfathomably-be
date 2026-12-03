# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# Project: Unfathomably BE ActivityPub validators
# File: date_time.ex
# Purpose: Validate and normalize ActivityStreams date-time values.
# Responsibilities: Accept supported RFC3339 forms and store them in UTC.
# This file intentionally does not validate unrelated ActivityPub fields.

defmodule Pleroma.EctoType.ActivityPub.ObjectValidators.DateTime do
  @moduledoc """
  ActivityStreams date fields use RFC3339 date-times. RFC3339 allows the
  seconds component to be omitted, while `DateTime.from_iso8601/1` requires it.
  This module adds zero seconds to that minute-precision form and normalizes
  accepted values to UTC.

  DateTimes without a timezone offset are treated as UTC.

  Reference: https://www.w3.org/TR/activitystreams-vocabulary/#dfn-published
  """
  use Ecto.Type

  # Preserve the optional fractional seconds and zone while adding the
  # seconds field required by DateTime.from_iso8601/1.
  @date_time_without_seconds ~r/\A(?<date_and_minute>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2})(?<fraction>\.[0-9]+)?(?<offset>Z|[+-][0-9]{2}:[0-9]{2})?\z/

  def type, do: :string

  def cast(datetime) when is_binary(datetime) do
    datetime
    |> add_missing_seconds()
    |> parse()
  end

  def cast(_), do: :error

  defp add_missing_seconds(datetime) do
    case Regex.named_captures(@date_time_without_seconds, datetime) do
      %{"date_and_minute" => date_and_minute, "fraction" => fraction, "offset" => offset} ->
        date_and_minute <> ":00" <> (fraction || "") <> (offset || "")

      _ ->
        datetime
    end
  end

  defp parse(datetime) do
    case DateTime.from_iso8601(datetime) do
      {:ok, parsed_datetime, _offset} ->
        {:ok, DateTime.to_iso8601(parsed_datetime)}

      {:error, :missing_offset} ->
        parse("#{datetime}Z")

      _ ->
        :error
    end
  end

  def dump(data) do
    {:ok, data}
  end

  def load(data) do
    {:ok, data}
  end
end

# end of date_time.ex
