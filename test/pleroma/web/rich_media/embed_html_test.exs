# Unfathomably embed_html_test.exs
# Purpose: Verify structural player admission without trusting provider labels.
# Owns pure URL/markup cases; does not contact providers or prove browser DNS.
defmodule Pleroma.Web.RichMedia.EmbedHTMLTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.RichMedia.EmbedHTML
  alias Pleroma.Web.RichMedia.Parser.Card
  alias Pleroma.Web.RichMedia.Parser.Embed

  @source "https://video.example/embed/one"

  test "keeps a public player without sibling markup or inherited attributes" do
    html =
      ~s|<style>body{position:fixed}</style><div>overlay</div><iframe src="#{@source}" width="640" height="360" allowfullscreen style="position:fixed" onload="attack()" srcdoc="attack"></iframe><script>attack()</script>|

    clean = EmbedHTML.sanitize(html)
    assert {:ok, [{"iframe", attributes, []}]} = Floki.parse_fragment(clean)
    assert {"src", @source} in attributes
    assert {"sandbox", "allow-scripts"} in attributes
    assert {"referrerpolicy", "no-referrer"} in attributes
    assert {"width", "640"} in attributes
    assert {"height", "360"} in attributes
    refute clean =~ "attack"
    refute clean =~ "overlay"
    refute clean =~ "style"
  end

  test "a safe first frame cannot authorize any second frame" do
    for second <- [@source, "javascript:attack()"] do
      assert EmbedHTML.sanitize(
               ~s(<iframe src="#{@source}"></iframe><iframe src="#{second}"></iframe>)
             ) == ""
    end
  end

  for source <- [
        "javascript:alert(1)",
        "data:text/html,attack",
        "about:blank",
        "ftp://video.example/player",
        "https://viewer:secret@video.example/player",
        "https://video.example\\@evil.example/player",
        "https://video.example/\nplayer",
        "/relative",
        "",
        "http://localhost/player",
        "http://service.local/player",
        "http://127.0.0.1/player",
        "http://127.1/player",
        "http://2130706433/player",
        "http://0x7f000001/player",
        "http://0177.0.0.1/player",
        "http://192.168.1.1/player",
        "http://[::1]/player",
        "http://[::ffff:127.0.0.1]/player",
        "http://[64:ff9b::7f00:1]/player"
      ] do
    test "rejects unsafe source #{inspect(source)}" do
      assert EmbedHTML.sanitize(~s(<iframe src="#{unquote(source)}"></iframe>)) == ""
    end
  end

  test "keeps distributed provider origins and protocol-relative HTTPS players" do
    for source <- [
          @source,
          "https://another-peer.example/videos/embed/id",
          "http://8.8.8.8/player",
          "https://[2001:4860:4860::8888]/player"
        ] do
      assert EmbedHTML.sanitize(~s(<iframe src="#{source}"></iframe>)) != ""
    end

    assert EmbedHTML.sanitize(~s(<iframe src="//video.example/embed/one"></iframe>)) =~ @source
  end

  test "drops unsupported dimensions and rejects malformed input without raising" do
    clean =
      EmbedHTML.sanitize(~s(<iframe src="#{@source}" width="999999" height="oops"></iframe>))

    refute clean =~ "width"
    refute clean =~ "height"

    for value <- [nil, %{}, <<255>>, String.duplicate("x", 100_001)] do
      assert EmbedHTML.sanitize(value) == ""
    end
  end

  test "cached card HTML gets the same policy regardless of provider label" do
    embed = %Embed{
      url: "https://attacker.example/post",
      oembed: %{
        "type" => "video",
        "title" => "Video",
        "provider_name" => "YouTube",
        "html" => ~s|<iframe src="javascript:attack()"></iframe>|
      }
    }

    assert {:ok, %Card{type: "link", html: ""}} = Card.parse(embed)
    safe = put_in(embed.oembed["html"], ~s(<iframe src="#{@source}"></iframe><div>overlay</div>))
    assert {:ok, %Card{type: "video", html: clean}} = Card.parse(safe)
    assert clean =~ @source
    refute clean =~ "overlay"
  end
end

# end of embed_html_test.exs
