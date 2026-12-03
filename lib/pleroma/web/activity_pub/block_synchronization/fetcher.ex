# Project: Unfathomably block synchronization
# File: fetcher.ex
# Purpose: Fetch a complete peer collection within one signed document budget.
# Responsibilities: Scoped pagination, own-digest consistency and bounded partial progress.
# This file does not mutate relationships, resolve actors or trust a header digest.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.Fetcher do
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.HTTP.RemoteDocument
  alias Pleroma.HTTP.SignatureAuthenticationFailure
  alias Pleroma.HTTP.SignatureNegotiation
  alias Pleroma.Signature
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.ActivityPub.InternalFetchActor
  alias Pleroma.Web.Endpoint

  require Pleroma.Constants

  @maximum_pages 20
  @maximum_body_bytes 8_388_608
  @maximum_bytes 16_777_216
  @collection_types ~w(Collection OrderedCollection CollectionPage OrderedCollectionPage)
  @digest_names [
    "blockSynchronizationDigest",
    "https://w3id.org/fep/070c#blockSynchronizationDigest"
  ]

  def fetch(url, peer, options \\ []) do
    with true <- is_list(options) and Keyword.keyword?(options),
         true <- Policy.receiving_from?(peer),
         {:ok, url} <- reference_url(url, peer, peer, false),
         {:ok, maximum_items} <- Policy.max_items(),
         {:ok, limits} <- limits(options, maximum_items),
         %User{local: true, is_active: true} = actor <-
           Keyword.get(options, :signer) || InternalFetchActor.get_actor(),
         true <- Protocol.same_origin?(actor.ap_id, Endpoint.url()) do
      DocumentBudget.run(
        fn budget ->
          with :ok <- DocumentBudget.start(budget, url) do
            state = %{
              peer: peer,
              signer: actor,
              limits: limits,
              budget: budget,
              root: nil,
              items: [],
              count: 0,
              pages: 0,
              bytes: 0,
              visited: MapSet.new()
            }

            walk([{:http, url}], state)
          end
        end,
        timeout: limits.timeout,
        max_hops: limits.pages - 1,
        max_requests: limits.pages * 2,
        max_bytes: limits.bytes
      )
    else
      false -> {:error, :invalid_or_disabled_fetch}
      nil -> {:error, :invalid_signer}
      {:error, _reason} = error -> error
      _ -> {:error, :invalid_signer}
    end
  end

  defp walk([], state), do: finish(state, nil)

  defp walk([entry | rest], state) do
    cond do
      not Policy.receiving_from?(state.peer) ->
        finish(state, :receiving_disabled)

      state.pages >= state.limits.pages ->
        finish(state, :page_limit)

      true ->
        root? = is_nil(state.root)

        with {:ok, document, base, state, partial?} <- read(entry, state),
             {:ok, state, entries, overflow?} <- consume(document, base, state, root?) do
          cond do
            partial? -> finish(state, :partial_response)
            overflow? -> finish(state, :item_limit)
            true -> walk(entries ++ rest, state)
          end
        else
          {:error, reason} -> finish(state, reason)
        end
    end
  end

  defp read({:inline, document, base}, state),
    do: {:ok, document, base, %{state | pages: state.pages + 1}, false}

  defp read({:http, url}, state) do
    with false <- MapSet.member?(state.visited, url),
         :ok <- advance_budget(state, url),
         {:ok, %{status: status, body: body}} when status in [200, 206] and is_binary(body) <-
           request(url, state),
         true <- byte_size(body) <= min(@maximum_body_bytes, state.limits.bytes - state.bytes),
         {:ok, document} when is_map(document) <- Jason.decode(body) do
      next = %{
        state
        | pages: state.pages + 1,
          bytes: state.bytes + byte_size(body),
          visited: MapSet.put(state.visited, url)
      }

      {:ok, document, url, next, status == 206}
    else
      true -> {:error, :page_loop}
      false -> {:error, :body_limit}
      {:error, reason} when is_atom(reason) -> {:error, reason}
      {:error, _reason} -> {:error, :invalid_json}
      _ -> {:error, :invalid_response}
    end
  end

  defp advance_budget(%{pages: 0}, _url), do: :ok
  defp advance_budget(state, url), do: DocumentBudget.follow(state.budget, url)

  defp request(url, state) do
    format = if SignatureNegotiation.prefers_rfc9421?(url), do: :rfc9421, else: :legacy

    case request_as(url, state, format) do
      {:ok, response} = result ->
        if SignatureAuthenticationFailure.retryable?(response) do
          alternate = if format == :legacy, do: :rfc9421, else: :legacy
          retry = request_as(url, state, alternate)

          if match?({:ok, %{status: 200}}, retry) do
            if alternate == :rfc9421,
              do: SignatureNegotiation.remember_rfc9421(url),
              else: SignatureNegotiation.forget(url)
          end

          classify(retry)
        else
          classify(result)
        end

      result ->
        classify(result)
    end
  end

  defp request_as(url, state, format) do
    uri = URI.parse(url)
    authority = URI.to_string(%URI{scheme: uri.scheme, host: uri.host, port: uri.port})
    authority = String.replace_prefix(authority, uri.scheme <> "://", "")

    headers = [
      {"accept", Pleroma.Constants.activity_json_accept_header()},
      {"host", authority},
      {"date", Signature.signed_date()},
      {"cache-control", "no-cache"}
    ]

    with {:ok, signature_headers} <- signatures(state.signer, format, url, headers) do
      RemoteDocument.get(url, headers ++ signature_headers,
        pool: :federation,
        public_only: true,
        federation_policy: true,
        redirects: false,
        document_budget: state.budget,
        recv_timeout: state.limits.timeout,
        adapter: [max_body: min(@maximum_body_bytes, state.limits.bytes)]
      )
    end
  end

  defp signatures(actor, :rfc9421, url, headers),
    do: Signature.sign_rfc9421(actor, "GET", url, headers)

  defp signatures(actor, :legacy, url, headers) do
    uri = URI.parse(url)
    target = (uri.path || "/") <> if(uri.query, do: "?" <> uri.query, else: "")
    values = headers |> Map.new() |> Map.put("(request-target)", "get " <> target)

    case Signature.sign(actor, values) do
      signature when is_binary(signature) -> {:ok, [{"signature", signature}]}
      _ -> {:error, :invalid_signing_key}
    end
  end

  defp classify({:ok, %{status: status}} = result) when status in [200, 206], do: result
  defp classify({:ok, %{status: status}}) when status in [401, 403], do: {:error, :peer_refused}

  defp classify({:ok, %{status: status}}) when status in [408, 425, 429, 500, 502, 503, 504],
    do: {:error, :temporary_fetch_failure}

  defp classify({:error, :invalid_signing_key} = error), do: error
  defp classify({:error, _reason}), do: {:error, :temporary_fetch_failure}
  defp classify(_response), do: {:error, :unexpected_status}

  defp consume(document, base, state, root?) do
    with true <- collection?(document),
         {:ok, root} <- metadata(document, base, state, root?),
         {:ok, items} <- items(document),
         {:ok, first} <- entry(if(root?, do: document["first"]), base, state.peer),
         {:ok, next} <- entry(document["next"], base, state.peer) do
      remaining = state.limits.items - state.count
      selected = Enum.take(items, remaining)
      entries = Enum.reject([first, next], &is_nil/1)
      # A first-page self-link describes the page already read; unlike a next
      # cycle it is ordinary navigation metadata, not another document.
      entries = if first == {:http, base}, do: List.delete(entries, first), else: entries

      updated = %{
        state
        | root: root,
          count: state.count + length(selected),
          items: Enum.reverse(selected, state.items)
      }

      {:ok, updated, entries, length(items) > remaining}
    else
      false -> {:error, :invalid_collection}
      {:error, _reason} = error -> error
    end
  end

  defp metadata(document, base, state, true) do
    with {:ok, digest} <- Protocol.collection_digest(document),
         {:ok, total} <- total(document),
         {:ok, id} <- optional_identity(document["id"] || document["@id"], base, state.peer),
         {:ok, parent} <- optional_identity(document["partOf"], base, state.peer) do
      {:ok,
       %{
         digest: digest,
         total: total,
         references: MapSet.new(Enum.reject([base, id, parent], &is_nil/1))
       }}
    end
  end

  defp metadata(document, base, state, false) do
    with {:ok, _id} <- optional_identity(document["id"] || document["@id"], base, state.peer),
         {:ok, parent} <- optional_identity(document["partOf"], base, state.peer),
         true <- is_nil(parent) or MapSet.member?(state.root.references, parent),
         {:ok, count} <- total(document),
         true <- is_nil(count) or is_nil(state.root.total) or count == state.root.total,
         true <-
           not Enum.any?(@digest_names, &Map.has_key?(document, &1)) or
             Protocol.collection_digest(document) == {:ok, state.root.digest} do
      {:ok, state.root}
    else
      _ -> {:error, :inconsistent_page}
    end
  end

  defp total(document) do
    values = for key <- ["totalItems", "count"], Map.has_key?(document, key), do: document[key]

    case Enum.uniq(values) do
      [] -> {:ok, nil}
      [value] when is_integer(value) and value >= 0 -> {:ok, value}
      _ -> {:error, :invalid_total}
    end
  end

  defp items(document) do
    values =
      for key <- ["orderedItems", "items", "results"],
          Map.has_key?(document, key),
          do: document[key]

    case Enum.uniq(values) do
      [] -> {:ok, []}
      [value] when is_list(value) -> {:ok, value}
      _ -> {:error, :ambiguous_items}
    end
  end

  defp collection?(document) do
    types = List.wrap(document["type"])

    Enum.any?(types, fn type ->
      is_binary(type) and
        String.replace_prefix(type, "https://www.w3.org/ns/activitystreams#", "") in @collection_types
    end) or
      (is_nil(document["type"]) and
         Enum.any?(
           ["orderedItems", "items", "results", "first", "next"],
           &Map.has_key?(document, &1)
         ))
  end

  defp entry(nil, _base, _peer), do: {:ok, nil}

  defp entry(value, base, peer) when is_binary(value) do
    with {:ok, url} <- reference_url(value, base, peer, false), do: {:ok, {:http, url}}
  end

  defp entry(%{} = value, base, peer) do
    # A typed link is not a fetched page. Only inline collection data can
    # satisfy pagination without another request; an empty map is not a link.
    cond do
      collection?(value) and
          Enum.any?(
            ["orderedItems", "items", "results", "first", "next"],
            &Map.has_key?(value, &1)
          ) ->
        {:ok, {:inline, value, base}}

      is_binary(value["href"] || value["id"]) ->
        entry(value["href"] || value["id"], base, peer)

      true ->
        {:error, :invalid_page_reference}
    end
  end

  defp entry(_value, _base, _peer), do: {:error, :invalid_page_reference}

  defp optional_identity(nil, _base, _peer), do: {:ok, nil}
  defp optional_identity(%{"id" => id}, base, peer), do: optional_identity(id, base, peer)
  defp optional_identity(value, base, peer), do: reference_url(value, base, peer, true)

  defp reference_url(value, base, peer, fragment?)
       when is_binary(value) and byte_size(value) <= 2_048 do
    with true <- String.valid?(value),
         {:ok, reference} <- URI.new(value),
         uri = URI.merge(base, reference),
         true <- fragment? or is_nil(uri.fragment),
         true <- Protocol.same_origin?(URI.to_string(uri), peer) do
      {:ok,
       URI.to_string(%{
         uri
         | host: String.downcase(uri.host),
           scheme: String.downcase(uri.scheme)
       })}
    else
      _ -> {:error, :unsafe_reference}
    end
  rescue
    ArgumentError -> {:error, :unsafe_reference}
  end

  defp reference_url(_value, _base, _peer, _fragment?), do: {:error, :unsafe_reference}

  defp finish(%{root: nil}, reason), do: {:error, reason || :invalid_collection}

  defp finish(state, reason) do
    with {:ok, snapshot} <-
           Protocol.snapshot(Enum.reverse(state.items), state.peer, Endpoint.url(),
             complete: is_nil(reason),
             digest: state.root.digest,
             total_items: state.root.total,
             max_items: state.limits.items
           ) do
      {:ok, Map.merge(snapshot, %{fetch_error: reason, pages: state.pages})}
    end
  end

  defp limits(options, maximum_items) do
    values = %{
      pages: Keyword.get(options, :max_pages, @maximum_pages),
      bytes: Keyword.get(options, :max_bytes, @maximum_bytes),
      timeout: Keyword.get(options, :timeout, 30_000),
      items: maximum_items
    }

    if is_integer(values.pages) and values.pages in 1..@maximum_pages and
         is_integer(values.bytes) and values.bytes in 1..@maximum_bytes and
         is_integer(values.timeout) and values.timeout in 1..30_000,
       do: {:ok, values},
       else: {:error, :invalid_fetch_limits}
  end
end

# end of fetcher.ex
