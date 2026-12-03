# Unfathomably stored-object fetch planning tests
# File: remote_object_fetch_requests_test.exs
# Purpose: Protect quote/reply batching, depth limits and diagnostic identity.
# Owns private fixtures; does not fetch remote objects or publish social activity.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.RemoteObjectFetchRequestsTest do
  use Pleroma.DataCase, async: false

  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory

  alias Oban.Job
  alias Pleroma.Object
  alias Pleroma.RemoteObjectFetchRequests
  alias Pleroma.Repo
  alias Pleroma.Workers.RemoteFetcherWorker

  @quote "https://remote.example/objects/quote-planner"
  @first "https://remote.example/objects/reply-a"
  @second "https://remote.example/objects/reply-b"

  setup do
    clear_config([:instance, :federation_incoming_replies_max_depth], 3)
    :ok
  end

  test "empty references do not create jobs" do
    before = Repo.aggregate(Job, :count)
    assert {:ok, []} = RemoteObjectFetchRequests.enqueue(%Object{data: %{}}, false, 1)
    assert Repo.aggregate(Job, :count) == before
  end

  test "batches the quote before unique valid replies" do
    object = %Object{
      data: %{
        "quoteUrl" => @quote,
        "replies" => [@first, %{"id" => @second}, @first, nil, "", %{}, 12]
      }
    }

    assert {:ok, [quote, first, second]} = RemoteObjectFetchRequests.enqueue(object, false, 2)
    assert quote.args == %{"op" => "fetch_quote", "id" => @quote, "depth" => 2}
    assert first.args == %{"op" => "fetch_remote", "id" => @first, "depth" => 2, "thread" => true}
    assert second.args["id"] == @second
    assert second.args["thread"]
  end

  test "a cached quote does not suppress its missing replies" do
    insert(:note, data: %{"id" => @quote})
    object = %Object{data: %{"quoteUrl" => @quote, "replies" => [@first]}}
    assert {:ok, [reply]} = RemoteObjectFetchRequests.enqueue(object, false, 1)
    assert reply.args["id"] == @first
    assert reply.args["op"] == "fetch_remote"
  end

  test "already counted quotes are not fetched again" do
    object = %Object{data: %{"quoteUrl" => @quote, "replies" => [@first]}}
    assert {:ok, [reply]} = RemoteObjectFetchRequests.enqueue(object, true, 1)
    assert reply.args["id"] == @first
  end

  test "reply depth guard retains the independent quote request" do
    clear_config([:instance, :federation_incoming_replies_max_depth], 1)
    object = %Object{data: %{"quoteUrl" => @quote, "replies" => [@first]}}
    assert {:ok, [quote]} = RemoteObjectFetchRequests.enqueue(object, false, 2)
    assert quote.args["op"] == "fetch_quote"
  end

  test "a replies collection reference is not treated as an inline item list" do
    object = %Object{data: %{"replies" => %{"type" => "Collection", "items" => [@first]}}}
    assert {:ok, []} = RemoteObjectFetchRequests.enqueue(object, false, 1)
  end

  test "reports a transient batch failure rather than losing the request" do
    object = %Object{data: %{"quoteUrl" => @quote, "replies" => [@first]}}

    with_mock RemoteFetcherWorker, [:passthrough],
      enqueue_many: fn _requests ->
        {:error, :database_unavailable}
      end do
      log =
        capture_log([level: :warning], fn ->
          assert {:error, :database_unavailable} =
                   RemoteObjectFetchRequests.enqueue(object, false, 1)
        end)

      assert log =~ "Deferred quote hydration could not be scheduled"
      refute log =~ @quote
    end
  end
end

# end of remote_object_fetch_requests_test.exs
