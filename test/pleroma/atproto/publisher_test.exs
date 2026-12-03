# Unfathomably BE
# ----------------
#
# File: test/pleroma/atproto/publisher_test.exs
#
# Purpose:
#   Verify local ActivityPub post preparation for AT Protocol repositories.
#
# Responsibilities:
#   - recover explicit mentions from addressed local projection actors
#   - preserve authored plain-text spacing instead of rendered HTML artifacts
#
# This file intentionally does NOT contact a PDS or exercise credentials.

defmodule Pleroma.ATProto.PublisherTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  require Pleroma.Constants

  alias Pleroma.ATProto.Identity
  alias Pleroma.ATProto.Publisher
  alias Pleroma.Repo

  test "publishes an explicitly addressed Bluesky projection as a native mention" do
    projection = insert(:user, local: true, nickname: "atproto_alice")

    %Identity{}
    |> Identity.changeset(%{
      user_id: projection.id,
      did: "did:plc:alice",
      handle: "alice.example"
    })
    |> Repo.insert!()

    data = %{
      "actor" => "https://local.example/users/author",
      "content" =>
        ~s(hello <span class="h-card"><a class="mention" href="#{projection.ap_id}">@atproto_alice</a></span> there),
      "source" => %{
        "content" => "hello @atproto_alice there",
        "mediaType" => "text/plain"
      },
      "tag" => [],
      "to" => [Pleroma.Constants.as_public(), projection.ap_id]
    }

    assert {"hello @alice.example there", [facet]} = Publisher.prepare_rich_text(data)

    assert facet["features"] == [
             %{
               "$type" => "app.bsky.richtext.facet#mention",
               "did" => "did:plc:alice"
             }
           ]

    assert facet["index"] == %{"byteStart" => 6, "byteEnd" => 20}
  end

  test "accepts public base posts but rejects private and local-only posts" do
    public = Pleroma.Constants.as_public()
    base = %{"type" => "Note", "to" => [public], "cc" => []}

    assert Publisher.exportable_post?(base)
    assert Publisher.exportable_post?(%{base | "to" => [], "cc" => [public]})
    refute Publisher.exportable_post?(%{base | "to" => ["https://local.example/users/alice"]})
    refute Publisher.exportable_post?(Map.put(base, "localOnly", true))
    refute Publisher.exportable_post?(Map.put(base, "unfathomably:atproto_export", false))
  end

  test "turns an over-limit base post into a linked Bluesky excerpt" do
    permalink = "https://local.example/objects/complete-post"

    assert {:ok, text, facets} =
             Publisher.prepare_post_text(%{
               "id" => permalink,
               "content" => String.duplicate("long post text ", 40),
               "tag" => []
             })

    assert String.length(text) <= 300
    assert byte_size(text) <= 3_000
    assert String.ends_with?(text, permalink)

    assert Enum.any?(facets, fn facet ->
             facet["features"] == [
               %{"$type" => "app.bsky.richtext.facet#link", "uri" => permalink}
             ]
           end)
  end
end

# end of test/pleroma/atproto/publisher_test.exs
