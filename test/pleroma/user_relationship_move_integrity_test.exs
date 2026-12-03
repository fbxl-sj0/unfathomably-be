# Project: Unfathomably account migration
# File: user_relationship_move_integrity_test.exs
# Purpose: Preserve viewer preferences across bounded account moves.
# Responsibilities: PostgreSQL conflict predicates, expiry and self-mute handling.
# This file does not authorize remote Moves or publish production activities.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.UserRelationshipMoveIntegrityTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.UserRelationship
  alias Pleroma.UserRelationshipMove

  setup do
    clear_config([:external_user_sync], false)
    %{origin: insert(:user, local: false), target: insert(:user, local: false)}
  end

  test "copies a local viewer mute with its original deadline", %{origin: origin, target: target} do
    viewer = insert(:user)
    expires_at = deadline(600)
    {:ok, _} = UserRelationship.create_reblog_mute(viewer, origin, expires_at)

    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    assert mute(viewer, target).expires_at == expires_at
    assert mute(viewer, origin).expires_at == expires_at
  end

  test "preserves a permanent destination preference", %{origin: origin, target: target} do
    viewer = insert(:user)
    {:ok, _} = UserRelationship.create_reblog_mute(viewer, origin, deadline(600))
    {:ok, existing} = UserRelationship.create_reblog_mute(viewer, target)

    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    assert mute(viewer, target).id == existing.id
    assert is_nil(mute(viewer, target).expires_at)
  end

  test "preserves a shorter active destination deadline", %{origin: origin, target: target} do
    viewer = insert(:user)
    expires_at = deadline(120)
    {:ok, _} = UserRelationship.create_reblog_mute(viewer, origin, deadline(600))
    {:ok, _} = UserRelationship.create_reblog_mute(viewer, target, expires_at)

    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    assert mute(viewer, target).expires_at == expires_at
  end

  test "revives an expired destination row without replacing its identity", %{
    origin: origin,
    target: target
  } do
    viewer = insert(:user)
    expires_at = deadline(600)
    {:ok, _} = UserRelationship.create_reblog_mute(viewer, origin, expires_at)
    {:ok, existing} = UserRelationship.create_reblog_mute(viewer, target, deadline(-120))

    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    assert mute(viewer, target).id == existing.id
    assert mute(viewer, target).inserted_at == existing.inserted_at
    assert mute(viewer, target).expires_at == expires_at
  end

  test "does not recreate expired origin mutes", %{origin: origin, target: target} do
    viewer = insert(:user)
    {:ok, _} = UserRelationship.create_reblog_mute(viewer, origin, deadline(-120))

    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    refute mute(viewer, target)
  end

  test "does not copy a remote viewer's private preference", %{origin: origin, target: target} do
    viewer = insert(:user, local: false)
    {:ok, _} = UserRelationship.create_reblog_mute(viewer, origin)

    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    refute mute(viewer, target)
  end

  test "skips destination self-mutes without aborting other viewers", %{origin: origin} do
    target = insert(:user)
    viewer = insert(:user)
    {:ok, _} = UserRelationship.create_reblog_mute(target, origin)
    {:ok, _} = UserRelationship.create_reblog_mute(viewer, origin)

    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    assert mute(viewer, target)
    refute mute(target, target)
  end

  test "repeated migration preserves one destination row", %{origin: origin, target: target} do
    viewer = insert(:user)
    {:ok, _} = UserRelationship.create_reblog_mute(viewer, origin)
    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    existing = mute(viewer, target)

    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    assert mute(viewer, target).id == existing.id

    assert Repo.aggregate(from(r in UserRelationship, where: r.target_id == ^target.id), :count) ==
             1
  end

  test "continues past the one hundred row keyset boundary", %{origin: origin, target: target} do
    viewers = insert_list(101, :user)
    Enum.each(viewers, &UserRelationship.create_reblog_mute(&1, origin))

    assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)

    assert Repo.aggregate(from(r in UserRelationship, where: r.target_id == ^target.id), :count) ==
             101
  end

  test "keeps a destination preference written immediately before the insert", %{
    origin: origin,
    target: target
  } do
    viewer = insert(:user)
    {:ok, _} = UserRelationship.create_reblog_mute(viewer, origin, deadline(600))
    competing_deadline = deadline(120)

    # Interleave a real competing SQL insert at the old check/insert boundary.
    # This proves the conflict predicate, not cross-node transport behavior.
    with_mock Repo, [:passthrough],
      insert: fn changeset, options ->
        competing =
          UserRelationship.changeset(%UserRelationship{}, %{
            source_id: viewer.id,
            target_id: target.id,
            relationship_type: :reblog_mute,
            expires_at: competing_deadline
          })

        assert {:ok, _} = :meck.passthrough([competing, []])
        :meck.passthrough([changeset, options])
      end do
      assert :ok = UserRelationshipMove.copy_reblog_mutes(origin, target)
    end

    assert mute(viewer, target).expires_at == competing_deadline
  end

  test "returns insertion failures instead of completing migration", %{
    origin: origin,
    target: target
  } do
    viewer = insert(:user)
    {:ok, relationship} = UserRelationship.create_reblog_mute(viewer, origin)

    failure =
      Ecto.Changeset.change(relationship) |> Ecto.Changeset.add_error(:target_id, "refused")

    with_mock Repo, [:passthrough], insert: fn _changeset, _options -> {:error, failure} end do
      assert {:error, ^failure} = UserRelationshipMove.copy_reblog_mutes(origin, target)
    end

    refute mute(viewer, target)
  end

  defp mute(viewer, target) do
    Repo.get_by(UserRelationship,
      source_id: viewer.id,
      target_id: target.id,
      relationship_type: :reblog_mute
    )
  end

  defp deadline(seconds),
    do: DateTime.utc_now() |> DateTime.add(seconds) |> DateTime.truncate(:second)
end

# end of user_relationship_move_integrity_test.exs
