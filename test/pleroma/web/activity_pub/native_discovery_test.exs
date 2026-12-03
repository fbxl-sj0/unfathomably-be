# Unfathomably BE Test Suite
# --------------------------
#
# File: native_discovery_test.exs
#
# Purpose:
#   Verify remote native-object catalogue compatibility and normalization.
#
# Responsibilities:
#   - prefer the current Funkwhale v2 track API
#   - retain the older v1 endpoint as a compatibility fallback
#   - expose the playable Audio upload rather than a metadata-only Track
#   - normalize legacy NeoDB catalogue metadata before draft selection
#
# This file intentionally does not contact live discovery providers.

defmodule Pleroma.Web.ActivityPub.NativeDiscoveryTest do
  use Pleroma.DataCase, async: false

  import Tesla.Mock

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.NativeCatalog
  alias Pleroma.Web.ActivityPub.NativeDiscovery

  setup do
    clear_config([:native_discovery, :funkwhale_indexes], ["https://music.example"])
    cooldown_key = {Pleroma.HTTP.RemoteCooldown, :origins}
    previous = :persistent_term.get(cooldown_key, :missing)
    :persistent_term.erase(cooldown_key)

    on_exit(fn ->
      if previous == :missing,
        do: :persistent_term.erase(cooldown_key),
        else: :persistent_term.put(cooldown_key, previous)
    end)

    :ok
  end

  test "uses Funkwhale v2 and exposes its playable Audio upload" do
    parent = self()

    mock(fn %{method: :get, url: url} ->
      send(parent, {:requested, url})

      %Tesla.Env{
        status: 200,
        body: Jason.encode!(funkwhale_response())
      }
    end)

    assert %{items: items} =
             NativeDiscovery.search(%{
               "family" => "audio",
               "limit" => "12",
               "offset" => "0",
               "q" => "Smoke Track"
             })

    assert_received {:requested, "https://music.example/api/v2/tracks/?" <> _query}

    assert %{
             activitypub_url:
               "https://music.example/federation/music/uploads/82e15f4c-4d8a-407f-97d5-efef047fb2cd",
             actor_url: "https://music.example/federation/actors/whale",
             media_type: "audio/mpeg",
             media_url:
               "https://music.example/api/v2/listen/track-uuid/?upload=82e15f4c-4d8a-407f-97d5-efef047fb2cd",
             track_url: "https://music.example/federation/music/tracks/track-uuid"
           } = Enum.find(items, &(&1.id == "funkwhale:music.example:1"))
  end

  test "falls back to the Funkwhale v1 endpoint for older servers" do
    parent = self()

    mock(fn %{method: :get, url: url} ->
      send(parent, {:requested, url})

      if String.contains?(url, "/api/v2/tracks/") do
        %Tesla.Env{status: 404, body: "not found"}
      else
        %Tesla.Env{status: 200, body: Jason.encode!(funkwhale_response())}
      end
    end)

    assert %{items: items} =
             NativeDiscovery.search(%{
               "family" => "audio",
               "limit" => "12",
               "offset" => "0",
               "q" => "Smoke Track"
             })

    assert Enum.any?(items, &(&1.id == "funkwhale:music.example:1"))
    assert_received {:requested, "https://music.example/api/v2/tracks/?" <> _query}
    assert_received {:requested, "https://music.example/api/v1/tracks/?" <> _query}
  end

  test "exposes upload alternatives and the approved listen API transcode" do
    response = funkwhale_response()
    [track] = response["results"]
    [upload] = track["uploads"]
    opus = Map.put(upload, "mimetype", "audio/opus")

    ogg =
      upload
      |> Map.put("mimetype", "audio/ogg")
      |> Map.put("listen_url", "/api/v2/listen/track-uuid/?variant=ogg")

    response = Map.put(response, "results", [Map.put(track, "uploads", [opus, ogg])])

    mock(fn %{opts: options} ->
      assert options[:pool] == :default
      assert options[:public_only] == true

      %Tesla.Env{status: 200, body: Jason.encode!(response)}
    end)

    %{items: items} = NativeDiscovery.search(%{"family" => "audio", "q" => "Formats"})
    item = Enum.find(items, &(&1.id == "funkwhale:music.example:1"))
    assert [first, second, fallback] = item.media_sources
    assert first["url"] == item.media_url
    assert first["media_type"] == "audio/opus"
    assert second["media_type"] == "audio/ogg"
    assert fallback["media_type"] == "audio/mpeg"
    assert URI.decode_query(URI.parse(fallback["url"]).query)["to"] == "mp3"
  end

  test "keeps a public track playable without prefetched uploads" do
    response = funkwhale_response()
    [track] = response["results"]

    track =
      track
      |> Map.delete("uploads")
      |> Map.put("listen_url", "https://music.example/api/v2/listen/track-uuid/")

    mock(fn _request ->
      %Tesla.Env{status: 200, body: Jason.encode!(Map.put(response, "results", [track]))}
    end)

    %{items: items} = NativeDiscovery.search(%{"family" => "audio", "q" => "Podcast"})
    item = Enum.find(items, &(&1.id == "funkwhale:music.example:1"))
    assert item.media_url == "https://music.example/api/v2/listen/track-uuid/"
    assert length(item.media_sources) == 2
    assert item.activitypub_url == track["fid"]
  end

  test "does not follow catalogue redirects into a private network" do
    mock(fn
      %{url: "https://music.example/" <> _} ->
        %Tesla.Env{
          status: 302,
          headers: [{"location", "http://127.0.0.1/private"}],
          body: ""
        }

      %{url: "http://127.0.0.1/private"} ->
        flunk("the private redirect target reached the HTTP adapter")

      _request ->
        %Tesla.Env{status: 404, body: ""}
    end)

    assert %{items: []} =
             NativeDiscovery.search(%{
               "family" => "audio",
               "limit" => "12",
               "offset" => "0",
               "q" => "Smoke Track"
             })
  end

  test "a Funkwhale refusal skips the legacy fallback and later search queries" do
    parent = self()

    mock(fn %{url: url} ->
      send(parent, {:requested, url})
      %Tesla.Env{status: 429, headers: [{"retry-after", "120"}], body: "Slow down"}
    end)

    assert %{items: []} =
             NativeDiscovery.search(%{"family" => "audio", "q" => "refusal185-first"})

    assert_received {:requested, "https://music.example/api/v2/tracks/?" <> _}
    refute_received {:requested, _}

    assert %{items: [], providers: providers} =
             NativeDiscovery.search(%{"family" => "audio", "q" => "refusal185-second"})

    assert Enum.any?(providers, &(&1.type == "funkwhale" and &1.status == "unavailable"))
    refute_received {:requested, _}
  end

  test "a rate-limited discovery provider does not stop another index" do
    clear_config([:native_discovery, :funkwhale_indexes], [
      "https://music.example",
      "https://other.example"
    ])

    parent = self()

    mock(fn %{url: url} ->
      send(parent, {:requested, url})

      if String.starts_with?(url, "https://music.example/") do
        %Tesla.Env{status: 429, headers: [{"retry-after", "120"}], body: "Slow down"}
      else
        %Tesla.Env{status: 200, body: Jason.encode!(funkwhale_response())}
      end
    end)

    assert %{items: items} =
             NativeDiscovery.search(%{"family" => "audio", "q" => "refusal185-independent"})

    assert Enum.any?(items, &(&1.source_host == "other.example"))
    assert_received {:requested, "https://music.example/api/v2/tracks/?" <> _}
    assert_received {:requested, "https://other.example/api/v2/tracks/?" <> _}
    refute_received {:requested, _}
  end

  test "ordinary Funkwhale failures retain the legacy compatibility fallback" do
    parent = self()

    mock(fn %{url: url} ->
      send(parent, {:requested, url})

      if String.contains?(url, "/api/v2/") do
        %Tesla.Env{status: 400, body: "Older API"}
      else
        %Tesla.Env{status: 200, body: Jason.encode!(funkwhale_response())}
      end
    end)

    assert %{items: [_ | _]} =
             NativeDiscovery.search(%{"family" => "audio", "q" => "ordinary185-first"})

    assert_received {:requested, "https://music.example/api/v2/tracks/?" <> _}
    assert_received {:requested, "https://music.example/api/v1/tracks/?" <> _}

    assert %{items: [_ | _]} =
             NativeDiscovery.search(%{"family" => "audio", "q" => "ordinary185-second"})

    assert_received {:requested, "https://music.example/api/v2/tracks/?" <> _}
    assert_received {:requested, "https://music.example/api/v1/tracks/?" <> _}
  end

  test "BookWyrm HTML searches share the provider refusal across new terms" do
    clear_config([:native_discovery, :bookwyrm_indexes], ["https://books.example"])
    clear_config([:native_discovery, :neodb_indexes], [])
    parent = self()

    mock(fn %{method: method, url: url} ->
      send(parent, {:requested, method, url})
      %Tesla.Env{status: 429, headers: [{"retry-after", "120"}], body: "Slow down"}
    end)

    assert %{items: []} =
             NativeDiscovery.search(%{
               "family" => "catalog",
               "category" => "book",
               "q" => "book185-first"
             })

    assert_received {:requested, :get, "https://books.example/search/?" <> _}

    assert %{items: []} =
             NativeDiscovery.search(%{
               "family" => "catalog",
               "category" => "book",
               "q" => "book185-second"
             })

    refute_received {:requested, _, _}
  end

  test "Gancio discovery preserves event lifecycle and bounds both event list modes" do
    clear_config([:native_discovery, :mobilizon_indexes], [])
    clear_config([:native_discovery, :gancio_indexes], ["https://calendar.example"])
    parent = self()
    now = System.system_time(:second)

    events = [
      %{
        "id" => 1,
        "title" => "Cancelled show",
        "slug" => "cancelled-show",
        "start_datetime" => now + 3600,
        "status" => "EventCancelled"
      },
      %{
        "id" => 2,
        "title" => "Older Gancio event",
        "slug" => "older-gancio-event",
        "start_datetime" => now + 7200
      }
    ]

    mock(fn %{method: :get, url: url} ->
      send(parent, {:gancio_request, url})
      %Tesla.Env{status: 200, body: Jason.encode!(events)}
    end)

    assert %{items: items} = NativeDiscovery.search(%{"family" => "event", "limit" => "2"})
    by_id = Map.new(items, &{&1.id, &1})

    assert %{status: "cancelled", lifecycle: "cancelled"} =
             by_id["gancio:calendar.example:1"]

    assert %{status: nil, lifecycle: "upcoming"} = by_id["gancio:calendar.example:2"]

    assert_received {:gancio_request, "https://calendar.example/api/events?" <> query}

    assert %{"start" => start, "max" => "2", "limit" => "2", "show_recurrent" => "false"} =
             URI.decode_query(query)

    assert String.to_integer(start) in now..System.system_time(:second)
  end

  test "Mobilizon GraphQL searches skip POST requests during a refusal" do
    clear_config([:native_discovery, :mobilizon_indexes], ["https://events.example"])
    clear_config([:native_discovery, :gancio_indexes], [])
    parent = self()

    mock(fn %{method: method, url: url} ->
      send(parent, {:requested, method, url})
      %Tesla.Env{status: 429, headers: [{"retry-after", "120"}], body: "Slow down"}
    end)

    assert %{items: []} = NativeDiscovery.search(%{"family" => "event", "q" => "event185-first"})
    assert_received {:requested, :post, "https://events.example/api"}
    assert %{items: []} = NativeDiscovery.search(%{"family" => "event", "q" => "event185-second"})
    refute_received {:requested, _, _}
  end

  test "normalizes legacy NeoDB title and description maps at the catalog boundary" do
    mock_neodb_catalog([
      neodb_catalog_item(%{
        "display_title" => %{"plainText" => "Legacy Film", "__typename" => "Markdown"},
        "brief" => %{"text" => "Old <b>metadata</b>"}
      })
    ])

    assert %{items: [item]} = search_neodb_catalog("legacy-neodb-map175")
    assert item.title == "Legacy Film"
    assert item.summary == "Old metadata"
  end

  test "falls back to usable NeoDB text without retaining malformed catalog rows" do
    mock_neodb_catalog([
      neodb_catalog_item(%{
        "display_title" => %{"plainText" => 7},
        "title" => %{"text" => "Fallback Film"},
        "brief" => %{"plainText" => ""},
        "description" => %{"text" => "Fallback description"}
      }),
      neodb_catalog_item(%{
        "uuid" => "22222222-3333-4444-8555-666666666666",
        "display_title" => %{"unexpected" => "Not a title"},
        "title" => 7
      })
    ])

    assert %{items: [item]} = search_neodb_catalog("legacy-neodb-fallback175")
    assert item.title == "Fallback Film"
    assert item.summary == "Fallback description"
  end

  test "bounds decoded NeoDB text and reads legacy strings without evaluation" do
    mock_neodb_catalog([
      neodb_catalog_item(%{
        "display_title" => Jason.encode!(%{"plainText" => String.duplicate("T", 420)}),
        "brief" => "{'plainText': 'Imported safely', '__typename': 'Markdown'}"
      }),
      neodb_catalog_item(%{
        "uuid" => "22222222-3333-4444-8555-666666666666",
        "display_title" => "Long description",
        "brief" => %{"plainText" => String.duplicate("D", 1_400)}
      })
    ])

    assert %{items: items} = search_neodb_catalog("legacy-neodb-bounds175")
    decoded = Enum.find(items, &(&1.summary == "Imported safely"))
    bounded = Enum.find(items, &(&1.title == "Long description"))
    assert String.length(decoded.title) == 300
    assert String.length(bounded.summary) == 1_000
  end

  test "repaired NeoDB catalog text reaches a draft without inserting objects" do
    mock_neodb_catalog([
      neodb_catalog_item(%{
        "display_title" => %{"plainText" => "Usable Draft"},
        "brief" => %{"plainText" => "Read-only catalogue metadata"}
      })
    ])

    count = Repo.aggregate(Object, :count, :id)
    assert {:ok, [candidate]} = NativeCatalog.search("culture", "legacy-neodb-draft175", "film")
    assert candidate.title == "Usable Draft"
    assert candidate.reference_url == "https://culture.example/movie/fixture"
    assert candidate.fields == %{"category" => "film"}
    assert Repo.aggregate(Object, :count, :id) == count
  end

  test "localized NeoDB legacy labels reach provider discovery without a data migration" do
    mock_neodb_catalog([
      neodb_catalog_item(%{
        "display_title" => nil,
        "title" => nil,
        "brief" => nil,
        "localized_title" => [%{"text" => %{"plainText" => "Localized film"}}],
        "localized_description" => [%{"text" => %{"plainText" => "A <b>usable</b> description"}}]
      })
    ])

    assert %{items: [item]} = search_neodb_catalog("legacy-neodb-localized181")
    assert item.title == "Localized film"
    assert item.summary == "A usable description"
  end

  test "slices fixed NeoDB provider pages without skipping or repeating catalogue items" do
    parent = self()
    clear_config([:native_discovery, :neodb_indexes], ["https://culture.example"])

    mock(fn %{method: :get, url: url} ->
      send(parent, {:requested, url})
      query = url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
      refute Map.has_key?(query, "page_size")
      page = String.to_integer(query["page"])

      items =
        for index <- ((page - 1) * 20)..(page * 20 - 1) do
          neodb_catalog_item(%{
            "uuid" => "item-#{index}",
            "display_title" => "Film #{index}",
            "url" => "/movie/item-#{index}"
          })
        end

      %Tesla.Env{status: 200, body: Jason.encode!(%{"count" => 40, "data" => items})}
    end)

    for {offset, last, page} <- [{12, 19, "1"}, {20, 31, "2"}, {32, 39, "2"}] do
      assert %{items: items} =
               NativeDiscovery.search(%{
                 "family" => "catalog",
                 "category" => "movie",
                 "q" => "pagination-contract",
                 "limit" => "12",
                 "offset" => to_string(offset)
               })

      assert Enum.map(items, & &1.title) == Enum.map(offset..last, &"Film #{&1}")
      assert_received {:requested, url}
      query = url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
      assert query["page"] == page
    end
  end

  defp search_neodb_catalog(query) do
    NativeDiscovery.search(%{
      "family" => "catalog",
      "category" => "movie",
      "q" => query,
      "limit" => "12"
    })
  end

  defp mock_neodb_catalog(items) do
    clear_config([:native_discovery, :neodb_indexes], ["https://culture.example"])
    clear_config([:native_discovery, :bookwyrm_indexes], [])

    mock(fn %{method: :get, url: url} ->
      assert String.starts_with?(url, "https://culture.example/api/catalog/search?")
      %Tesla.Env{status: 200, body: Jason.encode!(%{"count" => length(items), "data" => items})}
    end)
  end

  defp neodb_catalog_item(extra) do
    Map.merge(
      %{
        "uuid" => "11111111-2222-4333-8444-555555555555",
        "category" => "movie",
        "display_title" => "Fixture Film",
        "title" => "Fixture Film",
        "url" => "/movie/fixture",
        "brief" => "Fixture description"
      },
      extra
    )
  end

  defp funkwhale_response do
    %{
      "count" => 1,
      "results" => [
        %{
          "album" => %{"title" => "Smoke Album"},
          "artist" => %{"name" => "Smoke Artist"},
          "attributed_to" => %{
            "fid" => "https://music.example/federation/actors/whale",
            "full_username" => "whale@music.example",
            "name" => "Whale"
          },
          "creation_date" => "2026-08-26T11:36:27Z",
          "fid" => "https://music.example/federation/music/tracks/track-uuid",
          "id" => 1,
          "is_playable" => true,
          "title" => "Smoke Track",
          "uploads" => [
            %{
              "duration" => 8,
              "listen_url" =>
                "/api/v2/listen/track-uuid/?upload=82e15f4c-4d8a-407f-97d5-efef047fb2cd",
              "mimetype" => "audio/mpeg",
              "uuid" => "82e15f4c-4d8a-407f-97d5-efef047fb2cd"
            }
          ]
        }
      ]
    }
  end
end

# end of native_discovery_test.exs
