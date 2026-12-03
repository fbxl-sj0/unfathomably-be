# Unfathomably: native source attachment previews
# File: federated_target_attachment_preview_test.exs
# Purpose: Exercise actual outbox preview projection for document attachments.
# Responsibilities: Playable URL shapes, metadata and unsafe URL rejection.
# Does not fetch media bytes or test browser playback.

defmodule Pleroma.Web.FederatedTargetAttachmentPreviewTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Web.FederatedTarget

  import Pleroma.Factory

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    :ok
  end

  defp preview(attachment, extra \\ %{}) do
    source =
      insert(:user,
        local: false,
        actor_type: "Application",
        ap_id: "https://attachment-preview.example/actor/" <> Ecto.UUID.generate(),
        outbox_address: "https://attachment-preview.example/outbox"
      )

    item =
      Map.merge(
        %{
          "id" => "https://attachment-preview.example/unavailable",
          "type" => "Audio",
          "name" => "Attachment episode",
          "to" => ["https://www.w3.org/ns/activitystreams#Public"],
          "attachment" => [attachment]
        },
        extra
      )

    Tesla.Mock.mock(fn
      %{method: :get, url: "https://attachment-preview.example/outbox"} ->
        %Tesla.Env{
          status: 200,
          headers: [{"content-type", "application/activity+json"}],
          body:
            Jason.encode!(%{
              "id" => source.outbox_address,
              "type" => "OrderedCollection",
              "orderedItems" => [item]
            })
        }

      _ ->
        {:error, :not_found}
    end)

    assert {:ok, %{items: [rendered]}} = FederatedTarget.source_items_result(source)
    rendered
  end

  test "projects string, Link and Link-list document URLs with inherited metadata" do
    href = "https://media.example/episode.wav?signature=A%2BB"

    for url <- [href, %{"href" => href}, [%{"href" => href}]] do
      rendered =
        preview(%{
          "type" => "Document",
          "url" => url,
          "mediaType" => "audio/wav",
          "size" => 128_044
        })

      assert rendered.media_url == href
      assert rendered.media_type == "audio/wav"
      assert rendered.media_size == 128_044
    end
  end

  test "keeps existing top-level playable URLs ahead of attachments" do
    rendered =
      preview(
        %{"url" => "https://media.example/fallback.wav", "mediaType" => "audio/wav"},
        %{
          "url" => [
            %{"href" => "https://media.example/preferred.ogg", "mediaType" => "audio/ogg"}
          ]
        }
      )

    assert rendered.media_url == "https://media.example/preferred.ogg"
    assert rendered.media_type == "audio/ogg"
  end

  test "does not project malformed or credential-bearing attachment destinations" do
    for href <- [
          "javascript:alert(1)",
          "https://user:secret@media.example/audio",
          "https://media.example/a\n"
        ] do
      assert %{media_url: nil} = preview(%{"url" => href, "mediaType" => "audio/wav"})
    end
  end
end

# end of federated_target_attachment_preview_test.exs
