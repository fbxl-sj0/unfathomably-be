# Unfathomably search maintenance
# File: index_cleanup_state_test.exs
# Purpose: Prove bounded, restart-safe checkpoint storage and database guards.
# Does not use external search services or production data.

defmodule Pleroma.Search.IndexCleanupStateTest do
  use Pleroma.DataCase

  alias Pleroma.Repo
  alias Pleroma.Search.IndexCleanupState

  test "reuses the one objects checkpoint instead of growing per-run rows" do
    assert {:ok, first} = IndexCleanupState.load()
    assert {:ok, second} = IndexCleanupState.load()
    assert first.name == second.name
    assert Repo.aggregate(IndexCleanupState, :count) == 1
  end

  test "keeps cleanup and repair checkpoints separate" do
    assert {:ok, cleanup} = IndexCleanupState.load()
    assert {:ok, repair} = IndexCleanupState.load("objects_repair")

    assert cleanup.name == "objects"
    assert repair.name == "objects_repair"
    assert Repo.aggregate(IndexCleanupState, :count) == 2
  end

  test "rejects unknown checkpoint names" do
    assert {:error, :invalid_search_checkpoint_name} = IndexCleanupState.load("other")
  end

  test "preserves pending work across independent checkpoint loads" do
    {:ok, state} = IndexCleanupState.load()

    assert {:ok, _state} =
             IndexCleanupState.update(state, %{
               offset: 200,
               pending_task_id: 0,
               pending_document_ids: ["12", "orphan-key"]
             })

    assert {:ok, reloaded} = IndexCleanupState.load()
    assert reloaded.offset == 200
    assert reloaded.pending_task_id == 0
    assert reloaded.pending_document_ids == ["12", "orphan-key"]
  end

  for attributes <- [
        %{offset: -1},
        %{offset: 9_223_372_036_854_775_808},
        %{pending_task_id: 1, pending_document_ids: []},
        %{pending_document_ids: ["12"]},
        %{pending_task_id: 1, pending_document_ids: ["12", "12"]},
        %{pending_task_id: 1, pending_document_ids: ["unsafe/path"]},
        %{pending_task_id: 1, pending_document_ids: [nil]},
        %{pending_task_id: 1, pending_document_ids: Enum.map(1..501, &to_string/1)}
      ] do
    test "rejects invalid checkpoint #{attributes |> inspect() |> String.slice(0, 80)}" do
      {:ok, state} = IndexCleanupState.load()

      assert {:error, %Ecto.Changeset{}} =
               IndexCleanupState.update(state, unquote(Macro.escape(attributes)))
    end
  end

  test "rejects malformed restored document keys before reusing the checkpoint" do
    {:ok, state} = IndexCleanupState.load()

    Repo.update_all(IndexCleanupState,
      set: [pending_task_id: 7, pending_document_ids: ["unsafe/path"]]
    )

    assert {:error, %Ecto.Changeset{}} = IndexCleanupState.load()
    assert Repo.get!(IndexCleanupState, state.name).offset == 0
  end

  test "database enforces the allowed checkpoint names" do
    assert {:ok, _repair} = IndexCleanupState.load("objects_repair")

    assert {:error, %Postgrex.Error{postgres: %{code: :check_violation}}} =
             Repo.query(
               "INSERT INTO search_index_cleanup_states " <>
                 "(name, inserted_at, updated_at) VALUES ($1, now(), now())",
               ["not-the-objects-index"]
             )
  end
end

# end of index_cleanup_state_test.exs
