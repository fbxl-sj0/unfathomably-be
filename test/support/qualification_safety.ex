# Project: Unfathomably test infrastructure
# File: qualification_safety.ex
# Purpose: Refuse multi-node qualification outside a marked private namespace.
# Responsibilities: Test-only repository, filesystem and namespace guards.
# Does not provision databases, remove data or authorize production access.

defmodule Pleroma.QualificationSafety do
  @moduledoc false

  def assert_private!(repo_config \\ Pleroma.Repo.config(), options \\ []) do
    unless Mix.env() == :test, do: raise(ArgumentError, "qualification requires MIX_ENV=test")

    marker_path = System.fetch_env!("UNFATHOMABLY_QUALIFICATION_MARKER")
    root = System.fetch_env!("UNFATHOMABLY_QUALIFICATION_ROOT") |> Path.expand()
    assert_path!(root, marker_path)
    {:ok, %{type: :regular, size: size}} = File.lstat(marker_path)
    unless size <= 4096, do: raise(ArgumentError, "qualification marker is too large")
    marker = marker_path |> File.read!() |> Jason.decode!()
    namespace = File.read_link!("/proc/self/ns/net")
    uploads = Pleroma.Config.get([Pleroma.Uploaders.Local, :uploads], "test/uploads")

    validate!(marker, repo_config, namespace, root, uploads, options)
    marker
  end

  def validate!(marker, repo, namespace, root, uploads, options \\ []) do
    database = Keyword.fetch!(repo, :database)
    port = repo |> Keyword.fetch!(:port) |> to_string()

    allowed_database =
      database == marker["database"] or
        (options[:allow_federated] == true and
           database in ["pleroma_test_federated1", "pleroma_test_federated2"])

    unless marker["schema"] == 1 and marker["root"] == root and
             marker["namespace"] == namespace and marker["parent_namespace"] != namespace and
             is_binary(marker["parent_namespace"]) and
             Keyword.fetch!(repo, :hostname) in ["127.0.0.1", "localhost", "::1"] and
             port == to_string(marker["port"]) and port != "5432" and
             marker["database"] == "pleroma_test" and allowed_database do
      raise ArgumentError, "repository is not the marked isolated qualification database"
    end

    assert_path!(root, uploads)

    unless Path.expand(uploads) == marker["uploads"],
      do: raise(ArgumentError, "qualification uploads do not match the owned marker")

    :ok
  end

  def assert_path!(root, candidate) do
    expanded = Path.expand(candidate)
    relative = Path.relative_to(expanded, root)

    if relative == expanded or relative == "." or relative == ".." or
         String.starts_with?(relative, "../") do
      raise ArgumentError, "qualification path escapes its private root"
    end

    # Reject redirected ancestors, not only the final marker/upload directory.
    # Only ancestor validation matters; the final constructed path is unused.
    _validated_path =
      expanded
      |> Path.split()
      |> Enum.reduce("", fn part, parent ->
        current = if parent == "", do: part, else: Path.join(parent, part)

        case File.lstat(current) do
          {:ok, %{type: :symlink}} ->
            raise ArgumentError, "qualification paths cannot be symlinks"

          {:ok, _} ->
            :ok

          {:error, :enoent} ->
            :ok

          {:error, reason} ->
            raise File.Error, reason: reason, action: "inspect", path: current
        end

        current
      end)

    :ok
  end
end

# end of qualification_safety.ex
