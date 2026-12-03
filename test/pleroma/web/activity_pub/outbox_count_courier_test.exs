# Unfathomably ActivityPub
# File: outbox_count_courier_test.exs
# Purpose: Prove usable outboxes while a real shared count loader is unfinished.
# Responsibilities: Courier lifetime, deduplication, cached counts and page privacy.
# Does not contact peers, alter production data or run maintenance jobs.

defmodule Pleroma.Web.ActivityPub.OutboxCountCourierTest do
  use Pleroma.Web.ConnCase

  import Mock
  import Pleroma.Factory

  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.CommonAPI

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    :ok
  end

  test "timed-out waiters retain a single real Courier count and later expose its result", %{
    conn: conn
  } do
    author = insert(:user)
    User.set_cache(author)
    owner = self()
    key = {:activity_pub_outbox_total, author.id, nil}

    Mox.stub(Pleroma.CachexMock, :fetch, fn
      :web_resp_cache, ^key, loader -> Cachex.fetch(:web_resp_cache, key, loader)
      cache, cache_key, loader -> Pleroma.CachexProxy.fetch(cache, cache_key, loader)
    end)

    with_mock ActivityPub, [:passthrough],
      count_user_activities: fn _author, _reader, _options ->
        send(owner, {:count_started, self()})

        receive do
          :finish_count -> 3
        after
          2_000 -> raise "Courier fixture deadline"
        end
      end do
      first = get(conn, "/users/#{author.nickname}/outbox")
      assert first.status == 200
      refute Map.has_key?(Jason.decode!(response(first, 200)), "totalItems")
      assert_receive {:count_started, courier}
      assert Process.alive?(courier)

      second = conn |> recycle() |> get("/users/#{author.nickname}/outbox")
      assert second.status == 200
      refute Map.has_key?(Jason.decode!(response(second, 200)), "totalItems")
      # Meck records completed calls, not the blocked call still in progress.
      refute_receive {:count_started, _duplicate}, 100

      send(courier, :finish_count)
      third = conn |> recycle() |> get("/users/#{author.nickname}/outbox")
      assert Jason.decode!(response(third, 200))["totalItems"] == 3
      assert Cachex.get(:web_resp_cache, key) == {:ok, 3}
      assert :meck.num_calls(ActivityPub, :count_user_activities, [:_, :_, :_]) == 1
    end
  end

  test "a page returns visible content without blocking on its total", %{conn: conn} do
    author = insert(:user)
    recipient = insert(:user)
    assert {:ok, public} = CommonAPI.post(author, %{status: "Visible page item"})

    assert {:ok, _private} =
             CommonAPI.post(author, %{
               status: "@#{recipient.nickname} Private page item",
               visibility: "direct"
             })

    User.set_cache(author)
    key = {:activity_pub_outbox_total, author.id, nil}
    assert {:ok, true} = Cachex.put(:web_resp_cache, key, {:error, :outbox_total_unavailable})
    page = get(conn, "/users/#{author.nickname}/outbox?page=true&limit=1")
    body = Jason.decode!(response(page, 200))
    assert body["type"] == "OrderedCollectionPage"
    assert [item] = body["orderedItems"]
    assert item["id"] == public.data["id"]
    refute Map.has_key?(body, "totalItems")
    refute response(page, 200) =~ "Private page item"
  end
end

# end of outbox_count_courier_test.exs
