# Unfathomably BE: group_cursor_scope_test.exs
# Exercise chronological group cursor membership and query-filter boundaries.
# This file does not fetch relay history or create production social activity.

defmodule Pleroma.Web.MastodonAPI.GroupCursorScopeTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Constants
  alias Pleroma.Nostr.Entity
  alias Pleroma.Repo
  alias Pleroma.User

  import Pleroma.Factory

  require Pleroma.Constants

  setup do: oauth_access(["read:statuses"])

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    group = insert(:user, actor_type: "Group", local: true)

    Entity.changeset(%Entity{}, %{
      user_id: group.id,
      kind: "mirror_group",
      pubkey: String.duplicate("a", 64),
      relay_url: "wss://cursor.example",
      group_id: "cursor-fixture"
    })
    |> Repo.insert!()

    %{group: group, author: insert(:user)}
  end

  test "a cursor outside the group cannot select a group page", context do
    group_post(context.group, context.author, "2026-01-01T00:00:00Z")

    foreign =
      group_post(insert(:user, actor_type: "Group"), context.author, "2026-01-02T00:00:00Z")

    assert page(context.conn, context.group, %{max_id: foreign.id}) == []
  end

  test "a blocked actor cannot provide a cursor anchor", context do
    group_post(context.group, context.author, "2026-01-01T00:00:00Z")
    blocked = insert(:user)
    cursor = group_post(context.group, blocked, "2026-01-02T00:00:00Z")
    User.block(context.user, blocked)
    assert page(context.conn, context.group, %{max_id: cursor.id}) == []
  end

  test "a deleted cursor does not replay the first page", context do
    group_post(context.group, context.author, "2026-01-01T00:00:00Z")
    deleted = group_post(context.group, context.author, "2026-01-02T00:00:00Z")
    Repo.delete!(deleted)
    assert page(context.conn, context.group, %{max_id: deleted.id}) == []
  end

  test "equal publication timestamps use the activity ID tie-breaker", context do
    older = group_post(context.group, context.author, "2026-01-01T00:00:00Z")
    newer = group_post(context.group, context.author, "2026-01-01T00:00:00Z")

    assert Enum.map(page(context.conn, context.group, %{max_id: newer.id}), & &1["id"]) == [
             older.id
           ]
  end

  test "duplicate group envelopes keep pagination on the raw page cursor", context do
    older = group_post(context.group, context.author, "2026-01-01T00:00:00Z")
    recipients = [Constants.as_public(), context.group.ap_id]

    note =
      insert(:note,
        user: context.author,
        data: %{"published" => "2026-01-02T00:00:00Z", "to" => recipients, "cc" => []}
      )

    root =
      insert(:note_activity,
        user: context.author,
        note: note,
        data_attrs: %{"to" => recipients, "cc" => []}
      )

    duplicate =
      insert(:note_activity,
        user: context.author,
        note: note,
        data_attrs: %{"to" => recipients, "cc" => []}
      )

    assert duplicate.id > root.id

    first_page =
      get(context.conn, "/api/v1/groups/#{context.group.id}/statuses", %{limit: 2})

    assert length(json_response(first_page, 200)) == 1
    assert [link_header] = get_resp_header(first_page, "link")
    assert link_header =~ "max_id=#{root.id}"

    assert Enum.map(
             page(context.conn, context.group, %{max_id: root.id, limit: 2}),
             & &1["id"]
           ) == [older.id]
  end

  test "combined bounds resolve against the original query", context do
    low = group_post(context.group, context.author, "2026-01-01T00:00:00Z")
    middle = group_post(context.group, context.author, "2026-01-02T00:00:00Z")
    wanted = group_post(context.group, context.author, "2026-01-03T00:00:00Z")
    high = group_post(context.group, context.author, "2026-01-04T00:00:00Z")

    assert Enum.map(
             page(context.conn, context.group, %{
               max_id: high.id,
               min_id: middle.id,
               since_id: low.id
             }),
             & &1["id"]
           ) == [wanted.id]
  end

  test "since_id keeps newer publications ingested before its anchor", context do
    wanted = group_post(context.group, context.author, "2026-01-03T00:00:00Z")
    cursor = group_post(context.group, context.author, "2026-01-02T00:00:00Z")

    assert Enum.map(page(context.conn, context.group, %{since_id: cursor.id}), & &1["id"]) == [
             wanted.id
           ]
  end

  test "an invisible object cannot provide a cursor anchor", context do
    group_post(context.group, context.author, "2026-01-01T00:00:00Z")
    private = group_post(context.group, context.author, "2026-01-02T00:00:00Z", false)
    refute Pleroma.Web.ActivityPub.Visibility.visible_for_user?(private, context.user)
    assert page(context.conn, context.group, %{max_id: private.id}) == []
  end

  test "an unauthenticated visitor cannot read a private post addressed to a group", context do
    private = group_post(context.group, context.author, "2026-01-02T00:00:00Z", false)

    response =
      build_conn()
      |> get("/api/v1/groups/#{context.group.id}/statuses")
      |> json_response(200)

    refute Enum.any?(response, &(&1["id"] == to_string(private.id)))
  end

  defp group_post(group, author, published, public \\ true) do
    recipients = if public, do: [Constants.as_public(), group.ap_id], else: [group.ap_id]

    note =
      insert(:note,
        user: author,
        data: %{"published" => published, "to" => recipients, "cc" => []}
      )

    insert(:note_activity,
      user: author,
      note: note,
      data_attrs: %{"to" => recipients, "cc" => []}
    )
  end

  defp page(conn, group, params) do
    conn |> get("/api/v1/groups/#{group.id}/statuses", params) |> json_response(200)
  end
end

# end of group_cursor_scope_test.exs
