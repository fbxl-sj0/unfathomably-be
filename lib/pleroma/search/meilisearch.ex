# Unfathomably Meilisearch backend
# File: meilisearch.ex
# Purpose: Synchronize searchable objects and query the external index safely.
# Responsibilities: Encode index requests, remove stale documents and filter hits.
# This file does not grant visibility or repair SQL object ownership.

defmodule Pleroma.Search.Meilisearch do
  require Logger

  alias Pleroma.Activity
  alias Pleroma.Config.Getting, as: Config
  alias Pleroma.HTTP
  alias Pleroma.Object
  alias Pleroma.Search

  import Pleroma.Search.DatabaseSearch,
    only: [
      maybe_fetch: 4,
      maybe_restrict_author: 2,
      maybe_restrict_blocked: 2,
      maybe_restrict_local: 2,
      maybe_restrict_status_filters: 2
    ]

  import Ecto.Query

  @behaviour Pleroma.Search.SearchBackend

  defp meili_headers do
    private_key = Config.get([Pleroma.Search.Meilisearch, :private_key])

    [{"Content-Type", "application/json"}] ++
      if is_nil(private_key), do: [], else: [{"Authorization", "Bearer #{private_key}"}]
  end

  def meili_get(path) do
    [__MODULE__, :url]
    |> Config.get()
    |> request_get(path)
  end

  defp request_get(endpoint, path) do
    endpoint |> Path.join(path) |> HTTP.get(meili_headers()) |> decode_response()
  end

  def meili_post(path, params) do
    endpoint = Config.get([__MODULE__, :url])

    endpoint
    |> Path.join(path)
    |> HTTP.post(Jason.encode!(params), meili_headers())
    |> decode_response()
  end

  def meili_put(path, params) do
    endpoint = Config.get([__MODULE__, :url])

    :put
    |> HTTP.request(Path.join(endpoint, path), Jason.encode!(params), meili_headers(), [])
    |> decode_response()
  end

  # Meilisearch may return a proxy error page or a JSON error with a non-2xx
  # status. Neither is a successful search or index task response.
  defp decode_response({:ok, %{status: status, body: body}})
       when status in 200..299 and is_binary(body) do
    case Jason.decode(body) do
      {:ok, decoded} -> {:ok, decoded}
      {:error, _reason} -> {:error, :invalid_meilisearch_response}
    end
  end

  defp decode_response({:ok, %{status: status}})
       when is_integer(status) and status not in 200..299,
       do: {:error, {:http, status}}

  defp decode_response({:error, reason}), do: {:error, reason}
  defp decode_response(_response), do: {:error, :invalid_meilisearch_response}

  def meili_delete(path) do
    endpoint = Config.get([Pleroma.Search.Meilisearch, :url])

    with {:ok, %{status: status}} when status in 200..299 <-
           HTTP.request(
             :delete,
             Path.join(endpoint, path),
             "",
             meili_headers(),
             []
           ) do
      :ok
    else
      {:ok, %{status: status}} -> {:error, {:http, status}}
      {:error, reason} -> {:error, reason}
      _ -> {:error, :invalid_meilisearch_response}
    end
  end

  @impl true
  def search(user, query, options \\ []) do
    original_query = query
    {query, status_filters} = Search.parse_status_query(query)

    if Enum.any?(
         [:has_image, :has_video, :has_audio, :from, :relation, :search_field],
         &Map.has_key?(status_filters, &1)
       ) do
      # These filters are not represented in the current Meilisearch index.
      # Use PostgreSQL so they apply before pagination and cover older posts.
      Pleroma.Search.DatabaseSearch.search(user, original_query, options)
    else
      search_with_meilisearch(user, query, status_filters, options)
    end
  end

  defp search_with_meilisearch(user, query, status_filters, options) do
    limit = Enum.min([Keyword.get(options, :limit), 40])
    offset = Keyword.get(options, :offset, 0)
    author = Keyword.get(options, :author)

    search_params = %{q: query, offset: offset, limit: limit}
    search_filters = meili_status_filters(status_filters)

    search_params =
      if search_filters == [],
        do: search_params,
        else: Map.put(search_params, :filter, search_filters)

    res = meili_post("/indexes/objects/search", search_params)

    with {:ok, %{"hits" => hits}} when is_list(hits) <- res do
      hits =
        Enum.flat_map(hits, fn
          %{"ap" => ap_id} when is_binary(ap_id) -> [ap_id]
          _hit -> []
        end)

      try do
        hits
        |> Activity.create_by_object_ap_id()
        |> Activity.with_preloaded_object()
        |> Activity.restrict_deactivated_users()
        |> maybe_restrict_local(user)
        |> maybe_restrict_author(author)
        |> maybe_restrict_status_filters(status_filters)
        |> maybe_restrict_blocked(user)
        |> maybe_fetch(user, query, options)
        |> order_by([object: obj], desc: obj.data["published"])
        |> Pleroma.Repo.all()
        |> Enum.filter(&Pleroma.Web.ActivityPub.Visibility.visible_for_user?(&1, user))
      rescue
        _ -> maybe_fetch([], user, query, options)
      end
    else
      {:ok, _response} -> {:error, :invalid_meilisearch_response}
      error -> error
    end
  end

  defp meili_status_filters(status_filters) do
    status_filters
    |> Enum.filter(fn {field, _values} ->
      field in [:is_reply, :sensitive, :has_media, :has_poll]
    end)
    |> Enum.sort_by(fn {field, _values} -> Atom.to_string(field) end)
    |> Enum.flat_map(fn {field, values} ->
      Enum.map(values, fn value ->
        "#{Atom.to_string(field)} = #{value}"
      end)
    end)
  end

  @impl true
  def add_to_index(%Activity{data: %{"type" => "Create"}, object: %Object{} = object} = activity) do
    case Search.object_to_search_data(object) do
      nil ->
        # An edit, deletion or discovery opt-out can invalidate an older entry.
        # Skipping it would leave stale public text in the external index.
        remove_from_index(object)

      search_data ->
        index_document(activity, search_data)
    end
  end

  def add_to_index(_activity), do: :ok

  defp index_document(activity, search_data) do
    result = meili_put("/indexes/objects/documents", [search_data])

    with {:ok, %{"status" => "enqueued"}} <- result do
      :ok
    else
      _ ->
        Logger.error("Failed to add activity #{activity.id} to index: #{inspect(result)}")
        {:error, result}
    end
  end

  @impl true
  def remove_from_index(object) do
    remove_from_index_id(object.id)
  end

  @impl true
  def remove_from_index_id(object_id) when is_binary(object_id) or is_integer(object_id) do
    document_id = object_id |> to_string() |> URI.encode_www_form()
    meili_delete("/indexes/objects/documents/#{document_id}")
  end

  @impl true
  def healthcheck_endpoints do
    endpoint =
      [__MODULE__, :url]
      |> Config.get()
      |> URI.parse()
      |> Map.put(:path, "/health")
      |> URI.to_string()

    [endpoint]
  end
end

# end of meilisearch.ex
