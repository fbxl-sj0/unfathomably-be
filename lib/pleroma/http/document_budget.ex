# Project: Unfathomably outbound document resolution
# File: document_budget.ex
# Purpose: Own one finite budget across redirects, alternates and retries.
# Responsibilities: Per-resolution counters, visited URLs and caller lifetime.
# Does not perform HTTP, select signers or authorize document identities.
defmodule Pleroma.HTTP.DocumentBudget do
  @moduledoc """
  An explicit, process-owned document-resolution budget.

  The private ETS table is created inside an owned lookup worker. Transport
  callbacks execute serially in that worker; a token cannot be reused from a
  different process. ETS removes the table on worker death. No named table or
  process dictionary can share counters between unrelated document lookups.

  Terminating the BEAM worker bounds the caller and owned BEAM work; it is not
  a promise that a native operating-system resolver cancels pending work.
  """

  alias Pleroma.HTTP.BoundedLookup

  @enforce_keys [:owner, :table, :identity]
  defstruct [:owner, :table, :identity]

  @opaque t :: %__MODULE__{owner: pid(), table: :ets.tid(), identity: reference()}
  @maximum_hops 20
  # Twenty transitions allow 21 documents. Ninety-six physical requests leave
  # room for bounded signature/content negotiation and TLS compatibility.
  @maximum_requests 96
  @maximum_bytes 33_554_432
  @maximum_timeout 30_000
  # Reserve local time to cancel a Gun stream and release the lease before
  # the guardian kills its owner. Small document budgets keep most of their
  # original time for HTTP work.
  @maximum_transport_cleanup_ms 100
  @maximum_url_bytes 2048

  def run(fun, options \\ [])

  def run(fun, options) when is_function(fun, 1) and is_list(options) do
    with {:ok, limits} <- limits(options) do
      deadline = System.monotonic_time(:millisecond) + limits.timeout
      cleanup_ms = min(div(limits.timeout, 5), @maximum_transport_cleanup_ms)

      result =
        BoundedLookup.run(
          fn ->
            table = :ets.new(__MODULE__, [:set, :private])
            token = %__MODULE__{owner: self(), table: table, identity: make_ref()}

            state =
              Map.merge(limits, %{
                identity: token.identity,
                deadline: deadline,
                transport_deadline: deadline - cleanup_ms,
                hops: 0,
                requests: 0,
                bytes: 0,
                current_url: nil,
                visited: MapSet.new(),
                attempt_path: [],
                replay: []
              })

            :ets.insert(table, {:state, state})

            try do
              fun.(token)
            after
              :ets.delete(table)
            end
          end,
          limits.timeout
        )

      case result do
        {:ok, value} -> value
        {:error, :lookup_timeout} -> {:error, :timeout}
        _ -> {:error, :document_resolution_failed}
      end
    end
  end

  def run(_fun, _options), do: {:error, :invalid_document_budget}

  def start(token, url) do
    update(token, fn state ->
      with {:ok, normalized} <- normalize_url(url),
           true <- is_nil(state.current_url) do
        {:ok, %{state | current_url: normalized, visited: MapSet.new([normalized])}}
      else
        {:error, _} = error -> error
        _ -> {:error, :invalid_document_budget}
      end
    end)
  end

  # Generic HTTP requests have no document token. A configured budget
  # middleware, however, requires a valid token and never falls back to nil.
  def prepare_request(nil, _url), do: :ok

  def prepare_request(token, url) do
    update(token, fn state ->
      with {:ok, normalized} <- normalize_url(url),
           true <- normalized == state.current_url do
        {:ok, %{state | attempt_path: [normalized], replay: []}}
      else
        {:error, _} = error -> error
        _ -> {:error, :invalid_document_budget}
      end
    end)
  end

  def retry_request(nil), do: :ok

  def retry_request(token) do
    update(token, fn state ->
      case state.attempt_path do
        [first | rest] ->
          # A TLS retry may replay only the exact already-traversed prefix.
          # It cannot use that exception to revisit another URL or loop back
          # after reaching the failed target. Counters are never reset.
          {:ok, %{state | current_url: first, attempt_path: [first], replay: rest}}

        _ ->
          {:error, :invalid_document_budget}
      end
    end)
  end

  def follow(token, url) do
    update(token, fn state ->
      with {:ok, normalized} <- normalize_url(url) do
        replay? = match?([^normalized | _], state.replay)

        cond do
          state.hops >= state.max_hops ->
            {:error, :document_resolution_limit}

          MapSet.member?(state.visited, normalized) and not replay? ->
            {:error, :document_resolution_loop}

          true ->
            {:ok,
             %{
               state
               | hops: state.hops + 1,
                 current_url: normalized,
                 visited: MapSet.put(state.visited, normalized),
                 attempt_path: state.attempt_path ++ [normalized],
                 replay: if(replay?, do: tl(state.replay), else: [])
             }}
        end
      end
    end)
  end

  def request(token, url) do
    update(token, fn state ->
      with {:ok, normalized} <- normalize_url(url) do
        cond do
          normalized != state.current_url -> {:error, :invalid_document_budget}
          state.requests >= state.max_requests -> {:error, :document_request_limit}
          true -> {:ok, %{state | requests: state.requests + 1}}
        end
      end
    end)
  end

  def response(token, body) when is_binary(body) or is_nil(body) do
    bytes = if is_binary(body), do: byte_size(body), else: 0

    update(token, fn state ->
      if bytes > state.max_bytes - state.bytes,
        do: {:error, :document_body_limit},
        else: {:ok, %{state | bytes: state.bytes + bytes}}
    end)
  end

  def response(_token, _body), do: {:error, :document_body_limit}

  @doc false
  def transport_deadline(nil), do: {:ok, nil}

  def transport_deadline(token) do
    with {:ok, %{transport_deadline: deadline}} <- state(token) do
      if System.monotonic_time(:millisecond) < deadline,
        do: {:ok, deadline},
        else: {:error, :timeout}
    end
  end

  def current_url(token, fallback) do
    case state(token) do
      {:ok, %{current_url: url}} when is_binary(url) -> url
      _ -> fallback
    end
  end

  defp update(token, fun) do
    with {:ok, state} <- state(token),
         {:ok, next} <- fun.(state) do
      :ets.insert(token.table, {:state, next})
      :ok
    end
  end

  defp state(%__MODULE__{owner: owner, table: table, identity: identity})
       when owner == self() and is_reference(table) and is_reference(identity) do
    case :ets.lookup(table, :state) do
      [{:state, %{identity: ^identity} = state}] ->
        if System.monotonic_time(:millisecond) < state.deadline,
          do: {:ok, state},
          else: {:error, :timeout}

      _ ->
        {:error, :invalid_document_budget}
    end
  rescue
    ArgumentError -> {:error, :invalid_document_budget}
  end

  defp state(_token), do: {:error, :invalid_document_budget}

  defp normalize_url(url) when is_binary(url) and byte_size(url) in 1..@maximum_url_bytes do
    with true <- String.valid?(url),
         %URI{scheme: scheme, host: host, userinfo: nil} = uri
         when scheme in ["http", "https"] and is_binary(host) and host != "" <- URI.parse(url) do
      {:ok,
       uri |> Map.put(:host, String.downcase(host)) |> Map.put(:fragment, nil) |> URI.to_string()}
    else
      _ -> {:error, :invalid_address}
    end
  rescue
    _ -> {:error, :invalid_address}
  end

  defp normalize_url(_url), do: {:error, :invalid_address}

  defp limits(options) do
    values = %{
      timeout: Keyword.get(options, :timeout, @maximum_timeout),
      max_hops: Keyword.get(options, :max_hops, @maximum_hops),
      max_requests: Keyword.get(options, :max_requests, @maximum_requests),
      max_bytes: Keyword.get(options, :max_bytes, @maximum_bytes)
    }

    if is_integer(values.timeout) and values.timeout in 1..@maximum_timeout and
         is_integer(values.max_hops) and values.max_hops in 0..@maximum_hops and
         is_integer(values.max_requests) and values.max_requests in 1..@maximum_requests and
         is_integer(values.max_bytes) and values.max_bytes in 1..@maximum_bytes,
       do: {:ok, values},
       else: {:error, :invalid_document_budget}
  end
end

# end of document_budget.ex
