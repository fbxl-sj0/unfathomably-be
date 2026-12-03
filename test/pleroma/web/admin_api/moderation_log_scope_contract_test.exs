# Unfathomably BE
# File: admin_api/moderation_log_scope_contract_test.exs
# Purpose: Keep moderation pages and counts within the same validated scope.
# Responsibilities: Date input, combined filters and same-second pagination.
# Does not inspect job payloads or execute production administrative actions.

defmodule Pleroma.Web.AdminAPI.ModerationLogScopeContractTest do
  use Pleroma.Web.ConnCase, async: false
  alias Pleroma.ModerationLog
  alias Pleroma.Repo
  alias Pleroma.Web.AdminAPI.AdminAPIController

  defp filters(overrides \\ %{}) do
    Map.merge(
      %{page: 1, page_size: 2, start_date: nil, end_date: nil, user_id: nil, search: nil},
      overrides
    )
  end

  defp entry(actor, message, inserted_at \\ ~N[2026-01-02 12:00:00]) do
    Repo.insert!(%ModerationLog{
      data: %{"actor" => %{"id" => actor, "nickname" => actor}, "message" => message},
      inserted_at: inserted_at,
      updated_at: inserted_at
    })
  end

  for field <- [:start_date, :end_date],
      value <- [
        "not-a-date",
        "2026-01-02",
        "2026-13-02T00:00:00Z",
        String.duplicate("x", 65),
        42,
        %{"date" => "2026-01-02"},
        ["2026-01-02T00:00:00Z"],
        <<255>>
      ] do
    test "invalid #{field} #{inspect(value)} is a finite input failure" do
      assert ModerationLog.get_all(filters(%{unquote(field) => unquote(Macro.escape(value))})) ==
               {:error, :invalid_log_dates}
    end
  end

  test "empty date controls behave like absent filters" do
    entry("moderator", "alpha")

    assert %{count: 1, items: [_]} =
             ModerationLog.get_all(filters(%{start_date: "", end_date: ""}))
  end

  test "timezone offsets select the equivalent UTC interval" do
    wanted = entry("moderator", "alpha")
    entry("moderator", "outside", ~N[2026-01-02 15:00:00])

    assert %{count: 1, items: [found]} =
             ModerationLog.get_all(
               filters(%{
                 start_date: "2026-01-02T06:59:59-05:00",
                 end_date: "2026-01-02T07:00:00-05:00"
               })
             )

    assert found.id == wanted.id
  end

  test "reversed dates do not become an unfiltered result" do
    entry("moderator", "alpha")

    assert ModerationLog.get_all(
             filters(%{
               start_date: "2026-01-03T00:00:00Z",
               end_date: "2026-01-01T00:00:00Z"
             })
           ) == {:error, :invalid_log_dates}
  end

  test "date actor and text filters apply to items and count" do
    wanted = entry("moderator", "matching alpha")
    entry("other", "matching alpha")
    entry("moderator", "not matching")
    entry("moderator", "matching alpha", ~N[2025-12-01 00:00:00])

    assert %{count: 1, items: [found]} =
             ModerationLog.get_all(
               filters(%{
                 start_date: "2026-01-01T00:00:00Z",
                 user_id: "moderator",
                 search: "alpha"
               })
             )

    assert found.id == wanted.id
  end

  test "count is not reduced to the current page" do
    first = entry("moderator", "alpha")
    entry("moderator", "alpha")
    entry("moderator", "alpha")
    assert %{count: 3, items: [found]} = ModerationLog.get_all(filters(%{page: 2}))
    assert found.id == first.id
  end

  test "identical timestamps have stable descending identities" do
    first = entry("moderator", "alpha")
    second = entry("moderator", "alpha")
    assert %{items: [newer, older]} = ModerationLog.get_all(filters())
    assert [newer.id, older.id] == [second.id, first.id]
  end

  test "the controller returns bad request for malformed dates", %{conn: conn} do
    response = AdminAPIController.list_log(conn, %{"start_date" => "not-a-date"})
    assert %{"error" => message} = json_response(response, 400)
    assert message =~ "ISO 8601"
  end

  test "the controller returns bad request for a reversed interval", %{conn: conn} do
    response =
      AdminAPIController.list_log(conn, %{
        "start_date" => "2026-01-03T00:00:00Z",
        "end_date" => "2026-01-01T00:00:00Z"
      })

    assert %{"error" => _message} = json_response(response, 400)
  end
end

# end of admin_api/moderation_log_scope_contract_test.exs
