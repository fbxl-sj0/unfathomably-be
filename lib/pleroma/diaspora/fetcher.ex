# Unfathomably BE
# ----------------
#
# File: diaspora/fetcher.ex
#
# Purpose:
#   Retrieve bounded public diaspora* history and signed native posts.
#
# Responsibilities:
#   - use profile JSON only as a list of candidate GUIDs
#   - authenticate every imported entity with its author's magic signature
#   - constrain fetch URLs, response sizes, and remote request time
#
# This file intentionally does NOT import unsigned JSON, private posts, or a
# pod-wide stream.

defmodule Pleroma.Diaspora.Fetcher do
  alias Pleroma.ATProto.URL
  alias Pleroma.Diaspora.Entity
  alias Pleroma.Diaspora.Identities
  alias Pleroma.Diaspora.Protocol
  alias Pleroma.HTTP

  @maximum_response_bytes 2_097_152
  @history_limit 10

  def history(%Entity{pod_url: pod, guid: guid, diaspora_id: author}) do
    with true <- valid_guid?(guid),
         {:ok, body} <- get(pod, "/people/#{guid}/stream", "application/json"),
         {:ok, items} when is_list(items) <- Jason.decode(body) do
      candidates =
        items
        |> Enum.take(@history_limit)
        |> Enum.filter(fn
          %{"guid" => guid, "public" => true, "author" => %{"diaspora_id" => ^author}} ->
            valid_guid?(guid)

          _ ->
            false
        end)
        |> Enum.map(& &1["guid"])
        |> Enum.uniq()
        |> Enum.reverse()

      {:ok, candidates}
    else
      {:error, _reason} = error -> error
      _ -> {:error, :invalid_history}
    end
  end

  def fetch_post(author, guid) when is_binary(author) do
    author = String.downcase(author)

    with true <- valid_guid?(guid),
         {:ok, user} <- Identities.resolve(author),
         %Entity{pod_url: pod} <- Identities.get_by_user(user),
         {:ok, envelope} <- get(pod, "/fetch/post/#{guid}", "application/magic-envelope+xml"),
         {:ok, %{"author" => ^author, "guid" => ^guid, "envelope_author" => ^author} = data, xml} <-
           Protocol.parse_public_envelope(envelope),
         true <- public_post?(data) do
      {:ok, data, xml}
    else
      {:error, _reason} = error -> error
      _ -> {:error, :invalid_fetched_post}
    end
  end

  def fetch_post(_author, _guid), do: {:error, :invalid_fetched_post}

  def public_post?(%{"type" => "status_message", "public" => public}),
    do: public in [true, "true"]

  def public_post?(%{"type" => "reshare"}), do: true
  def public_post?(_data), do: false

  defp get(pod, path, accept) do
    # Resolve from the discovered owner's pod, not a URL supplied by unsigned
    # stream JSON. Redirects are refused rather than changing that authority.
    with true <- URL.public_https_url?(pod),
         url <- pod |> URI.merge(path) |> URI.to_string(),
         {:ok, %{status: 200, body: body}} <-
           HTTP.get(url, [{"accept", accept}],
             pool: :federation,
             redirect_middleware: [],
             recv_timeout: 8_000,
             adapter: [timeout: 8_000, max_body: @maximum_response_bytes]
           ),
         true <- is_binary(body) and byte_size(body) <= @maximum_response_bytes do
      {:ok, body}
    else
      {:ok, %{status: status}} -> {:error, {:http, status}}
      {:error, _reason} = error -> error
      _ -> {:error, :invalid_response}
    end
  end

  defp valid_guid?(guid) when is_binary(guid),
    do: Regex.match?(~r/\A[A-Za-z0-9][A-Za-z0-9_@.:-]{14,253}[A-Za-z0-9]\z/, guid)

  defp valid_guid?(_guid), do: false
end

# end of diaspora/fetcher.ex
