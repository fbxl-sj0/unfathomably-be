# Unfathomably BE
# File: object/fetcher_cache_failure_contract_test.exs
# Purpose: Preserve fetch failures without replaying their callback.
# Responsibilities: Courier outcomes, cache recovery and original exceptions.
# Does not perform real network requests or production federation.

defmodule Pleroma.Object.FetcherCacheFailureContractTest do
  use Pleroma.DataCase, async: false
  import Mock
  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.Federator
  @cache_provider Pleroma.Config.get([:cachex, :provider], Cachex)
  @object_url "https://cache-boundary.example/objects/original"

  setup do
    Process.put(:native_fetch_attempts, 0)
    :ok
  end

  defp attempt,
    do: Process.put(:native_fetch_attempts, Process.get(:native_fetch_attempts, 0) + 1)

  defp courier(_cache, key, fallback), do: fallback.(key)

  defp invoke(policy, cache, options \\ []) do
    with_mocks [
      {Object, [:passthrough], get_cached_by_ap_id: fn _id -> nil end},
      {Federator, [:passthrough], allowed_thread_distance?: policy},
      {@cache_provider, [:passthrough], fetch: cache}
    ] do
      Fetcher.fetch_object_from_id(@object_url, options)
    end
  end

  test "an ingestion exception is raised once with its original message" do
    assert_raise RuntimeError, "original ingestion failure", fn ->
      invoke(
        fn _depth ->
          attempt()
          raise "original ingestion failure"
        end,
        &courier/3
      )
    end

    assert Process.get(:native_fetch_attempts) == 1
  end

  test "a callback throw is not mistaken for a cache outage" do
    assert catch_throw(
             invoke(
               fn _depth ->
                 attempt()
                 throw(:original_throw)
               end,
               &courier/3
             )
           ) == :original_throw

    assert Process.get(:native_fetch_attempts) == 1
  end

  test "a callback exit is not mistaken for a cache outage" do
    assert catch_exit(
             invoke(
               fn _depth ->
                 attempt()
                 exit(:original_exit)
               end,
               &courier/3
             )
           ) == :original_exit

    assert Process.get(:native_fetch_attempts) == 1
  end

  test "prefetched exceptions bypass cache recovery" do
    assert_raise RuntimeError, "prefetched ingestion failure", fn ->
      invoke(
        fn _depth ->
          attempt()
          raise "prefetched ingestion failure"
        end,
        fn _cache, _key, _fallback -> flunk("prefetched objects must bypass Courier") end,
        prefetched_object: nil
      )
    end

    assert Process.get(:native_fetch_attempts) == 1
  end

  test "a cache error before callback execution permits one direct attempt" do
    assert invoke(
             fn _depth ->
               attempt()
               false
             end,
             fn _cache, _key, _fallback -> {:error, :cache_unavailable} end
           ) == {:error, :allowed_depth}

    assert Process.get(:native_fetch_attempts) == 1
  end

  test "a cache exception before callback execution permits one direct attempt" do
    assert invoke(
             fn _depth ->
               attempt()
               false
             end,
             fn _cache, _key, _fallback -> raise "cache unavailable" end
           ) == {:error, :allowed_depth}

    assert Process.get(:native_fetch_attempts) == 1
  end

  test "a cache exit before callback execution permits one direct attempt" do
    assert invoke(
             fn _depth ->
               attempt()
               false
             end,
             fn _cache, _key, _fallback -> exit(:cache_unavailable) end
           ) == {:error, :allowed_depth}

    assert Process.get(:native_fetch_attempts) == 1
  end

  test "ordinary callback errors retain their classification" do
    assert invoke(
             fn _depth ->
               attempt()
               false
             end,
             &courier/3
           ) == {:error, :allowed_depth}

    assert Process.get(:native_fetch_attempts) == 1
  end

  test "a negative cache hit does not execute the network fallback" do
    assert invoke(
             fn _depth -> flunk("cached failure must not fetch again") end,
             fn _cache, _key, _fallback -> {:ok, {:error, {:http, 429}}} end
           ) == {:error, {:http, 429}}

    assert Process.get(:native_fetch_attempts) == 0
  end

  test "a successful Courier result keeps the object contract" do
    object = %Object{data: %{"id" => @object_url}}

    assert invoke(
             fn _depth -> flunk("a returned object must not fetch again") end,
             fn _cache, _key, _fallback -> {:ignore, {:ok, object}} end
           ) == {:ok, object}

    assert Process.get(:native_fetch_attempts) == 0
  end
end

# end of object/fetcher_cache_failure_contract_test.exs
