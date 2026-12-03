# Project: Unfathomably release tooling
# File: unfathomably-locked-deps.exs
# Purpose: Fetch active Hex dependencies from the approved lock without resolving upgrades.
# Responsibilities: Destination bounds, pinned checksums and unchanged lock bytes.
# Does not start the application, compile dependencies or update Git/path dependencies.

unless System.argv() == [], do: raise(ArgumentError, "locked fetch accepts no arguments")
unless Mix.Project.config()[:app] == :pleroma, do: raise(ArgumentError, "wrong project")

root = File.cwd!()
deps_root = Path.expand(Mix.Project.deps_path())
unless deps_root == Path.join(root, "deps"), do: raise(ArgumentError, "external deps path")
unless File.lstat!(deps_root).type == :directory, do: raise(ArgumentError, "unsafe deps root")

# Mix can prune archive paths before running a script. Restore only the active
# Hex archive, not a wildcard over potentially different installed clients.
hex_file = :code.which(Hex)
unless is_list(hex_file), do: raise(ArgumentError, "active Hex archive is missing")
Code.prepend_path(Path.dirname(List.to_string(hex_file)))
{:ok, _} = Application.ensure_all_started(:hex)

lock_before = File.read!("mix.lock")
lock = Mix.Dep.Lock.read()
deps = Mix.Dep.load_and_cache() |> Enum.filter(&(&1.scm == Hex.SCM))

pending =
  Enum.flat_map(deps, fn dep ->
    name = Atom.to_string(dep.app)
    unless Regex.match?(~r/\A[a-z][a-z0-9_]*\z/, name), do: raise(ArgumentError, "bad app")
    destination = Path.expand(Keyword.fetch!(dep.opts, :dest))
    unless destination == Path.join(deps_root, name), do: raise(ArgumentError, "unsafe target")

    case File.lstat(destination) do
      {:ok, %{type: :directory}} -> :ok
      {:error, :enoent} -> :ok
      _ -> raise ArgumentError, "dependency destination is not a regular directory"
    end

    entry = Map.fetch!(lock, dep.app)
    info = Hex.Utils.lock(entry)
    unless is_map(info), do: raise(ArgumentError, "missing Hex lock entry")
    opts = [hex: info.name, repo: info.repo, dest: destination, lock: entry]
    if Hex.SCM.lock_status(opts) == :ok, do: [], else: [{dep.app, entry, info, opts}]
  end)

checksum = fn value ->
  case value do
    <<_::binary-size(32)>> -> Base.encode16(value, case: :lower)
    <<_::binary-size(64)>> -> value |> Base.decode16!(case: :mixed) |> Base.encode16(case: :lower)
    _ -> raise ArgumentError, "missing or malformed package checksum"
  end
end

if pending != [] do
  :ok = Hex.Registry.Server.open()

  :ok =
    Hex.Registry.Server.prefetch(
      Enum.map(pending, fn {_, _, info, _} ->
        {info.repo, info.name}
      end)
    )

  # Validate every pending checksum before Hex replaces any installed directory.
  # Registry/package agreement alone must not override the approved lock.
  Enum.each(pending, fn {_, _, info, _} ->
    inner = Hex.Registry.Server.inner_checksum(info.repo, info.name, info.version)
    outer = Hex.Registry.Server.outer_checksum(info.repo, info.name, info.version)

    unless checksum.(inner) == checksum.(info.inner_checksum) and
             checksum.(outer) == checksum.(info.outer_checksum),
           do: raise(ArgumentError, "registry checksum differs from approved lock")
  end)

  Hex.SCM.prefetch(Map.new(pending, fn {app, entry, _, _} -> {app, entry} end))

  Enum.each(pending, fn {_, entry, _, opts} ->
    ^entry = Hex.SCM.checkout(opts)
    :ok = Hex.SCM.lock_status(opts)
  end)
end

^lock_before = File.read!("mix.lock")
Mix.shell().info("Locked Hex dependencies verified: #{length(deps)}; fetched: #{length(pending)}")

# end of unfathomably-locked-deps.exs
