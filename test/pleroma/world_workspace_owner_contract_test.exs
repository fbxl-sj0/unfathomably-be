# Project: Unfathomably personal Worlds workspace
# File: world_workspace_owner_contract_test.exs
# Purpose: Keep per-user saved state and public participation owner-scoped.
# Responsibilities: Exercise request ownership, deletion and private counts.
# This file does not publish activities or modify remote object lifecycles.

defmodule Pleroma.WorldWorkspaceOwnerContractTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.WorldObjectState

  setup do
    %{
      owner: insert(:user),
      stranger: insert(:user),
      uri: "https://models.example/items/" <> Ecto.UUID.generate()
    }
  end

  defp attrs(uri, extra \\ %{}) do
    Map.merge(%{"object_uri" => uri, "family" => "models", "state" => "saved"}, extra)
  end

  test "request user IDs cannot assign a saved entry to somebody else", context do
    assert {:ok, entry} =
             WorldObjectState.put(
               context.owner,
               attrs(context.uri, %{"user_id" => context.stranger.id})
             )

    assert entry.user_id == context.owner.id
    assert WorldObjectState.get(context.stranger, context.uri) == nil
  end

  test "two users keep independent state for the same object", context do
    assert {:ok, owner_entry} =
             WorldObjectState.put(context.owner, attrs(context.uri, %{"note" => "Owner note"}))

    assert {:ok, stranger_entry} =
             WorldObjectState.put(context.stranger, attrs(context.uri, %{"note" => "Other note"}))

    refute owner_entry.id == stranger_entry.id
    assert WorldObjectState.get(context.owner, context.uri).note == "Owner note"
    assert WorldObjectState.get(context.stranger, context.uri).note == "Other note"
  end

  test "removing a stranger saved object cannot remove its owner entry", context do
    assert {:ok, entry} = WorldObjectState.put(context.owner, attrs(context.uri))
    assert {:ok, nil} = WorldObjectState.remove(context.stranger, context.uri)
    assert WorldObjectState.get(context.owner, context.uri).id == entry.id
  end

  test "public profile listings exclude private entries and other owners", context do
    assert {:ok, private} = WorldObjectState.put(context.owner, attrs(context.uri))
    public_uri = context.uri <> "-public"

    assert {:ok, public} =
             WorldObjectState.put(context.owner, attrs(public_uri, %{"public" => true}))

    assert {:ok, _} =
             WorldObjectState.put(
               context.stranger,
               attrs(context.uri <> "-other", %{"public" => true})
             )

    refute private.public
    assert Enum.map(WorldObjectState.list_public(context.owner), & &1.id) == [public.id]
  end

  test "private saved entries do not advertise public Worlds participation counts", context do
    assert {:ok, _} = WorldObjectState.put(context.owner, attrs(context.uri))
    assert WorldObjectState.public_counts(context.owner) == %{}

    assert {:ok, _} =
             WorldObjectState.put(
               context.owner,
               attrs(context.uri <> "-public", %{"public" => true})
             )

    assert {:ok, _} =
             WorldObjectState.put(
               context.stranger,
               attrs(context.uri <> "-other", %{"public" => true})
             )

    assert WorldObjectState.public_counts(context.owner) == %{"models" => 1}
  end
end

# end of world_workspace_owner_contract_test.exs
