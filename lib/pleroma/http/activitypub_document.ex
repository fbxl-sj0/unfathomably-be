# Project: Unfathomably ActivityPub document discovery
# File: activitypub_document.ex
# Purpose: Resolve advertised AP documents under one owned resource budget.
# Responsibilities: Link/HTML alternates, relative URLs and format negotiation.
# Does not trust identities, ingest objects, select signers or cache responses.
defmodule Pleroma.HTTP.ActivityPubDocument do
  @moduledoc false

  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.Web.MediaType

  @maximum_html_bytes 1_048_576
  @maximum_link_bytes 16_384
  @maximum_headers 128
  @activity_json "application/activity+json"

  # The callback performs the normal signed, address-validated HTTP GET.
  # It receives the same explicit budget at every alternate/negotiation step.
  def load(url, accept, request, options \\ [])
      when is_binary(url) and is_binary(accept) and is_function(request, 3) do
    fallbacks = Keyword.get(options, :fallback_accepts, [@activity_json])
    accepts = Enum.uniq([accept | fallbacks])

    DocumentBudget.run(
      fn budget ->
        with :ok <- DocumentBudget.start(budget, url) do
          discover(url, accepts, request, budget)
        end
      end,
      options
    )
  end

  defp discover(url, [accept | fallbacks] = accepts, request, budget) do
    with {:ok, %{status: status} = response} when status in 200..299 <-
           request.(url, accept, budget) do
      final_url = DocumentBudget.current_url(budget, response_url(response, url))
      content_type = Tesla.get_header(response, "content-type")

      cond do
        json_type?(content_type) ->
          {:ok, response.body, final_url}

        true ->
          discover_alternate(response, final_url, content_type, accepts, request, budget)
      end
    else
      {:ok, %{status: 406} = response} ->
        final_url = DocumentBudget.current_url(budget, response_url(response, url))
        negotiate(final_url, fallbacks, request, budget, {:http, 406})

      result ->
        result
    end
  end

  defp discover_alternate(
         response,
         url,
         content_type,
         [_accept | fallbacks] = accepts,
         request,
         budget
       ) do
    case alternate(response, content_type) do
      href when is_binary(href) ->
        with {:ok, next} <- relative_url(url, href),
             :ok <- ensure_same_origin(url, next),
             :ok <- DocumentBudget.follow(budget, next) do
          discover(next, accepts, request, budget)
        end

      _ ->
        if html_type?(content_type) do
          negotiate(url, fallbacks, request, budget, {:content_type, content_type})
        else
          {:error, {:content_type, content_type}}
        end
    end
  end

  # Each retry consumes one representation and uses the same signed callback,
  # final URL and request/byte budget. A generic HTTP error ends discovery.
  defp negotiate(_url, [], _request, _budget, reason), do: {:error, reason}

  defp negotiate(url, accepts, request, budget, _reason),
    do: discover(url, accepts, request, budget)

  # An alternate is another representation of this resource, not permission
  # for the remote document to select an unrelated host for the next request.
  defp ensure_same_origin(source, target) do
    source_origin = Pleroma.HTTP.RedirectCredentials.origin(source)
    target_origin = Pleroma.HTTP.RedirectCredentials.origin(target)

    if not is_nil(source_origin) and source_origin == target_origin do
      :ok
    else
      {:error, :cross_origin_alternate}
    end
  end

  defp alternate(response, content_type) do
    header_alternate(response.headers) || html_alternate(response.body, content_type)
  end

  defp header_alternate(headers) when is_list(headers) and length(headers) <= @maximum_headers do
    Enum.find_value(headers, fn
      {name, value}
      when is_binary(name) and is_binary(value) and byte_size(value) <= @maximum_link_bytes ->
        if String.downcase(name) == "link", do: parse_link(value)

      _ ->
        nil
    end)
  end

  defp header_alternate(_headers), do: nil

  defp parse_link(value) do
    # Cowlib supplies the RFC 8288 quoted-parameter parser. Splitting commas
    # would mistake a quoted title or URI comma for another link entry.
    value
    |> :cow_http_hd.parse_link()
    |> Enum.find_value(fn %{target: target, rel: rel, attributes: attributes} ->
      type =
        case List.keyfind(attributes, "type", 0) do
          {_, value} -> value
          _ -> nil
        end

      if alternate_relation?(rel) and ap_type?(type) and
           not List.keymember?(attributes, "anchor", 0),
         do: target
    end)
  rescue
    _ -> nil
  end

  defp html_alternate(body, content_type)
       when is_binary(body) and byte_size(body) <= @maximum_html_bytes do
    if html_type?(content_type) do
      with {:ok, document} <- Floki.parse_document(body) do
        document
        |> Floki.find("link[rel]")
        |> Enum.find_value(fn {_tag, attributes, _children} ->
          rel = attribute(attributes, "rel")
          type = attribute(attributes, "type")
          href = attribute(attributes, "href")
          if alternate_relation?(rel) and ap_type?(type), do: href
        end)
      else
        _ -> nil
      end
    end
  end

  defp html_alternate(_body, _content_type), do: nil
  defp attribute(attributes, key), do: attributes |> List.keyfind(key, 0) |> attribute_value()
  defp attribute_value({_key, value}), do: value
  defp attribute_value(_), do: nil

  defp alternate_relation?(rel) when is_binary(rel),
    do: rel |> String.downcase() |> String.split() |> Enum.member?("alternate")

  defp alternate_relation?(_rel), do: false

  defp json_type?(type),
    do:
      matches?(type, [
        {"application", "activity+json"},
        {"application", "ld+json"},
        {"application", "json"}
      ])

  defp ap_type?(type),
    do: matches?(type, [{"application", "activity+json"}, {"application", "ld+json"}])

  defp html_type?(type), do: matches?(type, [{"text", "html"}, {"application", "xhtml+xml"}])

  defp matches?(type, patterns) when is_binary(type),
    do: not is_nil(MediaType.match(type, patterns))

  defp matches?(_type, _patterns), do: false

  defp relative_url(base, href) when byte_size(href) <= 2048 do
    {:ok, base |> URI.merge(href) |> URI.to_string()}
  rescue
    _ -> {:error, :invalid_address}
  end

  defp relative_url(_base, _href), do: {:error, :invalid_address}

  defp response_url(%{url: url}, _fallback) when is_binary(url) and url != "", do: url
  defp response_url(_response, fallback), do: fallback
end

# end of activitypub_document.ex
