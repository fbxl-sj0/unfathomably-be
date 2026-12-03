# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Feed.TagController do
  use Pleroma.Web, :controller

  alias Pleroma.Config
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.Feed.FeedView

  plug(Pleroma.Web.Plugs.RateLimiter, [name: :feed] when action == :feed)

  def feed(conn, %{"tag" => raw_tag} = params) do
    if frontend_request?(conn, raw_tag) do
      Pleroma.Web.Fallback.RedirectController.redirector(conn, nil)
    else
      render_public_feed(conn, params)
    end
  end

  def feed(conn, params) do
    render_public_feed(conn, params)
  end

  defp render_public_feed(conn, params) do
    if Config.get!([:instance, :public]) do
      render_feed(conn, params)
    else
      render_error(conn, :not_found, "Not found")
    end
  end

  defp render_feed(conn, %{"tag" => raw_tag} = params) do
    {format, tag} = parse_tag(raw_tag)

    activities =
      %{type: ["Create"], tag: tag, limit: feed_limit(params)}
      |> Pleroma.Maps.put_if_present(:max_id, params["max_id"])
      |> ActivityPub.fetch_public_activities()

    conn
    |> put_resp_content_type("application/#{format}+xml")
    |> put_view(FeedView)
    |> render("tag.#{format}",
      activities: activities,
      tag: tag,
      feed_config: Config.get([:feed])
    )
  end

  @spec parse_tag(binary() | any()) :: {format :: String.t(), tag :: String.t()}
  defp parse_tag(raw_tag) do
    case is_binary(raw_tag) && Enum.reverse(String.split(raw_tag, ".")) do
      [format | tag] when format in ["rss", "atom"] ->
        {format, Enum.join(tag, ".")}

      _ ->
        {"atom", raw_tag}
    end
  end

  defp feed_limit(%{"limit" => limit}) when is_binary(limit) do
    case Integer.parse(limit) do
      {limit, ""} -> limit |> max(1) |> min(100)
      _ -> 20
    end
  end

  defp feed_limit(_params), do: 20

  defp frontend_request?(conn, raw_tag) when is_binary(raw_tag) do
    extensionless =
      not String.ends_with?(String.downcase(raw_tag), [".atom", ".rss"])

    accepts_html =
      conn
      |> get_req_header("accept")
      |> Enum.any?(fn accept -> String.contains?(String.downcase(accept), "text/html") end)

    extensionless and accepts_html
  end

  defp frontend_request?(_conn, _raw_tag), do: false
end
