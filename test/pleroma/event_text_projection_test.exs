# Unfathomably BE: event_text_projection_test.exs
# Exercises actual API/feed/publisher preparation for typed Event text.
# Owns local SQL fixtures only; does not contact or publish to remote services.

defmodule Pleroma.EventTextProjectionTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.ATProto.Publisher
  alias Pleroma.Object
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Feed.FeedView
  alias Pleroma.Web.MastodonAPI.StatusView

  @metadata %{
    "type" => "Event",
    "name" => "Community meeting",
    "startTime" => "2026-10-15T18:00:00Z",
    "location" => %{"name" => "Community hall"},
    "url" => "https://events.example/meeting"
  }

  @tag :counterfactual
  test "Bluesky preparation does not discard typed event details" do
    data = Map.merge(@metadata, %{"content" => "<p>Bring a book.</p>", "tag" => [], "to" => []})
    assert {text, _facets} = Publisher.prepare_rich_text(data)
    assert text =~ "Community meeting"
    assert text =~ "Starts: 2026-10-15T18:00:00Z"
    assert text =~ "Community hall"
    assert text =~ "Bring a book."
  end

  @tag :counterfactual
  test "RSS and Atom retain event details even without a description" do
    for render <- [&FeedView.rss_content_encoded/1, &FeedView.atom_content_encoded/1] do
      text = render.(@metadata)
      assert text =~ "Community meeting"
      assert text =~ "Starts: 2026-10-15T18:00:00Z"
      assert text =~ "Community hall"
    end

    assert FeedView.activity_title(Map.put(@metadata, "content", "Long description")) ==
             "Community meeting"
  end

  @tag :counterfactual
  test "Mastodon plain-text output includes details without duplicating native HTML" do
    user = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "Bring a book."})
    object = Object.normalize(activity, fetch: false)
    object = %{object | data: Map.merge(object.data, @metadata)}
    activity = %{activity | object: object}
    rendered = StatusView.render("show.json", %{activity: activity, for: user})
    text = get_in(rendered, [:pleroma, :content, "text/plain"])
    assert text =~ "Community meeting"
    assert text =~ "Community hall"
    refute rendered.content =~ "Starts:"
  end

  test "Bluesky event excerpts retain the canonical link and protocol bounds" do
    data =
      Map.merge(@metadata, %{
        "id" => "https://events.example/objects/one",
        "content" => String.duplicate("description ", 100),
        "tag" => [],
        "to" => []
      })

    assert {:ok, text, _facets} = Publisher.prepare_post_text(data)
    assert String.length(text) <= 300
    assert byte_size(text) <= 3_000
    assert text =~ "Community meeting"
    assert String.ends_with?(text, data["id"])
    refute Publisher.exportable_post?(Map.put(data, "to", ["https://events.example/private"]))
  end
end

# end of event_text_projection_test.exs
