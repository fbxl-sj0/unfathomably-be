# Unfathomably o_embed_discovery_boundary_test.exs
# Purpose: Preserve player discovery without admitting arbitrary remote HTML.
# Owns metadata transport stubs, not provider network or playback qualification.
defmodule Pleroma.Web.RichMedia.Parsers.OEmbedDiscoveryBoundaryTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.HTTP
  alias Pleroma.HTTP.AdapterHelper
  alias Pleroma.Web.RichMedia.Helpers
  alias Pleroma.Web.RichMedia.Parsers.OEmbed

  @endpoint "https://example.com/oembed"

  test "discovery preserves the player instead of using the ordinary post scrubber" do
    data = %{
      "type" => "video",
      "title" => "Player",
      "html" =>
        ~s|<iframe src="https://video.example/embed/id"></iframe><script>attack()</script><div>overlay</div>|
    }

    result = parse(data)
    assert result["html"] =~ "https://video.example/embed/id"
    refute result["html"] =~ "<script"
    refute result["html"] =~ "overlay"
  end

  test "discovery applies the preview HTTPS policy before any request" do
    with_mock HTTP, [:passthrough],
      head: fn _, _, _ -> flunk("unexpected oEmbed HEAD") end,
      get: fn _, _, _ -> flunk("unexpected oEmbed GET") end do
      html = document("http://example.com/oembed")
      assert OEmbed.parse(html, %{}) == %{}
    end
  end

  for type <- ["link", "photo"] do
    test "#{type} discovery does not require player HTML" do
      data = %{
        "type" => unquote(type),
        "title" => "Ordinary metadata",
        "url" => "https://provider.example/image.jpg"
      }

      result = parse(data)
      assert result["type"] == unquote(type)
      assert result["title"] == "Ordinary metadata"
      assert result["html"] == ""
    end
  end

  test "invalid players retain metadata but no executable markup" do
    result =
      parse(%{
        "type" => "rich",
        "title" => "Unsafe player",
        "html" => ~s(<iframe src="data:text/html,attack"></iframe>)
      })

    assert result["title"] == "Unsafe player"
    assert result["html"] == ""
  end

  for can_stream <- [true, false] do
    test "discovered JSON is accepted only on the oEmbed path (streaming: #{can_stream})" do
      json = Jason.encode!(%{"type" => "link", "title" => "Provider title"})
      headers = [{"content-type", "application/json; charset=utf-8"}]
      can_stream = unquote(can_stream)
      body = if can_stream, do: [json], else: json

      with_mocks [
        {AdapterHelper, [:passthrough], can_stream?: fn -> can_stream end},
        {HTTP, [:passthrough],
         head: fn @endpoint, _, _ -> {:ok, %Tesla.Env{status: 200, headers: headers}} end,
         get: fn @endpoint, _, options ->
           assert options[:public_only]
           {:ok, %Tesla.Env{status: 200, headers: headers, body: body}}
         end}
      ] do
        assert %{"title" => "Provider title"} = OEmbed.parse(document(), %{})
        assert {:error, :content_type} = Helpers.rich_media_get(@endpoint)
      end
    end
  end

  defp parse(data) do
    with_mock Helpers, [:passthrough],
      oembed_get: fn @endpoint -> {:ok, Jason.encode!(data)} end do
      OEmbed.parse(document(), %{})
    end
  end

  defp document(endpoint \\ @endpoint) do
    Floki.parse_document!(
      ~s(<html><head><link type="application/json+oembed" href="#{endpoint}"></head></html>)
    )
  end
end

# end of o_embed_discovery_boundary_test.exs
