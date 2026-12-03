# Unfathomably application settings persistence
# File: application_settings.ex
# Purpose: read and patch the authoritative per-application JSON settings store.
# Responsibilities: recursive patch semantics, row serialization and cache invalidation.
# This module does not authenticate requests or modify unrelated profile fields.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.User.ApplicationSettings do
  import Ecto.Query

  alias Pleroma.Repo
  alias Pleroma.User

  @doc "Read settings from the current row rather than an authenticated user's cached copy."
  def fetch(%User{id: id}, app) when is_binary(app) do
    query =
      from(user in User,
        where: user.id == ^id,
        select: %{store: user.pleroma_settings_store}
      )

    case Repo.one(query) do
      nil -> {:error, :not_found}
      %{store: store} -> {:ok, app_settings(store, app)}
    end
  end

  @doc "Apply an object patch, preserving sibling applications and nested settings."
  def update(%User{id: id}, app, %{} = patch) when is_binary(app) do
    # Both HA nodes can receive patches for the same account. Lock the current
    # row before merging so neither a stale actor cache nor a concurrent patch
    # can overwrite a previous update. A no-op still takes the lock but does not
    # generate a user UPDATE or touch unrelated actor/profile timestamps.
    result =
      Repo.transaction(fn ->
        user =
          Repo.one(from(user in User, where: user.id == ^id, lock: "FOR UPDATE")) ||
            Repo.rollback(:not_found)

        store = ensure_object(user.pleroma_settings_store)
        settings = merge_recursively(app_settings(store, app), patch)

        # An empty result for an unseen app changes nothing exposed by GET.
        # Do not create a bucket or rewrite the account for an empty patch or
        # a request to delete keys that never existed. Existing buckets retain
        # their normal merge/normalization behavior.
        updated_store =
          if settings == %{} and not Map.has_key?(store, app),
            do: store,
            else: Map.put(store, app, settings)

        if updated_store == store do
          {user, settings}
        else
          case Repo.update(Ecto.Changeset.change(user, pleroma_settings_store: updated_store)) do
            {:ok, updated_user} -> {updated_user, settings}
            {:error, changeset} -> Repo.rollback(changeset)
          end
        end
      end)

    case result do
      {:ok, {user, settings}} ->
        # Invalidate only after commit. Do not repopulate the cache from this
        # snapshot: another profile update may already have committed. GET uses
        # an indexed database read because another node's cache is independent.
        User.invalidate_cache(user)
        {:ok, settings}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp app_settings(store, app) do
    store
    |> ensure_object()
    |> Map.get(app, %{})
    |> ensure_object()
  end

  defp merge_recursively(old, %{} = patch) do
    Enum.reduce(patch, ensure_object(old), fn
      {key, nil}, acc -> Map.delete(acc, key)
      {key, %{} = child}, acc -> Map.put(acc, key, merge_recursively(acc[key], child))
      {key, value}, acc -> Map.put(acc, key, value)
    end)
  end

  defp ensure_object(%{} = object), do: object
  defp ensure_object(_), do: %{}
end

# end of application_settings.ex
