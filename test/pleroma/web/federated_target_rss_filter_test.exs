# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.FederatedTargetRssFilterTest do
  use Pleroma.DataCase

  alias Pleroma.Instances
  alias Pleroma.Instances.Instance
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.FederatedTarget

  import Pleroma.Factory

  test "lists and identifies only RSS sources when the RSS profile is requested" do
    local_user = insert(:user)

    rss_source =
      insert(:user,
        actor_type: "Service",
        local: false,
        nickname: "rss-example@news.example",
        ap_id: "https://news.example/feed.xml"
      )

    application_source =
      insert(:user,
        actor_type: "Application",
        local: false,
        nickname: "bot@example.org",
        ap_id: "https://example.org/users/bot"
      )

    {:ok, _, _} = User.follow(local_user, rss_source)
    {:ok, _, _} = User.follow(local_user, application_source)

    assert [listed_source] =
             FederatedTarget.list_sources(local_user, %{"source_profile" => "rss_feed"})

    assert listed_source.id == rss_source.id
    assert FederatedTarget.followed_rss_source_ap_ids(local_user) == [rss_source.ap_id]
  end

  test "an RSS fetch failure does not mark the host unavailable for ActivityPub" do
    feed_url = "https://news.example/feed.xml"

    source =
      insert(:user,
        actor_type: "Service",
        local: false,
        nickname: "rss-example@news.example",
        ap_id: feed_url
      )

    {:ok, _, _} = User.follow(insert(:user), source)
    assert {:ok, _} = Instances.record_success(feed_url, source: "test")

    Tesla.Mock.mock(fn %{method: :get} -> %Tesla.Env{status: 503, body: "Unavailable"} end)

    assert {:error, _reason} = FederatedTarget.ingest_rss_source_items(source, 20)

    instance = Repo.get_by!(Instance, host: "news.example")
    assert is_nil(instance.unreachable_since)
    assert instance.metadata.failure_count == 0
  end
end

# end of federated_target_rss_filter_test.exs
