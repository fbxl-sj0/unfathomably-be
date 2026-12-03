# Unfathomably publishing discovery contracts
# File: publishing_preview_contract_test.exs
# Purpose: Qualify readable, bounded, warning-aware publication metadata.
# Does not fetch external documents or claim nanopublication interoperability.

defmodule Pleroma.Web.ActivityPub.PublishingPreviewContractTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  require Pleroma.Constants

  alias Pleroma.Web.ActivityPub.PublishingDiscovery

  @families ~w[bookmarks longform publishing]

  for family <- @families do
    test "#{family} names are visible plain text, not markup or active content" do
      object =
        publication(unquote(family), %{
          "name" =>
            "<script>HIDDEN</script><style>CSS</style><template>TEMPLATE</template><b>Readable &amp; useful</b>\n title"
        })

      assert item(object, unquote(family)).title == "Readable & useful title"
    end

    test "#{family} explicit names use the same bounded grapheme budget as fallbacks" do
      text = String.duplicate("e\u0301", 190)
      object = publication(unquote(family), %{"name" => "<b>#{text}</b>"})
      title = item(object, unquote(family)).title
      assert String.valid?(title)
      assert String.length(title) == 160
      assert title == String.duplicate("e\u0301", 160)
    end

    test "#{family} empty markup names fall back to meaningful body text" do
      object =
        publication(unquote(family), %{
          "name" => "<b> </b>",
          "content" => "<p>Useful\n body text</p>"
        })

      assert item(object, unquote(family)).title == "Useful body text"
    end

    test "#{family} sensitive unnamed posts do not expose body-derived titles or links" do
      object =
        publication(unquote(family), %{
          "sensitive" => true,
          "summary" => "<b>Content warning</b>",
          "content" =>
            "<p>SECRET BODY <a href=\"https://secret.example/page\">SECRET LINK</a></p>"
        })

      entry = item(object, unquote(family))
      assert entry.title == "Content warning"
      refute inspect(entry) =~ "SECRET"
      refute inspect(entry) =~ "secret.example"
      assert entry.target_url == nil
    end

    test "#{family} sensitive explicit labels remain readable without copying body text" do
      object =
        publication(unquote(family), %{
          "name" => "<b>Authored title</b>",
          "sensitive" => true,
          "summary" => "Warning",
          "content" => "BODY MUST NOT BECOME A TEASER"
        })

      entry = item(object, unquote(family))
      assert entry.title == "Authored title"
      refute inspect(entry) =~ "BODY MUST"
    end
  end

  for {value, expected} <- [
        {"CC-BY-4.0", "CC-BY-4.0"},
        {"https://creativecommons.org/licenses/by/4.0/",
         "https://creativecommons.org/licenses/by/4.0/"},
        {"http://creativecommons.org/licenses/by/4.0/",
         "http://creativecommons.org/licenses/by/4.0/"},
        {%{"@id" => "https://license.example/terms"}, "https://license.example/terms"},
        {[nil, %{"@id" => "https://license.example/terms"}], "https://license.example/terms"},
        {"<b>All rights reserved</b>", "All rights reserved"}
      ] do
    test "preserves licence metadata #{inspect(value)}" do
      object = publication("publishing", %{"license" => unquote(Macro.escape(value))})
      assert item(object, "publishing").licence == unquote(expected)
    end
  end

  test "a full DCTerms licence identifier survives discovery" do
    object =
      publication("longform", %{
        "http://purl.org/dc/terms/license" => %{"@id" => "https://license.example/terms"}
      })

    assert item(object, "longform").licence == "https://license.example/terms"
  end

  test "a bookmark keeps canonical status identity separate from its linked page" do
    object =
      publication("bookmarks", %{
        "name" => nil,
        "content" =>
          "<a href=\"https://target.example/page\"><script>HIDDEN</script><b>Useful page</b></a>"
      })

    entry = item(object, "bookmarks")
    assert entry.id == object.data["id"]
    assert entry.url == object.data["id"]
    assert entry.activitypub_url == object.data["id"]
    assert entry.target_url == "https://target.example/page"
    assert entry.title == "Useful page"
  end

  test "authorship and subject metadata use readable text, not HTML" do
    object =
      publication("publishing", %{
        "author" => "<b>Alice</b>",
        "subject" => "<em>History</em>",
        "siteName" => "<b>Journal</b>"
      })

    entry = item(object, "publishing")
    assert entry.byline == "Alice"
    assert entry.subject == "History"
    assert entry.site_name == "Journal"
  end

  for audience <- [:private, :local] do
    test "#{audience} publications do not enter public discovery" do
      to =
        if unquote(audience) == :local,
          do: [Pleroma.Web.ActivityPub.Utils.as_local_public()],
          else: ["https://writer.example/followers"]

      object = publication("longform", %{"to" => to})

      assert Enum.all?(
               PublishingDiscovery.search("longform", "", 24, 0).items,
               &(&1.id != object.data["id"])
             )
    end
  end

  test "a failed fragment parser falls back safely without disabling the catalogue" do
    object = publication("longform", %{"name" => "<p>Do not expose markup on parser failure</p>"})

    with_mock Floki, [:passthrough], parse_fragment: fn _ -> {:error, :fragment_failure} end do
      result = PublishingDiscovery.search("longform", "", 24, 0)
      assert result.provider.status == "ready"

      assert Enum.find(result.items, &(&1.id == object.data["id"])).title ==
               "Publication from publisher.example"
    end
  end

  defp publication(family, changes) do
    actor = insert(:user, local: false)
    type = %{"bookmarks" => "Note", "longform" => "Article", "publishing" => "Document"}[family]

    data = %{
      "id" => "https://publisher.example/objects/#{Ecto.UUID.generate()}",
      "type" => type,
      "actor" => actor.ap_id,
      "attributedTo" => actor.ap_id,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [],
      "published" => "2026-10-16T00:00:00Z",
      "content" => "<p>Readable body</p>",
      "https://unfathomably.social/ns#family" => family
    }

    insert(:note, data: Map.merge(data, changes))
  end

  defp item(object, family) do
    result = PublishingDiscovery.search(family, "", 24, 0)
    assert result.provider.status == "ready"
    entry = Enum.find(result.items, &(&1.id == object.data["id"]))
    assert entry
    entry
  end
end

# end of publishing_preview_contract_test.exs
