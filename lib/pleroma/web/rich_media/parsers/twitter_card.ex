# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.RichMedia.Parsers.TwitterCard do
  alias Pleroma.Web.RichMedia.Parser.MetaTags
  alias Pleroma.Web.RichMedia.Parsers.MetaTagsParser

  @spec parse(list(), map()) :: map()
  def parse(html, data) do
    data
    |> MetaTagsParser.parse(html, "og", "property")
    |> MetaTagsParser.parse(html, "twitter", "name")
    |> MetaTagsParser.parse(html, "twitter", "property")
    |> maybe_put_plain_description(html)
    |> filter_tags()
  end

  defp maybe_put_plain_description(data, html) do
    case {Map.get(data, "description"), MetaTags.parse(html)["description"]} do
      {nil, description} when is_binary(description) ->
        description = String.trim(description)

        if description == "" do
          data
        else
          data
          |> Map.put("description", description)
          |> maybe_put_html_title(html)
        end

      _ ->
        data
    end
  end

  defp maybe_put_html_title(data, html) do
    if Map.has_key?(data, "title") do
      data
    else
      case Floki.find(html, "html head title") do
        [title | _] -> Map.put(data, "title", Floki.text(title))
        _ -> data
      end
    end
  end

  defp filter_tags(tags) do
    Map.filter(tags, fn {k, _v} ->
      cond do
        k in ["card", "description", "image", "title", "ttl", "type", "url"] -> true
        String.starts_with?(k, "image:") -> true
        true -> false
      end
    end)
  end
end
