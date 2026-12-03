# Unfathomably: hashtag_follow.ex
# Serializes tag subscriptions against per-user limits and tag cleanup.
# This schema does not render endpoints or publish federation activities.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.User.HashtagFollow do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query

  alias Pleroma.Hashtag
  alias Pleroma.Repo
  alias Pleroma.User

  # The home timeline loads this entire set when selecting followed-tag posts.
  @max_follows 200

  schema "user_follows_hashtag" do
    belongs_to(:user, User, type: FlakeId.Ecto.CompatType)
    belongs_to(:hashtag, Hashtag)
  end

  def max_follows, do: @max_follows

  def changeset(%__MODULE__{} = user_hashtag_follow, attrs) do
    user_hashtag_follow
    |> cast(attrs, [:user_id, :hashtag_id])
    |> unique_constraint(:hashtag_id,
      name: :user_follows_hashtag_user_id_hashtag_id_index,
      message: "already following"
    )
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:hashtag_id)
    |> validate_required([:user_id, :hashtag_id])
  end

  def new(%User{} = user, %Hashtag{} = hashtag) do
    Repo.transaction(fn ->
      case Repo.one(from(user_row in User, where: user_row.id == ^user.id, lock: "FOR UPDATE")) do
        nil -> {:error, :user_not_found}
        _ -> new_for_locked_user(user, hashtag)
      end
    end)
    |> case do
      {:ok, result} -> result
      error -> error
    end
  end

  defp new_for_locked_user(user, hashtag) do
    # Keep the tag alive through insertion. If cleanup committed first, the
    # caller receives an ordinary stale-tag error instead of an FK exception.
    case Repo.one(from(tag in Hashtag, where: tag.id == ^hashtag.id, lock: "FOR KEY SHARE")) do
      nil -> {:error, :hashtag_not_found}
      _ -> insert_follow(user, hashtag)
    end
  end

  defp insert_follow(user, hashtag) do
    case get(user, hashtag) do
      %__MODULE__{} = follow ->
        {:ok, follow}

      nil ->
        count =
          __MODULE__
          |> where([follow], follow.user_id == ^user.id)
          |> Repo.aggregate(:count, :id)

        if count >= @max_follows do
          {:error, :follow_limit_reached}
        else
          %__MODULE__{}
          |> changeset(%{user_id: user.id, hashtag_id: hashtag.id})
          |> Repo.insert(on_conflict: :nothing)
        end
    end
  end

  def delete(%User{} = user, %Hashtag{} = hashtag) do
    with %__MODULE__{} = user_hashtag_follow <- get(user, hashtag) do
      Repo.delete(user_hashtag_follow)
    else
      _ -> {:ok, nil}
    end
  end

  def get(%User{} = user, %Hashtag{} = hashtag) do
    from(hf in __MODULE__)
    |> where([hf], hf.user_id == ^user.id and hf.hashtag_id == ^hashtag.id)
    |> Repo.one()
  end

  def get_by_user(%User{} = user) do
    user
    |> followed_hashtags_query()
    |> Repo.all()
  end

  def followed_hashtags_query(%User{} = user) do
    Ecto.assoc(user, :followed_hashtags)
    |> Ecto.Query.order_by([h], desc: h.id)
  end
end

# end of hashtag_follow.ex
