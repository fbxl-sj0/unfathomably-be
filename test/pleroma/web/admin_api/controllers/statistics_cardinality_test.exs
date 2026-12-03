# Project: Unfathomably administrative statistics
# File: statistics_cardinality_test.exs
# Purpose: Prove that visibility totals count statuses, not empty account rows.
# Responsibilities: Empty counters, per-instance sums and real admin API responses.
# Does not create production accounts or benchmark historical aggregate queries.

defmodule Pleroma.Web.AdminAPI.StatisticsCardinalityTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.CounterCache
  alias Pleroma.Repo
  alias Pleroma.Stats

  @zero %{"public" => 0, "unlisted" => 0, "private" => 0, "direct" => 0}

  setup do
    clear_config([:instance, :admin_privileges], [:statistics_read])
    Repo.delete_all(CounterCache)
    oauth_access(["admin:read"], user: insert(:user, is_admin: true))
  end

  test "an empty counter table returns integer zeros" do
    assert CounterCache.get_sum() == @zero
    assert Stats.get_status_visibility_count() == @zero
  end

  test "a missing instance has the same zero shape" do
    assert CounterCache.get_by_instance("missing.example") == @zero
    assert Stats.get_status_visibility_count("missing.example") == @zero
  end

  test "adding accounts without statuses does not increase visibility totals", %{conn: conn} do
    Enum.each(1..5, fn _ -> insert(:user, note_count: 0) end)

    assert CounterCache.get_sum() == @zero

    assert conn |> get("/api/pleroma/admin/stats") |> json_response(200) ==
             %{"status_visibility" => @zero}
  end

  test "global totals sum only the stored counters", %{conn: conn} do
    assert {:ok, _} = CounterCache.set("first.example", %{"public" => 2, "direct" => 1})
    assert {:ok, _} = CounterCache.set("second.example", %{"public" => 3, "private" => 4})
    assert {:ok, _} = CounterCache.set("empty.example", @zero)
    expected = %{"public" => 5, "unlisted" => 0, "private" => 4, "direct" => 1}

    assert CounterCache.get_sum() == expected

    assert conn |> get("/api/pleroma/admin/stats") |> json_response(200) ==
             %{"status_visibility" => expected}
  end

  test "instance filtering excludes other instances and empty accounts", %{conn: conn} do
    assert {:ok, _} = CounterCache.set("first.example", %{"unlisted" => 3})
    assert {:ok, _} = CounterCache.set("second.example", %{"public" => 7})
    insert(:user, note_count: 0, ap_id: "https://first.example/users/empty")

    assert conn
           |> get("/api/pleroma/admin/stats", instance: "first.example")
           |> json_response(200) ==
             %{
               "status_visibility" => %{
                 "public" => 0,
                 "unlisted" => 3,
                 "private" => 0,
                 "direct" => 0
               }
             }
  end

  test "the admin API reports zero for an unknown instance", %{conn: conn} do
    assert conn
           |> get("/api/pleroma/admin/stats", instance: "missing.example")
           |> json_response(200) == %{"status_visibility" => @zero}
  end
end

# end of statistics_cardinality_test.exs
