# Project: Unfathomably ActivityPub group collections
# File: group_collection_visibility_integrity_test.exs
# Purpose: Keep collection reads aligned with object-level privacy.
# Responsibilities: Anonymous, owner and recipient GET/HEAD regressions.
# This file does not create an actor-private flag or bypass remote signatures.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.GroupCollectionVisibilityIntegrityTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.CommonAPI

  setup do
    clear_config([:external_user_sync], false)
    clear_config([:instance, :federating], true)
    clear_config([:activitypub, :authorized_fetch_mode], false)
    group = insert(:user, actor_type: "Group", is_locked: true)
    recipient = insert(:user)
    {:ok, public} = CommonAPI.post(group, %{status: "public group entry", visibility: "public"})

    {:ok, private} =
      CommonAPI.post(group, %{
        status: "@#{recipient.nickname} private group entry",
        visibility: "direct"
      })

    {:ok, local} = CommonAPI.post(group, %{status: "local-only group entry", visibility: "local"})
    %{group: group, recipient: recipient, public: public, private: private, local: local}
  end

  test "anonymous group outbox includes public but not direct or local-only entries", context do
    result =
      context.conn |> ap_get(context.group.ap_id <> "/outbox?page=true") |> json_response(200)

    body = Jason.encode!(result)
    assert String.contains?(body, object_id(context.public))
    refute String.contains?(body, object_id(context.private))
    refute String.contains?(body, object_id(context.local))
  end

  test "owner outbox totals do not contaminate the anonymous cache", context do
    endpoint = context.group.ap_id <> "/outbox"
    anonymous = context.conn |> ap_get(endpoint) |> json_response(200)
    owner = context.conn |> assign(:user, context.group) |> ap_get(endpoint) |> json_response(200)
    again = build_conn() |> ap_get(endpoint) |> json_response(200)
    assert owner["totalItems"] > anonymous["totalItems"]
    assert again["totalItems"] == anonymous["totalItems"]
  end

  test "featured group entries remain public despite private and local-only pins", context do
    pins =
      [context.public, context.private, context.local]
      |> Map.new(fn activity -> {object_id(activity), "2026-10-06T00:00:00Z"} end)

    {:ok, _} =
      User.update_and_set_cache(Ecto.Changeset.change(context.group, pinned_objects: pins))

    result =
      context.conn |> ap_get(context.group.ap_id <> "/collections/featured") |> json_response(200)

    body = Jason.encode!(result)
    assert String.contains?(body, object_id(context.public))
    refute String.contains?(body, object_id(context.private))
    refute String.contains?(body, object_id(context.local))
    assert result["totalItems"] == 1
  end

  test "anonymous GET and HEAD cannot expose a private replies collection", context do
    endpoint = object_id(context.private) <> "/replies"
    assert context.conn |> ap_get(endpoint) |> response(404)

    assert build_conn()
           |> put_req_header("accept", "application/activity+json")
           |> head(endpoint)
           |> response(404)
  end

  test "the addressed recipient can read the private replies collection", context do
    endpoint = object_id(context.private) <> "/replies"
    assert context.conn |> assign(:user, context.recipient) |> ap_get(endpoint) |> response(200)

    assert build_conn()
           |> assign(:user, context.recipient)
           |> put_req_header("accept", "application/activity+json")
           |> head(endpoint)
           |> response(200)
  end

  test "anonymous and unrelated readers cannot expose private context roots or pages", context do
    endpoint = Object.normalize(context.private).data["context"]
    outsider = insert(:user)

    for path <- [endpoint, endpoint <> "/items"] do
      assert build_conn() |> ap_get(path) |> response(404)
      assert build_conn() |> assign(:user, outsider) |> ap_get(path) |> response(404)

      assert build_conn()
             |> put_req_header("accept", "application/activity+json")
             |> head(path)
             |> response(404)
    end
  end

  test "private context roots and pages remain readable by their recipient", context do
    endpoint = Object.normalize(context.private).data["context"]

    for path <- [endpoint, endpoint <> "/items"] do
      assert build_conn() |> assign(:user, context.recipient) |> ap_get(path) |> response(200)

      assert build_conn()
             |> assign(:user, context.recipient)
             |> put_req_header("accept", "application/activity+json")
             |> head(path)
             |> response(200)
    end
  end

  defp ap_get(conn, endpoint) do
    conn |> put_req_header("accept", "application/activity+json") |> get(endpoint)
  end

  defp object_id(activity), do: Object.normalize(activity).data["id"]
end

# end of group_collection_visibility_integrity_test.exs
