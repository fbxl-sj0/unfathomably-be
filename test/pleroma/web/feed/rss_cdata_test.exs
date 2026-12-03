# Project: Unfathomably
# File: rss_cdata_test.exs
# Purpose: Protect RSS content from terminating its enclosing CDATA section.
# Responsibilities: Verify rendered feed content preserves markup safely.
# This file intentionally does not contain feed rendering or XML parsing logic.

defmodule Pleroma.Web.Feed.RssCdataTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.Feed.FeedView

  test "splits user-controlled CDATA terminators without escaping feed HTML" do
    content = Phoenix.HTML.raw("<p>before]]>after</p>")

    assert Phoenix.HTML.safe_to_string(FeedView.rss_cdata(content)) ==
             "<p>before]]]]><![CDATA[>after</p>"
  end

  test "accepts the binary content supplied by RSS templates" do
    assert Phoenix.HTML.safe_to_string(FeedView.rss_cdata("<p>before]]>after</p>")) ==
             "<p>before]]]]><![CDATA[>after</p>"
  end
end

# end of rss_cdata_test.exs
