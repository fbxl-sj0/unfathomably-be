# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2021 Pleroma Authors <https://pleroma.social/>
# Copyright (c) 2025 Akkoma Authors <https://akkoma.dev/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: collection_view_helper.ex
# Purpose: Render collection pages without confusing page length and known totals.
# Does not authorize collection access, resolve identities or fetch members.

defmodule Pleroma.Web.ActivityPub.CollectionViewHelper do
  alias Pleroma.Web.ActivityPub.Utils

  def collection_page_offset(collection, iri, page, show_items \\ true, total \\ nil) do
    offset = (page - 1) * 10
    items = Enum.slice(collection, offset, 10)
    items = Enum.map(items, fn user -> user.ap_id end)
    # This legacy offset helper receives the complete collection. If no valid
    # override is available, its full length is known, unlike the page length.
    total = if is_integer(total) and total >= 0, do: total, else: length(collection)

    map = %{
      "id" => "#{iri}?page=#{page}",
      "type" => "OrderedCollectionPage",
      "partOf" => iri,
      "totalItems" => total,
      "orderedItems" => if(show_items, do: items, else: [])
    }

    if offset + 10 < total do
      Map.put(map, "next", "#{iri}?page=#{page + 1}")
    else
      map
    end
  end

  def collection_page_keyset(
        display_items,
        pagination,
        limit \\ nil,
        skip_ap_context \\ false
      ) do
    %{
      "type" => "OrderedCollectionPage",
      "orderedItems" => display_items
    }
    |> Map.merge(pagination)
    |> maybe_omit_next(display_items, limit)
    |> maybe_add_activitypub_context(skip_ap_context)
  end

  defp maybe_omit_next(pagination, _items, nil), do: pagination

  defp maybe_omit_next(pagination, items, limit) when is_binary(limit) do
    case Integer.parse(limit) do
      {limit, ""} -> maybe_omit_next(pagination, items, limit)
      _ -> maybe_omit_next(pagination, items, nil)
    end
  end

  defp maybe_omit_next(pagination, items, limit) when is_number(limit) do
    if Enum.count(items) < limit do
      Map.delete(pagination, "next")
    else
      pagination
    end
  end

  defp maybe_add_activitypub_context(map, true), do: map
  defp maybe_add_activitypub_context(map, false), do: Map.merge(map, Utils.make_json_ld_header())
end

# end of collection_view_helper.ex
