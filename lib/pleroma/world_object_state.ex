# Unfathomably Worlds workspace state
# -----------------------------------
#
# File: world_object_state.ex
#
# Purpose:
#   Store a local user's durable relationship with a native federated object.
#
# Responsibilities:
#   - validate object identifiers, families, workflow states, and progress
#   - keep personal progress and notes private unless explicitly shared
#   - provide bounded cursor pages for current-user and public-profile listings
#   - update start and finish timestamps as workflow state changes
#
# This file intentionally does not publish ActivityPub activities or alter the
# remote object's author-controlled lifecycle.

defmodule Pleroma.WorldObjectState do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.WorldObjectState

  @families ~w[
    audio video longform photo books bookmarks groups events development
    models marketplace games routes culture coordination publishing local generic
  ]

  @states %{
    "audio" => ~w[queued listening listened],
    "video" => ~w[watchlist watching watched],
    "longform" => ~w[saved reading finished],
    "photo" => ~w[saved],
    "books" => ~w[wishlist progress complete dropped],
    "bookmarks" => ~w[saved],
    "groups" => ~w[following],
    "events" => ~w[saved interested going attended],
    "development" => ~w[watching active completed],
    "models" => ~w[saved printing printed],
    "marketplace" => ~w[watching contacted closed],
    "games" => ~w[saved active completed],
    "routes" => ~w[saved planned completed],
    "culture" => ~w[wishlist progress complete dropped],
    "coordination" => ~w[watching helping completed],
    "publishing" => ~w[saved reading finished],
    "local" => ~w[saved],
    "generic" => ~w[saved]
  }

  @progress_units ~w[percent page chapter episode minute hour item move kilometre mile]
  @started_states ~w[listening watching reading progress going active printing contacted planned helping]
  @finished_states ~w[listened watched finished complete attended completed printed closed]
  @presentation_keys ~w[title subtitle author image media_url source_host duration]
  # Bound cursor decoding before parsing any client-supplied state.
  @max_cursor_bytes 128

  schema "world_object_states" do
    belongs_to(:user, User, type: FlakeId.Ecto.CompatType)
    field(:object_uri, :string)
    field(:family, :string)
    field(:state, :string)
    field(:progress, :float)
    field(:progress_total, :float)
    field(:progress_unit, :string)
    field(:rating, :integer)
    field(:note, :string)
    field(:public, :boolean, default: false)
    field(:presentation, :map, default: %{})
    field(:started_at, :utc_datetime_usec)
    field(:finished_at, :utc_datetime_usec)

    timestamps()
  end

  def families, do: @families
  def allowed_states(family), do: Map.get(@states, family, [])

  def get(%User{id: user_id}, object_uri) when is_binary(object_uri) do
    case workspace_uri(object_uri) do
      {:ok, object_uri} -> Repo.get_by(WorldObjectState, user_id: user_id, object_uri: object_uri)
      :error -> nil
    end
  end

  def get(%User{}, _object_uri), do: nil

  def list(%User{id: user_id}, params \\ %{}) do
    limit = bounded_limit(params["limit"] || params[:limit])

    WorldObjectState
    |> where(user_id: ^user_id)
    |> maybe_filter_family(params["family"] || params[:family])
    |> Pleroma.WorldObjectState.Search.filter(params["q"] || params[:q])
    |> maybe_filter_state(params["state"] || params[:state])
    |> order_by([entry], desc: entry.updated_at, desc: entry.id)
    |> limit(^limit)
    |> Repo.all()
  end

  def list_page(%User{id: user_id}, params \\ %{}) do
    WorldObjectState
    |> where(user_id: ^user_id)
    |> maybe_filter_family(params["family"] || params[:family])
    |> Pleroma.WorldObjectState.Search.filter(params["q"] || params[:q])
    |> maybe_filter_state(params["state"] || params[:state])
    |> page(params)
  end

  def list_public(%User{id: user_id}, params \\ %{}) do
    limit = bounded_limit(params["limit"] || params[:limit])

    WorldObjectState
    |> where(user_id: ^user_id, public: true)
    |> maybe_filter_family(params["family"] || params[:family])
    |> Pleroma.WorldObjectState.Search.filter(params["q"] || params[:q])
    |> maybe_filter_state(params["state"] || params[:state])
    |> order_by([entry], desc: entry.updated_at, desc: entry.id)
    |> limit(^limit)
    |> Repo.all()
  end

  def list_public_page(%User{id: user_id}, params \\ %{}) do
    WorldObjectState
    |> where(user_id: ^user_id, public: true)
    |> maybe_filter_family(params["family"] || params[:family])
    |> Pleroma.WorldObjectState.Search.filter(params["q"] || params[:q])
    |> maybe_filter_state(params["state"] || params[:state])
    |> page(params)
  end

  def public_counts(%User{id: user_id}) do
    WorldObjectState
    |> where(user_id: ^user_id, public: true)
    |> group_by([entry], entry.family)
    |> select([entry], {entry.family, count(entry.id)})
    |> Repo.all()
    |> Map.new()
  end

  def put(%User{} = user, attrs) when is_map(attrs) do
    attrs = stringify_keys(attrs)

    case workspace_uri(attrs["object_uri"]) do
      {:ok, object_uri} -> put_entry(user, Map.put(attrs, "object_uri", object_uri))
      :error -> {:error, invalid_uri_changeset()}
    end
  end

  defp put_entry(user, attrs) do
    object_uri = attrs["object_uri"]

    Repo.transaction(fn ->
      lock_user_object(user, object_uri)
      previous = get_for_update(user, object_uri)

      with :ok <- validate_expected_updated_at(previous, attrs) do
        family = supplied_or_existing(attrs, "family", previous)
        state = supplied_or_existing(attrs, "state", previous)
        {started_at, finished_at} = workflow_dates(previous, state, DateTime.utc_now())

        changes = %{
          user_id: user.id,
          object_uri: object_uri,
          family: family,
          state: state,
          progress: supplied_or_existing(attrs, "progress", previous),
          progress_total: supplied_or_existing(attrs, "progress_total", previous),
          progress_unit: supplied_or_existing(attrs, "progress_unit", previous),
          rating: supplied_or_existing(attrs, "rating", previous),
          note: supplied_or_existing(attrs, "note", previous),
          public: supplied_or_existing(attrs, "public", previous, false),
          presentation: merged_presentation(previous, attrs),
          started_at: started_at,
          finished_at: finished_at
        }

        case Repo.insert_or_update(changeset(previous || %WorldObjectState{}, changes)) do
          {:ok, entry} -> entry
          {:error, reason} -> Repo.rollback(reason)
        end
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  def remove(user, object_uri, expected_updated_at \\ nil)

  def remove(%User{} = user, object_uri, expected_updated_at) when is_binary(object_uri) do
    case workspace_uri(object_uri) do
      {:ok, object_uri} -> remove_entry(user, object_uri, expected_updated_at)
      :error -> {:error, :invalid_object_uri}
    end
  end

  def remove(%User{}, _object_uri, _expected_updated_at), do: {:error, :invalid_object_uri}

  defp remove_entry(user, object_uri, expected_updated_at) do
    Repo.transaction(fn ->
      lock_user_object(user, object_uri)
      entry = get_for_update(user, object_uri)

      with :ok <- validate_expected_updated_at(entry, expected_updated_at) do
        case entry do
          %WorldObjectState{} ->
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
  end

  def changeset(entry, attrs) do
    entry
    |> cast(attrs, [
      :user_id,
      :object_uri,
      :family,
      :state,
      :progress,
      :progress_total,
      :progress_unit,
      :rating,
      :note,
      :public,
      :presentation,
      :started_at,
      :finished_at
    ])
    |> update_change(:object_uri, &String.trim/1)
    |> validate_required([:user_id, :object_uri, :family, :state, :public, :presentation])
    |> validate_length(:object_uri, max: 2_048)
    |> validate_length(:note, max: 5_000)
    |> validate_change(:note, &validate_text/2)
    |> validate_change(:presentation, &validate_presentation_text/2)
    |> validate_inclusion(:family, @families)
    |> validate_inclusion(:progress_unit, @progress_units)
    |> validate_number(:progress, greater_than_or_equal_to: 0)
    |> validate_number(:progress_total, greater_than: 0)
    |> validate_number(:rating, greater_than_or_equal_to: 1, less_than_or_equal_to: 10)
    |> validate_object_uri()
    |> validate_family_state()
    |> validate_progress()
    |> unique_constraint([:user_id, :object_uri])
  end

  defp get_for_update(%User{id: user_id}, object_uri) when is_binary(object_uri) do
    object_uri = String.trim(object_uri)

    WorldObjectState
    |> where(user_id: ^user_id, object_uri: ^object_uri)
    |> lock("FOR UPDATE")
    |> Repo.one()
  end

  defp get_for_update(%User{}, _object_uri), do: nil

  # Row locks cannot serialize first inserts because no matching row exists yet.
  # Hold a transaction-scoped key across lookup and write for this user's object.
  defp lock_user_object(%User{id: user_id}, object_uri) when is_binary(object_uri) do
    key = "world_object_state:#{user_id}:#{String.trim(object_uri)}"
    Repo.query!("SELECT pg_advisory_xact_lock(hashtextextended($1, 0))", [key])
    :ok
  end

  defp lock_user_object(%User{}, _object_uri), do: :ok

  # PostgreSQL text and JSONB cannot represent NUL, even when JSON decoding
  # accepted it. Guard the URI before using it in a lookup, not only on insert.
  # The lookup byte budget is four times the schema's 2,048-character limit.
  defp workspace_uri(value) when is_binary(value) and byte_size(value) <= 8_192 do
    if valid_text?(value) do
      uri = String.trim(value)
      if uri != "" and String.length(uri) <= 2_048, do: {:ok, uri}, else: :error
    else
      :error
    end
  end

  defp workspace_uri(_value), do: :error

  defp invalid_uri_changeset do
    %WorldObjectState{}
    |> change()
    |> add_error(:object_uri, "must be bounded valid text without NUL bytes")
  end

  defp valid_text?(value),
    do: is_binary(value) and String.valid?(value) and :binary.match(value, <<0>>) == :nomatch

  defp validate_text(field, value) do
    if valid_text?(value), do: [], else: [{field, "must be valid text without NUL bytes"}]
  end

  defp validate_presentation_text(field, values) do
    if Enum.all?(values, fn {_key, value} -> valid_text?(value) end),
      do: [],
      else: [{field, "must contain valid text without NUL bytes"}]
  end

  defp validate_expected_updated_at(previous, attrs) when is_map(attrs) do
    case Map.fetch(attrs, "expected_updated_at") do
      :error -> :ok
      {:ok, expected_updated_at} -> validate_expected_updated_at(previous, expected_updated_at)
    end
  end

  defp validate_expected_updated_at(_previous, nil), do: :ok

  defp validate_expected_updated_at(%WorldObjectState{updated_at: actual}, expected)
       when is_binary(expected) do
    with {:ok, expected} <- NaiveDateTime.from_iso8601(expected),
         :eq <- NaiveDateTime.compare(actual, expected) do
      :ok
    else
      _ -> {:error, :stale_world_object_state}
    end
  end

  defp validate_expected_updated_at(_previous, _expected),
    do: {:error, :stale_world_object_state}

  defp validate_object_uri(changeset) do
    validate_change(changeset, :object_uri, fn :object_uri, value ->
      case URI.parse(value) do
        %URI{scheme: scheme, host: host, userinfo: nil}
        when scheme in ["http", "https"] and is_binary(host) ->
          []

        _other ->
          [object_uri: "must be an absolute HTTP or HTTPS URL without credentials"]
      end
    end)
  end

  defp validate_family_state(changeset) do
    family = get_field(changeset, :family)
    state = get_field(changeset, :state)

    if is_binary(state) and state in allowed_states(family) do
      changeset
    else
      add_error(changeset, :state, "is not supported for this world family")
    end
  end

  defp validate_progress(changeset) do
    progress = get_field(changeset, :progress)
    total = get_field(changeset, :progress_total)
    unit = get_field(changeset, :progress_unit)

    changeset =
      if is_number(progress) and is_nil(unit) do
        add_error(changeset, :progress_unit, "is required when progress is supplied")
      else
        changeset
      end

    cond do
      is_number(progress) and unit == "percent" and progress > 100 ->
        add_error(changeset, :progress, "must be at most 100 percent")

      is_number(progress) and is_number(total) and progress > total ->
        add_error(changeset, :progress, "cannot exceed the total")

      true ->
        changeset
    end
  end

  defp maybe_filter_family(query, family) when family in @families,
    do: where(query, family: ^family)

  defp maybe_filter_family(query, _family), do: query

  defp maybe_filter_state(query, state) when is_binary(state) and byte_size(state) <= 32,
    do: where(query, state: ^state)

  defp maybe_filter_state(query, _state), do: query

  defp bounded_limit(value) when is_integer(value), do: min(max(value, 1), 200)

  defp bounded_limit(value) when is_binary(value) do
    case Integer.parse(value) do
      {parsed, ""} -> bounded_limit(parsed)
      _other -> 100
    end
  end

  defp bounded_limit(_value), do: 100

  defp page(query, params) do
    case apply_cursor(query, params["cursor"] || params[:cursor]) do
      {:ok, query} ->
        limit = bounded_limit(params["limit"] || params[:limit])
        query_limit = limit + 1

        entries =
          query
          |> order_by([entry], desc: entry.updated_at, desc: entry.id)
          |> limit(^query_limit)
          |> Repo.all()

        has_more = length(entries) > limit
        states = Enum.take(entries, limit)
        next_cursor = if has_more, do: encode_cursor(List.last(states)), else: nil

        {:ok, %{states: states, has_more: has_more, next_cursor: next_cursor}}

      {:error, :invalid_cursor} ->
        {:error, :invalid_cursor}
    end
  end

  defp apply_cursor(query, nil), do: {:ok, query}

  defp apply_cursor(query, cursor)
       when is_binary(cursor) and byte_size(cursor) <= @max_cursor_bytes do
    with {:ok, decoded} <- Base.url_decode64(cursor, padding: false),
         [updated_at, raw_id] <- String.split(decoded, "|", parts: 2),
         {:ok, updated_at} <- NaiveDateTime.from_iso8601(updated_at),
         {:ok, id} <- Ecto.Type.cast(WorldObjectState.__schema__(:type, :id), raw_id) do
      {:ok,
       where(
         query,
         [entry],
         entry.updated_at < ^updated_at or
           (entry.updated_at == ^updated_at and entry.id < ^id)
       )}
    else
      _error -> {:error, :invalid_cursor}
    end
  end

  defp apply_cursor(_query, _cursor), do: {:error, :invalid_cursor}

  defp encode_cursor(%WorldObjectState{id: id, updated_at: updated_at}) do
    "#{NaiveDateTime.to_iso8601(updated_at)}|#{id}"
    |> Base.url_encode64(padding: false)
  end

  defp supplied_or_existing(attrs, key, previous, default \\ nil)

  defp supplied_or_existing(attrs, key, %WorldObjectState{} = previous, default) do
    if Map.has_key?(attrs, key),
      do: attrs[key],
      else: Map.get(previous, String.to_existing_atom(key), default)
  end

  defp supplied_or_existing(attrs, key, nil, default), do: Map.get(attrs, key, default)

  defp workflow_dates(nil, state, now) when state in @finished_states, do: {now, now}
  defp workflow_dates(nil, state, now) when state in @started_states, do: {now, nil}
  defp workflow_dates(nil, _state, _now), do: {nil, nil}

  defp workflow_dates(%WorldObjectState{} = previous, state, now)
       when state in @finished_states,
       do: {previous.started_at || now, previous.finished_at || now}

  defp workflow_dates(%WorldObjectState{} = previous, state, now)
       when state in @started_states,
       do: {previous.started_at || now, nil}

  defp workflow_dates(%WorldObjectState{} = previous, _state, _now),
    do: {previous.started_at, nil}

  defp merged_presentation(previous, attrs) do
    old = if previous, do: previous.presentation || %{}, else: %{}

    case Map.fetch(attrs, "presentation") do
      {:ok, presentation} when is_map(presentation) ->
        # These are flat, advisory display fields belonging to this user's
        # workspace. Omitted keys survive; an explicit null removes one cached
        # value. Never use this rule to merge author-controlled AP documents.
        Enum.reduce(sanitize_presentation(presentation), old, fn
          {key, nil}, cache -> Map.delete(cache, key)
          {key, value}, cache -> Map.put(cache, key, value)
        end)

      {:ok, invalid} ->
        # Preserve an invalid container for the changeset to reject rather than
        # silently treating it as an empty update or violating a NOT NULL column.
        invalid

      :error ->
        old
    end
  end

  defp sanitize_presentation(presentation) when is_map(presentation) do
    presentation
    |> stringify_keys()
    |> Map.take(@presentation_keys)
    |> Enum.reject(fn {_key, value} ->
      not is_nil(value) and (not is_binary(value) or byte_size(value) > 2_048)
    end)
    |> Map.new()
  end

  defp stringify_keys(map), do: Map.new(map, fn {key, value} -> {to_string(key), value} end)
end

# end of lib/pleroma/world_object_state.ex
