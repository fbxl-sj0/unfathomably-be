# Unfathomably emoji storage qualification
# File: atomic_install_test.exs
# Purpose: Prove complete, no-clobber file publication and owned staging cleanup.
# Owns private test files, not HTTP admission or production media replication.

defmodule Pleroma.Emoji.AtomicInstallTest do
  use ExUnit.Case, async: true

  alias Pleroma.Emoji.AtomicInstall

  setup do
    root =
      Path.join(System.tmp_dir!(), "uf-atomic-053-#{Base.encode16(:crypto.strong_rand_bytes(8))}")

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf!(root) end)
    %{root: root, target: Path.join(root, "emoji.png")}
  end

  test "publishes complete bytes and removes its staging file", %{root: root, target: target} do
    assert {:ok, :created} = AtomicInstall.write_new("complete bytes", target)
    assert File.read!(target) == "complete bytes"
    assert File.ls!(root) == ["emoji.png"]
  end

  test "never replaces an existing file", %{root: root, target: target} do
    File.write!(target, "working")
    assert {:ok, :existing} = AtomicInstall.write_new("replacement", target)
    assert File.read!(target) == "working"
    assert File.ls!(root) == ["emoji.png"]
  end

  test "a directory is not a successfully installed image", %{root: root, target: target} do
    File.mkdir!(target)
    assert {:error, :eexist} = AtomicInstall.write_new("replacement", target)
    assert File.dir?(target)
    assert File.ls!(root) == ["emoji.png"]
  end

  test "does not follow or replace an existing symlink", %{root: root, target: target} do
    original = Path.join(root, "original.png")
    File.write!(original, "working")
    File.ln_s!(original, target)

    assert {:error, :eexist} = AtomicInstall.write_new("replacement", target)
    assert File.read!(original) == "working"
    assert {:ok, %File.Stat{type: :symlink}} = File.lstat(target)
    assert Enum.sort(File.ls!(root)) == ["emoji.png", "original.png"]
  end

  test "returns missing-directory errors without creating other files", %{root: root} do
    assert {:error, :enoent} =
             AtomicInstall.write_new("body", Path.join([root, "missing", "emoji.png"]))

    assert File.ls!(root) == []
  end

  test "independent writers publish one complete winner", %{root: root, target: target} do
    parent = self()
    # More independent writers than the worker pool: correctness must come
    # from the filesystem operation, not process scheduling or a global lock.
    bodies = for index <- 1..16, do: String.duplicate("writer-#{index};", 100)

    tasks =
      Enum.map(bodies, fn body ->
        Task.async(fn ->
          send(parent, {:ready, self()})

          receive do
            :publish -> AtomicInstall.write_new(body, target)
          end
        end)
      end)

    for _task <- tasks, do: assert_receive({:ready, _pid}, 5_000)
    Enum.each(tasks, &send(&1.pid, :publish))
    results = Enum.map(tasks, &Task.await(&1, 5_000))

    assert Enum.count(results, &(&1 == {:ok, :created})) == 1
    assert Enum.count(results, &(&1 == {:ok, :existing})) == 15
    assert File.read!(target) in bodies
    assert File.ls!(root) == ["emoji.png"]
  end

  test "rejects non-binary bodies without filesystem writes", %{root: root, target: target} do
    assert {:error, :einval} = AtomicInstall.write_new(nil, target)
    assert File.ls!(root) == []
  end

  test "rejects non-binary destinations", %{root: root} do
    assert {:error, :einval} = AtomicInstall.write_new("body", nil)
    assert File.ls!(root) == []
  end

  test "rejects an empty destination", %{root: root} do
    assert {:error, :einval} = AtomicInstall.write_new("body", "")
    assert File.ls!(root) == []
  end

  test "supports a caller-created nested directory", %{root: root} do
    nested = Path.join(root, "nested")
    File.mkdir!(nested)
    target = Path.join(nested, "emoji.png")

    assert {:ok, :created} = AtomicInstall.write_new("nested image", target)
    assert File.read!(target) == "nested image"
    assert File.ls!(nested) == ["emoji.png"]
  end
end

# end of atomic_install_test.exs
