# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: scheduled_activity.ex
# Purpose: Persist user-owned scheduled posts and synchronize their jobs.
# Responsibilities: Validate timing, bound lookup IDs and maintain job lifecycle.
# Does not dispatch arbitrary public timer operations or authorize HTTP callers.

defmodule Pleroma.ScheduledActivity do
  use Ecto.Schema

  alias Ecto.Multi
  alias Pleroma.Config
  alias Pleroma.Repo
  alias Pleroma.ScheduledActivity
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI.Utils
  alias Pleroma.Workers.ScheduledActivityWorker

  import Ecto.Query
  import Ecto.Changeset

  @type t :: %__MODULE__{}

  @min_offset :timer.minutes(5)
  @pending_job_states ~w[available scheduled retryable suspended]
  # PostgreSQL bigint identifiers are signed 64-bit values. Bound before a
  # query is encoded; Ecto integer casting alone accepts larger integers.
  @max_id 9_223_372_036_854_775_807

  schema "scheduled_activities" do
    belongs_to(:user, User, type: FlakeId.Ecto.CompatType)
    field(:scheduled_at, :naive_datetime)
    field(:params, :map)

    timestamps()
  end

  def changeset(%ScheduledActivity{} = scheduled_activity, attrs) do
    scheduled_activity
    |> cast(attrs, [:scheduled_at, :params])
    |> validate_required([:scheduled_at, :params])
    |> validate_scheduled_at()
    |> with_media_attachments()
  end

  defp with_media_attachments(
         %{changes: %{params: %{"media_ids" => media_ids} = params}} = changeset
       )
       when is_list(media_ids) do
    media_attachments =
      Utils.attachments_from_ids(
        %{media_ids: media_ids},
        User.get_cached_by_id(changeset.data.user_id)
      )

    params =
      params
      |> Map.put("media_attachments", media_attachments)
      |> Map.put("media_ids", media_ids)

    put_change(changeset, :params, params)
  end

  defp with_media_attachments(changeset), do: changeset

  def update_changeset(%ScheduledActivity{} = scheduled_activity, attrs) do
    scheduled_activity
    |> cast(update_time_attrs(attrs), [:scheduled_at])
    |> validate_required([:scheduled_at])
    |> validate_scheduled_at()
  end

  # OpenAPI casting may atomize known fields while retaining unknown string
  # keys. Select the only public mutation before Ecto rejects mixed-key maps.
  # Validated atom input takes precedence; never import a second wire value.
  defp update_time_attrs(%{scheduled_at: at}), do: %{scheduled_at: at}
  defp update_time_attrs(%{"scheduled_at" => at}), do: %{scheduled_at: at}
  defp update_time_attrs(_attrs), do: %{}

  def validate_scheduled_at(changeset) do
    validate_change(changeset, :scheduled_at, fn _, scheduled_at ->
      cond do
        not far_enough?(scheduled_at) ->
          [scheduled_at: "must be at least 5 minutes from now"]

        exceeds_daily_user_limit?(changeset.data.user_id, scheduled_at, changeset.data.id) ->
          [scheduled_at: "daily limit exceeded"]

        exceeds_total_user_limit?(changeset.data.user_id, changeset.data.id) ->
          [scheduled_at: "total limit exceeded"]

        true ->
          []
      end
    end)
  end

  def exceeds_daily_user_limit?(user_id, scheduled_at, excluded_id \\ nil) do
    ScheduledActivity
    |> where(user_id: ^user_id)
    |> where([sa], type(sa.scheduled_at, :date) == type(^scheduled_at, :date))
    |> exclude_current_activity(excluded_id)
    |> select([sa], count(sa.id))
    |> Repo.one()
    |> Kernel.>=(Config.get([ScheduledActivity, :daily_user_limit]))
  end

  def exceeds_total_user_limit?(user_id, excluded_id \\ nil) do
    ScheduledActivity
    |> where(user_id: ^user_id)
    |> exclude_current_activity(excluded_id)
    |> select([sa], count(sa.id))
    |> Repo.one()
    |> Kernel.>=(Config.get([ScheduledActivity, :total_user_limit]))
  end

  defp exclude_current_activity(query, nil), do: query
  defp exclude_current_activity(query, id), do: where(query, [sa], sa.id != ^id)

  def far_enough?(scheduled_at) when is_binary(scheduled_at) do
    with {:ok, scheduled_at} <- Ecto.Type.cast(:naive_datetime, scheduled_at) do
      far_enough?(scheduled_at)
    else
      _ -> false
    end
  end

  def far_enough?(scheduled_at) do
    now = NaiveDateTime.utc_now()
    diff = NaiveDateTime.diff(scheduled_at, now, :millisecond)
    diff > @min_offset
  end

  def new(%User{} = user, attrs) do
    changeset(%ScheduledActivity{user_id: user.id}, attrs)
  end

  @doc """
  Creates ScheduledActivity and add to queue to perform at scheduled_at date
  """
  @spec create(User.t(), map()) :: {:ok, ScheduledActivity.t()} | {:error, Ecto.Changeset.t()}
  def create(%User{} = user, attrs) do
    Multi.new()
    |> lock_user_quota(user.id)
    |> Multi.insert(:scheduled_activity, fn _changes -> new(user, attrs) end)
    |> maybe_add_jobs(Config.get([ScheduledActivity, :enabled]))
    |> Repo.transaction()
    |> transaction_response
  end

  defp maybe_add_jobs(multi, true) do
    multi
    |> Multi.run(:scheduled_activity_job, fn _repo, %{scheduled_activity: activity} ->
      %{activity_id: activity.id, scheduled_at: NaiveDateTime.to_iso8601(activity.scheduled_at)}
      |> ScheduledActivityWorker.new(scheduled_at: activity.scheduled_at)
      |> Oban.insert(retry: false)
    end)
  end

  defp maybe_add_jobs(multi, _), do: multi

  defp lock_user_quota(multi, user_id) do
    Multi.run(multi, :scheduled_quota, fn repo, _changes ->
      # Creation and moves between days share one admission boundary across
      # nodes. Lock before evaluating a changeset, not after its count queries.
      # Acquire this before a draft row lock to keep admission lock order stable.
      repo.query!("SELECT pg_advisory_xact_lock(hashtextextended($1, 0))", [
        "unfathomably:scheduled-activity-quota:" <> to_string(user_id)
      ])

      {:ok, :locked}
    end)
  end

  def get(%User{} = user, scheduled_activity_id)
      when is_integer(scheduled_activity_id) and scheduled_activity_id > 0 and
             scheduled_activity_id <= @max_id do
    ScheduledActivity
    |> where(user_id: ^user.id)
    |> where(id: ^scheduled_activity_id)
    |> Repo.one()
  end

  # Nineteen decimal digits plus an optional sign cover every valid bigint.
  # Reject oversized inputs before integer parsing allocates an unbounded value.
  def get(%User{} = user, scheduled_activity_id)
      when is_binary(scheduled_activity_id) and byte_size(scheduled_activity_id) <= 20 do
    case Ecto.Type.cast(:id, scheduled_activity_id) do
      {:ok, id} -> get(user, id)
      :error -> nil
    end
  end

  def get(%User{}, _scheduled_activity_id), do: nil

  @doc "Claims a scheduled row inside its owning publication transaction."
  def get_for_publication(id) when is_integer(id) and id > 0 and id <= @max_id do
    if not Repo.in_transaction?() do
      raise ArgumentError, "scheduled publication requires an owning transaction"
    end

    ScheduledActivity
    |> where(id: ^id)
    |> lock("FOR UPDATE")
    |> Repo.one()
  end

  def get_for_publication(id) when is_binary(id) and byte_size(id) <= 20 do
    case Ecto.Type.cast(:id, id) do
      {:ok, id} -> get_for_publication(id)
      :error -> nil
    end
  end

  def get_for_publication(_id), do: nil

  @spec update(ScheduledActivity.t(), map()) ::
          {:ok, ScheduledActivity.t()} | {:error, Ecto.Changeset.t()}
  def update(%ScheduledActivity{id: id, user_id: user_id} = scheduled_activity, attrs) do
    # Do not mutate the deadline of a job already executing on another node.
    # It retains its immutable generation and cancels after seeing this row's
    # new deadline. The replacement job belongs to the new committed schedule.
    Multi.new()
    |> lock_user_quota(user_id)
    |> Multi.run(:current_scheduled_activity, fn _repo, _changes ->
      case get_for_publication(id) do
        %ScheduledActivity{user_id: ^user_id} = current ->
          {:ok, current}

        _ ->
          {:error,
           scheduled_activity
           |> Ecto.Changeset.change()
           |> add_error(:id, "scheduled activity no longer exists")}
      end
    end)
    |> Multi.update(:scheduled_activity, fn %{current_scheduled_activity: current} ->
      update_changeset(current, attrs)
    end)
    |> Multi.delete_all(
      :scheduled_job,
      job_query(id) |> where([j], j.state in ^@pending_job_states)
    )
    |> maybe_add_jobs(Config.get([ScheduledActivity, :enabled]))
    |> Repo.transaction()
    |> transaction_response()
  end

  @doc "Deletes a ScheduledActivity and linked jobs."
  @spec delete(ScheduledActivity.t() | binary() | integer) ::
          {:ok, ScheduledActivity.t()} | {:error, Ecto.Changeset.t()}
  def delete(%ScheduledActivity{id: id} = scheduled_activity) do
    Multi.new()
    |> Multi.delete(:scheduled_activity, scheduled_activity, stale_error_field: :id)
    |> Multi.delete_all(:jobs, job_query(id))
    |> Repo.transaction()
    |> transaction_response
  end

  def delete(id) when is_binary(id) or is_integer(id) do
    delete(%__MODULE__{id: id})
  end

  @doc "Deletes every ScheduledActivity and linked job belonging to a user."
  @spec delete_all_for_user(User.t()) ::
          {:ok, non_neg_integer()} | {:error, Ecto.Changeset.t()}
  def delete_all_for_user(%User{} = user) do
    user
    |> for_user_query()
    |> Repo.all()
    |> Enum.reduce_while({:ok, 0}, fn scheduled_activity, {:ok, deleted_count} ->
      case delete(scheduled_activity) do
        {:ok, _scheduled_activity} -> {:cont, {:ok, deleted_count + 1}}
        {:error, _changeset} = error -> {:halt, error}
      end
    end)
  end

  defp transaction_response(result) do
    case result do
      {:ok, %{scheduled_activity: scheduled_activity}} ->
        {:ok, scheduled_activity}

      {:error, _, changeset, _} ->
        {:error, changeset}
    end
  end

  def for_user_query(%User{} = user) do
    ScheduledActivity
    |> where(user_id: ^user.id)
  end

  def due_activities(offset \\ 0) do
    naive_datetime =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.add(offset, :millisecond)

    ScheduledActivity
    |> where([sa], sa.scheduled_at < ^naive_datetime)
    |> Repo.all()
  end

  def job_query(scheduled_activity_id) do
    from(j in Oban.Job,
      where: j.queue == "scheduled_activities",
      where: fragment("args ->> 'activity_id' = ?::text", ^to_string(scheduled_activity_id))
    )
  end
end

# end of scheduled_activity.ex
