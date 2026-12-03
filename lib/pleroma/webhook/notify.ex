# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: webhook/notify.ex
# Queue administrator webhook deliveries and render/sign their event payloads.
# This module does not perform work in detached tasks or own retry policy.

defmodule Pleroma.Webhook.Notify do
  alias Phoenix.View
  alias Pleroma.Activity
  alias Pleroma.User
  alias Pleroma.Web.AdminAPI.Report
  alias Pleroma.Webhook
  alias Pleroma.Webhook.Diagnostics
  alias Pleroma.Webhook.NotifyWorker

  def trigger_webhooks(%Activity{id: activity_id}, :"report.created")
      when is_integer(activity_id) or is_binary(activity_id) do
    enqueue_webhooks(:"report.created", "activity_id", activity_id)
  end

  def trigger_webhooks(%User{id: user_id}, :"account.created")
      when is_integer(user_id) or is_binary(user_id) do
    enqueue_webhooks(:"account.created", "user_id", user_id)
  end

  def deliver_event(%Webhook{} = webhook, :"report.created", %Activity{} = activity) do
    deliver_limited(webhook, :"report.created", fn -> report_created(webhook, activity) end)
  end

  def deliver_event(%Webhook{} = webhook, :"account.created", %User{} = user) do
    deliver_limited(webhook, :"account.created", fn -> account_created(webhook, user) end)
  end

  defp enqueue_webhooks(type, object_key, object_id) do
    type
    |> Webhook.get_by_type()
    |> Enum.map(fn webhook ->
      args =
        %{"event" => Atom.to_string(type), "webhook_id" => webhook.id}
        |> Map.put(object_key, object_id)

      case args |> NotifyWorker.new() |> Oban.insert() do
        {:ok, job} ->
          {:ok, job}

        _failure ->
          Diagnostics.record(webhook.id, type, :job_enqueue_failed)
          {:error, :webhook_job_enqueue_failed}
      end
    end)
  end

  defp deliver_limited(webhook, type, callback) do
    result =
      ConcurrentLimiter.limit(Webhook.Notify, fn ->
        with_failure_boundary(webhook, type, callback)
        :ok
      end)

    if match?({:error, _reason}, result) do
      Diagnostics.record(webhook.id, type, :concurrency_limited)
    end

    :ok
  end

  defp report_created(%Webhook{} = webhook, %Activity{} = report) do
    object =
      View.render(
        Pleroma.Web.MastodonAPI.Admin.ReportView,
        "show.json",
        Report.extract_report_info(report)
      )

    deliver(webhook, object, :"report.created")
  end

  defp account_created(%Webhook{} = webhook, %User{} = user) do
    object =
      View.render(
        Pleroma.Web.MastodonAPI.Admin.AccountView,
        "show.json",
        user: user
      )

    deliver(webhook, object, :"account.created")
  end

  defp deliver(%Webhook{url: url} = webhook, object, type) do
    with {:ok, secret} <- Webhook.signing_secret(webhook) do
      body =
        View.render_to_string(Pleroma.Web.AdminAPI.WebhookView, "event.json",
          type: type,
          object: object
        )

      headers = [
        {"Content-Type", "application/json"},
        {"X-Hub-Signature", "sha256=#{signature(body, secret)}"}
      ]

      case Pleroma.HTTP.post(url, body, headers) do
        {:ok, %{status: status}} = response when status in 200..299 ->
          response

        failure ->
          delivery_failure(webhook, type, failure)
      end
    else
      {:error, _reason} ->
        delivery_failure(webhook, type, :signing_secret_unavailable)
    end
  end

  # Background workers must not dump exceptions containing the signed request,
  # report/account payload or secret-bearing destination URL into Logger.
  # Failures stay visible through finite diagnostics, without pretending that
  # this best-effort delivery path provides durable retries.
  defp with_failure_boundary(webhook, type, callback) do
    callback.()
  rescue
    _error -> delivery_failure(webhook, type, :delivery_exception)
  catch
    kind, _reason -> delivery_failure(webhook, type, {:delivery_failure, kind})
  end

  defp delivery_failure(webhook, type, failure) do
    Diagnostics.record(webhook.id, type, failure)
    {:error, :webhook_delivery_failed}
  end

  defp signature(body, secret) do
    :crypto.mac(:hmac, :sha256, secret, body) |> Base.encode16(case: :lower)
  end
end

# end of webhook/notify.ex
