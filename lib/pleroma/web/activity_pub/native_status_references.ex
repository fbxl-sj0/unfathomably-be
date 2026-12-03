# Unfathomably native discovery status references
# -----------------------------------------------
# File: native_status_references.ex
# Purpose: Associate public catalogue items with usable local social posts.
# Responsibilities: Enforce known visibility and blocks, resolve cached authors,
# and replace untrusted local-status references with database-backed identities.
# This file does not fetch remote actors, authorize unknown private documents,
# or discard standalone catalogue records for lacking a social account.

defmodule Pleroma.Web.ActivityPub.NativeStatusReferences do
  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Visibility

  @candidate_keys [
    :activitypub_url,
    :canonical_url,
    :canonical_object_url,
    :object_url,
    :ap_id,
    :status_url,
    :activity_url,
    :url,
    :source_url,
    :id
  ]
  @nested_keys [
    :book,
    :edition,
    :work,
    :object,
    :resource,
    :audio,
    :video,
    :track,
    :event,
    :project,
    :issue,
    :repository,
    :model,
    :route
  ]
  @reference_keys [:status_id, :current_status_id, :revision_status_id]
  # Match the discovery URL/status bounds; inspect at most eight nested
  # resource references for local association, not an unbounded object graph.
  @max_url_bytes 2048
  @max_status_bytes 128
  @max_nested_references 8

  @doc "Attach verified status identities without letting native fallback bypass known restrictions."
  @spec attach(term(), User.t() | nil) :: term()
  def attach(result, reading_user \\ nil)

  def attach(%{items: items} = result, reading_user) when is_list(items) do
    Map.put(result, :items, attach_items(items, reading_user))
  end

  def attach(%{"items" => items} = result, reading_user) when is_list(items) do
    Map.put(result, "items", attach_items(items, reading_user))
  end

  def attach(result, _reading_user), do: result

  defp attach_items(items, reading_user) do
    items = items |> Enum.filter(&is_map/1) |> Enum.map(&clean_item/1)
    object_ids = items |> Enum.flat_map(&candidates/1) |> Enum.uniq()

    activity_ids =
      items |> Enum.map(&value(&1, :id)) |> Enum.filter(&activity_id?/1) |> Enum.uniq()

    activities = cached_activities(object_ids, activity_ids)
    authors = cached_authors(activities)
    context = reference_context(activities, authors, reading_user)
    deleted_objects = deleted_object_ids(object_ids)

    items
    |> Enum.reject(&hidden_item?(&1, context, deleted_objects))
    |> Enum.map(&associate(&1, context))
  end

  defp cached_activities(object_ids, activity_ids) do
    object_activities =
      if object_ids == [] do
        []
      else
        object_ids |> Activity.create_by_object_ap_id_with_object() |> Repo.all()
      end

    id_activities =
      if activity_ids == [], do: [], else: Activity.all_by_ids_with_object(activity_ids)

    (object_activities ++ id_activities)
    |> Enum.filter(&create_activity?/1)
    |> Enum.uniq_by(& &1.id)
    |> Enum.sort_by(&sort_key/1, :asc)
  end

  defp create_activity?(%Activity{data: %{"type" => "Create"}}), do: true
  defp create_activity?(_activity), do: false

  defp cached_authors(activities) do
    ids = activities |> Enum.flat_map(&actor_ids/1) |> Enum.uniq()

    if ids == [] do
      %{}
    else
      User |> where([user], user.ap_id in ^ids) |> Repo.all() |> Map.new(&{&1.ap_id, &1})
    end
  end

  # Actor rows are read in one batch, rather than triggering remote hydration
  # or one database lookup per result. Group-carried Create envelopes may have
  # different envelope and object authors, so both must be usable and visible.
  defp actor_ids(%Activity{actor: actor, object: object}) do
    [actor, object_actor(object)]
    |> Enum.filter(&(is_binary(&1) and &1 != ""))
    |> Enum.uniq()
  end

  defp object_actor(%Object{data: %{"actor" => actor}}), do: actor
  defp object_actor(_object), do: nil

  defp reference_context(activities, authors, reading_user) do
    initial = %{
      objects: %{},
      activities: %{},
      hidden_objects: MapSet.new(),
      hidden_activities: MapSet.new(),
      visible_objects: MapSet.new()
    }

    context =
      Enum.reduce(activities, initial, fn activity, context ->
        if hidden_activity?(activity, authors, reading_user) do
          hide_reference(context, activity)
        else
          visible_reference(context, activity, authors)
        end
      end)

    Map.update!(context, :hidden_objects, &MapSet.difference(&1, context.visible_objects))
  end

  defp hidden_activity?(activity, authors, reading_user) do
    not Visibility.visible_for_user?(activity, reading_user) or
      Enum.any?(actor_ids(activity), &hidden_author?(&1, authors, reading_user))
  end

  defp hidden_author?(actor, authors, reading_user) do
    case Map.get(authors, actor) do
      %User{} = author ->
        User.visible_for(author, reading_user) != :visible or User.blocks?(reading_user, author)

      nil ->
        User.blocks_domain?(reading_user, actor)
    end
  end

  defp hide_reference(context, activity) do
    context
    |> Map.update!(:hidden_objects, &MapSet.put(&1, object_id(activity)))
    |> Map.update!(:hidden_activities, &MapSet.put(&1, to_string(activity.id)))
  end

  defp visible_reference(context, activity, authors) do
    context = Map.update!(context, :visible_objects, &MapSet.put(&1, object_id(activity)))

    if renderable?(activity, authors) do
      record = status_record(activity)

      context
      |> Map.update!(:objects, &Map.put_new(&1, record.canonical_object_url, record))
      |> Map.update!(:activities, &Map.put(&1, record.status_id, record))
    else
      context
    end
  end

  defp renderable?(
         %Activity{actor: actor, object: %Object{data: %{"type" => type}}} = activity,
         authors
       )
       when is_binary(actor) and actor != "" and is_binary(type) and type != "Tombstone" do
    is_binary(object_id(activity)) and Enum.all?(actor_ids(activity), &Map.has_key?(authors, &1))
  end

  defp renderable?(_activity, _authors), do: false

  defp deleted_object_ids([]), do: MapSet.new()

  defp deleted_object_ids(object_ids) do
    Object
    |> where([object], fragment("?->>'id'", object.data) in ^object_ids)
    |> where([object], fragment("?->>'type'", object.data) == "Tombstone")
    |> select([object], fragment("?->>'id'", object.data))
    |> Repo.all()
    |> MapSet.new()
  end

  defp hidden_item?(item, context, deleted_objects) do
    Enum.any?(candidates(item), fn candidate ->
      MapSet.member?(context.hidden_objects, candidate) or
        MapSet.member?(deleted_objects, candidate)
    end) or MapSet.member?(context.hidden_activities, value(item, :id))
  end

  defp associate(item, context) do
    revision = Map.get(context.activities, value(item, :id))

    current =
      Enum.find_value(candidates(item), &Map.get(context.objects, &1)) ||
        (revision && Map.get(context.objects, revision.canonical_object_url))

    item |> clear_references() |> put_reference(current, revision)
  end

  # JSON providers use string keys; internal discovery uses atoms. Remove both
  # before adding an authoritative ID so encoding cannot emit duplicate keys
  # whose client-visible value depends on map iteration order.
  defp clear_references(item) do
    Enum.reduce(@reference_keys, item, fn key, item ->
      item |> Map.delete(key) |> Map.delete(Atom.to_string(key))
    end)
  end

  defp put_reference(item, nil, nil), do: item

  defp put_reference(item, current, revision) do
    current = current || revision
    revision = revision || current

    item
    |> Map.put(:status_id, current.status_id)
    |> Map.put(:current_status_id, current.status_id)
    |> Map.put(:revision_status_id, revision.status_id)
    |> put_optional(:canonical_object_url, current.canonical_object_url)
    |> put_optional(:revision_activity_url, revision.revision_activity_url)
  end

  defp put_optional(item, _key, nil), do: item

  defp put_optional(item, key, value) do
    item |> Map.delete(Atom.to_string(key)) |> Map.put(key, value)
  end

  defp candidates(item) do
    nested =
      @nested_keys
      |> Enum.flat_map(&(item |> value(&1) |> nested_values()))
      |> Enum.flat_map(&candidate_values/1)

    (candidate_values(item) ++ nested) |> Enum.filter(&object_id?/1) |> Enum.uniq()
  end

  defp candidate_values(item), do: Enum.map(@candidate_keys, &value(item, &1))
  defp nested_values(%{} = value), do: [value]

  defp nested_values(values) when is_list(values),
    do: values |> Enum.filter(&is_map/1) |> Enum.take(@max_nested_references)

  defp nested_values(_values), do: []

  defp clean_item(item) do
    Enum.reduce(@nested_keys, clean_candidate_fields(item), fn key, item ->
      case value(item, key) do
        %{} = nested ->
          replace_nested(item, key, clean_candidate_fields(nested))

        nested when is_list(nested) ->
          replace_nested(item, key, Enum.map(nested, &clean_nested/1))

        _ ->
          item
      end
    end)
  end

  defp clean_nested(%{} = item), do: clean_candidate_fields(item)
  defp clean_nested(item), do: item

  defp replace_nested(item, key, nested) do
    item |> Map.delete(Atom.to_string(key)) |> Map.put(key, nested)
  end

  # This is not a general catalogue sanitizer. Only unusable identifier fields
  # are removed, including inside the explicit one-level resource contexts.
  # A rejected lookup must not leave invalid UTF-8 for the JSON encoder.
  defp clean_candidate_fields(item) do
    Enum.reduce(@candidate_keys, item, fn key, item ->
      clean_candidate_field(item, key, value(item, key))
    end)
  end

  defp clean_candidate_field(item, key, text) when is_binary(text) do
    if String.valid?(text) and not String.contains?(text, "\0"),
      do: item,
      else: item |> Map.delete(key) |> Map.delete(Atom.to_string(key))
  end

  defp clean_candidate_field(item, _key, _value), do: item

  # These identifiers only reach indexed local queries, never HTTP. Bound and
  # validate them before binding PostgreSQL text values, which cannot contain
  # NUL or invalid UTF-8, and do not normalize credential-bearing URLs into IDs.
  defp object_id?(value) when is_binary(value) and byte_size(value) <= @max_url_bytes do
    valid_id_text?(value) and http_object_id?(URI.parse(value))
  end

  defp object_id?(_value), do: false

  defp http_object_id?(%URI{scheme: scheme, host: host, userinfo: nil})
       when scheme in ["http", "https"] and is_binary(host),
       do: host != ""

  defp http_object_id?(_uri), do: false

  defp valid_id_text?(value) do
    String.valid?(value) and not Regex.match?(~r/[\x00-\x20\x7F]/, value)
  end

  defp activity_id?(value) when is_binary(value) and byte_size(value) <= @max_status_bytes do
    String.valid?(value) and Regex.match?(~r/\A[A-Za-z0-9]+\z/, value)
  end

  defp activity_id?(_value), do: false

  defp object_id(%Activity{data: %{"object" => id}}) when is_binary(id), do: id

  defp object_id(%Activity{data: %{"object" => %{"id" => id}}}) when is_binary(id), do: id

  defp object_id(_activity), do: nil

  defp status_record(activity) do
    %{
      canonical_object_url: object_id(activity),
      revision_activity_url: value(activity.data, :id),
      status_id: to_string(activity.id)
    }
  end

  defp sort_key(activity) do
    data = if activity.object, do: activity.object.data, else: %{}

    {
      value(data, :updated) || value(data, :published) || "",
      value(activity.data, :published) || "",
      to_string(activity.id)
    }
  end

  defp value(item, key) when is_map(item),
    do: Map.get(item, key) || Map.get(item, Atom.to_string(key))

  defp value(_item, _key), do: nil
end

# end of native_status_references.ex
