# Project: Unfathomably hashtag persistence
# File: hashtag.ex
# Purpose: Normalize, persist, and maintain hashtag records.
# Responsibilities: Batch canonical names and unlink unreferenced records.
# Does not parse post content or decide hashtag visibility.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Hashtag do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query

  alias Ecto.Multi
  alias Pleroma.Hashtag
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User.HashtagFollow

  schema "hashtags" do
    field(:name, :string)

    many_to_many(:objects, Object, join_through: "hashtags_objects", on_replace: :delete)

    timestamps()
  end

  def normalize_name(name) do
    name
    |> String.downcase()
    |> String.trim()
  end

  def get_by_id(id) do
    Repo.get(Hashtag, id)
  end

  def get_by_name(name) do
    Repo.get_by(Hashtag, name: normalize_name(name))
  end

  def get_or_create_by_name(name) do
    changeset = changeset(%Hashtag{}, %{name: name})

    Repo.insert(
      changeset,
      on_conflict: [set: [name: get_field(changeset, :name)]],
      conflict_target: :name,
      returning: true
    )
  end

  def get_or_create_by_names(names) when is_list(names) do
    # Hashtags are optional remote metadata. Preserve valid names when a peer
    # includes malformed entries, and avoid inserting repeated canonical names.
    names =
      names
      |> Enum.filter(&is_binary/1)
      |> Enum.map(&normalize_name/1)
      |> Enum.reject(&(&1 == ""))
      |> Enum.uniq()
      # Overlapping batches must acquire unique-index locks in the same order.
      |> Enum.sort()

    case names do
      [] -> {:ok, []}
      names -> insert_names(names)
    end
  end

  def get_or_create_by_names(_names), do: {:error, :invalid_hashtags}

  defp insert_names(names) do
    timestamp = NaiveDateTime.truncate(NaiveDateTime.utc_now(), :second)

    structs =
      Enum.map(names, fn name ->
        %Hashtag{}
        |> changeset(%{name: name})
        |> Map.get(:changes)
        |> Map.merge(%{inserted_at: timestamp, updated_at: timestamp})
      end)

    try do
      with {:ok, %{query_op: hashtags}} <-
             Multi.new()
             |> Multi.insert_all(:insert_all_op, Hashtag, structs,
               on_conflict: :nothing,
               conflict_target: :name
             )
             |> Multi.run(:query_op, fn repo, _changes ->
               lock_names(repo, names, structs, 1)
             end)
             |> Repo.transaction() do
        {:ok, hashtags}
      else
        {:error, _name, value, _changes_so_far} -> {:error, value}
      end
    rescue
      e -> {:error, e}
    end
  end

  defp lock_names(repo, names, structs, retries) do
    # Keep KEY SHARE until the caller's transaction writes its post links. The
    # janitor uses the same ID order for UPDATE locks and checks references in a
    # fresh statement after a waiting writer commits. No hot tag row is rewritten.
    hashtags =
      repo.all(
        from(hashtag in Hashtag,
          where: hashtag.name in ^names,
          order_by: [asc: hashtag.id],
          lock: "FOR KEY SHARE"
        )
      )

    found = MapSet.new(hashtags, & &1.name)
    missing = Enum.reject(structs, &MapSet.member?(found, &1.name))

    case missing do
      [] ->
        {:ok, hashtags}

      missing when retries > 0 ->
        # A conflicting existing row can be deleted after INSERT ... DO NOTHING
        # but before our locking SELECT. Recreate that name rather than silently
        # dropping it. One retry bounds work under sustained external writers.
        repo.insert_all(Hashtag, missing, on_conflict: :nothing, conflict_target: :name)
        lock_names(repo, names, structs, retries - 1)

      _ ->
        {:error, :concurrent_hashtag_pruning}
    end
  end

  def changeset(%Hashtag{} = struct, params) do
    struct
    |> cast(params, [:name])
    |> update_change(:name, &normalize_name/1)
    |> validate_required([:name])
    |> unique_constraint(:name)
  end

  def unlink(%Object{id: object_id}) do
    with {_, hashtag_ids} <-
           from(hto in "hashtags_objects",
             where: hto.object_id == ^object_id,
             select: hto.hashtag_id
           )
           |> Repo.delete_all(),
         {:ok, unreferenced_count} <- delete_unreferenced(hashtag_ids) do
      {:ok, length(hashtag_ids), unreferenced_count}
    end
  end

  @delete_unreferenced_query """
  DELETE FROM hashtags WHERE id IN
    (SELECT hashtags.id FROM hashtags
      LEFT OUTER JOIN hashtags_objects
        ON hashtags_objects.hashtag_id = hashtags.id
      WHERE hashtags_objects.hashtag_id IS NULL AND hashtags.id = ANY($1)
        AND NOT EXISTS
          (SELECT 1 FROM user_follows_hashtag
            WHERE user_follows_hashtag.hashtag_id = hashtags.id));
  """

  def delete_unreferenced([]), do: {:ok, 0}

  def delete_unreferenced(ids) do
    Repo.transaction(fn ->
      # A follow takes KEY SHARE on its tag. Lock candidates in a stable order,
      # then check references in a separate statement: READ COMMITTED gives the
      # DELETE a fresh snapshot after any concurrent follow has committed.
      Repo.all(
        from(hashtag in Hashtag,
          where: hashtag.id in ^ids,
          order_by: [asc: hashtag.id],
          select: hashtag.id,
          lock: "FOR UPDATE"
        )
      )

      case Repo.query(@delete_unreferenced_query, [ids]) do
        {:ok, %{num_rows: deleted_count}} -> deleted_count
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  def get_followers(%Hashtag{id: hashtag_id}) do
    from(hf in HashtagFollow)
    |> where([hf], hf.hashtag_id == ^hashtag_id)
    |> join(:inner, [hf], u in assoc(hf, :user))
    |> select([hf, u], u.id)
    |> Repo.all()
  end

  def get_recipients_for_activity(%Pleroma.Activity{object: %{hashtags: tags}})
      when is_list(tags) do
    tags
    |> Enum.map(&get_followers/1)
    |> List.flatten()
    |> Enum.uniq()
  end

  def get_recipients_for_activity(_activity), do: []

  def search(query, options \\ []) do
    limit = Keyword.get(options, :limit, 20)
    offset = Keyword.get(options, :offset, 0)

    search_terms =
      query
      |> String.downcase()
      |> String.trim()
      |> String.split(~r/\s+/)
      |> Enum.filter(&(&1 != ""))
      |> Enum.map(&String.trim_leading(&1, "#"))
      |> Enum.filter(&(&1 != ""))

    if Enum.empty?(search_terms) do
      []
    else
      search_patterns = Enum.map(search_terms, &"%#{&1}%")
      prefix_patterns = Enum.map(search_terms, &"#{&1}%")

      base_query =
        from(ht in Hashtag,
          where: fragment("LOWER(?) LIKE ANY(?)", ht.name, ^search_patterns),
          select: %{
            name: ht.name,
            match_rank:
              fragment(
                """
                  CASE
                    WHEN LOWER(?) = ANY(?) THEN 0
                    WHEN LOWER(?) LIKE ANY(?) THEN 1
                    ELSE 2
                  END
                """,
                ht.name,
                ^search_terms,
                ht.name,
                ^prefix_patterns
              ),
            name_length: fragment("LENGTH(?)", ht.name)
          }
        )

      from(result in subquery(base_query),
        order_by: [
          asc: result.match_rank,
          asc: result.name_length,
          asc: result.name
        ],
        limit: ^limit,
        offset: ^offset
      )
      |> Repo.all()
      |> Enum.map(& &1.name)
    end
  end
end

# end of hashtag.ex
