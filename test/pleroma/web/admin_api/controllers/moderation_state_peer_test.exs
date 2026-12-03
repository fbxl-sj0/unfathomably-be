# Unfathomably moderation state: moderation_state_peer_test.exs
# Check per-status privacy and local content-warning decisions across remote edits.
# Uses isolated fixtures and incoming activities, not production federation.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.AdminAPI.ModerationStatePeerTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.CommonAPI

  setup do
    clear_config([:instance, :admin_privileges], [:messages_delete])
    clear_config([:mrf, :policies], [])
    admin = insert(:user, is_admin: true)
    token = insert(:oauth_token, user: admin, scopes: ["admin:write:statuses"])

    conn =
      build_conn()
      |> assign(:user, admin)
      |> assign(:token, token)
      |> put_req_header("content-type", "application/json")

    %{conn: conn, author: insert(:user)}
  end

  test "changing a content warning preserves a private status's own audience", context do
    {:ok, status} =
      CommonAPI.post(context.author, %{status: "private content", visibility: "private"})

    original = Object.normalize(status)
    conn = put(context.conn, path(status), %{"sensitive" => "true"})
    assert json_response(conn, :ok)["visibility"] == "private"
    updated = Repo.get!(Object, original.id)
    assert updated.data["sensitive"]

    assert Map.take(updated.data, ["to", "cc", "directMessage", "listMessage"]) ==
             Map.take(original.data, ["to", "cc", "directMessage", "listMessage"])
  end

  test "changing one status cannot transfer its content warning to another", context do
    {:ok, first} =
      CommonAPI.post(context.author, %{status: "first", visibility: "private", sensitive: true})

    {:ok, second} =
      CommonAPI.post(context.author, %{status: "second", visibility: "unlisted", sensitive: false})

    assert put(context.conn, path(first), %{"sensitive" => "false"}).status == 200
    first_object = Repo.get!(Object, Object.normalize(first).id)
    second_object = Repo.get!(Object, Object.normalize(second).id)
    refute first_object.data["sensitive"]
    refute second_object.data["sensitive"]
    assert second_object.data["to"] == Object.normalize(second).data["to"]
  end

  test "an admin content warning survives an authorized remote caption edit", context do
    remote = insert(:user, local: false)
    status = remote_status(remote)
    object = Object.normalize(status)
    assert put(context.conn, path(status), %{"sensitive" => "true"}).status == 200
    assert {:ok, _update} = remote_edit(remote, object, false)
    updated = Repo.get!(Object, object.id)
    assert updated.data["content"] == "remote edited content"
    assert updated.data["sensitive"]
  end

  test "a remote author can clear its own warning when no admin decision exists", _context do
    remote = insert(:user, local: false)
    status = remote_status(remote)
    object = Object.normalize(status)
    assert {:ok, _update} = remote_edit(remote, object, false)
    refute Repo.get!(Object, object.id).data["sensitive"]
  end

  test "a warning on one object does not lock another object by the same actor", context do
    remote = insert(:user, local: false)
    first = remote_status(remote)
    second = remote_status(remote)
    assert put(context.conn, path(first), %{"sensitive" => "true"}).status == 200
    object = Object.normalize(second)
    assert {:ok, _update} = remote_edit(remote, object, false)
    refute Repo.get!(Object, object.id).data["sensitive"]
  end

  defp path(status), do: "/api/pleroma/admin/statuses/#{status.id}"

  defp remote_status(remote) do
    # Use a genuine incoming Create. The general note factory uses a local
    # object ID even with a remote author, which correctly fails Update's
    # object/actor origin check and cannot qualify a remote-edit workflow.
    object = %{
      "id" => remote.ap_id <> "/objects/" <> FlakeId.get(),
      "type" => "Note",
      "attributedTo" => remote.ap_id,
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "cc" => [remote.follower_address],
      "content" => "original remote content",
      "summary" => "",
      "sensitive" => true,
      "published" => DateTime.utc_now() |> DateTime.to_iso8601()
    }

    assert {:ok, activity} =
             Transmogrifier.handle_incoming(%{
               "id" => remote.ap_id <> "/activities/" <> FlakeId.get(),
               "type" => "Create",
               "actor" => remote.ap_id,
               "to" => object["to"],
               "cc" => object["cc"],
               "object" => object
             })

    activity
  end

  defp remote_edit(remote, object, sensitive) do
    updated =
      Map.merge(object.data, %{
        "sensitive" => sensitive,
        "content" => "remote edited content",
        "updated" => DateTime.utc_now() |> DateTime.to_iso8601()
      })

    Transmogrifier.handle_incoming(%{
      "type" => "Update",
      "actor" => remote.ap_id,
      "id" => remote.ap_id <> "/updates/" <> FlakeId.get(),
      "to" => object.data["to"],
      "cc" => object.data["cc"],
      "object" => updated
    })
  end
end

# end of moderation_state_peer_test.exs
