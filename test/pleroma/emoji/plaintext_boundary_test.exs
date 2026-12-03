# Unfathomably BE: plaintext_boundary_test.exs
# Purpose: Exercise plaintext names and generated emoji attribute boundaries.
# Responsibilities: Literal text, nil values, emoji preservation and quoted URLs.
# Does not fetch remote media or replace application HTML-policy tests.

defmodule Pleroma.Emoji.PlaintextBoundaryTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Emoji
  alias Pleroma.Emoji.Formatter

  setup do
    clear_config([:media_proxy, :enabled], false)
    :ok
  end

  test "plaintext markup never becomes an element" do
    name = ~s|<img src=x onerror="alert(1)"> Alice <strong>reader</strong>|
    html = Formatter.emojify_text(name, %{})
    assert Floki.text(Floki.parse_fragment!(html)) == name
    assert Floki.find(Floki.parse_fragment!(html), "img, strong") == []
  end

  test "plaintext entities remain literal rather than decoding twice" do
    name = "Alice &amp; <b>Bob</b>"
    html = Formatter.emojify_text(name, %{})
    assert Floki.text(Floki.parse_fragment!(html)) == name
  end

  test "nil display names render as empty text" do
    assert Formatter.emojify_text(nil, %{}) == ""
  end

  test "nil emoji metadata cannot bypass plaintext escaping" do
    name = ~s|<img src=x onerror="alert(1)">|
    html = Formatter.emojify_text(name, nil)
    assert Floki.text(Floki.parse_fragment!(html)) == name
    assert Floki.find(Floki.parse_fragment!(html), "img") == []
  end

  test "trusted emoji survives beside literal name markup" do
    html =
      Formatter.emojify_text("Alice <b>reader</b> :scope:", %{
        "scope" => "https://cdn.example.test/scope.png"
      })

    nodes = Floki.parse_fragment!(html)
    assert Floki.attribute(Floki.find(nodes, "img.emoji"), "alt") == ["scope"]
    assert Floki.text(nodes) == "Alice <b>reader</b> "
  end

  test "quoted emoji codes cannot create new attributes" do
    code = ~s|scope' onerror='alert(1)|
    html = Formatter.emojify(":#{code}:", %{code => "https://cdn.example.test/scope.png"})
    [image] = Floki.find(Floki.parse_fragment!(html), "img.emoji")
    assert Floki.attribute([image], "alt") == [code]
    assert Floki.attribute([image], "title") == [code]
    assert Floki.attribute([image], "onerror") == []
  end

  test "quoted emoji URLs remain one literal source attribute" do
    url = ~s|https://cdn.example.test/scope.png?name='quoted'&other="value"|
    html = Formatter.emojify(":scope:", %{"scope" => url})
    [image] = Floki.find(Floki.parse_fragment!(html), "img.emoji")
    assert Floki.attribute([image], "src") == [url]
    assert Floki.attribute([image], "other") == []
    assert Floki.attribute([image], "onerror") == []
  end

  test "local emoji structs use raw code and media URL exactly once" do
    code = ~s|scope' onerror='alert(1)|
    url = ~s|https://cdn.example.test/scope.png?name='quoted'&other="value"&entity=&amp;|
    emoji = Emoji.build({code, url})
    html = Formatter.emojify(":#{code}:", [{code, emoji}])
    [image] = Floki.find(Floki.parse_fragment!(html), "img.emoji")

    assert Floki.attribute([image], "alt") == [code]
    assert Floki.attribute([image], "title") == [code]
    assert Floki.attribute([image], "src") == [url]
    assert Floki.attribute([image], "onerror") == []
    assert Floki.attribute([image], "other") == []
  end

  test "escaped emoji shortcodes in plaintext names preserve literal attribute values" do
    code = ~s|scope' onerror='alert(1)|

    html =
      Formatter.emojify_text("Reader :#{code}: & literal", %{
        code => "https://cdn.example.test/scope.png"
      })

    nodes = Floki.parse_fragment!(html)
    [image] = Floki.find(nodes, "img.emoji")
    assert Floki.attribute([image], "alt") == [code]
    assert Floki.attribute([image], "onerror") == []
    assert Floki.text(nodes) == "Reader  & literal"
  end

  test "escaped emoji shortcodes in sanitized HTML retain literal attributes" do
    code = ~s|scope' onerror='alert(1)|
    escaped_code = code |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()

    html =
      Formatter.emojify("<p>:#{escaped_code}:</p>", %{
        code => "https://cdn.example.test/scope.png"
      })

    nodes = Floki.parse_fragment!(html)
    [image] = Floki.find(nodes, "p img.emoji")
    assert Floki.attribute([image], "alt") == [code]
    assert Floki.attribute([image], "title") == [code]
    assert Floki.attribute([image], "onerror") == []
  end

  test "malformed emoji entries do not crash or render partial markup" do
    file = "https://cdn.example.test/scope.png"

    entries = [
      {"scope", nil},
      {"scope", 12},
      {nil, file},
      {"scope", %Emoji{safe_code: "scope", safe_file: file}},
      {<<255>>, file},
      {"scope", <<255>>},
      {"", file},
      {"scope", ""},
      :invalid
    ]

    assert Formatter.emojify("keep :scope:", entries) == "keep :scope:"
  end
end

# end of plaintext_boundary_test.exs
