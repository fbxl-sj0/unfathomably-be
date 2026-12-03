# Project: Unfathomably media proxy
# File: jpegxl_preview_test.exs
# Purpose: Verify JPEG XL MIME recognition and browser-compatible previews.
# Responsibilities: Exercise uploads, RSS enclosures and remote preview delivery.
# Excludes: Production media writes and browser-specific JPEG XL decoding.

defmodule Pleroma.Web.MediaProxy.JPEGXLPreviewTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Web.MediaProxy
  alias Plug.Conn

  setup do
    clear_config([:media_proxy, :enabled], true)

    clear_config([:media_proxy, :internal_base_url], MediaProxy.base_url())

    clear_config([:media_preview_proxy],
      enabled: true,
      min_content_length: 0,
      image_quality: 85,
      thumbnail_max_width: 40,
      thumbnail_max_height: 40
    )

    clear_config([Pleroma.Web.Endpoint, :secret_key_base], "00000000000")

    :ok
  end

  test "sniffs JPEG XL bytes and maps the filename extension to its MIME type" do
    image = File.read!("test/fixtures/image.jxl")

    assert {:ok, %{mime_type: "image/jxl"}} =
             Majic.perform({:bytes, image}, pool: Pleroma.MajicPool)

    assert MIME.from_path("image.jxl") == "image/jxl"
    assert MIME.extensions("image/jxl") == ["jxl"]
  end

  test "creates a JPEG preview for an image/jxl remote attachment", %{conn: conn} do
    media_url = "https://media.example/#{Ecto.UUID.generate()}.jxl"

    response = jpegxl_preview(conn, media_url, "image/jxl")

    assert response.status == 200
    assert Conn.get_resp_header(response, "content-type") == ["image/jpeg"]
    assert <<255, 216, _::binary>> = response.resp_body
  end

  test "recognizes a .jxl filename when the remote server reports generic MIME", %{conn: conn} do
    media_url = "https://media.example/#{Ecto.UUID.generate()}.jxl?download=1"

    response = jpegxl_preview(conn, media_url, "application/octet-stream; charset=binary")

    assert response.status == 200
    assert Conn.get_resp_header(response, "content-type") == ["image/jpeg"]
    assert <<255, 216, _::binary>> = response.resp_body
  end

  test "falls back to the signed media proxy for malformed JPEG XL input", %{conn: conn} do
    media_url = "https://media.example/#{Ecto.UUID.generate()}.jxl"

    response = jpegxl_preview(conn, media_url, "image/jxl", "not a JPEG XL image")

    assert response.status == 301
    assert Conn.get_resp_header(response, "location") == [MediaProxy.url(media_url)]
  end

  test "imports an extension-only JPEG XL RSS enclosure as an image attachment" do
    feed_url = "https://rss.example/#{Ecto.UUID.generate()}.xml"
    item_url = String.replace_suffix(feed_url, ".xml", "/first-post")
    item_id = feed_url <> "#jxl-item"
    media_url = "https://cdn.example/photo.jxl?download=1"

    source =
      insert(:user,
        actor_type: "Service",
        local: false,
        nickname: "rss-#{Ecto.UUID.generate()}@rss.example",
        ap_id: feed_url,
        name: "JXL feed"
      )

    feed_body = """
    <?xml version="1.0" encoding="utf-8"?>
    <rss version="2.0">
      <channel>
        <title>JXL feed</title>
        <item>
          <title>JPEG XL enclosure</title>
          <link>#{item_url}</link>
          <guid>#{item_id}</guid>
          <description>A JPEG XL feed item.</description>
          <enclosure url="#{media_url}" length="28" />
        </item>
      </channel>
    </rss>
    """

    Tesla.Mock.mock(fn %{method: :get, url: ^feed_url} ->
      %Tesla.Env{status: 200, body: feed_body}
    end)

    assert {:ok, %{items: [_item]}} = FederatedTarget.ingest_rss_source_items(source, 20)

    activity = Activity.get_by_ap_id_with_object(item_id <> "/activity")

    assert [
             %{
               "type" => "Image",
               "url" => [
                 %{
                   "href" => ^media_url,
                   "mediaType" => "image/jxl",
                   "type" => "Link"
                 }
               ]
             }
           ] = activity.object.data["attachment"]
  end

  defp jpegxl_preview(conn, media_url, content_type) do
    jpegxl_preview(
      conn,
      media_url,
      content_type,
      File.read!("test/fixtures/image.jxl")
    )
  end

  defp jpegxl_preview(conn, media_url, content_type, image) do
    media_proxy_url = MediaProxy.internal_url(media_url)
    preview_url = MediaProxy.encode_preview_url(media_url)

    Tesla.Mock.mock(fn
      %{method: "HEAD", url: ^media_proxy_url} ->
        %Tesla.Env{status: 200, body: "", headers: [{"content-type", content_type}]}

      %{method: :get, url: ^media_proxy_url} ->
        %Tesla.Env{status: 200, body: image}
    end)

    get(conn, preview_url)
  end
end

# end of jpegxl_preview_test.exs
