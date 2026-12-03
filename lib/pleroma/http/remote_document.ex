# Project: Unfathomably remote communications
# File: remote_document.ex
# Purpose: Apply one transport policy to federation and public provider documents.
# Responsibilities: Own request deadlines, redirects, response limits and decoding.
# Does not authorize actors, persist objects, select credentials or schedule delivery.
defmodule Pleroma.HTTP.RemoteDocument do
  @moduledoc false

  alias Pleroma.FederationStatus
  alias Pleroma.HTTP
  alias Pleroma.HTTP.DocumentBudget

  @maximum_body_bytes 8_388_608
  # A single response cannot exceed DocumentBudget's aggregate byte ceiling.
  @maximum_response_bytes 33_554_432
  @maximum_timeout 30_000

  def get(url, headers \\ [], options \\ []), do: request(:get, url, "", headers, options)

  def post(url, body, headers \\ [], options \\ []),
    do: request(:post, url, body, headers, options)

  def request(method, url, body, headers, options) do
    case Keyword.get(options, :document_budget) do
      nil ->
        # A provider search gets the same total deadline as an AP lookup.
        # Redirects and TLS fallback consume this owner rather than starting
        # another timeout or discarding bytes already received.
        DocumentBudget.run(
          &start_request(method, url, body, headers, options, &1),
          timeout: Keyword.get(options, :recv_timeout, @maximum_timeout)
        )

      budget ->
        # AP alternate discovery already owns a token. Keep it through every
        # signed request and negotiation attempt, without nesting workers.
        perform(method, url, body, headers, options, budget)
    end
  end

  defp start_request(method, url, body, headers, options, budget) do
    with :ok <- DocumentBudget.start(budget, url) do
      perform(method, url, body, headers, options, budget)
    end
  end

  def get_json(url, options \\ []) do
    with {:ok, %{status: 200, body: body}} when is_binary(body) <-
           get(url, [{"accept", "application/json"}], options) do
      Jason.decode(body)
    else
      _ -> {:error, :provider_unavailable}
    end
  end

  def get_html(url, options \\ []) do
    with {:ok, %{status: 200, body: body}} when is_binary(body) <-
           get(url, [{"accept", "text/html,application/xhtml+xml"}], options) do
      Floki.parse_document(body)
    else
      _ -> {:error, :provider_unavailable}
    end
  end

  def get_text(url, accept, options \\ []) do
    case get(url, [{"accept", accept}], options) do
      {:ok, %{status: 200, body: body}} when is_binary(body) -> {:ok, body}
      _ -> {:error, :provider_unavailable}
    end
  end

  def post_json(url, body, options \\ []) do
    headers = [{"accept", "application/json"}, {"content-type", "application/json"}]

    with {:ok, %{status: 200, body: body}} when is_binary(body) <-
           post(url, body, headers, options) do
      Jason.decode(body)
    else
      _ -> {:error, :provider_unavailable}
    end
  end

  defp perform(method, url, body, headers, options, budget) do
    {federation_policy?, options} = Keyword.pop(options, :federation_policy, false)
    federation_policy? = federation_policy? == true
    {signer, options} = Keyword.pop(options, :signer)

    redirect_options = [
      document_budget: budget,
      max_redirects: 20,
      signer: {__MODULE__, :resign, [signer, federation_policy?]}
    ]

    # A redirected POST could repeat an externally visible action. Public API
    # queries still use POST, but their caller must refresh an endpoint rather
    # than replay its body at a location supplied by the remote response.
    redirects =
      if method in [:get, :head] and Keyword.get(options, :redirects, true),
        do: [{Pleroma.Tesla.Middleware.FederationRedirect, redirect_options}],
        else: []

    middlewares = redirects ++ [{Pleroma.Tesla.Middleware.DocumentBudget, budget: budget}]

    adapter = Keyword.get(options, :adapter, [])

    maximum_bytes =
      case Keyword.get(adapter, :max_body) do
        bytes when is_integer(bytes) and bytes in 1..@maximum_response_bytes -> bytes
        _ -> @maximum_body_bytes
      end

    options =
      options
      |> Keyword.put(:public_only, true)
      |> Keyword.put(:document_budget, budget)
      |> Keyword.put(:follow_redirect, false)
      |> Keyword.put(:force_redirect, false)
      |> Keyword.put(:redirect_middleware, middlewares)
      |> Keyword.put(:adapter, Keyword.put(adapter, :max_body, maximum_bytes))

    with :ok <- check_federation_policy(url, federation_policy?),
         result <- HTTP.request(method, url, body, headers, options) do
      case result do
        {:ok, %{body: response_body}}
        when is_binary(response_body) and byte_size(response_body) > maximum_bytes ->
          {:error, :document_body_limit}

        result ->
          result
      end
    end
  end

  defp check_federation_policy(_url, false), do: :ok

  defp check_federation_policy(url, true) when is_binary(url) do
    with %URI{scheme: scheme, host: host} when scheme in ["http", "https"] and is_binary(host) <-
           URI.parse(url),
         false <- FederationStatus.defederated?(FederationStatus.for_host(host)) do
      :ok
    else
      _ -> {:error, :forbidden}
    end
  end

  defp check_federation_policy(_url, true), do: {:error, :forbidden}

  @doc false
  def resign(env, signer, federation_policy?) when is_boolean(federation_policy?) do
    with :ok <- check_federation_policy(env.url, federation_policy?) do
      resign(env, signer)
    end
  end

  def resign(_env, _signer, _federation_policy?), do: {:error, :invalid_signer}

  def resign(env, nil), do: {:ok, env}

  def resign(env, {module, function, arguments})
      when is_atom(module) and is_atom(function) and is_list(arguments),
      do: apply(module, function, [env | arguments])

  def resign(_env, _signer), do: {:error, :invalid_signer}
end

# end of remote_document.ex
