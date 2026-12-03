# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: attachment_validator.ex
# Purpose: Normalize and validate remote ActivityPub attachment metadata.
# Responsibilities: Validate safe media URLs and preserve attachment MIME data.
# This file does not fetch media or modify uploaded bytes.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.AttachmentValidator do
  use Ecto.Schema

  alias Pleroma.EctoType.ActivityPub.ObjectValidators

  import Ecto.Changeset

  @primary_key false
  # Remote objects occasionally contain very large representation arrays. A
  # status renderer needs a small set of usable alternatives, not an unbounded
  # copy of peer-controlled metadata.
  @max_url_candidates 32
  @unknown_media_types [nil, "", "application/octet-stream"]
  @guessable_media_types ~w[image video audio]

  embedded_schema do
    field(:id, :string)
    field(:type, :string, default: "Link")
    field(:href, ObjectValidators.Uri)
    field(:mediaType, ObjectValidators.MIME, default: "application/octet-stream")
    field(:name, :string)
    field(:summary, :string)
    field(:blurhash, :string)
    field(:size, :integer)

    embeds_many :url, UrlObjectValidator, primary_key: false do
      field(:type, :string, default: "Link")
      field(:href, ObjectValidators.Uri)
      field(:mediaType, ObjectValidators.MIME, default: "application/octet-stream")
      field(:width, :integer)
      field(:height, :integer)
      field(:size, :integer)
    end
  end

  def cast_and_validate(data) do
    data
    |> cast_data()
    |> validate_data()
  end

  def cast_data(data) do
    %__MODULE__{}
    |> changeset(data)
  end

  def changeset(struct, data) do
    data =
      data
      |> fix_media_type()
      |> fix_url()
      |> fix_url_media_types()

    # Media targets have been normalized into :url. An unrelated raw href must
    # not override that representation or invalidate an otherwise safe URL.
    data =
      if data["type"] in ~w[Document Audio Image Video],
        do: Map.delete(data, "href"),
        else: data

    struct
    |> cast(data, [:id, :type, :href, :mediaType, :name, :summary, :blurhash, :size])
    |> validate_number(:size, greater_than_or_equal_to: 0)
    |> cast_embed(:url, with: &url_changeset/2)
  end

  def url_changeset(struct, data) do
    data = fix_media_type(data)

    struct
    |> cast(data, [:type, :href, :mediaType, :width, :height, :size])
    |> validate_inclusion(:type, ["Link"])
    |> validate_number(:size, greater_than_or_equal_to: 0)
    |> validate_required([:type, :href, :mediaType])
  end

  def fix_media_type(data) do
    media_type =
      Enum.find([data["mediaType"], data["mimeType"]], &(&1 not in @unknown_media_types)) ||
        guess_media_type(data) || "application/octet-stream"

    Map.put(data, "mediaType", media_type)
  end

  # Some peers omit attachment MIME metadata. A safe URL extension or the
  # ActivityPub media type can still tell clients how to display the link.
  defp guess_media_type(data) do
    media_type_from_extension(media_href(data)) || media_type_from_object_type(data["type"])
  end

  defp media_href(data) do
    case Map.get(data, "url") do
      href when is_binary(href) ->
        href

      %{} = url ->
        Map.get(url, "href") || Map.get(url, "url") || Map.get(data, "href")

      urls when is_list(urls) ->
        urls
        |> Enum.take(@max_url_candidates)
        |> Enum.find_value(fn
          %{} = url -> Map.get(url, "href") || Map.get(url, "url")
          _url -> nil
        end) || Map.get(data, "href")

      _url ->
        Map.get(data, "href")
    end
  end

  defp media_type_from_extension(href) when is_binary(href) do
    with %URI{scheme: scheme, host: host, userinfo: nil, path: path}
         when scheme in ["http", "https"] and is_binary(host) and host != "" and
                is_binary(path) <- URI.parse(href),
         media_type <- MIME.from_path(path),
         [kind, subtype] when kind in @guessable_media_types and subtype != "" <-
           String.split(media_type, "/", parts: 2) do
      media_type
    else
      _other -> nil
    end
  rescue
    _error -> nil
  end

  defp media_type_from_extension(_href), do: nil

  defp media_type_from_object_type("Image"), do: "image/*"
  defp media_type_from_object_type("Video"), do: "video/*"
  defp media_type_from_object_type("Audio"), do: "audio/*"
  defp media_type_from_object_type(_type), do: nil

  # A URL alternative without usable MIME data inherits the attachment type.
  defp fix_url_media_types(%{"url" => urls, "mediaType" => media_type} = data)
       when is_list(urls) do
    Map.put(data, "url", Enum.map(urls, &fix_url_media_type(&1, media_type)))
  end

  defp fix_url_media_types(data), do: data

  defp fix_url_media_type(%{} = url, media_type) do
    url = fix_media_type(url)

    if url["mediaType"] in @unknown_media_types do
      Map.put(url, "mediaType", media_type)
    else
      url
    end
  end

  defp fix_url_media_type(url, _media_type), do: url

  defp handle_href(href, mediaType, data) do
    [
      %{
        "href" => href,
        "type" => "Link",
        "mediaType" => mediaType,
        "width" => data["width"],
        "height" => data["height"],
        "size" => data["size"]
      }
    ]
  end

  defp fix_url(data) do
    cond do
      data["type"] == "Link" and is_binary(data["href"]) ->
        data

      is_binary(data["url"]) ->
        Map.put(
          data,
          "url",
          normalize_url_candidates(handle_href(data["url"], data["mediaType"], data))
        )

      is_binary(data["href"]) and data["url"] == nil ->
        Map.put(
          data,
          "url",
          normalize_url_candidates(handle_href(data["href"], data["mediaType"], data))
        )

      is_map(data["url"]) ->
        # Compacted Link objects have the same meaning as a one-element URL
        # array. Keep the parent MIME type when the Link omits it.
        candidate = Map.put_new(data["url"], "mediaType", data["mediaType"])
        Map.put(data, "url", normalize_url_candidates([candidate]))

      is_list(data["url"]) ->
        Map.put(data, "url", normalize_url_candidates(data["url"]))

      true ->
        data
    end
  end

  @doc false
  def normalize_url_candidates(candidates) when is_list(candidates) do
    candidates
    |> Enum.take(@max_url_candidates)
    |> Enum.reduce([], fn
      %{} = candidate, normalized ->
        href = candidate["href"] || candidate["url"]

        if safe_http_url?(href) do
          candidate =
            candidate
            |> Map.put("href", href)
            |> Map.delete("url")
            |> Map.put("type", "Link")

          [candidate | normalized]
        else
          normalized
        end

      _candidate, normalized ->
        normalized
    end)
    |> Enum.reverse()
  end

  def normalize_url_candidates(_candidates), do: []

  defp safe_http_url?(url) when is_binary(url) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host, userinfo: nil}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        true

      _ ->
        false
    end
  rescue
    _ -> false
  end

  defp safe_http_url?(_url), do: false

  defp validate_data(cng) do
    cng
    |> validate_inclusion(:type, ~w[Link Document Audio Image Video])
    |> validate_required([:mediaType, :type])
    |> validate_attachment_target()
  end

  defp validate_attachment_target(cng) do
    case {get_field(cng, :type), get_field(cng, :href)} do
      {"Link", href} when is_binary(href) ->
        cng
        |> validate_required([:href])
        |> validate_link_href()

      {"Link", _href} ->
        validate_media_urls(cng)

      {_media_type, _href} ->
        validate_media_urls(cng)
    end
  end

  # Ecto's validate_required/3 does not validate embeds_many fields. Require a
  # usable representation explicitly after unsafe URL candidates are removed.
  defp validate_media_urls(cng) do
    case get_field(cng, :url) do
      [_ | _] -> cng
      _ -> add_error(cng, :url, "can't be blank", validation: :required)
    end
  end

  defp validate_link_href(cng) do
    case get_field(cng, :href) do
      href when is_binary(href) ->
        if safe_http_url?(href) do
          cng
        else
          add_error(cng, :href, "must be an HTTP(S) URL without user information")
        end

      _ ->
        cng
    end
  end
end

# end of attachment_validator.ex
