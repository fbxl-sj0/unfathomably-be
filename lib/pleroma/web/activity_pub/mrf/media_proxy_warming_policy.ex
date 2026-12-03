# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.MRF.MediaProxyWarmingPolicy do
  @moduledoc "Preloads any attachments in the MediaProxy cache by prefetching them"
  @behaviour Pleroma.Web.ActivityPub.MRF.Policy

  alias Pleroma.Web.MediaProxy
  alias Pleroma.Workers.MediaProxyWarmingWorker

  require Logger

  @impl true
  def history_awareness, do: :auto

  defp prefetch(url) when is_binary(url) do
    # Fetching only proxiable resources
    if MediaProxy.enabled?() and MediaProxy.url_proxiable?(url) do
      # MRF runs inside the activity transaction. Queue optional warming in
      # that transaction so a rejected activity rolls it back, and never hold
      # a database connection while waiting for a remote attachment body.
      case MediaProxyWarmingWorker.enqueue(url) do
        {:ok, _job} -> :ok
        {:error, _reason} -> Logger.warning("Could not queue media proxy warming")
      end
    end
  end

  defp prefetch(_url), do: :ok

  defp preload_object(%{"attachment" => attachments}) do
    attachments
    |> List.wrap()
    |> Enum.each(fn
      %{"type" => "Link"} ->
        # A nested Link URL is a destination, not a media resource. Probing it
        # as a thumbnail can send HEAD to an HTML page that does not support it.
        :ok

      %{"url" => url} = attachment when is_binary(url) ->
        if warmable_media?(attachment), do: prefetch(url)

      %{"url" => url} = attachment when is_list(url) ->
        url
        |> Enum.each(fn
          %{"href" => href} = resource ->
            if warmable_media?(attachment) and warmable_media?(resource) do
              prefetch(href)
            end

          x ->
            Logger.debug("Unhandled attachment URL object #{inspect(x)}")
        end)

      x ->
        Logger.debug("Unhandled attachment #{inspect(x)}")
    end)
  end

  defp preload_object(_object), do: :ok

  defp warmable_media?(%{"mediaType" => media_type}) when is_binary(media_type) do
    String.starts_with?(String.downcase(media_type), ["image/", "audio/", "video/"])
  end

  # Some peers omit mediaType on genuine attachments. Preserve their existing
  # warming behavior while excluding destinations with an explicit non-media type.
  defp warmable_media?(_resource), do: true

  defp preload_history(%{"formerRepresentations" => %{"orderedItems" => items}})
       when is_list(items) do
    Enum.each(items, &preload_object/1)
  end

  defp preload_history(_object), do: :ok

  defp preload(%{"object" => object}) when is_map(object) do
    preload_object(object)
    preload_history(object)
  end

  @impl true
  def filter(%{"type" => type, "object" => object} = activity)
      when type in ["Create", "Update"] and is_map(object) do
    preload(activity)

    {:ok, activity}
  end

  @impl true
  def filter(activity), do: {:ok, activity}

  @impl true
  def describe, do: {:ok, %{}}
end

# end of media_proxy_warming_policy.ex
