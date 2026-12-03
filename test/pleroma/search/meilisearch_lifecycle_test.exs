# Unfathomably search document lifecycle
# File: meilisearch_lifecycle_test.exs
# Purpose: Remove stale documents when current objects stop being indexable.
# Uses mocked HTTP requests, never production search contents.

defmodule Pleroma.Search.MeilisearchLifecycleTest do
  use Pleroma.DataCase

  import Mock
  import Mox, only: [stub: 3]

  alias Pleroma.Activity
  alias Pleroma.HTTP
  alias Pleroma.Object
  alias Pleroma.Search.Meilisearch
  alias Pleroma.UnstubbedConfigMock, as: Config

  require Pleroma.Constants

  setup do
    Config
    |> stub(:get, fn
      [Meilisearch, :url], nil -> "https://search.example"
      [Meilisearch, :private_key], nil -> nil
    end)

    :ok
  end

  @tag :stale_search_baseline
  test "a newly private post removes its formerly public document" do
    with_wire(fn ->
      assert :ok = Meilisearch.add_to_index(activity(%{"to" => []}))

      assert_received {:index_wire, :delete,
                       "https://search.example/indexes/objects/documents/42"}
    end)
  end

  for change <- [
        %{"indexable" => false},
        %{"discoverable" => false},
        %{"type" => "Tombstone"},
        %{"type" => "Article"},
        %{"content" => nil},
        %{"content" => ""},
        %{"content" => "."}
      ] do
    test "removes obsolete documents for #{inspect(change)}" do
      with_wire(fn ->
        assert :ok = Meilisearch.add_to_index(activity(unquote(Macro.escape(change))))

        assert_received {:index_wire, :delete,
                         "https://search.example/indexes/objects/documents/42"}
      end)
    end
  end

  test "valid public Notes still replace their document" do
    with_wire(fn ->
      assert :ok = Meilisearch.add_to_index(activity(%{}))
      assert_received {:index_wire, :put, "https://search.example/indexes/objects/documents"}
      refute_received {:index_wire, :delete, _url}
    end)
  end

  test "Announce envelopes do not delete the original document" do
    with_wire(fn ->
      entry = %{activity(%{}) | data: %{"type" => "Announce"}}
      assert :ok = Meilisearch.add_to_index(entry)
      refute_received {:index_wire, _method, _url}
    end)
  end

  test "unloaded objects remain a safe no-op" do
    with_wire(fn ->
      assert :ok = Meilisearch.add_to_index(%{activity(%{}) | object: nil})
      refute_received {:index_wire, _method, _url}
    end)
  end

  test "failed stale-document deletion remains retryable" do
    with_mock HTTP, [:passthrough],
      request: fn :delete, _url, _body, _headers, _options ->
        {:ok, %Tesla.Env{status: 503}}
      end do
      assert {:error, {:http, 503}} = Meilisearch.add_to_index(activity(%{"indexable" => false}))
    end
  end

  defp with_wire(callback) do
    owner = self()

    request = fn method, url, _body, _headers, _options ->
      send(owner, {:index_wire, method, url})
      {:ok, %Tesla.Env{status: 202, body: Jason.encode!(%{"status" => "enqueued"})}}
    end

    with_mock HTTP, [:passthrough], request: request do
      callback.()
    end
  end

  defp activity(changes) do
    data = %{
      "id" => "https://remote.example/posts/42",
      "type" => "Note",
      "content" => "public text",
      "published" => "2026-10-05T00:00:00Z",
      "to" => [Pleroma.Constants.as_public()],
      "cc" => []
    }

    %Activity{
      id: "fixture",
      data: %{"type" => "Create"},
      object: %Object{id: 42, data: Map.merge(data, changes)}
    }
  end
end

# end of meilisearch_lifecycle_test.exs
