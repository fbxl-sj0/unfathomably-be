# Pleroma: A lightweight social networking server
# SPDX-License-Identifier: AGPL-3.0-only
#
# Project: Unfathomably native discovery
# File: native_feed_filters.ex
# Purpose: Apply bounded media/tag facets before native timeline pagination.
# Responsibilities: Safe JSON shape handling and native public query options.
# This file does not fetch media, resolve actors or infer types from hostnames.

defmodule Pleroma.Web.ActivityPub.NativeFeedFilters do
  import Ecto.Query

  @filter_keys ~w[native_media_types native_exclude_media_types native_tags native_exclude_tags]a
  @media_types ~w[image audio video file]

  # ActivityStreams permits an attachment or url to be a single object or a
  # list. Prefer the descriptor's MIME type; otherwise inspect all typed links.
  # A Document wrapper around image/video links is not itself an extra file.
  # Root media objects need no attachment, while arbitrary Note URLs are not
  # media. Every predicate remains a bound parameter on the existing query.
  @media_match """
  EXISTS (
    SELECT 1
    FROM (SELECT ?::jsonb AS data) AS native_data
    CROSS JOIN LATERAL (
      SELECT data AS descriptor, true AS root_object
      UNION ALL
      SELECT attachment, false
      FROM jsonb_array_elements(
        CASE jsonb_typeof(data->'attachment')
          WHEN 'array' THEN data->'attachment'
          WHEN 'object' THEN jsonb_build_array(data->'attachment')
          ELSE '[]'::jsonb
        END
      ) AS attachments(attachment)
    ) AS descriptors
    CROSS JOIN LATERAL (
      SELECT ARRAY(
        SELECT regexp_replace(
          lower(type_name #>> '{}'),
          '^(https://www[.]w3[.]org/ns/activitystreams#|http://www[.]w3[.]org/ns/activitystreams#|as:)',
          ''
        )
        FROM jsonb_array_elements(
          CASE jsonb_typeof(descriptor->'type')
            WHEN 'array' THEN descriptor->'type'
            WHEN 'string' THEN jsonb_build_array(descriptor->'type')
            ELSE '[]'::jsonb
          END
        ) AS types(type_name)
        WHERE jsonb_typeof(type_name) = 'string'
      ) AS names
    ) AS declared_types
    LEFT JOIN LATERAL (
      SELECT lower(descriptor->>'mediaType') AS mime
      WHERE jsonb_typeof(descriptor->'mediaType') = 'string'
        AND btrim(descriptor->>'mediaType') <> ''
      UNION ALL
      SELECT lower(link->>'mediaType') AS mime
      FROM jsonb_array_elements(
        CASE jsonb_typeof(descriptor->'url')
          WHEN 'array' THEN descriptor->'url'
          WHEN 'object' THEN jsonb_build_array(descriptor->'url')
          ELSE '[]'::jsonb
        END
      ) AS links(link)
      WHERE NOT (
        coalesce(jsonb_typeof(descriptor->'mediaType'), '') = 'string'
        AND btrim(coalesce(descriptor->>'mediaType', '')) <> ''
      ) AND jsonb_typeof(link->'mediaType') = 'string'
        AND btrim(link->>'mediaType') <> ''
    ) AS media ON true
    CROSS JOIN LATERAL (
      SELECT unnest(CASE
        WHEN mime LIKE 'image/%' THEN ARRAY['image']
        WHEN mime LIKE 'audio/%' THEN ARRAY['audio']
        WHEN mime LIKE 'video/%' THEN ARRAY['video']
        WHEN mime LIKE 'application/%' OR mime LIKE 'text/%' OR mime LIKE 'model/%' THEN ARRAY['file']
        WHEN names && ARRAY['image', 'audio', 'video'] THEN ARRAY(
          SELECT name FROM unnest(names) AS candidate(name)
          WHERE name IN ('image', 'audio', 'video')
        )
        WHEN 'document' = ANY(names) THEN ARRAY['file']
        ELSE ARRAY[]::text[]
      END) AS kind
    ) AS classified
    WHERE (
      NOT root_object OR names && ARRAY['image', 'audio', 'video', 'document']
    ) AND kind = ANY(?)
  )
  """

  # Rendering is pure and shares SQL semantics. In AS2, a type may be a string
  # or a list and may use an ActivityStreams namespace. Specific Image/Audio/
  # Video types supersede the generic Document fallback, not the declared MIME.
  def media_types(%{} = object) do
    root =
      if Enum.any?(object_types(object["type"]), &(&1 in ~w[audio video image document])),
        do: [object],
        else: []

    kinds =
      (root ++ List.wrap(object["attachment"]))
      |> Enum.flat_map(&descriptor_types/1)
      |> MapSet.new()

    Enum.filter(@media_types, &MapSet.member?(kinds, &1))
  end

  def media_types(_object), do: []

  defp descriptor_types(%{} = descriptor) do
    mimes = descriptor_mimes(descriptor)
    candidates = if mimes == [], do: [nil], else: mimes

    candidates
    |> Enum.flat_map(&descriptor_type(&1, descriptor["type"]))
  end

  defp descriptor_types(_descriptor), do: []

  defp descriptor_mimes(descriptor) do
    if usable_mime?(descriptor["mediaType"]) do
      [descriptor["mediaType"]]
    else
      descriptor["url"] |> List.wrap() |> Enum.flat_map(&link_mime/1)
    end
  end

  defp link_mime(%{"mediaType" => mime}), do: if(usable_mime?(mime), do: [mime], else: [])
  defp link_mime(_link), do: []

  # PostgreSQL btrim() removes ASCII spaces, not all Unicode whitespace.
  defp usable_mime?(mime), do: is_binary(mime) and String.trim(mime, " ") != ""
  defp downcase_type(type) when is_binary(type), do: String.downcase(type)
  defp downcase_type(_type), do: nil

  defp object_types(type) do
    type
    |> List.wrap()
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&normalize_object_type/1)
  end

  defp normalize_object_type(type) do
    case String.downcase(type) do
      "https://www.w3.org/ns/activitystreams#" <> name -> name
      "http://www.w3.org/ns/activitystreams#" <> name -> name
      "as:" <> name -> name
      name -> name
    end
  end

  defp descriptor_type(mime, type) do
    case downcase_type(mime) do
      "image/" <> _subtype -> ["image"]
      "audio/" <> _subtype -> ["audio"]
      "video/" <> _subtype -> ["video"]
      "application/" <> _subtype -> ["file"]
      "text/" <> _subtype -> ["file"]
      "model/" <> _subtype -> ["file"]
      _mime -> media_root_types(type)
    end
  end

  defp media_root_types(type) do
    types = object_types(type)
    kinds = Enum.filter(types, &(&1 in ~w[image audio video]))
    if kinds == [] and "document" in types, do: ["file"], else: kinds
  end

  def requested?(params) do
    Enum.any?(@filter_keys, fn key -> params[key] not in [nil, []] end)
  end

  # This entrypoint belongs to the public native endpoint, whose schema has no
  # ordinary tag options. Reuse indexed hashtag filtering and normalization;
  # peer-local database tag IDs must never be interpreted as local identities.
  def tag_options(%{only_native: true} = params) do
    params
    |> alias_tags(:native_tags, :tag)
    |> alias_tags(:native_exclude_tags, :tag_reject)
  end

  def tag_options(params), do: params

  defp alias_tags(params, source, target) do
    case params[source] do
      [_ | _] = tags -> Map.put(params, target, tags)
      _ -> params
    end
  end

  def restrict(query, %{only_native: true} = opts) do
    include = bounded_types(opts[:native_media_types])
    exclude = bounded_types(opts[:native_exclude_media_types])

    if opts[:skip_preload] && (include != [] || exclude != []) do
      raise ArgumentError, "Native media filtering requires the object join"
    end

    query
    |> include_types(include)
    |> exclude_types(exclude)
  end

  def restrict(query, _opts), do: query

  defp bounded_types(types) when is_list(types) do
    types
    |> Enum.filter(&(&1 in @media_types))
    |> Enum.uniq()
    |> Enum.take(length(@media_types))
  end

  defp bounded_types(_types), do: []

  defp include_types(query, []), do: query

  defp include_types(query, types) do
    from([_activity, object] in query, where: fragment(@media_match, object.data, ^types))
  end

  defp exclude_types(query, []), do: query

  defp exclude_types(query, types) do
    from([_activity, object] in query, where: not fragment(@media_match, object.data, ^types))
  end
end

# end of native_feed_filters.ex
