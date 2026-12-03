# Project: Unfathomably native hashtag cursor qualification
# File: hashtag_cursor_contract_test.exs
# Purpose: Exercise real API pages after out-of-order object delivery.
# Responsibilities: Cursor direction, membership uniqueness and filter bounds.
# Does not publish posts or substitute for the stock federation matrix.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.HashtagCursorContractTest do
  use Pleroma.Web.ConnCase, async: false

  import Ecto.Query, only: [from: 2]
  import Pleroma.Factory

  alias Pleroma.Config
  alias Pleroma.NativeTimelineFixture
  alias Pleroma.Repo

  setup %{membership_mode: improved} do
    clear_config([:features, :improved_hashtag_timeline], improved)
    assert Config.feature_enabled?(:improved_hashtag_timeline) == improved
    user = insert(:user)

    fixture =
      NativeTimelineFixture.create(user, ["nativecursor", "nativeoverlap"], [6, 5, 4, 3, 2, 1])

    ids = fixture.activities |> Enum.map(&to_string(&1.id)) |> Enum.sort()
    %{fixture: fixture, ids: ids}
  end

  # Both paths select membership, not a different ordering clock. Each case
  # controls the actual activity-ID cursor while object/publication order differs.
  for {label, improved} <- [{"indexed", true}, {"embedded", false}] do
    describe "#{label} hashtag membership" do
      @describetag membership_mode: improved

      test "the first page uses activity order rather than reversed object order", context do
        assert page(context.conn, %{"limit" => 2}) ==
                 context.ids |> Enum.reverse() |> Enum.take(2)
      end

      test "max_id visits every matching activity once across adjacent pages", context do
        first = page(context.conn, %{"limit" => 2})
        second = page(context.conn, %{"limit" => 2, "max_id" => List.last(first)})
        third = page(context.conn, %{"limit" => 2, "max_id" => List.last(second)})
        assert first ++ second ++ third == Enum.reverse(context.ids)
        assert page(context.conn, %{"limit" => 2, "max_id" => List.last(third)}) == []
      end

      test "min_id returns the adjacent newer page rather than the latest page", context do
        assert page(context.conn, %{"limit" => 2, "min_id" => hd(context.ids)}) ==
                 context.ids |> Enum.slice(1, 2) |> Enum.reverse()
      end

      test "repeated min_id advances without repeating or skipping activities", context do
        first = page(context.conn, %{"limit" => 2, "min_id" => hd(context.ids)})
        second = page(context.conn, %{"limit" => 2, "min_id" => hd(first)})
        assert first == context.ids |> Enum.slice(1, 2) |> Enum.reverse()
        assert second == context.ids |> Enum.slice(3, 2) |> Enum.reverse()
      end

      test "since_id selects the latest matching activities above its bound", context do
        assert page(context.conn, %{"limit" => 2, "since_id" => hd(context.ids)}) ==
                 context.ids |> Enum.reverse() |> Enum.take(2)
      end

      test "min_id and max_id share the same activity identity", context do
        assert page(context.conn, %{
                 "limit" => 2,
                 "min_id" => Enum.at(context.ids, 1),
                 "max_id" => Enum.at(context.ids, 4)
               }) == context.ids |> Enum.slice(2, 2) |> Enum.reverse()
      end

      test "overlapping any tags do not duplicate or reorder a page", context do
        assert page(context.conn, %{"limit" => 2, "any" => ["nativeoverlap"]}) ==
                 context.ids |> Enum.reverse() |> Enum.take(2)
      end

      test "a required tag retains adjacent cursor ordering", context do
        assert page(context.conn, %{
                 "limit" => 2,
                 "all" => ["nativeoverlap"],
                 "min_id" => hd(context.ids)
               }) == context.ids |> Enum.slice(1, 2) |> Enum.reverse()
      end

      test "negative membership filtering does not change the cursor key", context do
        assert page(context.conn, %{"limit" => 2, "none" => ["notpresent"]}) ==
                 context.ids |> Enum.reverse() |> Enum.take(2)

        assert page(context.conn, %{"none" => ["nativeoverlap"]}) == []
      end

      test "rebuilding membership rows cannot change activity cursor ordering", context do
        first = page(context.conn, %{"limit" => 2})
        hashtag_ids = Enum.map(context.fixture.hashtags, & &1.id)

        Repo.delete_all(from(row in "hashtags_objects", where: row.hashtag_id in ^hashtag_ids))

        rows =
          for object <- Enum.reverse(context.fixture.objects),
              hashtag <- Enum.reverse(context.fixture.hashtags) do
            %{hashtag_id: hashtag.id, object_id: object.id}
          end

        Repo.insert_all("hashtags_objects", rows)
        assert page(context.conn, %{"limit" => 2}) == first

        assert page(context.conn, %{"limit" => 2, "max_id" => List.last(first)}) ==
                 context.ids |> Enum.reverse() |> Enum.slice(2, 2)
      end
    end
  end

  defp page(conn, params) do
    conn
    |> get("/api/v1/timelines/tag/nativecursor", params)
    |> json_response_and_validate_schema(200)
    |> Enum.map(& &1["id"])
  end
end

# end of hashtag_cursor_contract_test.exs
