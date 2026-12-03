# Unfathomably: optional media cache warming.
# File: media_proxy_warming_worker.ex
# Fetches proxied attachments after commit with bounded resources and deduplication.
# Does not validate activities, bypass media policy, or publish federated content.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.MediaProxyWarmingWorker do
  @moduledoc "Warms media outside federation transactions, without retry amplification."

  alias Pleroma.HTTP
  alias Pleroma.Web.MediaProxy

  # Warming is optional. Bound preview generation and limit buffered bodies to
  # 8 MiB. A preview redirect means there is no thumbnail to warm; following
  # it would download the original media and close large streams early.
  @request_timeout 20_000
  @max_body 8 * 1024 * 1024
  # Optional previews lose their value after a day in the queue. Never turn an
  # old backlog into a new wave of remote downloads after capacity recovers.
  @max_queue_age_seconds 24 * 60 * 60

  use Oban.Worker,
    queue: :media_warming,
    priority: 3,
    max_attempts: 1,
    unique: [
      period: 300,
      keys: [:url],
      states: [:available, :scheduled, :executing, :retryable, :suspended, :completed, :cancelled]
    ]

  def enqueue(url) do
    %{"url" => url}
    |> new()
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"url" => url}, inserted_at: inserted_at}) when is_binary(url) do
    if inserted_at && DateTime.diff(DateTime.utc_now(), inserted_at) >= @max_queue_age_seconds do
      {:cancel, :stale_warming}
    else
      warm(url)
    end
  end

  def perform(%Oban.Job{}), do: {:cancel, :invalid_url}

  defp warm(url) do
    if MediaProxy.enabled?() and MediaProxy.url_proxiable?(url) do
      # Keep configured transport/proxy options, but do not follow a preview
      # redirect into the original attachment. The timeout includes pool
      # acquisition and the preview response body.
      options =
        Pleroma.Config.get([:media_proxy, :proxy_opts, :http], [])
        |> Keyword.drop([:follow_redirect, :force_redirect])
        |> Keyword.merge(
          pool: :media,
          recv_timeout: 10_000,
          max_body: @max_body,
          follow_redirect: false,
          redirect_middleware: [{Tesla.Middleware.Timeout, timeout: @request_timeout}]
        )

      case HTTP.get(MediaProxy.preview_url(url), [], options) do
        {:ok, %Tesla.Env{status: status}} when status in 200..299 or status == 304 ->
          :ok

        {:ok, %Tesla.Env{status: 301} = response} ->
          if Tesla.get_header(response, "location") == MediaProxy.url(url),
            do: :ok,
            else: {:cancel, {:unexpected_redirect, 301}}

        {:ok, %Tesla.Env{status: status}} ->
          {:cancel, {:http, status}}

        {:error, reason} ->
          {:cancel, reason}
      end
    else
      :ok
    end
  end

  @impl Oban.Worker
  def timeout(_job), do: @request_timeout + 5_000
end

# end of media_proxy_warming_worker.ex
