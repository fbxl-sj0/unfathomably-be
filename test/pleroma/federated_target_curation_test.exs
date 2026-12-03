# Unfathomably Backend
#
# File: federated_target_curation_test.exs
#
# Purpose:
#   Protect duplicate-safe remote Group curation and reversible visibility.

defmodule Pleroma.FederatedTargetCurationTest do
  use Pleroma.DataCase

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.FederatedTargetCuration
  alias Pleroma.Repo

  test "put/1 reuses one row and disabled rows leave the public catalog" do
    group =
      insert(:user,
        local: false,
        actor_type: "Group",
        ap_id: "https://groups.example/communities/elixir",
        is_active: true,
        invisible: false
      )

    assert {:ok, first} = FederatedTargetCuration.put(group)
    assert {:ok, second} = FederatedTargetCuration.put(group)
    assert first.id == second.id
    assert Repo.aggregate(FederatedTargetCuration, :count, :id) == 1
    assert FederatedTargetCuration.active_positions([group]) == %{group.id => first.position}

    assert {:ok, disabled} = FederatedTargetCuration.update(first, %{enabled: false})
    assert disabled.enabled == false
    assert FederatedTargetCuration.active_positions([group]) == %{}

    assert {:ok, reenabled} = FederatedTargetCuration.put(group)
    assert reenabled.id == first.id
    assert reenabled.enabled == true
    assert FederatedTargetCuration.active_positions([group]) == %{group.id => first.position}
  end

  test "curated targets use manual positions rather than creation order" do
    last = curate(30)
    first = curate(10)
    middle = curate(20)

    assert Enum.map(FederatedTargetCuration.list(), & &1.id) == [
             first.id,
             middle.id,
             last.id
           ]

    assert Enum.map(FederatedTargetCuration.active_targets(), & &1.id) == [
             first.target_id,
             middle.target_id,
             last.target_id
           ]
  end

  test "deleting a middle entry preserves remaining sparse positions" do
    last = curate(30)
    first = curate(10)
    middle = curate(20)
    assert {:ok, _} = FederatedTargetCuration.delete(middle)

    assert Enum.map(FederatedTargetCuration.list(), &{&1.id, &1.position}) == [
             {first.id, 10},
             {last.id, 30}
           ]

    assert Enum.map(FederatedTargetCuration.active_targets(), & &1.id) == [
             first.target_id,
             last.target_id
           ]
  end

  test "equal positions and timestamps have a stable final identity order" do
    entries = Enum.map(1..3, fn _ -> curate(10) end)
    timestamp = ~N[2026-10-02 00:00:00]
    Repo.delete_all(FederatedTargetCuration)

    # Reverse physical insertion order while preserving the permanent IDs.
    # A timestamp-only sort must not become the user-visible ordering.
    entries
    |> Enum.reverse()
    |> Enum.each(fn entry ->
      Repo.insert!(%FederatedTargetCuration{
        id: entry.id,
        target_id: entry.target_id,
        enabled: true,
        position: 10,
        inserted_at: timestamp,
        updated_at: timestamp
      })
    end)

    expected =
      Repo.all(
        from(curation in FederatedTargetCuration,
          order_by: [asc: curation.id],
          select: {curation.id, curation.target_id}
        )
      )

    assert Enum.map(FederatedTargetCuration.list(), & &1.id) ==
             Enum.map(expected, &elem(&1, 0))

    assert Enum.map(FederatedTargetCuration.active_targets(), & &1.id) ==
             Enum.map(expected, &elem(&1, 1))
  end

  defp curate(position) do
    target =
      insert(:user,
        local: false,
        actor_type: "Group",
        ap_id: "https://groups.example/communities/#{Ecto.UUID.generate()}",
        is_active: true,
        invisible: false
      )

    assert {:ok, curation} = FederatedTargetCuration.put(target)
    assert {:ok, curation} = FederatedTargetCuration.update(curation, %{position: position})
    curation
  end
end

# end of test/pleroma/federated_target_curation_test.exs
