# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: rich_media_worker.ex
# Purpose: Run unique preview backfills and expiration work.
# Responsibilities: Terminal metadata cancellation and retryable error returns.
# Does not fetch metadata directly or emit user-authored activities.

defmodule Pleroma.Workers.RichMediaWorker do
  alias Pleroma.Config
  alias Pleroma.Web.RichMedia.Backfill
  alias Pleroma.Web.RichMedia.Card

  @negative_cache_ttl :timer.minutes(15)

  use Oban.Worker,
    queue: :background,
    max_attempts: 3,
    unique: [
      period: @negative_cache_ttl,
      states: [
        :scheduled,
        :available,
        :executing,
        :retryable,
        :suspended,
        :completed,
        :cancelled,
        :discarded
      ],
      keys: [:op, :url]
    ]

  @impl Oban.Worker
  def perform(%Job{args: %{"op" => "expire", "url" => url} = _args}) when is_binary(url) do
    Card.delete(url)
  end

  def perform(%Job{args: %{"op" => "backfill", "url" => url} = args}) when is_binary(url) do
    case Backfill.run(args) do
      :ok ->
        :ok

      {:error, type}
      when type in [:invalid_metadata, :body_too_large, :content_type, :validate, :get, :head] ->
        {:cancel, type}

      {:error, _reason} = error ->
        error
    end
  end

  def perform(%Job{}), do: {:cancel, :bad_request}

  @impl Oban.Worker
  def timeout(_job) do
    Config.get([:rich_media, :timeout], 5_000) * 3 + :timer.seconds(2)
  end
end

# end of rich_media_worker.ex
