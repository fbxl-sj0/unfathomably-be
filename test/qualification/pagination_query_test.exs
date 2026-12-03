# Unfathomably pagination query contracts
# --------------------------------------
# File: pagination_query_test.exs
# Purpose: Check the actual Ecto predicates without starting PostgreSQL or Repo.
# Responsibilities: protect cursor bounds, binding ownership, limits and ordering.
# This file does not exercise SQL execution, timeline rendering, or live streams.

defmodule Qualification.PaginationQueryTest do
  use ExUnit.Case, async: false

  import Ecto.Query

  alias Pleroma.Pagination

  test "an existing max cursor is excluded from the generated predicate" do
    query = paginate(%{max_id: 400, limit: 3})
    assert predicate(query, 0) == {:<, 0, 400}
    assert bounded_ids(query, [100, 200, 300, 400, 500]) == [300, 200, 100]
  end

  test "a missing max cursor does not skip the next existing row" do
    query = paginate(%{max_id: 400, limit: 3})
    assert bounded_ids(query, [100, 200, 300, 500]) == [300, 200, 100]
    assert is_nil(query.offset)
  end

  test "string max cursors retain exclusive ordering" do
    query = paginate(%{max_id: "400", limit: 3})
    assert predicate(query, 0) == {:<, 0, "400"}

    assert bounded_ids(query, ["100", "200", "300", "400", "500"]) ==
             ["300", "200", "100"]
  end

  test "min cursors generate an exclusive lower bound" do
    assert predicate(paginate(%{min_id: 200}), 0) == {:>, 0, 200}
  end

  test "since cursors generate an exclusive lower bound" do
    assert predicate(paginate(%{since_id: "200"}), 0) == {:>, 0, "200"}
  end

  test "combined cursors preserve all three bounds" do
    query = paginate(%{min_id: 100, since_id: 200, max_id: 500})

    assert Enum.map(0..2, &predicate(query, &1)) ==
             [{:>, 0, 100}, {:>, 0, 200}, {:<, 0, 500}]
  end

  test "named bindings apply the cursor to the requested joined table" do
    query =
      from(activity in "activities",
        as: :activity,
        join: object in "objects",
        as: :object,
        on: true
      )
      |> Pagination.paginate(%{max_id: 400}, :keyset, :object)

    assert predicate(query, 0) == {:<, 1, 400}
  end

  test "an absent named binding retains the root table fallback" do
    query =
      from(activity in "activities")
      |> Pagination.paginate(%{max_id: 400}, :keyset, :missing)

    assert predicate(query, 0) == {:<, 0, 400}
  end

  test "keyset pagination never adds an offset for a missing cursor" do
    query = paginate(%{max_id: 400, offset: 1})
    assert is_nil(query.offset)
  end

  test "offset pagination retains its explicitly requested offset" do
    query =
      from(activity in "activities")
      |> Pagination.paginate(%{offset: 3, limit: 2}, :offset)

    assert query.offset.params == [{3, :integer}]
    assert query.limit.params == [{2, :integer}]
  end

  test "an omitted limit retains the default page size" do
    assert paginate(%{}).limit.params == [{20, :integer}]
  end

  test "a large limit is clamped to the supported maximum" do
    assert paginate(%{limit: 100}).limit.params == [{40, :integer}]
  end

  test "invalid direct limits fall back before query execution" do
    for limit <- [nil, 0, -1, "invalid"] do
      assert paginate(%{limit: limit}).limit.params == [{20, :integer}]
    end
  end

  test "API string limits are cast and clamped" do
    assert Pagination.page_limit(%{"limit" => "3"}) == 3
    assert Pagination.page_limit(%{"limit" => "100"}) == 40
  end

  test "malformed API limits retain the default" do
    assert Pagination.page_limit(%{"limit" => "invalid"}) == 20
    assert Pagination.page_limit(nil) == 20
  end

  test "max cursor ordering remains descending" do
    assert inspect(paginate(%{max_id: 400}).order_bys) =~ "desc nulls last"
  end

  test "skip extra order preserves the caller's existing ordering" do
    query = from(activity in "activities", order_by: [asc: activity.id])
    result = Pagination.paginate(query, %{max_id: 400, skip_extra_order: true})
    assert result.order_bys == query.order_bys
  end

  test "skip order does not add a hidden ordering clause" do
    assert paginate(%{max_id: 400, skip_order: true}).order_bys == []
  end

  defp paginate(options) do
    from(activity in "activities")
    |> Pagination.paginate(options)
  end

  defp predicate(query, index) do
    where = Enum.at(query.wheres, index)

    {operator, _,
     [
       {{:., _, [{:&, _, [binding]}, :id]}, _, []},
       {:^, _, [0]}
     ]} = where.expr

    [{value, _type}] = where.params
    {operator, binding, value}
  end

  # Interpret only the predicate constructed by the real paginator. This is a
  # structural contract, not a replacement for adapter/database integration.
  defp bounded_ids(query, ids) do
    {:<, 0, cursor} = predicate(query, 0)
    [{limit, :integer}] = query.limit.params
    ids |> Enum.filter(&(&1 < cursor)) |> Enum.sort(:desc) |> Enum.take(limit)
  end
end

# end of pagination_query_test.exs
