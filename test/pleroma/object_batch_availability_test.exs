# Project: Unfathomably object availability
# File: object_batch_availability_test.exs
# Purpose: Qualify batched database reads without losing cached URI aliases.
# Responsibilities: Query bounds, transaction visibility and no cache publication.
# Does not fetch remote objects or create production data.

defmodule Pleroma.ObjectBatchAvailabilityTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo

  defp object do
    id = "https://object-batch.example/objects/" <> Ecto.UUID.generate()
    insert(:note, data: %{"id" => id, "type" => "Note"})
  end

  test "one database query resolves multiple cold identities and omits unknown ones" do
    first = object()
    second = object()
    unknown = "https://object-batch.example/unknown"

    with_mock Repo, [:passthrough],
      all: fn query ->
        send(self(), :batch_lookup)
        :meck.passthrough([query])
      end do
      found = Object.get_cached_by_ap_ids([first.data["id"], second.data["id"], unknown])
      assert found[first.data["id"]].id == first.id
      assert found[second.data["id"]].id == second.id
      refute Map.has_key?(found, unknown)
      assert_received :batch_lookup
      refute_received :batch_lookup
    end
  end

  test "cached aliases remain keyed by the requested identity without database work" do
    object = object()
    alias_id = "https://object-batch.example/aliases/" <> Ecto.UUID.generate()
    key = "object:" <> alias_id
    Cachex.put(:object_cache, key, object)
    on_exit(fn -> Cachex.del(:object_cache, key) end)

    with_mock Repo, [:passthrough], all: fn _ -> flunk("Cached alias queried the database") end do
      assert %{^alias_id => ^object} = Object.get_cached_by_ap_ids([alias_id, alias_id])
    end
  end

  test "transaction-local rows bypass stale cache and are never published before rollback" do
    object = object()
    id = object.data["id"]
    key = "object:" <> id
    Cachex.put(:object_cache, key, %{object | data: Map.put(object.data, "content", "stale")})
    on_exit(fn -> Cachex.del(:object_cache, key) end)

    assert {:error, :owned_rollback} =
             Repo.transaction(fn ->
               object
               |> Ecto.Changeset.change(data: Map.put(object.data, "content", "current"))
               |> Repo.update!()

               assert Object.get_cached_by_ap_ids([id])[id].data["content"] == "current"
               assert {:ok, %{data: %{"content" => "stale"}}} = Cachex.get(:object_cache, key)
               Repo.rollback(:owned_rollback)
             end)
  end

  test "empty and malformed input avoids database work" do
    with_mock Repo, [:passthrough],
      all: fn _ -> flunk("Invalid batch queried the database") end do
      for ids <- [[], [nil, 42, %{}, <<0>>], nil, %{}, "one"] do
        assert Object.get_cached_by_ap_ids(ids) == %{}
      end
    end
  end
end

# end of object_batch_availability_test.exs
