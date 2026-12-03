# Project: Unfathomably administration query contracts
# File: moderation_log_filter_contract_test.exs
# Purpose: Exercise bounded literal filters and documented UTC date forms.
# Responsibilities: Model validation, consistent counts/pages and authorized HTTP responses.
# Excludes: Production records, moderation actions and protocol publication.
defmodule Pleroma.Web.AdminAPI.ModerationLogFilterContractTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.ModerationLog
  alias Pleroma.Repo

  setup %{conn: conn} do
    clear_config([:instance, :admin_privileges], [:moderation_log_read])
    admin = insert(:user, is_admin: true)
    token = insert(:oauth_token, user: admin, scopes: ["admin:read"])
    %{conn: conn |> assign(:user, admin) |> assign(:token, token), admin: admin}
  end

  defp filters(overrides) do
    Map.merge(
      %{page: 1, page_size: 2, start_date: nil, end_date: nil, user_id: nil, search: nil},
      overrides
    )
  end

  defp entry(actor, message, inserted_at \\ ~N[2026-01-02 12:00:00]) do
    Repo.insert!(%ModerationLog{
      data: %{
        "actor" => %{"id" => actor, "nickname" => "fixture"},
        "action" => "relay_follow",
        "target" => "https://example.org/relay",
        "message" => message
      },
      inserted_at: inserted_at,
      updated_at: inserted_at
    })
  end

  for {field, values} <- [
        search: [42, true, %{}, [], <<255>>, <<0>>, String.duplicate("s", 4097)],
        user_id: [true, %{}, [], <<255>>, <<0>>, String.duplicate("u", 129), -1],
        page: [
          0,
          -1,
          1.5,
          true,
          %{},
          [],
          "2trailing",
          String.duplicate("9", 21),
          9_223_372_036_854_775_808
        ],
        page_size: [0, -1, 201, 1.5, true, %{}, [], "2trailing"]
      ],
      value <- values do
    test "rejects invalid #{field} #{inspect(value)} before querying" do
      assert ModerationLog.get_all(filters(%{unquote(field) => unquote(Macro.escape(value))})) ==
               {:error, :invalid_log_filters}
    end
  end

  for marker <- ["%", "_", "!", "\\"] do
    test "treats #{inspect(marker)} as literal text in items and totals" do
      wanted = entry("actor", "literal " <> unquote(marker) <> " marker")
      entry("actor", "literal other marker")

      assert %{count: 1, items: [found]} =
               ModerationLog.get_all(filters(%{search: unquote(marker)}))

      assert found.id == wanted.id
    end
  end

  test "preserves Unicode and quoted text as parameterized search data" do
    text = "reader's " <> <<0xE6, 0x9C, 0xAC>>
    wanted = entry("actor", text)
    entry("actor", "unrelated")
    assert %{count: 1, items: [found]} = ModerationLog.get_all(filters(%{search: text}))
    assert found.id == wanted.id
  end

  test "accepts documented legacy integer actor IDs" do
    wanted = entry("123", "wanted")
    entry("456", "other")
    assert %{count: 1, items: [found]} = ModerationLog.get_all(filters(%{user_id: 123}))
    assert found.id == wanted.id
  end

  test "timezone-free timestamps mean UTC while explicit offsets retain their meaning" do
    wanted = entry("actor", "wanted")
    entry("actor", "outside", ~N[2026-01-02 13:00:00])

    for timestamp <- ["2026-01-02T12:00:00", "2026-01-02T12:00:00Z", "2026-01-02T07:00:00-05:00"] do
      assert %{count: 1, items: [found]} =
               ModerationLog.get_all(filters(%{start_date: timestamp, end_date: timestamp}))

      assert found.id == wanted.id
    end
  end

  for timestamp <- ["2026-01-02T12:00:00+99:99", "2026-01-02T12:00:00broken"] do
    test "does not reinterpret malformed offset #{timestamp} as naive UTC" do
      assert ModerationLog.get_all(filters(%{start_date: unquote(timestamp)})) ==
               {:error, :invalid_log_dates}
    end
  end

  test "rejects an offset that cannot fit PostgreSQL's signed integer" do
    assert ModerationLog.get_all(filters(%{page: 9_223_372_036_854_775_807, page_size: 200})) ==
             {:error, :invalid_log_filters}
  end

  test "empty controls retain defaults and do not narrow history" do
    entry("actor", "wanted")

    assert %{count: 1, items: [_]} =
             ModerationLog.get_all(filters(%{page: "", page_size: nil, search: "", user_id: ""}))
  end

  test "combined scope keeps the total independent of a stable equal-time page" do
    first = entry("actor", "wanted % marker")
    second = entry("actor", "wanted % marker")
    entry("actor", "wanted other marker")
    entry("other", "wanted % marker")
    entry("actor", "wanted % marker", ~N[2025-12-01 00:00:00])

    scope =
      filters(%{
        search: "%",
        user_id: "actor",
        start_date: "2026-01-01T00:00:00",
        page_size: "01"
      })

    assert %{count: 2, items: [newer]} = ModerationLog.get_all(scope)
    assert newer.id == second.id
    assert %{count: 2, items: [older]} = ModerationLog.get_all(%{scope | page: "02"})
    assert older.id == first.id
  end

  for params <- [
        %{"search" => %{"value" => "text"}},
        %{"search" => ["text"]},
        %{"user_id" => %{"value" => "123"}},
        %{"user_id" => ["123"]},
        %{"page" => "2trailing"},
        %{"page_size" => "201"}
      ] do
    test "HTTP rejects malformed filters #{inspect(params)}", %{conn: conn} do
      response = get(conn, "/api/v1/pleroma/admin/moderation_log", unquote(Macro.escape(params)))
      assert %{"error" => _} = json_response(response, 400)
    end
  end

  test "HTTP accepts naive timestamps and the maximum bounded page size", %{
    conn: conn,
    admin: admin
  } do
    wanted = entry(admin.id, "wanted")

    response =
      get(conn, "/api/v1/pleroma/admin/moderation_log", %{
        "start_date" => "2026-01-02T12:00:00",
        "end_date" => "2026-01-02T12:00:00",
        "page_size" => "200",
        "user_id" => admin.id
      })

    assert %{"items" => [%{"id" => id}], "total" => 1} = json_response(response, 200)
    assert id == wanted.id
  end

  test "filter handling does not grant an ordinary account staff access", %{conn: conn} do
    user = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["admin:read"])

    response =
      conn
      |> assign(:user, user)
      |> assign(:token, token)
      |> get("/api/v1/pleroma/admin/moderation_log")

    assert response.status == 403
  end

  test "filter handling does not bypass the administrator's OAuth scope", %{
    conn: conn,
    admin: admin
  } do
    token = insert(:oauth_token, user: admin, scopes: ["read"])
    response = conn |> assign(:token, token) |> get("/api/v1/pleroma/admin/moderation_log")
    assert response.status == 403
  end
end

# end of moderation_log_filter_contract_test.exs
