# Project: Unfathomably BE
# --------------------------------
#
# File: test/pleroma/web/metadata/remote_description_test.exs
#
# Purpose:
#   Keep remote-derived metadata summaries free of presentation-only markup.
#
# Responsibilities:
#   - verify the plain-text conversion keeps useful text
#   - exclude script and style contents from the resulting summary
#
# This file intentionally does not test HTML rendering or browser execution.

defmodule Pleroma.Web.Metadata.RemoteDescriptionTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTML

  test "plain text summaries omit script and style contents" do
    summary =
      HTML.strip_non_content(
        "<p>A useful description</p><script>secret()</script><style>.hidden {}</style>"
      )

    assert summary == "A useful description"
  end
end

# end of test/pleroma/web/metadata/remote_description_test.exs
