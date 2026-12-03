# Project: Unfathomably qualification tooling
# File: qualification-exunit.exs
# Purpose: Produce complete, case-level evidence from a guarded ExUnit run.
# Responsibilities: Explicit inventory, real completion and exclusion accounting.
# Does not create/drop databases, hide failures or substitute focus tests for HA.

# mix run --no-start reaches this guard before any application-owned cleanup.
Pleroma.QualificationSafety.assert_private!(Application.fetch_env!(:pleroma, Pleroma.Repo))
scope = System.get_env("UNFATHOMABLY_QUALIFICATION_SCOPE", "ha")
unless scope in ["ha", "unit"], do: raise(ArgumentError, "unknown qualification scope")
report_path = System.fetch_env!("UNFATHOMABLY_QUALIFICATION_REPORT")

Pleroma.QualificationSafety.assert_path!(
  System.fetch_env!("UNFATHOMABLY_QUALIFICATION_ROOT"),
  report_path
)

if File.exists?(report_path), do: raise(ArgumentError, "qualification report already exists")

files =
  case System.get_env("UNFATHOMABLY_QUALIFICATION_FILES") do
    nil when scope == "ha" ->
      [
        "test/pleroma/qualification_cluster_test.exs",
        "test/pleroma/qualification_safety_test.exs",
        "test/pleroma/qualification_application_test.exs",
        "test/pleroma/qualification_event_test.exs"
      ]

    nil ->
      filters = Mix.Project.config()[:test_ignore_filters] || []

      Path.wildcard("test/**/*_test.exs")
      |> Enum.reject(fn file -> Enum.any?(filters, &Regex.match?(&1, file)) end)

    json ->
      Jason.decode!(json)
  end

unless is_list(files) and files != [] and Enum.uniq(files) == files,
  do: raise(ArgumentError, "test file inventory is empty or duplicated")

Enum.each(files, fn file ->
  unless is_binary(file) and String.starts_with?(file, "test/") and File.regular?(file) and
           not String.contains?(file, ".."),
         do: raise(ArgumentError, "invalid or missing test file")
end)

if scope == "ha" do
  # The HA parent runs real committed application work and background readers.
  # A manual Sandbox pool needs per-test ownership and cannot host that parent.
  # Unit tests retain their ordinary Sandbox/Mox contract in the other branch.
  repo =
    Application.fetch_env!(:pleroma, Pleroma.Repo)
    |> Keyword.put(:pool, DBConnection.ConnectionPool)

  Application.put_env(:pleroma, Pleroma.Repo, repo)
  Application.put_env(:pleroma, :cachex, provider: Pleroma.CachexProxy)

  # Native workflows must exercise the actual pipeline. The ordinary test
  # configuration deliberately selects mocks, including organizer attendance.
  Application.put_env(:pleroma, :pipeline,
    activity_pub: Pleroma.Web.ActivityPub.ActivityPub,
    config: Pleroma.Config,
    mrf: Pleroma.Web.ActivityPub.MRF,
    object_validator: Pleroma.Web.ActivityPub.ObjectValidator,
    side_effects: Pleroma.Web.ActivityPub.SideEffects,
    federator: Pleroma.Web.Federator
  )
end

# Prepare schema in the marked namespace before fixture reset or application
# startup. Keep the ordinary unapplied-migration boot guard enabled.
applied_versions = Pleroma.QualificationSchema.prepare!()
schema_report = Path.join(Path.dirname(report_path), "schema-migrations.json")

Pleroma.QualificationSafety.assert_path!(
  System.fetch_env!("UNFATHOMABLY_QUALIFICATION_ROOT"),
  schema_report
)

File.write!(schema_report, Jason.encode!(%{applied_versions: applied_versions}), [:exclusive])

# Each unit cohort starts from the same empty application fixture baseline.
# This runs before application startup, only after the marked namespace guard.
# HA runs keep their committed cross-node fixtures and never use this reset.
if scope == "unit", do: Pleroma.QualificationFixtures.reset!()

wire_endpoint? =
  scope == "unit" and "test/pleroma/integration/mastodon_websocket_test.exs" in files

if wire_endpoint? do
  # Ordinary private cohorts keep HTTP disabled. Real-socket streaming tests
  # need an actual listener, confined to the already-verified network namespace.
  # Never enable this through production configuration or the HA parent scope.
  endpoint = Application.fetch_env!(:pleroma, Pleroma.Web.Endpoint)

  endpoint =
    endpoint
    |> Keyword.put(:server, true)
    |> Keyword.put(:http, ip: {127, 0, 0, 1}, port: 4001)
    |> Keyword.put(:url, host: "localhost", port: 4001, scheme: "http")

  Application.put_env(:pleroma, Pleroma.Web.Endpoint, endpoint)
end

{:ok, _} = Application.ensure_all_started(:pleroma)

if wire_endpoint? do
  # Fail at setup, not as dozens of misleading connection-refused assertions.
  case :gen_tcp.connect({127, 0, 0, 1}, 4001, [:binary, active: false], 1_000) do
    {:ok, socket} -> :gen_tcp.close(socket)
    {:error, reason} -> raise "private streaming listener did not start: #{inspect(reason)}"
  end
end

if scope == "ha",
  do: ExUnit.start(autorun: false),
  else: Code.require_file("test/test_helper.exs")

exclusions = if scope == "ha", do: [], else: [:federated, :erratic, :ha_qualification]

ExUnit.configure(
  autorun: false,
  exclude: exclusions,
  include: [],
  max_cases: 1,
  formatters: [ExUnit.CLIFormatter, Pleroma.QualificationFormatter]
)

inventory =
  files
  |> Enum.flat_map(fn file ->
    Code.require_file(file)
    |> Enum.flat_map(fn {module, _} ->
      if function_exported?(module, :__ex_unit__, 0) do
        Enum.map(module.__ex_unit__().tests, fn test ->
          excluded = Enum.find(exclusions, &Map.get(test.tags, &1, false))

          if scope == "ha" and not test.tags[:ha_qualification],
            do: raise(ArgumentError, "HA scope includes an untagged test")

          %{
            id: "#{module}:#{test.name}",
            file: file,
            selected: is_nil(excluded),
            exclusion: if(excluded, do: Atom.to_string(excluded), else: nil)
          }
        end)
      else
        []
      end
    end)
  end)
  |> Enum.sort_by(& &1.id)

ids = Enum.map(inventory, & &1.id)

unless ids != [] and ids == Enum.uniq(ids) and Enum.any?(inventory, & &1.selected),
  do: raise(ArgumentError, "test inventory is empty or duplicated")

Enum.each(files, fn file ->
  unless Enum.any?(inventory, &(&1.file == file)),
    do: raise(ArgumentError, "test file registered no cases")
end)

Application.put_env(:pleroma, :qualification_report, %{
  inventory: inventory,
  scope: scope,
  path: report_path,
  source_digest: System.fetch_env!("UNFATHOMABLY_QUALIFICATION_SOURCE_DIGEST")
})

outcome = ExUnit.run()
report = report_path |> File.read!() |> Jason.decode!()
selected_count = Enum.count(inventory, & &1.selected)
observed_ids = Enum.map(report["cases"], & &1["id"])
expected_ids = inventory |> Enum.filter(& &1.selected) |> Enum.map(& &1.id)

unless outcome.failures == 0 and outcome.skipped == 0 and
         length(report["cases"]) == selected_count and observed_ids == expected_ids and
         Enum.all?(report["cases"], &(&1["status"] == "passed")) do
  System.halt(1)
end

# end of qualification-exunit.exs
