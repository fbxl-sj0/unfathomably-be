# Unfathomably route preview tests
# ----------------------------------
#
# File: route_preview_test.exs
#
# Purpose:
#   Verify bounded, entity-safe GPX geometry extraction.
#
# Responsibilities:
#   - accept track and route points from namespaced GPX
#   - discard invalid coordinates
#   - enforce the public preview point limit
#   - reject entity-bearing and oversized documents
#
# This file intentionally does not make network requests.

defmodule Pleroma.Web.ActivityPub.RoutePreviewTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.RoutePreview

  test "extracts valid track and route points" do
    body = """
    <?xml version="1.0"?>
    <gpx xmlns="http://www.topografix.com/GPX/1/1">
      <trk><trkseg>
        <trkpt lat="43.6532" lon="-79.3832" />
        <trkpt lat="999" lon="-79.4" />
      </trkseg></trk>
      <rte><rtept lat="43.7" lon="-79.5" /></rte>
    </gpx>
    """

    assert {:ok,
            %{
              path: [[43.6532, -79.3832], [43.7, -79.5]],
              point_count: 2,
              truncated: false
            }} = RoutePreview.parse_gpx(body)
  end

  test "caps a preview at two thousand valid points" do
    points =
      1..2_001
      |> Enum.map_join(fn index ->
        latitude = 40 + rem(index, 100) / 1_000
        longitude = -70 - rem(index, 100) / 1_000
        ~s(<trkpt lat="#{latitude}" lon="#{longitude}" />)
      end)

    assert {:ok, %{point_count: 2_000, truncated: true, path: path}} =
             RoutePreview.parse_gpx("<gpx><trk><trkseg>#{points}</trkseg></trk></gpx>")

    assert length(path) == 2_000
  end

  test "rejects entity-bearing and oversized GPX" do
    entity = """
    <!DOCTYPE gpx [<!ENTITY sample "43.0">]>
    <gpx><trk><trkseg><trkpt lat="&sample;" lon="-79.0" /></trkseg></trk></gpx>
    """

    assert {:error, :invalid_gpx} = RoutePreview.parse_gpx(entity)
    assert {:error, :invalid_gpx} = RoutePreview.parse_gpx(:binary.copy("x", 2_097_153))
  end
end

# end of route_preview_test.exs
