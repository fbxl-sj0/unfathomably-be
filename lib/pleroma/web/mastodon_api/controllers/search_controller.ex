# Unfathomably Mastodon-compatible search endpoints
# File: search_controller.ex
# Purpose: coordinate resource searches and bounded continuation links.
# Database ranking and remote actor resolution remain in their resource owners.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.SearchController do
  use Pleroma.Web, :controller

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ControllerHelper
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.MastodonAPI.AccountView
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.Plugs.OAuthScopesPlug
  alias Pleroma.Web.Plugs.RateLimiter

  require Logger

  @search_limit 40
  # Deep offsets make PostgreSQL and Meilisearch walk past results nobody can see.
  @max_search_offset 1_000

  plug(Pleroma.Web.ApiSpec.CastAndValidate)

  # Mastodon clients authorize account lookup with read:accounts and the
  # combined search endpoints with read:search. Keep the public-instance
  # fallback, but do not accidentally demote a valid read:accounts request to
  # anonymous access because that also hides cached remote actors.
  plug(
    OAuthScopesPlug,
    %{scopes: ["read:accounts"], fallback: :proceed_unauthenticated}
    when action == :account_search
  )

  plug(
    OAuthScopesPlug,
    %{scopes: ["read:search"], fallback: :proceed_unauthenticated}
    when action in [:search, :search2]
  )

  # Note: on private instances auth is required (EnsurePublicOrAuthenticatedPlug is not skipped)

  plug(RateLimiter, [name: :search] when action in [:search, :search2, :account_search])

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.SearchOperation

  def account_search(%{assigns: %{user: user}} = conn, %{q: query} = params) do
    result =
      if search_offset(params) > @max_search_offset do
        {:ok, [], nil}
      else
        with_fallback(
          fn -> User.Search.search_page(query, search_options(params, user)) end,
          {:error, :ranking_unavailable}
        )
      end

    case result do
      {:ok, accounts, token} ->
        conn =
          if is_binary(token) do
            %{conn | query_params: Map.put(conn.query_params, "ranking_token", token)}
          else
            conn
          end

        conn
        |> add_search_link_header(Map.put(params, :type, "accounts"), %{"accounts" => accounts})
        |> put_resp_header("cache-control", "private, no-store")
        |> put_view(AccountView)
        |> render("index.json", users: accounts, for: user, as: :user)

      {:error, :ranking_expired} ->
        conn
        |> put_resp_header("cache-control", "private, no-store")
        |> put_resp_header("x-search-ranking-expired", "true")
        |> put_status(:gone)
        |> json(%{error: "Search continuation expired; restart the search."})

      {:error, :ranking_unavailable} ->
        conn
        |> put_resp_header("cache-control", "private, no-store")
        |> put_resp_header("retry-after", "5")
        |> put_status(:service_unavailable)
        |> json(%{error: "Account search is temporarily unavailable."})
    end
  end

  def search2(conn, params), do: do_search(:v2, conn, params)
  def search(conn, params), do: do_search(:v1, conn, params)

  defp do_search(version, %{assigns: %{user: user}} = conn, %{q: query} = params) do
    query = String.trim(query)
    options = search_options(params, user)
    timeout = Keyword.get(Repo.config(), :timeout, 15_000)
    default_values = %{"statuses" => [], "accounts" => [], "hashtags" => []}

    result =
      if search_offset(params) > @max_search_offset do
        default_values
      else
        default_values
        |> Enum.map(fn {resource, default_value} ->
          if query != "" and params[:type] in [nil, resource] do
            {resource, fn -> resource_search(version, resource, query, options) end}
          else
            {resource, fn -> default_value end}
          end
        end)
        |> Task.async_stream(fn {resource, f} -> {resource, with_fallback(f)} end,
          timeout: timeout,
          on_timeout: :kill_task
        )
        |> Enum.reduce(default_values, fn
          {:ok, {resource, result}}, acc ->
            Map.put(acc, resource, result)

          _error, acc ->
            acc
        end)
      end

    conn
    |> add_search_link_header(params, result)
    |> json(result)
  end

  defp add_search_link_header(conn, params, result) do
    offset = search_offset(params)

    if offset > @max_search_offset do
      conn
    else
      limit = params[:limit] || 20
      limit = limit |> min(@search_limit) |> max(1)

      links =
        []
        |> maybe_add_next_search_link(conn, result, params[:type], offset, limit)
        |> maybe_add_previous_search_link(conn, offset, limit)

      case links do
        [] -> conn
        links -> put_resp_header(conn, "link", Enum.join(links, ", "))
      end
    end
  end

  defp maybe_add_next_search_link(links, conn, result, type, offset, limit) do
    page_full? =
      case type do
        nil -> Enum.any?(result, fn {_resource, entries} -> length(entries) >= limit end)
        type -> length(Map.get(result, type, [])) >= limit
      end

    if page_full?,
      do: [search_link(conn, offset + limit, "next") | links],
      else: links
  end

  defp maybe_add_previous_search_link(links, conn, offset, limit) when offset > 0,
    do: [search_link(conn, max(offset - limit, 0), "prev") | links]

  defp maybe_add_previous_search_link(links, _conn, _offset, _limit), do: links

  defp search_link(conn, offset, relation) do
    query =
      conn.query_params
      |> Map.put("offset", Integer.to_string(offset))
      |> Plug.Conn.Query.encode()

    "<#{Endpoint.url()}#{conn.request_path}?#{query}>; rel=\"#{relation}\""
  end

  defp search_options(params, user) do
    [
      resolve: params[:resolve] in [true, "true"] or params["resolve"] in [true, "true"],
      following: params[:following],
      limit: min(params[:limit], @search_limit),
      offset: search_offset(params),
      ranking_token: params[:ranking_token],
      type: params[:type],
      capabilities: params[:capabilities],
      author: get_author(params),
      embed_relationships: ControllerHelper.embed_relationships?(params),
      for_user: user
    ]
    |> Enum.filter(&elem(&1, 1))
  end

  defp search_offset(params) when is_map(params) do
    case Map.get(params, :offset) || Map.get(params, "offset") do
      offset when is_integer(offset) and offset >= 0 -> offset
      _ -> 0
    end
  end

  defp search_offset(_params), do: 0

  defp resource_search(_, "accounts", query, options) do
    accounts = with_fallback(fn -> User.search(query, options) end)

    AccountView.render("index.json",
      users: accounts,
      for: options[:for_user],
      embed_relationships: options[:embed_relationships]
    )
  end

  defp resource_search(_, "statuses", query, options) do
    statuses = with_fallback(fn -> Pleroma.Search.search(query, options) end)

    StatusView.render("index.json",
      activities: statuses,
      for: options[:for_user],
      as: :activity
    )
  end

  defp resource_search(:v2, "hashtags", query, options) do
    tags_path = Endpoint.url() <> "/tag/"

    query
    |> prepare_tags(options)
    |> Enum.map(fn tag ->
      %{name: tag, url: tags_path <> tag}
    end)
  end

  defp resource_search(:v1, "hashtags", query, options) do
    prepare_tags(query, options)
  end

  defp prepare_tags(query, options) do
    tags =
      query
      |> preprocess_uri_query()
      |> String.split(~r/[^#\w]+/u, trim: true)
      |> Enum.uniq_by(&String.downcase/1)

    explicit_tags = Enum.filter(tags, fn tag -> String.starts_with?(tag, "#") end)

    tags =
      if Enum.any?(explicit_tags) do
        explicit_tags
      else
        tags
      end

    tags = Enum.map(tags, fn tag -> String.trim_leading(tag, "#") end)

    tags =
      if Enum.empty?(explicit_tags) && !options[:skip_joined_tag] do
        add_joined_tag(tags)
      else
        tags
      end

    Pleroma.Pagination.paginate(tags, options)
  end

  defp add_joined_tag(tags) do
    tags
    |> Kernel.++([joined_tag(tags)])
    |> Enum.uniq_by(&String.downcase/1)
  end

  # If `query` is a URI, returns last component of its path, otherwise returns `query`
  defp preprocess_uri_query(query) do
    # URI schemes are case-insensitive, including when users paste URLs into search.
    if query =~ ~r/https?:\/\//i do
      query
      |> String.trim_trailing("/")
      |> URI.parse()
      |> Map.get(:path)
      |> String.split("/")
      |> Enum.at(-1)
    else
      query
    end
  end

  defp joined_tag(tags) do
    tags
    |> Enum.map(fn tag -> String.capitalize(tag) end)
    |> Enum.join()
  end

  defp with_fallback(f, fallback \\ []) do
    try do
      f.()
    rescue
      error ->
        Logger.error("#{__MODULE__} search error: #{inspect(error)}")
        fallback
    end
  end

  defp get_author(%{account_id: account_id}) when is_binary(account_id),
    do: User.get_cached_by_id(account_id)

  defp get_author(_params), do: nil
end

# end of search_controller.ex
