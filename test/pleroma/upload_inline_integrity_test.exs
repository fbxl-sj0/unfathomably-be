# Project: Unfathomably media storage
# File: upload_inline_integrity_test.exs
# Purpose: Prove inline image preparation and consistent byte limits.
# Owns private failure injection, complete-byte and descriptor-lifetime checks.
# Does not perform public uploads or test cross-node media synchronization.

defmodule Pleroma.UploadInlineIntegrityTest do
  use Pleroma.DataCase, async: false

  import Mock

  alias Pleroma.Upload
  alias Pleroma.Uploaders.Uploader

  @moduletag capture_log: true

  setup do
    root = Path.join(System.tmp_dir!(), "uf-upload-057-#{Ecto.UUID.generate()}")
    File.mkdir_p!(root)
    bytes = File.read!("test/fixtures/image.jpg")
    path = Path.join(root, "image.jpg")
    File.write!(path, bytes)
    clear_config([Upload, :uploader], Pleroma.Uploaders.Local)
    on_exit(fn -> File.rm_rf!(root) end)
    %{bytes: bytes, path: path}
  end

  test "decoded bytes are complete and explicit descriptors are closed before returning", ctx do
    owner = self()
    {:ok, opened} = Agent.start_link(fn -> [] end)

    with_mock File, [:passthrough],
      open: fn path, modes ->
        result = :meck.passthrough([path, modes])

        case result do
          {:ok, descriptor} ->
            Agent.update(opened, &[descriptor | &1])

          _ ->
            :ok
        end

        result
      end do
      try do
        with_mock Uploader, [:passthrough],
          put_file: fn module, upload ->
            send(owner, {:stored, module, upload.tempfile, File.read!(upload.tempfile)})
            {:ok, {:file, upload.path}}
          end do
          assert {:ok, _} = store(inline(ctx.bytes))
          assert_receive {:stored, Pleroma.Uploaders.Local, temporary, bytes}
          assert bytes == ctx.bytes

          for descriptor <- Agent.get(opened, & &1) do
            assert :meck.called(File, :close, [descriptor])
          end

          File.rm!(temporary)
        end
      after
        # The old-source negative control must not leak its failed descriptors.
        Enum.each(Agent.get(opened, & &1), &:file.close/1)
      end
    end
  end

  test "tempfile allocation failures return an error before uploader invocation", ctx do
    with_mock Plug.Upload, [:passthrough], random_file: fn _prefix -> {:error, :enospc} end do
      with_mock Uploader, [:passthrough],
        put_file: fn _, _ -> flunk("uploader ran without a tempfile") end do
        assert {:error, :enospc} = store(inline(ctx.bytes))
      end
    end
  end

  for reason <- [:enospc, :eio] do
    test "a #{reason} write failure cannot publish a partial inline image", ctx do
      owner = self()
      reason = unquote(reason)

      with_mock File, [:passthrough],
        open: fn path, modes ->
          result = :meck.passthrough([path, modes])

          if :raw in modes do
            case result do
              {:ok, descriptor} ->
                File.close(descriptor)
                send(owner, {:partial, path})

              _ ->
                :ok
            end
          end

          result
        end,
        write: fn path, bytes, options ->
          :ok = :meck.passthrough([path, binary_part(bytes, 0, 1), options])
          send(owner, {:partial, path})
          {:error, reason}
        end do
        with_mock Uploader, [:passthrough],
          put_file: fn _, _ -> flunk("uploader ran after a failed write") end do
          assert {:error, ^reason} = store(inline(ctx.bytes))
        end
      end

      assert_receive {:partial, temporary}
      refute File.exists?(temporary)
    end
  end

  for kind <- [:inline, :multipart] do
    test "#{kind} uploads accept the exact configured byte limit", ctx do
      owner = self()
      source = source(unquote(kind), ctx)

      with_mock Uploader, [:passthrough],
        put_file: fn module, upload ->
          send(owner, {:stored, module, File.read!(upload.tempfile)})
          {:ok, {:file, upload.path}}
        end do
        assert {:ok, _} = store(source, byte_size(ctx.bytes))
        assert_receive {:stored, Pleroma.Uploaders.Local, bytes}
        assert bytes == ctx.bytes
      end
    end

    test "#{kind} uploads reject bytes above the configured limit", ctx do
      with_mock Uploader, [:passthrough],
        put_file: fn _, _ -> flunk("uploader ran above the byte limit") end do
        assert {:error, :file_too_large} =
                 store(source(unquote(kind), ctx), byte_size(ctx.bytes) - 1)
      end
    end
  end

  test "unsupported MIME metadata is rejected before allocating a tempfile", ctx do
    with_mock Majic, [:passthrough],
      perform: fn _, _ -> {:ok, %{mime_type: "image/x-unfathomably-unknown"}} end do
      with_mock Plug.Upload, [:passthrough],
        random_file: fn _ -> flunk("tempfile was allocated before MIME validation") end do
        assert {:error, :invalid_image_type} = store(inline(ctx.bytes))
      end
    end
  end

  defp inline(bytes), do: %{img: "data:image/png;base64," <> Base.encode64(bytes)}
  defp source(:inline, ctx), do: inline(ctx.bytes)

  defp source(:multipart, ctx),
    do: %Plug.Upload{path: ctx.path, filename: "image.jpg", content_type: "image/jpeg"}

  defp store(source, limit \\ 64 * 1024 * 1024) do
    Upload.store(source, filters: [], size_limit: limit)
  end
end

# end of upload_inline_integrity_test.exs
