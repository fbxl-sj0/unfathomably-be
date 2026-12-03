# Unfathomably podcast ingestion
# File: federated_target_podcast_test.exs
# Purpose: Exercise podcast XML through real native object persistence and rendering.
# Responsibilities: RSS/Atom media, refresh identity and ordinary article controls.
# Does not use public feeds or create production posts, follows or reactions.

defmodule Pleroma.Web.FederatedTargetPodcastTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Web.MastodonAPI.StatusView

  @feed_url "https://podcast.example/feed.xml"
  @episode_url "https://podcast.example/episode/one"
  @audio_url "https://media.example/episode.mp3?signature=A%2BB"
  @cover_url "https://media.example/cover.jpg"

  setup do
    source =
      insert(:user,
        actor_type: "Service",
        local: false,
        nickname: "rss-podcast@podcast.example",
        ap_id: @feed_url
      )

    reader = insert(:user)
    {:ok, _, _} = User.follow(reader, source)
    %{source: source, reader: reader}
  end

  defp rss(duration, media_url \\ @audio_url, media_type \\ "audio/mpeg") do
    """
    <rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
      <channel><title>Podcast</title><link>https://podcast.example/</link>
        <item><title>Episode one</title><guid>#{@episode_url}</guid><link>#{@episode_url}</link>
          <description>A useful episode.</description>
          <enclosure url="#{media_url}" type="#{media_type}" length="1000"/>
          <itunes:duration>#{duration}</itunes:duration>
          <itunes:image href="#{@cover_url}"/>
        </item>
      </channel>
    </rss>
    """
  end

  defp feed(body) do
    Tesla.Mock.mock(fn %{method: :get, url: @feed_url} ->
      %Tesla.Env{status: 200, body: body, headers: [{"content-type", "application/rss+xml"}]}
    end)
  end

  defp ingest(source, body) do
    feed(body)
    assert {:ok, _} = FederatedTarget.ingest_rss_source_items(source, 20)
    Activity.get_create_by_object_ap_id_with_object(@episode_url)
  end

  @tag podcast_baseline: true
  test "RSS duration and enclosure survive object persistence and status rendering", %{
    source: source,
    reader: reader
  } do
    activity = ingest(source, rss("01:02:03"))
    assert %Activity{object: %Object{data: data}} = activity
    assert data["type"] == "Audio"
    assert data["duration"] == "PT3723S"
    assert Enum.any?(data["attachment"], &(&1["mediaType"] == "audio/mpeg"))
    status = StatusView.render("show.json", %{activity: activity, for: reader})
    assert Enum.any?(status.media_attachments, &(&1.type == "audio"))
  end

  test "Atom enclosures and namespace-independent duration survive ingestion", %{source: source} do
    body = """
    <feed xmlns="http://www.w3.org/2005/Atom" xmlns:pod="http://www.itunes.com/dtds/podcast-1.0.dtd">
      <title>Podcast</title><link rel="alternate" href="https://podcast.example/"/>
      <entry><title>Episode one</title><id>#{@episode_url}</id>
        <link rel="alternate" href="#{@episode_url}"/>
        <link rel="enclosure" href="#{@audio_url}" type="audio/mpeg"/>
        <summary>Episode description.</summary><pod:duration>65</pod:duration>
      </entry>
    </feed>
    """

    activity = ingest(source, body)
    assert activity.object.data["type"] == "Audio"
    assert activity.object.data["duration"] == "PT65S"
  end

  @tag podcast_baseline: true
  test "corrected timing refreshes an existing episode without another Create", %{source: source} do
    first = ingest(source, rss("65"))
    second = ingest(source, rss("01:30"))
    assert second.id == first.id
    assert second.object.id == first.object.id
    assert second.object.data["duration"] == "PT90S"
    # Other private fixtures may already have activities. Only this source's
    # episode Creates determine whether its refresh introduced a duplicate.
    query =
      from(activity in Activity,
        where: activity.actor == ^source.ap_id,
        where: fragment("?->>'type' = 'Create'", activity.data)
      )

    assert Repo.aggregate(query, :count, :id) == 1
  end

  test "an article imported before enclosure support becomes playable without a duplicate", %{
    source: source
  } do
    first = ingest(source, rss("65", @audio_url, "text/html"))
    assert first.object.data["type"] == "Article"
    second = ingest(source, rss("65"))
    assert second.id == first.id
    assert second.object.data["type"] == "Audio"
    assert second.object.data["duration"] == "PT65S"
  end

  for duration <- ["", "0", "01:60", "not known"] do
    @duration duration
    test "unknown timing #{inspect(duration)} does not discard playable audio", %{source: source} do
      activity = ingest(source, rss(@duration))
      assert activity.object.data["type"] == "Audio"
      refute Map.has_key?(activity.object.data, "duration")
    end
  end

  test "a later poll removes invalid timing without discarding the enclosure", %{source: source} do
    first = ingest(source, rss("65"))
    second = ingest(source, rss("not known"))
    assert first.id == second.id
    assert second.object.data["type"] == "Audio"
    refute Map.has_key?(second.object.data, "duration")
  end

  test "non-audio enclosures remain ordinary feed articles", %{source: source} do
    activity = ingest(source, rss("65", "https://media.example/file.pdf", "application/pdf"))
    assert activity.object.data["type"] == "Article"
    refute Map.has_key?(activity.object.data, "duration")
  end

  test "credential-bearing audio enclosures are not materialized as media", %{source: source} do
    activity = ingest(source, rss("65", "https://name:secret@media.example/episode.mp3"))
    assert activity.object.data["type"] == "Article"

    refute Enum.any?(
             List.wrap(activity.object.data["attachment"]),
             &(&1["mediaType"] == "audio/mpeg")
           )
  end
end

# end of federated_target_podcast_test.exs
