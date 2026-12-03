# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: test/pleroma/user/query_pagination_integrity_test.exs
# Covers account page order and live follow intersections, not Redis or remote delivery.

defmodule Pleroma.User.QueryPaginationIntegrityTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.FollowingRelationship
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.User.Query

  test "filtered account pages have a deterministic descending id fallback" do
    users = Enum.map(1..5, fn _ -> insert(:user) end)
    query = selected_users(users)
    expected = ids(from(u in query, order_by: [desc: u.id], limit: 2))

    assert ids(Query.paginate(query, 1, 2)) == expected
  end

  test "successive fallback pages cover the result set without repeating accounts" do
    users = Enum.map(1..5, fn _ -> insert(:user) end)
    query = selected_users(users)
    expected = ids(from(u in query, order_by: [desc: u.id]))
    pages = Enum.flat_map(1..3, &ids(Query.paginate(query, &1, 2)))

    assert pages == expected
    assert length(Enum.uniq(pages)) == 5
    assert ids(Query.paginate(query, 4, 2)) == []
  end

  test "an explicit ascending name sort is not replaced by the fallback" do
    users = Enum.map(["charlie", "alpha", "bravo"], &insert(:user, name: &1))
    query = from(u in selected_users(users), order_by: [asc: u.name])

    assert names(Query.paginate(query, 1, 2)) == ["alpha", "bravo"]
    assert names(Query.paginate(query, 2, 2)) == ["charlie"]
  end

  test "an explicit compound sort and tie breaker remain unchanged" do
    users = Enum.map(1..4, fn _ -> insert(:user, name: "same") end)
    query = from(u in selected_users(users), order_by: [asc: u.name, asc: u.id])
    expected = ids(query)

    assert ids(Query.paginate(query, 1, 2)) ++ ids(Query.paginate(query, 2, 2)) == expected
  end

  test "schema queryables also receive the fallback order" do
    users = Enum.map(1..3, fn _ -> insert(:user) end)
    selected = Enum.map(users, & &1.id)
    query = from(u in Query.paginate(User, 1, 2), where: u.id in ^selected)
    expected = ids(from(u in selected_users(users), order_by: [desc: u.id], limit: 2))

    assert ids(query) == expected
  end

  test "following pages exclude inactive accounts and pending follows" do
    account = insert(:user)
    active = Enum.map(1..3, fn _ -> insert(:user) end)
    inactive = insert(:user, is_active: false)
    pending = insert(:user)
    Enum.each(active ++ [inactive], &follow!(account, &1))
    follow!(account, pending, :follow_pending)

    expected = ids(from(u in selected_users(active), order_by: [desc: u.id]))
    actual = Enum.flat_map(1..2, &ids(Query.paginate(User.get_friends_query(account), &1, 2)))

    assert actual == expected
  end

  test "is_active true selects only currently active accounts" do
    active = insert(:user)
    inactive = insert(:user, is_active: false)
    query = Query.build(selected_users([active, inactive]), %{is_active: true})

    assert ids(query) == [active.id]
  end

  test "is_active false selects only inactive accounts" do
    active = insert(:user)
    inactive = insert(:user, is_active: false)
    query = Query.build(selected_users([active, inactive]), %{is_active: false})

    assert ids(query) == [inactive.id]
  end

  test "is_active does not silently add approval or confirmation policy" do
    pending = insert(:user, is_active: true, is_approved: false, is_confirmed: false)
    query = Query.build(selected_users([pending]), %{is_active: true})

    assert ids(query) == [pending.id]
  end

  test "follower pages exclude inactive accounts and pending requests" do
    account = insert(:user)
    active = Enum.map(1..3, fn _ -> insert(:user) end)
    inactive = insert(:user, is_active: false)
    pending = insert(:user)
    Enum.each(active ++ [inactive], &follow!(&1, account))
    follow!(pending, account, :follow_pending)

    expected = ids(from(u in selected_users(active), order_by: [desc: u.id]))
    actual = Enum.flat_map(1..2, &ids(Query.paginate(User.get_followers_query(account), &1, 2)))

    assert actual == expected
  end

  test "familiar follower pages keep the intersection and hidden follow policy" do
    viewer = insert(:user)
    profile = insert(:user)
    visible = Enum.map(1..3, fn _ -> insert(:user) end)
    hidden = insert(:user, hide_follows: true)
    following_only = insert(:user)
    follower_only = insert(:user)

    Enum.each(visible ++ [hidden], fn user ->
      follow!(viewer, user)
      follow!(user, profile)
    end)

    follow!(viewer, following_only)
    follow!(follower_only, profile)
    expected = ids(from(u in selected_users(visible), order_by: [desc: u.id]))
    actual = Enum.flat_map(1..2, &ids(User.get_familiar_followers_query(profile, viewer, &1)))

    assert actual == expected
  end

  test "a stored intersection query sees newly accepted relationships without a cache reset" do
    viewer = insert(:user)
    profile = insert(:user)
    contact = insert(:user)
    query = User.get_familiar_followers_query(profile, viewer, 1)

    assert ids(query) == []
    follow!(viewer, contact)
    follow!(contact, profile)
    assert ids(query) == [contact.id]
  end

  defp selected_users(users) do
    selected = Enum.map(users, & &1.id)
    from(u in User, where: u.id in ^selected)
  end

  defp ids(query), do: Repo.all(from(u in query, select: u.id))
  defp names(query), do: Repo.all(from(u in query, select: u.name))

  defp follow!(follower, following, state \\ :follow_accept) do
    %FollowingRelationship{}
    |> FollowingRelationship.changeset(%{follower: follower, following: following, state: state})
    |> Repo.insert!()
  end
end

# end of query_pagination_integrity_test.exs
