# Project: Unfathomably request protection
# File: rate_limiter.ex
# Purpose: Enforce bounded request buckets using their actual caller identity.
# Responsibilities: Counter ownership, expiry and explicit throttled responses.
# Does not authenticate users or establish trust in forwarded client headers.
# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.RateLimiter do
  @moduledoc """

  ## Configuration

  A keyword list of rate limiters where a key is a limiter name and value is the limiter configuration.
  The basic configuration is a tuple where:

  * The first element: `scale` (Integer). The time scale in milliseconds.
  * The second element: `limit` (Integer). How many requests to limit in the time scale provided.

  It is also possible to have different limits for unauthenticated and authenticated users: the keyword value must be a
  list of two tuples where the first one is a config for unauthenticated users and the second one is for authenticated.

  To disable a limiter set its value to `nil`.

  ### Example

      config :pleroma, :rate_limit,
        one: {1000, 10},
        two: [{10_000, 10}, {10_000, 50}],
        foobar: nil

  Here we have three limiters:

  * `one` which is not over 10req/1s
  * `two` which has two limits: 10req/10s for unauthenticated users and 50req/10s for authenticated users
  * `foobar` which is disabled

  ## Usage

  AllowedSyntax:

      plug(Pleroma.Web.Plugs.RateLimiter, name: :limiter_name)
      plug(Pleroma.Web.Plugs.RateLimiter, options)   # :name is a required option

  Allowed options:

      * `name` required, always used to fetch the limit values from the config
      * `bucket_name` overrides name for counting purposes (e.g. to have a separate limit for a set of actions)
      * `params` appends values of specified request params (e.g. ["id"]) to bucket name
      * `identity: :params` keys a bucket only by the selected normalized params

  A bucket is charged once on the returned connection, even if a later plug
  checks it again. Separate HTTP connections still consume separate credits.
  Caller-bound limit headers use private, non-storable responses. Cachex
  preserves the first insertion's expiry when updating the counter.

  Inside a controller:

      plug(Pleroma.Web.Plugs.RateLimiter, [name: :one] when action == :one)
      plug(Pleroma.Web.Plugs.RateLimiter, [name: :two] when action in [:two, :three])

      plug(
        Pleroma.Web.Plugs.RateLimiter,
        [name: :status_id_action, bucket_name: "status_id_action:fav_unfav", params: ["id"]]
        when action in ~w(fav_status unfav_status)a
      )

  or inside a router pipeline:

      pipeline :api do
        ...
        plug(Pleroma.Web.Plugs.RateLimiter, name: :one)
        ...
      end
  """
  import Pleroma.Web.TranslationHelpers
  import Plug.Conn

  alias Pleroma.Config
  alias Pleroma.Config.Holder
  alias Pleroma.EctoType.Config.RateLimit
  alias Pleroma.User
  alias Pleroma.Web.Plugs.RateLimiter.LimiterSupervisor

  require Logger

  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)

  @doc false
  def init(plug_opts) do
    plug_opts
  end

  def call(conn, plug_opts) do
    action_settings = action_settings(plug_opts)
    handle(conn, action_settings)
  end

  defp handle(conn, nil), do: conn

  defp handle(conn, action_settings) do
    if disabled?(conn, action_settings.opts) do
      warn_disabled_once()
      conn
    else
      action_settings = incorporate_conn_info(action_settings, conn)

      # Private connection state belongs to one server request, not its
      # caller's parameters or a process-wide permission callback cache.
      # Bind the receipt to the actual counter and configured policy so
      # changing account, target, bucket or limits cannot reuse its credit.
      request_key =
        {make_bucket_name(action_settings), make_key_name(action_settings),
         action_settings.limits}

      counters = Map.get(conn.private, :pleroma_rate_limiter, %{})

      result =
        case Map.fetch(counters, request_key) do
          {:ok, count} -> {:ok, count}
          :error -> check_rate(action_settings)
        end

      case result do
        {:ok, count} ->
          conn
          |> put_private(:pleroma_rate_limiter, Map.put(counters, request_key, count))
          |> put_limit_headers(action_settings, count)

        {:error, count} ->
          # Both headers describe one expiry snapshot, even across a second boundary.
          reset = retry_after_seconds(action_settings)

          conn
          |> put_limit_headers(action_settings, count, reset)
          |> put_resp_header("retry-after", reset)
          |> render_throttled_error()
      end
    end
  end

  def disabled?(conn, plug_opts \\ []) do
    # Account and parameter buckets do not use an IP address as their key.
    # Missing proxy metadata must not turn off those independent protections.
    if independent_identity?(conn, plug_opts) do
      false
    else
      if Map.has_key?(conn.assigns, :remote_ip_found),
        do: !conn.assigns.remote_ip_found,
        else: false
    end
  end

  defp independent_identity?(%{assigns: %{user: %User{id: user_id}}}, _plug_opts)
       when is_binary(user_id) and user_id != "",
       do: true

  defp independent_identity?(_conn, plug_opts), do: Keyword.get(plug_opts, :identity) == :params

  @disabled_warned_key {__MODULE__, :disabled_warned}

  defp warn_disabled_once do
    if Config.get(:env) == :prod and not :persistent_term.get(@disabled_warned_key, false) do
      :persistent_term.put(@disabled_warned_key, true)

      Logger.warning(
        "Rate limiter disabled due to forwarded IP not being found. Please ensure your reverse proxy is providing the X-Forwarded-For header or disable the RemoteIP plug/rate limiter."
      )
    end
  end

  @inspect_bucket_not_found {:error, :not_found}

  def inspect_bucket(conn, bucket_name_root, plug_opts) do
    with %{name: _} = action_settings <- action_settings(plug_opts) do
      action_settings = incorporate_conn_info(action_settings, conn)
      bucket_name = make_bucket_name(%{action_settings | name: bucket_name_root})
      key_name = make_key_name(action_settings)
      limit = get_limits(action_settings)

      case @cachex.get(bucket_name, key_name) do
        {:error, :no_cache} ->
          @inspect_bucket_not_found

        {:ok, nil} ->
          {0, limit}

        {:ok, value} ->
          {value, limit - value}
      end
    else
      _ -> @inspect_bucket_not_found
    end
  end

  def action_settings(plug_opts) do
    with limiter_name when is_atom(limiter_name) <- plug_opts[:name],
         {:ok, limits} <- fetch_and_normalize_limits(limiter_name) do
      bucket_name_root = Keyword.get(plug_opts, :bucket_name, limiter_name)

      %{
        name: bucket_name_root,
        limits: limits,
        opts: plug_opts
      }
    else
      :disabled -> nil
    end
  end

  defp fetch_and_normalize_limits(limiter_name) do
    limits = Config.get([:rate_limit, limiter_name])

    case normalize_limits(limits) do
      {:ok, limits} ->
        {:ok, limits}

      :disabled ->
        :disabled

      :error ->
        default_limits =
          :pleroma
          |> Holder.default_config(:rate_limit)
          |> get_default_limits(limiter_name)

        case normalize_limits(default_limits) do
          {:ok, normalized_limits} ->
            warn_invalid_limits_once(limiter_name, limits)
            {:ok, normalized_limits}

          _ ->
            warn_invalid_limits_once(limiter_name, limits)
            :disabled
        end
    end
  end

  defp get_default_limits(%{} = rate_limit, limiter_name), do: Map.get(rate_limit, limiter_name)

  defp get_default_limits(rate_limit, limiter_name) when is_list(rate_limit) do
    if Keyword.keyword?(rate_limit) do
      Keyword.get(rate_limit, limiter_name)
    else
      nil
    end
  end

  defp get_default_limits(_, _), do: nil

  @invalid_limits_warned_key {__MODULE__, :invalid_limits_warned}

  defp warn_invalid_limits_once(limiter_name, limits) do
    warned = :persistent_term.get(@invalid_limits_warned_key, MapSet.new())

    if MapSet.member?(warned, limiter_name) do
      :ok
    else
      :persistent_term.put(@invalid_limits_warned_key, MapSet.put(warned, limiter_name))

      Logger.warning(
        "Invalid rate limiter config for #{inspect(limiter_name)}: #{inspect(limits)}. Falling back to defaults or disabling this limiter."
      )
    end
  end

  defp normalize_limits(nil), do: :disabled

  defp normalize_limits(limits) do
    case RateLimit.cast(limits) do
      {:ok, normalized_limits} -> {:ok, normalized_limits}
      :error -> :error
    end
  end

  defp check_rate(action_settings) do
    bucket_name = make_bucket_name(action_settings)
    key_name = make_key_name(action_settings)
    limit = get_limits(action_settings)

    case @cachex.get_and_update(bucket_name, key_name, &increment_value(&1, limit)) do
      {:commit, value} ->
        {:ok, value}

      {:ignore, value} ->
        {:error, value}

      {:error, :no_cache} ->
        initialize_buckets!(action_settings)
        check_rate(action_settings)
    end
  end

  defp increment_value(nil, _limit), do: {:commit, 1}

  defp increment_value(val, limit) when val >= limit, do: {:ignore, val}

  defp increment_value(val, _limit), do: {:commit, val + 1}

  defp incorporate_conn_info(action_settings, %{
         assigns: %{user: %User{id: user_id}},
         params: params
       })
       when is_binary(user_id) and user_id != "" do
    Map.merge(action_settings, %{
      mode: :user,
      conn_params: params,
      conn_info: "#{user_id}"
    })
  end

  defp incorporate_conn_info(action_settings, %{params: params} = conn) do
    # Parameter-only buckets do not consume the client IP. This also keeps
    # them usable when a proxy has not supplied trusted address metadata.
    conn_info =
      if Keyword.get(action_settings.opts, :identity) == :params,
        do: "",
        else: "#{ip(conn)}"

    Map.merge(action_settings, %{
      mode: :anon,
      conn_params: params,
      conn_info: conn_info
    })
  end

  defp ip(%{remote_ip: remote_ip}) do
    remote_ip
    |> Tuple.to_list()
    |> Enum.join(".")
  end

  defp render_throttled_error(conn) do
    conn
    |> render_error(:too_many_requests, "Throttled")
    |> halt()
  end

  defp put_limit_headers(conn, action_settings, count) do
    put_limit_headers(conn, action_settings, count, retry_after_seconds(action_settings))
  end

  defp put_limit_headers(conn, action_settings, count, reset) do
    limit = get_limits(action_settings)
    remaining = max(limit - count, 0)

    conn
    |> put_resp_header("ratelimit-limit", Integer.to_string(limit))
    |> put_resp_header("ratelimit-remaining", Integer.to_string(remaining))
    |> put_resp_header("ratelimit-reset", reset)
    |> put_resp_header("cache-control", "private, no-store")
  end

  # Cachex reports a bucket's remaining lifetime in milliseconds. A refused
  # request may race its expiry, in which case retrying after one second is
  # safer than telling the caller to wait another full window.
  defp retry_after_seconds(action_settings) do
    bucket_name = make_bucket_name(action_settings)
    key_name = make_key_name(action_settings)

    case Cachex.ttl(bucket_name, key_name) do
      {:ok, ttl_ms} when is_integer(ttl_ms) and ttl_ms > 0 ->
        ttl_ms
        |> Kernel.+(999)
        |> div(1_000)
        |> Integer.to_string()

      _ ->
        "1"
    end
  end

  defp make_key_name(action_settings) do
    if Keyword.get(action_settings.opts, :identity) == :params do
      params = selected_params(action_settings)
      digest = Base.url_encode64(:crypto.hash(:sha256, params), padding: false)

      "params:#{digest}"
    else
      ""
      |> attach_selected_params(action_settings)
      |> attach_identity(action_settings)
    end
  end

  defp get_scale(_, {scale, _}), do: scale

  defp get_scale(:anon, [{scale, _}, {_, _}]), do: scale

  defp get_scale(:user, [{_, _}, {scale, _}]), do: scale

  defp get_limits(%{limits: {_scale, limit}}), do: limit

  defp get_limits(%{mode: :user, limits: [_, {_, limit}]}), do: limit

  defp get_limits(%{limits: [{_, limit}, _]}), do: limit

  defp make_bucket_name(%{mode: :user, name: bucket_name_root}),
    do: user_bucket_name(bucket_name_root)

  defp make_bucket_name(%{mode: :anon, name: bucket_name_root}),
    do: anon_bucket_name(bucket_name_root)

  defp attach_selected_params(input, %{conn_params: conn_params, opts: plug_opts}) do
    params_string = selected_params(%{conn_params: conn_params, opts: plug_opts})

    [input, params_string]
    |> Enum.join(":")
    |> String.replace_leading(":", "")
  end

  defp selected_params(%{conn_params: conn_params, opts: plug_opts}) do
    plug_opts
    |> Keyword.get(:params, [])
    |> Enum.sort()
    |> Enum.map_join(":", fn key ->
      conn_params
      |> Map.get(key)
      |> normalize_selected_param()
    end)
  end

  defp normalize_selected_param(value) when is_binary(value) do
    value
    |> String.trim()
    |> String.downcase()
  end

  defp normalize_selected_param(value) when is_number(value), do: to_string(value)

  # Unexpected structured parameters share one bucket instead of raising before throttling.
  defp normalize_selected_param(_value), do: ""

  defp initialize_buckets!(%{name: name, limits: limits}) do
    {:ok, _pid} =
      LimiterSupervisor.add_or_return_limiter(anon_bucket_name(name), get_scale(:anon, limits))

    {:ok, _pid} =
      LimiterSupervisor.add_or_return_limiter(user_bucket_name(name), get_scale(:user, limits))

    :ok
  end

  defp attach_identity(base, %{mode: :user, conn_info: conn_info}),
    do: "user:#{base}:#{conn_info}"

  defp attach_identity(base, %{mode: :anon, conn_info: conn_info}),
    do: "ip:#{base}:#{conn_info}"

  defp user_bucket_name(bucket_name_root), do: "user:#{bucket_name_root}" |> String.to_atom()
  defp anon_bucket_name(bucket_name_root), do: "anon:#{bucket_name_root}" |> String.to_atom()
end

# end of rate_limiter.ex
