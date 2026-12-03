# Project: Unfathomably emoji pack publication
# File: pack_transaction_test.exs
# Purpose: Exercise publication failure, interruption and ownership controls.
# Responsibilities: Use isolated files and real local coordinator processes.
# This file does not prove distributed media replication or production behavior.

defmodule Pleroma.Emoji.PackTransactionTest do
  use Pleroma.Web.ConnCase, async: false

  import Mock

  alias Pleroma.Emoji
  alias Pleroma.Emoji.Loader
  alias Pleroma.Emoji.Pack
  alias Pleroma.Emoji.Pack.Transaction

  setup do
    root =
      Path.join(System.tmp_dir!(), "uf-pack-056-" <> Base.encode16(:crypto.strong_rand_bytes(8)))

    static = Path.join(root, "static")
    emojis = Path.join(static, "emoji")
    active = Path.join(emojis, "managed")
    File.mkdir_p!(active)
    original = %{"files" => %{"old" => "image.png"}, "pack" => %{"description" => "original"}}
    json = Jason.encode!(original)
    File.write!(Path.join(active, "pack.json"), json)
    File.write!(Path.join(active, "image.png"), "working image")
    clear_config([:instance, :static_dir], static)
    clear_config([:emoji, :pack_transaction_dir], Path.join(root, "private"))
    on_exit(fn -> File.rm_rf!(root) end)
    {:ok, root: root, emojis: emojis, active: active, original: original, json: json}
  end

  test "a failed stage does not touch the active pack", ctx do
    assert {:error, :invalid_archive} =
             Transaction.install(ctx.emojis, "managed", :replace, fn stage ->
               File.write!(Path.join(stage, "image.png"), "replacement")
               {:error, :invalid_archive}
             end)

    unchanged(ctx)
  end

  test "missing and empty declared assets never reach publication", ctx do
    for bytes <- [nil, ""] do
      assert {:error, :invalid_archive} =
               Transaction.install(ctx.emojis, "managed", :replace, fn stage ->
                 if bytes, do: File.write!(Path.join(stage, "image.png"), bytes)
                 {:ok, manifest()}
               end)

      unchanged(ctx)
    end
  end

  test "successful replacement keeps historical unlisted files", ctx do
    File.write!(Path.join(ctx.active, "historical.png"), "historic image")
    assert :ok = install(ctx)
    assert File.read!(Path.join(ctx.active, "image.png")) == "replacement"
    assert File.read!(Path.join(ctx.active, "historical.png")) == "historic image"
    assert {:ok, pack} = Pack.load_pack("managed")
    assert pack.files == manifest()["files"]
  end

  test "new packs are complete when their directory becomes visible", ctx do
    assert :ok = Transaction.install(ctx.emojis, "new", :create, &prepare/1)
    assert {:ok, pack} = Pack.load_pack("new")
    assert File.read!(Path.join(pack.path, "image.png")) == "replacement"
    unchanged(ctx)
  end

  test "existing packs are not replaced by creation", ctx do
    assert {:error, :pack_exists} =
             Transaction.install(ctx.emojis, "managed", :create, &prepare/1)

    unchanged(ctx)
  end

  test "unowned filename collisions preserve operator files", ctx do
    File.write!(Path.join(ctx.active, "operator.png"), "operator image")

    assert {:error, :pack_transaction_conflict} =
             Transaction.install(ctx.emojis, "managed", :replace, fn stage ->
               File.write!(Path.join(stage, "operator.png"), "replacement")
               {:ok, %{"files" => %{"new" => "operator.png"}, "pack" => %{}}}
             end)

    assert File.read!(Path.join(ctx.active, "operator.png")) == "operator image"
    unchanged(ctx)
  end

  test "symlink parents cannot redirect publication", ctx do
    outside = Path.join(ctx.root, "outside")
    File.mkdir!(outside)
    File.write!(Path.join(outside, "image.png"), "operator image")
    File.ln_s!(outside, Path.join(ctx.active, "sub"))

    assert {:error, :pack_transaction_conflict} =
             Transaction.install(ctx.emojis, "managed", :replace, fn stage ->
               File.mkdir!(Path.join(stage, "sub"))
               File.write!(Path.join(stage, "sub/image.png"), "replacement")
               {:ok, %{"files" => %{"new" => "sub/image.png"}, "pack" => %{}}}
             end)

    assert File.read!(Path.join(outside, "image.png")) == "operator image"
    unchanged(ctx)
  end

  for failure <- ["image.png", "pack.json"] do
    @failure failure
    test "a #{@failure} publication failure preserves old bytes and metadata", ctx do
      target = Path.join(ctx.active, @failure)

      with_mock File, [:passthrough],
        rename: fn source, destination ->
          if destination == target,
            do: {:error, :eacces},
            else: :meck.passthrough([source, destination])
        end do
        assert {:error, {:file_error, :eacces}} = install(ctx)
      end

      unchanged(ctx)
      assert {:ok, 0} = Transaction.recover_pending(ctx.emojis)
    end
  end

  test "an interrupted publication is recovered by the next native read", ctx do
    interrupt(ctx)
    assert File.read!(Path.join(ctx.active, "image.png")) == "replacement"
    assert {:ok, pack} = Pack.load_pack("managed")
    assert pack.files == ctx.original["files"]
    unchanged(ctx)
    assert {:ok, 0} = Transaction.recover_pending(ctx.emojis)
  end

  test "a reader waits while an update owns the coordinator", ctx do
    owner = self()

    publisher =
      spawn(fn ->
        Transaction.with_pack(ctx.emojis, "managed", fn ->
          send(owner, {:locked, self()})
          receive do: (:release -> :ok)
        end)
      end)

    assert_receive {:locked, ^publisher}, 5_000
    reader = spawn(fn -> send(owner, {:read, Pack.load_pack("managed")}) end)
    # A bounded barrier check detects the old uncoordinated read, rather than
    # accepting a later successful read as proof of publication ordering.
    refute_receive {:read, _}, 100
    send(publisher, :release)
    assert_receive {:read, {:ok, _}}, 5_000
    assert is_pid(reader)
    unchanged(ctx)
  end

  test "recovery preserves intervening operator changes and its journal", ctx do
    interrupt(ctx)
    File.write!(Path.join(ctx.active, "image.png"), "operator replacement")
    assert {:error, :pack_transaction_conflict} = Transaction.recover_pending(ctx.emojis)
    assert File.read!(Path.join(ctx.active, "image.png")) == "operator replacement"
    assert File.read!(Path.join(ctx.active, "pack.json")) == ctx.json
    assert [_] = journals(ctx)
  end

  test "malformed recovery paths cannot delete an unrelated file", ctx do
    interrupt(ctx)
    [path] = journals(ctx)
    journal = Jason.decode!(File.read!(path))
    outside = Path.join(ctx.root, "operator.txt")
    File.write!(outside, "retain me")
    [entry | rest] = journal["entries"]
    journal = Map.put(journal, "entries", [Map.put(entry, "path", outside) | rest])
    File.write!(path, Jason.encode!(journal))
    assert {:error, :pack_transaction_conflict} = Transaction.recover_pending(ctx.emojis)
    assert File.read!(outside) == "retain me"
    assert File.exists?(path)
  end

  test "stale pack structs cannot erase later member additions", ctx do
    assert {:ok, stale} = Pack.load_pack("managed")
    upload = Path.join(ctx.root, "uploaded.png")
    File.write!(upload, "upload image")
    file = %Plug.Upload{path: upload, filename: "uploaded.png", content_type: "image/png"}
    assert {:ok, _} = Pack.add_file(stale, "uf_first_056", "first.png", file)
    assert {:ok, _} = Pack.add_file(stale, "uf_second_056", "second.png", file)
    assert {:ok, current} = Pack.load_pack("managed")
    assert current.files["uf_first_056"] == "first.png"
    assert current.files["uf_second_056"] == "second.png"
    assert current.files["old"] == "image.png"
  end

  test "invalid embedded manifests do not leave a partial imported pack", ctx do
    {:ok, {_, zip}} =
      :zip.create(~c"bad.zip", [{~c"image.png", "image"}, {~c"pack.json", "{"}], [:memory])

    path = Path.join(ctx.root, "bad.zip")
    File.write!(path, zip)

    assert {:error, "Could not unzip pack"} =
             Pack.download_zip("new", %{file: %Plug.Upload{path: path}})

    refute File.exists?(Path.join(ctx.emojis, "new"))
    unchanged(ctx)
  end

  test "cache reload retires deleted entries without losing replacements" do
    old = {"uf_old_056", Emoji.build({"uf_old_056", "/emoji/old.png", []})}
    new = {"uf_new_056", Emoji.build({"uf_new_056", "/emoji/new.png", []})}
    {:ok, state} = Agent.start_link(fn -> [old] end)

    try do
      with_mock Loader, [:passthrough], load: fn -> Agent.get(state, & &1) end do
        assert :ok = Emoji.reload()
        assert Emoji.exist?("uf_old_056")
        Agent.update(state, fn _ -> [new] end)
        assert :ok = Emoji.reload()
        refute Emoji.exist?("uf_old_056")
        assert Emoji.exist?("uf_new_056")
      end
    after
      Emoji.reload()
    end
  end

  defp manifest, do: %{"files" => %{"new" => "image.png"}, "pack" => %{"description" => "new"}}

  defp prepare(stage) do
    File.write!(Path.join(stage, "image.png"), "replacement")
    {:ok, manifest()}
  end

  defp install(ctx), do: Transaction.install(ctx.emojis, "managed", :replace, &prepare/1)

  defp unchanged(ctx) do
    assert File.read!(Path.join(ctx.active, "image.png")) == "working image"
    assert File.read!(Path.join(ctx.active, "pack.json")) == ctx.json
  end

  defp journals(ctx), do: Path.wildcard(Path.join([ctx.root, "private", "**", "journal.json"]))

  defp interrupt(ctx) do
    owner = self()
    target = Path.join(ctx.active, "image.png")

    with_mock File, [:passthrough],
      rename: fn source, destination ->
        result = :meck.passthrough([source, destination])

        if destination == target and result == :ok do
          send(owner, {:published, self()})
          receive do: (:release -> :ok)
        end

        result
      end do
      publisher = spawn(fn -> install(ctx) end)
      reference = Process.monitor(publisher)
      assert_receive {:published, ^publisher}, 5_000
      Process.exit(publisher, :kill)
      assert_receive {:DOWN, ^reference, :process, ^publisher, :killed}, 5_000
    end
  end
end

# end of pack_transaction_test.exs
