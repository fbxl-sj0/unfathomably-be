# Unfathomably BE: federated_target_order_test.exs
# Verify deterministic offset pages for equal-timestamp group/source entries.
# This file does not promise snapshot isolation across concurrent page updates.

defmodule Pleroma.Web.FederatedTargetOrderTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.FollowingRelationship
  alias Pleroma.GroupMembership
  alias Pleroma.Repo
  alias Pleroma.Web.FederatedTarget

  import Pleroma.Factory

  @same_time ~N[2026-01-01 00:00:00]

  test "followed group pages break relationship timestamp ties by ID" do
    user = insert(:user)
    groups = Enum.map(1..4, &remote_group/1)
    follow_at_same_time(user, groups)
    assert_pages(groups, &FederatedTarget.list_groups(user, &1))
  end

  test "followed source pages break relationship timestamp ties by ID" do
    user = insert(:user)
    sources = Enum.map(1..4, &rss_source/1)
    follow_at_same_time(user, sources)
    assert_pages(sources, &FederatedTarget.list_sources(user, &1))
  end

  test "RSS-only source pages use the same deterministic tie-breaker" do
    user = insert(:user)
    sources = Enum.map(1..4, &rss_source/1)
    follow_at_same_time(user, sources)

    assert_pages(sources, fn params ->
      FederatedTarget.list_sources(user, Map.put(params, "source_profile", "rss_feed"))
    end)
  end

  test "explicit local membership pages break timestamp ties by ID" do
    user = insert(:user)

    groups =
      Enum.map(1..4, fn _ ->
        group = insert(:user, actor_type: "Group")

        Repo.insert!(%GroupMembership{
          group_id: group.id,
          account_id: user.id,
          role: "user",
          state: "active",
          updated_at: @same_time
        })

        group
      end)

    assert_pages(groups, &FederatedTarget.list_groups(user, &1))
  end

  defp follow_at_same_time(user, actors) do
    Enum.each(actors, fn actor ->
      assert {:ok, _, _} = FollowingRelationship.follow(user, actor, :follow_accept)
      relationship = FollowingRelationship.get(user, actor)
      Repo.update!(Ecto.Changeset.change(relationship, updated_at: @same_time))
    end)
  end

  defp assert_pages(actors, fetch) do
    expected = actors |> Enum.reverse() |> Enum.map(& &1.id)

    for _ <- 1..2 do
      actual =
        [0, 2]
        |> Enum.flat_map(&fetch.(%{"offset" => &1, "limit" => 2}))
        |> Enum.map(& &1.id)

      assert actual == expected
      assert Enum.uniq(actual) == actual
    end
  end

  defp remote_group(index) do
    insert(:user,
      actor_type: "Group",
      local: false,
      nickname: "group#{index}@order.example",
      ap_id: "https://order.example/c/group#{index}"
    )
  end

  defp rss_source(index) do
    insert(:user,
      actor_type: "Service",
      local: false,
      nickname: "rss-order#{index}@feeds.example",
      ap_id: "https://feeds.example/order#{index}.rss"
    )
  end
end

# end of federated_target_order_test.exs
