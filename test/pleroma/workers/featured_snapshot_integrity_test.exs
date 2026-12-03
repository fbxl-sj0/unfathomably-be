# Project: Unfathomably remote featured snapshots
# File: featured_snapshot_integrity_test.exs
# Purpose: Preserve authoritative pin state across partial refreshes and races.
# Responsibilities: Actual worker/SQL writes, empty clearing and timestamp reuse.
# Does not contact real peers, create production data or alter migrations.

defmodule Pleroma.Workers.FeaturedSnapshotIntegrityTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Object.Fetcher
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Workers.ActorCollectionRefreshWorker

  setup do
    clear_config([:instance, :federating], true)
    id = "https://featured-snapshot.example/users/" <> Ecto.UUID.generate()
    collection = id <> "/featured"
    old_pin = id <> "/objects/old"

    user =
      insert(:user,
        local: false,
        ap_id: id,
        featured_address: collection,
        pinned_objects: %{old_pin => "2026-01-01T00:00:00"}
      )

    on_exit(fn -> Cachex.del(:failed_featured_collection_cache, collection) end)
    job = %Oban.Job{args: %{"ap_id" => id, "kind" => "featured", "collection" => collection}}
    {:ok, user: user, collection: collection, old_pin: old_pin, job: job}
  end

  test "a complete empty snapshot clears cached pins", context do
    with_mock Fetcher, [:passthrough],
      fetch_and_contain_remote_collection_from_id: fn _ ->
        {:ok, %{"type" => "OrderedCollection", "orderedItems" => []}}
      end do
      assert :ok = ActorCollectionRefreshWorker.perform(context.job)
      assert Repo.get!(User, context.user.id).pinned_objects == %{}
    end
  end

  test "a failed later page does not turn a partial snapshot into unpins", context do
    with_mock Fetcher, [:passthrough],
      fetch_and_contain_remote_collection_from_id: fn
        url when url == context.collection ->
          {:ok,
           %{
             "type" => "OrderedCollection",
             "orderedItems" => [context.collection <> "/new"],
             "next" => context.collection <> "?page=2"
           }}

        _ ->
          {:error, :not_found}
      end do
      assert {:error, :collection_incomplete} = ActorCollectionRefreshWorker.perform(context.job)
      assert Repo.get!(User, context.user.id).pinned_objects == context.user.pinned_objects
    end
  end

  test "an item-limited snapshot does not replace existing pins", context do
    # The featured reader's maintained bound is 150 distinct objects.
    ids = Enum.map(1..151, &(context.collection <> "/objects/" <> Integer.to_string(&1)))

    with_mock Fetcher, [:passthrough],
      fetch_and_contain_remote_collection_from_id: fn _ ->
        {:ok, %{"type" => "OrderedCollection", "orderedItems" => ids}}
      end do
      assert {:cancel, :collection_too_large} = ActorCollectionRefreshWorker.perform(context.job)
      assert Repo.get!(User, context.user.id).pinned_objects == context.user.pinned_objects
    end
  end

  test "unchanged membership preserves original pin timestamps", context do
    with_mock Fetcher, [:passthrough],
      fetch_and_contain_remote_collection_from_id: fn _ ->
        {:ok, %{"type" => "OrderedCollection", "orderedItems" => [context.old_pin]}}
      end do
      assert :ok = ActorCollectionRefreshWorker.perform(context.job)
      assert Repo.get!(User, context.user.id).pinned_objects == context.user.pinned_objects
    end
  end

  test "Create envelopes deduplicate by represented post rather than envelope identity",
       context do
    envelopes =
      Enum.map(1..151, fn index ->
        %{
          "id" => context.collection <> "/activities/" <> Integer.to_string(index),
          "type" => "Create",
          "object" => %{"id" => context.old_pin}
        }
      end)

    with_mock Fetcher, [:passthrough],
      fetch_and_contain_remote_collection_from_id: fn _ ->
        {:ok, %{"type" => "OrderedCollection", "orderedItems" => envelopes}}
      end do
      assert :ok = ActorCollectionRefreshWorker.perform(context.job)
      assert Repo.get!(User, context.user.id).pinned_objects == context.user.pinned_objects
    end
  end

  test "idless Create envelopes preserve their represented post references", context do
    with_mock Fetcher, [:passthrough],
      fetch_and_contain_remote_collection_from_id: fn _ ->
        {:ok,
         %{
           "type" => "OrderedCollection",
           "orderedItems" => [%{"type" => "Create", "object" => context.old_pin}]
         }}
      end do
      assert :ok = ActorCollectionRefreshWorker.perform(context.job)
      assert Repo.get!(User, context.user.id).pinned_objects == context.user.pinned_objects
    end
  end

  test "collection authority is checked again at the locked write boundary", context do
    # Seed the actor cache so the injected get occurs after collection fetch,
    # not during the initial cache miss and its already-existing early guard.
    {:ok, _user} = User.set_cache(context.user)
    key = {__MODULE__, :changed_after_read}
    Process.put(key, false)

    with_mocks [
      {Fetcher, [:passthrough],
       fetch_and_contain_remote_collection_from_id: fn _ ->
         {:ok, %{"type" => "OrderedCollection", "orderedItems" => []}}
       end},
      {Repo, [:passthrough],
       get: fn schema, id ->
         current = :meck.passthrough([schema, id])

         if schema == User and id == context.user.id and not Process.get(key) do
           Process.put(key, true)

           current
           |> Ecto.Changeset.change(featured_address: context.collection <> "/replacement")
           |> Repo.update!()
         end

         current
       end}
    ] do
      assert {:cancel, :stale_collection} = ActorCollectionRefreshWorker.perform(context.job)
      assert Repo.get!(User, context.user.id).pinned_objects == context.user.pinned_objects
    end
  end
end

# end of featured_snapshot_integrity_test.exs
