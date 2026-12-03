# Unfathomably source-bound qualification
# ---------------------------------------
# File: qualification-pure.exs
# Purpose: Run small source-owned module contracts without booting the backend.
# Responsibilities: bound inputs, compile current sources, record actual cases.
# This file does not start databases, supervise applications, or replace release gates.

defmodule Unfathomably.Qualification.PureFormatter do
  use GenServer

  def init(_options), do: {:ok, []}

  def handle_cast({:test_finished, %ExUnit.Test{} = test}, cases) do
    config = :persistent_term.get({__MODULE__, :config})
    file = Path.relative_to(test.tags.file, config.root)
    name = test.name |> Atom.to_string() |> String.replace_prefix("test ", "")

    status =
      case test.state do
        nil -> "passed"
        {:skipped, _reason} -> "skipped"
        {:excluded, _reason} -> "excluded"
        _failure -> "failed"
      end

    result = %{id: file <> ":" <> name, file: file, status: status}
    {:noreply, [result | cases]}
  end

  def handle_cast({:suite_finished, _timings}, cases) do
    config = :persistent_term.get({__MODULE__, :config})

    File.write!(
      config.report,
      Jason.encode!(
        %{schema: 1, cases: Enum.reverse(cases), inventory: config.inventory},
        pretty: true
      )
    )

    {:noreply, cases}
  end

  def handle_cast(_event, cases), do: {:noreply, cases}
end

defmodule Unfathomably.Qualification.Pure do
  alias Unfathomably.Qualification.PureFormatter

  # These checks are deliberately smaller than an application qualification.
  @maximum_files 64
  @maximum_file_bytes 131_072
  @maximum_cases 256
  @backend_apps [:pleroma, :oban, :phoenix]

  def run([root, inventory_path, report]) do
    root = Path.expand(root)
    report = Path.expand(report)

    if File.exists?(report), do: raise("Refusing an existing evidence report")
    if File.lstat!(root).type != :directory, do: raise("Source root is not a directory")

    inventory_file = owned_file!(root, inventory_path)
    inventory = inventory_file |> File.read!() |> Jason.decode!()

    %{"schema" => 1, "sources" => sources, "tests" => tests, "cases" => cases} = inventory
    validate_files!(sources, ".ex")
    validate_files!(tests, ".exs")
    validate_cases!(cases, tests)

    inputs = Enum.uniq([inventory_path | sources ++ tests])
    before = identity!(root, inputs)
    assert_backend_stopped!()
    bootstrap = prepare_code_paths!(root)
    assert_backend_stopped!()

    # The formatter is one serial event consumer, even for asynchronous tests.
    # Its per-VM configuration is installed before ExUnit starts and disappears
    # when this dedicated qualification process exits.
    :persistent_term.put(
      {PureFormatter, :config},
      %{
        root: root,
        report: report,
        inventory: Enum.map(cases, &Map.put(&1, "selected", true))
      }
    )

    ExUnit.start(autorun: false, formatters: [PureFormatter], seed: 0)

    Enum.each(sources, fn source -> compile!(owned_file!(root, source), :source) end)
    Enum.each(tests, fn test -> compile!(owned_file!(root, test), :test) end)

    result = ExUnit.run()
    assert_backend_stopped!()
    after_identity = identity!(root, inputs)
    if before != after_identity, do: raise("Source identity changed during the probe")

    report_data = report |> File.read!() |> Jason.decode!()
    actual = Enum.map(report_data["cases"], & &1["id"])
    expected = Enum.map(cases, & &1["id"])

    complete? =
      result.failures == 0 and Map.get(result, :skipped, 0) == 0 and
        Map.get(result, :excluded, 0) == 0 and result.total == length(expected) and
        Enum.sort(actual) == Enum.sort(expected) and
        Enum.all?(report_data["cases"], &(&1["status"] == "passed"))

    report_data =
      Map.merge(report_data, %{
        "scope" => "pure_modules",
        "source_before" => before,
        "source_after" => after_identity,
        "runtime" => %{elixir: System.version(), otp: System.otp_release()},
        "bootstrap" => bootstrap,
        "counts" => result,
        "complete" => complete?
      })

    File.write!(report, Jason.encode!(report_data, pretty: true))
    IO.puts("Pure module contracts: #{length(actual)} executed; complete=#{complete?}")
    if complete?, do: 0, else: 1
  end

  def run(_args), do: raise("Usage: qualification-pure.exs ROOT INVENTORY REPORT")

  # Warm dependency paths may include an old project build. Load only the
  # unexecuted Repo metadata used by Ecto query macros, then remove that path.
  # Selected sources still compile normally, with redefinition warnings fatal.
  defp prepare_code_paths!(root) do
    project = Path.join(root, "_build/test/lib/pleroma/ebin")

    paths =
      Enum.filter(:code.get_path(), fn path ->
        Path.expand(List.to_string(path)) == project
      end)

    if paths != [], do: Code.ensure_loaded!(Pleroma.Repo)
    Enum.each(paths, &:code.del_path/1)

    if Enum.any?(:code.get_path(), &(Path.expand(List.to_string(&1)) == project)) do
      raise("Warm project code path survived pure qualification bootstrap")
    end

    %{project_path_excluded: true, repo_metadata_preloaded: paths != []}
  end

  defp compile!(file, kind) do
    {_modules, diagnostics} =
      Code.with_diagnostics(fn ->
        if kind == :source, do: Code.compile_file(file), else: Code.require_file(file)
      end)

    warnings = Enum.filter(diagnostics, &(&1.severity == :warning))

    if warnings != [] do
      detail =
        warnings
        |> Enum.take(8)
        |> Enum.map_join("\n", &(to_string(&1.message) |> String.slice(0, 1_024)))

      raise("Compilation warnings in #{file}:\n#{detail}")
    end
  end

  defp validate_files!(files, extension) do
    unless is_list(files) and files != [] and length(files) <= @maximum_files and
             length(Enum.uniq(files)) == length(files) and
             Enum.all?(files, &(is_binary(&1) and String.ends_with?(&1, extension))) do
      raise("Invalid pure-module file inventory")
    end
  end

  defp validate_cases!(cases, tests) do
    unless is_list(cases) and cases != [] and length(cases) <= @maximum_cases and
             Enum.all?(cases, fn
               %{"file" => file, "id" => id} ->
                 file in tests and is_binary(id) and byte_size(id) <= 4_096 and
                   String.starts_with?(id, file <> ":")

               _other ->
                 false
             end) do
      raise("Invalid pure-module case inventory")
    end

    ids = Enum.map(cases, & &1["id"])
    if length(Enum.uniq(ids)) != length(ids), do: raise("Duplicate case identifiers")

    if Enum.sort(Enum.uniq(Enum.map(cases, & &1["file"]))) != Enum.sort(tests) do
      raise("Every test file must have registered cases")
    end
  end

  defp owned_file!(root, relative) when is_binary(relative) do
    parts = Path.split(relative)

    if Path.type(relative) != :relative or parts == [] or
         Enum.any?(parts, &(&1 in [".", ".."])) do
      raise("Expected a contained relative source path")
    end

    file =
      Enum.reduce(parts, root, fn part, parent ->
        candidate = Path.join(parent, part)
        if File.lstat!(candidate).type == :symlink, do: raise("Symlinked source input")
        candidate
      end)

    stat = File.stat!(file)

    if stat.type != :regular or stat.size > @maximum_file_bytes do
      raise("Source input is not a bounded regular file")
    end

    file
  end

  defp owned_file!(_root, _relative), do: raise("Source path must be a string")

  defp identity!(root, inputs) do
    Enum.map(inputs, fn relative ->
      digest = root |> owned_file!(relative) |> File.read!() |> then(&:crypto.hash(:sha256, &1))
      %{file: relative, sha256: Base.encode16(digest, case: :lower)}
    end)
  end

  defp assert_backend_stopped! do
    apps = Application.started_applications() |> Enum.map(&elem(&1, 0))

    if Enum.any?(@backend_apps, &(&1 in apps)) or Process.whereis(Pleroma.Repo) do
      raise("Pure qualification requires a stopped backend and Repo")
    end
  end
end

try do
  System.argv() |> Unfathomably.Qualification.Pure.run() |> System.halt()
rescue
  error ->
    IO.puts(:stderr, Exception.format(:error, error, __STACKTRACE__))
    System.halt(1)
end

# end of qualification-pure.exs
