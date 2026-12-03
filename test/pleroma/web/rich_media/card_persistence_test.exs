# Unfathomably rich-media storage
# File: card_persistence_test.exs
# Purpose: Prove persisted preview safety and cache-before-stream ordering.
# Responsibilities: SQL boundaries, terminal failures and ordinary retry returns.
# Does not contact external servers or create production activities.

defmodule Pleroma.Web.RichMedia.CardPersistenceTest do
  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo

  import Mock
  import Mox
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.CachexMock
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPubMock
  alias Pleroma.Web.RichMedia.Backfill
  alias Pleroma.Web.RichMedia.Card
  alias Pleroma.Web.RichMedia.Parser
  alias Pleroma.Web.RichMedia.Parser.TTL
  alias Pleroma.Workers.RichMediaWorker

  setup do
    clear_config([:cachex, :provider], CachexMock)
    clear_config([Backfill, :stream_out], ActivityPubMock)
    stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Test.StaticConfig)
    stub_with(CachexMock, Pleroma.NullCache)
    :ok
  end

  @tag :preview_persistence_baseline
  test "decoded display NUL is cleaned before the native JSONB write" do
    assert {:ok, card} =
             Card.create("https://example.com/card", %{"title" => "Good" <> <<0>> <> " title"})

    assert Repo.get!(Card, card.id).fields["title"] == "Good title"
  end

  test "invalid replacement leaves the stored preview intact" do
    url = "https://example.com/replace"
    assert {:ok, card} = Card.create(url, %{"title" => "Original"})

    assert {:error, :invalid_metadata} =
             Card.create(url, %{"title" => "Changed", "extra" => <<0>>})

    assert Repo.get!(Card, card.id).fields["title"] == "Original"
    assert Repo.aggregate(Card, :count) == 1
  end

  test "unsafe page identifiers and non-map fields never reach storage" do
    assert {:error, :invalid_metadata} =
             Card.create("https://example.com/" <> <<0>>, %{"title" => "Title"})

    assert {:error, :invalid_metadata} = Card.create("https://example.com/card", nil)
    assert Repo.aggregate(Card, :count) == 0
  end

  test "direct changesets share the storage validation instead of bypassing create" do
    changeset =
      Card.changeset(%Card{}, %{
        url_hash: Card.url_to_hash("https://example.com/direct"),
        fields: %{"title" => "A" <> <<0>> <> " title"}
      })

    assert changeset.valid?
    assert {:ok, card} = Repo.insert(changeset)
    assert Repo.get!(Card, card.id).fields["title"] == "A title"
  end

  test "direct changesets reject invalid nested metadata before SQL" do
    changeset =
      Card.changeset(%Card{}, %{
        url_hash: Card.url_to_hash("https://example.com/reject"),
        fields: %{"title" => "Title", "extra" => [%{"unsafe" => <<0>>}]}
      })

    refute changeset.valid?
    assert {:error, _changeset} = Repo.insert(changeset)
    assert Repo.aggregate(Card, :count) == 0
  end

  test "the native field is JSONB and valid dimensions retain integer values" do
    assert %{rows: [["jsonb"]]} =
             Repo.query!(
               "SELECT data_type FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'rich_media_card' AND column_name = 'fields'"
             )

    assert {:ok, card} =
             Card.create("https://example.com/dimensions", %{
               "title" => "Title",
               "width" => "1920",
               "height" => 1080
             })

    fields = Repo.get!(Card, card.id).fields
    assert fields["width"] == 1920
    assert fields["height"] == 1080
  end

  @tag :preview_persistence_baseline
  test "stream publication observes the newly warmed preview rather than an old cache entry" do
    activity = insert(:note_activity)
    url = "https://example.com/order"
    hash = Card.url_to_hash(url)

    expect(CachexMock, :put, fn :rich_media_cache, ^hash, %Card{} = card ->
      send(self(), {:preview_warmed, card.fields})
      {:ok, true}
    end)

    expect(ActivityPubMock, :stream_out, fn %Activity{id: id} ->
      assert id == activity.id
      assert_received {:preview_warmed, %{"title" => "Current title"}}
      :ok
    end)

    with_mock Parser, [:passthrough],
      parse: fn ^url -> {:ok, %{"title" => "Current title"}} end do
      assert :ok = Backfill.run(%{"url" => url, "activity_id" => activity.id})
    end
  end

  test "normalized persisted fields are used for expiration and disabled streaming stays disabled" do
    url = "https://example.com/no-stream"
    expect(ActivityPubMock, :stream_out, 0, fn _activity -> :ok end)

    with_mocks [
      {Parser, [:passthrough],
       [parse: fn ^url -> {:ok, %{"title" => "Safe" <> <<0>> <> " title"}} end]},
      {TTL, [:passthrough],
       [
         process: fn fields, ^url ->
           assert fields["title"] == "Safe title"
           {:error, :no_ttl}
         end
       ]}
    ] do
      assert :ok = Backfill.run(%{"url" => url, "activity_id" => "unused", "stream" => false})
    end
  end

  test "invalid decoded metadata is negatively cached and the job cancels without stream publication" do
    url = "https://example.com/invalid"
    hash = Card.url_to_hash(url)

    expect(CachexMock, :put, fn :rich_media_cache, ^hash, :error, expire: ttl ->
      assert ttl > 0
      {:ok, true}
    end)

    expect(ActivityPubMock, :stream_out, 0, fn _activity -> :ok end)

    with_mock Parser, [:passthrough],
      parse: fn ^url -> {:ok, %{"title" => "Title", "extra" => <<0>>}} end do
      assert {:cancel, :invalid_metadata} =
               RichMediaWorker.perform(%Oban.Job{args: %{"op" => "backfill", "url" => url}})

      assert Repo.aggregate(Card, :count) == 0
    end
  end

  test "transient parser errors are ordinary retryable results without negative caching" do
    url = "https://example.com/timeout"
    expect(CachexMock, :put, 0, fn _cache, _key, _value, _options -> :unexpected end)

    with_mock Parser, [:passthrough], parse: fn ^url -> {:error, :timeout} end do
      assert {:error, :timeout} =
               RichMediaWorker.perform(%Oban.Job{args: %{"op" => "backfill", "url" => url}})
    end
  end

  test "transient persistence failures do not become worker case-clause exceptions" do
    url = "https://example.com/storage-failure"
    expect(CachexMock, :put, 0, fn _cache, _key, _value, _options -> :unexpected end)

    with_mocks [
      {Parser, [:passthrough], [parse: fn ^url -> {:ok, %{"title" => "Title"}} end]},
      {Card, [:passthrough], [create: fn ^url, _fields -> {:error, :checkout_timeout} end]}
    ] do
      assert {:error, :checkout_timeout} =
               RichMediaWorker.perform(%Oban.Job{args: %{"op" => "backfill", "url" => url}})
    end
  end

  test "malformed backfill arguments fail before parsing or persistence" do
    with_mock Parser, [:passthrough],
      parse: fn _url -> flunk("invalid URL reached the parser") end do
      assert {:error, :validate} = Backfill.run(%{"url" => "https://example.com/" <> <<0>>})
      assert {:error, :validate} = Backfill.run(%{"url" => nil})
      assert {:error, :validate} = Backfill.run(%{})
    end
  end

  for ttl <- [1_900_000_000, 1_900_000_000.75] do
    @ttl ttl
    test "schedules valid expiration #{inspect(ttl)} at whole Unix seconds" do
      url = "https://example.com/expiry"

      with_mocks [
        {Parser, [:passthrough], [parse: fn ^url -> {:ok, %{"title" => "Title"}} end]},
        {TTL, [:passthrough], [process: fn _fields, ^url -> {:ok, @ttl} end]}
      ] do
        assert :ok = Backfill.run(%{"url" => url})
        assert [%Oban.Job{scheduled_at: timestamp}] = all_enqueued(worker: RichMediaWorker)
        assert DateTime.compare(timestamp, DateTime.from_unix!(trunc(@ttl))) == :eq
      end
    end
  end

  for ttl <- [999_999_999_999_999_999, nil, "tomorrow"] do
    @ttl ttl
    test "malformed expiration #{inspect(ttl)} does not discard a valid preview" do
      url = "https://example.com/invalid-expiry"

      with_mocks [
        {Parser, [:passthrough], [parse: fn ^url -> {:ok, %{"title" => "Title"}} end]},
        {TTL, [:passthrough], [process: fn _fields, ^url -> {:ok, @ttl} end]}
      ] do
        assert :ok = Backfill.run(%{"url" => url})
        assert all_enqueued(worker: RichMediaWorker) == []
        assert %Card{} = Repo.one(Card)
      end
    end
  end
end

# end of card_persistence_test.exs
