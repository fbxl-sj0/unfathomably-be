# Unfathomably BE
# File: fetcher_rate_limit_test.exs
# Purpose: Keep raw and ingestion fetches from immediately repeating HTTP 429.
# Responsibilities: Exercise shared cooldown, fresh content, and security gates.
# This file does not contact remote servers or change production data.

defmodule Pleroma.Object.FetcherRateLimitTest do
  use Pleroma.DataCase

  alias Pleroma.Object.Fetcher

  import Mock
  import Tesla.Mock

  @moduletag capture_log: true

  setup do
    cooldown_key = {Pleroma.HTTP.RemoteCooldown, :origins}
    previous_cooldown = :persistent_term.get(cooldown_key, :missing)
    :persistent_term.erase(cooldown_key)

    on_exit(fn ->
      if previous_cooldown == :missing,
        do: :persistent_term.erase(cooldown_key),
        else: :persistent_term.put(cooldown_key, previous_cooldown)
    end)

    clear_config([:instance, :federating], true)
    clear_config([:activitypub, :sign_object_fetches], false)
    id = "https://rate-limit.example/objects/#{System.unique_integer([:positive])}"
    cache_key = {:remote_object_rate_limit, id, false}
    {:ok, counter} = Agent.start_link(fn -> 0 end)

    on_exit(fn -> Cachex.del(:object_cache, cache_key) end)

    mock(fn %{method: :get, url: ^id} ->
      Agent.update(counter, &(&1 + 1))
      %Tesla.Env{status: 429}
    end)

    {:ok, id: id, cache_key: cache_key, counter: counter}
  end

  test "shares a cooldown across prefetch, raw objects, and collections", context do
    assert {:error, {:http, 429}} =
             Fetcher.fetch_prefetched_remote_object_from_id(context.id)

    assert {:error, {:http, 429}} =
             Fetcher.fetch_and_contain_remote_object_from_id(context.id)

    assert {:error, {:http, 429}} =
             Fetcher.fetch_and_contain_remote_collection_from_id(context.id)

    assert Agent.get(context.counter, & &1) == 1
    assert {:ok, ttl} = Cachex.ttl(:object_cache, context.cache_key)
    assert ttl > 0 and ttl <= :timer.seconds(15)
  end

  test "does not evade a peer rate limit by changing ingestion options", context do
    assert {:error, {:http, 429}} =
             Fetcher.fetch_and_contain_remote_object_from_id(context.id)

    for options <- [[], [depth: 1], [depth: 2]] do
      on_exit(fn ->
        Cachex.del(:object_cache, {:remote_object_fetch, context.id, options})
      end)

      assert {:error, {:http, 429}} = Fetcher.fetch_object_from_id(context.id, options)
    end

    assert Agent.get(context.counter, & &1) == 1
  end

  test "allows a fresh request after the cooldown entry expires", context do
    assert {:error, {:http, 429}} =
             Fetcher.fetch_and_contain_remote_object_from_id(context.id)

    # Expire the entry explicitly rather than making the test sleep for the
    # production cooldown. Its configured TTL is covered independently above.
    assert {:ok, true} = Cachex.expire(:object_cache, context.cache_key, -1)
    expire_origin_cooldown()
    body = object(context.id, "Available again")
    mock(fn %{method: :get} -> response(body) end)

    assert {:ok, ^body} = Fetcher.fetch_and_contain_remote_object_from_id(context.id)
  end

  test "never caches successful wire content", context do
    counter = context.counter

    mock(fn %{method: :get} ->
      number = Agent.get_and_update(counter, fn count -> {count + 1, count + 1} end)
      response(object(context.id, "Revision #{number}"))
    end)

    assert {:ok, %{"content" => "Revision 1"}} =
             Fetcher.fetch_and_contain_remote_object_from_id(context.id)

    assert {:ok, %{"content" => "Revision 2"}} =
             Fetcher.fetch_and_contain_remote_object_from_id(context.id)

    assert {:ok, nil} = Cachex.get(:object_cache, context.cache_key)
  end

  for status <- [401, 403] do
    test "does not cache HTTP #{status} permission failures", context do
      counter = context.counter

      mock(fn %{method: :get} ->
        Agent.update(counter, &(&1 + 1))
        %Tesla.Env{status: unquote(status)}
      end)

      for _attempt <- 1..2 do
        assert {:error, :forbidden} =
                 Fetcher.fetch_and_contain_remote_object_from_id(context.id)
      end

      assert Agent.get(counter, & &1) == 2
      assert {:ok, nil} = Cachex.get(:object_cache, context.cache_key)
    end
  end

  test "respects the origin cooldown for other resources at the same peer", context do
    assert {:error, {:http, 429}} =
             Fetcher.fetch_and_contain_remote_object_from_id(context.id)

    other_id = context.id <> "-other"
    mock(fn %{method: :get, url: ^other_id} -> flunk("origin cooldown must prevent HTTP") end)

    assert {:error, {:http, 429}} = Fetcher.fetch_and_contain_remote_object_from_id(other_id)
    assert Agent.get(context.counter, & &1) == 1
  end

  test "an origin cooldown does not block an unrelated peer", context do
    assert {:error, {:http, 429}} = Fetcher.fetch_and_contain_remote_object_from_id(context.id)

    other_id = "https://unrelated-rate-limit.example/objects/one"
    body = object(other_id, "Another peer")
    mock(fn %{method: :get, url: ^other_id} -> response(body) end)
    assert {:ok, ^body} = Fetcher.fetch_and_contain_remote_object_from_id(other_id)
  end

  test "still enforces object identity after a rate-limited request", context do
    assert {:error, {:http, 429}} =
             Fetcher.fetch_and_contain_remote_object_from_id(context.id)

    Cachex.del(:object_cache, context.cache_key)
    expire_origin_cooldown()
    mock(fn %{method: :get} -> response(object(context.id <> "-impostor", "Wrong ID")) end)

    assert {:error, :object_identifier_mismatch} =
             Fetcher.fetch_and_contain_remote_object_from_id(context.id)
  end

  test "checks federation and MRF before returning a cached failure", context do
    assert {:error, {:http, 429}} =
             Fetcher.fetch_and_contain_remote_object_from_id(context.id)

    clear_config([:instance, :federating], false)

    assert {:error, :federation_disabled} =
             Fetcher.fetch_and_contain_remote_object_from_id(context.id)

    clear_config([:instance, :federating], true)

    with_mock Pleroma.Web.ActivityPub.MRF, [:passthrough], id_filter: fn _id -> false end do
      assert {:error, {:reject, "Filtered by id"}} =
               Fetcher.fetch_and_contain_remote_object_from_id(context.id)
    end

    assert Agent.get(context.counter, & &1) == 1
  end

  test "cache errors do not repeat or hide the network result", context do
    with_mock Cachex, [:passthrough],
      get: fn _cache, _key -> {:error, :cache_unavailable} end,
      put: fn _cache, _key, _value, _options -> {:error, :cache_unavailable} end do
      assert {:error, {:http, 429}} =
               Fetcher.fetch_and_contain_remote_object_from_id(context.id)
    end

    assert Agent.get(context.counter, & &1) == 1
  end

  test "uses the origin cooldown without counting another peer response", context do
    first = context.id
    second = first <> "-cached"

    on_exit(fn ->
      for target <- [first, second] do
        Cachex.del(:object_cache, {:remote_object_fetch, target, []})
        Cachex.del(:object_cache, {:remote_object_fetch, target, [depth: 1]})
        Cachex.del(:object_cache, {:remote_object_rate_limit, target, false})
      end
    end)

    fresh =
      ExUnit.CaptureLog.capture_log([level: :warning], fn ->
        assert {:error, {:http, 429}} = Fetcher.fetch_object_from_id(first)
      end)

    assert fresh =~ "Remote object #{first} returned HTTP 429"

    cached =
      ExUnit.CaptureLog.capture_log([level: :warning], fn ->
        assert {:error, {:http, 429}} = Fetcher.fetch_object_from_id(first, depth: 1)
        assert {:error, {:http, 429}} = Fetcher.fetch_object_from_id(second)

        assert {:error, {:http, 429}} =
                 Pleroma.Web.ActivityPub.ActivityPub.make_user_from_ap_id(second)
      end)

    refute cached =~ "returned HTTP 429"
    assert Agent.get(context.counter, & &1) == 1
    assert {:ok, nil} = Cachex.get(:object_cache, {:remote_object_rate_limit, second, false})
    assert {:ok, nil} = Cachex.get(:object_cache, {:remote_object_fetch, second, []})

    expire_origin_cooldown()
    body = object(second, "Peer recovered")
    mock(fn %{method: :get, url: ^second} -> response(body) end)
    assert {:ok, ^body} = Fetcher.fetch_and_contain_remote_object_from_id(second)
  end

  test "keeps a deferred featured root out of the failed collection cache", context do
    activity_pub = Pleroma.Web.ActivityPub.ActivityPub
    featured = context.id <> "/featured"
    on_exit(fn -> Cachex.del(:failed_featured_collection_cache, featured) end)

    assert {:error, {:http, 429}} =
             Fetcher.fetch_and_contain_remote_object_from_id(context.id)

    logs =
      ExUnit.CaptureLog.capture_log([level: :warning], fn ->
        assert {:error, {:http, 429}} =
                 activity_pub.fetch_featured_collection_from_ap_id(featured)
      end)

    refute logs =~ "Could not fetch or read featured collection"
    assert Agent.get(context.counter, & &1) == 1
    assert {:ok, nil} = Cachex.get(:failed_featured_collection_cache, featured)

    expire_origin_cooldown()
    body = %{"id" => featured, "type" => "OrderedCollection", "orderedItems" => []}
    mock(fn %{method: :get, url: ^featured} -> response(body) end)
    assert {:ok, %{}} = activity_pub.fetch_featured_collection_from_ap_id(featured)
  end

  test "can retry a featured collection whose page hit an existing cooldown", context do
    activity_pub = Pleroma.Web.ActivityPub.ActivityPub
    featured = context.id <> "/featured"
    page = featured <> "?page=1"
    on_exit(fn -> Cachex.del(:failed_featured_collection_cache, featured) end)

    root = %{"id" => featured, "type" => "OrderedCollection", "first" => page}

    mock(fn %{method: :get, url: ^featured} ->
      Agent.update(context.counter, &(&1 + 1))
      :ok = Pleroma.HTTP.RemoteCooldown.record(page, [{"retry-after", "5"}])
      response(root)
    end)

    logs =
      ExUnit.CaptureLog.capture_log([level: :warning], fn ->
        assert {:error, :collection_incomplete} =
                 activity_pub.fetch_featured_collection_from_ap_id(featured)

        assert {:ok, %{}} =
                 activity_pub.fetch_and_prepare_featured_from_ap_id(%{
                   "type" => "OrderedCollection",
                   "first" => page
                 })
      end)

    refute logs =~ "Could not fetch or read featured collection"
    assert Agent.get(context.counter, & &1) == 1
    assert {:ok, nil} = Cachex.get(:failed_featured_collection_cache, featured)

    expire_origin_cooldown()
    body = %{"id" => page, "type" => "OrderedCollectionPage", "orderedItems" => []}

    mock(fn
      %{method: :get, url: ^featured} -> response(root)
      %{method: :get, url: ^page} -> response(body)
    end)

    assert {:ok, %{}} = activity_pub.fetch_featured_collection_from_ap_id(featured)
  end

  test "retains the warning and collection cooldown for a wire HTTP 429", context do
    activity_pub = Pleroma.Web.ActivityPub.ActivityPub
    on_exit(fn -> Cachex.del(:failed_featured_collection_cache, context.id) end)

    logs =
      ExUnit.CaptureLog.capture_log([level: :warning], fn ->
        assert {:error, {:http, 429}} =
                 activity_pub.fetch_featured_collection_from_ap_id(context.id)
      end)

    assert logs =~ "Could not fetch or read featured collection"
    assert logs =~ "remote returned HTTP 429"
    assert Agent.get(context.counter, & &1) == 1
    assert {:ok, true} = Cachex.get(:failed_featured_collection_cache, context.id)
  end

  defp expire_origin_cooldown do
    key = {Pleroma.HTTP.RemoteCooldown, :origins}
    state = :persistent_term.get(key, %{})
    expired = System.monotonic_time(:millisecond) - 1
    :persistent_term.put(key, Map.put(state, {"https", "rate-limit.example", 443}, expired))
  end

  defp object(id, content) do
    %{
      "id" => id,
      "type" => "Note",
      "attributedTo" => URI.merge(id, "/users/author") |> URI.to_string(),
      "content" => content
    }
  end

  defp response(body) do
    %Tesla.Env{
      status: 200,
      headers: [{"content-type", "application/activity+json"}],
      body: Jason.encode!(body)
    }
  end
end

# end of fetcher_rate_limit_test.exs
