# Project: Unfathomably ActivityPub HTML safety
# File: extended_markup_test.exs
# Purpose: Preserve safe semantic formatting from federated posts.
# Responsibilities: Cover highlighting and definition-list sanitization.
# Excludes: Markdown parsing and MathML rendering.
defmodule Pleroma.HTML.ExtendedMarkupTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTML

  test "keeps semantic highlight and definition list tags but strips arbitrary attributes" do
    html =
      ~s|<dl onclick="run()"><dt style="color:red">Term</dt><dd lang="en" onmouseover="run()"><mark class="custom">Definition</mark></dd></dl>|

    assert HTML.filter_tags(html, Pleroma.HTML.Scrubber.Default) ==
             "<dl><dt>Term</dt><dd lang=\"en\"><mark>Definition</mark></dd></dl>"
  end
end

# end of extended_markup_test.exs
