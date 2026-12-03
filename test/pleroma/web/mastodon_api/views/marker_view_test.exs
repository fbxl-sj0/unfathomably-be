# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.MarkerViewTest do
  use Pleroma.DataCase, async: true
  alias Pleroma.Web.MastodonAPI.MarkerView
  import Pleroma.Factory

  test "returns markers" do
    marker1 = insert(:marker, timeline: "notifications", last_read_id: "17", unread_count: 5)
    marker2 = insert(:marker, timeline: "home", last_read_id: "42")

    rendered = MarkerView.render("markers.json", %{markers: [marker1, marker2]})

    assert rendered == %{
             "home" => %{
               last_read_id: "42",
               updated_at:
                 marker2.updated_at
                 |> DateTime.from_naive!("Etc/UTC")
                 |> DateTime.to_iso8601(),
               version: 0,
               pleroma: %{unread_count: 0}
             },
             "notifications" => %{
               last_read_id: "17",
               updated_at:
                 marker1.updated_at
                 |> DateTime.from_naive!("Etc/UTC")
                 |> DateTime.to_iso8601(),
               version: 0,
               pleroma: %{unread_count: 5}
             }
           }

    assert String.ends_with?(rendered["home"].updated_at, "Z")
    assert String.ends_with?(rendered["notifications"].updated_at, "Z")
  end
end
