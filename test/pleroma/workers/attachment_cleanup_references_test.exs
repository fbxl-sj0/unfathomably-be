# Project: Unfathomably backend
# File: attachment_cleanup_references_test.exs
# Purpose: protect live media references and retryable upload deletion failures.
# Responsibilities: exercise the real cleanup worker with private database fixtures.
# Does not remove real files, publish posts, or perform production operations.

defmodule Pleroma.Workers.AttachmentCleanupReferencesTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Upload
  alias Pleroma.Workers.AttachmentsCleanupWorker

  defmodule PrivateUploader do
    # The worker runs in the test process; this fake makes storage outcomes
    # observable without touching files or making network requests.
    def delete_file(path) do
      send(self(), {:attachment_file_deleted, path})
      Process.get(:attachment_storage_result, :ok)
    end
  end

  setup do
    clear_config([:instance, :cleanup_attachments], true)
    clear_config([Upload, :uploader], PrivateUploader)

    unique = Ecto.UUID.generate()
    actor = Pleroma.Web.Endpoint.url() <> "/users/cleanup-#{unique}"
    href = String.trim_trailing(Upload.base_url(), "/") <> "/#{unique}.png"

    attachment = %{
      "id" => Pleroma.Web.Endpoint.url() <> "/objects/upload-#{unique}",
      "type" => "Document",
      "actor" => actor,
      "name" => "#{unique}.png",
      "url" => [%{"type" => "Link", "mediaType" => "image/png", "href" => href}]
    }

    {:ok, upload} = Object.create(attachment)
    {:ok, deleted} = create_post(actor, %{"attachment" => [attachment]})
    {:ok, _tombstone, _old_data} = Object.delete(deleted)

    job = %Oban.Job{
      args: %{
        "op" => "cleanup_attachments",
        "object" => %{"data" => Map.take(deleted.data, ["id", "actor", "attachment"])}
      }
    }

    {:ok, actor: actor, attachment: attachment, upload: upload, job: job}
  end

  test "a live post keeps its shared upload and file", context do
    {:ok, _live} = create_post(context.actor, %{"attachment" => [context.attachment]})

    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    assert Repo.get(Object, context.upload.id)
    refute_received {:attachment_file_deleted, _path}
  end

  test "an edit history keeps its referenced upload and file", context do
    history = %{
      "type" => "OrderedCollection",
      "orderedItems" => [%{"type" => "Note", "attachment" => [context.attachment]}]
    }

    {:ok, _live} =
      create_post(context.actor, %{"attachment" => [], "formerRepresentations" => history})

    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    assert Repo.get(Object, context.upload.id)
    refute_received {:attachment_file_deleted, _path}
  end

  test "storage failures remain retryable and preserve upload metadata", context do
    Process.put(:attachment_storage_result, {:error, :storage_unavailable})

    assert {:error, :storage_unavailable} = AttachmentsCleanupWorker.perform(context.job)
    assert Repo.get(Object, context.upload.id)
    assert_received {:attachment_file_deleted, _path}
  end

  test "an unreferenced owned upload is deleted", context do
    prefix = String.trim_trailing(Upload.base_url(), "/") <> "/"
    path = String.replace_prefix(hd(context.attachment["url"])["href"], prefix, "")

    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    refute Repo.get(Object, context.upload.id)
    assert_received {:attachment_file_deleted, ^path}
  end

  test "nested upload directories become relative storage keys", context do
    path = "nested/shard/" <> context.attachment["name"]
    href = String.trim_trailing(Upload.base_url(), "/") <> "/" <> path
    {job, upload} = cleanup_with_href(context, href)

    assert {:ok, :success} = AttachmentsCleanupWorker.perform(job)
    refute Repo.get(Object, upload.id)
    assert_received {:attachment_file_deleted, ^path}
  end

  test "a lookalike storage prefix cannot delete a file", context do
    href = String.trim_trailing(Upload.base_url(), "/") <> "-other/file.png"
    {job, upload} = cleanup_with_href(context, href)

    assert {:error, :invalid_upload_url} = AttachmentsCleanupWorker.perform(job)
    assert Repo.get(Object, upload.id)
    refute_received {:attachment_file_deleted, _path}
  end

  test "a foreign storage URL cannot delete a file", context do
    {job, upload} = cleanup_with_href(context, "https://other-storage.invalid/file.png")

    assert {:error, :invalid_upload_url} = AttachmentsCleanupWorker.perform(job)
    assert Repo.get(Object, upload.id)
    refute_received {:attachment_file_deleted, _path}
  end

  test "the storage base itself is not a file key", context do
    {job, upload} = cleanup_with_href(context, String.trim_trailing(Upload.base_url(), "/"))

    assert {:error, :invalid_upload_url} = AttachmentsCleanupWorker.perform(job)
    assert Repo.get(Object, upload.id)
    refute_received {:attachment_file_deleted, _path}
  end

  test "another actor cannot remove an owned upload", context do
    job = %{
      context.job
      | args: put_in(context.job.args, ["object", "data", "actor"], context.actor <> "-other")
    }

    assert {:ok, :success} = AttachmentsCleanupWorker.perform(job)
    assert Repo.get(Object, context.upload.id)
    refute_received {:attachment_file_deleted, _path}
  end

  test "another upload record sharing the file protects the file", context do
    other =
      context.attachment
      |> Map.put("id", context.attachment["id"] <> "-other")
      |> Map.put("actor", context.actor <> "-other")

    {:ok, other_upload} = Object.create(other)

    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    refute Repo.get(Object, context.upload.id)
    assert Repo.get(Object, other_upload.id)
    refute_received {:attachment_file_deleted, _path}
  end

  defp cleanup_with_href(context, href) do
    attachment =
      context.attachment
      |> Map.put("id", context.attachment["id"] <> "-path")
      |> Map.put("url", [%{"href" => href, "type" => "Link", "mediaType" => "image/png"}])

    {:ok, upload} = Object.create(attachment)

    job = %{
      context.job
      | args: put_in(context.job.args, ["object", "data", "attachment"], [attachment])
    }

    {job, upload}
  end

  defp create_post(actor, fields) do
    %{
      "id" => Pleroma.Web.Endpoint.url() <> "/objects/post-#{Ecto.UUID.generate()}",
      "type" => "Note",
      "actor" => actor,
      "content" => "A private cleanup reference fixture",
      "tag" => []
    }
    |> Map.merge(fields)
    |> Object.create()
  end
end

# end of attachment_cleanup_references_test.exs
