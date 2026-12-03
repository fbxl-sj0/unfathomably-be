# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: backfill_test.exs
# Purpose: Verify cached card results and asynchronous preview backfills.
# Responsibilities: Exercise worker and status-renderer backfill boundaries.
# Does not make live requests to external preview providers.

defmodule Pleroma.Web.RichMedia.BackfillTest do
  use Pleroma.DataCase

  alias Pleroma.Tests.ObanHelpers
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.RichMedia.Backfill
  alias Pleroma.Web.RichMedia.Card

  import Mox
  import Pleroma.Factory

  setup do
    clear_config([:rich_media, :enabled], true)

    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Test.StaticConfig)
    Mox.stub_with(Pleroma.CachexMock, Pleroma.NullCache)

    :ok
  end

  test "sets a negative cache entry for an error" do
    url = "https://bad.example.com/"
    url_hash = Card.url_to_hash(url)

    Tesla.Mock.mock(fn %{url: ^url} -> :error end)

    Pleroma.CachexMock
    |> expect(:put, fn :rich_media_cache, ^url_hash, :error, expire: _ -> {:ok, true} end)

    Backfill.run(%{"url" => url})
  end

  test "sets a warm_cache entry" do
    url = "https://good.example.com/"
    url_hash = Card.url_to_hash(url)

    Tesla.Mock.mock(fn %{url: ^url} ->
      {:ok,
       %Tesla.Env{
         status: 200,
         body: "<head><meta name=\"twitter:title\" content=\"Cofe\"></head>"
       }}
    end)

    Pleroma.CachexMock
    |> expect(:put, fn :rich_media_cache,
                       ^url_hash,
                       %Pleroma.Web.RichMedia.Card{url_hash: ^url_hash} ->
      {:ok, true}
    end)

    Backfill.run(%{"url" => url})
  end

  test "streams out update when stream == true" do
    url = "https://example.com"
    user = insert(:user)

    Tesla.Mock.mock(fn %{url: ^url} ->
      {:ok,
       %Tesla.Env{
         status: 200,
         body: "<head><meta name=\"twitter:title\" content=\"Cofe\"></head>"
       }}
    end)

    {:ok, activity} = CommonAPI.post(user, %{status: "#cofe #{url}"})

    Pleroma.CachexMock
    |> expect(:put, fn :rich_media_cache, _, _ -> {:ok, true} end)

    Pleroma.Web.ActivityPub.ActivityPubMock
    |> expect(:stream_out, fn %Pleroma.Activity{id: id} ->
      assert id == activity.id
      :ok
    end)

    Backfill.run(%{"url" => url, "activity_id" => activity.id, "stream" => true})
  end

  test "does not stream out update when stream == false" do
    url = "https://example.com"
    user = insert(:user)

    Tesla.Mock.mock(fn %{url: ^url} ->
      {:ok,
       %Tesla.Env{
         status: 200,
         body: "<head><meta name=\"twitter:title\" content=\"Cofe\"></head>"
       }}
    end)

    {:ok, activity} = CommonAPI.post(user, %{status: "#cofe #{url}"})

    Pleroma.CachexMock
    |> expect(:put, fn :rich_media_cache, _, _ -> {:ok, true} end)

    Pleroma.Web.ActivityPub.ActivityPubMock
    |> expect(:stream_out, 0, fn _ -> :ok end)

    Backfill.run(%{"url" => url, "activity_id" => "#{activity.data["id"]}", "stream" => false})
  end

  test "reuses a card miss when rendering a status on an index page" do
    url = "https://example.com/uncached-preview"
    hash = Card.url_to_hash(url)
    user = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "Preview #{url}"})
    probe = make_ref()

    stub(Pleroma.CachexMock, :get, fn
      :rich_media_cache, ^hash ->
        send(self(), {probe, :card_lookup})
        {:ok, nil}

      cache, key ->
        Pleroma.NullCache.get(cache, key)
    end)

    assert [%{id: id}] =
             Pleroma.Web.MastodonAPI.StatusView.render("index.json", %{
               activities: [activity],
               as: :activity
             })

    assert id == activity.id
    assert_received {^probe, :card_lookup}
    refute_received {^probe, :card_lookup}
  end

  # Both status renderers schedule cache misses without publishing a stream
  # update. The original post's normal streaming remains enabled.
  test "does not stream out in MastoAPI StatusView index" do
    url = "https://example.com"
    user = insert(:user)

    Tesla.Mock.mock(fn %{url: ^url} ->
      {:ok,
       %Tesla.Env{
         status: 200,
         body: "<head><meta name=\"twitter:title\" content=\"Cofe\"></head>"
       }}
    end)

    # CommonAPI federation processing will stream out once as a new post
    Pleroma.Web.ActivityPub.ActivityPubMock
    |> expect(:stream_out, 1, fn _ -> :ok end)

    {:ok, activity} = CommonAPI.post(user, %{status: "#cofe #{url}"})
    ObanHelpers.perform_all()

    # Clear cache to force backfill below
    Pleroma.Activity.HTML.invalidate_cache_for(activity.id)
    Pleroma.Web.RichMedia.Card.delete(url)

    Pleroma.Web.MastodonAPI.StatusView.render("index.json", %{
      activities: [activity],
      as: :activity
    })

    ObanHelpers.perform_all()
  end

  test "does not stream out in MastoAPI StatusView show" do
    url = "https://example.com"
    user = insert(:user)

    Tesla.Mock.mock(fn %{url: ^url} ->
      {:ok,
       %Tesla.Env{
         status: 200,
         body: "<head><meta name=\"twitter:title\" content=\"Cofe\"></head>"
       }}
    end)

    # CommonAPI federation processing will stream out once as a new post
    Pleroma.Web.ActivityPub.ActivityPubMock
    |> expect(:stream_out, 1, fn _ -> :ok end)

    {:ok, activity} = CommonAPI.post(user, %{status: "#cofe #{url}"})
    ObanHelpers.perform_all()

    # Clear cache to force backfill below
    Pleroma.Activity.HTML.invalidate_cache_for(activity.id)
    Pleroma.Web.RichMedia.Card.delete(url)

    Pleroma.Web.MastodonAPI.StatusView.render("show.json", activity: activity)
    ObanHelpers.perform_all()
  end
end

# end of backfill_test.exs
