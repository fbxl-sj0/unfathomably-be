# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably outbound HTTP
# File: http.ex
# Purpose: Build requests with consistent transport and destination policy.
# Responsibilities: Apply middleware, pool limits and bounded TLS fallback.
# Does not resolve actors, interpret remote objects or authorize federation.
defmodule Pleroma.HTTP do
  @moduledoc """
    Wrapper for `Tesla.request/2`.
  """

  alias Pleroma.HTTP.AdapterHelper
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.HTTP.Onion
  alias Pleroma.HTTP.Request
  alias Pleroma.HTTP.RequestBuilder, as: Builder
  alias Tesla.Client
  alias Tesla.Env

  require Logger

  @type t :: __MODULE__
  @type method() :: :get | :post | :put | :delete | :head

  @doc """
  Performs GET request.

  See `Pleroma.HTTP.request/5`
  """
  @spec get(Request.url() | nil, Request.headers(), keyword()) ::
          nil | {:ok, Env.t()} | {:error, any()}
  def get(url, headers \\ [], options \\ [])
  def get(nil, _, _), do: nil
  def get(url, headers, options), do: request(:get, url, "", headers, options)

  @spec head(Request.url(), Request.headers(), keyword()) :: {:ok, Env.t()} | {:error, any()}
  def head(url, headers \\ [], options \\ []), do: request(:head, url, "", headers, options)

  @doc """
  Performs POST request.

  See `Pleroma.HTTP.request/5`
  """
  @spec post(Request.url(), Tesla.Env.body(), Request.headers(), keyword()) ::
          {:ok, Env.t()} | {:error, any()}
  def post(url, body, headers \\ [], options \\ []),
    do: request(:post, url, body, headers, options)

  @doc """
  Builds and performs http request.

  # Arguments:
  `method` - :get, :post, :put, :delete, :head
  `url` - full url
  `body` - request body
  `headers` - a keyworld list of headers, e.g. `[{"content-type", "text/plain"}]`
  `options` - custom, per-request middleware or adapter options

  # Returns:
  `{:ok, %Tesla.Env{}}` or `{:error, error}`

  """
  @spec request(method(), Request.url(), Tesla.Env.body(), Request.headers(), keyword()) ::
          {:ok, Env.t()} | {:error, any()}
  def request(method, url, body, headers, options) when is_binary(url) do
    uri = URI.parse(url)
    options = enforce_public_pool(options || [], uri)

    with :ok <- DocumentBudget.prepare_request(options[:document_budget], url),
         {:ok, options} <- Onion.route(uri, options) do
      adapter_opts = AdapterHelper.options(uri, options)
      adapter_opts = enforce_federation_response_limit(adapter_opts, options)

      adapter_opts =
        Pleroma.HTTP.TLSKeyBlocklist.protect_adapter_options(
          adapter_opts,
          Application.get_env(:tesla, :adapter)
        )

      options = put_in(options[:adapter], adapter_opts)
      params = options[:params] || []
      request = build_request(method, headers, options, url, body, params)

      adapter = Application.get_env(:tesla, :adapter)
      extra_middleware = options[:tesla_middleware] || []

      redirect_middleware =
        options
        |> Keyword.get(:redirect_middleware, Pleroma.HTTP.FollowRedirects)
        |> List.wrap()
        |> add_request_policy_middleware(options)

      client =
        Tesla.client(
          adapter_middlewares(adapter, redirect_middleware, extra_middleware),
          protected_adapter(adapter, options)
        )

      result =
        maybe_limit(
          fn ->
            request(client, request)
          end,
          adapter,
          adapter_opts
        )

      maybe_retry_tls_compatibility(
        result,
        adapter,
        method,
        request,
        adapter_opts,
        redirect_middleware,
        extra_middleware,
        uri
      )
    end
  end

  defp protected_adapter(Tesla.Adapter.Hackney, options) do
    if options[:public_only] == true,
      do: Pleroma.HTTP.Adapter.Hackney,
      else: Tesla.Adapter.Hackney
  end

  defp protected_adapter({Tesla.Adapter.Hackney, adapter_options} = adapter, options) do
    if options[:public_only] == true,
      do: {Pleroma.HTTP.Adapter.Hackney, adapter_options},
      else: adapter
  end

  defp protected_adapter(Tesla.Adapter.Finch, options) do
    if options[:public_only] == true,
      do: Pleroma.HTTP.Adapter.Finch,
      else: Tesla.Adapter.Finch
  end

  defp protected_adapter({Tesla.Adapter.Finch, adapter_options} = adapter, options) do
    if options[:public_only] == true,
      do: {Pleroma.HTTP.Adapter.Finch, adapter_options},
      else: adapter
  end

  defp protected_adapter(adapter, _options), do: adapter

  @maximum_federation_response_bytes 16 * 1024 * 1024

  defp enforce_public_pool(options, uri) do
    # AdapterHelper selects :federation when no pool is specified. Apply the
    # same policy here, before middleware is built, so implicit federation
    # requests and media fetches cannot reach private redirect targets.
    private_test_peers =
      System.get_env("UNFATHOMABLY_TEST_PRIVATE_FEDERATION_PEERS", "")
      |> String.split(",", trim: true)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    private_test_peer_origins =
      System.get_env("UNFATHOMABLY_TEST_PRIVATE_FEDERATION_PEER_ORIGINS", "")
      |> String.split(",", trim: true)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    Pleroma.HTTP.PublicPoolPolicy.enforce(
      options,
      uri,
      System.get_env("MIX_ENV"),
      private_test_peers ++ private_test_peer_origins
    )
  end

  defp enforce_federation_response_limit(adapter_opts, options) do
    pool = Keyword.get(options, :pool) || :federation

    if pool == :federation and Keyword.get(adapter_opts, :response) != :stream do
      requested_limit = Keyword.get(adapter_opts, :max_body)

      maximum_bytes =
        if is_integer(requested_limit) and requested_limit >= 0 do
          min(requested_limit, @maximum_federation_response_bytes)
        else
          @maximum_federation_response_bytes
        end

      Keyword.put(adapter_opts, :max_body, maximum_bytes)
    else
      adapter_opts
    end
  end

  defp add_request_policy_middleware(middlewares, options) do
    # Validate proxy routing even for trusted pools and when redirect following
    # is disabled. Invalid operator configuration must never select direct I/O.
    middlewares = middlewares ++ [Pleroma.HTTP.ProxyPolicy]

    if Keyword.get(options, :public_only, false) do
      middlewares ++
        [Pleroma.Tesla.Middleware.PublicAddress, Pleroma.Tesla.Middleware.RemoteCooldown]
    else
      middlewares
    end
  end

  @spec request(Client.t(), keyword()) :: {:ok, Env.t()} | {:error, any()}
  def request(client, request) do
    try do
      case Tesla.request(client, request) do
        # Hackney returns the bytes received before a premature close.
        # Keep the transport error without retaining an incomplete remote body.
        {:error, {:closed, partial}} when is_binary(partial) -> {:error, :closed}
        result -> result
      end
    rescue
      error ->
        {:error, error}
    catch
      kind, reason ->
        {:error, {kind, reason}}
    end
  end

  defp build_request(method, headers, options, url, body, params) do
    Builder.new()
    |> Builder.method(method)
    |> Builder.headers(headers)
    |> Builder.opts(options)
    |> Builder.url(url)
    |> Builder.add_param(:body, :body, body)
    |> Builder.add_param(:query, :query, params)
    |> Builder.convert_to_keyword()
  end

  @prefix Pleroma.Gun.ConnectionPool
  @missing_limiter {__MODULE__, :missing_limiter}
  defp maybe_limit(fun, Tesla.Adapter.Gun, opts) do
    limiter = :"#{@prefix}.#{opts[:pool] || :default}"
    limiter_key = Module.concat(ConcurrentLimiter, limiter)

    # Gun's limiter and connection pools are supervised together in the full
    # application. Short-lived release and maintenance tasks may intentionally
    # omit those children while still loading the Gun adapter configuration.
    # Refuse the request before invoking the adapter rather than crashing,
    # bypassing the concurrency limit, or risking a replay after an exception.
    case :persistent_term.get(limiter_key, @missing_limiter) do
      {ConcurrentLimiter, _, _, _, _, _} ->
        ConcurrentLimiter.limit(limiter, fun)

      _ ->
        {:error, :http_pool_not_started}
    end
  end

  defp maybe_limit(fun, _, _) do
    fun.()
  end

  defp maybe_retry_tls_compatibility(
         {:error, {:tls_alert, {:handshake_failure, _detail}}},
         Tesla.Adapter.Gun,
         method,
         request,
         adapter_opts,
         redirect_middleware,
         extra_middleware,
         %URI{host: host}
       )
       when method in [:get, :head] do
    Logger.info("Retrying HTTP #{method} to #{host} with the TLS 1.2 compatibility pool")

    fallback_adapter = Tesla.Adapter.Gun

    fallback_opts =
      adapter_opts
      |> Keyword.put(:tls_opts, versions: [:"tlsv1.2"])
      |> Keyword.put(:tls_compatibility, :tls12)

    fallback_request = put_in(request, [:opts, :adapter], fallback_opts)

    fallback_client =
      Tesla.client(
        adapter_middlewares(fallback_adapter, redirect_middleware, extra_middleware),
        fallback_adapter
      )

    # TLS fallback can replay only this request's already-visited prefix.
    # Its requests, redirect hops and bytes remain charged to the same owner.
    with :ok <- DocumentBudget.retry_request(request[:opts][:document_budget]) do
      maybe_limit(
        fn -> request(fallback_client, fallback_request) end,
        fallback_adapter,
        fallback_opts
      )
    end
  end

  defp maybe_retry_tls_compatibility(
         result,
         _adapter,
         _method,
         _request,
         _adapter_opts,
         _redirect_middleware,
         _extra_middleware,
         _uri
       ),
       do: result

  defp adapter_middlewares(Tesla.Adapter.Gun, redirect_middleware, extra_middleware) do
    List.wrap(redirect_middleware) ++
      [Pleroma.Tesla.Middleware.ConnectionPool] ++
      extra_middleware ++
      [Pleroma.HTTP.RedirectCredentials, Pleroma.Tesla.Middleware.MaxBody]
  end

  defp adapter_middlewares(adapter, redirect_middleware, extra_middleware)
       when adapter in [Tesla.Adapter.Finch, Pleroma.HTTP.Adapter.Finch] do
    adapter_middlewares({adapter, []}, redirect_middleware, extra_middleware)
  end

  defp adapter_middlewares({adapter, _}, redirect_middleware, extra_middleware)
       when adapter in [Tesla.Adapter.Finch, Pleroma.HTTP.Adapter.Finch] do
    List.wrap(redirect_middleware) ++
      extra_middleware ++ [Pleroma.HTTP.RedirectCredentials, Pleroma.Tesla.Middleware.MaxBody]
  end

  defp adapter_middlewares(_, redirect_middleware, extra_middleware) do
    # Hackney disables its native redirects for public-only requests so each
    # hop is checked here. Dropping this stack in production also drops the
    # initial address guard and leaves legitimate redirects unfinished.
    List.wrap(redirect_middleware) ++
      extra_middleware ++ [Pleroma.HTTP.RedirectCredentials, Pleroma.Tesla.Middleware.MaxBody]
  end
end

# end of http.ex
