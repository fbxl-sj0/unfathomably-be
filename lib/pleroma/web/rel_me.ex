# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably profile-link verification
# File: rel_me.ex
# Purpose: Find reciprocal profile links in remote headers and HTML.
# Responsibilities: Bounded fetching, link parsing and exact backlink matching.
# Does not authorize account ownership or follow links found in a response.

defmodule Pleroma.Web.RelMe do
  @options [
    pool: :media,
    max_body: 2_000_000,
    recv_timeout: 2_000
  ]

  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)
  def parse(url) when is_binary(url) do
    @cachex.fetch!(:rel_me_cache, url, fn _ ->
      {:commit, parse_url(url)}
    end)
  rescue
    e -> {:error, "Cachex error: #{inspect(e)}"}
  end

  def parse(_), do: {:error, "No URL provided"}

  defp parse_url(url) do
    with {:ok, %Tesla.Env{body: html, status: status} = response} when status in 200..299 <-
           Pleroma.HTTP.get(url, [], @options),
         {:ok, html_tree} <- Floki.parse_document(html),
         data <-
           rel_me_link_headers(response) ++
             Floki.attribute(html_tree, "link[rel~=me]", "href") ++
             Floki.attribute(html_tree, "a[rel~=me]", "href") do
      {:ok, data}
    end
  rescue
    e -> {:error, "Parsing error: #{inspect(e)}"}
  end

  defp rel_me_link_headers(response) do
    response
    |> Tesla.get_headers("link")
    |> Enum.flat_map(&split_link_values/1)
    |> Enum.flat_map(fn value ->
      case Regex.run(~r/\A\s*<([^>]*)>\s*;\s*(.*)\z/s, value) do
        [_, href, params] ->
          with true <- rel_me_link?(params, response.url),
               href when is_binary(href) <- resolve_link_reference(href, response.url) do
            [href]
          else
            _ -> []
          end

        _ ->
          []
      end
    end)
  rescue
    # A malformed remote header must not suppress a valid HTML backlink.
    _ -> []
  end

  defp rel_me_link?(params, response_url) do
    parameters = Plug.Conn.Utils.params(params)

    valid_link_context?(parameters, response_url) and
      rel_me_relation?(parameters)
  end

  defp rel_me_relation?(parameters) do
    parameters
    |> Map.get("rel", "")
    |> String.split(~r/\s+/, trim: true)
    |> Enum.any?(&(String.downcase(&1) == "me"))
  end

  # RFC 8288 anchors change which resource is asserting the relationship.
  # A fetched page cannot prove a backlink on behalf of another page, even
  # one on the same host. Resolve references against the response URL, never
  # an HTML base element or the untrusted anchor itself.
  defp valid_link_context?(parameters, response_url) do
    case Map.fetch(parameters, "anchor") do
      :error ->
        true

      {:ok, anchor} ->
        context = resolve_link_reference(anchor, response_url)
        response_context = resolve_link_reference("", response_url)
        is_binary(context) and context == response_context
    end
  end

  defp resolve_link_reference(reference, response_url) when is_binary(reference) do
    with {:ok, uri} <- URI.new(reference) do
      uri = if is_nil(uri.scheme), do: URI.merge(response_url, uri), else: uri

      case uri do
        %URI{scheme: scheme, host: host, userinfo: nil}
        when scheme in ["http", "https"] and is_binary(host) and host != "" ->
          URI.to_string(uri)

        _ ->
          nil
      end
    else
      _ -> nil
    end
  rescue
    _ -> nil
  end

  defp resolve_link_reference(_reference, _response_url), do: nil

  # Link values are comma-separated, except inside a URI or quoted parameter.
  # Splitting on every comma could turn a quoted title into a false backlink.
  defp split_link_values(value), do: split_link_values(value, [], [], false, false, false)

  defp split_link_values(<<>>, values, current, _quoted, _in_uri, _escaped) do
    [current | values]
    |> Enum.reverse()
    |> Enum.map(&(Enum.reverse(&1) |> IO.iodata_to_binary()))
  end

  defp split_link_values(<<char, rest::binary>>, values, current, quoted, in_uri, escaped) do
    cond do
      escaped ->
        split_link_values(rest, values, [char | current], quoted, in_uri, false)

      quoted and char == ?\\ ->
        split_link_values(rest, values, [char | current], quoted, in_uri, true)

      not in_uri and char == ?" ->
        split_link_values(rest, values, [char | current], not quoted, in_uri, false)

      not quoted and char == ?< ->
        split_link_values(rest, values, [char | current], quoted, true, false)

      not quoted and char == ?> ->
        split_link_values(rest, values, [char | current], quoted, false, false)

      not quoted and not in_uri and char == ?, ->
        split_link_values(rest, [current | values], [], false, false, false)

      true ->
        split_link_values(rest, values, [char | current], quoted, in_uri, false)
    end
  end

  def maybe_put_rel_me("http" <> _ = target_page, profile_urls) when is_list(profile_urls) do
    {:ok, rel_me_hrefs} = parse(target_page)

    true = Enum.any?(rel_me_hrefs, fn x -> x in profile_urls end)

    "me"
  rescue
    _ -> nil
  end

  def maybe_put_rel_me(_, _) do
    nil
  end
end

# end of rel_me.ex
