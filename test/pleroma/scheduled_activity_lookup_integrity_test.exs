# Project: Unfathomably scheduled operation integrity
# File: scheduled_activity_lookup_integrity_test.exs
# Purpose: Bound public lookup IDs while retaining user ownership and update scope.
# Responsibilities: Exercise numeric bounds, ownership and immutable post params.
# Does not test clock-driven dispatch, concurrent quota admission or the browser.

defmodule Pleroma.ScheduledActivityLookupIntegrityTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.ScheduledActivity

  setup do
    clear_config([ScheduledActivity, :daily_user_limit], 100)
    clear_config([ScheduledActivity, :total_user_limit], 100)
    user = insert(:user)

    activity =
      user
      |> ScheduledActivity.new(%{
        scheduled_at: NaiveDateTime.add(NaiveDateTime.utc_now(), 3_600, :second),
        params: %{"status" => "Keep the original scheduled post", "visibility" => "private"}
      })
      |> Repo.insert!()

    {:ok, user: user, activity: activity}
  end

  test "a valid integer id finds the current user's scheduled post", context do
    assert ScheduledActivity.get(context.user, context.activity.id).id == context.activity.id
  end

  test "a decimal string id finds the same scheduled post", context do
    assert ScheduledActivity.get(context.user, Integer.to_string(context.activity.id)).id ==
             context.activity.id
  end

  test "another user cannot resolve the same scheduled id", context do
    assert ScheduledActivity.get(insert(:user), context.activity.id) == nil
  end

  test "nil and structured ids return not found rather than cast errors", context do
    for id <- [nil, %{}, [], [context.activity.id], true, :undefined, 1.5] do
      assert ScheduledActivity.get(context.user, id) == nil
    end
  end

  test "nonpositive integer and string ids return not found", context do
    for id <- [0, -1, "0", "-1"] do
      assert ScheduledActivity.get(context.user, id) == nil
    end
  end

  test "values beyond PostgreSQL bigint bounds never reach query encoding", context do
    for id <- [9_223_372_036_854_775_808, "9223372036854775808", String.duplicate("9", 1_000)] do
      assert ScheduledActivity.get(context.user, id) == nil
    end
  end

  test "nonnumeric and partially numeric route ids return not found", context do
    for id <- ["", "undefined", "#{context.activity.id}suffix", "NaN"] do
      assert ScheduledActivity.get(context.user, id) == nil
    end
  end

  test "a valid absent bigint id still returns not found", context do
    assert ScheduledActivity.get(context.user, 9_223_372_036_854_775_807) == nil
  end

  test "mixed OpenAPI keys cannot crash or replace the stored post", context do
    at = NaiveDateTime.utc_now() |> NaiveDateTime.add(7_200) |> NaiveDateTime.truncate(:second)

    attrs =
      Map.put(
        %{"params" => %{"status" => "Not authorized"}, "status_type" => "clear_slow_mode"},
        :scheduled_at,
        at
      )

    assert {:ok, updated} = ScheduledActivity.update(context.activity, attrs)
    assert updated.params == context.activity.params
    assert updated.user_id == context.user.id
    assert updated.scheduled_at == at
  end

  test "rescheduling cannot replace post params or introduce internal timer operations",
       context do
    time =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.add(7_200, :second)
      |> NaiveDateTime.truncate(:second)

    assert {:ok, updated} =
             ScheduledActivity.update(context.activity, %{
               "scheduled_at" => NaiveDateTime.to_iso8601(time),
               "params" => %{"status" => "Changed content", "operation" => "clear_slow_mode"},
               "status_type" => "clear_slow_mode",
               "user_id" => insert(:user).id
             })

    assert updated.params == context.activity.params
    assert updated.user_id == context.user.id
    assert NaiveDateTime.compare(updated.scheduled_at, time) == :eq
  end
end

# end of scheduled_activity_lookup_integrity_test.exs
