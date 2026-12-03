# Project: Unfathomably backend
# File: attachment_cleanup_workflow_references_test.exs
# Purpose: preserve media retained by workflows outside objects and profiles.
# Responsibilities: scheduled attachment data/IDs, shelf metadata, report snapshots.
# Does not delete real files, publish activities, or mutate production accounts.

defmodule Pleroma.Workers.AttachmentCleanupWorkflowReferencesTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.BookShelfEntry
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.ScheduledActivity
  alias Pleroma.Workers.AttachmentsCleanupWorker

  defmodule PrivateUploader do
    def delete_file(path) do
      send(self(), {:workflow_file_deleted, path})
      :ok
    end
  end

  setup do
    clear_config([:instance, :cleanup_attachments], true)
    clear_config([:external_user_sync, :enabled], false)
    clear_config([Pleroma.Upload, :uploader], PrivateUploader)
    user = insert(:user)
    unique = Ecto.UUID.generate()
    href = String.trim_trailing(Pleroma.Upload.base_url(), "/") <> "/#{unique}.png"

    attachment = %{
      "id" => Pleroma.Web.Endpoint.url() <> "/objects/upload-#{unique}",
      "type" => "Document",
      "mediaType" => "image/png",
      "actor" => user.ap_id,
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
            "actor" => user.ap_id,
            "attachment" => [attachment]
          }
        }
      }
    }

    {:ok, user: user, href: href, attachment: attachment, upload: upload, job: job}
  end

  @tag :scheduled_media_reference
  test "scheduled attachment snapshots protect media", context do
    store_schedule(context, %{"media_attachments" => [context.attachment]})
    assert_protected(context)
  end

  @tag :scheduled_media_reference
  test "legacy scheduled string upload IDs protect media", context do
    store_schedule(context, %{"media_ids" => [to_string(context.upload.id)]})
    assert_protected(context)
  end

  @tag :scheduled_media_reference
  test "legacy scheduled integer upload IDs protect media", context do
    store_schedule(context, %{"media_ids" => [context.upload.id]})
    assert_protected(context)
  end

  test "library cover metadata protects media without a cached book", context do
    store_shelf(context, "https://books.example.test/edition/#{Ecto.UUID.generate()}", %{
      "title" => "Private library fixture",
      "cover" => context.href
    })

    assert_protected(context)
  end

  test "a retained shelf item URI protects its upload object", context do
    store_shelf(context, context.attachment["id"], %{})
    assert_protected(context)
  end

  test "a report's retained inline image protects media", context do
    store_report(context, context.href)
    assert_protected(context)
  end

  @tag :scheduled_media_reference
  test "unrelated workflow records do not block cleanup", context do
    store_schedule(context, %{"media_ids" => ["999999999999"], "media_attachments" => []})

    store_shelf(context, "https://books.example.test/other", %{
      "cover" => context.href <> ".other"
    })

    store_report(context, context.href <> ".other")
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    refute Repo.get(Object, context.upload.id)
    assert_received {:workflow_file_deleted, _path}
  end

  defp store_schedule(context, params) do
    Repo.insert!(%ScheduledActivity{
      user_id: context.user.id,
      scheduled_at:
        NaiveDateTime.utc_now()
        |> NaiveDateTime.add(3_600, :second)
        |> NaiveDateTime.truncate(:second),
      params: params
    })
  end

  defp store_shelf(context, uri, presentation) do
    %BookShelfEntry{}
    |> BookShelfEntry.changeset(%{
      user_id: context.user.id,
      book_uri: uri,
      shelf: "to-read",
      presentation: presentation
    })
    |> Repo.insert!()
  end

  defp store_report(context, href) do
    Repo.insert!(%Activity{
      actor: context.user.ap_id,
      local: true,
      recipients: [context.user.ap_id],
      data: %{
        "id" => Pleroma.Web.Endpoint.url() <> "/activities/#{Ecto.UUID.generate()}",
        "type" => "Flag",
        "actor" => context.user.ap_id,
        "to" => [],
        "cc" => [],
        "object" => [
          context.user.ap_id,
          %{
            "id" => Pleroma.Web.Endpoint.url() <> "/objects/reported-#{Ecto.UUID.generate()}",
            "content" => "<p>Retained reported content</p><img src=\"#{href}\" />"
          }
        ]
      }
    })
  end

  defp assert_protected(context) do
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    assert Repo.get(Object, context.upload.id)
    refute_received {:workflow_file_deleted, _path}
  end
end

# end of attachment_cleanup_workflow_references_test.exs
