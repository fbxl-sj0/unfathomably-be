# Unfathomably BE
# ----------------
#
# File: test/pleroma/atproto/reply_ancestry_test.exs
#
# Purpose:
#   Exercise automatic repair of followed Bluesky replies missing their parents.
#
# Responsibilities:
#   - cover new and unchanged projections, bounded fetching, and queue cooldowns
#   - preserve statuses when ancestors are blocked, deleted, or temporarily down
#   - prove repairs retain IDs and avoid duplicate notifications or exports
#
# This file intentionally does NOT contact a real AppView or publish to peers.

defmodule Pleroma.ATProto.ReplyAncestryTest do
  use Pleroma.DataCase
  use Oban.Testing, repo: Pleroma.Repo

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.ATProto
  alias Pleroma.ATProto.Bridge
  alias Pleroma.ATProto.Client
  alias Pleroma.ATProto.Identities
  alias Pleroma.ATProto.Identity
  alias Pleroma.ATProto.Record
  alias Pleroma.ATProto.Store
  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.Workers.ATProtoPublishWorker
  alias Pleroma.Workers.ATProtoThreadFetchWorker

  @did "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"
  @parent_did "did:plc:bbbbbbbbbbbbbbbbbbbbbbbb"
  @collection "app.bsky.feed.post"
  @op "repair_atproto_ancestors"

  setup do
    clear_config([ATProto, :enabled], true)
    clear_config([:instance, :federating], true)

    parent = post(@parent_did, "parent")
    child = post(@did, "child", parent["uri"])

    %{
      child: child,
      parent: parent,
      actors: %{
        @did => insert(:user, local: false),
        @parent_did => insert(:user, local: false)
      }
    }
  end

  test "an uncached incoming reference projects its target before hydrating context", ctx do
    uri = ctx.child["uri"]
    successor = post(@did, "successor", uri)

    response = %{
      "thread" => %{
        "parent" => %{"post" => ctx.parent},
        "post" => ctx.child,
        "replies" => [%{"post" => successor}]
      }
    }

    announce = %{
      "type" => "Announce",
      "actor" => "https://remote.example/users/sender",
      "object" => "https://bsky.brid.gy/convert/ap/" <> uri
    }

    with_appview(ctx, [], response, fn ->
      assert {:forwarded, %{"object" => target}} =
               Pleroma.ATProto.BridgyCompat.handle_incoming(announce, &{:forwarded, &1})

      assert Store.get(uri).ap_object_id == target
      assert Store.get(ctx.parent["uri"]).ap_object_id
      assert_receive {:thread_read, ^uri, 0, 6}
      refute Store.get(successor["uri"])
      assert [job] = all_enqueued(worker: ATProtoThreadFetchWorker)
      assert job.args == %{"op" => "hydrate_atproto_reference_context", "uri" => uri}

      assert :ok = ATProtoThreadFetchWorker.perform(job)
      assert_receive {:thread_read, ^uri, 6, 6}
      assert Store.get(successor["uri"]).ap_activity_id
      assert Store.get(uri).ap_object_id == target
    end)
  end

  test "follow refresh queues new and unchanged orphan replies only once", ctx do
    with_appview(ctx, [%{"post" => ctx.child}], nil, fn ->
      identity = %Identity{did: @did}
      assert :ok = Bridge.ingest_author_feed(identity)
      activity_id = Store.get(ctx.child["uri"]).ap_activity_id

      assert :ok = Bridge.ingest_author_feed(identity)
      assert Store.get(ctx.child["uri"]).ap_activity_id == activity_id

      assert [job] = all_enqueued(worker: ATProtoThreadFetchWorker)
      assert job.args == %{"op" => @op, "uri" => ctx.child["uri"]}
      refute_received {:thread_read, _, _, _}

      assert {:ok, _job} =
               job |> Ecto.Changeset.change(state: "completed") |> Repo.update()

      assert :ok = Bridge.ingest_author_feed(identity)

      jobs =
        from(job in Oban.Job,
          where: job.worker == "Pleroma.Workers.ATProtoThreadFetchWorker"
        )

      assert Repo.aggregate(jobs, :count) == 1
    end)
  end

  test "ancestry repair keeps the child ID, links its parent, and ignores descendants", ctx do
    unrelated = post(@parent_did, "unrelated")

    response = %{
      "thread" => %{
        "post" => ctx.child,
        "parent" => %{"post" => ctx.parent},
        "replies" => [%{"post" => unrelated}]
      }
    }

    with_appview(ctx, [], response, fn ->
      assert {:ok, child} = Bridge.ingest_post(ctx.child, "follow")
      assert :ok = perform(ctx.child["uri"])
      assert_received {:thread_read, _, 0, 6}

      assert Store.get(ctx.child["uri"]).ap_activity_id == child.id
      parent = Store.get(ctx.parent["uri"])
      object = child.id |> Activity.get_by_id() |> Object.normalize(fetch: false)
      assert object.data["inReplyTo"] == parent.ap_object_id
      assert Object.get_by_ap_id(parent.ap_object_id).data["repliesCount"] == 1
      assert Store.get(unrelated["uri"]) == nil

      assert :ok = perform(ctx.child["uri"])
      refute_received {:thread_read, _, _, _}
      assert Object.get_by_ap_id(parent.ap_object_id).data["repliesCount"] == 1
      assert Repo.aggregate(Record, :count) == 2
      assert Repo.aggregate(Notification, :count) == 0
      refute_enqueued(worker: ATProtoPublishWorker)
    end)
  end

  test "a cached parent prevents follow refresh from scheduling another repair", ctx do
    with_appview(ctx, [%{"post" => ctx.child}], nil, fn ->
      assert {:ok, _parent} = Bridge.ingest_post(ctx.parent, "interaction")
      assert :ok = Bridge.ingest_author_feed(%Identity{did: @did})
      refute_enqueued(worker: ATProtoThreadFetchWorker)
      refute_received {:thread_read, _, _, _}
    end)
  end

  test "missing or blocked thread results never delete a retained reply", ctx do
    responses = [
      {:error, {:http, 404, nil}},
      %{"thread" => %{"notFound" => true}},
      %{"thread" => %{"blocked" => true}}
    ]

    for response <- responses do
      with_appview(ctx, [], response, fn ->
        assert {:ok, child} = Bridge.ingest_post(ctx.child, "follow")
        assert {:cancel, :not_found} = perform(ctx.child["uri"])
        assert %Activity{} = Activity.get_by_id(child.id)
        assert %Object{} = Object.normalize(child, fetch: false)
        assert Store.get(ctx.child["uri"]).ap_activity_id == child.id
      end)
    end
  end

  test "transient AppView failures remain retryable", ctx do
    with_appview(ctx, [], {:error, :timeout}, fn ->
      assert {:ok, _child} = Bridge.ingest_post(ctx.child, "follow")
      assert {:error, :timeout} = perform(ctx.child["uri"])
    end)
  end

  test "mismatched AppView roots are rejected without importing unrelated posts", ctx do
    response = %{"thread" => %{"post" => ctx.parent}}

    with_appview(ctx, [], response, fn ->
      assert {:ok, child} = Bridge.ingest_post(ctx.child, "follow")
      assert {:error, :unexpected_thread} = perform(ctx.child["uri"])
      assert Activity.get_by_id(child.id)
      assert Store.get(ctx.parent["uri"]) == nil
    end)
  end

  test "disabled federation and unknown records do not cause network reads", ctx do
    with_appview(ctx, [], nil, fn ->
      assert {:cancel, :not_found} = perform(ctx.child["uri"])
      assert {:ok, _child} = Bridge.ingest_post(ctx.child, "follow")

      clear_config([ATProto, :enabled], false)
      assert {:cancel, :federation_disabled} = perform(ctx.child["uri"])
      refute_received {:thread_read, _, _, _}
    end)
  end

  test "ancestor limits are enforced even if the AppView returns a longer chain", ctx do
    chain =
      Enum.reduce(8..1//-1, %{}, fn number, parent ->
        next_uri = uri(@parent_did, "ancestor#{number + 1}")
        %{"post" => post(@parent_did, "ancestor#{number}", next_uri), "parent" => parent}
      end)

    child = post(@did, "bounded", uri(@parent_did, "ancestor1"))
    response = %{"thread" => %{"post" => child, "parent" => chain}}

    with_appview(ctx, [], response, fn ->
      assert {:ok, _child} = Bridge.ingest_post(child, "follow")
      assert :ok = perform(child["uri"])
      assert Repo.aggregate(Record, :count) == 7
      assert Store.get(uri(@parent_did, "ancestor6"))
      assert Store.get(uri(@parent_did, "ancestor7")) == nil
      refute_enqueued(worker: ATProtoThreadFetchWorker)
    end)
  end

  test "an unavailable enrichment response keeps the already projected target", ctx do
    uri = ctx.child["uri"]

    with_appview(ctx, [%{"post" => ctx.child}], %{"thread" => %{"notFound" => true}}, fn ->
      identity = %Identity{did: @did}
      assert :ok = Bridge.ingest_author_feed(identity)
      activity_id = Store.get(uri).ap_activity_id

      assert {:cancel, :not_found} =
               ATProtoThreadFetchWorker.perform(%Oban.Job{
                 args: %{"op" => "hydrate_atproto_reference_context", "uri" => uri}
               })

      assert Activity.get_by_id(activity_id)
      assert Store.get(uri).ap_activity_id == activity_id
    end)
  end

  defp perform(uri) do
    ATProtoThreadFetchWorker.perform(%Oban.Job{args: %{"op" => @op, "uri" => uri}})
  end

  defp with_appview(ctx, feed, response, fun) do
    owner = self()

    with_mocks [
      {Identities, [:passthrough],
       [
         upsert_profile: fn profile -> Map.fetch(ctx.actors, profile["did"]) end,
         mark_synced: fn identity -> {:ok, identity} end
       ]},
      {Client, [],
       [
         get_author_feed: fn _did, nil, 100 -> {:ok, %{"feed" => feed}} end,
         get_post_thread: fn uri ->
           send(owner, {:thread_read, uri, 6, 6})
           if is_tuple(response), do: response, else: {:ok, response}
         end,
         get_quotes: fn _uri, nil, 50 -> {:ok, %{"posts" => []}} end,
         get_likes: fn _uri, _cid, nil, 50 -> {:ok, %{"likes" => []}} end,
         get_reposted_by: fn _uri, nil, 50 -> {:ok, %{"repostedBy" => []}} end,
         get_post_thread: fn uri, depth, height ->
           send(owner, {:thread_read, uri, depth, height})
           if is_tuple(response), do: response, else: {:ok, response}
         end
       ]}
    ] do
      fun.()
    end
  end

  defp post(did, rkey, parent_uri \\ nil) do
    record = %{
      "$type" => @collection,
      "text" => rkey,
      "createdAt" => "2026-09-08T12:00:00Z"
    }

    record =
      if parent_uri do
        reference = %{"uri" => parent_uri, "cid" => "parent-cid"}
        Map.put(record, "reply", %{"parent" => reference, "root" => reference})
      else
        record
      end

    %{
      "uri" => uri(did, rkey),
      "cid" => "cid-#{rkey}",
      "author" => %{"did" => did, "handle" => "reader.example"},
      "record" => record
    }
  end

  defp uri(did, rkey), do: "at://#{did}/#{@collection}/#{rkey}"
end

# end of test/pleroma/atproto/reply_ancestry_test.exs
