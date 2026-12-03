# Project: Unfathomably web-push delivery
# File: web_pusher_worker.ex
# Purpose: Schedule and deliver bounded, subscription-specific notifications.
# Responsibilities: Fan out eligible notifications and classify delivery outcomes.
# Does not store endpoint secrets in jobs or manage browser subscriptions.

defmodule Pleroma.Workers.WebPusherWorker do
  alias Oban.Job
  alias Pleroma.Notification
  alias Pleroma.Repo
  alias Pleroma.Web.Push.Impl

  use Pleroma.Workers.WorkerHelper, queue: "web_push", max_attempts: 5

  # Web push is timely notification delivery, not an unlimited message backlog.
  @maximum_delivery_age_seconds 86_400
  @delivery_timeout :timer.seconds(60)

  defguardp valid_job_id(id)
            when (is_binary(id) and byte_size(id) > 0) or (is_integer(id) and id > 0)

  @impl Oban.Worker
  def perform(%Job{args: %{"op" => "web_push", "notification_id" => id}} = job)
      when valid_job_id(id) do
    if expired?(job) do
      {:cancel, :push_delivery_expired}
    else
      handle_notification(id, &Impl.enqueue/1)
    end
  end

  def perform(
        %Job{
          args: %{
            "op" => "web_push_one",
            "notification_id" => notification_id,
            "subscription_id" => subscription_id
          }
        } = job
      )
      when valid_job_id(notification_id) and valid_job_id(subscription_id) do
    if expired?(job) do
      {:cancel, :push_delivery_expired}
    else
      handle_notification(notification_id, fn notification ->
        notification
        |> Impl.perform(subscription_id)
        |> delivery_result()
      end)
    end
  end

  def perform(%Job{}), do: :discard

  @impl Oban.Worker
  def timeout(_job), do: @delivery_timeout

  defp handle_notification(id, deliver) do
    case get_notification(id) do
      nil ->
        {:cancel, :notification_not_found}

      notification ->
        # A fresh child or replayed parent must not reset the original
        # notification's window. Ecto notification timestamps are UTC naive
        # datetimes; Oban job timestamps are UTC DateTime values.
        if expired?(notification) do
          {:cancel, :push_delivery_expired}
        else
          notification
          # The delivery implementation loads the current recipient itself;
          # a preload here would duplicate that lookup and cannot authorize it.
          |> Repo.preload(:activity)
          |> deliver.()
        end
    end
  end

  defp get_notification(id) do
    Repo.get(Notification, id)
  rescue
    Ecto.Query.CastError -> nil
    Ecto.CastError -> nil
  end

  defp expired?(%{inserted_at: %DateTime{} = inserted_at}) do
    DateTime.diff(DateTime.utc_now(), inserted_at, :second) > @maximum_delivery_age_seconds
  end

  defp expired?(%{inserted_at: %NaiveDateTime{} = inserted_at}) do
    NaiveDateTime.diff(NaiveDateTime.utc_now(), inserted_at, :second) >
      @maximum_delivery_age_seconds
  end

  defp expired?(_record), do: false

  defp delivery_result({:ok, [:ok]}), do: :ok
  defp delivery_result({:ok, []}), do: {:cancel, :subscription_not_available}
  defp delivery_result({:ok, [{:snooze, seconds}]}), do: {:snooze, seconds}
  defp delivery_result({:ok, [{:cancel, _reason} = result]}), do: result

  defp delivery_result({:ok, [{:error, {:http, status}} = result]})
       when status in [408, 425] or status >= 500,
       do: result

  defp delivery_result({:ok, [{:error, {:http, status}}]}), do: {:cancel, {:http, status}}
  defp delivery_result({:ok, [:error]}), do: {:error, :push_transport_failed}
  defp delivery_result({:error, :unknown_type}), do: {:cancel, :unknown_type}
  defp delivery_result(result), do: result
end

# end of web_pusher_worker.ex
