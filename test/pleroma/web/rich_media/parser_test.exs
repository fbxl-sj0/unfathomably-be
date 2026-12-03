# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Unfathomably rich media parser tests
# File: parser_test.exs
# Exercises the configured parser pipeline using local provider responses.
# Provider network availability is outside these tests.

defmodule Pleroma.Web.RichMedia.ParserTest do
  use Pleroma.DataCase

  alias Pleroma.Web.RichMedia.Parser
  alias Pleroma.Web.RichMedia.Parsers.OEmbed

  import ExUnit.CaptureLog
  import Tesla.Mock

  setup do
    mock_global(fn env -> apply(HttpRequestMock, :request, [env]) end)
  end

  setup_all do: clear_config([:rich_media, :enabled], true)

  test "returns error when no metadata present" do
    assert {:error, _} = Parser.parse("https://example.com/empty")
  end

  test "uses ordinary HTML description metadata when social tags are absent" do
    assert Parser.parse("https://example.com/non-ogp") ==
             {:ok,
              %{
                "description" =>
                  "BlueAngelLove's webcam homepage on MyFreeCams.com - your #1 adult webcam community",
                "title" => "BlueAngelLove's Homepage on MyFreeCams.com",
                "url" => "https://example.com/non-ogp"
              }}
  end

  test "parses ogp" do
    assert Parser.parse("https://example.com/ogp") ==
             {:ok,
              %{
                "image" => "http://ia.media-imdb.com/images/rock.jpg",
                "title" => "The Rock",
                "description" =>
                  "Directed by Michael Bay. With Sean Connery, Nicolas Cage, Ed Harris, John Spencer.",
                "type" => "video.movie",
                "url" => "https://example.com/ogp"
              }}
  end

  test "drops NUL bytes from fetched HTML before parsing a preview" do
    assert {:ok, parsed} = Parser.parse("https://example.com/ogp-nul")
    assert parsed["title"] == "The Rock"
    assert String.starts_with?(parsed["description"], "Directed by Michael Bay")
  end

  test "falls back to <title> when ogp:title is missing" do
    assert Parser.parse("https://example.com/ogp-missing-title") ==
             {:ok,
              %{
                "image" => "http://ia.media-imdb.com/images/rock.jpg",
                "title" => "The Rock (1996)",
                "description" =>
                  "Directed by Michael Bay. With Sean Connery, Nicolas Cage, Ed Harris, John Spencer.",
                "type" => "video.movie",
                "url" => "https://example.com/ogp-missing-title"
              }}
  end

  test "parses twitter card" do
    assert Parser.parse("https://example.com/twitter-card") ==
             {:ok,
              %{
                "card" => "summary",
                "image" => "https://farm6.staticflickr.com/5510/14338202952_93595258ff_z.jpg",
                "title" => "Small Island Developing States Photo Submission",
                "description" => "View the album on Flickr.",
                "url" => "https://example.com/twitter-card"
              }}
  end

  test "truncates title and description fields" do
    {:ok, parsed} = Parser.parse("https://instagram.com/longtext")

    assert String.length(parsed["title"]) == 120
    assert String.length(parsed["description"]) == 200
  end

  test "parses photo OEmbed metadata and removes unsupported embed HTML" do
    assert Parser.parse("https://example.com/oembed") ==
             {:ok,
              %{
                "author_name" => "\u202E\u202D\u202Cbees\u202C",
                "author_url" => "https://www.flickr.com/photos/bees/",
                "cache_age" => 3600,
                "height" => 768,
                "html" => "",
                "provider_name" => "Flickr",
                "provider_url" => "https://www.flickr.com/",
                "thumbnail_height" => 150,
                "thumbnail_url" =>
                  "https://farm4.staticflickr.com/3040/2362225867_4a87ab8baf_q.jpg",
                "thumbnail_width" => 150,
                "title" => "Bacon Lollys",
                "type" => "photo",
                "url" => "https://example.com/oembed",
                "version" => "1.0",
                "width" => 1024
              }}
  end

  test "rejects invalid OGP data" do
    assert {:error, _} = Parser.parse("https://example.com/malformed")
  end

  test "looks up supported YouTube URLs by video ID and preserves the original card URL" do
    watch = "https://www.youtube.com/watch?v=jNQXAC9IVRw&t=10"
    short = "https://youtu.be/jNQXAC9IVRw"
    query = URI.encode_query(url: "https://www.youtube.com/watch?v=jNQXAC9IVRw", format: "json")
    endpoint = "https://www.youtube.com/oembed?" <> query
    headers = [{"content-type", "application/json"}]

    mock_global(fn
      %{method: :head, url: ^endpoint} ->
        {:ok, %Tesla.Env{status: 200, headers: headers}}

      %{method: :get, url: ^endpoint} ->
        body = Jason.encode!(%{"title" => "Zoo visit", "type" => "link"})
        {:ok, %Tesla.Env{status: 200, headers: headers, body: body}}
    end)

    for original <- [watch, short] do
      assert {:ok, %{"title" => "Zoo visit", "url" => ^original}} = Parser.parse(original)
    end
  end

  test "uses page metadata when the provider is unavailable or its parser is disabled" do
    page = "https://www.youtube.com/watch?v=jNQXAC9IVRw"
    html = ~s(<html><head><meta property="og:title" content="From the page"></head></html>)

    mock_global(fn
      %{method: :head, url: ^page} -> {:ok, %Tesla.Env{status: 200}}
      %{method: :get, url: ^page} -> {:ok, %Tesla.Env{status: 200, body: html}}
      %{method: :head} -> {:ok, %Tesla.Env{status: 404}}
    end)

    assert {:ok, %{"title" => "From the page"}} = Parser.parse(page)

    parsers = Pleroma.Config.get([:rich_media, :parsers])
    clear_config([:rich_media, :parsers], List.delete(parsers, OEmbed))

    mock_global(fn
      %{method: :head, url: ^page} -> {:ok, %Tesla.Env{status: 200}}
      %{method: :get, url: ^page} -> {:ok, %Tesla.Env{status: 200, body: html}}
    end)

    assert {:ok, %{"title" => "From the page"}} = Parser.parse(page)
  end

  test "returns error if getting page was not successful" do
    capture_log(fn ->
      assert {:error, :get} = Parser.parse("https://example.com/error")
    end)
  end

  test "does a HEAD request to check if the body is too large" do
    assert {:error, :body_too_large} = Parser.parse("https://example.com/huge-page")
  end

  test "does a HEAD request to check if the body is html" do
    assert {:error, :content_type} = Parser.parse("https://example.com/pdf-file")
  end

  test "refuses to crawl incomplete URLs" do
    url = "example.com/ogp"
    assert {:error, :validate} == Parser.parse(url)
  end

  test "refuses to crawl malformed URLs" do
    url = "example.com[]/ogp"
    assert {:error, :validate} == Parser.parse(url)
  end

  test "refuses to crawl URLs of private network from posts" do
    [
      "http://127.0.0.1:4000/notice/9kCP7VNyPJXFOXDrgO",
      "https://10.111.10.1/notice/9kCP7V",
      "https://172.16.32.40/notice/9kCP7V",
      "https://192.168.10.40/notice/9kCP7V",
      "https://pleroma.local/notice/9kCP7V"
    ]
    |> Enum.each(fn url ->
      assert {:error, :validate} == Parser.parse(url)
    end)
  end

  test "returns error when disabled" do
    clear_config([:rich_media, :enabled], false)

    assert match?({:error, :rich_media_disabled}, Parser.parse("https://example.com/ogp"))
  end
end

# end of test/pleroma/web/rich_media/parser_test.exs
