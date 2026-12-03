# Unfathomably token_code_boundary_test.exs
# Test bounded legacy authorization-code decoding, not client authentication.
defmodule Pleroma.Web.OAuth.TokenCodeBoundaryTest do
  use ExUnit.Case, async: true
  alias Pleroma.Web.OAuth.Token.Utils

  test "retains padded, unpadded and double-encoded legacy codes" do
    expected = Base.url_encode64("grant", padding: false)

    for code <- [
          expected,
          Base.url_encode64("grant"),
          URI.encode_www_form(Base.url_encode64("grant"))
        ] do
      assert Utils.fix_padding(code) == expected
    end
  end

  for {name, value} <- [
        {"null", nil},
        {"array", []},
        {"map", %{}},
        {"integer", 1},
        {"empty", ""},
        {"bad base64", "!"},
        {"bad escape", "%xx"},
        {"nul", <<0>>},
        {"bad utf8", <<255>>},
        {"oversized", String.duplicate("a", 8_193)}
      ] do
    @value value
    test "invalid #{name} code is a normal miss" do
      assert Utils.fix_padding(@value) == nil
    end
  end

  test "invalid lookup inputs are rejected before the database boundary" do
    for value <- [
          nil,
          [],
          %{},
          1,
          "",
          "with space",
          "with\nnewline",
          <<0>>,
          <<255>>,
          String.duplicate("a", 8_193)
        ] do
      refute Utils.valid_token_value?(value)
    end

    assert Utils.valid_token_value?(Base.url_encode64("token"))
  end
end

# end of token_code_boundary_test.exs
