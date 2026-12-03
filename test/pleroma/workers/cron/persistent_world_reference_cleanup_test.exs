# Project: Unfathomably backend
# File: persistent_world_reference_cleanup_test.exs
# Purpose: retain cached parents needed by persistent library and queued posts.
# Responsibilities: real janitor entrypoints with positive and negative controls.
# Does not publish content, delete real media, or mutate production accounts.

defmodule Pleroma.Workers.Cron.PersistentWorldReferenceCleanupTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  require Pleroma.Constants

  alias Pleroma.Activity
  alias Pleroma.BookShelfEntry
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.ScheduledActivity
  alias Pleroma.Workers.Cron.GroupDiscussionCleanupWorker
  alias Pleroma.Workers.Cron.RemotePostCleanupWorker
  alias Pleroma.Workers.Cron.WorkflowRetention

  setup do
    clear_config([:external_user_sync, :enabled], false)
    clear_config([:instance, :cleanup_attachments], false)
    clear_config([RemotePostCleanupWorker, :enabled], true)
    clear_config([RemotePostCleanupWorker, :max_age_days], 30)
    clear_config([RemotePostCleanupWorker, :batch_size], 5)
    clear_config([RemotePostCleanupWorker, :candidate_scan_limit], 20)
    clear_config([RemotePostCleanupWorker, :max_scan_pages], 1)
    clear_config([RemotePostCleanupWorker, :orphan_activity_cleanup_enabled], false)
    clear_config([RemotePostCleanupWorker, :tombstone_cleanup_enabled], false)
    clear_config([RemotePostCleanupWorker, :remote_actor_cleanup_enabled], false)
    clear_config([RemotePostCleanupWorker, :remote_cache_continuation_enabled], false)
    clear_config([GroupDiscussionCleanupWorker, :enabled], true)
    clear_config([GroupDiscussionCleanupWorker, :max_age_days], 30)
    clear_config([GroupDiscussionCleanupWorker, :followed_group_max_age_days], 30)
    clear_config([GroupDiscussionCleanupWorker, :batch_size], 5)
    clear_config([GroupDiscussionCleanupWorker, :candidate_scan_limit], 20)
    clear_config([GroupDiscussionCleanupWorker, :max_scan_pages], 1)
    # A prior isolated qualification may have advanced this durable cursor.
    Repo.query!("DELETE FROM janitor_states WHERE name = $1::text", ["remote_post_candidates"])
    {:ok, local_user: insert(:user)}
  end

  for worker <- [RemotePostCleanupWorker, GroupDiscussionCleanupWorker] do
    if worker == GroupDiscussionCleanupWorker do
      @tag :group_pruning_semantics
    end

    test "#{inspect(worker)} prunes an ordinary unreferenced old post" do
      worker = unquote(worker)
      %{object: object} = candidate(worker, "Note")
      assert {:ok, count} = worker.perform(%Oban.Job{args: %{}})
      assert count > 0
      assert_evicted_object(worker, object)
    end

    if worker == GroupDiscussionCleanupWorker do
      @tag :group_pruning_semantics
    end

    test "#{inspect(worker)} preserves a catalogue URI kept in a library", context do
      worker = unquote(worker)
      %{object: object} = candidate(worker, "Article")

      %BookShelfEntry{}
      |> BookShelfEntry.changeset(%{
        user_id: context.local_user.id,
        book_uri: object.data["id"],
        shelf: "to-read",
        presentation: %{}
      })
      |> Repo.insert!()

      assert {:ok, _count} = worker.perform(%Oban.Job{args: %{}})
      assert_live_object(object)
    end

    test "#{inspect(worker)} preserves the parent of a queued reply", context do
      worker = unquote(worker)
      %{object: object, activity: activity} = candidate(worker, "Note")

      schedule(context.local_user, %{
        "status" => "Private future reply",
        "in_reply_to_id" => activity.id
      })

      assert {:ok, _count} = worker.perform(%Oban.Job{args: %{}})
      assert_live_object(object)
      assert Repo.get(Activity, activity.id)
    end

    test "#{inspect(worker)} preserves the parent of a queued quote", context do
      worker = unquote(worker)
      %{object: object, activity: activity} = candidate(worker, "Note")

      schedule(context.local_user, %{
        "status" => "Private future quote",
        "quote_id" => activity.id
      })

      assert {:ok, _count} = worker.perform(%Oban.Job{args: %{}})
      assert_live_object(object)
      assert Repo.get(Activity, activity.id)
    end

    for key <- ["in_reply_to_status_id", "quoted_status_id"] do
      test "#{inspect(worker)} retains the supported #{key} parent alias", context do
        worker = unquote(worker)
        key = unquote(key)
        %{object: object, activity: activity} = candidate(worker, "Note")
        schedule(context.local_user, %{"status" => "Private alias fixture", key => activity.id})
        assert {:ok, _count} = worker.perform(%Oban.Job{args: %{}})
        assert_live_object(object)
        assert Repo.get(Activity, activity.id)
      end
    end

    test "#{inspect(worker)} keeps an object referenced through a duplicate envelope", context do
      worker = unquote(worker)
      %{object: object, activity: activity} = candidate(worker, "Note")
      alias_activity = duplicate_activity(activity)

      schedule(context.local_user, %{
        "status" => "Private duplicate fixture",
        "quote_id" => alias_activity.id
      })

      assert {:ok, _count} = worker.perform(%Oban.Job{args: %{}})
      assert_live_object(object)
      assert Repo.get(Activity, activity.id)
      assert Repo.get(Activity, alias_activity.id)
    end
  end

  test "orphan cleanup retains a queued parent's envelope even after its object is gone",
       context do
    clear_config([RemotePostCleanupWorker, :orphan_activity_cleanup_enabled], true)
    %{object: object, activity: activity} = candidate(RemotePostCleanupWorker, "Note")
    Repo.delete!(object)

    schedule(context.local_user, %{
      "status" => "Private orphan fixture",
      "in_reply_to_id" => activity.id
    })

    assert {:ok, _count} = RemotePostCleanupWorker.perform(%Oban.Job{args: %{}})
    assert Repo.get(Activity, activity.id)
  end

  test "orphan cleanup retains a library's envelope after an earlier object loss", context do
    clear_config([RemotePostCleanupWorker, :orphan_activity_cleanup_enabled], true)
    %{object: object, activity: activity} = candidate(RemotePostCleanupWorker, "Article")
    library_entry(context.local_user, object)
    Repo.delete!(object)
    assert {:ok, _count} = RemotePostCleanupWorker.perform(%Oban.Job{args: %{}})
    assert Repo.get(Activity, activity.id)
  end

  test "legacy integer scheduled parent IDs retain their object", context do
    %{object: object, activity: activity} = candidate(RemotePostCleanupWorker, "Note")
    legacy = duplicate_activity(activity, "42")
    schedule(context.local_user, %{"status" => "Private legacy fixture", "quote_id" => 42})
    assert {:ok, _count} = RemotePostCleanupWorker.perform(%Oban.Job{args: %{}})
    assert_live_object(object)
    assert Repo.get(Activity, legacy.id)
  end

  test "removing a schedule or shelf restores cache eviction eligibility", context do
    %{object: object, activity: activity} = candidate(RemotePostCleanupWorker, "Note")

    scheduled =
      schedule(context.local_user, %{
        "status" => "Private release fixture",
        "quote_id" => activity.id
      })

    assert WorkflowRetention.object_referenced?(object)
    Repo.delete!(scheduled)
    refute WorkflowRetention.object_referenced?(object)
    shelf = library_entry(context.local_user, object)
    assert WorkflowRetention.object_referenced?(object)
    Repo.delete!(shelf)
    refute WorkflowRetention.object_referenced?(object)
  end

  test "malformed scheduled parent values do not pin unrelated content", context do
    %{object: object} = candidate(RemotePostCleanupWorker, "Note")

    schedule(context.local_user, %{
      "quote_id" => %{"unexpected" => "map"},
      "in_reply_to_id" => String.duplicate("A", 1_024)
    })

    assert {:ok, count} = RemotePostCleanupWorker.perform(%Oban.Job{args: %{}})
    assert count > 0
    refute Repo.get(Object, object.id)
  end

  test "manual pruning preserves library and scheduled parents while pruning unrelated content",
       context do
    clear_config([:instance, :remote_post_retention_days], 30)
    %{object: library} = candidate(RemotePostCleanupWorker, "Article")
    library_entry(context.local_user, library)
    %{object: queued, activity: activity} = candidate(RemotePostCleanupWorker, "Note")

    schedule(context.local_user, %{
      "status" => "Private CLI fixture",
      "quoted_status_id" => activity.id
    })

    %{object: unrelated} = candidate(RemotePostCleanupWorker, "Note")
    Mix.Tasks.Pleroma.Database.run(["prune_objects", "--prune-orphaned-activities"])
    assert_live_object(library)
    assert_live_object(queued)
    assert Repo.get(Activity, activity.id)
    refute Repo.get(Object, unrelated.id)
  end

  test "manual orphan pruning preserves scheduled and library envelopes with absent objects",
       context do
    clear_config([:instance, :remote_post_retention_days], 30)
    %{object: library, activity: library_activity} = candidate(RemotePostCleanupWorker, "Article")
    library_entry(context.local_user, library)
    Repo.delete!(library)
    %{object: queued, activity: activity} = candidate(RemotePostCleanupWorker, "Note")

    schedule(context.local_user, %{
      "status" => "Private CLI orphan fixture",
      "quote_id" => activity.id
    })

    Repo.delete!(queued)

    %{object: unrelated, activity: unrelated_activity} =
      candidate(RemotePostCleanupWorker, "Note")

    Repo.delete!(unrelated)
    Mix.Tasks.Pleroma.Database.run(["prune_objects", "--prune-orphaned-activities"])
    assert Repo.get(Activity, activity.id)
    assert Repo.get(Activity, library_activity.id)
    refute Repo.get(Activity, unrelated_activity.id)
  end

  test "native Book records remain outside automatic post pruning" do
    %{object: object} = candidate(RemotePostCleanupWorker, "Book")
    assert {:ok, _count} = RemotePostCleanupWorker.perform(%Oban.Job{args: %{}})
    assert Repo.get(Object, object.id)
  end

  test "an oversized schedule snapshot defers cleanup instead of dropping references", context do
    %{object: object} = candidate(RemotePostCleanupWorker, "Note")
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    attrs = %{
      user_id: context.local_user.id,
      params: %{},
      scheduled_at: NaiveDateTime.add(now, 3_600, :second),
      inserted_at: now,
      updated_at: now
    }

    attrs
    |> List.duplicate(10_001)
    |> Enum.chunk_every(1_000)
    |> Enum.each(&Repo.insert_all(ScheduledActivity, &1))

    assert_raise RuntimeError, ~r/safety bound/, fn ->
      WorkflowRetention.protect_objects(Object)
    end

    assert_live_object(object)
  end

  defp schedule(user, params) do
    Repo.insert!(%ScheduledActivity{
      user_id: user.id,
      params: params,
      scheduled_at:
        NaiveDateTime.utc_now()
        |> NaiveDateTime.add(3_600, :second)
        |> NaiveDateTime.truncate(:second)
    })
  end

  defp assert_evicted_object(GroupDiscussionCleanupWorker, object) do
    assert %Object{data: %{"type" => "Tombstone"}} = Repo.get(Object, object.id)
  end

  defp assert_evicted_object(RemotePostCleanupWorker, object) do
    refute Repo.get(Object, object.id)
  end

  defp duplicate_activity(activity, id \\ nil) do
    data =
      Map.put(
        activity.data,
        "id",
        "https://private-peer.example.test/activities/#{Ecto.UUID.generate()}"
      )

    attrs =
      activity
      |> Map.from_struct()
      |> Map.take([:actor, :recipients, :local, :inserted_at, :updated_at])

    Repo.insert!(struct(Activity, Map.merge(attrs, %{id: id, data: data})))
  end

  defp library_entry(user, object) do
    %BookShelfEntry{}
    |> BookShelfEntry.changeset(%{
      user_id: user.id,
      book_uri: object.data["id"],
      shelf: "to-read",
      presentation: %{}
    })
    |> Repo.insert!()
  end

  defp assert_live_object(original) do
    assert %Object{data: data} = Repo.get(Object, original.id)
    assert data["type"] == original.data["type"]
    assert data["content"] == original.data["content"]
  end

  defp candidate(worker, type) do
    # Both DB timestamps, not just the remote published field, must be old.
    # Ninety days exceeds the explicit thirty-day private cleanup policy.
    old =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.add(-90 * 86_400, :second)
      |> NaiveDateTime.truncate(:second)

    remote =
      insert(:user,
        local: false,
        ap_id: "https://private-peer.example.test/users/#{Ecto.UUID.generate()}"
      )

    group =
      if worker == GroupDiscussionCleanupWorker do
        insert(:user,
          local: false,
          actor_type: "Group",
          ap_id: "https://private-peer.example.test/groups/#{Ecto.UUID.generate()}"
        )
      end

    recipients = [Pleroma.Constants.as_public()] ++ if(group, do: [group.ap_id], else: [])
    object_uri = "https://private-peer.example.test/objects/#{Ecto.UUID.generate()}"
    context_uri = "https://private-peer.example.test/contexts/#{Ecto.UUID.generate()}"

    {:ok, object} =
      Object.create(%{
        "id" => object_uri,
        "type" => type,
        "actor" => remote.ap_id,
        "to" => recipients,
        "cc" => [],
        "context" => context_uri,
        "published" => NaiveDateTime.to_iso8601(old) <> "Z",
        "content" => "Private retention fixture",
        "tag" => []
      })

    object = object |> Ecto.Changeset.change(inserted_at: old, updated_at: old) |> Repo.update!()

    activity =
      Repo.insert!(%Activity{
        local: false,
        actor: remote.ap_id,
        recipients: recipients,
        inserted_at: old,
        updated_at: old,
        data: %{
          "id" => "https://private-peer.example.test/activities/#{Ecto.UUID.generate()}",
          "type" => "Create",
          "actor" => remote.ap_id,
          "object" => object_uri,
          "to" => recipients,
          "cc" => [],
          "context" => context_uri,
          "published" => NaiveDateTime.to_iso8601(old) <> "Z"
        }
      })

    %{object: object, activity: activity}
  end
end

# end of persistent_world_reference_cleanup_test.exs
