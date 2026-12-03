# SPDX-License-Identifier: AGPL-3.0-only
# Project: Unfathomably native discovery
# File: native_feed_filters_test.exs
# Purpose: Exercise media facets against real stored ActivityStreams shapes.
# Responsibilities: SQL shape safety, wrappers, inclusion and exclusion.
# This file does not contact peers, download media or use the production database.

defmodule Pleroma.Web.ActivityPub.NativeFeedFiltersTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.NativeFeedFilters
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  defp store_media(extra) do
    user = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "Native media fixture"})
    object = Object.normalize(activity, false)
    Repo.update!(Ecto.Changeset.change(object, data: Map.merge(object.data, extra)))
    activity
  end

  defp ids(opts) do
    Activity
    |> Activity.with_preloaded_object()
    |> NativeFeedFilters.restrict(Map.put(opts, :only_native, true))
    |> Repo.all()
    |> Enum.map(& &1.id)
    |> Enum.sort()
  end

  test "root media objects are discoverable without attachments" do
    audio = store_media(%{"type" => "Audio", "attachment" => []})
    video = store_media(%{"type" => "Video", "attachment" => nil})
    image = store_media(%{"type" => "Image", "attachment" => []})
    assert ids(%{native_media_types: ["audio"]}) == [audio.id]
    assert ids(%{native_media_types: ["video"]}) == [video.id]
    assert ids(%{native_media_types: ["image"]}) == [image.id]
  end

  test "single attachments and typed links are classified by their MIME data" do
    image =
      store_media(%{
        "attachment" => %{
          "type" => "Document",
          "url" => %{"mediaType" => "image/png", "href" => "https://media.example/photo"}
        }
      })

    video =
      store_media(%{
        "attachment" => [
          %{
            "type" => "Document",
            "url" => [
              "opaque",
              %{"mediaType" => "video/mp4", "href" => "https://media.example/movie"}
            ]
          }
        ]
      })

    assert ids(%{native_media_types: ["image"]}) == [image.id]
    assert ids(%{native_media_types: ["video"]}) == [video.id]
    assert ids(%{native_media_types: ["file"]}) == []
  end

  test "declared descriptor MIME takes precedence over alternate link metadata" do
    audio =
      store_media(%{
        "attachment" => [
          %{
            "type" => "Document",
            "mediaType" => "audio/ogg",
            "url" => [%{"mediaType" => "image/png"}]
          }
        ]
      })

    assert ids(%{native_media_types: ["audio"]}) == [audio.id]
    assert ids(%{native_media_types: ["image"]}) == []
  end

  test "files include model and document payloads, not ordinary Note links" do
    model = store_media(%{"attachment" => [%{"type" => "Document", "mediaType" => "model/stl"}]})

    document =
      store_media(%{"attachment" => [%{"type" => "Document", "mediaType" => "application/pdf"}]})

    store_media(%{
      "url" => %{
        "type" => "Link",
        "mediaType" => "text/html",
        "href" => "https://example.org/article"
      }
    })

    assert ids(%{native_media_types: ["file"]}) == Enum.sort([model.id, document.id])
  end

  test "mixed media exclusions veto the entire object" do
    image = store_media(%{"attachment" => [%{"mediaType" => "image/jpeg"}]})

    store_media(%{
      "attachment" => [%{"mediaType" => "image/jpeg"}, %{"mediaType" => "audio/ogg"}]
    })

    assert ids(%{native_media_types: ["image"], native_exclude_media_types: ["audio"]}) == [
             image.id
           ]
  end

  test "malformed cached attachments and links cannot raise from JSON expansion" do
    for attachment <- [nil, "opaque", 5, true, [nil, 1, "opaque", %{"url" => "opaque"}]] do
      store_media(%{"attachment" => attachment})
    end

    assert ids(%{native_media_types: ["image", "audio", "video", "file"]}) == []
  end

  test "rendered media kinds remain equivalent to each SQL facet" do
    shapes = [
      {%{"type" => "Audio", "attachment" => []}, ["audio"]},
      {%{"type" => "Audio", "mediaType" => "image/png"}, ["image"]},
      {%{"type" => ["Audio"], "attachment" => nil}, ["audio"]},
      {%{"type" => "Note", "url" => %{"mediaType" => "video/mp4"}}, []},
      {%{"type" => "Note", "mediaType" => "text/html"}, []},
      {%{"type" => "Article", "mediaType" => "text/markdown"}, []},
      {%{"attachment" => "opaque"}, []},
      {%{"type" => ["Document", "Image"], "attachment" => []}, ["image"]},
      {%{"type" => ["Audio", "Image"], "attachment" => []}, ["image", "audio"]},
      {%{"type" => "https://www.w3.org/ns/activitystreams#Video", "attachment" => []}, ["video"]},
      {%{"type" => "as:Image", "attachment" => []}, ["image"]},
      {%{"type" => "https://unrelated.example/ns#Image", "attachment" => []}, []},
      {%{"type" => "https://www.w3.org/ns/activitystreams#as:Image", "attachment" => []}, []},
      {%{"attachment" => %{"type" => ["Document", "Image"]}}, ["image"]},
      {%{"attachment" => %{"type" => "Document", "url" => [%{"mediaType" => "video/mp4"}, %{}]}},
       ["video"]},
      {%{
         "attachment" => %{
           "type" => "Document",
           "url" => [%{"mediaType" => "video/mp4"}, %{"mediaType" => "invalid"}]
         }
       }, ["video", "file"]},
      {%{
         "attachment" => %{
           "type" => "Document",
           "mediaType" => "invalid",
           "url" => %{"mediaType" => "image/png"}
         }
       }, ["file"]},
      {%{"attachment" => %{"type" => "Image", "mediaType" => " video/mp4"}}, ["image"]},
      {%{"attachment" => %{"type" => "Image", "mediaType" => "model/stl"}}, ["file"]},
      {%{
         "attachment" => %{
           "type" => "Document",
           "mediaType" => "\t",
           "url" => %{"mediaType" => "image/png"}
         }
       }, ["file"]},
      {%{"attachment" => [%{"mediaType" => "image/jpeg"}, %{"mediaType" => "audio/ogg"}]},
       ["image", "audio"]},
      {%{"attachment" => [nil, 1, true, %{"url" => []}]}, []}
    ]

    for {shape, expected} <- shapes do
      activity = store_media(shape)
      assert NativeFeedFilters.media_types(shape) == expected

      for kind <- ~w[image audio video file] do
        assert activity.id in ids(%{native_media_types: [kind]}) == kind in expected
      end
    end
  end

  test "malformed metadata never supplies inferred media kinds" do
    for value <- [nil, true, 7, "opaque", []],
        do: assert(NativeFeedFilters.media_types(value) == [])
  end

  test "queries without native media facets preserve ordinary behavior" do
    query = Activity
    assert NativeFeedFilters.restrict(query, %{}) == query
    assert NativeFeedFilters.restrict(query, %{native_media_types: ["image"]}) == query
    assert NativeFeedFilters.restrict(query, %{only_native: true, skip_preload: true}) == query

    assert_raise ArgumentError, fn ->
      NativeFeedFilters.restrict(query, %{
        only_native: true,
        skip_preload: true,
        native_media_types: ["image"]
      })
    end
  end

  test "native hashtag options reuse the existing query contract only in native scope" do
    params = %{only_native: true, native_tags: ["Books"], native_exclude_tags: ["nsfw"]}
    assert %{tag: ["Books"], tag_reject: ["nsfw"]} = NativeFeedFilters.tag_options(params)
    ordinary = %{native_tags: ["Books"]}
    assert NativeFeedFilters.tag_options(ordinary) == ordinary
    refute NativeFeedFilters.requested?(%{native_tags: []})
    assert NativeFeedFilters.requested?(params)
  end
end

# end of native_feed_filters_test.exs
