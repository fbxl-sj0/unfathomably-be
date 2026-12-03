# Project: Unfathomably native editing
# File: native_edit_revision_contract_test.exs
# Purpose: Prevent stale drafts and changed owners from publishing an edit.
# Responsibilities: Real update persistence and deterministic write interleavings.
# This file does not contact production or claim multi-connection lock proof.

defmodule Pleroma.Web.ActivityPub.NativeEditRevisionContractTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.NativeObject
  alias Pleroma.Web.ActivityPub.NativeObjectRevision, as: Revision
  alias Pleroma.Web.CommonAPI.ActivityDraft

  @params %{
    "template" => "longform",
    "title" => "Original article",
    "content" => "Original article body",
    "fields" => %{},
    "visibility" => "public"
  }

  setup do
    author = insert(:user)
    {:ok, activity} = NativeObject.create(author, @params)
    object = Object.normalize(activity, fetch: false)
    %{author: author, activity: activity, object: object}
  end

  defp edit(context, extra) do
    NativeObject.update(context.author, context.activity.id, Map.merge(@params, extra))
  end

  test "a saved newer draft cannot be overwritten by an older editor", context do
    revision = Revision.current(context.object.data)

    assert {:ok, _updated} =
             edit(context, %{"title" => "Newer article", "expected_updated_at" => revision})

    current = Repo.get!(Object, context.object.id)
    refute Revision.current(current.data) == revision

    assert {:error, {:stale_native_edit, _current}} =
             edit(context, %{"title" => "Stale article", "expected_updated_at" => revision})

    assert Repo.get!(Object, context.object.id).data == current.data
  end

  test "false is malformed input, not a request for legacy fallback", context do
    assert {:error, "Invalid native edit revision"} =
             edit(context, %{"expected_updated_at" => false})

    assert Repo.get!(Object, context.object.id).data == context.object.data
  end

  test "legacy requests still reject a write interleaved with draft preparation", context do
    object_id = context.object.id

    with_mock ActivityDraft, [:passthrough],
      create: fn user, params ->
        result = :meck.passthrough([user, params])
        current = Repo.get!(Object, object_id)
        data = Map.put(current.data, "updated", Revision.next_timestamp(current.data))
        Repo.update!(Ecto.Changeset.change(current, data: data))
        result
      end do
      assert {:error, {:stale_native_edit, _current}} = edit(context, %{})
    end
  end

  test "ownership is checked again after draft preparation", context do
    other = insert(:user)
    object_id = context.object.id

    with_mock ActivityDraft, [:passthrough],
      create: fn user, params ->
        result = :meck.passthrough([user, params])
        current = Repo.get!(Object, object_id)
        data = Map.put(current.data, "actor", other.ap_id)
        Repo.update!(Ecto.Changeset.change(current, data: data))
        result
      end do
      assert {:error, :forbidden} = edit(context, %{})
    end
  end
end

# end of native_edit_revision_contract_test.exs
