# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: attachment_validator_test.exs
# Purpose: Qualify ActivityPub attachment normalization and validation.
# Responsibilities: Cover URL safety, MIME preservation and missing metadata.
# This file does not perform network requests or mutate stored media.

defmodule Pleroma.Web.ActivityPub.ObjectValidators.AttachmentValidatorTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.ObjectValidators.AttachmentValidator

  import Pleroma.Factory

  describe "attachments" do
    test "normalizes a compacted Link URL and preserves media metadata" do
      data = %{
        "type" => "Image",
        "mediaType" => "image/webp",
        "url" => %{"type" => "Link", "href" => "https://media.example/image", "width" => 320}
      }

      assert {:ok, attachment} =
               data
               |> AttachmentValidator.cast_and_validate()
               |> Ecto.Changeset.apply_action(:insert)

      assert [%{href: "https://media.example/image", mediaType: "image/webp", width: 320}] =
               attachment.url

      for href <- ["javascript:alert(1)", "https://user:password@media.example/image"] do
        invalid = put_in(data, ["url", "href"], href)
        refute AttachmentValidator.cast_and_validate(invalid).valid?
      end
    end

    test "fails without url" do
      attachment = %{
        "mediaType" => "",
        "name" => "",
        "summary" => "298p3RG7j27tfsZ9RQ.jpg",
        "type" => "Document"
      }

      assert {:error, _cng} =
               AttachmentValidator.cast_and_validate(attachment)
               |> Ecto.Changeset.apply_action(:insert)
    end

    test "works with honkerific attachments" do
      attachment = %{
        "mediaType" => "",
        "name" => "298p3RG7j27tfsZ9RQ.jpg",
        "summary" => "Select your spirit chonk",
        "type" => "Document",
        "url" => "https://honk.tedunangst.com/d/298p3RG7j27tfsZ9RQ.jpg"
      }

      assert {:ok, attachment} =
               AttachmentValidator.cast_and_validate(attachment)
               |> Ecto.Changeset.apply_action(:insert)

      assert attachment.mediaType == "image/jpeg"
      assert [%{mediaType: "image/jpeg"}] = attachment.url
      assert attachment.name == "298p3RG7j27tfsZ9RQ.jpg"
      assert attachment.summary == "Select your spirit chonk"
    end

    test "works with an unknown but valid mime type" do
      attachment = %{
        "mediaType" => "x-custom/x-type",
        "type" => "Document",
        "url" => "https://example.org"
      }

      assert {:ok, attachment} =
               AttachmentValidator.cast_and_validate(attachment)
               |> Ecto.Changeset.apply_action(:insert)

      assert attachment.mediaType == "x-custom/x-type"
    end

    test "uses the safe fallback for Link attachments with an explicit null media type" do
      attachment = %{
        "href" => "http://example.org/articles/1",
        "mediaType" => nil,
        "type" => "Link"
      }

      assert {:ok, attachment} =
               AttachmentValidator.cast_and_validate(attachment)
               |> Ecto.Changeset.apply_action(:insert)

      assert attachment.mediaType == "application/octet-stream"

      assert attachment.href == "http://example.org/articles/1"
      assert attachment.url == []
    end

    test "works with invalid mime types" do
      attachment = %{
        "mediaType" => "x-customx-type",
        "type" => "Document",
        "url" => "https://example.org"
      }

      assert {:ok, attachment} =
               AttachmentValidator.cast_and_validate(attachment)
               |> Ecto.Changeset.apply_action(:insert)

      assert attachment.mediaType == "application/octet-stream"

      attachment = %{
        "mediaType" => "https://example.org",
        "type" => "Document",
        "url" => "https://example.org"
      }

      assert {:ok, attachment} =
               AttachmentValidator.cast_and_validate(attachment)
               |> Ecto.Changeset.apply_action(:insert)

      assert attachment.mediaType == "application/octet-stream"
    end

    test "guesses allowed media types from URL extensions" do
      attachment = %{
        "type" => "Document",
        "url" => "https://media.example/video.mp4"
      }

      assert {:ok, attachment} =
               attachment
               |> AttachmentValidator.cast_and_validate()
               |> Ecto.Changeset.apply_action(:insert)

      assert attachment.mediaType == "video/mp4"
      assert [%{mediaType: "video/mp4"}] = attachment.url

      for url <- ["https://media.example/document.pdf", "https://media.example/page.html"] do
        attachment = %{"type" => "Document", "url" => url}

        assert {:ok, attachment} =
                 attachment
                 |> AttachmentValidator.cast_and_validate()
                 |> Ecto.Changeset.apply_action(:insert)

        assert attachment.mediaType == "application/octet-stream"
      end
    end

    test "uses the ActivityPub media type when a URL has no known extension" do
      attachment = %{
        "type" => "Image",
        "url" => "https://media.example/attachment/42"
      }

      assert {:ok, attachment} =
               attachment
               |> AttachmentValidator.cast_and_validate()
               |> Ecto.Changeset.apply_action(:insert)

      assert attachment.mediaType == "image/*"
      assert [%{mediaType: "image/*"}] = attachment.url
    end

    test "prefers mimeType when mediaType is missing and inherits it for URL alternatives" do
      attachment = %{
        "type" => "Document",
        "mimeType" => "image/webp",
        "url" => [%{"href" => "https://media.example/image/42"}]
      }

      assert {:ok, attachment} =
               attachment
               |> AttachmentValidator.cast_and_validate()
               |> Ecto.Changeset.apply_action(:insert)

      assert attachment.mediaType == "image/webp"
      assert [%{mediaType: "image/webp"}] = attachment.url
    end

    test "replaces a generic mediaType with mimeType metadata" do
      attachment = %{
        "type" => "Document",
        "mediaType" => "application/octet-stream",
        "mimeType" => "audio/mpeg",
        "url" => "https://media.example/audio"
      }

      assert {:ok, attachment} =
               attachment
               |> AttachmentValidator.cast_and_validate()
               |> Ecto.Changeset.apply_action(:insert)

      assert attachment.mediaType == "audio/mpeg"
      assert [%{mediaType: "audio/mpeg"}] = attachment.url
    end

    test "it turns mastodon attachments into our attachments" do
      attachment = %{
        "url" =>
          "http://mastodon.example.org/system/media_attachments/files/000/000/002/original/334ce029e7bfb920.jpg",
        "type" => "Document",
        "name" => nil,
        "mediaType" => "image/jpeg",
        "blurhash" => "UD9jJz~VSbR#xT$~%KtQX9R,WAs9RjWBs:of"
      }

      {:ok, attachment} =
        AttachmentValidator.cast_and_validate(attachment)
        |> Ecto.Changeset.apply_action(:insert)

      assert [
               %{
                 href:
                   "http://mastodon.example.org/system/media_attachments/files/000/000/002/original/334ce029e7bfb920.jpg",
                 type: "Link",
                 mediaType: "image/jpeg"
               }
             ] = attachment.url

      assert attachment.mediaType == "image/jpeg"
      assert attachment.blurhash == "UD9jJz~VSbR#xT$~%KtQX9R,WAs9RjWBs:of"
    end

    test "it handles our own uploads" do
      user = insert(:user)

      file = %Plug.Upload{
        content_type: "image/jpeg",
        path: Path.absname("test/fixtures/image.jpg"),
        filename: "an_image.jpg"
      }

      {:ok, attachment} = ActivityPub.upload(file, actor: user.ap_id)

      {:ok, attachment} =
        attachment.data
        |> AttachmentValidator.cast_and_validate()
        |> Ecto.Changeset.apply_action(:insert)

      assert attachment.mediaType == "image/jpeg"
    end

    test "it handles image dimensions" do
      attachment = %{
        "url" => [
          %{
            "type" => "Link",
            "mediaType" => "image/jpeg",
            "href" => "https://example.com/images/1.jpg",
            "width" => 200,
            "height" => 100
          }
        ],
        "type" => "Document",
        "name" => nil,
        "mediaType" => "image/jpeg"
      }

      {:ok, attachment} =
        AttachmentValidator.cast_and_validate(attachment)
        |> Ecto.Changeset.apply_action(:insert)

      assert [
               %{
                 href: "https://example.com/images/1.jpg",
                 type: "Link",
                 mediaType: "image/jpeg",
                 width: 200,
                 height: 100
               }
             ] = attachment.url

      assert attachment.mediaType == "image/jpeg"
    end

    test "filters malformed and unsafe URL alternatives without losing valid media" do
      attachment = %{
        "type" => "Document",
        "mediaType" => "image/jpeg",
        "url" => [
          nil,
          "not a link object",
          %{"type" => "Link", "href" => "javascript:alert(1)", "mediaType" => "image/jpeg"},
          %{
            "type" => "Link",
            "href" => "https://media.example/images/1.jpg",
            "mediaType" => "image/jpeg"
          }
        ]
      }

      assert {:ok, attachment} =
               attachment
               |> AttachmentValidator.cast_and_validate()
               |> Ecto.Changeset.apply_action(:insert)

      assert [%{href: "https://media.example/images/1.jpg"}] = attachment.url
    end

    test "rejects attachments whose URL alternatives are all unsafe" do
      attachment = %{
        "type" => "Document",
        "mediaType" => "image/jpeg",
        "url" => [%{"href" => "data:image/png;base64,AAAA", "mediaType" => "image/png"}]
      }

      assert {:error, _changeset} =
               attachment
               |> AttachmentValidator.cast_and_validate()
               |> Ecto.Changeset.apply_action(:insert)
    end

    test "it transforms image dimentions to our internal format" do
      attachment = %{
        "type" => "Document",
        "name" => "Hello world",
        "url" => "https://media.example.tld/1.jpg",
        "width" => 880,
        "height" => 960,
        "mediaType" => "image/jpeg",
        "blurhash" => "eTKL26+HDjcEIBVl;ds+K6t301W.t7nit7y1E,R:v}ai4nXSt7V@of"
      }

      expected = %AttachmentValidator{
        type: "Document",
        name: "Hello world",
        mediaType: "image/jpeg",
        blurhash: "eTKL26+HDjcEIBVl;ds+K6t301W.t7nit7y1E,R:v}ai4nXSt7V@of",
        url: [
          %AttachmentValidator.UrlObjectValidator{
            type: "Link",
            mediaType: "image/jpeg",
            href: "https://media.example.tld/1.jpg",
            width: 880,
            height: 960
          }
        ]
      }

      {:ok, ^expected} =
        AttachmentValidator.cast_and_validate(attachment)
        |> Ecto.Changeset.apply_action(:insert)
    end
  end
end

# end of attachment_validator_test.exs
