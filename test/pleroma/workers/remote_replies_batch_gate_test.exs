# Project: Unfathomably native collection batch qualification
# File: remote_replies_batch_gate_test.exs
# Purpose: Prove collection failures stop downstream work at the real wire.
# Responsibilities: Owned identities, exact requests and SQL queue assertions.
# Does not contact public peers, verify TLS or publish production activity.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.RemoteRepliesBatchGateTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  import Pleroma.Factory

  alias Pleroma.NativeDocumentPeer, as: Peer
  alias Pleroma.Object.Fetcher
  alias Pleroma.Workers.RemoteFetcherWorker
  alias Pleroma.Workers.RemoteRepliesFetcherWorker

  require Pleroma.Constants

  setup do
    clear_config([:instance, :federating], true)
    clear_config([:activitypub, :sign_object_fetches], false)

    clear_config([:activitypub, :remote_replies_collection_refresh],
      enabled: true,
      schedule: [0, 60],
      triggered_refresh_delay: 0,
      triggered_refresh_ancestor_depth: 3,
      max_pages: 6,
      max_items: 40
    )

    {:ok, routes} = Agent.start(fn -> %{} end)

    peer =
      Peer.start(fn request ->
        Agent.get(routes, &Map.get(&1, request.target, %{status: 404, body: "", headers: []}))
      end)

    origin = Peer.scoped_url(peer, "") |> String.replace_prefix("http://", "https://")
    actor = origin <> "/actors/alice"
    collection = origin <> "/objects/parent/replies"

    user = insert(:user, local: false, ap_id: actor, follower_address: actor <> "/followers")

    parent =
      insert(:note,
        user: user,
        data: %{
          "id" => origin <> "/objects/parent",
          "actor" => actor,
          "attributedTo" => actor,
          "to" => [Pleroma.Constants.as_public()],
          "cc" => [],
          "replies_collection" => collection
        }
      )

    previous_adapter = Application.fetch_env(:tesla, :adapter)
    Application.put_env(:tesla, :adapter, Peer.Adapter)

    on_exit(fn ->
      case previous_adapter do
        {:ok, adapter} -> Application.put_env(:tesla, :adapter, adapter)
        :error -> Application.delete_env(:tesla, :adapter)
      end
    end)

    on_exit(fn ->
      if Process.alive?(routes) do
        Agent.get(routes, &Map.keys/1)
        |> Enum.each(fn target ->
          Cachex.del(
            :object_cache,
            {:remote_object_rate_limit, "https://8.8.8.8:#{peer.port}#{target}", false}
          )
        end)

        Agent.stop(routes)
      end
    end)

    %{peer: peer, routes: routes, origin: origin, collection: collection, parent: parent}
  end

  test "scoped identities remain distinct when the physical origin is reused", fixture do
    other = Peer.start(fn _ -> %{status: 404, body: "", headers: []} end)
    reused = %{other | port: fixture.peer.port}
    first = Peer.scoped_url(fixture.peer, "/keys/server")
    second = Peer.scoped_url(reused, "/keys/server")
    assert URI.parse(first).port == URI.parse(second).port
    refute first == second
    assert first == Peer.scoped_url(fixture.peer, "/keys/server")
  end

  test "scoped paths reject targets which could escape their identity", fixture do
    Enum.each(
      ["//elsewhere", "/../keys", "/a/./keys", "/keys?q=1", "/keys#x", "/%2e%2e/keys", "keys"],
      fn target ->
        assert_raise ArgumentError, fn -> Peer.scoped_path(fixture.peer, target) end
      end
    )
  end

  test "a root 429 stops without starting pages or scheduling another refresh", fixture do
    route(fixture, fixture.collection, %{status: 429, body: "", headers: []})
    assert {:cancel, :rate_limited} = refresh(fixture)
    assert targets(fixture) == [URI.parse(fixture.collection).path]
    assert_no_jobs()
  end

  test "a first-page 429 prevents every later page and downstream reply job", fixture do
    pages(fixture)
    route(fixture, fixture.collection <> "/first", %{status: 429, body: "", headers: []})
    assert {:cancel, :rate_limited} = refresh(fixture)

    assert targets(fixture) ==
             Enum.map([fixture.collection, fixture.collection <> "/first"], &URI.parse(&1).path)

    assert_no_jobs()
  end

  test "an independent 500 stays retryable but does not leak partial batch work", fixture do
    pages(fixture)
    route(fixture, fixture.collection <> "/first", %{status: 500, body: "", headers: []})
    assert {:error, {:http, 500}} = refresh(fixture)

    assert targets(fixture) ==
             Enum.map([fixture.collection, fixture.collection <> "/first"], &URI.parse(&1).path)

    assert_no_jobs()
  end

  test "a successful batch enqueues unique replies and only then its next refresh", fixture do
    pages(fixture)
    assert :ok = refresh(fixture)
    assert length(targets(fixture)) == 3
    jobs = all_enqueued(worker: RemoteFetcherWorker)

    assert jobs |> Enum.map(& &1.args["id"]) |> Enum.sort() ==
             Enum.map(1..3, &(fixture.origin <> "/replies/#{&1}"))

    assert length(all_enqueued(worker: RemoteRepliesFetcherWorker)) == 1
  end

  test "a collection cooldown covers another namespace on the same origin", fixture do
    other = Peer.start(fn _ -> %{status: 404, body: "", headers: []} end)
    reused = %{other | port: fixture.peer.port}
    second = Peer.scoped_url(reused, "/replies") |> String.replace_prefix("http://", "https://")
    route(fixture, fixture.collection, %{status: 429, body: "", headers: []})

    route(
      fixture,
      second,
      Peer.json(%{"id" => second, "type" => "OrderedCollection", "orderedItems" => []})
    )

    assert {:error, {:http, 429}} =
             Fetcher.fetch_and_contain_remote_collection_from_id(fixture.collection)

    assert {:error, {:http, 429}} = Fetcher.fetch_and_contain_remote_collection_from_id(second)
    assert length(targets(fixture)) == 1
  end

  test "a repeated rate-limited batch uses its cooldown without another wire request", fixture do
    route(fixture, fixture.collection, %{status: 429, body: "", headers: []})
    assert {:cancel, :rate_limited} = refresh(fixture)
    assert {:cancel, :rate_limited} = refresh(fixture)
    assert length(targets(fixture)) == 1
    assert_no_jobs()
  end

  defp pages(fixture) do
    first = fixture.collection <> "/first"
    last = fixture.collection <> "/last"
    reply = fn number -> fixture.origin <> "/replies/#{number}" end

    route(
      fixture,
      fixture.collection,
      Peer.json(%{
        "id" => fixture.collection,
        "type" => "OrderedCollection",
        "orderedItems" => [reply.(1)],
        "first" => first,
        "next" => last
      })
    )

    route(
      fixture,
      first,
      Peer.json(%{
        "id" => first,
        "type" => "OrderedCollectionPage",
        "partOf" => fixture.collection,
        "orderedItems" => [reply.(1), reply.(2)]
      })
    )

    route(
      fixture,
      last,
      Peer.json(%{
        "id" => last,
        "type" => "OrderedCollectionPage",
        "partOf" => fixture.collection,
        "orderedItems" => [reply.(3)]
      })
    )
  end

  defp route(fixture, url, response) do
    Agent.update(fixture.routes, &Map.put(&1, URI.parse(url).path, response))
  end

  defp targets(fixture), do: Enum.map(Peer.requests(fixture.peer), & &1.target)

  defp refresh(fixture) do
    perform_job(RemoteRepliesFetcherWorker, %{
      "op" => "refresh_replies",
      "object_id" => fixture.parent.data["id"],
      "collection_id" => fixture.collection,
      "depth" => 1,
      "refresh_index" => 0
    })
  end

  defp assert_no_jobs do
    assert all_enqueued(worker: RemoteFetcherWorker) == []
    assert all_enqueued(worker: RemoteRepliesFetcherWorker) == []
  end
end

# end of remote_replies_batch_gate_test.exs
