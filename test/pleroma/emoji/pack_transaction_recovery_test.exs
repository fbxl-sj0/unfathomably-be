# Project: Unfathomably emoji storage
# File: pack_transaction_recovery_test.exs
# Purpose: Prove failure ownership and bounded interrupted-install recovery.
# Responsibilities: Inject local I/O failures without touching production data.
# Intentionally excludes: HA filesystem consensus and power-loss durability.

defmodule Pleroma.Emoji.PackTransactionRecoveryTest do
  use Pleroma.Web.ConnCase, async: false

  import Mock
  import ExUnit.CaptureLog, only: [capture_log: 1]

  alias Pleroma.Emoji
  alias Pleroma.Emoji.Loader
  alias Pleroma.Emoji.Pack
  alias Pleroma.Emoji.Pack.Transaction
  alias Pleroma.SafeZip

  setup do
    root = Path.join(System.tmp_dir!(), "uf-pack-recovery-#{Ecto.UUID.generate()}")
    emoji_root = Path.join(root, "static/emoji")
    File.mkdir_p!(emoji_root)
    clear_config([:emoji, :pack_transaction_dir], Path.join(root, "private"))
    clear_config([:instance, :static_dir], Path.join(root, "static"))
    on_exit(fn -> File.rm_rf!(root) end)
    {:ok, root: root, emoji_root: emoji_root}
  end

  for page_size <- [0, 1] do
    test "a #{page_size}-item metadata page cannot truncate the shared archive", ctx do
      name = "pagination-#{Ecto.UUID.generate()}"
      target = create_pack(ctx.emoji_root, name, ["a.png", "b.png"])
      shared = Map.put(manifest(["a.png", "b.png"]), "pack", %{"share-files" => true})
      File.write!(Path.join(target, "pack.json"), Jason.encode!(shared))

      assert {:ok, paged} = Pack.show(name: name, page: 1, page_size: unquote(page_size))
      assert map_size(paged.files) == unquote(page_size)
      assert paged.files_count == 2
      assert {:ok, archive} = Pack.get_archive(name)

      assert SafeZip.contains_all_data?(
               archive,
               MapSet.new([~c"pack.json", ~c"a.png", ~c"b.png"])
             )

      assert paged.pack["download-sha256"] == Base.encode16(:crypto.hash(:sha256, archive))
    end
  end

  test "atomic replacement does not remove a file it failed to create", %{root: root} do
    owner = self()
    target = Path.join(root, "manifest.json")

    with_mock File, [:passthrough],
      open: fn path, modes ->
        if :exclusive in modes do
          File.write!(path, "other writer")
          send(owner, {:collision, path})
          {:error, :eexist}
        else
          :meck.passthrough([path, modes])
        end
      end do
      assert {:error, _} = Transaction.atomic_write(target, "replacement")
    end

    assert_receive {:collision, path}
    assert File.read!(path) == "other writer"
    refute File.exists?(target)
  end

  test "failed candidate write removes only this transaction's incomplete file", ctx do
    target = create_pack(ctx.emoji_root, "managed", ["image.png"])
    original_manifest = File.read!(Path.join(target, "pack.json"))

    with_mock File, [:passthrough],
      open: fn path, modes ->
        result = :meck.passthrough([path, modes])

        if Path.dirname(path) == target and :exclusive in modes do
          case result do
            {:ok, descriptor} -> File.close(descriptor)
            _ -> :ok
          end
        end

        result
      end do
      assert {:error, _} = install(ctx.emoji_root, "managed", ["image.png"])
    end

    assert File.read!(Path.join(target, "image.png")) == "old image.png"
    assert File.read!(Path.join(target, "pack.json")) == original_manifest
    assert Path.wildcard(Path.join(target, ".unfathomably-pack-*")) == []
    assert journals(ctx.root) == []
  end

  test "recovery validates every needed backup before changing any published file", ctx do
    target = create_pack(ctx.emoji_root, "managed", ["a.png", "b.png"])
    interrupt(ctx.emoji_root, "managed", ["a.png", "b.png"], Path.join(target, "b.png"))
    [journal_path] = journals(ctx.root)
    journal = journal_path |> File.read!() |> Jason.decode!()
    entry = Enum.find(journal["entries"], &(&1["path"] == Path.join(target, "b.png")))
    File.write!(entry["backup"], "damaged backup")

    assert {:error, _} = Transaction.recover_pending(ctx.emoji_root)
    assert File.read!(Path.join(target, "a.png")) == "new a.png"
    assert File.read!(Path.join(target, "b.png")) == "new b.png"
    assert File.exists?(journal_path)
  end

  test "scheduled recovery reports a conflicting journal but repairs and reloads other packs",
       ctx do
    for name <- ["conflict-a", "conflict-b"] do
      target = create_pack(ctx.emoji_root, name, ["image.png"])
      interrupt(ctx.emoji_root, name, ["image.png"], Path.join(target, "image.png"))
    end

    [bad_path, good_path] = Enum.sort(journals(ctx.root))
    bad = bad_path |> File.read!() |> Jason.decode!()
    good = good_path |> File.read!() |> Jason.decode!()
    [entry | entries] = bad["entries"]
    invalid = Map.put(entry, "path", Path.join(ctx.root, "outside.png"))
    File.write!(bad_path, Jason.encode!(Map.put(bad, "entries", [invalid | entries])))
    owner = self()

    try do
      with_mock Loader, [:passthrough],
        load: fn ->
          send(owner, :pack_recovery_reload)
          []
        end do
        log =
          capture_log(fn ->
            send(Process.whereis(Emoji), :pack_transaction_janitor)
            assert_receive :pack_recovery_reload, 5_000
          end)

        assert log =~ "retained a conflict after recovering 1 packs"
      end
    after
      Emoji.reload()
    end

    assert File.read!(Path.join([ctx.emoji_root, good["name"], "image.png"])) == "old image.png"
    refute File.exists?(good_path)
    assert File.exists?(bad_path)
    refute File.exists?(Path.join(ctx.root, "outside.png"))
  end

  test "a bounded recovery pass cannot permanently starve later pack journals", ctx do
    # The recovery budget is twenty pack groups per pass. Twenty foreign-owner
    # groups must not prevent the next local interrupted install from recovery.
    for index <- 0..20 do
      name = "managed-#{index}"
      target = create_pack(ctx.emoji_root, name, ["image.png"])
      interrupt(ctx.emoji_root, name, ["image.png"], Path.join(target, "image.png"))
    end

    paths = Enum.sort(journals(ctx.root))
    local_path = List.last(paths)

    for path <- Enum.drop(paths, -1) do
      journal = path |> File.read!() |> Jason.decode!()
      File.write!(path, Jason.encode!(Map.put(journal, "host", "another-node")))
    end

    journal = local_path |> File.read!() |> Jason.decode!()
    target = Path.join(ctx.emoji_root, journal["name"])

    results = for _ <- 1..3, do: Transaction.recover_pending(ctx.emoji_root)

    assert Enum.any?(results, &match?({:ok, count} when count > 0, &1))
    assert File.read!(Path.join(target, "image.png")) == "old image.png"
    refute File.exists?(local_path)
    assert length(journals(ctx.root)) == 20
  end

  defp create_pack(root, name, files) do
    target = Path.join(root, name)
    File.mkdir_p!(target)
    Enum.each(files, &File.write!(Path.join(target, &1), "old #{&1}"))
    File.write!(Path.join(target, "pack.json"), Jason.encode!(manifest(files)))
    target
  end

  defp manifest(files) do
    %{"files" => Map.new(files, &{Path.rootname(&1), &1}), "pack" => %{}}
  end

  defp install(root, name, files) do
    Transaction.install(root, name, :replace, fn input ->
      Enum.each(files, &File.write!(Path.join(input, &1), "new #{&1}"))
      {:ok, manifest(files)}
    end)
  end

  defp interrupt(root, name, files, barrier) do
    owner = self()

    with_mock File, [:passthrough],
      rename: fn source, destination ->
        result = :meck.passthrough([source, destination])

        if destination == barrier and result == :ok do
          send(owner, {:published, self()})

          receive do
            :release -> :ok
          end
        end

        result
      end do
      worker = spawn(fn -> install(root, name, files) end)
      monitor = Process.monitor(worker)
      assert_receive {:published, ^worker}, 5_000
      Process.exit(worker, :kill)
      assert_receive {:DOWN, ^monitor, :process, ^worker, :killed}, 5_000
    end
  end

  defp journals(root), do: Path.wildcard(Path.join(root, "private/**/journal.json"))
end

# end of pack_transaction_recovery_test.exs
