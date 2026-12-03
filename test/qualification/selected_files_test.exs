# Project: Unfathomably private qualification
# File: selected_files_test.exs
# Purpose: Exercise source selection boundaries before application boot.
# Responsibilities: Exact input, identity, path and resource-limit controls.
# Does not connect to production or create protocol-visible content.

Code.require_file(Path.expand("../../build_scripts/qualification-files.ex", __DIR__))

defmodule Qualification.SelectedFilesTest do
  use ExUnit.Case, async: true

  alias Pleroma.Qualification.Files

  @invalid_selections [
    {"a non-array selection", "{}"},
    {"an empty selection", "[]"},
    {"duplicate selected files", "[\"test/sample.exs\",\"test/sample.exs\"]"},
    {"non-string selected files", "[\"test/sample.exs\",5]"},
    {"malformed selection JSON", "["},
    {"absolute selected paths", "[\"/tmp/test/sample.exs\"]"},
    {"option-shaped selected paths", "[\"--check-formatted\"]"},
    {"parent traversal", "[\"test/../sample.exs\"]"},
    {"dot segments", "[\"test/./sample.exs\"]"},
    {"empty path segments", "[\"test//sample.exs\"]"},
    {"glob-shaped selected paths", "[\"test/*.exs\"]"},
    {"non-test selected paths", "[\"lib/sample.exs\"]"},
    {"non-script selected files", "[\"test/sample.ex\"]"}
  ]

  setup do
    temporary = Path.join(System.tmp_dir!(), "uf-selection-#{System.unique_integer([:positive])}")
    root = Path.join(temporary, "source")
    File.mkdir_p!(Path.join(root, "test"))
    body = "# private selected-file fixture\n"
    file = Path.join(root, "test/sample.exs")
    foundation = Path.join(temporary, "owned.sha256")
    File.write!(file, body)
    File.write!(foundation, pin(body, "test/sample.exs"))

    on_exit(fn -> File.rm_rf!(temporary) end)
    {:ok, root: root, source_file: file, foundation: foundation, body: body, temporary: temporary}
  end

  test "accepts one explicitly pinned test", context do
    assert select(context, ["test/sample.exs"]) == ["test/sample.exs"]
  end

  test "preserves explicit selection order", context do
    File.write!(Path.join(context.root, "test/second.exs"), context.body)
    File.write!(context.foundation, pin(context.body, "test/second.exs"), [:append])

    assert select(context, ["test/second.exs", "test/sample.exs"]) ==
             ["test/second.exs", "test/sample.exs"]
  end

  for {label, encoded} <- @invalid_selections do
    test "refuses #{label}", context do
      assert_raise ArgumentError, fn ->
        Files.select(context.root, context.foundation, unquote(encoded))
      end
    end
  end

  test "refuses oversized selection JSON", context do
    assert_raise ArgumentError, fn ->
      Files.select(context.root, context.foundation, String.duplicate(" ", 65_537))
    end
  end

  test "refuses excessive selected file counts", context do
    files = Enum.map(1..257, &"test/case_#{&1}.exs")
    assert_raise ArgumentError, fn -> select(context, files) end
  end

  test "refuses existing files absent from the foundation", context do
    File.write!(Path.join(context.root, "test/unowned.exs"), context.body)
    assert_raise ArgumentError, fn -> select(context, ["test/unowned.exs"]) end
  end

  test "refuses changed selected source", context do
    File.write!(context.source_file, "# changed fixture\n")
    assert_raise ArgumentError, fn -> select(context, ["test/sample.exs"]) end
  end

  test "refuses missing selected source", context do
    File.rm!(context.source_file)
    assert_raise ArgumentError, fn -> select(context, ["test/sample.exs"]) end
  end

  test "refuses symlinked selected files", context do
    external = Path.join(context.temporary, "external.exs")
    File.write!(external, context.body)
    File.rm!(context.source_file)
    File.ln_s!(external, context.source_file)
    assert_raise ArgumentError, fn -> select(context, ["test/sample.exs"]) end
  end

  test "refuses symlinked selected directories", context do
    external = Path.join(context.temporary, "external")
    File.mkdir!(external)
    File.write!(Path.join(external, "linked.exs"), context.body)
    File.ln_s!(external, Path.join(context.root, "test/linked"))
    File.write!(context.foundation, pin(context.body, "test/linked/linked.exs"), [:append])

    assert_raise ArgumentError, fn -> select(context, ["test/linked/linked.exs"]) end
  end

  test "refuses a symlinked selection root", context do
    alias_root = Path.join(context.temporary, "alias")
    File.ln_s!(context.root, alias_root)

    assert_raise ArgumentError, fn ->
      Files.select(alias_root, context.foundation, JSON.encode!(["test/sample.exs"]))
    end
  end

  test "refuses malformed manifest digests", context do
    File.write!(context.foundation, String.duplicate("g", 64) <> "  test/sample.exs\n")
    assert_raise ArgumentError, fn -> select(context, ["test/sample.exs"]) end
  end

  test "refuses duplicate manifest owners", context do
    File.write!(context.foundation, pin(context.body, "test/sample.exs"), [:append])
    assert_raise ArgumentError, fn -> select(context, ["test/sample.exs"]) end
  end

  test "refuses oversized selected source", context do
    oversized = String.duplicate("x", 2_097_153)
    File.write!(context.source_file, oversized)
    File.write!(context.foundation, pin(oversized, "test/sample.exs"))
    assert_raise ArgumentError, fn -> select(context, ["test/sample.exs"]) end
  end

  test "refuses oversized source manifests", context do
    File.write!(context.foundation, String.duplicate("x", 1_048_577))
    assert_raise ArgumentError, fn -> select(context, ["test/sample.exs"]) end
  end

  defp select(context, files) do
    Files.select(context.root, context.foundation, JSON.encode!(files))
  end

  defp pin(body, relative) do
    digest = :crypto.hash(:sha256, body) |> Base.encode16(case: :lower)
    digest <> "  " <> relative <> "\n"
  end
end

# end of selected_files_test.exs
