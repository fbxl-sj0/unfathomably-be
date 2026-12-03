# Project: Unfathomably repost timeline contracts
# File: boost_filter_parity_contract_test.exs
# Purpose: Align original-author REST filtering with live-stream policy.
# Responsibilities: Mute scope, pagination and original status attribution.
# This file does not send posts, follows or reactions to production.

defmodule Pleroma.Web.MastodonAPI.BoostFilterParityContractTest do
  use Pleroma.DataCase, async: false

  require Pleroma.Constants

  import Pleroma.Factory

  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.Streamer

  setup do
    clear_config([:instance, :skip_thread_containment], true)
    clear_config([:restrict_unauthenticated, :activities, :local], false)
    clear_config([:restrict_unauthenticated, :activities, :remote], false)
    author = insert(:user)
    booster = insert(:user)
    viewer = insert(:user)
    post = Fixture.note(author, :public)

    %{
      author: author,
      booster: booster,
      viewer: viewer,
      post: post,
      boost: Fixture.announce(booster, post)
    }
  end

  defp feed(viewer, opts \\ %{}) do
    ActivityPub.fetch_activities(
      [Pleroma.Constants.as_public()],
      Map.merge(%{user: viewer, muting_user: viewer, type: "Announce"}, opts)
    )
  end

  test "muting the original author removes their repost", context do
    {:ok, _} = User.mute(context.viewer, context.author)
    refute Enum.any?(feed(context.viewer), &(&1.id == context.boost.id))
  end

  test "muting the sharer still removes the repost", context do
    {:ok, _} = User.mute(context.viewer, context.booster)
    refute Enum.any?(feed(context.viewer), &(&1.id == context.boost.id))
  end

  test "with_muted deliberately retains the muted original", context do
    {:ok, _} = User.mute(context.viewer, context.author)
    assert Enum.any?(feed(context.viewer, %{with_muted: true}), &(&1.id == context.boost.id))
  end

  test "an unrelated mute does not remove an ordinary repost", context do
    {:ok, _} = User.mute(context.viewer, insert(:user))
    assert Enum.any?(feed(context.viewer), &(&1.id == context.boost.id))
  end

  test "REST and live streams agree on muted originals", context do
    {:ok, _} = User.mute(context.viewer, context.author)
    assert Streamer.filtered_by_user?(context.viewer, context.boost)
    refute Enum.any?(feed(context.viewer), &(&1.id == context.boost.id))
  end

  test "an empty mute set keeps the repost", context do
    assert Enum.any?(feed(context.viewer), &(&1.id == context.boost.id))
  end

  test "a caller without muting scope does not silently acquire one", context do
    {:ok, _} = User.mute(context.viewer, context.author)
    assert Enum.any?(feed(context.viewer, %{muting_user: nil}), &(&1.id == context.boost.id))
  end

  test "the original author need not be an envelope recipient", context do
    refute context.author.ap_id in context.boost.recipients
    {:ok, _} = User.mute(context.viewer, context.author)
    refute Enum.any?(feed(context.viewer), &(&1.id == context.boost.id))
  end

  test "muted originals are removed before the page limit", context do
    {:ok, _} = User.mute(context.viewer, context.author)
    other = insert(:user)
    visible = Fixture.announce(context.booster, Fixture.note(other, :public))
    Fixture.announce(context.booster, context.post)
    assert [activity] = feed(context.viewer, %{limit: 1})
    assert activity.id == visible.id
  end

  test "a repost preserves separate envelope and action identities", context do
    rendered = StatusView.render("show.json", %{activity: context.boost, for: context.viewer})
    assert rendered.id == context.boost.id
    assert rendered.account.id == context.booster.id
    assert rendered.reblog.id == context.post.id
    assert rendered.reblog.account.id == context.author.id
  end

  test "viewer state and displayed counts belong to the original", context do
    data =
      Map.merge(context.post.object.data, %{
        "likes" => [context.viewer.ap_id],
        "like_count" => 7,
        "announcement_count" => 4
      })

    object = Repo.update!(Ecto.Changeset.change(context.post.object, data: data))

    rendered =
      StatusView.render("show.json", %{
        activity: %{context.boost | object: object},
        for: context.viewer
      })

    assert rendered.reblog.favourited
    assert rendered.reblog.favourites_count == 7
    assert rendered.reblog.reblogs_count == 4
  end
end

# End of boost_filter_parity_contract_test.exs.
