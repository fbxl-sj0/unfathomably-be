# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: object.ex
# Purpose: Persist ActivityPub objects and coordinate their cache lifecycle.
# Responsibilities: Serialize writers against deletion and prune stale cache rows.
# This file does not grant actor authority or implement HTTP request handling.

defmodule Pleroma.Object do
  use Ecto.Schema

  import Ecto.Query
  import Ecto.Changeset

  alias Pleroma.Activity
  alias Pleroma.CacheLock
  alias Pleroma.CachePrivacyRepair
  alias Pleroma.CacheReplication
  alias Pleroma.Config
  alias Pleroma.Hashtag
  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.ObjectTombstone
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.IndexedId
  alias Pleroma.Web.ActivityPub.JSONSafety
  alias Pleroma.Workers.AttachmentsCleanupWorker

  require Logger

  @type t() :: %__MODULE__{}

  @derive {Jason.Encoder, only: [:data]}

  # Independent application VMs select their runtime provider. Compiling a
  # test mock into this module prevents real connected-node cache qualification.
  defp cache_provider, do: Config.get([:cachex, :provider], Cachex)

  schema "objects" do
    field(:data, :map)
    # Local moderation is not an ActivityPub field. Remote object data cannot
    # claim or clear this override; nil releases it to the author's own state.
    field(:local_sensitive, :boolean)

    many_to_many(:hashtags, Hashtag, join_through: "hashtags_objects", on_replace: :delete)

    timestamps()
  end

  def with_joined_activity(query, activity_type \\ "Create", join_type \\ :inner) do
    object_position = Map.get(query.aliases, :object, 0)

    join(query, join_type, [{object, object_position}], a in Activity,
      on:
        fragment(
          "associated_object_id(?) = (? ->> 'id') AND (?->>'type' = ?) ",
          a.data,
          object.data,
          a.data,
          ^activity_type
        ),
      as: :object_activity
    )
  end

  def create(%{"id" => ap_id} = data) when is_binary(ap_id) do
    if IndexedId.valid?(ap_id) and JSONSafety.storable?(data) do
      with_ap_id_insert_lock(ap_id, fn ->
        case get_by_ap_id(ap_id) do
          %Object{} = object -> {:ok, object}
          _ -> insert_object(data)
        end
      end)
    else
      {:error, Object.change(%Object{}, %{data: data})}
    end
  end

  def create(data), do: with_insert_transaction(fn -> insert_object(data) end)

  defp insert_object(data) do
    changeset =
      %Object{}
      |> Object.change(%{data: data})

    case Repo.insert(changeset) do
      {:ok, object} ->
        {:ok, object}

      {:error, %Ecto.Changeset{} = changeset} = error ->
        maybe_return_existing_object(data["id"], changeset, error)
    end
  rescue
    e in Ecto.ConstraintError ->
      maybe_return_existing_object(data["id"], e, {:error, e})
  end

  defp with_ap_id_insert_lock(ap_id, fun) when is_function(fun, 0) do
    with_insert_transaction(fn ->
      Repo.query!("SELECT pg_advisory_xact_lock(hashtext($1)::bigint)", [ap_id])
      fun.()
    end)
  end

  defp with_insert_transaction(fun) do
    # Tag lookup takes row locks before Ecto inserts the many-to-many links.
    # Even idless objects need that outer transaction. Failed object insertion
    # must also roll back new tags instead of leaving committed orphan metadata.
    Repo.transaction(fn ->
      case fun.() do
        {:ok, object} -> object
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  def change(struct, params \\ %{}) do
    struct
    |> cast(params, [:data])
    |> validate_required([:data])
    |> validate_change(:data, &JSONSafety.validate_field/2)
    |> validate_change(:data, fn field, data -> IndexedId.validate_data(field, data, :object) end)
    |> unique_constraint(:ap_id, name: :objects_unique_apid_index)
    # Expecting `maybe_handle_hashtags_change/1` to run last:
    |> maybe_handle_hashtags_change(struct)
  end

  defp maybe_return_existing_object(ap_id, constraint_error, error) do
    if object_unique_ap_id_error?(constraint_error) do
      case get_by_ap_id(ap_id) do
        %Object{} = object -> {:ok, object}
        _ -> error
      end
    else
      error
    end
  end

  defp object_unique_ap_id_error?(%Ecto.Changeset{} = changeset) do
    Enum.any?(changeset.errors, fn
      {:ap_id, {_message, opts}} ->
        Keyword.get(opts, :constraint_name) == "objects_unique_apid_index" or
          Keyword.get(opts, :constraint) == :unique

      _ ->
        false
    end)
  end

  defp object_unique_ap_id_error?(%Ecto.ConstraintError{constraint: "objects_unique_apid_index"}),
    do: true

  defp object_unique_ap_id_error?(:conflict), do: true

  defp object_unique_ap_id_error?(_), do: false

  # Note: not checking activity type (assuming non-legacy objects are associated with Create act.)
  defp maybe_handle_hashtags_change(changeset, struct) do
    with %Ecto.Changeset{valid?: true} <- changeset,
         data_hashtags_change = get_change(changeset, :data),
         {_, true} <- {:changed, hashtags_changed?(struct, data_hashtags_change)},
         {:ok, hashtag_records} <-
           data_hashtags_change
           |> object_data_hashtags()
           |> Hashtag.get_or_create_by_names() do
      put_assoc(changeset, :hashtags, hashtag_records)
    else
      %{valid?: false} ->
        changeset

      {:changed, false} ->
        changeset

      {:error, _} ->
        validate_change(changeset, :data, fn _, _ ->
          [data: "error referencing hashtags"]
        end)
    end
  end

  defp hashtags_changed?(%Object{} = struct, %{"tag" => _} = data) do
    Enum.sort(embedded_hashtags(struct)) !=
      Enum.sort(object_data_hashtags(data))
  end

  defp hashtags_changed?(_, _), do: false

  def get_by_id(nil), do: nil
  def get_by_id(id), do: Repo.get(Object, id)

  @doc """
  Gets an object by its database ID and refreshes stale remote data when requested.

  Remote refresh failures return the cached object. API reads should remain available
  when the originating server is slow or temporarily unreachable.
  """
  def get_by_id_and_maybe_refetch(id, opts \\ []) do
    case get_by_id(id) do
      %Object{} = object -> maybe_refetch_by_interval(object, opts)
      nil -> nil
    end
  end

  defp maybe_refetch_by_interval(%Object{} = object, opts) when is_list(opts) do
    interval = Keyword.get(opts, :interval, 0)

    if refetch_due?(object, interval) do
      case Fetcher.refetch_object(object) do
        {:ok, %Object{} = refreshed_object} -> refreshed_object
        _ -> object
      end
    else
      object
    end
  end

  defp maybe_refetch_by_interval(%Object{} = object, _opts), do: object

  defp refetch_due?(
         %Object{updated_at: %NaiveDateTime{} = updated_at} = object,
         interval
       )
       when is_integer(interval) and interval >= 0 do
    not local?(object) and
      NaiveDateTime.diff(NaiveDateTime.utc_now(), updated_at, :second) >= interval
  end

  defp refetch_due?(_object, _interval), do: false

  def get_by_ap_id(nil), do: nil

  def get_by_ap_id(ap_id) do
    # The insertion byte budget must not hide older cached identifiers.
    # Only reject values PostgreSQL cannot bind as text.
    if JSONSafety.text?(ap_id) do
      Repo.one(from(object in Object, where: fragment("(?)->>'id' = ?", object.data, ^ap_id)))
    end
  end

  @doc """
  Get a single attachment by it's name and href
  """
  @spec get_attachment_by_name_and_href(String.t(), String.t()) :: Object.t() | nil
  def get_attachment_by_name_and_href(name, href) do
    query =
      from(o in Object,
        where: fragment("(?)->>'name' = ?", o.data, ^name),
        where: fragment("(?)->>'href' = ?", o.data, ^href)
      )

    Repo.one(query)
  end

  defp warn_on_no_object_preloaded(ap_id) do
    "Object.normalize() called without preloaded object (#{inspect(ap_id)}). Consider preloading the object"
    |> Logger.debug()

    Logger.debug("Backtrace: #{inspect(Process.info(:erlang.self(), :current_stacktrace))}")
  end

  def normalize(_, options \\ [fetch: false])

  # If we pass an Activity to Object.normalize(), we can try to use the preloaded object.
  # Use this whenever possible, especially when walking graphs in an O(N) loop!
  def normalize(%Object{} = object, _), do: object
  def normalize(%Activity{object: %Object{} = object}, _), do: object

  # A hack for fake activities
  def normalize(%Activity{data: %{"object" => %{"fake" => true} = data}}, _) do
    %Object{id: "pleroma:fake_object_id", data: data}
  end

  # No preloaded object
  def normalize(%Activity{data: %{"object" => %{"id" => ap_id}}}, options) do
    warn_on_no_object_preloaded(ap_id)
    normalize(ap_id, options)
  end

  # No preloaded object
  def normalize(%Activity{data: %{"object" => ap_id}}, options) do
    warn_on_no_object_preloaded(ap_id)
    normalize(ap_id, options)
  end

  # Old way, try fetching the object through cache.
  def normalize(%{"id" => ap_id}, options), do: normalize(ap_id, options)

  def normalize(ap_id, options) when is_binary(ap_id) do
    cond do
      Keyword.get(options, :fetch) ->
        case Fetcher.fetch_object_from_id(ap_id, options) do
          {:ok, object} -> object
          _ -> nil
        end

      true ->
        get_cached_by_ap_id(ap_id)
    end
  end

  def normalize(_, _), do: nil

  # Owned objects can only be accessed by their owner
  def authorize_access(%Object{data: %{"actor" => actor}}, %User{ap_id: ap_id}) do
    if actor == ap_id do
      :ok
    else
      {:error, :forbidden}
    end
  end

  # Legacy objects can be accessed by anybody
  def authorize_access(%Object{}, %User{}), do: :ok

  @spec get_cached_by_ap_id(String.t()) :: Object.t() | nil
  def get_cached_by_ap_id(ap_id) when is_binary(ap_id) do
    if JSONSafety.text?(ap_id), do: get_cached_storable_object(ap_id)
  end

  def get_cached_by_ap_id(_ap_id), do: nil

  @doc "Resolve cached aliases and batch remaining object identities without publishing snapshots."
  def get_cached_by_ap_ids(ap_ids) when is_list(ap_ids) do
    ids = ap_ids |> Enum.filter(&(is_binary(&1) and JSONSafety.text?(&1))) |> Enum.uniq()

    {cached, missing} =
      if Repo.in_transaction?() do
        {%{}, ids}
      else
        Enum.reduce(ids, {%{}, []}, fn id, {found, absent} ->
          case cache_provider().get(:object_cache, "object:#{id}") do
            {:ok, %Object{} = object} ->
              {Map.put(found, id, object), absent}

            {:ok, nil} ->
              {found, [id | absent]}

            {:ok, _invalid} ->
              log_object_cache_failure(:read, id, :invalid_entry)
              {found, [id | absent]}

            {:error, reason} ->
              log_object_cache_failure(:read, id, reason)
              {found, [id | absent]}
          end
        end)
      end

    case missing do
      [] ->
        cached

      ids ->
        # This read-only projection must not warm shared cache from an active
        # transaction or race a concurrent deletion's cache invalidation.
        database =
          from(object in Object, where: fragment("(?)->>'id'", object.data) in ^ids)
          |> Repo.all()
          |> Map.new(&{&1.data["id"], &1})

        Map.merge(database, cached)
    end
  end

  def get_cached_by_ap_ids(_ap_ids), do: %{}

  defp get_cached_storable_object(ap_id) do
    if Repo.in_transaction?() do
      # Uncommitted rows and warmed snapshots belong only to this transaction.
      get_by_ap_id(ap_id)
    else
      key = "object:#{ap_id}"

      case cache_provider().get(:object_cache, key) do
        {:ok, %Object{} = object} ->
          object

        {:ok, nil} ->
          CacheLock.with_key({:object_cache, ap_id}, fn ->
            get_or_load_locked_object(ap_id, key)
          end)

        {:ok, _invalid_entry} ->
          log_object_cache_failure(:read, ap_id, :invalid_entry)

          CacheLock.with_key({:object_cache, ap_id}, fn ->
            cache_provider().del(:object_cache, key)
            load_object_cache(ap_id, key)
          end)

        {:error, reason} ->
          log_object_cache_failure(:read, ap_id, reason)
          get_by_ap_id(ap_id)
      end
    end
  end

  defp get_or_load_locked_object(ap_id, key) do
    case cache_provider().get(:object_cache, key) do
      {:ok, %Object{} = object} ->
        object

      {:ok, nil} ->
        load_object_cache(ap_id, key)

      {:ok, _invalid_entry} ->
        log_object_cache_failure(:read, ap_id, :invalid_entry)
        cache_provider().del(:object_cache, key)
        load_object_cache(ap_id, key)

      {:error, reason} ->
        log_object_cache_failure(:read, ap_id, reason)
        get_by_ap_id(ap_id)
    end
  end

  defp load_object_cache(ap_id, key) do
    case get_by_ap_id(ap_id) do
      %Object{} = object ->
        case cache_provider().put(:object_cache, key, object) do
          {:ok, true} -> :ok
          {:error, reason} -> log_object_cache_failure(:write, ap_id, reason)
        end

        object

      nil ->
        nil
    end
  end

  defp log_object_cache_failure(action, ap_id, reason) do
    Logger.warning(
      "Object cache #{action} failed for " <>
        inspect(ap_id, printable_limit: 200) <>
        ": " <> inspect(reason, limit: 5, printable_limit: 200) <> "; using database result"
    )
  end

  def make_tombstone(object, deleted \\ DateTime.utc_now())

  # A retry must keep the first deletion's type, timestamp and access rule.
  def make_tombstone(%Object{data: %{"type" => "Tombstone"} = data}, _deleted), do: data

  def make_tombstone(%Object{data: %{"id" => id, "type" => type} = data}, deleted) do
    tombstone = %ObjectTombstone{
      id: id,
      formerType: type,
      deleted: deleted
    }

    # Keep only the access metadata needed to authorize future fetches. The
    # object view omits these fields from the wire Tombstone; deleted content,
    # attachments and blind recipients must not survive this replacement.
    data
    |> Map.take(["actor", "to", "cc", "directMessage", "listMessage"])
    |> Map.merge(%{
      "id" => tombstone.id,
      "formerType" => tombstone.formerType,
      "deleted" => tombstone.deleted,
      "type" => tombstone.type
    })
  end

  def swap_object_with_tombstone(object) do
    Repo.transaction(fn ->
      current = Repo.one(from(row in Object, where: row.id == ^object.id, lock: "FOR UPDATE"))

      case current do
        nil ->
          Repo.rollback(:object_not_found)

        %Object{data: %{"type" => "Tombstone"}} ->
          current

        %Object{} ->
          with {:ok, tombstone} <-
                 current
                 |> Object.change(%{data: make_tombstone(current)})
                 |> Repo.update(),
               {:ok, _job} <-
                 CachePrivacyRepair.enqueue_public_transition(current.data, tombstone.data) do
            Hashtag.unlink(tombstone)
            tombstone
          else
            {:error, reason} -> Repo.rollback(reason)
          end
      end
    end)
  end

  def delete(%Object{data: %{"id" => id}} = object) do
    with {:ok, tombstone} <- swap_object_with_tombstone(object),
         deleted_activity = Activity.delete_all_by_object_ap_id(id),
         {:ok, _} <- invalid_object_cache(object) do
      cleanup_attachments(
        Config.get([:instance, :cleanup_attachments]),
        %{"object" => object}
      )

      {:ok, tombstone, deleted_activity}
    end
  end

  @spec cleanup_attachments(boolean(), %{required(:object) => map()}) ::
          {:ok, Oban.Job.t() | nil}
  def cleanup_attachments(true, %{"object" => %{data: data}}) when is_map(data) do
    enqueue_attachment_cleanup(data)
  end

  def cleanup_attachments(true, %{"object" => %{"data" => data}}) when is_map(data) do
    enqueue_attachment_cleanup(data)
  end

  def cleanup_attachments(_, _), do: {:ok, nil}

  defp enqueue_attachment_cleanup(%{"attachment" => [_ | _]} = data) do
    # The worker needs ownership and attachment URLs, not a retained copy of a
    # deleted body or every previous revision inside an Oban job.
    object = %{"data" => Map.take(data, ["id", "actor", "attachment"])}
    AttachmentsCleanupWorker.enqueue("cleanup_attachments", %{"object" => object})
  end

  defp enqueue_attachment_cleanup(_data), do: {:ok, nil}

  def prune(%Object{data: %{"id" => _id}} = object) do
    with {:ok, object} <- Repo.delete(object),
         {:ok, _} <- invalid_object_cache(object) do
      {:ok, object}
    end
  end

  def invalid_object_cache(%Object{data: %{"id" => id}}) do
    Repo.after_commit_cache({:object_cache, id}, fn ->
      # Never hold a local refill lock while waiting for another node's lock.
      with {:ok, _} <- invalidate_cache_locally(id),
           :ok <- CacheReplication.evict_object(id) do
        {:ok, true}
      end
    end)
  end

  @doc false
  def invalidate_cache_locally(id) when is_binary(id) do
    CacheLock.with_key({:object_cache, id}, fn -> invalidate_object_cache_now(id) end)
  end

  defp invalidate_object_cache_now(id) do
    with {:ok, _deleted?} <- cache_provider().del(:object_cache, "object:#{id}") do
      cache_provider().del(:web_resp_cache, URI.parse(id).path)
    end
  end

  def set_cache(%Object{data: %{"id" => ap_id}} = object) do
    # A delayed writer must not publish its earlier RETURNING snapshot over a
    # newer commit. Reload the authoritative row inside the same local lock as
    # cold cache fills, and never publish until the outer SQL transaction ends.
    Repo.after_commit_cache({:object_cache, ap_id}, fn ->
      result =
        CacheLock.with_key({:object_cache, ap_id}, fn ->
          with {:ok, _} <- invalidate_object_cache_now(ap_id) do
            load_object_cache(ap_id, "object:#{ap_id}")
          end
        end)

      case result do
        {:error, _} = error -> error
        _ -> CacheReplication.evict_object(ap_id)
      end
    end)

    {:ok, object}
  end

  @doc "Serializes an already-authorized writer against object deletion and pruning."
  @spec with_locked_object(t(), (t() -> {:ok, term()} | {:error, term()})) ::
          {:ok, term()} | {:error, term()}
  def with_locked_object(%Object{id: id}, operation) when is_function(operation, 1) do
    # PostgreSQL row locks apply to every backend sharing the database. Keep
    # cache effects deferred until the outer commit: publishing inside the row
    # lock would leak changes if a containing transaction later rolled back.
    # Post-commit reloads and the local refill lock prevent stale publication.
    # This does not replace the caller's actor-authority validation.
    Repo.transaction(fn ->
      current = Repo.one(from(object in Object, where: object.id == ^id, lock: "FOR UPDATE"))

      case current do
        %Object{data: %{"type" => "Tombstone"}} ->
          Repo.rollback(:object_deleted)

        %Object{} ->
          case operation.(current) do
            {:ok, result} -> result
            {:error, reason} -> Repo.rollback(reason)
          end

        nil ->
          Repo.rollback(:object_not_found)
      end
    end)
  end

  def update_and_set_cache(%Ecto.Changeset{valid?: true, data: %Object{id: id}} = changeset)
      when not is_nil(id) do
    result =
      with_locked_object(changeset.data, fn current ->
        # Ecto's many-to-many diff depends on the loaded associations, not just
        # the row fields. Rebuild it against the locked row so a stale changeset
        # neither raises on an unloaded association nor leaves another writer's
        # replaced hashtag joins behind.
        current = Repo.preload(current, :hashtags)

        %{changeset | data: current, changes: Map.delete(changeset.changes, :hashtags)}
        |> maybe_handle_hashtags_change(current)
        |> persist_and_set_cache()
      end)

    case result do
      {:error, :object_deleted} ->
        {:error, add_error(changeset, :data, "object has been deleted")}

      {:error, :object_not_found} ->
        {:error, add_error(changeset, :data, "object no longer exists")}

      other ->
        other
    end
  end

  def update_and_set_cache(changeset), do: persist_and_set_cache(changeset)

  @doc "Applies or releases a local content-warning override on this exact object."
  def set_sensitive_override(%Object{} = object, sensitive) when is_boolean(sensitive) do
    with_locked_object(object, fn current ->
      current = Repo.preload(current, :hashtags)

      changeset =
        current
        |> Object.change(%{data: Map.put(current.data, "sensitive", sensitive)})
        |> put_change(:local_sensitive, if(sensitive, do: true, else: nil))

      with {:ok, updated} <- persist_and_set_cache(changeset),
           {:ok, _} <-
             Repo.after_commit_cache({:object_html, updated.id}, fn ->
               Activity.HTML.invalidate_cache_for(updated.id)
             end) do
        {:ok, updated}
      end
    end)
  end

  @doc "Keeps an active local warning while accepting the author's other edits."
  def apply_sensitive_override(%Object{local_sensitive: true}, data) when is_map(data),
    do: Map.put(data, "sensitive", true)

  def apply_sensitive_override(%Object{}, data), do: data

  defp preserve_sensitive_override(changeset) do
    case {get_field(changeset, :local_sensitive), get_field(changeset, :data)} do
      {true, %{} = data} -> put_change(changeset, :data, Map.put(data, "sensitive", true))
      _ -> changeset
    end
  end

  defp persist_and_set_cache(changeset) do
    # update_and_set_cache replaces stale row snapshots under the lock first.
    # Recheck the effective override here so a prepared author/refetch changeset
    # cannot overwrite a warning applied by the other HA backend meanwhile.
    changeset = preserve_sensitive_override(changeset)

    with {:ok, object} <- Repo.update(changeset, returning: true, stale_error_field: :data) do
      original_id = changeset.data.data["id"]

      if is_binary(original_id) and original_id != object.data["id"] do
        invalid_object_cache(changeset.data)
      end

      set_cache(object)
    end
  end

  def increase_replies_count(ap_id) do
    Object
    |> where([o], fragment("?->>'id' = ?::text", o.data, ^to_string(ap_id)))
    |> select([o], o)
    |> update([o],
      set: [
        data:
          fragment(
            """
            safe_jsonb_set(?, '{repliesCount}',
              (coalesce((?->>'repliesCount')::int, 0) + 1)::varchar::jsonb, true)
            """,
            o.data,
            o.data
          )
      ]
    )
    |> Repo.update_all([])
    |> case do
      {1, [object]} -> set_cache(object)
      _ -> {:error, "Not found"}
    end
  end

  def decrease_replies_count(ap_id) do
    Object
    |> where([o], fragment("?->>'id' = ?::text", o.data, ^to_string(ap_id)))
    |> select([o], o)
    |> update([o],
      set: [
        data:
          fragment(
            """
            safe_jsonb_set(?, '{repliesCount}',
              (greatest(0, coalesce((?->>'repliesCount')::int, 0) - 1))::varchar::jsonb, true)
            """,
            o.data,
            o.data
          )
      ]
    )
    |> Repo.update_all([])
    |> case do
      {1, [object]} -> set_cache(object)
      _ -> {:error, "Not found"}
    end
  end

  def increase_quotes_count(ap_id) do
    Object
    |> where([o], fragment("?->>'id' = ?::text", o.data, ^to_string(ap_id)))
    # Return the actual mutated row, as for replies, before refreshing its cache.
    |> select([o], o)
    |> update([o],
      set: [
        data:
          fragment(
            """
            safe_jsonb_set(?, '{quotesCount}',
              (coalesce((?->>'quotesCount')::int, 0) + 1)::varchar::jsonb, true)
            """,
            o.data,
            o.data
          )
      ]
    )
    |> Repo.update_all([])
    |> case do
      {1, [object]} -> set_cache(object)
      _ -> {:error, "Not found"}
    end
  end

  def decrease_quotes_count(ap_id) do
    Object
    |> where([o], fragment("?->>'id' = ?::text", o.data, ^to_string(ap_id)))
    |> select([o], o)
    |> update([o],
      set: [
        data:
          fragment(
            """
            safe_jsonb_set(?, '{quotesCount}',
              (greatest(0, coalesce((?->>'quotesCount')::int, 0) - 1))::varchar::jsonb, true)
            """,
            o.data,
            o.data
          )
      ]
    )
    |> Repo.update_all([])
    |> case do
      {1, [object]} -> set_cache(object)
      _ -> {:error, "Not found"}
    end
  end

  defp poll_is_multiple?(%Object{data: %{"anyOf" => [_ | _]}}), do: true

  defp poll_is_multiple?(_), do: false

  def increase_vote_count(ap_id, name, actor) do
    with %Object{} = object <- Object.normalize(ap_id, fetch: false),
         "Question" <- object.data["type"] do
      key = if poll_is_multiple?(object), do: "anyOf", else: "oneOf"
      poll_options = object.data[key]

      # An Answer for an option the poll never offered must not count as a voter.
      if is_list(poll_options) and
           Enum.any?(poll_options, fn
             %{"name" => option_name} -> option_name == name
             _option -> false
           end) do
        options =
          Enum.map(poll_options, fn
            %{"name" => ^name} = option ->
              Kernel.update_in(option["replies"]["totalItems"], &(&1 + 1))

            option ->
              option
          end)

        existing_voters = object.data["voters"] || []
        voters = [actor | existing_voters] |> Enum.uniq()
        new_voter? = actor not in existing_voters
        existing_voters_count = object.data["votersCount"]

        voters_count =
          cond do
            is_integer(existing_voters_count) and new_voter? ->
              existing_voters_count + 1

            is_integer(existing_voters_count) ->
              existing_voters_count

            true ->
              length(voters)
          end

        data =
          object.data
          |> Map.put(key, options)
          |> Map.put("voters", voters)
          |> Map.put("votersCount", voters_count)

        object
        |> Object.change(%{data: data})
        |> update_and_set_cache()
      else
        :noop
      end
    else
      _ -> :noop
    end
  end

  @doc "Updates data field of an object"
  def update_data(%Object{data: data} = object, attrs \\ %{}) do
    object
    |> Object.change(%{data: Map.merge(data || %{}, attrs)})
    |> update_and_set_cache()
  end

  def local?(%Object{data: %{"id" => id}}) do
    String.starts_with?(id, Pleroma.Web.Endpoint.url() <> "/")
  end

  def replies(object, opts \\ []) do
    object = Object.normalize(object, fetch: false)

    query =
      Object
      |> where(
        [o],
        fragment("(?)->>'inReplyTo' = ?", o.data, ^object.data["id"])
      )
      |> order_by([o], asc: o.id)

    if opts[:self_only] do
      actor = object.data["actor"]
      where(query, [o], fragment("(?)->>'actor' = ?", o.data, ^actor))
    else
      query
    end
  end

  def self_replies(object, opts \\ []),
    do: replies(object, Keyword.put(opts, :self_only, true))

  def tags(%Object{data: %{"tag" => tags}}) when is_list(tags), do: tags

  def tags(_), do: []

  def hashtags(%Object{} = object) do
    # Note: always using embedded hashtags regardless whether they are migrated to hashtags table
    #   (embedded hashtags stay in sync anyways, and we avoid extra joins and preload hassle)
    embedded_hashtags(object)
  end

  def embedded_hashtags(%Object{data: data}) do
    object_data_hashtags(data)
  end

  def embedded_hashtags(_), do: []

  def object_data_hashtags(%{"tag" => tags}) when is_list(tags) do
    tags
    |> Enum.filter(fn
      # Tags are optional remote metadata. A malformed name must not reach
      # String.downcase/1 and reject the otherwise usable object.
      %{"type" => "Hashtag", "name" => name} when is_binary(name) -> true
      plain_text when is_binary(plain_text) -> true
      _ -> false
    end)
    |> Enum.map(fn
      %{"name" => "#" <> hashtag} -> String.downcase(hashtag)
      %{"name" => hashtag} -> String.downcase(hashtag)
      hashtag when is_binary(hashtag) -> String.downcase(hashtag)
    end)
    |> Enum.uniq()
    # Note: "" elements (plain text) might occur in `data.tag` for incoming objects
    |> Enum.filter(&(&1 not in [nil, ""]))
  end

  def object_data_hashtags(_), do: []

  def get_emoji_reactions(object) do
    reactions = object.data["reactions"]

    if is_list(reactions) or is_map(reactions) do
      reactions
      |> Enum.map(fn
        [_emoji, users, _maybe_url] = item when is_list(users) ->
          item

        [emoji, users] when is_list(users) ->
          [emoji, users, nil]

        # This case is here to process the Map situation, which will happen
        # only with the legacy two-value format.
        {emoji, users} when is_list(users) ->
          [emoji, users, nil]

        _ ->
          nil
      end)
      |> Enum.reject(&is_nil/1)
    else
      []
    end
  end
end

# end of object.ex
