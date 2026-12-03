# Unfathomably attachment_cleanup_recovery_test.exs
# Purpose: Exercise retry convergence and URL/key confinement using owned fixtures.
# Does not publish activities, contact cloud storage or touch production media.
defmodule Pleroma.Workers.AttachmentCleanupRecoveryTest do
  use Pleroma.DataCase, async: false
  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Upload
  alias Pleroma.Uploaders.Local
  alias Pleroma.Workers.AttachmentsCleanupWorker

  defmodule RecordingUploader do
    def delete_file(path) do
      send(self(), {:cleanup_attempt, path})

      case Process.get(:cleanup_results, []) do
        [result | rest] ->
          Process.put(:cleanup_results, rest)
          result

        [] ->
          :ok
      end
    end
  end

  setup do
    clear_config([:instance, :cleanup_attachments], true)
    clear_config([Upload, :uploader], RecordingUploader)
    clear_config([Upload, :base_url], Pleroma.Web.Endpoint.url() <> "/media/")
    temporary = Path.expand(System.tmp_dir!())
    root = Path.join(temporary, "uf-cleanup-recovery-#{Ecto.UUID.generate()}")
    File.mkdir!(root)
    clear_config([Local, :uploads], root)

    on_exit(fn ->
      unless Path.dirname(root) == temporary and
               String.starts_with?(Path.basename(root), "uf-cleanup-recovery-"),
             do: raise("Unsafe fixture cleanup")

      File.rm_rf!(root)
    end)

    {:ok,
     root: root,
     actor: Pleroma.Web.Endpoint.url() <> "/users/cleanup-#{Ecto.UUID.generate()}",
     prefix: Ecto.UUID.generate()}
  end

  test "a returned failure cannot starve other files and retry retains ownership", context do
    uploads =
      for name <- ["a.png", "b.png", "c.png"], do: upload(context, context.prefix <> "/" <> name)

    job = job(context, uploads)
    Process.put(:cleanup_results, [{:error, :first_failure}, {:error, :later_failure}, :ok])
    assert {:error, :first_failure} = AttachmentsCleanupWorker.perform(job)

    for {_attachment, row, path} <- uploads do
      assert_received {:cleanup_attempt, ^path}
      assert Repo.get(Object, row.id)
    end

    assert {:ok, :success} = AttachmentsCleanupWorker.perform(job)

    for {_attachment, row, path} <- uploads do
      assert_received {:cleanup_attempt, ^path}
      refute Repo.get(Object, row.id)
    end
  end

  test "an unexpected adapter response still attempts later files", context do
    uploads =
      for name <- ["a.png", "b.png", "c.png"], do: upload(context, context.prefix <> "/" <> name)

    Process.put(:cleanup_results, [:unexpected, :ok, :ok])

    assert {:error, {:unexpected_uploader_result, :unexpected}} =
             AttachmentsCleanupWorker.perform(job(context, uploads))

    for {_attachment, row, path} <- uploads do
      assert_received {:cleanup_attempt, ^path}
      assert Repo.get(Object, row.id)
    end
  end

  test "real local cleanup converges with one already-missing attachment", context do
    clear_config([Upload, :uploader], Local)

    uploads =
      for name <- ["a.png", "b.png", "c.png"], do: upload(context, context.prefix <> "/" <> name)

    for {_attachment, _row, path} <- uploads do
      File.mkdir_p!(Path.dirname(Path.join(context.root, path)))
      File.write!(Path.join(context.root, path), "complete fixture")
    end

    {_attachment, _row, missing} = Enum.at(uploads, 1)
    File.rm!(Path.join(context.root, missing))
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(job(context, uploads))

    for {_attachment, row, path} <- uploads do
      refute File.exists?(Path.join(context.root, path))
      refute Repo.get(Object, row.id)
    end
  end

  test "an unavailable local root preserves upload metadata", context do
    clear_config([Upload, :uploader], Local)
    item = upload(context, "missing.png")
    File.rmdir!(context.root)
    assert {:error, "enoent"} = AttachmentsCleanupWorker.perform(job(context, [item]))
    {_attachment, row, _path} = item
    assert Repo.get(Object, row.id)
  end

  test "escaped filenames and display-name queries select the actual local key once", context do
    clear_config([Upload, :uploader], Local)
    path = context.prefix <> "/space and café %2F?.png"

    href =
      media_base() <>
        "/" <> URI.encode(path, &(URI.char_unreserved?(&1) or &1 == ?/)) <> "?name=display.png"

    item = upload(context, path, href)
    target = Path.join(context.root, path)
    File.mkdir_p!(Path.dirname(target))
    File.write!(target, "complete fixture")
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(job(context, [item]))
    refute File.exists?(target)
    {_attachment, row, _path} = item
    refute Repo.get(Object, row.id)
  end

  for path <- [
        "../escape.png",
        "nested/../escape.png",
        "%2e%2e/escape.png",
        "nested%2fescape.png",
        "nested%5cescape.png",
        "%00.png",
        "bad%zz.png",
        "nested//file.png",
        ".unfathomably-upload-stage",
        ".stversions/file.png",
        "nested\\file.png"
      ] do
    test "rejects unsafe URL key #{inspect(path)} without storage access", context do
      item = upload(context, "owned.png", media_base() <> "/" <> unquote(path))

      assert {:error, :invalid_upload_url} =
               AttachmentsCleanupWorker.perform(job(context, [item]))

      {_attachment, row, _path} = item
      assert Repo.get(Object, row.id)
      refute_received {:cleanup_attempt, _}
    end
  end

  test "scheme, port and credentials cannot change the storage origin", context do
    base = URI.parse(media_base())

    urls = [
      URI.to_string(%URI{
        base
        | scheme: if(base.scheme == "http", do: "https", else: "http"),
          path: (base.path || "") <> "/file.png"
      }),
      URI.to_string(%URI{base | port: base.port + 1, path: (base.path || "") <> "/file.png"}),
      URI.to_string(%URI{
        base
        | userinfo: "viewer:secret",
          path: (base.path || "") <> "/file.png"
      })
    ]

    for href <- urls do
      item = upload(context, "owned.png", href)

      assert {:error, :invalid_upload_url} =
               AttachmentsCleanupWorker.perform(job(context, [item]))

      {_attachment, row, _path} = item
      assert Repo.get(Object, row.id)
    end

    refute_received {:cleanup_attempt, _}
  end

  test "a rejected URL cannot starve another eligible owned attachment", context do
    invalid = upload(context, "invalid.png", media_base() <> "/.stversions/invalid.png")
    valid = upload(context, context.prefix <> "/valid.png")

    assert {:error, :invalid_upload_url} =
             AttachmentsCleanupWorker.perform(job(context, [invalid, valid]))

    {_attachment, row, path} = valid
    assert_received {:cleanup_attempt, ^path}
    assert Repo.get(Object, row.id)
  end

  test "another local upload alias keeps a shared file until its last reference is removed",
       context do
    clear_config([Upload, :uploader], Local)
    owner = insert(:user)
    other_owner = insert(:user)
    first_context = %{context | actor: owner.ap_id}
    other_context = %{context | actor: other_owner.ap_id}
    path = context.prefix <> "/shared.png"
    href = media_base() <> "/" <> path
    first = upload(first_context, path, href <> "?name=first.png")
    second = upload(other_context, path, href <> "?name=second.png")
    {second_attachment, second_row, _path} = second

    {:ok, post} =
      Object.create(%{
        "id" => Pleroma.Web.Endpoint.url() <> "/objects/post-#{Ecto.UUID.generate()}",
        "type" => "Note",
        "actor" => other_owner.ap_id,
        "attachment" => [second_attachment]
      })

    target = Path.join(context.root, path)
    File.mkdir_p!(Path.dirname(target))
    File.write!(target, "shared complete media")
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(job(first_context, [first]))
    assert File.read!(target) == "shared complete media"
    assert Repo.get(Object, second_row.id)
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(job(other_context, [second]))
    assert File.exists?(target)
    assert {:ok, _tombstone, _old_data} = Object.delete(post)
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(job(other_context, [second]))
    refute File.exists?(target)
    refute Repo.get(Object, second_row.id)
  end

  test "a recorded canonical URL protects an upload with a display-name query", context do
    clear_config([Upload, :uploader], Local)
    path = context.prefix <> "/shared.png"
    href = media_base() <> "/" <> path
    item = upload(context, path, href <> "?name=display.png")

    {:ok, _post} =
      Object.create(%{
        "id" => Pleroma.Web.Endpoint.url() <> "/objects/post-#{Ecto.UUID.generate()}",
        "type" => "Article",
        "actor" => context.actor,
        "content" => "<img src=\"#{href}\" />"
      })

    target = Path.join(context.root, path)
    File.mkdir_p!(Path.dirname(target))
    File.write!(target, "complete media")
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(job(context, [item]))
    {_attachment, row, _path} = item
    assert Repo.get(Object, row.id)
    assert File.read!(target) == "complete media"
  end

  test "alias lookup escapes percent and underscore patterns for real stored filenames",
       context do
    clear_config([Upload, :uploader], Local)
    owner = insert(:user)
    own_context = %{context | actor: owner.ap_id}
    path = context.prefix <> "/space %2F_ café.png"
    href = media_base() <> "/" <> URI.encode(path, &Upload.char_unescaped?/1)
    first = upload(own_context, path, href <> "?name=first")
    {_attachment, other, _path} = upload(own_context, path, href <> "?name=other")
    target = Path.join(context.root, path)
    File.mkdir_p!(Path.dirname(target))
    File.write!(target, "shared media")
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(job(own_context, [first]))
    assert File.read!(target) == "shared media"
    assert Repo.get(Object, other.id)
  end

  test "a nested different key with the same filename does not pin an unrelated file", context do
    clear_config([Upload, :uploader], Local)
    owner = insert(:user)
    own_context = %{context | actor: owner.ap_id}
    path = context.prefix <> "/shared.png"
    first = upload(own_context, path)
    {_attachment, other, _path} = upload(own_context, "another/" <> path)
    target = Path.join(context.root, path)
    File.mkdir_p!(Path.dirname(target))
    File.write!(target, "owned media")
    assert {:ok, :success} = AttachmentsCleanupWorker.perform(job(own_context, [first]))
    refute File.exists?(target)
    assert Repo.get(Object, other.id)
  end

  defp upload(context, path, href \\ nil) do
    href = href || media_base() <> "/" <> path

    attachment = %{
      "id" => Pleroma.Web.Endpoint.url() <> "/objects/upload-#{Ecto.UUID.generate()}",
      "type" => "Document",
      "actor" => context.actor,
      "name" => Path.basename(path),
      "url" => [%{"type" => "Link", "mediaType" => "image/png", "href" => href}]
    }

    {:ok, row} = Object.create(attachment)
    {attachment, row, path}
  end

  defp job(context, uploads) do
    %Oban.Job{
      args: %{
        "op" => "cleanup_attachments",
        "object" => %{
          "data" => %{"actor" => context.actor, "attachment" => Enum.map(uploads, &elem(&1, 0))}
        }
      }
    }
  end

  defp media_base, do: String.trim_trailing(Upload.base_url(), "/")
end

# end of attachment_cleanup_recovery_test.exs
