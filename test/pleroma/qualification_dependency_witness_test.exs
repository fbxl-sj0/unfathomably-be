# Project: Unfathomably private dependency qualification
# File: qualification_dependency_witness_test.exs
# Purpose: Exercise real shell admission against tiny, disposable build fixtures.
# Responsibilities: Input, artifact, tool, environment and interrupted-build controls.
# Does not mock production qualification, compile dependencies or publish content.

defmodule Pleroma.QualificationDependencyWitnessTest do
  use ExUnit.Case, async: false

  @witness Path.expand("../../build_scripts/qualification-dependency-witness.sh", __DIR__)

  setup do
    parent = Path.expand(System.tmp_dir!())
    root = Path.join(parent, "uf-dependency-witness-#{System.unique_integer([:positive])}")
    source = Path.join(root, "source")
    tools = Path.join(root, "tools")

    files = %{
      "mix.exs" => "project input",
      "mix.lock" => "dependency lock",
      ".tool-versions" => "elixir 1.20.1-otp-29\nerlang 29.0.2\n",
      "config/test.exs" => "private configuration",
      "build_scripts/qualification-private.sh" => "private launcher",
      "deps/example/src/example.ex" => "dependency source",
      "vendor/cowlib/src/cowlib.erl" => "vendored source",
      "vendor/gun/src/gun.erl" => "vendored gun",
      "_build/test/lib/example/ebin/example.beam" => "compiled dependency",
      "_build/test/lib/example/ebin/example.app" => "dependency application",
      "_build/test/lib/example/.mix/compile.elixir" => "dependency manifest",
      "lib/example.ex" => "application source",
      "_build/test/lib/pleroma/ebin/pleroma.beam" => "application artifact",
      "_build/test/lib/pleroma/.mix/compile.elixir" => "application manifest"
    }

    Enum.each(files, fn {relative, value} -> put(source, relative, value) end)
    put(tools, "lib/elixir/ebin/elixir.beam", "compiler module")
    put(tools, "lib/mix/ebin/mix.beam", "mix compiler module")
    put(tools, "erts-17.0.2/bin/beam.smp", "private VM")
    put(tools, "version", "1.20.1")

    probe = """
    #!/usr/bin/env bash
    set -euo pipefail
    root=$(dirname "$(dirname "$0")")
    version=$(cat "$root/version")
    printf 'schema=1\nelixir=%s\nmix=%s\notp=29\nerts=17.0.2\nelixir_lib=%s/lib\notp_root=%s\nerts_bin=%s/erts-17.0.2/bin\n' "$version" "$version" "$root" "$root" "$root"
    """

    for name <- ["mix", "elixir", "erl"] do
      file = put(tools, "bin/#{name}", probe)
      File.chmod!(file, 0o700)
    end

    on_exit(fn ->
      unless Path.dirname(root) == parent and
               String.starts_with?(Path.basename(root), "uf-dependency-witness-") do
        raise "refusing fixture cleanup outside its owned directory"
      end

      File.rm_rf!(root)
    end)

    # Mix exports its own home/archive settings to ports. Disposable compiler
    # fixtures must not inherit those external build locations.
    cleared =
      ~w(MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_EXS MIX_TARGET MIX_HOME MIX_ARCHIVES MIX_REBAR3)
      |> Enum.map(&{&1, nil})

    env =
      cleared ++
        [
          {"MIX_ENV", "test"},
          {"HOME", Path.join(root, "home")},
          {"PATH", "#{tools}/bin:/usr/bin:/bin"}
        ]

    {:ok, %{root: root, source: source, tools: tools, env: env}}
  end

  defp put(root, relative, value) do
    file = Path.join(root, relative)
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, value)
    file
  end

  defp run(ctx, operation, extra \\ [], env \\ []) do
    System.cmd("/usr/bin/bash", [@witness, operation, ctx.source] ++ extra,
      env: ctx.env ++ env,
      stderr_to_stdout: true
    )
  end

  defp seal(ctx) do
    {key, 0} = run(ctx, "seal")
    assert String.match?(String.trim(key), ~r/\A[a-f0-9]{64}\z/)
    String.trim(key)
  end

  defp assert_miss(ctx, env \\ []) do
    assert {_, 10} = run(ctx, "check", [], env)
  end

  defp witness(ctx), do: Path.join(ctx.source, "_build/test/.qualification-dependencies.tsv")

  defp edit_witness(ctx, transform) do
    file = witness(ctx)
    File.write!(file, transform.(File.read!(file)))
  end

  test "a missing dependency witness requires a full check", ctx do
    assert_miss(ctx)
  end

  test "unchanged dependency inputs and artifacts retain the witness", ctx do
    key = seal(ctx)
    assert {key <> "\n", 0} == run(ctx, "check")
  end

  test "dependency source changes invalidate reuse", ctx do
    seal(ctx)
    put(ctx.source, "deps/example/src/example.ex", "changed source")
    assert_miss(ctx)
  end

  test "security vendored source changes invalidate reuse", ctx do
    seal(ctx)
    put(ctx.source, "vendor/cowlib/src/cowlib.erl", "changed vendored source")
    assert_miss(ctx)
  end

  test "corrupt dependency beams invalidate reuse", ctx do
    seal(ctx)
    put(ctx.source, "_build/test/lib/example/ebin/example.beam", "damaged artifact")
    assert_miss(ctx)
  end

  test "deleted dependency artifacts invalidate reuse", ctx do
    seal(ctx)
    File.rm!(Path.join(ctx.source, "_build/test/lib/example/ebin/example.beam"))
    assert_miss(ctx)
  end

  test "an additional dependency build invalidates reuse", ctx do
    seal(ctx)
    put(ctx.source, "_build/test/lib/extra/ebin/extra.beam", "unowned extra build")
    assert_miss(ctx)
  end

  test "project dependency declarations invalidate reuse", ctx do
    seal(ctx)
    put(ctx.source, "mix.exs", "changed project")
    assert_miss(ctx)
  end

  test "lockfile changes invalidate reuse", ctx do
    seal(ctx)
    put(ctx.source, "mix.lock", "changed lock")
    assert_miss(ctx)
  end

  test "configuration changes invalidate reuse", ctx do
    seal(ctx)
    put(ctx.source, "config/test.exs", "changed config")
    assert_miss(ctx)
  end

  test "selected tool version changes invalidate reuse", ctx do
    seal(ctx)
    put(ctx.source, ".tool-versions", "changed selection")
    assert_miss(ctx)
  end

  test "application source edits still allow dependency reuse", ctx do
    key = seal(ctx)
    put(ctx.source, "lib/example.ex", "new application code")
    assert {key <> "\n", 0} == run(ctx, "check")
  end

  test "application artifacts do not masquerade as dependency artifacts", ctx do
    key = seal(ctx)
    put(ctx.source, "_build/test/lib/pleroma/ebin/pleroma.beam", "new application build")
    assert {key <> "\n", 0} == run(ctx, "check")
  end

  test "application compiler manifests do not invalidate dependency identity", ctx do
    key = seal(ctx)
    put(ctx.source, "_build/test/lib/pleroma/.mix/compile.elixir", "new application manifest")
    assert {key <> "\n", 0} == run(ctx, "check")
  end

  test "unknown compiler environment values invalidate reuse", ctx do
    seal(ctx)
    assert_miss(ctx, [{"UF_DEPENDENCY_BUILD_OPTION", "changed"}])
  end

  test "native compiler flags invalidate reuse", ctx do
    seal(ctx)
    assert_miss(ctx, [{"CFLAGS", "-DNEW_NATIVE_OPTION"}])
  end

  test "qualification result paths do not invalidate dependency identity", ctx do
    key = seal(ctx)

    env = [
      {"UNFATHOMABLY_QUALIFICATION_REPORT", "different-results.json"},
      {"UNFATHOMABLY_QUALIFICATION_SOURCE_DIGEST", "new-app-digest"}
    ]

    assert {key <> "\n", 0} == run(ctx, "check", [], env)
  end

  test "selected compiler executables invalidate reuse", ctx do
    seal(ctx)
    file = Path.join(ctx.tools, "bin/mix")
    File.write!(file, File.read!(file) <> "\n# compiler update\n")
    assert_miss(ctx)
  end

  test "compiler module changes invalidate reuse", ctx do
    seal(ctx)
    put(ctx.tools, "lib/elixir/ebin/elixir.beam", "changed compiler module")
    assert_miss(ctx)
  end

  test "reported VM and compiler versions invalidate reuse", ctx do
    seal(ctx)
    put(ctx.tools, "version", "1.20.2")
    assert_miss(ctx)
  end

  test "an unknown witness schema cannot authorize reuse", ctx do
    seal(ctx)
    edit_witness(ctx, &String.replace(&1, "schema\t1", "schema\t2"))
    assert_miss(ctx)
  end

  test "a truncated witness cannot authorize reuse", ctx do
    seal(ctx)
    edit_witness(ctx, &String.trim_trailing(&1, "\n"))
    assert_miss(ctx)
  end

  test "expired witnesses require a fresh full dependency check", ctx do
    seal(ctx)
    timestamp = System.system_time(:second) - 86_401
    edit_witness(ctx, &Regex.replace(~r/created\t[0-9]+/, &1, "created\t#{timestamp}"))
    assert_miss(ctx)
  end

  test "future witness times cannot authorize reuse", ctx do
    seal(ctx)
    timestamp = System.system_time(:second) + 60
    edit_witness(ctx, &Regex.replace(~r/created\t[0-9]+/, &1, "created\t#{timestamp}"))
    assert_miss(ctx)
  end

  test "a changed witness fingerprint cannot authorize reuse", ctx do
    seal(ctx)

    edit_witness(
      ctx,
      &Regex.replace(~r/fingerprint\t[a-f0-9]+/, &1, "fingerprint\t" <> String.duplicate("0", 64))
    )

    assert_miss(ctx)
  end

  test "witnesses cannot be moved to another source root", ctx do
    seal(ctx)
    old_source = ctx.source
    new_source = old_source <> "-renamed"
    File.rename!(old_source, new_source)
    assert_miss(%{ctx | source: new_source})
  end

  test "internal dependency build links remain usable", ctx do
    File.ln_s!("../../../../deps/example", Path.join(ctx.source, "_build/test/lib/example/src"))
    key = seal(ctx)
    assert {key <> "\n", 0} == run(ctx, "check")
  end

  test "retargeted internal dependency links invalidate reuse", ctx do
    link = Path.join(ctx.source, "_build/test/lib/example/src")
    File.ln_s!("../../../../deps/example", link)
    seal(ctx)
    File.rm!(link)
    File.ln_s!("../../../../vendor/cowlib", link)
    assert_miss(ctx)
  end

  test "external dependency links are refused rather than hashed incompletely", ctx do
    seal(ctx)
    File.ln_s!(ctx.tools, Path.join(ctx.source, "deps/external"))
    assert {_, 2} = run(ctx, "check")
  end

  test "nonregular dependency files fail without blocking on reads", ctx do
    seal(ctx)
    assert {_, 0} = System.cmd("/usr/bin/mkfifo", [Path.join(ctx.source, "deps/pipe")])
    assert {_, 2} = run(ctx, "check")
  end

  test "missing required project inputs refuse reuse", ctx do
    seal(ctx)
    File.rm!(Path.join(ctx.source, "mix.lock"))
    assert {_, 2} = run(ctx, "check")
  end

  test "an interrupted reused build cannot leave an eligible witness", ctx do
    key = seal(ctx)
    assert {_, 0} = run(ctx, "invalidate")
    put(ctx.source, "deps/example/src/example.ex", "changed during compile")
    assert {_, 2} = run(ctx, "seal", [key])
    assert_miss(ctx)
  end

  test "mtime only changes do not pretend content changed", ctx do
    key = seal(ctx)
    File.touch!(Path.join(ctx.source, "deps/example/src/example.ex"), {{2020, 1, 1}, {0, 0, 0}})
    assert {key <> "\n", 0} == run(ctx, "check")
  end

  test "dependency compiler manifests are bound alongside beams", ctx do
    seal(ctx)
    put(ctx.source, "_build/test/lib/example/.mix/compile.elixir", "changed dependency manifest")
    assert_miss(ctx)
  end

  test "a failed selected tool probe cannot authorize reuse", ctx do
    seal(ctx)
    file = put(ctx.tools, "bin/elixir", "#!/bin/sh\nexit 9\n")
    File.chmod!(file, 0o700)
    assert {_, 9} = run(ctx, "check")
  end

  test "actual compiler launchers behind stable shims are bound", ctx do
    shims = Path.join(ctx.root, "shims")

    for name <- ["mix", "elixir", "erl"] do
      file = put(shims, name, "#!/bin/sh\nexec \"#{ctx.tools}/bin/#{name}\" \"$@\"\n")
      File.chmod!(file, 0o700)
    end

    env = List.keystore(ctx.env, "PATH", 0, {"PATH", "#{shims}:/usr/bin:/bin"})
    wrapped = %{ctx | env: env}
    seal(wrapped)
    file = Path.join(ctx.tools, "bin/mix")
    File.write!(file, File.read!(file) <> "\n# selected launcher update\n")
    assert_miss(wrapped)
  end

  test "default Mix archive content is bound alongside compiler modules", ctx do
    home = Path.join(ctx.root, "home")
    put(home, ".mix/archives/private/ebin/private.beam", "selected archive")
    seal(ctx)
    put(home, ".mix/archives/private/ebin/private.beam", "changed archive")
    assert_miss(ctx)
  end

  test "external build roots remain refused rather than bypassed", ctx do
    seal(ctx)
    assert {_, 2} = run(ctx, "check", [], [{"MIX_BUILD_ROOT", ctx.root}])
  end

  test "external archive overrides remain refused rather than bypassed", ctx do
    seal(ctx)
    assert {_, 2} = run(ctx, "check", [], [{"MIX_ARCHIVES", ctx.tools}])
  end
end

# end of qualification_dependency_witness_test.exs
