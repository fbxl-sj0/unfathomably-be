# Unfathomably BE
# -----------------------------------------------------------------------------
# File: webhook/notify_worker.ex
#
# Purpose:
#
#     Deliver administrator webhook events only after their database
#     transaction has committed.
#
# Responsibilities:
#
#     - carry bounded database identifiers through Oban
#     - re-check webhook enablement and event subscriptions before delivery
#     - load the committed account or report and delegate signed delivery
#
# This file intentionally does NOT contain:
#
#     - webhook configuration or secret storage
#     - retry policy for remote HTTP failures
#     - user-controlled webhook subscriptions

defmodule Pleroma.Webhook.NotifyWorker do
  use Oban.Worker, queue: :background, max_attempts: 1

  alias Pleroma.Activity
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Webhook
  alias Pleroma.Webhook.Notify

  # Accounts and activities use string Flake IDs; old rows may still expose
  # integers. Webhooks themselves retain ordinary positive integer keys.
  defguardp valid_object_id(id)
            when (is_integer(id) and id > 0) or
                   (is_binary(id) and byte_size(id) > 0 and byte_size(id) <= 64)

  @impl true
  def perform(%Oban.Job{
        args: %{
          "event" => "account.created",
          "webhook_id" => webhook_id,
          "user_id" => user_id
        }
      })
      when is_integer(webhook_id) and webhook_id > 0 and valid_object_id(user_id) do
    deliver(webhook_id, :"account.created", User, user_id)
  end

  @impl true
  def perform(%Oban.Job{
        args: %{
          "event" => "report.created",
          "webhook_id" => webhook_id,
          "activity_id" => activity_id
        }
      })
      when is_integer(webhook_id) and webhook_id > 0 and valid_object_id(activity_id) do
    deliver(webhook_id, :"report.created", Activity, activity_id)
  end

  @impl true
  def perform(%Oban.Job{}), do: {:cancel, :invalid_webhook_notification}

  defp deliver(webhook_id, event, schema, object_id) do
    case Ecto.Type.cast(schema.__schema__(:type, :id), object_id) do
      {:ok, object_id} -> deliver_validated(webhook_id, event, schema, object_id)
      :error -> {:cancel, :invalid_webhook_notification}
    end
  end

  defp deliver_validated(webhook_id, event, schema, object_id) do
    case Webhook.get(webhook_id) do
      %Webhook{enabled: true, events: events} = webhook ->
        if event in events do
          case Repo.get(schema, object_id) do
            nil -> :ok
            object -> Notify.deliver_event(webhook, event, object)
          end
        else
          :ok
        end

      _webhook ->
        :ok
    end
  end
end

# end of webhook/notify_worker.ex
