# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.SetFormatPlug do
  alias Pleroma.Web.MediaType

  import Plug.Conn,
    only: [
      assign: 3,
      fetch_query_params: 1,
      get_req_header: 2,
      get_resp_header: 2,
      put_private: 3,
      put_resp_header: 3,
      register_before_send: 2
    ]

  @known_formats ["html", "xml", "rss", "atom", "activity+json", "json"]
  @activity_pub_media_types [{"application", "activity+json"}, {"application", "ld+json"}]
  @json_media_types [{"application", "json"}]
  @html_media_types [{"text", "html"}]

  def init(_), do: nil

  def call(conn, _) do
    conn = register_before_send(conn, &vary_on_accept/1)
    {conn, format} = normalize_remote_profile_format(conn, get_format(conn))

    case format do
      nil -> conn
      format -> assign(conn, :format, format)
    end
  end

  defp get_format(%{private: %{phoenix_format: "html"}} = conn) do
    activity_pub_accept_format(conn) || query_format(conn) || "html"
  end

  defp get_format(conn) do
    conn.private[:phoenix_format] || query_format(conn)
  end

  defp query_format(conn) do
    case fetch_query_params(conn) do
      %{query_params: %{"_format" => format}} -> format
      _ -> nil
    end
  end

  defp activity_pub_accept_format(conn) do
    case MediaType.match(get_req_header(conn, "accept"), @activity_pub_media_types) do
      nil -> nil
      _match -> "activity+json"
    end
  end

  # The same profile and object URLs can render HTML or ActivityPub JSON.
  # Preserve variation added by authorized fetch while preventing an
  # intermediary from serving one representation for a different Accept value.
  defp vary_on_accept(conn) do
    vary =
      conn
      |> get_resp_header("vary")
      |> Enum.flat_map(&String.split(&1, ","))
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    vary =
      if Enum.any?(vary, &(String.downcase(&1) == "accept")) do
        vary
      else
        vary ++ ["Accept"]
      end

    put_resp_header(conn, "vary", Enum.join(vary, ", "))
  end

  defp normalize_remote_profile_format(
         conn,
         format
       )
       when format not in @known_formats do
    with nickname when is_binary(nickname) <- profile_nickname_from_request_path(conn) do
      case profile_accept_format(conn) do
        accepted_format when accepted_format in ["activity+json", "json"] ->
          {restore_profile_nickname(conn, nickname, accepted_format), accepted_format}

        "html" ->
          if String.contains?(nickname, "@") do
            {restore_profile_nickname(conn, nickname, "html"), "html"}
          else
            {conn, format}
          end

        _ ->
          {conn, format}
      end
    else
      _ -> {conn, format}
    end
  end

  defp normalize_remote_profile_format(conn, format), do: {conn, format}

  defp accepts_html?(conn) do
    MediaType.match(get_req_header(conn, "accept"), @html_media_types) != nil
  end

  defp profile_accept_format(conn) do
    activity_pub_accept_format(conn) ||
      if(MediaType.match(get_req_header(conn, "accept"), @json_media_types),
        do: "json",
        else: if(accepts_html?(conn), do: "html")
      )
  end

  defp profile_nickname_from_request_path(%{request_path: "/users/" <> encoded_nickname}) do
    nickname = URI.decode(encoded_nickname)

    if nickname != "" and
         not String.contains?(nickname, ["/", "\\", <<0>>]) do
      nickname
    end
  rescue
    URI.Error -> nil
  end

  defp profile_nickname_from_request_path(_conn), do: nil

  # Phoenix treats the final dotted segment as a response extension before
  # this pipeline runs. ActivityPub actor names may legitimately contain dots,
  # so restore the route value from path_info after content negotiation proves
  # the request is for a profile representation rather than an unknown format.
  defp restore_profile_nickname(conn, nickname, format) do
    params =
      conn.params
      |> Map.put("nickname", nickname)
      |> Map.delete("_format")

    path_params =
      conn.path_params
      |> Map.put("nickname", nickname)
      |> Map.delete("_format")

    conn
    |> put_private(:phoenix_format, format)
    |> then(&%{&1 | params: params, path_params: path_params})
  end
end
