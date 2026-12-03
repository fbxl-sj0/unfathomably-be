# Unfathomably native book library
# ---------------------------------
#
# File: book_shelf_entry.ex
#
# Purpose:
#
#   Maintain useful local reading state for federated Book and Edition objects.
#
# Responsibilities:
#
#   * validate bounded book URIs, shelf metadata, and reading progress
#   * provide duplicate-safe shelf moves
#   * render stable BookWyrm Shelf and ShelfItem identifiers
#   * keep library bookkeeping separate from publishable reading activity
#
# This file intentionally does NOT contain HTTP controller or frontend logic.

defmodule Pleroma.BookShelfEntry do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query

  alias Pleroma.BookShelfEntry
  alias Pleroma.Config
  alias Pleroma.ISBN
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.IndexedId
  alias Pleroma.Web.ActivityPub.JSONSafety

  @shelves ["to-read", "reading", "read", "stopped-reading"]
  @progress_modes ["page", "percent"]
  @max_presentation_text_bytes 2_048
  # The existing progress column is PostgreSQL int4; reject overflow in the API.
  @max_progress 2_147_483_647
  @book_object_types ["Book", "Edition", "Work"]
  # Catalogue pages are small; reject oversized work before touching the database.
  @max_kind_lookup_urls 100
  @kind_lookup_timeout 5_000

  schema "book_shelf_entries" do
    belongs_to(:user, User, type: FlakeId.Ecto.CompatType)
    field(:book_uri, :string)
    field(:shelf, :string)
    field(:progress, :integer)
    field(:progress_mode, :string)
    field(:presentation, :map, default: %{})
    field(:started_at, :utc_datetime_usec)
    field(:finished_at, :utc_datetime_usec)

    timestamps()
  end

  def shelves, do: @shelves

  @doc """
  Returns whether a URI identifies a book object that can safely participate in
  BookWyrm-shaped federation.

  Local-only metadata records may still be useful on a personal shelf, but an
  Add, Remove, or Review must not claim that an ordinary catalog HTML page is
  an ActivityPub Book. Cached Book/Edition/Work objects and book routes on an
  explicitly configured BookWyrm service are the bounded trust boundary.
  """
  def federatable_book_uri?(book_uri), do: is_binary(federatable_book_kind(book_uri))

  @doc "Returns the cached ActivityPub book kind, or a generic book for a configured BookWyrm route."
  def federatable_book_kind(book_uri) when is_binary(book_uri) do
    book_uri = safe_trim_book_uri(book_uri)

    if IndexedId.valid?(book_uri) do
      case Object.get_cached_by_ap_id(book_uri) do
        %Object{data: %{"type" => type}} -> book_object_kind(type)
        _ -> if(configured_bookwyrm_uri?(book_uri), do: "book")
      end
    else
      nil
    end
  end

  def federatable_book_kind(_book_uri), do: nil

  @doc """
  Classifies a bounded catalogue page in one database lookup.

  Returned keys are trimmed URIs. A stored explicit type, including nil or a
  Tombstone, takes precedence over configured-host fallback. Missing objects
  may still use the existing explicitly configured BookWyrm trust boundary.
  Oversized pages fail closed without querying or traversing the whole input.
  """
  @spec federatable_book_kinds(term()) :: map()
  def federatable_book_kinds(book_uris) when is_list(book_uris) do
    page = Enum.take(book_uris, @max_kind_lookup_urls + 1)

    if length(page) > @max_kind_lookup_urls do
      %{}
    else
      page
      |> Enum.filter(fn value ->
        IndexedId.valid?(value)
      end)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))
      |> Enum.uniq()
      |> lookup_book_kinds()
    end
  end

  def federatable_book_kinds(_book_uris), do: %{}

  def changeset(entry, attrs) do
    entry
    |> cast(attrs, [
      :user_id,
      :book_uri,
      :shelf,
      :progress,
      :progress_mode,
      :presentation,
      :started_at,
      :finished_at
    ])
    |> update_change(:book_uri, &safe_trim_book_uri/1)
    |> validate_required([:user_id, :book_uri, :shelf])
    |> validate_inclusion(:shelf, @shelves)
    |> validate_inclusion(:progress_mode, @progress_modes)
    |> validate_number(:progress,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: @max_progress
    )
    |> validate_progress_mode_required()
    |> validate_percent_progress()
    |> validate_reading_dates()
    |> validate_book_uri()
    |> unique_constraint([:user_id, :book_uri])
    |> check_constraint(:shelf, name: :book_shelf_entries_shelf_check)
    |> check_constraint(:progress_mode, name: :book_shelf_entries_progress_mode_check)
    |> check_constraint(:progress, name: :book_shelf_entries_progress_check)
    |> check_constraint(:finished_at, name: :book_shelf_entries_reading_dates_order)
  end

  def list(%User{id: user_id}, shelf \\ nil) do
    BookShelfEntry
    |> where(user_id: ^user_id)
    |> maybe_filter_shelf(shelf)
    |> order_by([entry], desc: entry.updated_at, desc: entry.id)
    |> Repo.all()
  end

  def put(%User{} = user, attrs) when is_map(attrs) do
    attrs = stringify_keys(attrs)
    book_uri = safe_trim_book_uri(Map.get(attrs, "book_uri"))

    if valid_book_uri?(book_uri) do
      put_valid_book_uri(user, attrs, book_uri)
    else
      {:error,
       changeset(%BookShelfEntry{}, %{
         user_id: user.id,
         book_uri: Map.get(attrs, "book_uri"),
         shelf: Map.get(attrs, "shelf")
       })}
    end
  end

  defp put_valid_book_uri(%User{} = user, attrs, book_uri) do
    attrs = Map.put(attrs, "book_uri", book_uri)

    Repo.transaction(fn ->
      lock_user_book(user, book_uri)
      previous = get_for_update(user, book_uri)

      with :ok <- validate_expected_updated_at(previous, attrs) do
        shelf = Map.get(attrs, "shelf")
        {started_at, finished_at} = reading_dates(previous, shelf, DateTime.utc_now())

        changes = %{
          user_id: user.id,
          book_uri: book_uri,
          shelf: shelf,
          progress: supplied_or_existing(attrs, "progress", previous),
          progress_mode: supplied_or_existing(attrs, "progress_mode", previous),
          presentation: merged_presentation(previous, attrs),
          started_at: started_at,
          finished_at: finished_at
        }

        case Repo.insert_or_update(changeset(previous || %BookShelfEntry{}, changes)) do
          {:ok, entry} -> entry
          {:error, reason} -> Repo.rollback(reason)
        end
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  def remove(user, book_uri, expected_updated_at \\ nil)

  def remove(%User{} = user, book_uri, expected_updated_at) when is_binary(book_uri) do
    book_uri = safe_trim_book_uri(book_uri)

    if IndexedId.valid?(book_uri) do
      Repo.transaction(fn ->
        lock_user_book(user, book_uri)
        entry = get_for_update(user, book_uri)

        with :ok <- validate_expected_updated_at(entry, expected_updated_at) do
          case entry do
            %BookShelfEntry{} ->
              case Repo.delete(entry) do
                {:ok, deleted} -> deleted
                {:error, reason} -> Repo.rollback(reason)
              end

            nil ->
              nil
          end
        else
          {:error, reason} -> Repo.rollback(reason)
        end
      end)
    else
      {:error, :invalid_book_uri}
    end
  end

  def remove(%User{}, _, _), do: {:error, :invalid_book_uri}

  def get(%User{id: user_id}, book_uri) when is_binary(book_uri) do
    book_uri = safe_trim_book_uri(book_uri)

    if IndexedId.valid?(book_uri),
      do: Repo.get_by(BookShelfEntry, user_id: user_id, book_uri: book_uri),
      else: nil
  end

  def get(%User{}, _), do: nil

  # Row locks cannot serialize two inserts while neither transaction can see
  # an existing row. Use one transaction-scoped key for both shelf operations.
  defp lock_user_book(%User{id: user_id}, book_uri) when is_binary(book_uri) do
    key = "book_shelf_entry:#{user_id}:#{String.trim(book_uri)}"
    Repo.query!("SELECT pg_advisory_xact_lock(hashtextextended($1, 0))", [key])
    :ok
  end

  defp lock_user_book(_, _), do: :ok

  defp get_for_update(%User{id: user_id}, book_uri) when is_binary(book_uri) do
    BookShelfEntry
    |> where(user_id: ^user_id, book_uri: ^String.trim(book_uri))
    |> lock("FOR UPDATE")
    |> Repo.one()
  end

  defp get_for_update(%User{}, _), do: nil

  defp validate_expected_updated_at(previous, attrs) when is_map(attrs) do
    case Map.fetch(attrs, "expected_updated_at") do
      :error -> :ok
      {:ok, expected_updated_at} -> validate_expected_updated_at(previous, expected_updated_at)
    end
  end

  defp validate_expected_updated_at(_previous, nil), do: :ok

  defp validate_expected_updated_at(%BookShelfEntry{updated_at: actual}, expected)
       when is_binary(expected) do
    with {:ok, expected} <- NaiveDateTime.from_iso8601(expected),
         :eq <- NaiveDateTime.compare(actual, expected) do
      :ok
    else
      _ -> {:error, :stale_book_shelf}
    end
  end

  defp validate_expected_updated_at(_previous, _expected), do: {:error, :stale_book_shelf}

  def collection_uri(%User{ap_id: ap_id}, shelf) when shelf in @shelves,
    do: "#{ap_id}/books/#{shelf}"

  def shelf_item(%User{} = user, %BookShelfEntry{} = entry) do
    %{
      "id" => "#{collection_uri(user, entry.shelf)}/items/#{entry.id}",
      "type" => "ShelfItem",
      "actor" => user.ap_id,
      "book" => entry.book_uri
    }
  end

  defp maybe_filter_shelf(query, shelf) when shelf in @shelves, do: where(query, shelf: ^shelf)
  defp maybe_filter_shelf(query, _), do: query

  defp validate_book_uri(changeset) do
    validate_change(changeset, :book_uri, fn :book_uri, value ->
      cond do
        not IndexedId.valid?(value) ->
          [book_uri: "must contain valid text within the 2048-byte index limit"]

        valid_book_uri?(value) ->
          []

        true ->
          [book_uri: "must be an absolute HTTP or HTTPS URL"]
      end
    end)
  end

  defp valid_book_uri?(book_uri) when is_binary(book_uri) do
    IndexedId.valid?(book_uri) and
      case URI.parse(book_uri) do
        %URI{scheme: scheme, host: host} when scheme in ["http", "https"] and is_binary(host) ->
          true

        _ ->
          false
      end
  rescue
    URI.Error -> false
    ArgumentError -> false
  end

  defp valid_book_uri?(_book_uri), do: false

  defp safe_trim_book_uri(book_uri) when is_binary(book_uri) do
    if JSONSafety.text?(book_uri), do: String.trim(book_uri), else: book_uri
  end

  defp safe_trim_book_uri(book_uri), do: book_uri

  defp validate_percent_progress(changeset) do
    case {get_field(changeset, :progress_mode), get_field(changeset, :progress)} do
      {"percent", progress} when is_integer(progress) and progress > 100 ->
        add_error(changeset, :progress, "must be at most 100 when measured as percent")

      _ ->
        changeset
    end
  end

  defp validate_progress_mode_required(changeset) do
    if is_integer(get_field(changeset, :progress)) and
         is_nil(get_field(changeset, :progress_mode)) do
      add_error(changeset, :progress_mode, "is required when progress is supplied")
    else
      changeset
    end
  end

  defp validate_reading_dates(changeset) do
    case {get_field(changeset, :started_at), get_field(changeset, :finished_at)} do
      {%DateTime{} = started_at, %DateTime{} = finished_at} ->
        if DateTime.compare(finished_at, started_at) == :lt do
          add_error(changeset, :finished_at, "cannot be before the reading start")
        else
          changeset
        end

      _ ->
        changeset
    end
  end

  defp supplied_or_existing(attrs, "progress", %BookShelfEntry{} = previous) do
    if Map.has_key?(attrs, "progress"), do: Map.get(attrs, "progress"), else: previous.progress
  end

  defp supplied_or_existing(attrs, "progress_mode", %BookShelfEntry{} = previous) do
    if Map.has_key?(attrs, "progress_mode"),
      do: Map.get(attrs, "progress_mode"),
      else: previous.progress_mode
  end

  defp supplied_or_existing(attrs, key, nil), do: Map.get(attrs, key)

  defp merged_presentation(previous, attrs) do
    previous_presentation =
      if previous, do: sanitize_presentation(previous.presentation || %{}), else: %{}

    case Map.fetch(attrs, "presentation") do
      {:ok, presentation} -> Map.merge(previous_presentation, sanitize_presentation(presentation))
      :error -> previous_presentation
    end
  end

  defp reading_dates(nil, "reading", now), do: {now, nil}
  defp reading_dates(nil, "read", now), do: {now, now}
  defp reading_dates(nil, _shelf, _now), do: {nil, nil}
  defp reading_dates(%BookShelfEntry{shelf: "read"}, "reading", now), do: {now, nil}

  defp reading_dates(%BookShelfEntry{} = previous, "reading", now) do
    {previous.started_at || now, nil}
  end

  defp reading_dates(%BookShelfEntry{} = previous, "read", now) do
    {previous.started_at || now, previous.finished_at || now}
  end

  defp reading_dates(%BookShelfEntry{} = previous, "stopped-reading", _now) do
    {previous.started_at, nil}
  end

  defp reading_dates(%BookShelfEntry{}, "to-read", _now), do: {nil, nil}

  defp reading_dates(%BookShelfEntry{} = previous, _shelf, _now) do
    {previous.started_at, previous.finished_at}
  end

  defp sanitize_presentation(presentation) when is_map(presentation) do
    presentation
    |> stringify_keys()
    |> Map.take(["title", "subtitle", "author", "image", "isbn", "published_at"])
    |> Enum.reject(fn
      {"isbn", value} when is_binary(value) ->
        byte_size(value) > @max_presentation_text_bytes or
          not JSONSafety.text?(value) or not ISBN.valid?(value)

      {_key, value} ->
        not JSONSafety.text?(value) or byte_size(value) > @max_presentation_text_bytes
    end)
    |> Map.new()
  end

  defp sanitize_presentation(_), do: %{}
  defp stringify_keys(map), do: Map.new(map, fn {key, value} -> {to_string(key), value} end)

  defp lookup_book_kinds([]), do: %{}

  defp lookup_book_kinds(book_uris) do
    known_kinds =
      Object
      |> where([object], fragment("?->>'id'", object.data) in ^book_uris)
      |> select([object], {
        fragment("?->>'id'", object.data),
        fragment("?->'type'", object.data),
        fragment("jsonb_exists(?, 'type')", object.data)
      })
      |> Repo.all(timeout: @kind_lookup_timeout)
      |> Map.new(fn {uri, type, explicit_type?} ->
        kind =
          if explicit_type?,
            do: book_object_kind(type),
            else: if(configured_bookwyrm_uri?(uri), do: "book")

        {uri, kind}
      end)

    Map.new(book_uris, fn uri ->
      # Map.fetch distinguishes a known rejection from an uncached URI. An
      # or/fallback expression would resurrect deleted or non-book rows.
      kind =
        case Map.fetch(known_kinds, uri) do
          {:ok, kind} -> kind
          :error -> if(configured_bookwyrm_uri?(uri), do: "book")
        end

      {uri, kind}
    end)
  end

  defp book_object_kind(type) when type in @book_object_types, do: String.downcase(type)

  defp book_object_kind(types) when is_list(types) do
    Enum.find_value(["Edition", "Work", "Book"], fn type ->
      if type in types, do: book_object_kind(type)
    end)
  end

  defp book_object_kind(_type), do: nil

  defp configured_bookwyrm_uri?(book_uri) do
    uri = URI.parse(book_uri)
    host = if is_binary(uri.host), do: String.downcase(uri.host)

    configured_hosts =
      Config.get([:native_discovery, :bookwyrm_indexes], [])
      |> Enum.flat_map(fn index ->
        case URI.parse(to_string(index)) do
          %URI{host: configured_host} when is_binary(configured_host) ->
            [String.downcase(configured_host)]

          _ ->
            []
        end
      end)
      |> MapSet.new()

    uri.scheme in ["http", "https"] and is_binary(host) and
      MapSet.member?(configured_hosts, host) and
      is_binary(uri.path) and String.starts_with?(uri.path, "/book/")
  rescue
    _ -> false
  end
end

# end of book_shelf_entry.ex
