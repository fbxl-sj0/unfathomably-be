# Project: Unfathomably backend
# File: mix.exs
# Purpose: Define the build, dependencies and release configuration.
# Responsibilities: Toolchain contracts, build tasks and package metadata.
# This file does not contain instance secrets or application runtime behavior.
defmodule Pleroma.Mixfile do
  use Mix.Project

  @build_name "unfathomably-be"

  def project do
    [
      app: :pleroma,
      name: "unfathomably-be",
      compat_name: "unfathomably-be",
      version: version("3.9.0"),
      elixir: "~> 1.20",
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: Mix.compilers(),
      elixirc_options: [
        warnings_as_errors: warnings_as_errors(),
        prune_code_paths: false,
        no_warn_undefined: [:eldap, :ex_syslogger]
      ],
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      hex: hex_options(),
      deps: deps(),
      test_coverage: [tool: :covertool, summary: true],
      test_ignore_filters: [
        ~r{test/credo/check/consistency/.*\.ex$},
        ~r{test/fixtures/config/.*\.exs$}
      ],
      # Docs
      homepage_url: "https://github.com/fbxl-sj0/unfathomably-be",
      source_url: "https://github.com/fbxl-sj0/unfathomably-be",
      docs: [
        source_url_pattern:
          "https://github.com/fbxl-sj0/unfathomably-be/blob/main/%{path}#L%{line}",
        logo: "priv/static/images/logo.png",
        extras: docs_extras(),
        groups_for_extras: [
          "Project and policy": [
            "CHANGELOG.md",
            "FEDERATION.md",
            "FEDERATION_TESTING.md",
            "SECURITY.md"
          ],
          "Installation manuals": Path.wildcard("docs/installation/*.md"),
          Configuration: Path.wildcard("docs/configuration/*.md"),
          Administration: Path.wildcard("docs/administration/**/*.md"),
          "unfathomably-be APIs and Mastodon API extensions":
            Path.wildcard("docs/development/API/*.md")
        ],
        main: "readme",
        # ExDoc cannot resolve private implementation modules, dependency types,
        # or links that target the deployed documentation hierarchy. Keep that
        # legacy baseline explicit so every warning outside it remains fatal.
        skip_undefined_reference_warnings_on: docs_reference_warning_allowlist(),
        output: "priv/static/doc"
      ],
      releases: [
        pleroma: [
          include_executables_for: [:unix],
          applications: [ex_syslogger: :load, syslog: :load, eldap: :transient],
          steps: [:assemble, &put_otp_version/1, &copy_files/1, &copy_nginx_config/1],
          config_providers: [{Pleroma.Config.ReleaseRuntimeProvider, []}]
        ]
      ]
    ]
  end

  def put_otp_version(%{path: target_path} = release) do
    File.write!(
      Path.join([target_path, "OTP_VERSION"]),
      Pleroma.OTPVersion.version()
    )

    release
  end

  def copy_files(%{path: target_path} = release) do
    File.cp_r!("./rel/files", target_path)
    release
  end

  def copy_nginx_config(%{path: target_path} = release) do
    File.cp!(
      "./installation/pleroma.nginx",
      Path.join([target_path, "installation", "pleroma.nginx"])
    )

    release
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {Pleroma.Application, []},
      extra_applications: [
        :logger,
        :runtime_tools,
        :comeonin,
        :fast_sanitize,
        :os_mon,
        :ssl,
        :eldap
      ],
      included_applications: included_applications(Mix.env())
    ]
  end

  defp included_applications(:prod), do: [:ex_syslogger]
  defp included_applications(_), do: []

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:benchmark), do: ["lib", "benchmarks", "priv/scrubbers"]
  defp elixirc_paths(:test), do: ["lib", "test/support", "test/fixtures/modules"]
  defp elixirc_paths(_), do: ["lib"]

  defp warnings_as_errors do
    truthy_env?("CI") or truthy_env?("WARNINGS_AS_ERRORS")
  end

  defp truthy_env?(name) do
    System.get_env(name) in ["1", "true", "TRUE", "yes", "YES", "on", "ON"]
  end

  # Specifies OAuth dependencies.
  defp oauth_deps do
    oauth_strategy_packages =
      System.get_env("OAUTH_CONSUMER_STRATEGIES")
      |> to_string()
      |> String.split()
      |> Enum.map(fn strategy_entry ->
        with [_strategy, dependency] <- String.split(strategy_entry, ":") do
          dependency
        else
          [strategy] -> "ueberauth_#{strategy}"
        end
      end)

    for s <- oauth_strategy_packages, do: {String.to_atom(s), ">= 0.0.0"}
  end

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp native_make_command do
    case :os.type() do
      {:unix, platform} when platform in [:dragonfly, :freebsd, :netbsd, :openbsd] ->
        "gmake"

      _ ->
        "make"
    end
  end

  defp deps do
    [
      {:phoenix, "~> 1.8.0"},
      {:tzdata, "~> 1.1"},
      {:plug_cowboy, "~> 2.7"},
      # Cowboy ships the HTTP/1 backpressure fix in the vendored release.
      # Rebar's bare compiler uses Mix-owned dependencies and the packaged config.
      {:cowboy, path: "vendor/cowboy", manager: :rebar3, override: true},
      # Retain the locked Hex Ranch rather than Cowboy's upstream Git spec.
      {:ranch, "~> 2.3", override: true},
      {:phoenix_pubsub, "~> 2.0"},
      {:phoenix_ecto, "~> 4.7"},
      {:ecto_enum, "~> 1.4"},
      {:ecto_sql, "~> 3.14"},
      # Keep numeric parsing and rounding on the security-fixed release line.
      {:decimal, "~> 3.2"},
      {:postgrex, "~> 0.22"},
      {:phoenix_html, "~> 4.4"},
      {:ssl_verify_fun, "~> 1.1.8"},
      {:phoenix_html_helpers, "~> 1.0"},
      {:phoenix_live_reload, "~> 1.6", only: :dev},
      {:phoenix_live_view, "~> 1.2"},
      {:phoenix_live_dashboard, "~> 0.9.0"},
      {:telemetry_metrics, "~> 1.1"},
      {:telemetry_poller, "~> 1.3"},
      {:oban, "~> 2.23"},
      {:gettext, "~> 1.0", override: true},
      {:logger_backends, "~> 1.0"},
      {:bcrypt_elixir, "~> 3.3"},
      {:argon2_elixir, "~> 4.0"},
      {:trailing_format_plug, "~> 0.0.7"},
      {:fast_sanitize, "~> 0.2.0"},
      {:html_entities, "~> 0.5", override: true},
      {:mime, "~> 2.0", override: true},
      {:calendar, "~> 1.0"},
      {:cachex, "~> 4.1"},
      {:ex_hash_ring, "~> 7.0", override: true},
      {:csv, "~> 3.2"},
      {:tesla, "~> 1.23", override: true},
      {:castore, "~> 1.0"},
      # Hackney 4.12 requires IDNA 8. Swoosh still uses the retained
      # utf8_to_ascii/1 compatibility API for international email addresses.
      {:idna, "~> 8.0.0", override: true},
      # erlang.mk may generate rebar.config; keep clean and warm builds on Make.
      # Mix's erlang.mk default cleans on every invocation. Let Make track changes.
      {:cowlib,
       path: "vendor/cowlib",
       manager: :make,
       compile: native_make_command(),
       system_env: [{"IS_DEP", "1"}],
       override: true},
      # Mix owns Cowlib; Gun's Make build must not fetch another upstream copy.
      {:gun,
       path: "vendor/gun",
       manager: :make,
       compile: native_make_command(),
       system_env: [{"IS_DEP", "1"}, {"SKIP_DEPS", "1"}],
       override: true},
      {:finch, "~> 0.23"},
      {:jason, "~> 1.2"},
      {:jcs, "~> 0.2.0"},
      {:mogrify, "~> 0.9.1"},
      {:ex_aws, "~> 2.7"},
      {:ex_aws_s3, "~> 2.5"},
      {:exif_stripper, "~> 0.1.3"},
      {:sweet_xml, "~> 0.7.5"},
      {:mdex, "~> 0.13"},
      {:nimble_parsec, "~> 1.4", override: true},
      {:bbcode_pleroma, path: "vendor/bbcode_pleroma"},
      {:pleroma_mfm_parser, "~> 0.2.1"},
      {:cors_plug, "~> 3.0"},
      {:web_push_encryption, "~> 0.3.1"},
      {:websock_adapter, "~> 0.6", override: true},
      {:nostr_lib, "~> 0.2.1"},
      {:swoosh, "~> 1.26"},
      {:phoenix_swoosh, "~> 1.1"},
      {:multipart, "~> 0.6", optional: true},
      {:gen_smtp, "~> 1.3"},
      {:mua, "~> 0.2.0"},
      {:mail, "~> 0.5", override: true},
      {:ex_syslogger, "~> 2.2", only: :prod},
      {:floki, "~> 0.38"},
      {:timex, "~> 3.7"},
      {:ueberauth, "~> 0.10"},
      {:linkify, path: "vendor/linkify"},
      {:http_signatures, "~> 0.1.3"},
      {:httpoison, "~> 3.0", override: true},
      {:telemetry, "~> 1.0", override: true},
      {:poolboy, "~> 1.5"},
      {:recon, "~> 2.5"},
      {:joken, "~> 2.6"},
      {:pot, "~> 1.0"},
      {:ex_const, "~> 0.3"},
      {:plug_static_index_html, "~> 1.0.0"},
      {:flake_id, "~> 0.1.0"},
      {:concurrent_limiter, "~> 0.1.1"},
      {:remote_ip, "~> 1.3"},
      {:inet_cidr, "~> 1.0"},
      {:captcha, "~> 1.0.4", hex: :pleroma_captcha},
      {:restarter, path: "./restarter"},
      {:majic, "~> 1.2"},
      {:elixir_make, "~> 0.10", override: true},
      {:eblurhash,
       git: "https://github.com/zotonic/eblurhash.git",
       ref: "c9721ea00ddcd27e72970040eff39cc94bcb3225"},
      {:oembed_providers, "~> 0.1.0"},
      {:open_api_spex, "~> 3.22"},
      {:ecto_psql_extras, "~> 0.8"},
      {:icalendar, "~> 1.1"},
      {:geospatial, path: "vendor/geospatial", override: true},
      {:geo, "~> 4.1", override: true},
      {:tz_world, "~> 2.3", override: true},
      {:prom_ex, "~> 1.11"},
      {:peep, "~> 6.0", override: true},
      {:unplug, "~> 1.1"},
      {:certifi, "~> 2.18"},

      ## dev & test
      {:ex_doc, "~> 0.40", only: :dev, runtime: false},
      {:ex_machina, "~> 2.8", only: :test},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:mock, "~> 0.3.5", only: :test},
      {:meck, "~> 1.2", only: :test, override: true},
      {:covertool, "~> 2.0", only: :test},
      {:hackney, path: "vendor/hackney", override: true},
      {:mox, "~> 1.2", only: :test},
      {:websockex, "~> 0.5.1"},
      {:benchee, "~> 1.5", only: :benchmark}
    ] ++ oauth_deps()
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to create, migrate and run the seeds file at once:
  #
  #     $ mix ecto.setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      "ecto.migrate": ["pleroma.ecto.migrate"],
      "ecto.rollback": ["pleroma.ecto.rollback"],
      "ecto.setup": ["ecto.create", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ecto.create --quiet", "ecto.migrate", "test"],
      "test.federation": [
        "test --warnings-as-errors --no-all-warnings test/pleroma/web/federation/platform_test.exs test/pleroma/web/mastodon_api/controllers/source_items_controller_test.exs test/pleroma/web/mastodon_api/controllers/local_group_controller_test.exs"
      ],
      "test.release_surface": [
        "test --warnings-as-errors --no-all-warnings test/pleroma/web/public_surface_security_test.exs test/pleroma/web/streamer_test.exs test/pleroma/integration/mastodon_websocket_test.exs test/pleroma/workers/cron/schedule_reachability_worker_test.exs test/pleroma/web/mastodon_api/controllers/federated_group_controller_test.exs test/pleroma/web/mastodon_api/controllers/group_preview_controller_test.exs test/pleroma/web/mastodon_api/controllers/local_group_controller_test.exs test/pleroma/web/mastodon_api/controllers/source_controller_test.exs test/pleroma/web/mastodon_api/controllers/source_items_controller_test.exs"
      ],
      strict: [
        "hex.audit",
        "deps.get --check-locked",
        "deps.unlock --check-unused",
        "compile --force --warnings-as-errors --no-all-warnings",
        "format --check-formatted",
        "credo --strict --only=warnings,todo,fixme,consistency,readability",
        "test.strict",
        "docs.strict"
      ],
      "test.strict": &strict_tests/1,
      "docs.strict": &strict_docs/1,
      docs: ["pleroma.docs", "docs"],
      analyze: ["credo --strict --only=warnings,todo,fixme,consistency,readability"],
      copyright: &add_copyright/1,
      "copyright.bump": &bump_copyright/1
    ]
  end

  # Builds a version string made of:
  # * the application version
  # * a pre-release if ahead of the tag: the describe string (-count-commithash)
  # * branch name
  # * build metadata:
  #   * a build name if `PLEROMA_BUILD_NAME` or `:pleroma, :build_name` is defined
  #   * the mix environment if different than prod
  defp docs_extras do
    core = [
      {"README.md", [filename: "readme"]},
      "CHANGELOG.md",
      "FEDERATION.md",
      "FEDERATION_TESTING.md",
      "SECURITY.md"
    ]

    guides =
      Path.wildcard("docs/**/*.md")
      |> Enum.map(fn
        "docs/README.md" = path ->
          {path, [filename: "documentation-readme"]}

        "docs/index.md" = path ->
          {path, [filename: "documentation-index"]}

        "docs/development/index.md" = path ->
          {path, [filename: "development-index"]}

        "docs/configuration/search.md" = path ->
          {path, [filename: "configuration-search"]}

        path ->
          path
      end)

    core ++ guides
  end

  defp docs_reference_warning_allowlist do
    [
      "README.md",
      "docs/UPSTREAM_PLEROMA_AUDIT.md",
      "docs/UPSTREAM_PLEROMA_FULL_MANIFEST.md",
      "docs/administration/CLI_tasks/robots_txt.md",
      "docs/configuration/cheatsheet.md",
      "docs/configuration/howto_theming_your_instance.md",
      "docs/configuration/static_dir.md",
      "docs/generated_config.md",
      "docs/installation/debian_based_jp.md",
      "Pleroma.Activity",
      "Pleroma.ApplicationRequirements",
      "Pleroma.Bookmark",
      "Pleroma.Caching",
      "Pleroma.Diaspora.Store",
      "Pleroma.Migrators.ContextObjectsDeletionMigrator",
      "Pleroma.Migrators.HashtagsTableMigrator",
      "Pleroma.Migrators.Support.BaseMigratorState",
      "Pleroma.Object.Fetcher",
      "Pleroma.User",
      "Pleroma.Web.ActivityPub.Builder",
      "Pleroma.Web.CommonAPI.Utils",
      "Pleroma.Web.RichMedia.Parser.MetaTags"
    ]
  end

  defp strict_docs(_args) do
    File.rm_rf!("priv/static/doc")
    Mix.Task.run("pleroma.docs")
    Mix.Tasks.Docs.run(["--warnings-as-errors"])
  end

  # The test suite intentionally exercises process-wide Application
  # configuration and caches. Explicit file batches keep those tests isolated
  # and, unlike ExUnit partitions, avoid compiling every test module into each
  # VM before filtering the cases assigned to it.
  defp strict_tests(args) do
    mix = System.find_executable("mix") || Mix.raise("mix executable was not found")

    test_batches =
      "test/**/*_test.exs"
      |> Path.wildcard()
      |> Enum.sort()
      |> Enum.chunk_every(50)

    start_batch = strict_test_start_batch(args, length(test_batches))

    test_batches
    |> Enum.with_index(1)
    |> Enum.drop(start_batch - 1)
    |> Enum.each(fn {files, batch} ->
      IO.puts("Running strict test batch #{batch}/#{length(test_batches)}")

      {_output, status} =
        System.cmd(
          mix,
          [
            "test",
            "--warnings-as-errors",
            "--no-all-warnings",
            "--max-cases",
            "1",
            "--no-compile",
            "--no-deps-check"
          ] ++ files,
          into: IO.stream(:stdio, :line),
          stderr_to_stdout: true
        )

      if status != 0 do
        Mix.raise("strict test batch #{batch}/#{length(test_batches)} failed")
      end
    end)
  end

  defp strict_test_start_batch([], _batch_count), do: 1

  defp strict_test_start_batch(["--from-batch", value], batch_count) do
    case Integer.parse(value) do
      {batch, ""} when batch >= 1 and batch <= batch_count -> batch
      _ -> Mix.raise("strict test batch must be between 1 and #{batch_count}")
    end
  end

  defp strict_test_start_batch(_args, _batch_count) do
    Mix.raise("usage: mix test.strict [--from-batch BATCH]")
  end

  defp hex_options do
    [
      ignore_advisories: []
    ]
  end

  defp version(version) do
    identifier_filter = ~r/[^0-9a-z\-]+/i

    git_available? = System.find_executable("git") != nil
    dotgit_present? = File.exists?(".git")

    git_pre_release =
      if git_available? and dotgit_present? do
        {tag, tag_err} =
          System.cmd("git", ["describe", "--tags", "--abbrev=0"], stderr_to_stdout: true)

        {describe, describe_err} = System.cmd("git", ["describe", "--tags", "--abbrev=8"])
        {commit_hash, commit_hash_err} = System.cmd("git", ["rev-parse", "--short", "HEAD"])

        # Pre-release version, denoted from patch version with a hyphen
        cond do
          tag_err == 0 and describe_err == 0 ->
            describe
            |> String.trim()
            |> String.replace(String.trim(tag), "")
            |> String.trim_leading("-")
            |> String.trim()

          commit_hash_err == 0 ->
            "0-g" <> String.trim(commit_hash)

          true ->
            nil
        end
      end

    # Branch name as pre-release version component, denoted with a dot
    branch_name =
      with true <- git_available?,
           true <- dotgit_present?,
           {branch_name, 0} <- System.cmd("git", ["rev-parse", "--abbrev-ref", "HEAD"]),
           branch_name <- String.trim(branch_name),
           branch_name <- System.get_env("PLEROMA_BUILD_BRANCH") || branch_name,
           true <-
             !Enum.any?(["master", "HEAD", "release/", "stable"], fn name ->
               String.starts_with?(name, branch_name)
             end) do
        String.trim(branch_name)
      else
        _ -> ""
      end

    build_name =
      cond do
        name = System.get_env("PLEROMA_BUILD_NAME") -> name
        true -> @build_name
      end

    env_name = if Mix.env() != :prod, do: to_string(Mix.env())
    env_override = System.get_env("PLEROMA_BUILD_ENV")

    env_name =
      case env_override do
        nil -> env_name
        env_override when env_override in ["", "prod"] -> nil
        env_override -> env_override
      end

    # Pre-release version, denoted by appending a hyphen
    # and a series of dot separated identifiers
    pre_release =
      [git_pre_release, branch_name]
      |> Enum.filter(fn string -> string && string != "" end)
      |> Enum.map(&String.replace(&1, identifier_filter, "-"))
      |> Enum.join(".")
      |> (fn
            "" -> nil
            string -> "-" <> string
          end).()

    # Build metadata, denoted with a plus sign
    build_metadata =
      [build_name, env_name]
      |> Enum.filter(fn string -> string && string != "" end)
      |> Enum.map(&String.replace(&1, identifier_filter, "-"))
      |> Enum.join(".")
      |> (fn
            "" -> nil
            string -> "+" <> string
          end).()

    [version, pre_release, build_metadata]
    |> Enum.filter(fn string -> string && string != "" end)
    |> Enum.join()
  end

  defp add_copyright(_) do
    year = NaiveDateTime.utc_now().year
    template = ~s[\
# Pleroma: A lightweight social networking server
# Copyright © 2017-#{year} Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

]

    update_copyright_files(fn source ->
      if Regex.match?(~r/# Copyright © [0-9-]* Pleroma/u, source),
        do: source,
        else: template <> source
    end)
  end

  defp bump_copyright(_) do
    year = NaiveDateTime.utc_now().year
    header = "# Copyright © 2017-#{year} Pleroma Authors <https://pleroma.social/>"

    update_copyright_files(fn source ->
      Regex.replace(~r/# Copyright © [0-9-]* Pleroma[^\r\n]*/u, source, header)
    end)
  end

  defp update_copyright_files(update) do
    # Keep filenames as data, not shell arguments. Like find without -L, do
    # not follow symlinks into files or directories outside the source tree.
    Enum.each(["lib", "test", "priv"], &update_copyright_path(&1, update))
  end

  defp update_copyright_path(path, update) do
    case File.lstat(path) do
      {:ok, %{type: :directory}} ->
        Enum.each(File.ls!(path), &update_copyright_path(Path.join(path, &1), update))

      {:ok, %{type: :regular}} ->
        if Path.extname(path) in [".ex", ".exs"] do
          source = File.read!(path)
          updated = update.(source)
          if updated != source, do: File.write!(path, updated)
        end

      {:error, :enoent} ->
        :ok

      {:ok, _} ->
        :ok

      {:error, reason} ->
        raise File.Error, reason: reason, action: "read file information", path: path
    end
  end
end

# end of mix.exs
