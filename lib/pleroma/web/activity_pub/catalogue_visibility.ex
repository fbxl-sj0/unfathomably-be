# Project: Unfathomably catalogue discovery
# File: catalogue_visibility.ex
# Purpose: Load bounded catalogue references and current viewer policy together.
# Responsibilities: SQL batches, typed public references and creator/source blocks.
# Remote fetching, ranking caches and catalogue writes belong to other modules.

defmodule Pleroma.Web.ActivityPub.CatalogueVisibility do
  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship

  @public "https://www.w3.org/ns/activitystreams#Public"
  @audience_fields ~w[to cc bto bcc audience]
  # Four ordinary discovery pages bound work when many records are excluded.
  @max_records 64
  @reference_limit 8

  def prepare(%User{} = viewer, objects)
      when is_list(objects) and length(objects) <= @max_records do
    reference_ids =
      objects
      |> Enum.flat_map(fn %Object{data: data} ->
        Enum.take(List.wrap(data["authors"]), @reference_limit) ++ [data["work"]]
      end)
      |> Enum.filter(&valid_id?/1)
      |> Enum.uniq()

    references =
      case reference_ids do
        [] -> []
        ids -> Repo.all(from(object in Object, where: fragment("?->>'id'", object.data) in ^ids))
      end

    records = objects ++ references
    ids = records |> Enum.map(& &1.data["id"]) |> Enum.filter(&valid_id?/1) |> Enum.uniq()
    creators = creators(ids)

    actor_ids =
      records |> Enum.flat_map(&actor_ids(&1, creators)) |> Enum.uniq()

    editor_ids =
      records
      |> Enum.map(fn %Object{data: data} -> data["lastEditedBy"] end)
      |> Enum.filter(&valid_id?/1)
      |> Enum.uniq()

    target_actor_ids = Enum.uniq(actor_ids ++ editor_ids)

    targets =
      case target_actor_ids do
        [] ->
          []

        ids ->
          Repo.all(
            from(user in User,
              where: user.ap_id in ^ids,
              select: struct(user, [:id, :ap_id, :nickname, :name, :is_active])
            )
          )
      end

    target_ids = Enum.map(targets, & &1.id)

    %{
      viewer: viewer,
      records: Map.new(records, &{&1.data["id"], &1}),
      creators: creators,
      targets: Map.new(targets, &{&1.ap_id, &1}),
      blocked: blocked(viewer, target_ids),
      following: following(viewer, target_ids)
    }
  end

  def prepare(_, _), do: raise(ArgumentError, "catalogue visibility requires at most 64 records")

  def visible?(%Object{data: data} = object, context) do
    targets =
      object
      |> actor_ids(context.creators)
      |> Enum.map(&Map.get(context.targets, &1, %User{ap_id: &1}))

    followed_creator = Enum.any?(targets, &MapSet.member?(context.following, &1.id))

    public_record?(data) and valid_id?(data["id"]) and
      not Enum.any?(targets, &blocked_target?(&1, context)) and
      (followed_creator or
         not User.blocks_domain?(context.viewer, %User{ap_id: data["id"]}))
  end

  def reference(id, type, context) when is_binary(id) do
    case Map.get(context.records, id) do
      %Object{data: %{"type" => ^type} = data} = object ->
        if visible?(object, context) do
          [%{id: id, title: text(data["title"]) || text(data["name"]) || "Untitled"}]
        else
          []
        end

      _ ->
        []
    end
  end

  def reference(_, _, _), do: []

  def actor_reference(id, context) when is_binary(id) do
    case Map.get(context.targets, id) do
      %User{is_active: true} = actor ->
        if blocked_target?(actor, context) do
          nil
        else
          %{id: actor.ap_id, title: actor_title(actor)}
        end

      _ ->
        nil
    end
  end

  def actor_reference(_, _), do: nil

  # SQL reads are deliberate: a shared object/profile cache may still contain
  # metadata from before a privacy, handle, block or follow change. This path
  # neither trusts that snapshot nor invalidates unrelated users' caches.
  defp blocked(_viewer, []), do: MapSet.new()

  defp blocked(viewer, target_ids) do
    now = DateTime.utc_now()

    UserRelationship
    |> where(
      [relationship],
      relationship.source_id == ^viewer.id and relationship.target_id in ^target_ids and
        relationship.relationship_type == :block and
        (is_nil(relationship.expires_at) or relationship.expires_at > ^now)
    )
    |> select([relationship], relationship.target_id)
    |> Repo.all()
    |> MapSet.new()
  end

  defp following(_viewer, []), do: MapSet.new()

  defp following(viewer, target_ids) do
    FollowingRelationship
    |> where(
      [relationship],
      relationship.follower_id == ^viewer.id and relationship.following_id in ^target_ids and
        relationship.state == :follow_accept
    )
    |> select([relationship], relationship.following_id)
    |> Repo.all()
    |> MapSet.new()
  end

  defp blocked_target?(target, context) do
    MapSet.member?(context.blocked, target.id) or
      (User.blocks_domain?(context.viewer, target) and
         not MapSet.member?(context.following, target.id))
  end

  defp actor_title(%User{name: name, nickname: nickname}) do
    short_title(name) || short_title(nickname) || "Contributor"
  end

  defp short_title(value) when is_binary(value) and byte_size(value) <= 4_096 do
    if String.valid?(value) do
      case String.trim(value) do
        "" -> nil
        title -> String.slice(title, 0, 200)
      end
    end
  end

  defp short_title(_), do: nil

  defp creators([]), do: %{}

  defp creators(ids) do
    # Legacy URI and embedded Create envelopes share this indexed identity.
    # DISTINCT ON chooses the newest envelope without returning unbounded
    # duplicate rows or performing one owner query for every catalogue item.
    Activity
    |> where(
      [activity],
      fragment("?->>'type'", activity.data) == "Create" and
        fragment("associated_object_id(?)", activity.data) in ^ids
    )
    |> distinct([activity], fragment("associated_object_id(?)", activity.data))
    |> order_by([activity],
      asc: fragment("associated_object_id(?)", activity.data),
      desc: activity.id
    )
    |> select([activity], %{
      object_id: fragment("associated_object_id(?)", activity.data),
      id: activity.id,
      actor: activity.actor,
      local: activity.local
    })
    |> Repo.all()
    |> Map.new(&{&1.object_id, &1})
  end

  defp actor_ids(%Object{data: data}, creators) do
    creator = Map.get(creators, data["id"])

    (Enum.take(List.wrap(data["actor"]), @reference_limit) ++
       Enum.take(List.wrap(data["attributedTo"]), @reference_limit) ++
       [if(creator, do: creator.actor)])
    |> Enum.map(fn
      %{"id" => id} -> id
      id -> id
    end)
    |> Enum.filter(&valid_id?/1)
    |> Enum.uniq()
  end

  defp public_record?(data) do
    Enum.any?(~w[to cc], &(is_list(data[&1]) and @public in data[&1])) or
      Enum.all?(@audience_fields, &(data[&1] in [nil, []]))
  end

  defp valid_id?(id) when is_binary(id) and byte_size(id) <= 2048 do
    case URI.new(id) do
      {:ok, %URI{scheme: scheme, host: host, userinfo: nil}}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        true

      _ ->
        false
    end
  end

  defp valid_id?(_), do: false
  defp text(value) when is_binary(value), do: value
  defp text(_), do: nil
end

# end of catalogue_visibility.ex
