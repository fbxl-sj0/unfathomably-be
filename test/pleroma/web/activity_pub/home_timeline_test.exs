# Project: Unfathomably backend
# File: home_timeline_test.exs
# Purpose: Compare bounded Home activity selection with the complete query.
# Database fixtures run locally. Controller rendering is covered separately.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.HomeTimelineTest do
  use Pleroma.DataCase

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.HomeTimeline
  alias Pleroma.Web.CommonAPI

  setup do
    viewer = insert(:user)
    author = insert(:user)
    {:ok, viewer, author} = Pleroma.User.follow(viewer, author)

    activities =
      for index <- 1..6 do
        visibility = if rem(index, 2) == 0, do: "public", else: "private"

        {:ok, activity} =
          CommonAPI.post(author, %{status: "Home #{index}", visibility: visibility})

        activity
      end

    {:ok, _} = CommonAPI.post(insert(:user), %{status: "Outside Home"})
    {:ok, own} = CommonAPI.post(viewer, %{status: "Own Home post", visibility: "direct"})

    recipients =
      [viewer.ap_id, author.follower_address] ++
        Enum.map(1..512, &"https://unused.example/followers/#{&1}")

    opts = %{
      type: ["Create", "Announce"],
      user: viewer,
      blocking_user: viewer,
      muting_user: viewer,
      reply_filtering_user: viewer,
      announce_filtering_user: viewer,
      followed_hashtags: [],
      limit: 2
    }

    %{viewer: viewer, activities: activities, own: own, opts: opts, recipients: recipients}
  end

  test "selects and preloads the same page for each cursor and order", context do
    [first, _, middle, _, _, last] = context.activities

    for pagination <- [
          %{},
          %{min_id: first.id},
          %{max_id: last.id},
          %{since_id: middle.id},
          %{min_id: first.id, order: :desc},
          %{max_id: last.id, order: :asc},
          %{exclude_visibilities: ["direct"]}
        ] do
      opts = Map.merge(context.opts, pagination)
      reference = ActivityPub.fetch_activities(context.recipients, opts)
      bounded = ActivityPub.fetch_home_activities(context.recipients, opts)

      assert length(reference) == 2

      assert Enum.map(bounded, &{&1.id, &1.object.id}) ==
               Enum.map(reference, &{&1.id, &1.object.id})
    end
  end

  test "uses the complete query only when the window does not fill the page", context do
    build = fn source, matching ->
      send(self(), matching)
      from(a in source, where: a.actor == ^context.viewer.ap_id)
    end

    assert [%Activity{id: id}] =
             HomeTimeline.fetch(context.recipients, %{context.opts | limit: 1}, build)

    assert id == context.own.id
    assert_received :member
    refute_received :overlap

    assert [%Activity{id: ^id}] = HomeTimeline.fetch(context.recipients, context.opts, build)
    assert_received :member
    assert_received :overlap
  end

  test "a timed-out window restores the calling transaction and falls back", context do
    assert {:ok, :verified} =
             Repo.transact(fn ->
               Repo.query!("SELECT set_config('statement_timeout', '1000ms', true)")
               %{rows: [[initial_timeout]]} = Repo.query!("SHOW statement_timeout")

               build = fn source, matching ->
                 if matching == :member do
                   from(a in source, where: fragment("(SELECT 1 FROM pg_sleep(0.4)) = 1"))
                 else
                   from(a in source, where: a.id == ^context.own.id)
                 end
               end

               assert [%Activity{id: id}] =
                        HomeTimeline.fetch(context.recipients, context.opts, build)

               assert id == context.own.id
               assert %{rows: [[^initial_timeout]]} = Repo.query!("SHOW statement_timeout")
               {:ok, :verified}
             end)
  end
end

# end of home_timeline_test.exs
