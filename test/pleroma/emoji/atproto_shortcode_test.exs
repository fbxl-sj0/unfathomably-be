# Unfathomably BE
# ----------------
#
# File: test/pleroma/emoji/atproto_shortcode_test.exs
#
# Purpose:
#   Keep custom emoji shortcode validation aligned with federated formats.
#
# Responsibilities:
#   - accept WAFRN Bluemoji's plus and hyphen shortcode characters
#   - reject whitespace-separated values as a single emoji shortcode
#
# This file intentionally does NOT contact remote PDS servers or write data.

defmodule Pleroma.Emoji.AtProtoShortcodeTest do
  use ExUnit.Case, async: true

  alias Pleroma.Emoji

  test "accepts plus and hyphen characters in remote custom emoji shortcodes" do
    assert Emoji.is_custom_emoji?(":wafrn+blue-moji:")
  end

  test "does not treat whitespace-separated names as one custom emoji" do
    refute Emoji.is_custom_emoji?(":wafrn blue:")
  end
end

# end of test/pleroma/emoji/atproto_shortcode_test.exs
