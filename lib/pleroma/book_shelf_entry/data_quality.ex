# Unfathomably book library maintenance
# File: data_quality.ex
# Inspect bounded library pages for bad metadata and duplicate candidates.
# Owns read-only diagnostics, not catalogue merging, shelf writes or federation.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.BookShelfEntry.DataQuality do
  @moduledoc "Read-only, resumable diagnostics for native book libraries."

  import Ecto.Query

  alias Pleroma.BookShelfEntry
  alias Pleroma.ISBN
  alias Pleroma.Object
  alias Pleroma.Repo

  require Logger

  @default_limit 100
  @max_limit 500
  @max_cursor 9_223_372_036_854_775_807
  @query_timeout 5_000
  @max_isbn_bytes 2_048
  @book_types ["Book", "Edition", "Work"]
  @isbn_fields ["isbn", "isbn10", "isbn13", "isbn_10", "isbn_13"]
  @isbn_lengths %{"isbn10" => 10, "isbn_10" => 10, "isbn13" => 13, "isbn_13" => 13}

  @doc "Validate scan options before starting a task or touching the database."
  @spec validate_options(term()) :: {:ok, keyword()} | {:error, :invalid_options}
  def validate_options(options) when is_list(options) do
    if length(options) <= 2 and Keyword.keyword?(options) do
      validate_keyword_options(options)
    else
      {:error, :invalid_options}
    end
  end

  def validate_options(_options), do: {:error, :invalid_options}

  defp validate_keyword_options(options) do
    keys = Keyword.keys(options)

    if Enum.all?(keys, &(&1 in [:limit, :after_id])) and
         length(keys) == MapSet.size(MapSet.new(keys)) do
      validate_bounds(
        Keyword.get(options, :limit, @default_limit),
        Keyword.get(options, :after_id, 0)
      )
    else
      {:error, :invalid_options}
    end
  end

  defp validate_bounds(limit, cursor)
       when is_integer(limit) and limit >= 1 and limit <= @max_limit and
              is_integer(cursor) and cursor >= 0 and cursor <= @max_cursor,
       do: {:ok, [limit: limit, after_id: cursor]}

  defp validate_bounds(_limit, _cursor), do: {:error, :invalid_options}

  @doc "Inspect one indexed shelf page and its already-cached objects; never fetch a peer."
  @spec audit(keyword()) :: {:ok, map()} | {:error, :invalid_options | :database_unavailable}
  def audit(options \\ []) do
    with {:ok, options} <- validate_options(options) do
      limit = Keyword.fetch!(options, :limit)
      cursor = Keyword.fetch!(options, :after_id)

      rows =
        BookShelfEntry
        |> where([entry], entry.id > ^cursor)
        |> order_by([entry], asc: entry.id)
        |> limit(^(limit + 1))
        |> Repo.all(timeout: @query_timeout)

      {entries, remainder} = Enum.split(rows, limit)
      objects = cached_objects(entries)
      report = inspect_entries(entries, objects)
      next_cursor = if entries == [], do: cursor, else: List.last(entries).id

      {:ok,
       Map.merge(report, %{
         next_cursor: next_cursor,
         has_more: remainder != [],
         duplicate_scope: "same_reader_current_page"
       })}
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      # Database errors can include full SQL parameters. Do not print private
      # book URIs, library contents or connection credentials into task logs.
      Logger.warning("Book library quality query failed (#{inspect(error.__struct__)})")
      {:error, :database_unavailable}
  end

  @doc "Build an identity-only report without modifying the supplied library data."
  @spec inspect_entries([BookShelfEntry.t()], map()) :: map()
  def inspect_entries(entries, objects \\ %{}) do
    issues =
      Enum.flat_map(entries, fn entry ->
        fields =
          presentation_problems(entry.presentation) ++ object_problems(objects[entry.book_uri])

        if fields == [], do: [], else: [%{entry_id: entry.id, fields: fields}]
      end)

    %{
      entries_checked: length(entries),
      issues: issues,
      duplicate_candidates: duplicate_candidates(entries, objects)
    }
  end

  defp cached_objects([]), do: %{}

  defp cached_objects(entries) do
    uris = entries |> Enum.map(& &1.book_uri) |> Enum.uniq()

    # The existing AP object-id expression index serves exact URI lookups.
    # Do not scan the entire remote catalogue or hydrate uncached objects.
    Object
    |> where([object], fragment("?->>'id'", object.data) in ^uris)
    |> select([object], {fragment("?->>'id'", object.data), object.data})
    |> Repo.all(timeout: @query_timeout)
    |> Map.new()
  end

  defp presentation_problems(nil), do: []

  defp presentation_problems(presentation) when is_map(presentation) do
    if invalid_isbn?(presentation["isbn"]), do: ["presentation.isbn"], else: []
  end

  defp presentation_problems(_presentation), do: ["presentation"]

  defp object_problems(object) do
    if book_object?(object) do
      Enum.flat_map(@isbn_fields, &object_isbn_problems(object, &1))
    else
      []
    end
  end

  defp object_isbn_problems(object, field) do
    if invalid_isbn?(object[field], field), do: ["object." <> field], else: []
  end

  defp invalid_isbn?(value, field \\ "isbn")

  defp invalid_isbn?(value, _field) when value in [nil, ""], do: false

  defp invalid_isbn?(value, field) when is_binary(value) do
    byte_size(value) > @max_isbn_bytes or not String.valid?(value) or not ISBN.valid?(value) or
      wrong_isbn_length?(value, field)
  end

  defp invalid_isbn?(_value, _field), do: true

  defp wrong_isbn_length?(value, field) do
    # Imports can put a checksummed ISBN-13 in an ISBN-10 slot. Preserve that
    # wire metadata for review, but do not treat a valid checksum as proof that
    # the field is well formed. Generic local overrides accept either format.
    case Map.get(@isbn_lengths, field) do
      nil -> false
      expected -> byte_size(normalize_isbn(value)) != expected
    end
  end

  defp book_object?(%{"type" => type}) when type in @book_types, do: true

  defp book_object?(%{"type" => types}) when is_list(types),
    do: Enum.any?(types, &(&1 in @book_types))

  defp book_object?(_object), do: false

  defp duplicate_candidates(entries, objects) do
    entries
    |> Enum.reduce(%{}, fn entry, groups ->
      entry
      |> identifier_keys(objects[entry.book_uri])
      |> Enum.reduce(groups, fn isbn, groups ->
        Map.update(groups, {entry.user_id, isbn}, [entry], &[entry | &1])
      end)
    end)
    |> Enum.flat_map(fn {_key, entries} ->
      # Equal ISBNs identify a review candidate, not permission to merge remote
      # editions, authors, shelves, progress or somebody else's reading state.
      if entries |> Enum.map(& &1.book_uri) |> Enum.uniq() |> length() > 1 do
        [%{entry_ids: entries |> Enum.map(& &1.id) |> Enum.sort()}]
      else
        []
      end
    end)
    |> Enum.uniq_by(& &1.entry_ids)
    |> Enum.sort_by(& &1.entry_ids)
  end

  defp identifier_keys(entry, object) do
    presentation = if is_map(entry.presentation), do: entry.presentation, else: %{}
    values = if book_object?(object), do: Enum.map(@isbn_fields, &{&1, object[&1]}), else: []

    [{"isbn", presentation["isbn"]} | values]
    |> Enum.flat_map(fn {field, value} ->
      case canonical_isbn(value, field) do
        nil -> []
        isbn -> [isbn]
      end
    end)
    |> Enum.uniq()
  end

  defp canonical_isbn(value, field) when is_binary(value) do
    if not invalid_isbn?(value, field) do
      normalized = normalize_isbn(value)

      cond do
        Regex.match?(~r/\A[0-9]{13}\z/, normalized) -> normalized
        Regex.match?(~r/\A[0-9]{9}[0-9X]\z/, normalized) -> isbn10_to_isbn13(normalized)
        true -> nil
      end
    end
  end

  defp canonical_isbn(_value, _field), do: nil

  defp normalize_isbn(value), do: value |> String.replace(~r/[\s-]+/u, "") |> String.upcase()

  defp isbn10_to_isbn13(isbn) do
    prefix = "978" <> String.slice(isbn, 0, 9)

    sum =
      prefix
      |> String.to_charlist()
      |> Enum.with_index()
      |> Enum.reduce(0, fn {digit, index}, sum ->
        # ISBN-13 uses alternating 1/3 weights over the first twelve digits.
        sum + (digit - ?0) * if(rem(index, 2) == 0, do: 1, else: 3)
      end)

    prefix <> Integer.to_string(rem(10 - rem(sum, 10), 10))
  end
end

# end of data_quality.ex
