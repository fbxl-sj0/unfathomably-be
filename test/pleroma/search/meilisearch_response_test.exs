# Unfathomably BE Test Suite
# --------------------------
#
# File: meilisearch_response_test.exs
#
# Purpose:
#   Keep search and indexing calls safe when the external index misbehaves.
#
# Responsibilities:
#   - reject non-success and non-JSON Meilisearch responses
#   - reject malformed search results without raising in the request path
#
# This file intentionally does not contact a live Meilisearch server.

defmodule Pleroma.Search.MeilisearchResponseTest do
  use Pleroma.DataCase, async: false

  import Tesla.Mock

  alias Pleroma.Search.Meilisearch

  setup do
    Mox.stub(Pleroma.UnstubbedConfigMock, :get, &Pleroma.Config.get/2)
    clear_config([Meilisearch, :url], "http://meilisearch.example:7700")
    :ok
  end

  test "does not decode a proxy error page as a successful response" do
    mock(fn _request -> %Tesla.Env{status: 502, body: "<html>Bad gateway</html>"} end)

    assert {:error, {:http, 502}} = Meilisearch.meili_get("/version")
  end

  test "returns an error for malformed JSON on a successful response" do
    mock(fn _request -> %Tesla.Env{status: 200, body: "not JSON"} end)

    assert {:error, :invalid_meilisearch_response} = Meilisearch.meili_get("/version")
  end

  test "does not treat a JSON error response as a successful index task" do
    mock(fn _request -> %Tesla.Env{status: 400, body: ~s({"message":"bad index"})} end)

    assert {:error, {:http, 400}} = Meilisearch.meili_put("/indexes/objects/documents", [])
  end

  test "returns an error for search responses without a hits array" do
    mock(fn _request -> %Tesla.Env{status: 200, body: ~s({"unexpected":true})} end)

    assert {:error, :invalid_meilisearch_response} =
             Meilisearch.search(nil, "example", limit: 5)
  end
end

# end of meilisearch_response_test.exs
