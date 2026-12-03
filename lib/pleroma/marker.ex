# Project: Unfathomably timeline markers
# File: marker.ex
# Purpose: Persist timeline positions and optional atomic read acknowledgements.
# Responsibilities: Nested input normalization, cursor validation and transactions.
# This file does not fetch timelines or mutate federation objects.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Marker do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query

  alias __MODULE__
  alias Ecto.Multi
  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.Streamer

  @timelines ["home", "notifications"]
  @type t :: %__MODULE__{}

  schema "markers" do
    field(:last_read_id, :string, default: "")
    field(:timeline, :string, default: "")
    field(:lock_version, :integer, default: 0)
    field(:unread_count, :integer, default: 0, virtual: true)

    belongs_to(:user, User, type: FlakeId.Ecto.CompatType)
    timestamps()
  end

  @doc "Gets markers by user and timeline."
  @spec get_markers(User.t(), list(String)) :: list(t())
  def get_markers(user, timelines \\ []) do
    user
    |> get_query(timelines)
    |> unread_count_query()
    |> Repo.all()
  end

  @spec upsert(User.t(), map(), keyword()) :: {:ok, map()} | {:error, any(), any(), map()}
  def upsert(%User{} = user, attrs, opts \\ []) do
    attrs = normalize_updates(attrs)
    acknowledge? = Keyword.get(opts, :mark_notifications_read, false)

    attrs
    |> Enum.reduce(read_acknowledgement(user, attrs, acknowledge?), fn
      {timeline, timeline_attrs}, multi ->
        marker =
          user
          |> get_marker(timeline)
          |> changeset(timeline_attrs)

        Multi.insert(multi, timeline, marker,
          returning: true,
          on_conflict: marker_conflict(timeline),
          conflict_target: [:user_id, :timeline]
        )
    end)
    |> Repo.transaction()
    |> case do
      {:ok, result} ->
        markers = Map.take(result, @timelines)

        if acknowledge? && Map.has_key?(markers, "notifications") do
          stream_after_commit(markers["notifications"])
        end

        {:ok, markers}

      error ->
        error
    end
  end

  def stream_after_commit(%Marker{user_id: user_id, timeline: "notifications"} = marker) do
    Repo.after_commit_stream({__MODULE__, user_id, "notifications"}, fn ->
      Streamer.stream(["user", "user:notification"], marker)
    end)
  end

  # Both the API and notification insertion write this marker. Compare at the
  # conflict row so an older request cannot overwrite a newer acknowledgement.
  # Historical rows can contain blank cursors, so parse only decimal IDs.
  defp marker_conflict("notifications") do
    from(marker in Marker,
      update: [
        set: [
          last_read_id:
            fragment(
              """
              CASE WHEN NULLIF(EXCLUDED.last_read_id, '')::numeric >
                COALESCE(substring(? from '^[+-]{0,1}[0-9]{1,20}$')::numeric, -1)
              THEN EXCLUDED.last_read_id ELSE ? END
              """,
              marker.last_read_id,
              marker.last_read_id
            )
        ]
      ]
    )
  end

  defp marker_conflict(_timeline), do: {:replace, [:last_read_id]}

  # Only fixed known keys are translated. Never intern client-supplied atoms.
  # A null timeline means no update; a supplied invalid cursor is a changeset
  # error, not permission to acknowledge notifications independently.
  defp normalize_updates(attrs) do
    Enum.reduce(@timelines, %{}, fn timeline, result ->
      key = if timeline == "home", do: :home, else: :notifications

      case Map.get(attrs, timeline, Map.get(attrs, key)) do
        nil ->
          result

        value when is_map(value) ->
          cursor = Map.get(value, "last_read_id", Map.get(value, :last_read_id))
          Map.put(result, timeline, %{"last_read_id" => cursor})

        _invalid ->
          Map.put(result, timeline, %{"last_read_id" => nil})
      end
    end)
  end

  defp read_acknowledgement(user, attrs, true) do
    cursor = attrs |> Map.get("notifications", %{})
    value = Map.get(cursor, "last_read_id", Map.get(cursor, :last_read_id))

    case Notification.parse_id(value) do
      {:ok, id} ->
        query =
          from(n in Notification,
            where: n.user_id == ^user.id and n.id <= ^id and n.seen == false
          )

        # Multi validates every marker changeset before executing this update.
        # A bad home/notification cursor therefore cannot partially mark reads.
        Multi.update_all(Multi.new(), :notifications_read, query,
          set: [seen: true, updated_at: NaiveDateTime.utc_now()]
        )

      :error ->
        Multi.new()
    end
  end

  defp read_acknowledgement(_user, _attrs, _acknowledge?), do: Multi.new()

  @spec multi_set_last_read_id(Multi.t(), User.t(), String.t()) :: Multi.t()
  def multi_set_last_read_id(multi, %User{} = user, "notifications") do
    multi
    |> Multi.run(:counters, fn _repo, _changes ->
      {:ok, %{last_read_id: Repo.one(Notification.last_read_query(user))}}
    end)
    |> Multi.insert(
      :marker,
      fn %{counters: attrs} ->
        %Marker{timeline: "notifications", user_id: user.id}
        |> struct(attrs)
        |> Ecto.Changeset.change()
      end,
      returning: true,
      on_conflict: marker_conflict("notifications"),
      conflict_target: [:user_id, :timeline]
    )
  end

  def multi_set_last_read_id(multi, _, _), do: multi

  defp get_marker(user, timeline) do
    case Repo.find_resource(get_query(user, timeline)) do
      {:ok, %__MODULE__{} = marker} -> %__MODULE__{marker | user: user}
      _ -> %__MODULE__{timeline: timeline, user_id: user.id}
    end
  end

  @doc false
  defp changeset(marker, attrs) do
    marker
    |> cast(attrs, [:last_read_id])
    |> validate_required([:user_id, :timeline, :last_read_id])
    |> validate_inclusion(:timeline, @timelines)
    |> validate_length(:last_read_id, max: 128)
    |> validate_change(:last_read_id, fn field, value ->
      if marker.timeline == "notifications" && Notification.parse_id(value) == :error do
        [{field, "must be a valid notification ID"}]
      else
        []
      end
    end)
  end

  defp by_timeline(query, timeline) do
    from(m in query, where: m.timeline in ^List.wrap(timeline))
  end

  defp by_user_id(query, id), do: from(m in query, where: m.user_id == ^id)

  defp get_query(user, timelines) do
    __MODULE__
    |> by_user_id(user.id)
    |> by_timeline(timelines)
  end

  defp unread_count_query(query) do
    from(
      q in query,
      left_join: n in "notifications",
      on: n.user_id == q.user_id and q.timeline == "notifications" and n.seen == false,
      group_by: [:id],
      select_merge: %{
        unread_count: fragment("count(?)", n.id)
      }
    )
  end
end

# end of marker.ex
