# Project: Unfathomably backend
# File: lib/pleroma/group_vote_settings.ex
# Purpose: Store local group policies for post and comment votes.
# Responsibilities:
#   - provide compatibility-preserving defaults
#   - validate and persist the four vote policy values per local group
# This file intentionally does not contain HTTP or ActivityPub enforcement.

defmodule Pleroma.GroupVoteSettings do
  @moduledoc """
  Persistent vote policy for local groups.

  Policies default to `all` so existing communities keep their current behavior
  until a moderator explicitly changes a setting.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias FlakeId.Ecto.CompatType
  alias Pleroma.Repo
  alias Pleroma.User

  @primary_key {:id, CompatType, autogenerate: true}
  @vote_modes ~w(all local subscribed disabled)
  @fields [:post_upvotes, :post_downvotes, :comment_upvotes, :comment_downvotes]

  schema "group_vote_settings" do
    field(:post_upvotes, :string, default: "all")
    field(:post_downvotes, :string, default: "all")
    field(:comment_upvotes, :string, default: "all")
    field(:comment_downvotes, :string, default: "all")

    belongs_to(:group, User, type: CompatType)

    timestamps()
  end

  def changeset(settings, attrs) do
    settings
    |> cast(attrs, @fields)
    |> validate_required([:group_id | @fields])
    |> validate_vote_modes()
    |> foreign_key_constraint(:group_id)
    |> unique_constraint(:group_id, name: :group_vote_settings_group_id_index)
  end

  defp validate_vote_modes(changeset) do
    Enum.reduce(@fields, changeset, fn field, changeset ->
      validate_inclusion(changeset, field, @vote_modes)
    end)
  end

  def defaults do
    %{
      post_upvotes: "all",
      post_downvotes: "all",
      comment_upvotes: "all",
      comment_downvotes: "all"
    }
  end

  def get(%User{
        local: false,
        actor_type: "Group",
        id: group_id,
        actor_extensions: actor_extensions
      }) do
    remote_data = if is_map(actor_extensions), do: actor_extensions, else: %{}

    remote_settings = %{
      group_id: group_id,
      post_upvotes: remote_vote_mode(remote_data, "postUpvotes", "post_upvotes"),
      post_downvotes: remote_vote_mode(remote_data, "postDownvotes", "post_downvotes"),
      comment_upvotes: remote_vote_mode(remote_data, "commentUpvotes", "comment_upvotes"),
      comment_downvotes: remote_vote_mode(remote_data, "commentDownvotes", "comment_downvotes")
    }

    struct(__MODULE__, Map.merge(defaults(), remote_settings))
  end

  def get(%User{id: group_id}) do
    Repo.get_by(__MODULE__, group_id: group_id) ||
      struct(__MODULE__, Map.put(defaults(), :group_id, group_id))
  end

  def get(_group), do: struct(__MODULE__, defaults())

  defp remote_vote_mode(data, camel_case_key, snake_case_key) do
    case Map.get(data, camel_case_key, Map.get(data, snake_case_key)) do
      nil -> "all"
      "All" -> "all"
      "Local" -> "local"
      "Subscribed" -> "subscribed"
      "Disable" -> "disabled"
      "Disabled" -> "disabled"
      mode when mode in ["all", "local", "subscribed", "disabled"] -> mode
      _unknown -> "invalid"
    end
  end

  def update(%User{actor_type: "Group", local: true, id: group_id}, attrs) when is_map(attrs) do
    settings = %__MODULE__{group_id: group_id}
    changeset = changeset(settings, attrs)

    changed_fields =
      Enum.filter(@fields, fn field ->
        Map.has_key?(attrs, field) or Map.has_key?(attrs, Atom.to_string(field))
      end)

    Repo.insert(changeset,
      on_conflict: {:replace, changed_fields ++ [:updated_at]},
      conflict_target: [:group_id],
      returning: true
    )
  end

  def update(%User{}, _attrs), do: {:error, :not_local_group}
  def update(_group, _attrs), do: {:error, :not_local_group}
end

# end of lib/pleroma/group_vote_settings.ex
