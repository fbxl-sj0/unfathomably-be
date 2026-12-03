# Unfathomably BE - remote_follow_information_worker.ex
# Refreshes remote follower and following metadata outside request processing.
# Responsibilities: Coalesce actor refreshes and retry transient peer failures.
# Does not create follow relationships or change local relationship counters.

defmodule Pleroma.Workers.RemoteFollowInformationWorker do
  @moduledoc """
  Refreshes remote follow collections after actor and relationship requests return.

  Collection endpoints can be rate-limited independently of ActivityPub inboxes.
  Delaying and coalescing these reads keeps a peer's counters from blocking an
  otherwise valid Follow delivery while still updating cached metadata.
  """

  use Pleroma.Workers.WorkerHelper,
    queue: "background",
    max_attempts: 6,
    unique: [
      period: 30 * 60,
      states: [
        :available,
        :scheduled,
        :executing,
        :retryable,
        :suspended,
        :completed,
        :cancelled,
        :discarded
      ],
      keys: [:op, :ap_id]
    ]

  alias Pleroma.Config
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub

  @initial_delay_seconds 30
  @timeout_seconds 30

  @doc "Schedule a coalesced refresh after the current federation operation."
  def schedule(ap_id) when is_binary(ap_id) and byte_size(ap_id) > 0 do
    scheduled_at = DateTime.add(DateTime.utc_now(), @initial_delay_seconds, :second)

    enqueue("refresh", %{"ap_id" => ap_id}, scheduled_at: scheduled_at)
  end

  def schedule(_ap_id), do: {:error, :invalid_actor_id}

  @impl Oban.Worker
  def perform(%Job{args: %{"op" => "refresh", "ap_id" => ap_id}})
      when is_binary(ap_id) and byte_size(ap_id) > 0 do
    if Config.get([:instance, :external_user_synchronization]) do
      refresh_user(ap_id)
    else
      {:cancel, :external_user_synchronization_disabled}
    end
  end

  def perform(%Job{}), do: {:cancel, :bad_request}

  defp refresh_user(ap_id) do
    case User.get_cached_by_ap_id(ap_id) do
      %User{local: false} = user ->
        if valid_collections?(user) do
          case User.fetch_follow_information(user) do
            {:ok, _updated_user} ->
              :ok

            {:error, reason} = error ->
              # ActivityPub schedules this worker, so keep the logging call
              # out of the compile-time dependency cycle.
              apply(ActivityPub, :log_follow_information_refresh_error, [ap_id, reason])

              # Origin containment rejected a returned document. Repeating
              # the same job cannot repair the peer's collection identity.
              case reason do
                :collection_origin_mismatch -> {:cancel, reason}
                _ -> error
              end

            other ->
              {:error, {:unexpected_refresh_result, other}}
          end
        else
          :ok
        end

      _ ->
        :ok
    end
  end

  defp valid_collections?(%User{} = user) do
    valid_collection_address?(user.following_address) and
      valid_collection_address?(user.follower_address)
  end

  defp valid_collection_address?(address) when is_binary(address),
    do: String.trim(address) != ""

  defp valid_collection_address?(_address), do: false

  @impl Oban.Worker
  def backoff(%Job{attempt: attempt}) do
    min(900, 30 * max(attempt, 1))
  end

  @impl Oban.Worker
  def timeout(_job), do: :timer.seconds(@timeout_seconds)
end

# end of remote_follow_information_worker.ex
