# Project: Unfathomably ActivityPub side-effect boundaries
# File: side_effects_boundary_test.exs
# Purpose: Protect quote counters and specialized collection dispatch.
# Responsibilities: Real deletion/counter checks and ordered collection ownership.
# Does not publish production posts or test remote HTTP transport.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.SideEffectsBoundaryTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory, only: [insert: 2]

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.AggregateFeedMembership
  alias Pleroma.Web.ActivityPub.AppendableCollection
  alias Pleroma.Web.ActivityPub.ReadingCollectionMembership
  alias Pleroma.Web.ActivityPub.SideEffects

  require Pleroma.Constants

  for state <- [nil, "accepted", "pending", "rejected", "revoked"] do
    test "deleting a #{inspect(state)} quote updates only its visible target counter" do
      author = insert(:user, local: true)
      quoter = insert(:user, local: true, note_count: 1)
      state = unquote(state)
      count = if state in [nil, "accepted"], do: 1, else: 0

      target =
        insert(:note,
          data: %{
            "id" => author.ap_id <> "/posts/counter-target",
            "type" => "Note",
            "actor" => author.ap_id,
            "content" => "Target",
            "to" => [public()],
            "cc" => [],
            "quotesCount" => count
          }
        )

      quote =
        insert(:note,
          data: %{
            "id" => quoter.ap_id <> "/posts/counter-quote",
            "type" => "Note",
            "actor" => quoter.ap_id,
            "content" => "Quote",
            "to" => [public()],
            "cc" => [],
            "quoteUrl" => target.data["id"],
            "quoteState" => state
          }
        )

      Repo.insert!(%Activity{
        actor: quoter.ap_id,
        local: true,
        recipients: [public()],
        data: %{
          "id" => quote.data["id"] <> "/create",
          "type" => "Create",
          "actor" => quoter.ap_id,
          "object" => quote.data["id"],
          "to" => [public()],
          "cc" => []
        }
      })

      deletion = %Activity{
        actor: quoter.ap_id,
        local: true,
        data: %{
          "id" => quote.data["id"] <> "/delete",
          "type" => "Delete",
          "actor" => quoter.ap_id,
          "object" => quote.data["id"],
          "to" => [public()],
          "cc" => []
        }
      }

      with_mock ActivityPub, [:passthrough],
        stream_out: fn _ -> :ok end,
        stream_out_participations: fn _, _ -> :ok end do
        assert {:ok, _activity, []} = SideEffects.handle(deletion, [])
      end

      assert Repo.get!(Object, target.id).data["quotesCount"] == 0
      assert Repo.get!(Object, quote.id).data["type"] == "Tombstone"
    end
  end

  for operation <- ["Add", "Remove"], selected <- 0..2 do
    test "#{operation} uses specialized collection owner #{selected} without falling through" do
      activity = collection_activity(unquote(operation))
      selected = unquote(selected)

      with_mocks(collection_mocks(selected, {:ok, nil})) do
        assert {:ok, ^activity, []} = SideEffects.handle(activity, [])
      end
    end
  end

  for operation <- ["Add", "Remove"] do
    test "#{operation} preserves the selected collection owner's error" do
      activity = collection_activity(unquote(operation))

      with_mocks(collection_mocks(0, {:error, :collection_write_failed})) do
        assert {:error, :collection_write_failed} = SideEffects.handle(activity, [])
      end
    end
  end

  test "unsupported collections remain ignored without performing writes" do
    for operation <- ["Add", "Remove"] do
      activity = collection_activity(operation)

      with_mocks(collection_mocks(nil, {:error, :unexpected_write})) do
        assert {:ok, ^activity, []} = SideEffects.handle(activity, [])
      end
    end
  end

  defp collection_activity(operation) do
    actor = insert(:user, local: false)

    %Activity{
      actor: actor.ap_id,
      local: false,
      data: %{
        "id" => actor.ap_id <> "/changes/" <> Ecto.UUID.generate(),
        "type" => operation,
        "actor" => actor.ap_id,
        "target" => "https://unsupported.example/collection",
        "object" => "https://items.example/one"
      }
    }
  end

  defp collection_mocks(selected, result) do
    [AggregateFeedMembership, AppendableCollection, ReadingCollectionMembership]
    |> Enum.with_index()
    |> Enum.map(fn {module, index} ->
      collection_mock(module, index, selected, result)
    end)
  end

  defp collection_mock(module, index, selected, result) do
    {module, [],
     [
       authorized?: fn _, _, _ -> collection_authorized?(index, selected) end,
       apply_change: fn _, _, _, _ -> collection_result(index, selected, result) end
     ]}
  end

  defp collection_authorized?(index, selected) do
    if is_integer(selected) and index > selected do
      flunk("queried a lower-priority owner after a collection was claimed")
    end

    index == selected
  end

  defp collection_result(index, selected, result) do
    assert index == selected
    result
  end

  defp public, do: Pleroma.Constants.as_public()
end

# end of side_effects_boundary_test.exs
