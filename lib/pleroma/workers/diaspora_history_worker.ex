# Unfathomably BE
# ----------------
#
# File: workers/diaspora_history_worker.ex
#
# Purpose:
#   Backfill a small public history for an explicitly followed diaspora* person.
#
# Responsibilities:
#   - coalesce follow/profile requests for ten minutes, including completed jobs
#   - recheck current follow relevance before any request or import
#   - fetch signed entities independently and report real import failures
#
# This file intentionally does NOT crawl pods, create follows, or poll forever.

defmodule Pleroma.Workers.DiasporaHistoryWorker do
  use Oban.Worker,
    queue: :diaspora,
    max_attempts: 3,
    unique: [
      period: 600,
      states: [:available, :scheduled, :executing, :retryable, :suspended, :completed, :cancelled],
      keys: [:user_id]
    ]

  alias Pleroma.Diaspora
  alias Pleroma.Diaspora.Bridge
  alias Pleroma.Diaspora.Entity
  alias Pleroma.Diaspora.Fetcher
  alias Pleroma.Diaspora.Identities
  alias Pleroma.FollowingRelationship
  alias Pleroma.User

  require Logger

  def enqueue_for_user(user, viewer \\ nil)

  def enqueue_for_user(%User{} = user, viewer) do
    if Diaspora.enabled?() and match?(%{mirror: true}, Identities.presentation(user)) and
         allowed_viewer?(viewer, user) do
      %{"user_id" => user.id} |> new(schedule_in: 2) |> Oban.insert()
    else
      :ignored
    end
  end

  def enqueue_for_user(_user, _viewer), do: :ignored

  @impl Oban.Worker
  def timeout(_job), do: :timer.minutes(5)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"user_id" => user_id}}) when is_binary(user_id) do
    with true <- Diaspora.enabled?(),
         %User{is_active: true} = user <- User.get_by_id(user_id),
         %Entity{} = entity <- Identities.get_by_user(user),
         true <- Bridge.followed?(entity.diaspora_id),
         {:ok, guids} <- Fetcher.history(entity) do
      import_history(entity, guids)
    else
      false ->
        {:cancel, :not_followed}

      nil ->
        {:cancel, :not_found}

      {:error, {:http, status}} when status in [401, 403, 404, 410] ->
        {:cancel, {:history_unavailable, status}}

      {:error, _reason} = error ->
        error

      _ ->
        {:cancel, :invalid_identity}
    end
  end

  def perform(%Oban.Job{}), do: {:cancel, :bad_request}

  defp import_history(entity, guids) do
    Enum.reduce_while(guids, :ok, fn guid, :ok ->
      case Bridge.fetch_followed_post(entity.diaspora_id, guid) do
        :ok ->
          {:cont, :ok}

        {:error, {:http, status}} when status in [404, 410] ->
          {:cont, :ok}

        {:error, reason} = error ->
          Logger.warning(
            "Diaspora history import failed author=#{entity.diaspora_id} guid=#{guid} " <>
              "reason=#{inspect(reason, limit: 5, printable_limit: 120)}"
          )

          {:halt, error}
      end
    end)
  end

  defp allowed_viewer?(nil, _user), do: true

  defp allowed_viewer?(%User{local: true, is_active: true} = viewer, user),
    do: FollowingRelationship.following?(viewer, user)

  defp allowed_viewer?(_viewer, _user), do: false
end

# end of workers/diaspora_history_worker.ex
