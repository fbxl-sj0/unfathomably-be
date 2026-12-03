# Unfathomably BE: optional_attachment_isolation_test.exs
# Verify bounded optional media isolation without weakening Note validation.
# This file does not publish activities or qualify signature verification.
defmodule Pleroma.OptionalAttachmentIsolationTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.ObjectValidators.ArticleNotePageValidator
  alias Pleroma.Web.ActivityPub.Utils

  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    user = insert(:user)

    note = %{
      "id" => Utils.generate_activity_id(),
      "type" => "Note",
      "actor" => user.ap_id,
      "to" => [user.follower_address],
      "cc" => [],
      "content" => "Optional media must not replace actor validation.",
      "context" => "xxx",
      "summary" => ""
    }

    %{note: note}
  end

  test "malformed optional URLs do not discard valid media siblings", %{note: note} do
    assert ArticleNotePageValidator.cast_and_validate(note).valid?
    attachments = [media("first"), %{media("bad") | "url" => "not a URL"}, media("last")]

    changeset =
      ArticleNotePageValidator.cast_and_validate(Map.put(note, "attachment", attachments))

    assert changeset.valid?
    assert attachment_urls(changeset) == [media("first")["url"], media("last")["url"]]
  end

  test "malformed optional dimensions do not discard valid media siblings", %{note: note} do
    attachments = [
      media("first"),
      Map.put(media("bad"), "width", "not an integer"),
      media("last")
    ]

    changeset =
      ArticleNotePageValidator.cast_and_validate(Map.put(note, "attachment", attachments))

    assert changeset.valid?
    assert length(changeset.changes.attachment) == 2
  end

  test "optional media does not make a missing actor valid", %{note: note} do
    changeset =
      note
      |> Map.put("actor", nil)
      |> Map.put("attachment", [media("first")])
      |> ArticleNotePageValidator.cast_and_validate()

    refute changeset.valid?
  end

  test "invalid entries cannot consume the retained-media limit", %{note: note} do
    clear_config([:instance, :remote_media_attachment_limit], 1)

    attachments = [
      %{media("bad") | "url" => "javascript:alert(1)"},
      media("first"),
      media("last")
    ]

    changeset =
      ArticleNotePageValidator.cast_and_validate(Map.put(note, "attachment", attachments))

    assert changeset.valid?
    assert attachment_urls(changeset) == [media("first")["url"]]
    assert changeset.changes.content =~ media("last")["url"]
    refute changeset.changes.content =~ "javascript:"
  end

  test "an uninspected tail has an explicit omission notice", %{note: note} do
    clear_config([:instance, :remote_media_attachment_limit], 1)
    invalid = %{media("bad") | "url" => "not a URL"}
    attachments = [media("first")] ++ List.duplicate(invalid, 32) ++ [media("outside-budget")]

    changeset =
      ArticleNotePageValidator.cast_and_validate(Map.put(note, "attachment", attachments))

    assert changeset.valid?
    assert attachment_urls(changeset) == [media("first")["url"]]
    assert changeset.changes.content =~ "Additional attachments omitted."
    refute changeset.changes.content =~ "outside-budget"
  end

  test "all malformed optional media can be removed without removing the Note", %{note: note} do
    changeset =
      ArticleNotePageValidator.cast_and_validate(
        Map.put(note, "attachment", [%{media("bad") | "url" => "not a URL"}])
      )

    assert changeset.valid?
    assert Map.get(changeset.changes, :attachment, []) == []
  end

  test "overflow links do not expose URL credentials", %{note: note} do
    clear_config([:instance, :remote_media_attachment_limit], 1)
    overflow = Map.put(media("overflow"), "href", "https://user:password@media.example/private")

    changeset =
      ArticleNotePageValidator.cast_and_validate(
        Map.put(note, "attachment", [media("first"), overflow])
      )

    assert changeset.valid?
    refute changeset.changes.content =~ "user:password"
    assert changeset.changes.content =~ media("overflow")["url"]
  end

  defp attachment_urls(changeset) do
    Enum.map(changeset.changes.attachment, fn attachment ->
      hd(attachment.changes.url).changes.href
    end)
  end

  defp media(label) do
    %{
      "type" => "Document",
      "mediaType" => "image/png",
      "url" => "https://media.example/#{label}.png"
    }
  end
end

# end of optional_attachment_isolation_test.exs
