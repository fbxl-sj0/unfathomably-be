# Project: Unfathomably bounded lookup integration
# File: bounded_lookup_context_test.exs
# Purpose: Qualify caller and diagnostic context across owned lookup workers.
# Responsibilities: Real process-local dispatch, nested calls and isolation.
# Does not bypass HTTP admission or use shared global response mocks.
defmodule Pleroma.HTTP.BoundedLookupContextTest do
  use ExUnit.Case, async: false

  alias Pleroma.HTTP.BoundedLookup

  # These callbacks perform no network I/O. One second leaves scheduler margin
  # while a broken context integration still fails with a bounded result.
  @lookup_timeout 1_000

  test "lookup workers inherit caller chains without linking the HTTP caller" do
    owner = self()
    inherited = Process.get(:"$callers", [])

    assert {:ok, {worker, callers, links}} =
             BoundedLookup.run(
               fn ->
                 {:links, links} = Process.info(owner, :links)
                 {self(), Process.get(:"$callers", []), links}
               end,
               @lookup_timeout
             )

    assert worker != owner
    assert callers == [owner | inherited]
    refute worker in links
  end

  test "lookup diagnostics retain caller metadata without leaking worker mutations" do
    original = Logger.metadata()

    Logger.metadata(
      path: "caller",
      actor: "https://example.com/alice"
    )

    expected = Map.new(Logger.metadata())

    try do
      assert {:ok, {before, after_change}} =
               BoundedLookup.run(
                 fn ->
                   before = Map.new(Logger.metadata())
                   Logger.metadata(path: "worker")
                   {before, Map.new(Logger.metadata())}
                 end,
                 @lookup_timeout
               )

      assert before == expected
      assert after_change.path == "worker"
      assert Map.new(Logger.metadata()) == expected

      assert {:ok, ^expected} =
               BoundedLookup.run(fn -> Map.new(Logger.metadata()) end, @lookup_timeout)
    after
      Logger.reset_metadata(original)
    end
  end

  test "owned workers can use an actual process local HTTP response fixture" do
    request = %Tesla.Env{method: :get, url: "https://example.com/owned-fixture"}

    Tesla.Mock.mock(fn ^request ->
      %Tesla.Env{request | status: 200, body: "owned-caller-response"}
    end)

    assert {:ok, {:ok, %Tesla.Env{status: 200, body: "owned-caller-response"}}} =
             BoundedLookup.run(fn -> Tesla.Mock.call(request, []) end, @lookup_timeout)
  end

  test "nested and repeated operations do not accumulate previous caller chains" do
    owner = self()
    inherited = Process.get(:"$callers", [])

    for _iteration <- 1..40 do
      assert {:ok, {outer, outer_chain, {:ok, inner_chain}}} =
               BoundedLookup.run(
                 fn ->
                   outer = self()
                   outer_chain = Process.get(:"$callers", [])

                   inner =
                     BoundedLookup.run(fn -> Process.get(:"$callers", []) end, @lookup_timeout)

                   {outer, outer_chain, inner}
                 end,
                 @lookup_timeout
               )

      assert outer_chain == [owner | inherited]
      assert inner_chain == [outer, owner | inherited]
    end
  end
end

# end of bounded_lookup_context_test.exs
