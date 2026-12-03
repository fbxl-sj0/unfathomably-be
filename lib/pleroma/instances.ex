# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Instances do
  @moduledoc "Instances context."

  alias Pleroma.Instances.Instance

  @default_dormant_instance_timeout_days 183

  def filter_reachable(urls_or_hosts), do: Instance.filter_reachable(urls_or_hosts)

  def reachable?(url_or_host), do: Instance.reachable?(url_or_host)

  def dormant?(url_or_host), do: Instance.dormant?(url_or_host)

  def any_dormant?, do: Instance.any_dormant?()

  def set_reachable(url_or_host), do: Instance.set_reachable(url_or_host)

  def set_unreachable(url_or_host, unreachable_since \\ nil),
    do: Instance.set_unreachable(url_or_host, unreachable_since)

  def record_success(url_or_host, opts \\ []), do: Instance.record_success(url_or_host, opts)

  def record_failure(url_or_host, reason \\ :failure, opts \\ []),
    do: Instance.record_failure(url_or_host, reason, opts)

  def record_redirect(url_or_host, target, opts \\ []),
    do: Instance.record_redirect(url_or_host, target, opts)

  def record_gone(url_or_host, opts \\ []), do: Instance.record_gone(url_or_host, opts)

  def record_delivery_success(url, opts \\ []), do: Instance.record_delivery_success(url, opts)

  def record_delivery_response(url, status, opts \\ []),
    do: Instance.record_delivery_response(url, status, opts)

  def record_delivery_inbound(url, opts \\ []), do: Instance.record_delivery_inbound(url, opts)

  def reset_delivery_circuit(url_or_host, opts \\ []),
    do: Instance.reset_delivery_circuit(url_or_host, opts)

  def record_delivery_failure(url, reason \\ :failure, opts \\ []),
    do: Instance.record_delivery_failure(url, reason, opts)

  def delivery_backoff_seconds(url_or_host),
    do: Instance.delivery_backoff_seconds(url_or_host)

  def delivery_circuit_status(url_or_host),
    do: Instance.delivery_circuit_status(url_or_host)

  def get_consistently_unreachable, do: Instance.get_consistently_unreachable()

  def set_consistently_unreachable(url_or_host),
    do: set_unreachable(url_or_host, reachability_datetime_threshold())

  def reachability_datetime_threshold do
    federation_reachability_timeout_days =
      Pleroma.Config.get([:instance, :federation_reachability_timeout_days], 0)

    if federation_reachability_timeout_days > 0 do
      NaiveDateTime.add(
        NaiveDateTime.utc_now(),
        -federation_reachability_timeout_days * 24 * 3600,
        :second
      )
    else
      ~N[0000-01-01 00:00:00]
    end
  end

  def dormant_datetime_threshold do
    dormant_instance_timeout_days =
      Pleroma.Config.get(
        [:instance, :dormant_instance_timeout_days],
        @default_dormant_instance_timeout_days
      )

    if dormant_instance_timeout_days > 0 do
      NaiveDateTime.add(
        NaiveDateTime.utc_now(),
        -dormant_instance_timeout_days * 24 * 3600,
        :second
      )
    else
      ~N[0000-01-01 00:00:00]
    end
  end

  def host(url_or_host) when is_binary(url_or_host) do
    host =
      if url_or_host =~ ~r/^https?:\/\//i do
        url_or_host
        |> URI.parse()
        |> Map.get(:host)
      else
        url_or_host
      end

    normalize_host(host)
  rescue
    URI.Error -> nil
  end

  defp normalize_host(host) when is_binary(host) do
    host =
      host
      |> String.downcase()
      |> String.trim_trailing(".")

    cond do
      host == "" -> nil
      String.contains?(host, ["%", "/", "?", "#", " "]) -> nil
      true -> host
    end
  end

  defp normalize_host(_), do: nil
end
