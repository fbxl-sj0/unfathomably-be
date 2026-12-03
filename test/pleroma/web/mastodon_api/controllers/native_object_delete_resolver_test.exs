# Unfathomably BE
# ----------------
#
# File: native_object_delete_resolver_test.exs
#
# Purpose:
#   Keep deleted native objects out of live discovery results.
#
# Responsibilities:
#   - verify a local native object is resolvable before deletion
#   - verify its URI resolves as not found after the Delete is applied
#
# This file intentionally does not contact remote federation peers.

defmodule Pleroma.Web.MastodonAPI.NativeObjectDeleteResolverTest do
  use Pleroma.Web.ConnCase

  @moduletag needs_streamer: true

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    oauth_access(["read:search", "write:statuses"])
  end

  test "deleted native objects no longer resolve as live statuses", %{
    conn: conn,
    token: token,
    user: user
  } do
    created =
      conn
      |> post("/api/v1/discovery/native-objects", %{
        "content" => "A ticket deleted during the native workflow regression test.",
        "fields" => %{
          "repository" => "https://social.fbxl.net/projects/unfathomably",
          "ticket_kind" => "bug"
        },
        "template" => "software",
        "title" => "Deleted native resolver regression",
        "visibility" => "public"
      })
      |> json_response(200)

    object_uri = created["uri"]
    assert is_binary(object_uri)

    before_delete =
      conn
      |> recycle()
      |> assign(:user, user)
      |> assign(:token, token)
      |> get("/api/v1/discovery/native-objects/resolve", %{"q" => object_uri})
      |> json_response(200)

    assert before_delete["result_type"] in ["resource", "status"]

    conn
    |> recycle()
    |> assign(:user, user)
    |> assign(:token, token)
    |> delete("/api/v1/statuses/#{created["id"]}")
    |> json_response(200)

    after_delete =
      conn
      |> recycle()
      |> assign(:user, user)
      |> assign(:token, token)
      |> get("/api/v1/discovery/native-objects/resolve", %{"q" => object_uri})
      |> json_response(200)

    assert after_delete == %{"result_type" => "not_found"}
  end
end

# end of test/pleroma/web/mastodon_api/controllers/native_object_delete_resolver_test.exs
