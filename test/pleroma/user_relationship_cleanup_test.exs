# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: user_relationship_cleanup_test.exs
# Purpose: Prove bounded deletion, atomic failures and repeatable worker recovery.
# Responsibilities: Real SQL edges and envelopes, controlled failure boundaries,
# inactive/pending actors, batch termination and local signing authority.
# This file does not perform production social actions or stand in for HA tests.

defmodule Pleroma.UserRelationshipCleanupTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Oban.Engines.Basic
  alias Pleroma.Activity
  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Workers.DeleteWorker

  setup do
    clear_config([:external_user_sync], false)
    clear_config([:instance, :federating], false)
    :ok
  end

  test "new deletion jobs have a bounded retry budget without a slow-queue override" do
    user = insert(:user)
    changeset = DeleteWorker.new(delete_job(user).args)
    assert changeset.valid?
    assert Ecto.Changeset.get_field(changeset, :max_attempts) == 5
  end

  test "enqueue persists the actor identity and default retry budget" do
    clear_config([:workers, :retries, :slow], nil)
    user = insert(:user)
    assert {:ok, job} = DeleteWorker.enqueue("delete_user", delete_job(user).args)
    assert job.max_attempts == 5
    assert job.args["user_id"] == user.id
    assert job.args["actor_id"] == user.ap_id
  end

  test "the configured slow-queue retry policy still overrides the default" do
    clear_config([:workers, :retries, :slow], 7)
    user = insert(:user)
    assert {:ok, job} = DeleteWorker.enqueue("delete_user", delete_job(user).args)
    assert job.max_attempts == 7
  end

  test "SQL scheduling runs ready work before delayed work without sleeping" do
    user = insert(:user)
    {conf, meta} = isolated_queue()

    future =
      DeleteWorker.new(delete_job(user).args, queue: meta.queue, schedule_in: 120)
      |> Repo.insert!()

    ready = DeleteWorker.new(delete_job(user).args, queue: meta.queue) |> Repo.insert!()
    ids = [future.id, ready.id]
    selected = from(job in Oban.Job, where: job.id in ^ids)

    assert future.state == "scheduled"
    assert {:ok, []} = Basic.stage_jobs(conf, selected, limit: 2)
    assert {:ok, {_meta, [fetched]}} = Basic.fetch_jobs(conf, meta, %{})
    assert fetched.id == ready.id
    assert Repo.get!(Oban.Job, future.id).state == "scheduled"

    # Advance the fixture's persisted due time, not the VM's clock or a timer.
    future
    |> Ecto.Changeset.change(scheduled_at: DateTime.add(DateTime.utc_now(), -1))
    |> Repo.update!()

    assert {:ok, [%{id: id, state: "scheduled"}]} = Basic.stage_jobs(conf, selected, limit: 2)
    assert id == future.id
    assert {:ok, {_meta, [fetched]}} = Basic.fetch_jobs(conf, meta, %{})
    assert fetched.id == future.id
  end

  test "a real cleanup failure retains its edge and a persisted retry can finish it" do
    user = insert(:user, is_confirmed: false)
    relationship = edge(insert(:user), user)
    {conf, meta} = isolated_queue()
    job = DeleteWorker.new(delete_job(user).args, queue: meta.queue) |> Repo.insert!()
    assert {:ok, {_meta, [running]}} = Basic.fetch_jobs(conf, meta, %{})
    assert running.id == job.id
    assert running.attempt == 1
    assert running.max_attempts == 5

    with_mock ActivityPub, [:passthrough],
      unfollow: fn _, _ -> {:error, :persisted_retry_fixture} end do
      assert {:error, {:user_relationship_delete, _, :persisted_retry_fixture}} =
               DeleteWorker.perform(running)
    end

    failed = %{
      running
      | unsaved_error: %{
          kind: :error,
          reason: RuntimeError.exception("controlled private cleanup failure"),
          stacktrace: []
        }
    }

    assert :ok = Basic.error_job(conf, failed, 60)
    assert Repo.get(FollowingRelationship, relationship.id)
    assert Repo.get!(Oban.Job, job.id).state == "retryable"
    selected = from(current in Oban.Job, where: current.id == ^job.id)
    assert {:ok, []} = Basic.stage_jobs(conf, selected, limit: 1)

    Repo.get!(Oban.Job, job.id)
    |> Ecto.Changeset.change(scheduled_at: DateTime.add(DateTime.utc_now(), -1))
    |> Repo.update!()

    assert {:ok, [_]} = Basic.stage_jobs(conf, selected, limit: 1)
    assert {:ok, {_meta, [retry]}} = Basic.fetch_jobs(conf, meta, %{})
    assert retry.id == job.id
    assert retry.attempt == 2
    assert {:ok, _} = DeleteWorker.perform(retry)
    refute Repo.get(FollowingRelationship, relationship.id)
    refute Repo.get(User, user.id)
  end

  test "nested enqueue disables inner SQL retries and obeys the outer rollback" do
    user = insert(:user)
    observer = self()

    with_mock Oban, [:passthrough],
      insert: fn changeset, options ->
        assert Repo.in_transaction?()
        assert options[:retry] == false
        result = :meck.passthrough([changeset, options])
        send(observer, {:nested_enqueue, result})
        result
      end do
      assert {:error, :controlled_outer_rollback} =
               Repo.transaction(fn ->
                 assert {:ok, _} = DeleteWorker.enqueue("delete_user", delete_job(user).args)
                 Repo.rollback(:controlled_outer_rollback)
               end)
    end

    assert_received {:nested_enqueue, {:ok, job}}
    refute Repo.get(Oban.Job, job.id)
  end

  test "removes incoming and outgoing accepted compatibility edges" do
    user = insert(:user)
    incoming = edge(insert(:user), user)
    outgoing = edge(user, insert(:user))

    assert {:ok, _} = User.perform(:delete, user)
    refute Repo.get(FollowingRelationship, incoming.id)
    refute Repo.get(FollowingRelationship, outgoing.id)
    assert Repo.get!(User, user.id).follower_count == 0
    assert Repo.get!(User, user.id).following_count == 0
  end

  test "removes an inactive follower omitted from the display query" do
    user = insert(:user)
    follower = insert(:user, is_active: false)
    relationship = edge(follower, user)
    assert User.get_followers(user) == []

    assert {:ok, _} = User.perform(:delete, user)
    refute Repo.get(FollowingRelationship, relationship.id)
  end

  test "removes an inactive followed account omitted from the display query" do
    user = insert(:user)
    following = insert(:user, is_active: false)
    relationship = edge(user, following)
    assert User.get_friends(user) == []

    assert {:ok, _} = User.perform(:delete, user)
    refute Repo.get(FollowingRelationship, relationship.id)
  end

  test "removes incoming pending requests" do
    user = insert(:user)
    relationship = edge(insert(:user), user, :follow_pending)

    assert {:ok, _} = User.perform(:delete, user)
    refute Repo.get(FollowingRelationship, relationship.id)
  end

  test "removes outgoing pending requests through the same cleanup path" do
    user = insert(:user)
    relationship = edge(user, insert(:user), :follow_pending)

    assert {:ok, _} = User.perform(:delete, user)
    refute Repo.get(FollowingRelationship, relationship.id)
  end

  test "a missing Follow envelope remains a successful compatibility cleanup" do
    user = insert(:user)
    follower = insert(:user)
    relationship = edge(follower, user)
    assert ActivityPub.unfollow(follower, user) == nil

    assert {:ok, _} = User.perform(:delete, user)
    refute Repo.get(FollowingRelationship, relationship.id)
    refute Repo.exists?(from(activity in Activity, where: activity.actor == ^follower.ap_id))
  end

  test "does not author Undo activities for remote followers" do
    user = insert(:user, local: false)
    incoming = edge(insert(:user, local: false), user)
    outgoing = edge(user, insert(:user, local: false))

    with_mock ActivityPub, [:passthrough],
      unfollow: fn _follower, _following -> flunk("cannot author a remote actor's Undo") end do
      assert {:ok, _} = User.perform(:delete, user)
    end

    refute Repo.get(FollowingRelationship, incoming.id)
    refute Repo.get(FollowingRelationship, outgoing.id)
  end

  test "a local follower authors its own Undo when a remote account is deleted" do
    user = insert(:user, local: false)
    follower = insert(:user)
    relationship = edge(follower, user)
    follow = follow_envelope(follower, user)

    assert {:ok, _} = User.perform(:delete, user)
    refute Repo.get(FollowingRelationship, relationship.id)
    assert Repo.get!(Activity, follow.id).data["state"] == "cancelled"

    assert %Activity{local: true, actor: actor} =
             Repo.one(
               from(activity in Activity,
                 where:
                   activity.actor == ^follower.ap_id and
                     fragment("?->>'type' = 'Undo'", activity.data)
               )
             )

    assert actor == follower.ap_id
  end

  test "returns a follow cancellation failure to the deleting worker" do
    user = insert(:user, is_confirmed: false)
    relationship = edge(insert(:user), user)

    with_mock ActivityPub, [:passthrough],
      unfollow: fn _follower, _following -> {:error, :private_unfollow_refusal} end do
      assert {:error, {:user_relationship_delete, id, :private_unfollow_refusal}} =
               DeleteWorker.perform(delete_job(user))

      assert id == relationship.id
    end

    assert Repo.get(FollowingRelationship, relationship.id)
    assert %User{is_active: false} = Repo.get(User, user.id)
  end

  test "rolls back an Undo and edge removal when counter cleanup fails" do
    user = insert(:user, local: false)
    follower = insert(:user)
    relationship = edge(follower, user)
    follow = follow_envelope(follower, user)

    with_mock User, [:passthrough],
      update_follower_count: fn _following -> {:error, :private_counter_failure} end do
      assert {:error, {:user_relationship_delete, id, :private_counter_failure}} =
               User.perform(:delete, user)

      assert id == relationship.id
    end

    assert Repo.get(FollowingRelationship, relationship.id)
    assert Repo.get!(Activity, follow.id).data["state"] == "accept"

    refute Repo.exists?(
             from(activity in Activity,
               where:
                 activity.actor == ^follower.ap_id and
                   fragment("?->>'type' = 'Undo'", activity.data)
             )
           )
  end

  test "rejects unexpected cancellation results rather than silently finishing" do
    user = insert(:user)
    relationship = edge(insert(:user), user)

    with_mock ActivityPub, [:passthrough], unfollow: fn _, _ -> :unexpected_cleanup end do
      assert {:error,
              {:user_relationship_delete, id, {:unexpected_unfollow_result, :unexpected_cleanup}}} =
               User.perform(:delete, user)

      assert id == relationship.id
    end

    assert Repo.get(FollowingRelationship, relationship.id)
  end

  test "keeps completed edges committed and stops before later work on failure" do
    user = insert(:user, is_confirmed: false)
    first = edge(insert(:user), user)
    second = edge(insert(:user), user)
    later = edge(insert(:user), user)

    with_mock ActivityPub, [:passthrough],
      unfollow: fn follower, _following ->
        cond do
          follower.id == first.follower_id -> nil
          follower.id == second.follower_id -> {:error, :private_batch_refusal}
          true -> flunk("later work must not run after a failed edge")
        end
      end do
      assert {:error, {:user_relationship_delete, id, :private_batch_refusal}} =
               DeleteWorker.perform(delete_job(user))

      assert id == second.id
    end

    refute Repo.get(FollowingRelationship, first.id)
    assert Repo.get(FollowingRelationship, second.id)
    assert Repo.get(FollowingRelationship, later.id)
    assert Repo.get(User, user.id)
  end

  test "a worker retry finishes retained edges without repeating completed work" do
    user = insert(:user, is_confirmed: false)
    first = edge(insert(:user), user)
    second = edge(insert(:user), user)

    with_mock ActivityPub, [:passthrough],
      unfollow: fn follower, _following ->
        if follower.id == second.follower_id, do: {:error, :retry_fixture}, else: nil
      end do
      assert {:error, {:user_relationship_delete, _, :retry_fixture}} =
               DeleteWorker.perform(delete_job(user))
    end

    with_mock ActivityPub, [:passthrough],
      unfollow: fn follower, _following ->
        refute follower.id == first.follower_id
        nil
      end do
      assert {:ok, _} = DeleteWorker.perform(delete_job(user))
    end

    refute Repo.get(User, user.id)
    refute Repo.get(FollowingRelationship, second.id)
    assert {:cancel, :user_not_found} = DeleteWorker.perform(delete_job(user))
  end

  test "keyset batches stay bounded while all earlier edges are removed" do
    user = insert(:user)
    relationships = for _ <- 1..51, do: edge(insert(:user, local: false), user)
    handler = {__MODULE__, self(), make_ref()}

    assert :ok =
             :telemetry.attach(
               handler,
               [:pleroma, :repo, :query],
               &__MODULE__.observe_relationship_batch/4,
               self()
             )

    try do
      assert {:ok, _} = User.perform(:delete, user)
    after
      :telemetry.detach(handler)
    end

    assert_received {:relationship_batch, 50}
    assert_received {:relationship_batch, 1}
    assert_received {:relationship_batch, 0}
    refute_received {:relationship_batch, _}
    refute Enum.any?(relationships, &Repo.get(FollowingRelationship, &1.id))
  end

  test "an edge removed after the batch snapshot is not recreated or re-federated" do
    user = insert(:user)
    relationship = edge(insert(:user), user)

    with_mocks [
      {Repo, [:passthrough],
       [
         chunk_stream: fn query, batch_size ->
           :meck.passthrough([query, batch_size])
           |> Stream.map(fn record ->
             if record.id == relationship.id, do: Repo.delete!(relationship)
             record
           end)
         end
       ]},
      {ActivityPub, [:passthrough],
       [unfollow: fn _, _ -> flunk("already removed edge must not federate again") end]}
    ] do
      assert {:ok, _} = User.perform(:delete, user)
    end

    refute Repo.get(FollowingRelationship, relationship.id)
  end

  # SQL telemetry observes actual query results, including the final empty
  # keyset page. A mock of Repo.all cannot observe chunk_stream's local calls.
  def observe_relationship_batch(_event, _measurements, metadata, observer) do
    if metadata[:source] == "following_relationships" and
         String.starts_with?(metadata.query, "SELECT") and
         String.contains?(metadata.query, "ORDER BY") and
         String.contains?(metadata.query, "LIMIT") do
      case metadata.result do
        {:ok, %{num_rows: count}} -> send(observer, {:relationship_batch, count})
        other -> send(observer, {:unexpected_batch_result, other})
      end
    end
  end

  defp isolated_queue do
    # A private string queue isolates the real engine from unrelated fixtures.
    # No atom, production queue, listener or new database is created.
    {%Oban.Config{repo: Repo},
     %{
       paused: false,
       limit: 1,
       queue: "qualification_delete_#{Ecto.UUID.generate()}",
       node: "private",
       uuid: Ecto.UUID.generate()
     }}
  end

  defp edge(follower, following, state \\ :follow_accept) do
    FollowingRelationship
    |> struct(follower_id: follower.id, following_id: following.id, state: state)
    |> Repo.insert!()
  end

  defp follow_envelope(follower, following) do
    Repo.insert!(%Activity{
      actor: follower.ap_id,
      local: follower.local,
      recipients: [following.ap_id],
      data: %{
        "id" => "#{follower.ap_id}/follow-cleanup/#{Ecto.UUID.generate()}",
        "type" => "Follow",
        "actor" => follower.ap_id,
        "object" => following.ap_id,
        "to" => [following.ap_id],
        "state" => "accept"
      }
    })
  end

  defp delete_job(user) do
    %Oban.Job{args: %{"op" => "delete_user", "user_id" => user.id, "actor_id" => user.ap_id}}
  end
end

# end of user_relationship_cleanup_test.exs
