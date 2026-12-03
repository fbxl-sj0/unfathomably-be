# Unfathomably scheduled_operation_boundary_test.exs
# Exercise native public scheduling scope, ownership and immutable operations.
# Does not expose internal worker types or send production posts.
defmodule Pleroma.Web.MastodonAPI.ScheduledOperationBoundaryTest do
  use Pleroma.Web.ConnCase, async: false
  alias Pleroma.Activity
  alias Pleroma.Repo
  alias Pleroma.ScheduledActivity
  import Ecto.Query
  import Pleroma.Factory

  setup do
    clear_config([ScheduledActivity, :enabled], true)
    clear_config([ScheduledActivity, :daily_user_limit], 100)
    clear_config([ScheduledActivity, :total_user_limit], 100)
    :ok
  end

  defp future(seconds),
    do:
      (NaiveDateTime.utc_now()
       |> NaiveDateTime.add(seconds)
       |> NaiveDateTime.truncate(:second)
       |> NaiveDateTime.to_iso8601()) <> "Z"

  defp published_activity_count(user) do
    Repo.aggregate(from(activity in Activity, where: activity.actor == ^user.ap_id), :count)
  end

  test "scheduled drafts stay outside published ActivityPub storage until their deadline" do
    %{user: user, conn: conn} = oauth_access(["write:statuses"])
    published_before = published_activity_count(user)

    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/statuses", %{
        status: "Private scheduled fixture",
        scheduled_at: future(600)
      })

    assert %{"id" => id} = json_response(response, 200)
    assert %ScheduledActivity{} = ScheduledActivity.get(user, id)
    assert published_activity_count(user) == published_before
  end

  test "public create and reschedule preserve user and original post parameters" do
    %{user: user, conn: conn} = oauth_access(["read:statuses", "write:statuses"])

    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> post("/api/v1/statuses", %{
        status: "Original scheduled fixture",
        scheduled_at: future(600)
      })

    assert %{"id" => id} = json_response(response, 200)
    original = ScheduledActivity.get(user, id)

    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> put("/api/v1/scheduled_statuses/#{id}", %{scheduled_at: future(1_200)})

    assert json_response(response, 200)["id"] == id
    other = insert(:user)

    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> put("/api/v1/scheduled_statuses/#{id}", %{
        scheduled_at: future(1_800),
        user_id: other.id,
        params: %{status: "Replaced", operation: "clear_slow_mode"},
        status_type: "clear_slow_mode"
      })

    # Either reject unknown fields at the schema or ignore them at the typed
    # update boundary. Neither path may introduce an internal timer operation.
    assert response.status in [200, 400, 422]
    updated = ScheduledActivity.get(user, id)
    assert updated.user_id == user.id
    assert updated.params == original.params
    assert Repo.aggregate(ScheduledActivity.job_query(updated.id), :count) == 1
  end

  test "other owners cannot read, move or cancel the draft" do
    %{user: user} = oauth_access(["write:statuses"])
    draft = insert(:scheduled_activity, user: user)
    %{conn: conn} = oauth_access(["read:statuses", "write:statuses"])
    assert conn |> get("/api/v1/scheduled_statuses/#{draft.id}") |> json_response(404)

    assert conn
           |> put_req_header("content-type", "application/json")
           |> put("/api/v1/scheduled_statuses/#{draft.id}", %{scheduled_at: future(1_200)})
           |> json_response(404)

    assert conn |> delete("/api/v1/scheduled_statuses/#{draft.id}") |> json_response(404)
    assert Repo.get(ScheduledActivity, draft.id)
  end

  test "read-only scope cannot schedule, reschedule or cancel" do
    %{user: user, conn: conn} = oauth_access(["read:statuses"])
    draft = insert(:scheduled_activity, user: user)

    assert conn
           |> put_req_header("content-type", "application/json")
           |> post("/api/v1/statuses", %{status: "Not allowed", scheduled_at: future(600)})
           |> json_response(403)

    assert conn
           |> put_req_header("content-type", "application/json")
           |> put("/api/v1/scheduled_statuses/#{draft.id}", %{scheduled_at: future(1_200)})
           |> json_response(403)

    assert conn |> delete("/api/v1/scheduled_statuses/#{draft.id}") |> json_response(403)
    assert Repo.get(ScheduledActivity, draft.id)
  end

  test "invalid route identifiers return client errors rather than cast exceptions" do
    %{conn: conn} = oauth_access(["read:statuses", "write:statuses"])

    for id <- ["undefined", "9223372036854775808", String.duplicate("9", 100)] do
      response = get(conn, "/api/v1/scheduled_statuses/#{id}")
      assert response.status in [400, 404, 422]
      assert %{"error" => _} = json_response(response, response.status)
    end
  end

  test "public cancellation removes the draft and its pending job" do
    %{user: user, conn: conn} = oauth_access(["write:statuses"])

    {:ok, draft} =
      ScheduledActivity.create(user, %{
        scheduled_at: future(600),
        params: %{"status" => "Cancel fixture"}
      })

    assert conn |> delete("/api/v1/scheduled_statuses/#{draft.id}") |> json_response(200) == %{}
    refute Repo.get(ScheduledActivity, draft.id)
    assert Repo.aggregate(ScheduledActivity.job_query(draft.id), :count) == 0
  end
end

# end of scheduled_operation_boundary_test.exs
