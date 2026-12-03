# Project: Unfathomably backend
# File: attachment_cleanup_specialized_references_test.exs
# Purpose: protect profile and specialized-object media outside post attachments.
# Responsibilities: exercise stored profile fields and validated custom vocabularies.
# Does not delete real files, publish activities, or mutate production accounts.

defmodule Pleroma.Workers.AttachmentCleanupSpecializedReferencesTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.MediaReference
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ObjectValidators.CustomObjectValidator
  alias Pleroma.Workers.AttachmentsCleanupWorker

  defmodule PrivateUploader do
    def delete_file(path) do
      send(self(), {:specialized_file_deleted, path})
      :ok
    end
  end

  setup do
    clear_config([:instance, :cleanup_attachments], true)
    clear_config([:external_user_sync, :enabled], false)
    clear_config([Pleroma.Upload, :uploader], PrivateUploader)

    unique = Ecto.UUID.generate()
    actor = Pleroma.Web.Endpoint.url() <> "/users/specialized-#{unique}"
    href = String.trim_trailing(Pleroma.Upload.base_url(), "/") <> "/#{unique}.png"

    attachment = %{
      "id" => Pleroma.Web.Endpoint.url() <> "/objects/upload-#{unique}",
      "type" => "Document",
      "mediaType" => "image/png",
      "actor" => actor,
      "name" => "#{unique}.png",
      "url" => [%{"type" => "Link", "mediaType" => "image/png", "href" => href}]
    }

    {:ok, upload} = Object.create(attachment)

    job = %Oban.Job{
      args: %{
        "op" => "cleanup_attachments",
        "object" => %{
          "data" => %{
            "id" => Pleroma.Web.Endpoint.url() <> "/objects/deleted-#{unique}",
            "actor" => actor,
            "attachment" => [attachment]
          }
        }
      }
    }

    {:ok, actor: actor, href: href, attachment: attachment, upload: upload, job: job}
  end

  for field <- [:avatar, :banner, :background] do
    test "a stored #{field} protects its image", context do
      _user = insert(:user, %{unquote(field) => context.attachment})
      assert_protected(context)
    end
  end

  test "a local ActivityPub image alias protects its media", context do
    user = insert(:user)

    {:ok, _image} =
      Object.create(%{
        "id" => Pleroma.Web.Endpoint.url() <> "/objects/image-alias-#{Ecto.UUID.generate()}",
        "type" => "Image",
        "actor" => user.ap_id,
        "url" => [%{"type" => "Link", "href" => context.href}]
      })

    assert_protected(context)
  end

  test "a validated book cover protects its image", context do
    store_custom(context, "Book", %{"cover" => %{"type" => "Image", "url" => context.href}})
    assert_protected(context)
  end

  test "validated model files protect their uploaded file", context do
    store_custom(context, "Model", %{"files" => [context.attachment]})
    assert_protected(context)
  end

  test "a nested ValueFlows resource image protects its upload", context do
    store_custom(context, "vf:Proposal", %{
      "vf:resourceSpecification" => %{"image" => %{"href" => context.href}}
    })

    assert_protected(context)
  end

  test "an unknown vocabulary retains its own nested media reference", context do
    store_custom(context, "Dataset", %{
      "extension:asset" => %{"source" => %{"location" => context.href}}
    })

    assert_protected(context)
  end

  test "an inline article image protects its upload", context do
    data = %{
      "id" => Pleroma.Web.Endpoint.url() <> "/objects/article-#{Ecto.UUID.generate()}",
      "type" => "Article",
      "actor" => context.actor,
      "content" => "<p>An inline image</p><img src=\"#{context.href}\" />",
      "attachment" => [],
      "tag" => []
    }

    {:ok, _article} = Object.create(data)
    assert_protected(context)
  end

  test "projection accepts null, scalar, and malformed vocabulary values" do
    for value <- [nil, true, 42, "ordinary text", %{}, [], %{"image" => 17}] do
      result =
        Repo.query!("SELECT public.unfathomably_media_reference_uris_v1($1::jsonb)", [value])

      expected = if is_nil(value), do: nil, else: %{"uris" => []}
      assert result.rows == [[expected]]
    end
  end

  test "projection preserves nested and HTML-escaped URI references" do
    href = "https://media.example.test/cover.png?width=400&height=600"
    escaped = String.replace(href, "&", "&amp;")

    result =
      Repo.query!(
        "SELECT public.unfathomably_media_reference_uris_v1($1::jsonb)",
        [%{"extension" => [%{"text" => "<img src=\"#{escaped}\" /> (#{href})."}]}]
      )

    [[%{"uris" => uris}]] = result.rows
    assert href in uris
    assert escaped in uris
    assert length(uris) == length(Enum.uniq(uris))
  end

  test "empty profile fields do not create a media reference" do
    result =
      Repo.query!("SELECT public.unfathomably_profile_media_reference_uris_v1(NULL, NULL, NULL)")

    assert result.rows == [[%{"uris" => []}]]
  end

  test "an unreferenced upload is still reclaimed", context do
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    refute Repo.get(Object, context.upload.id)
    assert_received {:specialized_file_deleted, _path}
  end

  test "an unrelated image does not prevent cleanup", context do
    store_custom(context, "Book", %{
      "cover" => %{"type" => "Image", "url" => context.href <> ".unrelated"}
    })

    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    refute Repo.get(Object, context.upload.id)
    assert_received {:specialized_file_deleted, _path}
  end

  test "a tombstone does not pin an upload", context do
    {:ok, _tombstone} =
      Object.create(%{
        "id" => Pleroma.Web.Endpoint.url() <> "/objects/tombstone-#{Ecto.UUID.generate()}",
        "type" => "Tombstone",
        "formerType" => "Article",
        "content" => "<img src=\"#{context.href}\" />"
      })

    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    refute Repo.get(Object, context.upload.id)
    assert_received {:specialized_file_deleted, _path}
  end

  test "duplicate upload metadata cannot pin itself", context do
    {:ok, duplicate} =
      context.attachment
      |> Map.put("id", Pleroma.Web.Endpoint.url() <> "/objects/upload-#{Ecto.UUID.generate()}")
      |> Map.put("actor", context.actor <> "-other")
      |> Object.create()

    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    refute Repo.get(Object, context.upload.id)
    assert Repo.get(Object, duplicate.id)
    refute_received {:specialized_file_deleted, _path}
  end

  test "a published Document is not disposable upload metadata", context do
    Repo.insert!(%Activity{
      data: %{
        "id" => Pleroma.Web.Endpoint.url() <> "/activities/#{Ecto.UUID.generate()}",
        "type" => "Create",
        "actor" => context.actor,
        "object" => context.attachment["id"],
        "to" => [],
        "cc" => []
      },
      local: true,
      actor: context.actor,
      recipients: []
    })

    refute MediaReference.upload_metadata?(context.upload)
    assert_protected(context)
  end

  test "an unknown root extension is retained conservatively", context do
    upload =
      context.upload
      |> Ecto.Changeset.change(data: Map.put(context.attachment, "extension:resource", true))
      |> Repo.update!()

    refute MediaReference.upload_metadata?(upload)
    assert_protected(context)
  end

  test "a remote object is not disposable local upload metadata", context do
    upload =
      context.upload
      |> Ecto.Changeset.change(
        data: Map.put(context.attachment, "id", "https://remote.example.test/objects/a-file")
      )
      |> Repo.update!()

    refute MediaReference.upload_metadata?(upload)
    assert_protected(context)
  end

  defp store_custom(context, type, fields) do
    data =
      %{
        "id" => Pleroma.Web.Endpoint.url() <> "/objects/custom-#{Ecto.UUID.generate()}",
        "type" => type,
        "actor" => context.actor,
        "name" => "A private specialized reference fixture"
      }
      |> Map.merge(fields)

    assert {:ok, validated} = CustomObjectValidator.validate(data, local: true)
    assert {:ok, _object} = Object.create(validated)
  end

  defp assert_protected(context) do
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    assert Repo.get(Object, context.upload.id)
    refute_received {:specialized_file_deleted, _path}
  end
end

# end of attachment_cleanup_specialized_references_test.exs
