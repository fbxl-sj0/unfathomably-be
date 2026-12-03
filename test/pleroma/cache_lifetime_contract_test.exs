# Project: Unfathomably
# File: cache_lifetime_contract_test.exs
# Purpose: Verify application cache writes against the installed Cachex contract.
# Responsibilities: Real per-entry expiry without an inherited default lifetime.
# This file does not alter application caches, contact peers or wait for expiry.

defmodule Pleroma.CacheLifetimeContractTest do
  use Pleroma.DataCase, async: false

  import Cachex.Spec, only: [expiration: 1]
  import Mock
  import Mox
  import Tesla.Mock

  alias Pleroma.Web.ActivityPub.CastlingDiscovery
  alias Pleroma.Web.ActivityPub.NativeCatalog
  alias Pleroma.Web.ActivityPub.NativeDiscovery

  setup do
    cache = __MODULE__

    start_supervised!(%{
      id: cache,
      start:
        {Cachex, :start_link, [cache, [expiration: expiration(default: nil, interval: nil)]]},
      type: :supervisor
    })

    # Forward the compile-time test provider into a private real cache. A
    # mock accepting arbitrary keywords cannot prove that expiry is applied.
    stub(Pleroma.CachexMock, :get, fn _application_cache, key -> Cachex.get(cache, key) end)

    stub(Pleroma.CachexMock, :put, fn _application_cache, key, value, options ->
      Cachex.put(cache, key, value, options)
    end)

    {:ok, cache: cache}
  end

  test "catalogue results and pacing entries explicitly expire after five minutes", %{
    cache: cache
  } do
    query = "cache lifetime unique native784"

    mock(fn %{method: :get, url: url} ->
      assert String.starts_with?(url, "https://openlibrary.org/search.json?")
      %Tesla.Env{status: 200, body: Jason.encode!(%{"docs" => []})}
    end)

    with_mock NativeDiscovery, search: fn _params -> %{items: []} end do
      assert {:ok, []} = NativeCatalog.search("books", query)
    end

    for key <- [{:open_library_search, query}, {:provider_last_request, :open_library}] do
      assert {:ok, ttl} = Cachex.ttl(cache, key)
      assert is_integer(ttl)
      assert ttl > :timer.minutes(4)
      assert ttl <= :timer.minutes(5)
    end
  end

  test "chess discovery retains its bounded stale fallback for thirty minutes", %{cache: cache} do
    index = "https://castling-cache.example"
    clear_config([:native_discovery, :castling_indexes], [index])

    mock(fn %{method: :get, url: url} ->
      assert String.starts_with?(url, index)
      %Tesla.Env{status: 200, body: "<html><body></body></html>"}
    end)

    assert [_local, %{provider: %{status: "ready"}}] = CastlingDiscovery.searches("", 6, 0)

    assert {:ok, ttl} = Cachex.ttl(cache, {:castling_index, index, "", 6})
    assert is_integer(ttl)
    assert ttl > :timer.minutes(29)
    assert ttl <= :timer.minutes(30)
  end
end

# end of cache_lifetime_contract_test.exs
