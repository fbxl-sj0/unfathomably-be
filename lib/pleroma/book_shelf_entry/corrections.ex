# Project: Unfathomably book library maintenance
# File: corrections.ex
# Purpose: Review and explicitly correct a local reader's library presentation.
# Responsibilities: Fresh staff authority, bounded metadata and locked revisions.
# This file does not merge editions, edit remote objects or publish activity.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.BookShelfEntry.Corrections do
  import Ecto.Query

  alias Ecto.Changeset
  alias Pleroma.BookShelfEntry
  alias Pleroma.BookShelfEntry.DataQuality
  alias Pleroma.ISBN
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User

  require Logger

  @fields ~w(title subtitle author image isbn published_at)
  @max_id 9_223_372_036_854_775_807
  @max_field_bytes 2_048
  # Six bounded fields fit below this budget, with room for legacy extra keys.
  @max_presentation_bytes 16_384
  @query_timeout 5_000

  def preview(administrator, id) when is_integer(id) and id > 0 and id <= @max_id do
    with :ok <- authorize(administrator, false),
         {:ok, entry} <- fetch_entry(id),
         {:ok, reader} <- local_reader(entry) do
      {:ok, snapshot(entry, reader)}
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] -> unavailable(error)
  end

  def preview(_administrator, _id), do: {:error, :invalid_input}

  def correct(administrator, id, expected_revision, fields)
      when is_integer(id) and id > 0 and id <= @max_id do
    with :ok <- validate_revision(expected_revision),
         {:ok, fields} <- validate_fields(fields) do
      Repo.transaction(fn ->
        correct_locked(administrator, id, expected_revision, fields)
      end)
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] -> unavailable(error)
  end

  def correct(_administrator, _id, _revision, _fields), do: {:error, :invalid_input}

  # This helper runs inside the caller's transaction. Lock ownership, fresh
  # authority and rollback remain one unit even though validation is separate.
  defp correct_locked(administrator, id, expected_revision, fields) do
    with :ok <- authorize(administrator, true),
         {:ok, previous} <- fetch_entry(id),
         :ok <- lock_book(previous),
         {:ok, entry} <- fetch_entry(id, true),
         {:ok, reader} <- local_reader(entry),
         :ok <- matching_revision(entry, expected_revision),
         {:ok, updated} <- update_presentation(entry, fields) do
      snapshot(updated, reader)
    else
      {:error, reason} -> Repo.rollback(reason)
    end
  end

  # Timestamps in this historical table have second precision. Include actual
  # mutable state so two edits in the same second cannot share a stale token.
  # Deterministic term encoding gives both HA nodes the same opaque revision.
  def revision(%BookShelfEntry{} = entry) do
    entry
    |> Map.take([
      :id,
      :user_id,
      :book_uri,
      :shelf,
      :progress,
      :progress_mode,
      :presentation,
      :started_at,
      :finished_at,
      :inserted_at,
      :updated_at
    ])
    |> :erlang.term_to_binary([:deterministic])
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
  end

  defp authorize(%User{id: id}, locked?) when is_binary(id) do
    query = User |> where(id: ^id)
    query = if locked?, do: lock(query, "FOR SHARE"), else: query

    case Repo.one(query, timeout: @query_timeout) do
      %User{
        local: true,
        is_admin: true,
        is_active: true,
        is_approved: true,
        is_confirmed: true
      } ->
        :ok

      _ ->
        {:error, :forbidden}
    end
  end

  defp authorize(_administrator, _locked?), do: {:error, :forbidden}

  defp fetch_entry(id, locked? \\ false) do
    # Check type/size in SQL before the Ecto map loader or response encoder sees
    # malformed legacy JSON. Exact primary-key lookups never scan a catalogue.
    query =
      BookShelfEntry
      |> where(id: ^id)
      |> where(
        [entry],
        fragment("octet_length(?) <= ?", entry.book_uri, ^@max_field_bytes) and
          fragment(
            "(? IS NULL OR (jsonb_typeof(?) = 'object' AND octet_length(?::text) <= ?))",
            entry.presentation,
            entry.presentation,
            entry.presentation,
            ^@max_presentation_bytes
          )
      )

    query = if locked?, do: lock(query, "FOR UPDATE"), else: query

    case Repo.one(query, timeout: @query_timeout) do
      %BookShelfEntry{} = entry -> {:ok, entry}
      nil -> missing_or_unsupported(id)
    end
  end

  defp missing_or_unsupported(id) do
    if Repo.exists?(from(entry in BookShelfEntry, where: entry.id == ^id),
         timeout: @query_timeout
       ) do
      {:error, :invalid_metadata}
    else
      {:error, :not_found}
    end
  end

  defp local_reader(entry) do
    case Repo.get(User, entry.user_id, timeout: @query_timeout) do
      %User{local: true} = reader -> {:ok, reader}
      _ -> {:error, :non_local_library}
    end
  end

  defp lock_book(entry) do
    # Match BookShelfEntry.put/remove's advisory key and acquire it before the
    # row lock. Reading-state writes cannot slip between revision check/update.
    key = "book_shelf_entry:#{entry.user_id}:#{String.trim(entry.book_uri)}"

    case Repo.query("SELECT pg_advisory_xact_lock(hashtextextended($1, 0))", [key],
           timeout: @query_timeout
         ) do
      {:ok, _result} -> :ok
      {:error, _reason} -> {:error, :database_unavailable}
    end
  end

  defp validate_revision(value) when is_binary(value) and byte_size(value) == 64 do
    if Regex.match?(~r/\A[0-9a-f]{64}\z/, value), do: :ok, else: {:error, :invalid_input}
  end

  defp validate_revision(_value), do: {:error, :invalid_input}

  defp matching_revision(entry, expected) do
    if revision(entry) == expected, do: :ok, else: {:error, :stale_entry}
  end

  defp validate_fields(fields) when is_map(fields) and map_size(fields) in 1..6 do
    Enum.reduce_while(fields, {:ok, %{}}, fn {key, value}, {:ok, result} ->
      key = if is_atom(key), do: Atom.to_string(key), else: key

      with true <- key in @fields and not Map.has_key?(result, key),
           {:ok, value} <- valid_value(key, value) do
        {:cont, {:ok, Map.put(result, key, value)}}
      else
        _ -> {:halt, {:error, :invalid_input}}
      end
    end)
  end

  defp validate_fields(_fields), do: {:error, :invalid_input}

  defp valid_value(_field, nil), do: {:ok, nil}

  defp valid_value(field, value) when is_binary(value) and byte_size(value) <= @max_field_bytes do
    if String.valid?(value) and not String.contains?(value, <<0>>) do
      normalize_value(field, String.trim(value))
    else
      {:error, :invalid_input}
    end
  end

  defp valid_value(_field, _value), do: {:error, :invalid_input}
  defp normalize_value(_field, ""), do: {:ok, nil}

  defp normalize_value("isbn", value) do
    if ISBN.valid?(value) do
      {:ok, value |> String.replace(~r/[\s-]/u, "") |> String.upcase()}
    else
      {:error, :invalid_input}
    end
  end

  defp normalize_value("image", value) do
    case URI.parse(value) do
      %URI{scheme: scheme, host: host, userinfo: nil}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        {:ok, value}

      _ ->
        {:error, :invalid_input}
    end
  end

  defp normalize_value(_field, value), do: {:ok, value}

  defp update_presentation(entry, fields) do
    presentation =
      Enum.reduce(fields, entry.presentation || %{}, fn
        {key, nil}, result -> Map.delete(result, key)
        {key, value}, result -> Map.put(result, key, value)
      end)

    cond do
      stored_presentation_bytes(presentation) > @max_presentation_bytes ->
        {:error, :invalid_metadata}

      presentation == entry.presentation ->
        {:ok, entry}

      true ->
        Repo.update(Changeset.change(entry, presentation: presentation), timeout: @query_timeout)
    end
  end

  defp stored_presentation_bytes(presentation) do
    # The read guard measures JSONB's text representation, which adds spacing.
    # Compact encoder bytes alone could permit a save that its next read denies.
    # The TEXT cast also keeps the driver from encoding this JSON as a string.
    %{rows: [[bytes]]} =
      Repo.query!("SELECT octet_length($1::text::jsonb::text)", [Jason.encode!(presentation)],
        timeout: @query_timeout
      )

    bytes
  end

  defp snapshot(entry, reader) do
    presentation = entry.presentation || %{}

    shown =
      presentation
      |> Map.take(@fields)
      |> Enum.filter(fn {_field, value} ->
        is_binary(value) and byte_size(value) <= @max_field_bytes and String.valid?(value)
      end)
      |> Map.new()

    invalid_fields =
      @fields
      |> Enum.filter(fn field ->
        Map.has_key?(presentation, field) and
          match?({:error, _}, valid_value(field, presentation[field]))
      end)

    object = Object.get_by_ap_id(entry.book_uri)
    objects = if object, do: %{entry.book_uri => object.data}, else: %{}
    report = DataQuality.inspect_entries([entry], objects)

    remote_issues =
      report.issues
      |> Enum.flat_map(& &1.fields)
      |> Enum.filter(&String.starts_with?(&1, "object."))

    %{
      entry_id: Integer.to_string(entry.id),
      reader: %{id: reader.id, acct: User.full_nickname(reader)},
      book_uri: entry.book_uri,
      revision: revision(entry),
      presentation: shown,
      invalid_fields: invalid_fields,
      remote_issues: remote_issues,
      shelf: entry.shelf,
      progress: entry.progress,
      progress_mode: entry.progress_mode,
      started_at: entry.started_at,
      finished_at: entry.finished_at
    }
  end

  defp unavailable(error) do
    Logger.warning("Book library correction query failed (#{inspect(error.__struct__)})")
    {:error, :database_unavailable}
  end
end

# End of corrections.ex.
