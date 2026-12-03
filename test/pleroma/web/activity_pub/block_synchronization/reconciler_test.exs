# Project: Unfathomably block synchronization qualification
# File: reconciler_test.exs
# Purpose: Prove snapshot repair cannot overwrite ordinary concurrent block changes.
# Responsibilities: Complete resolution, pair-lock CAS, recent grace and native effects.
# This file does not fetch peers, enqueue production work or advertise wire support.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.ReconcilerTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Reconciler
  alias Pleroma.Web.ActivityPub.BlockSynchronization.State
  alias Pleroma.Web.Endpoint

  import Ecto.Query
  import Mock
  import Pleroma.Factory

  @peer "https://repair-block.example"

  setup do
    clear_config(Policy,
      enabled: true,
      receive: true,
      disclose: false,
      managed_origin: Endpoint.url(),
      peer_allowlist: [@peer]
    )

    clear_config([:instance, :federating], true)
    clear_config([:mrf_simple, :reject], [])
    clear_config([:mrf_simple, :accept], [])
    clear_config([:instance, :quarantined_instances], [])
    clear_config([:activitypub, :unfollow_blocked], true)
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    %{source: remote(), target: insert(:user)}
  end

  defp remote(origin \\ @peer),
    do:
      insert(:user,
        local: false,
        ap_id: origin <> "/users/source#{System.unique_integer([:positive])}"
      )

  defp age(source, target) do
    past = NaiveDateTime.add(NaiveDateTime.utc_now(), -1_200, :second)

    from(row in UserRelationship,
      where: row.source_id == ^source.id and row.target_id == ^target.id
    )
    |> Repo.update_all(set: [inserted_at: past])

    age_marker(source, target)
  end

  defp age_marker(source, target) do
    past = NaiveDateTime.add(NaiveDateTime.utc_now(), -1_200, :second)

    from(row in State, where: row.source_id == ^source.id and row.target_id == ^target.id)
    |> Repo.update_all(set: [changed_at: past])
  end

  defp blocked(source, target) do
    assert {:ok, _} = UserRelationship.create_block(source, target)
    age(source, target)
  end

  defp capture do
    assert {:ok, captured} = Reconciler.capture(@peer)
    captured
  end

  defp snapshot(pairs, options \\ []) do
    wire =
      Enum.map(pairs, fn {source, target} ->
        %{"type" => "Block", "actor" => source, "object" => target}
      end)

    assert {:ok, digest} = Protocol.digest(pairs)

    assert {:ok, snapshot} =
             Protocol.snapshot(
               wire,
               @peer,
               Endpoint.url(),
               Keyword.merge([complete: true, digest: digest], options)
             )

    snapshot
  end

  test "capture requires the explicit receiving opt-in" do
    clear_config([Policy, :receive], false)
    assert Reconciler.capture(@peer) == {:error, :receiving_disabled}
  end

  test "a complete empty set removes an old unchanged block", context do
    blocked(context.source, context.target)
    assert {:ok, %{removed: 1, added: 0}} = Reconciler.reconcile(capture(), snapshot([]))
    refute UserRelationship.block_exists?(context.source, context.target)
  end

  test "an addition uses native block follow cleanup without user notifications", context do
    {:ok, _, _} = FollowingRelationship.update(context.target, context.source, :follow_accept)
    before = Repo.aggregate(Pleroma.Notification, :count, :id)

    assert {:ok, %{added: 1}} =
             Reconciler.reconcile(
               capture(),
               snapshot([{context.source.ap_id, context.target.ap_id}])
             )

    assert UserRelationship.block_exists?(context.source, context.target)
    refute User.following?(context.target, context.source)
    assert Repo.aggregate(Pleroma.Notification, :count, :id) == before
  end

  test "partial snapshots add known pairs but never remove old pairs", context do
    blocked(context.source, context.target)
    target = insert(:user)
    snap = snapshot([{context.source.ap_id, target.ap_id}], complete: false)

    assert {:ok, %{added: 1, removed: 0, removals_allowed: false}} =
             Reconciler.reconcile(capture(), snap)

    assert UserRelationship.block_exists?(context.source, context.target)
    assert UserRelationship.block_exists?(context.source, target)
  end

  test "a missing collection digest cannot authorize a removal", context do
    blocked(context.source, context.target)

    assert {:ok, %{removed: 0, removals_allowed: false}} =
             Reconciler.reconcile(capture(), snapshot([], digest: nil))

    assert UserRelationship.block_exists?(context.source, context.target)
  end

  test "an unresolved source disables every removal while known additions survive", context do
    blocked(context.source, context.target)
    target = insert(:user)
    snap = snapshot([{context.source.ap_id, target.ap_id}, {@peer <> "/unknown", target.ap_id}])

    assert {:ok, %{added: 1, removed: 0, unresolved: 1, removals_allowed: false}} =
             Reconciler.reconcile(capture(), snap)

    assert UserRelationship.block_exists?(context.source, context.target)
  end

  test "an unresolved local object also disables every removal", context do
    blocked(context.source, context.target)
    snap = snapshot([{context.source.ap_id, Endpoint.url() <> "/users/absent"}])

    assert {:ok, %{removed: 0, unresolved: 1, removals_allowed: false}} =
             Reconciler.reconcile(capture(), snap)

    assert UserRelationship.block_exists?(context.source, context.target)
  end

  test "an absent-row Undo during the fetch cannot be resurrected", context do
    captured = capture()
    assert {:ok, nil} = User.unblock(context.source, context.target)
    age(context.source, context.target)

    assert {:ok, %{added: 0, deferred: 1}} =
             Reconciler.reconcile(
               captured,
               snapshot([{context.source.ap_id, context.target.ap_id}])
             )

    refute UserRelationship.block_exists?(context.source, context.target)
  end

  test "a reasserted stable row is protected by revision, independently of age", context do
    blocked(context.source, context.target)
    captured = capture()
    previous = hd(captured.blocks).relationship
    assert {:ok, _} = UserRelationship.create_block(context.source, context.target)
    age_marker(context.source, context.target)
    assert Repo.get!(UserRelationship, previous.id).inserted_at == previous.inserted_at
    assert {:ok, %{removed: 0, deferred: 1}} = Reconciler.reconcile(captured, snapshot([]))
    assert UserRelationship.block_exists?(context.source, context.target)
  end

  test "delete and re-create during a fetch cannot remove the replacement", context do
    blocked(context.source, context.target)
    captured = capture()
    assert {:ok, _} = User.unblock(context.source, context.target)
    assert {:ok, _} = UserRelationship.create_block(context.source, context.target)
    age(context.source, context.target)
    assert {:ok, %{removed: 0, deferred: 1}} = Reconciler.reconcile(captured, snapshot([]))
    assert UserRelationship.block_exists?(context.source, context.target)
  end

  test "a recent legacy row is protected even without a journal marker", context do
    assert {:ok, _} = UserRelationship.create_block(context.source, context.target)
    Repo.delete_all(State)
    assert {:ok, %{removed: 0, deferred: 1}} = Reconciler.reconcile(capture(), snapshot([]))
    assert UserRelationship.block_exists?(context.source, context.target)
  end

  test "recent Undo before capture receives the stale-snapshot grace window", context do
    assert {:ok, nil} = User.unblock(context.source, context.target)

    assert {:ok, %{added: 0, deferred: 1}} =
             Reconciler.reconcile(
               capture(),
               snapshot([{context.source.ap_id, context.target.ap_id}])
             )

    refute UserRelationship.block_exists?(context.source, context.target)
  end

  test "actor deactivation after capture preserves the existing relationship", context do
    blocked(context.source, context.target)
    captured = capture()
    context.source |> Ecto.Changeset.change(is_active: false) |> Repo.update!()
    assert {:ok, %{removed: 0, deferred: 1}} = Reconciler.reconcile(captured, snapshot([]))
    assert UserRelationship.block_exists?(context.source, context.target)
  end

  test "revocation after capture prevents every mutation", context do
    blocked(context.source, context.target)
    captured = capture()
    clear_config([Policy, :receive], false)
    assert {:error, :invalid_or_disabled_snapshot} = Reconciler.reconcile(captured, snapshot([]))
    assert UserRelationship.block_exists?(context.source, context.target)
  end

  test "capture excludes foreign schemes, ports, sources and remote objects", context do
    blocked(context.source, context.target)

    for source <- [
          remote("https://other.example"),
          remote(@peer <> ":8443"),
          remote("http://repair-block.example"),
          insert(:user)
        ] do
      blocked(source, context.target)
    end

    blocked(context.source, remote())
    captured = capture()
    assert length(captured.blocks) == 1
    assert map_size(captured.markers) == 1
    assert hd(captured.blocks).source_ap_id == context.source.ap_id
  end

  test "equivalent source ports remain inside the complete capture", context do
    source = remote(@peer <> ":00443")
    blocked(source, context.target)
    captured = capture()
    assert length(captured.blocks) == 1
    assert {:ok, %{removed: 1}} = Reconciler.reconcile(captured, snapshot([]))
    refute UserRelationship.block_exists?(source, context.target)
  end

  test "a desired active block can replace an expired stored row", context do
    blocked(context.source, context.target)
    expired = DateTime.add(DateTime.utc_now(), -60) |> DateTime.truncate(:second)

    from(row in UserRelationship, where: row.source_id == ^context.source.id)
    |> Repo.update_all(set: [expires_at: expired])

    assert {:ok, %{added: 1}} =
             Reconciler.reconcile(
               capture(),
               snapshot([{context.source.ap_id, context.target.ap_id}])
             )

    assert UserRelationship.block_exists?(context.source, context.target)
  end

  test "pruning and recreating a marker cannot pass the captured revision", context do
    blocked(context.source, context.target)
    captured = capture()
    old = NaiveDateTime.add(NaiveDateTime.utc_now(), -31 * 24 * 60 * 60, :second)
    Repo.update_all(State, set: [changed_at: old])
    assert {:ok, 1} = State.prune(NaiveDateTime.utc_now(), 1)
    assert {:ok, _} = UserRelationship.create_block(context.source, context.target)
    age_marker(context.source, context.target)
    previous = hd(captured.blocks).relationship
    assert Repo.get!(UserRelationship, previous.id).inserted_at == previous.inserted_at
    assert {:ok, %{removed: 0, deferred: 1}} = Reconciler.reconcile(captured, snapshot([]))
  end

  test "native mutation failure is returned and does not create a block", context do
    captured = capture()
    snap = snapshot([{context.source.ap_id, context.target.ap_id}])

    with_mock User, [:passthrough], block: fn _, _ -> {:error, :fixture_storage_failure} end do
      assert {:error, :fixture_storage_failure} = Reconciler.reconcile(captured, snap)
    end

    refute UserRelationship.block_exists?(context.source, context.target)
  end

  test "over-budget capture is an error rather than a truncated complete set", context do
    blocked(context.source, context.target)
    blocked(remote(), context.target)
    clear_config([Policy, :max_items], 1)
    assert Reconciler.capture(@peer) == {:error, :capture_limit}
  end

  # These fixtures do not authenticate. Avoid hashing hundreds of unused
  # passwords merely to exercise a finite mutation and scheduling boundary.
  defp cursor_target(label) do
    ap_id = Endpoint.url() <> "/users/cursor-" <> label

    Repo.insert!(%User{
      local: true,
      is_active: true,
      ap_id: ap_id,
      nickname: "cursor_#{System.unique_integer([:positive])}",
      follower_address: ap_id <> "/followers",
      following_address: ap_id <> "/following"
    })
  end

  test "a pass respects its hundred-mutation budget", context do
    for index <- 1..101 do
      target = cursor_target("budget-#{index}")
      blocked(context.source, target)
    end

    assert {:ok, %{removed: 100, deferred: 1, next_cursor: [_source, _target]}} =
             Reconciler.reconcile(capture(), snapshot([]))

    assert Repo.aggregate(UserRelationship, :count, :id) == 1
  end

  test "a persisted cursor reaches old work behind a recent changing prefix", context do
    targets =
      for index <- 1..100 do
        target = cursor_target("a-#{String.pad_leading(to_string(index), 3, "0")}")
        assert {:ok, nil} = User.unblock(context.source, target)
        target
      end

    old = cursor_target("z-old")
    blocked(context.source, old)
    desired = snapshot(Enum.map(targets, &{context.source.ap_id, &1.ap_id}))

    assert {:ok, %{removed: 0, deferred: 101, next_cursor: cursor}} =
             Reconciler.reconcile(capture(), desired)

    assert UserRelationship.block_exists?(context.source, old)
    assert {:ok, %{removed: 1}} = Reconciler.reconcile(capture(), desired, cursor: cursor)
    refute UserRelationship.block_exists?(context.source, old)
  end
end

# end of reconciler_test.exs
