# Project: Unfathomably group federation qualification
# File: group_delete_fallback_test.exs
# Purpose: Apply group-forwarded Deletes only with independent origin proof.
# Responsibilities: Cover a missing activity URL and protect a live object.
# This file does not authorize a group to impersonate a neighboring account.

defmodule Pleroma.Web.ActivityPub.Transmogrifier.GroupDeleteFallbackTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.Transmogrifier

  import Pleroma.Factory

  setup_all do: clear_config([:instance, :federating], true)

  test "a same-origin forwarded Delete applies when the author endpoint confirms removal" do
    {create, announce, object} = fixture()
    object_id = object["id"]
    activity_id = announce["object"]["id"]

    Tesla.Mock.mock(fn
      %{method: :get, url: ^activity_id} ->
        %Tesla.Env{status: 404, body: ""}

      %{method: :get, url: ^object_id} ->
        %Tesla.Env{status: 410, body: ""}

      request ->
        HttpRequestMock.request(request)
    end)

    assert {:ok, %Activity{data: %{"type" => "Delete"}}} =
             Transmogrifier.handle_incoming(announce)

    refute Activity.get_by_id(create.id)
    assert %Object{data: %{"type" => "Tombstone"}} = Object.get_by_ap_id(object_id)
  end

  test "a missing activity URL cannot delete an object that is still served" do
    {create, announce, object} = fixture()
    object_id = object["id"]
    activity_id = announce["object"]["id"]

    Tesla.Mock.mock(fn
      %{method: :get, url: ^activity_id} ->
        %Tesla.Env{status: 404, body: ""}

      %{method: :get, url: ^object_id} ->
        %Tesla.Env{
          status: 200,
          body: Jason.encode!(object),
          headers: HttpRequestMock.activitypub_object_headers()
        }

      request ->
        HttpRequestMock.request(request)
    end)

    assert {:error, _} = Transmogrifier.handle_incoming(announce)
    assert Activity.get_by_id(create.id)
    assert %Object{data: %{"type" => "Note"}} = Object.get_by_ap_id(object_id)
  end

  defp fixture do
    identity = Ecto.UUID.generate()
    actor_id = "https://piefed-fallback.example/u/#{identity}"
    group_id = "https://piefed-fallback.example/c/#{identity}"
    insert(:user, local: false, ap_id: actor_id)
    insert(:user, local: false, actor_type: "Group", ap_id: group_id)
    public = "https://www.w3.org/ns/activitystreams#Public"

    object = %{
      "id" => "https://piefed-fallback.example/comment/#{identity}",
      "type" => "Note",
      "actor" => actor_id,
      "attributedTo" => actor_id,
      "content" => "A group reply",
      "to" => [public],
      "cc" => [group_id],
      "audience" => group_id,
      "published" => "2026-11-06T00:00:00Z"
    }

    {:ok, create} =
      Transmogrifier.handle_incoming(%{
        "id" => "https://piefed-fallback.example/create/#{identity}",
        "type" => "Create",
        "actor" => actor_id,
        "to" => [public],
        "cc" => [group_id],
        "object" => object
      })

    announce = %{
      "id" => "https://piefed-fallback.example/announce/#{identity}",
      "type" => "Announce",
      "actor" => group_id,
      "to" => [public],
      "object" => %{
        "id" => "https://piefed-fallback.example/delete/#{identity}",
        "type" => "Delete",
        "actor" => actor_id,
        "object" => object["id"]
      }
    }

    {create, announce, object}
  end
end

# end of group_delete_fallback_test.exs
