# Unfathomably BE
# File: quote_authorization_target_delete_worker.ex
# Purpose: Revoke grants for a deleted local quote target without blocking deletion.
# Responsibilities: Process accepted grants in bounded batches and retry failed delivery.
# This file does not decide quote policy or delete the quoting posts.

defmodule Pleroma.Workers.QuoteAuthorizationTargetDeleteWorker do
  use Oban.Worker,
    queue: :background,
    max_attempts: 10,
    unique: [period: :infinity, states: Oban.Job.states() -- [:discarded, :cancelled, :completed]]

  import Ecto.Query

  alias Pleroma.Object
  alias Pleroma.QuoteAuthorization
  alias Pleroma.Repo

  @batch_size 50

  def enqueue(target_id) when is_integer(target_id) do
    %{"quoted_object_id" => target_id}
    |> new()
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"quoted_object_id" => target_id}}) do
    case Repo.get(Object, target_id) do
      %Object{data: %{"type" => "Tombstone"}} -> revoke_batch(target_id)
      nil -> {:cancel, :deleted_target_not_found}
      _ -> {:cancel, :target_not_deleted}
    end
  end

  defp revoke_batch(target_id) do
    limit = @batch_size

    ids =
      QuoteAuthorization
      |> where(
        [record],
        record.quoted_object_id == ^target_id and record.state == "accepted" and
          not is_nil(record.authorization_ap_id)
      )
      |> order_by([record], record.id)
      |> limit(^limit)
      |> select([record], record.id)
      |> Repo.all()

    result =
      Enum.reduce_while(ids, :ok, fn id, _result ->
        case QuoteAuthorization.revoke_deleted_target(id, target_id) do
          :ok -> {:cont, :ok}
          {:error, _reason} = error -> {:halt, error}
        end
      end)

    case result do
      :ok when length(ids) == @batch_size -> {:snooze, 1}
      other -> other
    end
  end
end

# end of quote_authorization_target_delete_worker.ex
