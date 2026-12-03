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
              path: [[43.6532, -79.3832]],
              paths: [[[43.6532, -79.3832]], [[43.7, -79.5]]],
              point_count: 1,
              total_point_count: 2,
              truncated: false
            }} = RoutePreview.parse_gpx(body)
  end

  test "samples a long trail across its full route within two thousand points" do
    points =
      0..4_000
      |> Enum.map_join(fn index ->
        latitude = index / 1_000
        longitude = -index / 1_000
        ~s(<trkpt lat="#{latitude}" lon="#{longitude}" />)
      end)

    assert {:ok, %{point_count: 2_000, truncated: true, path: path}} =
             RoutePreview.parse_gpx("<gpx><trk><trkseg>#{points}</trkseg></trk></gpx>")

    assert length(path) == 2_000
    assert hd(path) == [0.0, 0.0]
    assert List.last(path) == [4.0, -4.0]
    assert Enum.any?(path, fn [latitude, _longitude] -> latitude > 3.5 end)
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

defmodule Pleroma.Web.ActivityPub.RoutePreviewSegmentsTest do
  use ExUnit.Case, async: true

  test "keeps GPX track segments and routes as separate paths" do
    gpx = """
    <gpx xmlns="http://www.topografix.com/GPX/1/1">
      <trk>
        <trkseg>
          <trkpt lat="43" lon="-79" />
          <trkpt lat="44" lon="-80" />
        </trkseg>
        <trkseg>
          <trkpt lat="45" lon="-81" />
          <trkpt lat="46" lon="-82" />
        </trkseg>
      </trk>
      <rte>
        <rtept lat="47" lon="-83" />
        <rtept lat="48" lon="-84" />
      </rte>
    </gpx>
    """

    assert {:ok, preview} = Pleroma.Web.ActivityPub.RoutePreview.parse_gpx(gpx)
    assert preview.path == [[43.0, -79.0], [44.0, -80.0]]

    assert preview.paths == [
             [[43.0, -79.0], [44.0, -80.0]],
             [[45.0, -81.0], [46.0, -82.0]],
             [[47.0, -83.0], [48.0, -84.0]]
           ]

    assert preview.point_count == 2
    assert preview.total_point_count == 6
    refute preview.truncated
  end
end

# end of route_preview_test.exs
