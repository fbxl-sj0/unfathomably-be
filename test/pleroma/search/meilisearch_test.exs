# Pleroma: A lightweight social networking server
# Copyright © 2017-2021 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: meilisearch_test.exs
# Purpose: Exercise indexing and deletion through the native worker contracts.
# Uses mock search responses, not production search data or lifecycle cleanup.

defmodule Pleroma.Search.MeilisearchTest do
  use Pleroma.DataCase, async: true
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory
  import Tesla.Mock
  import Mox

  alias Pleroma.Search
  alias Pleroma.Search.Meilisearch
  alias Pleroma.UnstubbedConfigMock, as: Config
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Workers.SearchIndexingWorker
  alias Tesla.Mock, as: TeslaMock

  describe "meilisearch" do
    test "indexes a local post on creation" do
      user = insert(:user)

      TeslaMock.mock(fn
        %{
          method: :put,
          url: "http://meilisearch.example:7700/indexes/objects/documents",
          body: body
        } ->
          assert match?(
                   [%{"content" => "guys i just don&#39;t wanna leave the swamp"}],
                   Jason.decode!(body)
                 )

          # To make sure that the worker is called
          send(self(), "posted_to_meilisearch")

          %{
            "enqueuedAt" => "2023-11-12T12:36:46.927517Z",
            "indexUid" => "objects",
            "status" => "enqueued",
            "taskUid" => 6,
            "type" => "documentAdditionOrUpdate"
          }
          |> json()
      end)

      Config
      |> expect(:get, 3, fn
        [Pleroma.Search, :module], nil ->
          Meilisearch

        [Pleroma.Search.Meilisearch, :url], nil ->
          "http://meilisearch.example:7700"

        [Pleroma.Search.Meilisearch, :private_key], nil ->
          "secret"
      end)

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "guys i just don't wanna leave the swamp",
          visibility: "public"
        })

      args = %{"op" => "add_to_index", "activity" => activity.id}

      assert_enqueued(
        worker: SearchIndexingWorker,
        args: args
      )

      assert :ok = perform_job(SearchIndexingWorker, args)
      assert_received("posted_to_meilisearch")
    end

    test "derives stable status filter fields for public search documents" do
      user = insert(:user)

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "A plain public status for filter metadata",
          visibility: "public"
        })

      assert %{
               is_reply: false,
               has_media: false,
               has_poll: false,
               sensitive: false
             } = Search.object_to_search_data(activity.object)
    end

    test "sends extracted status filters to Meilisearch" do
      TeslaMock.mock(fn
        %{
          method: :post,
          url: "http://meilisearch.example:7700/indexes/objects/search",
          body: body
        } ->
          assert Jason.decode!(body) == %{
                   "filter" => ["is_reply = true"],
                   "limit" => 40,
                   "offset" => 0,
                   "q" => "waterfall"
                 }

          json(%{"hits" => []})
      end)

      Config
      |> expect(:get, 2, fn
        [Pleroma.Search.Meilisearch, :url], nil ->
          "http://meilisearch.example:7700"

        [Pleroma.Search.Meilisearch, :private_key], nil ->
          "secret"
      end)

      assert [] = Meilisearch.search(nil, "waterfall is:reply")
    end

    test "routes field-scoped searches to PostgreSQL before pagination" do
      user = insert(:user)
      marker = "meiliscope#{System.unique_integer([:positive])}"

      {:ok, activity} =
        CommonAPI.post(user, %{status: "#{marker} in the body", visibility: "public"})

      TeslaMock.mock(fn _request ->
        flunk("field-scoped search must not query Meilisearch")
      end)

      assert [result] = Meilisearch.search(nil, "content:#{marker}")
      assert result.id == activity.id
    end

    test "parses documented status filters and leaves quoted filter-like text literal" do
      assert {~s(waterfall "is:reply"),
              %{
                is_reply: [true],
                sensitive: [true],
                local: [true],
                has_media: [true],
                has_image: [true],
                has_video: [true],
                has_audio: [true],
                has_poll: [true]
              }} =
               Search.parse_status_query(
                 ~s(waterfall "is:reply" is:reply is:sensitive is:local has:media has:image has:video has:audio has:poll)
               )

      assert {"",
              %{
                is_reply: [false],
                sensitive: [false],
                local: [false],
                has_media: [false],
                has_poll: [false]
              }} =
               Search.parse_status_query(
                 "is:notreply is:notsensitive is:remote has:nomedia has:nopoll"
               )
    end

    test "removes private posts from the index without indexing their contents" do
      user = insert(:user)

      TeslaMock.mock(fn
        %{
          method: :delete,
          url: "http://meilisearch.example:7700/indexes/objects/documents/" <> id
        } ->
          send(self(), {:called_delete, id})
          json(%{})
      end)

      Enum.each(["private", "direct"], fn visibility ->
        {:ok, activity} =
          CommonAPI.post(user, %{
            status: "guys i just don't wanna leave the swamp",
            visibility: visibility
          })

        args = %{"op" => "add_to_index", "activity" => activity.id}

        Config
        |> expect(:get, 3, fn
          [Pleroma.Search, :module], nil ->
            Meilisearch

          [Pleroma.Search.Meilisearch, :url], nil ->
            "http://meilisearch.example:7700"

          [Pleroma.Search.Meilisearch, :private_key], nil ->
            "secret"
        end)

        assert_enqueued(worker: SearchIndexingWorker, args: args)
        assert :ok = perform_job(SearchIndexingWorker, args)
        assert_received {:called_delete, deleted_id}
        assert deleted_id == to_string(activity.object.id)
      end)
    end

    test "doesn't index public posts with explicit discovery opt-outs" do
      user = insert(:user)

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "this public post must remain directly resolvable",
          visibility: "public"
        })

      Enum.each(["indexable", "discoverable"], fn field ->
        object = %{activity.object | data: Map.put(activity.object.data, field, false)}

        assert is_nil(Search.object_to_search_data(object))
      end)
    end

    test "uses the stored insertion time when a public post has no usable publication date" do
      user = insert(:user)

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "A public post with an unreliable date",
          visibility: "public"
        })

      object = activity.object
      {:ok, stored_at} = DateTime.from_naive(object.inserted_at, "Etc/UTC")

      for value <- [nil, "not a date", %{"unexpected" => "date"}] do
        changed = %{object | data: Map.put(object.data, "published", value)}

        assert %{published: published} = Search.object_to_search_data(changed)
        assert published == DateTime.to_unix(stored_at)
      end
    end

    test "skips malformed public search documents without raising" do
      user = insert(:user)

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "A public post with damaged metadata",
          visibility: "public"
        })

      object = activity.object
      malformed_content = %{object | data: Map.put(object.data, "content", %{"bad" => true})}
      missing_date = %{object | inserted_at: nil, data: Map.delete(object.data, "published")}

      assert is_nil(Search.object_to_search_data(malformed_content))
      assert is_nil(Search.object_to_search_data(missing_date))
    end

    test "deletes posts from index when deleted locally" do
      user = insert(:user)

      TeslaMock.mock(fn
        %{
          method: :put,
          url: "http://meilisearch.example:7700/indexes/objects/documents",
          body: body
        } ->
          assert match?(
                   [%{"content" => "guys i just don&#39;t wanna leave the swamp"}],
                   Jason.decode!(body)
                 )

          %{
            "enqueuedAt" => "2023-11-12T12:36:46.927517Z",
            "indexUid" => "objects",
            "status" => "enqueued",
            "taskUid" => 6,
            "type" => "documentAdditionOrUpdate"
          }
          |> json()

        %{
          method: :delete,
          url: "http://meilisearch.example:7700/indexes/objects/documents/" <> id
        } ->
          send(self(), {:called_delete, id})
          assert id != ""
          json(%{})
      end)

      Config
      |> expect(:get, 6, fn
        [Pleroma.Search, :module], nil ->
          Meilisearch

        [Pleroma.Search.Meilisearch, :url], nil ->
          "http://meilisearch.example:7700"

        [Pleroma.Search.Meilisearch, :private_key], nil ->
          "secret"
      end)

      {:ok, activity} =
        CommonAPI.post(user, %{
          status: "guys i just don't wanna leave the swamp",
          visibility: "public"
        })

      args = %{"op" => "add_to_index", "activity" => activity.id}
      assert_enqueued(worker: SearchIndexingWorker, args: args)
      assert :ok = perform_job(SearchIndexingWorker, args)

      {:ok, _} = CommonAPI.delete(activity.id, user)

      delete_args = %{"op" => "remove_from_index", "object" => activity.object.id}
      assert_enqueued(worker: SearchIndexingWorker, args: delete_args)
      assert :ok = perform_job(SearchIndexingWorker, delete_args)

      assert_received({:called_delete, delete_id})
      assert delete_id == to_string(activity.object.id)
    end

    test "deletes an orphaned document after the object row is gone" do
      object_id = "B9orphanedMeiliDoc"

      TeslaMock.mock(fn
        %{
          method: :delete,
          url: "http://meilisearch.example:7700/indexes/objects/documents/" <> id
        } ->
          send(self(), {:called_delete, id})
          %Tesla.Env{status: 202, body: ~s({"status":"enqueued"})}
      end)

      Config
      |> expect(:get, 3, fn
        [Pleroma.Search, :module], nil -> Meilisearch
        [Pleroma.Search.Meilisearch, :url], nil -> "http://meilisearch.example:7700"
        [Pleroma.Search.Meilisearch, :private_key], nil -> "secret"
      end)

      args = %{"op" => "remove_from_index", "object" => object_id}

      assert :ok = perform_job(SearchIndexingWorker, args)
      assert_received({:called_delete, ^object_id})
    end

    test "retries a document deletion rejected by Meilisearch" do
      object_id = "B9rejectedMeiliDoc"

      TeslaMock.mock(fn
        %{
          method: :delete,
          url: "http://meilisearch.example:7700/indexes/objects/documents/" <> _id
        } ->
          %Tesla.Env{status: 503, body: ~s({"message":"unavailable"})}
      end)

      Config
      |> expect(:get, 3, fn
        [Pleroma.Search, :module], nil -> Meilisearch
        [Pleroma.Search.Meilisearch, :url], nil -> "http://meilisearch.example:7700"
        [Pleroma.Search.Meilisearch, :private_key], nil -> "secret"
      end)

      assert {:error, {:http, 503}} =
               SearchIndexingWorker.perform(%Oban.Job{
                 args: %{"op" => "remove_from_index", "object" => object_id}
               })
    end
  end
end

# end of meilisearch_test.exs
