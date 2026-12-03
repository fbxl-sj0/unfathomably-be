# Unfathomably canonical ActivityPub reference regressions.
# File: canonical_redirect_announce_test.exs
# Exercises a migrated permalink through incoming Announce ingestion.
# Does not trust a cross-origin payload as the old object's identity.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Object.CanonicalRedirectAnnounceTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  alias Pleroma.HTTP
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.Web.ActivityPub.Transmogrifier

  require Pleroma.Constants

  test "a boost resolves a migrated permalink to an independently known canonical object" do
    clear_config([:instance, :federating], true)
    clear_config([:activitypub, :sign_object_fetches], false)
    old_url = "https://old-blog.example/post"
    canonical_id = "https://new-blog.example/?p=123"
    author = insert(:user, local: false, ap_id: "https://new-blog.example/?author=1")
    booster = insert(:user, local: false)

    object =
      insert(:note,
        data: %{
          "id" => canonical_id,
          "type" => "Note",
          "actor" => author.ap_id,
          "attributedTo" => author.ap_id,
          "content" => "A migrated post",
          "to" => [Pleroma.Constants.as_public()],
          "cc" => [],
          "context" => canonical_id,
          "url" => old_url
        }
      )

    data = %{
      "id" => booster.ap_id <> "/boost/migrated-post",
      "type" => "Announce",
      "actor" => booster.ap_id,
      "object" => old_url,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [booster.follower_address]
    }

    with_mock HTTP, [:passthrough],
      request: fn :get, ^old_url, "", _headers, opts ->
        assert opts[:public_only]
        # HTTP owns redirect traversal; a synthetic response URL alone must
        # not substitute for the worker's observed document-resolution path.
        assert :ok =
                 DocumentBudget.follow(opts[:document_budget], "https://new-blog.example/post")

        {:ok,
         %Tesla.Env{
           status: 200,
           url: "https://new-blog.example/post",
           headers: [{"content-type", "application/activity+json"}],
           body: Jason.encode!(object.data)
         }}
      end do
      assert {:ok, activity} = Transmogrifier.handle_incoming(data)
      assert activity.data["object"] == canonical_id
    end
  end
end

# end of canonical_redirect_announce_test.exs
