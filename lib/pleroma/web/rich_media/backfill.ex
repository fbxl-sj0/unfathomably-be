# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: backfill.ex
# Purpose: Persist fetched previews and publish fully cached updates.
# Responsibilities: Failure classification, cache warming and expiration jobs.
# Does not authorize posts or rewrite canonical preview URLs.

defmodule Pleroma.Web.RichMedia.Backfill do
  alias Pleroma.Web.RichMedia.Card
  alias Pleroma.Web.RichMedia.CardFields
  alias Pleroma.Web.RichMedia.Parser
  alias Pleroma.Web.RichMedia.Parser.TTL
  alias Pleroma.Workers.RichMediaWorker

  @callback run(map()) :: :ok | {:error, term()}

  @spec run(map()) :: :ok | {:error, term()}
  def run(%{"url" => url} = args) do
    with true <- CardFields.valid_url?(url),
         {:ok, fields} <- Parser.parse(url),
         {:ok, card} <- Card.create(url, fields) do
      # Stream rendering reads this cache. Publishing first can announce an old
      # preview even though the new fields have already committed to PostgreSQL.
      warm_cache(Card.url_to_hash(url), card)
      maybe_schedule_expiration(url, card.fields)
      maybe_update_stream(args)
      :ok
    else
      false ->
        {:error, :validate}

      {:error, type} = error
      when type in [:invalid_metadata, :body_too_large, :content_type, :validate, :get, :head] ->
        negative_cache(Card.url_to_hash(url))
        error

      {:error, _reason} = error ->
        error
    end
  end

  def run(_args), do: {:error, :validate}

  defp maybe_schedule_expiration(url, fields) do
    # A malformed expiration must not interrupt an otherwise valid preview.
    # Fractional Unix values use whole seconds; out-of-range values are ignored.
    with {:ok, ttl} when is_number(ttl) <- TTL.process(fields, url),
         {:ok, timestamp} <- DateTime.from_unix(trunc(ttl)) do
      %{"op" => "expire", "url" => url}
      |> RichMediaWorker.new(
        scheduled_at: timestamp,
        unique: [period: :infinity, keys: [:op, :url]]
      )
      |> Oban.insert()
    else
      _ -> :ok
    end
  end

  defp maybe_update_stream(%{"activity_id" => _activity_id, "stream" => false}), do: :noop

  defp maybe_update_stream(%{"activity_id" => activity_id, "stream" => true})
       when is_binary(activity_id) do
    update_stream(activity_id)
  end

  defp maybe_update_stream(%{"activity_id" => activity_id})
       when is_binary(activity_id) do
    update_stream(activity_id)
  end

  # Streamer.stream_out returns noop when unsupported activity type is requested to be streamed.
  # Do the same here for unwanted streaming
  defp maybe_update_stream(_), do: :noop

  defp update_stream(activity_id) do
    activity =
      activity_id
      |> Pleroma.Activity.get_by_id()
      |> Pleroma.Activity.normalize()

    implementation = stream_out_impl()
    implementation.stream_out(activity)
  end

  defp warm_cache(key, val) do
    provider = cache_provider()
    provider.put(:rich_media_cache, key, val)
  end

  defp negative_cache(key, ttl \\ :timer.minutes(15)) do
    provider = cache_provider()
    provider.put(:rich_media_cache, key, :error, expire: ttl)
  end

  defp cache_provider, do: Pleroma.Config.get([:cachex, :provider], Cachex)

  defp stream_out_impl do
    Pleroma.Config.get([__MODULE__, :stream_out], Pleroma.Web.ActivityPub.ActivityPub)
  end
end

# end of backfill.ex
