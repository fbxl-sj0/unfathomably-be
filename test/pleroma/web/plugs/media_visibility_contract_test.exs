# Unfathomably media_visibility_contract_test.exs
# Purpose: Prove the actual media plug's public-URL contract across reference changes.
# Uses private database/filesystem fixtures, not published posts or production.
defmodule Pleroma.Web.Plugs.MediaVisibilityContractTest do
  use Pleroma.DataCase, async: false
  import Plug.Test
  import Mock

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Upload
  alias Pleroma.Uploaders.Local
  alias Pleroma.Web.MediaProxy
  alias Pleroma.Web.Plugs.UploadedMedia
  alias Pleroma.Workers.AttachmentsCleanupWorker

  setup do
    clear_config([:instance, :cleanup_attachments], true)
    clear_config([Upload, :uploader], Local)
    clear_config([Upload, :base_url], Pleroma.Web.Endpoint.url() <> "/media/")
    temporary = Path.expand(System.tmp_dir!())
    root = Path.join(temporary, "uf-media-visibility-#{Ecto.UUID.generate()}")
    File.mkdir!(root)
    clear_config([Local, :uploads], root)

    on_exit(fn ->
      unless Path.dirname(root) == temporary and
               String.starts_with?(Path.basename(root), "uf-media-visibility-"),
             do: raise("Unsafe fixture cleanup")

      File.rm_rf!(root)
    end)

    name = Ecto.UUID.generate() <> ".png"
    File.write!(Path.join(root, name), "complete fixture media")
    actor = Pleroma.Web.Endpoint.url() <> "/users/media-owner-#{Ecto.UUID.generate()}"

    attachment = %{
      "id" => Pleroma.Web.Endpoint.url() <> "/objects/upload-#{Ecto.UUID.generate()}",
      "type" => "Document",
      "name" => name,
      "actor" => actor,
      "url" => [
        %{"href" => Upload.base_url() <> name, "type" => "Link", "mediaType" => "image/png"}
      ]
    }

    {:ok, upload} = Object.create(attachment)

    {:ok, post} =
      Object.create(%{
        "id" => Pleroma.Web.Endpoint.url() <> "/objects/post-#{Ecto.UUID.generate()}",
        "type" => "Note",
        "actor" => actor,
        "to" => ["https://www.w3.org/ns/activitystreams#Public"],
        "content" => "Stored reference fixture",
        "attachment" => [attachment]
      })

    job = %Oban.Job{
      args: %{
        "op" => "cleanup_attachments",
        "object" => %{"data" => %{"actor" => actor, "attachment" => [attachment]}}
      }
    }

    {:ok, root: root, name: name, actor: actor, post: post, upload: upload, job: job}
  end

  test "a newly private live reference retains media without promising URL revocation", context do
    before = media_get(context.name)
    assert before.status == 200
    assert before.resp_body == "complete fixture media"
    private_data = context.post.data |> Map.put("to", [context.actor]) |> Map.put("cc", [])
    context.post |> Ecto.Changeset.change(data: private_data) |> Repo.update!()
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    assert Repo.get(Object, context.upload.id)
    after_change = media_get(context.name)
    assert after_change.status == 200
    assert after_change.resp_body == before.resp_body

    assert Plug.Conn.get_resp_header(after_change, "content-security-policy") ==
             ["sandbox; default-src 'none'; style-src 'unsafe-inline'"]
  end

  test "a removed final reference permits cleanup but is not retroactive access control",
       context do
    assert media_get(context.name).status == 200
    assert {:ok, _tombstone, _old_data} = Object.delete(context.post)
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(context.job)
    refute Repo.get(Object, context.upload.id)
    refute File.exists?(Path.join(context.root, context.name))
    assert media_get(context.name).status == 404
  end

  test "a canonical local-media ban is checked before warm static responses", context do
    assert media_get(context.name).status == 200
    assert media_get(context.name).status == 200
    href = String.trim_trailing(Upload.base_url(), "/") <> "/" <> context.name

    with_mock MediaProxy, [:passthrough], in_banned_urls: fn url -> url == href end do
      assert media_get(context.name).status == 404
    end

    assert media_get(context.name).status == 200
  end

  test "a configured public-media alias uses its actual namespace for bans", context do
    clear_config([Upload, :base_url], "https://media.example/stored/")
    href = "https://media.example/stored/" <> context.name

    with_mock MediaProxy, [:passthrough], in_banned_urls: fn url -> url == href end do
      assert media_get(context.name).status == 404
    end

    assert media_get(context.name).status == 200
  end

  defp media_get(name) do
    conn(:get, "/media/" <> name) |> UploadedMedia.call(UploadedMedia.init([]))
  end
end

# end of media_visibility_contract_test.exs
