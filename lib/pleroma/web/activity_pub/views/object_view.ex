# Project: Unfathomably ActivityPub object representations
# File: object_view.ex
# Purpose: Render protocol objects and their paginated collections.
# Responsibilities: Preserve canonical IDs and omit internal access metadata.
# Does not authorize requests, persist objects or schedule federation.

# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.ObjectView do
  use Pleroma.Web, :view
  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.BlindRecipients
  alias Pleroma.Web.ActivityPub.CollectionViewHelper
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.ControllerHelper

  def render("object.json", %{object: %Object{data: %{"type" => "Tombstone"} = data}}) do
    # The persisted audience is an access rule, not part of the deletion
    # representation. Do not run normal post enrichment on erased content.
    Utils.make_json_ld_header()
    |> Map.merge(Map.take(data, ["id", "type", "formerType", "deleted"]))
  end

  def render("object.json", %{object: %Object{} = object}) do
    base = Utils.make_json_ld_header(object.data)

    additional = Transmogrifier.prepare_object(object.data)
    base |> Map.merge(additional) |> BlindRecipients.omit()
  end

  def render("object.json", %{object: %Activity{} = activity}) do
    {:ok, ap_data} = Transmogrifier.prepare_outgoing(activity.data)
    BlindRecipients.omit(ap_data)
  end

  def render("object_replies.json", %{
        conn: conn,
        render_params: %{object_ap_id: object_ap_id, page: "true"} = params
      }) do
    params = Map.put_new(params, :limit, 40)

    items = ActivityPub.fetch_objects_for_replies_collection(object_ap_id, params)
    display_items = map_reply_collection_items(items)
    pagination = ControllerHelper.get_pagination_fields(conn, items, %{}, :asc)

    CollectionViewHelper.collection_page_keyset(display_items, pagination, params[:limit])
  end

  def render(
        "object_replies.json",
        %{render_params: %{object_ap_id: object_ap_id} = params} = opts
      ) do
    params =
      params
      |> Map.drop([:max_id, :min_id, :since_id, :object_ap_id])
      |> Map.put_new(:limit, 40)
      |> Map.put(:total, true)

    %{total: total, items: items} =
      ActivityPub.fetch_objects_for_replies_collection(object_ap_id, params)

    display_items = map_reply_collection_items(items)
    first_pagination = reply_collection_first_pagination(items, opts)

    collection = %{
      "id" => object_ap_id <> "/replies",
      "type" => "OrderedCollection",
      "totalItems" => total
    }

    collection =
      if total > 0 do
        first_page =
          CollectionViewHelper.collection_page_keyset(
            display_items,
            first_pagination,
            params[:limit],
            true
          )

        Map.put(collection, "first", first_page)
      else
        collection
      end

    if params[:skip_ap_ctx] do
      collection
    else
      Map.merge(collection, Utils.make_json_ld_header())
    end
  end

  def render("context.json", %{conn: conn, context: context, activities: activities}) do
    first = context_page(conn, context, activities, %{"page" => true})

    Utils.make_json_ld_header()
    |> Map.merge(%{
      "id" => context,
      "type" => "OrderedCollection",
      "first" => first
    })
  end

  def render("context_items.json", %{
        conn: conn,
        context: context,
        activities: activities,
        page: true
      }) do
    context_page(conn, context, activities, %{})
    |> Map.merge(Utils.make_json_ld_header())
  end

  def render("context_items.json", %{conn: conn, context: context, activities: activities}) do
    first = context_page(conn, context, activities, %{"page" => true})

    Utils.make_json_ld_header()
    |> Map.merge(%{
      "id" => context <> "/items",
      "type" => "OrderedCollection",
      "first" => first
    })
  end

  defp map_reply_collection_items(items), do: Enum.map(items, fn %{ap_id: ap_id} -> ap_id end)

  defp context_page(conn, context, activities, extra_params) do
    items =
      Enum.flat_map(activities, fn activity ->
        case Object.normalize(activity, fetch: false) do
          %Object{data: %{"id" => id}} when is_binary(id) -> [id]
          _ -> []
        end
      end)

    pagination = ControllerHelper.get_pagination_fields(conn, activities, extra_params, :desc)

    %{
      "id" => Phoenix.Controller.current_url(conn, extra_params),
      "type" => "OrderedCollectionPage",
      "partOf" => context <> "/items",
      # Context queries have a stable keyset order. Advertise it explicitly
      # for peers that store ordered remote threads, while retaining the
      # older items alias for clients of our previous collection response.
      "orderedItems" => items,
      "items" => items
    }
    |> Map.merge(pagination)
    |> maybe_omit_context_next(items)
  end

  defp maybe_omit_context_next(page, items) when length(items) < 40, do: Map.delete(page, "next")
  defp maybe_omit_context_next(page, _items), do: page

  defp reply_collection_first_pagination(items, %{conn: %Plug.Conn{} = conn}) do
    pagination = ControllerHelper.get_pagination_fields(conn, items, %{"page" => true}, :asc)
    Map.put(pagination, "id", Phoenix.Controller.current_url(conn, %{"page" => true}))
  end

  defp reply_collection_first_pagination(items, %{render_params: %{object_ap_id: object_ap_id}}) do
    pagination = %{
      "id" => object_ap_id <> "/replies?page=true",
      "partOf" => object_ap_id <> "/replies"
    }

    case items do
      [] ->
        pagination

      _ ->
        next_id = object_ap_id <> "/replies?page=true&min_id=#{List.last(items)[:id]}"
        Map.put(pagination, "next", next_id)
    end
  end
end

# end of object_view.ex
