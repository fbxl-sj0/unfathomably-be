# Project: Unfathomably block synchronization qualification
# File: state_test.exs
# Purpose: Prove ordinary mutations leave transactional anti-resurrection markers.
# Responsibilities: Absent Undo, revision identity, rollback and real pair locks.
# This file does not reconcile a peer snapshot or contact production databases.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.StateTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.BlockSynchronization.State

  import Mock
  import Pleroma.Factory

  setup do
    %{source: insert(:user, local: false), target: insert(:user)}
  end

  test "block and unblock have different durable revisions without extra activities", context do
    before = Repo.aggregate(Pleroma.Activity, :count, :id)
    assert {:ok, _} = User.block(context.source, context.target)
    first = State.marker(context.source, context.target)
    assert is_binary(first)
    assert {:ok, _} = User.unblock(context.source, context.target)
    second = State.marker(context.source, context.target)
    assert is_binary(second)
    refute first == second
    refute UserRelationship.block_exists?(context.source, context.target)
    assert Repo.aggregate(Pleroma.Activity, :count, :id) == before
  end

  test "an absent-row Undo invalidates a pre-fetch absence marker", context do
    expected = State.marker(context.source, context.target)
    assert expected == nil
    assert {:ok, nil} = User.unblock(context.source, context.target)
    refute State.unchanged?(context.source, context.target, expected)
    assert is_binary(State.marker(context.source, context.target))
  end

  test "reasserting an existing block changes its revision even when its row ID is stable",
       context do
    assert {:ok, first} = UserRelationship.create_block(context.source, context.target)
    expected = State.marker(context.source, context.target)
    assert {:ok, second} = UserRelationship.create_block(context.source, context.target)
    assert first.id == second.id
    assert first.inserted_at == second.inserted_at
    refute State.unchanged?(context.source, context.target, expected)
  end

  test "local blocks and remote-to-remote blocks do not create receiver markers", context do
    remote = insert(:user, local: false)
    assert {:ok, _} = UserRelationship.create_block(context.target, context.source)
    assert {:ok, _} = UserRelationship.create_block(context.source, remote)
    assert State.marker(context.target, context.source) == nil
    assert State.marker(context.source, remote) == nil
  end

  test "rollback restores both relationship and previous revision", context do
    assert {:ok, _} = UserRelationship.create_block(context.source, context.target)
    before = State.marker(context.source, context.target)

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert {:ok, _} = User.unblock(context.source, context.target)
               refute State.marker(context.source, context.target) == before
               Repo.rollback(:fixture_rollback)
             end)

    assert State.marker(context.source, context.target) == before
    assert UserRelationship.block_exists?(context.source, context.target)
  end

  test "pair lock excludes a second physical SQL transaction, not the reverse pair", context do
    # This connection uses only the already-guarded private Repo configuration.
    # It never observes uncommitted fixture rows; advisory keys need only IDs.
    options =
      Repo.config()
      |> Keyword.take([:hostname, :port, :username, :password, :database, :socket_dir, :ssl])

    {:ok, connection} = Postgrex.start_link(options)

    try do
      Postgrex.query!(connection, "BEGIN", [])

      assert {:ok, :ok} =
               UserRelationship.block_transaction(context.source, context.target, fn ->
                 sql = "SELECT pg_try_advisory_xact_lock(hashtext($1), hashtext($2))"
                 key = "#{context.source.id}:#{context.target.id}"

                 assert %{rows: [[false]]} =
                          Postgrex.query!(connection, sql, ["pleroma:account-block", key])

                 reverse = "#{context.target.id}:#{context.source.id}"

                 assert %{rows: [[true]]} =
                          Postgrex.query!(connection, sql, ["pleroma:account-block", reverse])

                 :ok
               end)
    after
      GenServer.stop(connection)
    end
  end

  test "string enum inputs cannot bypass the block marker owner", context do
    assert {:ok, _} = UserRelationship.create("block", context.source, context.target)
    before = State.marker(context.source, context.target)
    assert is_binary(before)
    assert {:ok, _} = UserRelationship.delete("block", context.source, context.target)
    refute State.unchanged?(context.source, context.target, before)
  end

  test "actor deletion cascades its revision records", context do
    assert {:ok, _} = UserRelationship.create_block(context.source, context.target)
    assert is_binary(State.marker(context.source, context.target))
    Repo.delete!(context.source)
    assert State.marker(context.source, context.target) == nil
  end

  test "failed revision storage rolls back the block mutation", context do
    with_mock State, [:passthrough],
      record: fn _, _ -> Repo.rollback(:revision_unavailable) end do
      assert {:error, :revision_unavailable} = User.block(context.source, context.target)
    end

    refute UserRelationship.block_exists?(context.source, context.target)
    assert State.marker(context.source, context.target) == nil
  end
end

# end of state_test.exs
