# Project: Unfathomably BE
# File: attachment_limit_test.exs
# Purpose: Keep remote ActivityPub attachment normalization bounded.
# Responsibilities: Verify that oversized attachment arrays retain only the configured prefix.
# This file intentionally does not test media downloads or API rendering.

defmodule Pleroma.Web.ActivityPub.Transmogrifier.AttachmentLimitTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.Transmogrifier

  @max_remote_attachments 100

  test "limits the number of remote attachment candidates normalized" do
    attachments =
      Enum.map(1..(@max_remote_attachments + 1), fn index ->
        %{
          "type" => "Document",
          "mediaType" => "image/jpeg",
          "url" => "https://media.example/#{index}.jpg"
        }
      end)

    normalized = Transmogrifier.fix_attachments(%{"attachment" => attachments})

    assert length(normalized["attachment"]) == @max_remote_attachments
  end

  test "normalizes a bare HTTP attachment URL" do
    url = "https://media.example/inline.jpg"

    assert [
             %{"type" => "Document", "url" => [%{"href" => ^url, "type" => "Link"}]}
           ] =
             Transmogrifier.fix_attachments(%{"attachment" => url})
             |> Map.fetch!("attachment")
  end

  test "drops a bare non-HTTP attachment URL" do
    assert %{"attachment" => []} =
             Transmogrifier.fix_attachments(%{"attachment" => "javascript:alert(1)"})
  end
end

# end of attachment_limit_test.exs
