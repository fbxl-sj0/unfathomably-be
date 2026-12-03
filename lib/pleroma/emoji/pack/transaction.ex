# Project: Unfathomably emoji pack storage
# File: transaction.ex
# Purpose: Stage pack imports and recover interrupted publication.
# Responsibilities: Coordinate local pack APIs, preserve old bytes and own journals.
# This file does not provide cross-node filesystem consensus or delete old assets.

defmodule Pleroma.Emoji.Pack.Transaction do
  @moduledoc """
  Pack manifests are the publication boundary. Existing assets are replaced by
  complete same-directory candidates; the manifest is replaced last. New packs
  are published as one complete directory, never as a partially extracted pack.

  Journals and backups live outside the configured static directory. Temporary
  publication names are reserved for this module. Recovery checks recorded inode
  identity before undoing a publication, so unrelated writes are not rolled back.

  The root lock is local to one BEAM node. Media replication must not copy the
  reserved temporary names and still requires separate HA qualification.
  """

  @prefix ".unfathomably-pack-"
  @journal_limit 8 * 1024 * 1024
  @orphan_age 24 * 60 * 60
  @recovery_batch 20

  def reserved?(name), do: is_binary(name) and String.starts_with?(name, @prefix)

  def with_lock(root, fun) do
    root = Path.expand(root)
    key = {__MODULE__, root}

    if Process.get(key) do
      fun.()
    else
      :global.trans(
        {key, self()},
        fn ->
          Process.put(key, true)

          try do
            fun.()
          after
            Process.delete(key)
          end
        end,
        [node()]
      )
    end
  end

  def with_pack(root, name, fun) do
    with :ok <- valid_name(name) do
      with_lock(root, fn ->
        with {:ok, _} <- recover_group(root, name), do: fun.()
      end)
    end
  end

  def install(root, name, mode, prepare) when mode in [:create, :replace] do
    root = Path.expand(root)

    with :ok <- valid_name(name),
         :ok <- io(File.mkdir_p(root)),
         {:ok, tx, journal} <- new_journal(root, name) do
      try do
        result =
          with :ok <- io(File.mkdir(Path.join(tx, "input"))),
               {:ok, manifest} <- prepare.(Path.join(tx, "input")),
               :ok <- valid_manifest(manifest),
               {:ok, json} <- Jason.encode(manifest, pretty: true),
               :ok <- atomic_write(Path.join(tx, "input/pack.json"), json),
               :ok <- verify_input(tx, manifest) do
            with_pack(root, name, fn -> commit(tx, journal, manifest, mode) end)
          end

        case result do
          :ok ->
            :ok

          {:error, _} = error ->
            case discard_unpublished(tx, journal) do
              :ok -> error
              cleanup_error -> cleanup_error
            end
        end
      after
        # Preparation callbacks may raise or exit. Only unpublished state owned
        # by this install is discarded; a prepared journal remains recoverable.
        discard_unpublished(tx, journal)
      end
    end
  end

  def atomic_write(path, bytes) when is_binary(bytes) do
    temporary = Path.join(Path.dirname(path), @prefix <> token() <> ".tmp")

    with :ok <- write_new(temporary, bytes),
         {:ok, expected} <- identity(temporary) do
      result = io(File.rename(temporary, path))

      case remove_owned_file(temporary, expected) do
        :ok -> result
        error -> error
      end
    end
  end

  def recover_pending(root) do
    root = Path.expand(root)

    with_lock(root, fn ->
      case File.ls(state_root(root)) do
        {:error, :enoent} ->
          {:ok, 0}

        {:error, reason} ->
          {:error, {:file_error, reason}}

        {:ok, groups} ->
          recovery_groups(root, groups)
          |> Enum.reduce({0, nil}, fn group, {count, failure} ->
            case recover_directory(root, Path.join(state_root(root), group)) do
              {:ok, recovered} -> {count + recovered, failure}
              {:error, reason} -> {count, failure || reason}
            end
          end)
          |> case do
            {count, nil} -> {:ok, count}
            {0, failure} -> {:error, failure}
            {count, failure} -> {:error, {:pack_recovery_partial, failure, count}}
          end
      end
    end)
  end

  defp recovery_groups(root, groups) do
    groups = groups |> Enum.filter(&Regex.match?(~r/\A[0-9a-f]{64}\z/, &1)) |> Enum.sort()
    key = {__MODULE__, :recovery_cursor}

    cursor =
      case :persistent_term.get(key, nil) do
        {^root, cursor} -> cursor
        _ -> ""
      end

    {before, remaining} = Enum.split_while(groups, &(&1 <= cursor))
    selected = Enum.take(remaining ++ before, @recovery_batch)

    # Advance before processing so a conflicting or foreign-owner journal does
    # not starve later packs. The root lock serializes this node's cursor updates.
    if selected != [], do: :persistent_term.put(key, {root, List.last(selected)})
    selected
  end

  defp new_journal(root, name) do
    with_lock(root, fn -> do_new_journal(root, name) end)
  end

  defp do_new_journal(root, name) do
    parent = group_path(root, name)

    with :ok <- io(File.mkdir_p(parent)),
         :ok <- io(File.chmod(state_root(root), 0o700)),
         id <- token(),
         tx <- Path.join(parent, id),
         :ok <- io(File.mkdir(tx)),
         :ok <- io(File.chmod(tx, 0o700)) do
      journal = %{
        "version" => 1,
        "root" => root,
        "name" => name,
        "id" => id,
        "host" => host(),
        "pid" => self() |> :erlang.pid_to_list() |> to_string(),
        "boot" => boot(),
        "created" => System.system_time(:second),
        "phase" => "building",
        "entries" => []
      }

      case persist(tx, journal) do
        :ok ->
          {:ok, tx, journal}

        error ->
          remove_journal(tx)
          error
      end
    end
  end

  defp commit(tx, journal, manifest, mode) do
    target = Path.join(journal["root"], journal["name"])

    case File.lstat(target) do
      {:error, :enoent} -> commit_new(tx, journal, target, manifest)
      {:ok, _} when mode == :create -> {:error, :pack_exists}
      {:ok, %{type: :directory}} -> commit_existing(tx, journal, target, manifest)
      {:ok, _} -> {:error, :pack_transaction_conflict}
      {:error, reason} -> {:error, {:file_error, reason}}
    end
  end

  defp commit_new(tx, journal, target, manifest) do
    candidate = Path.join(journal["root"], @prefix <> journal["id"])
    journal = Map.put(journal, "candidate", candidate)

    with :ok <- persist(tx, journal),
         :ok <- io(File.mkdir(candidate)),
         {:ok, identity} <- identity(candidate),
         journal <- Map.put(journal, "identity", identity),
         :ok <- persist(tx, journal),
         :ok <- copy_manifest_files(tx, candidate, manifest),
         journal <- Map.merge(journal, %{"phase" => "new_ready", "identity" => identity}),
         :ok <- persist(tx, journal) do
      result =
        case File.lstat(target) do
          {:error, :enoent} -> io(File.rename(candidate, target))
          {:ok, _} -> {:error, :pack_exists}
          {:error, reason} -> {:error, {:file_error, reason}}
        end

      if result == :ok, do: remove_journal(tx), else: cleanup_new(tx, journal)
      result
    end
  end

  defp commit_existing(tx, journal, target, manifest) do
    with {:ok, old} <- read_manifest(Path.join(target, "pack.json")),
         :ok <- valid_manifest(old),
         :ok <- io(File.mkdir(Path.join(tx, "old"))),
         paths <- Enum.sort(Enum.uniq(Map.values(manifest["files"]))) ++ ["pack.json"],
         {:ok, entries} <- prepare_entries(tx, journal, target, paths, old),
         journal <- Map.merge(journal, %{"phase" => "prepared", "entries" => entries}),
         :ok <- persist(tx, journal) do
      case publish_entries(entries) do
        :ok ->
          with :ok <- cleanup_candidates(entries), do: remove_journal(tx)

        {:error, _} = error ->
          case recover_transaction(tx, journal) do
            {:ok, _} -> error
            recovery_error -> recovery_error
          end
      end
    end
  end

  defp prepare_entries(tx, journal, target, paths, old) do
    owned = MapSet.new(Map.values(old["files"]) ++ ["pack.json"])

    paths
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {relative, index}, {:ok, entries} ->
      destination = Path.join(target, relative)

      candidate =
        Path.join(Path.dirname(destination), @prefix <> journal["id"] <> "-#{index}.tmp")

      backup = Path.join(tx, "old/#{index}")

      with :ok <- safe_parents(target, relative),
           {:ok, previous} <- previous_file(destination, owned, relative),
           :ok <- backup_file(destination, backup, previous),
           {:ok, bytes} <- File.read(Path.join(tx, "input/" <> relative)),
           :ok <- write_new(candidate, bytes),
           {:ok, candidate_identity} <- identity(candidate) do
        entry = %{
          "path" => destination,
          "candidate" => candidate,
          "backup" => backup,
          "new" => digest(bytes),
          "identity" => candidate_identity,
          "old" => previous
        }

        entries = entries ++ [entry]
        building = Map.put(journal, "entries", entries)

        case persist(tx, building) do
          :ok ->
            {:cont, {:ok, entries}}

          error ->
            File.rm(candidate)
            {:halt, error}
        end
      else
        {:error, _} = error -> {:halt, normalize_io(error)}
      end
    end)
  end

  defp previous_file(path, owned, relative) do
    case File.lstat(path) do
      {:error, :enoent} ->
        {:ok, nil}

      {:ok, %{type: :regular}} ->
        if MapSet.member?(owned, relative) do
          with {:ok, bytes} <- File.read(path), {:ok, id} <- identity(path) do
            {:ok, %{"sha" => digest(bytes), "identity" => id}}
          end
        else
          {:error, :pack_transaction_conflict}
        end

      {:ok, _} ->
        {:error, :pack_transaction_conflict}

      {:error, reason} ->
        {:error, {:file_error, reason}}
    end
  end

  defp backup_file(_path, _backup, nil), do: :ok

  defp backup_file(path, backup, previous) do
    with {:ok, bytes} <- File.read(path),
         true <- digest(bytes) == previous["sha"],
         :ok <- write_new(backup, bytes) do
      :ok
    else
      false -> {:error, :pack_transaction_conflict}
      error -> normalize_io(error)
    end
  end

  defp publish_entries(entries) do
    Enum.reduce_while(entries, :ok, fn entry, :ok ->
      with :ok <- unchanged(entry) do
        result =
          if entry["old"] do
            File.rename(entry["candidate"], entry["path"])
          else
            File.ln(entry["candidate"], entry["path"])
          end

        case io(result) do
          :ok -> {:cont, :ok}
          error -> {:halt, error}
        end
      else
        error -> {:halt, error}
      end
    end)
  end

  defp unchanged(%{"old" => nil, "path" => path}) do
    case File.lstat(path) do
      {:error, :enoent} -> :ok
      _ -> {:error, :pack_transaction_conflict}
    end
  end

  defp unchanged(entry) do
    with {:ok, id} <- identity(entry["path"]),
         {:ok, bytes} <- File.read(entry["path"]),
         true <- id == entry["old"]["identity"] and digest(bytes) == entry["old"]["sha"] do
      :ok
    else
      _ -> {:error, :pack_transaction_conflict}
    end
  end

  defp recover_group(root, name), do: recover_directory(root, group_path(root, name))

  defp recover_directory(root, directory) do
    case File.lstat(directory) do
      {:error, :enoent} ->
        {:ok, 0}

      {:ok, %{type: :directory}} ->
        with {:ok, children} <- File.ls(directory) do
          children
          |> Enum.filter(&Regex.match?(~r/\A[0-9a-f]{32}\z/, &1))
          |> Enum.sort()
          |> Enum.reduce_while({:ok, 0}, fn child, {:ok, count} ->
            tx = Path.join(directory, child)

            case read_journal(tx, root) do
              {:ok, journal} ->
                case recover_transaction(tx, journal) do
                  {:ok, recovered} -> {:cont, {:ok, count + recovered}}
                  error -> {:halt, error}
                end

              {:error, _} = error ->
                {:halt, error}
            end
          end)
        else
          error -> normalize_io(error)
        end

      _ ->
        {:error, :pack_transaction_conflict}
    end
  end

  defp recover_transaction(tx, %{"host" => owner} = journal) do
    if owner == host(), do: recover_owned_transaction(tx, journal), else: {:ok, 0}
  end

  defp recover_owned_transaction(tx, %{"phase" => "building"} = journal) do
    if owner_alive?(journal) and
         System.system_time(:second) - journal["created"] < @orphan_age do
      {:ok, 0}
    else
      with :ok <- cleanup_candidates(journal["entries"]),
           :ok <- cleanup_new(tx, journal) do
        {:ok, 1}
      end
    end
  end

  defp recover_owned_transaction(tx, %{"phase" => "new_ready"} = journal) do
    target = Path.join(journal["root"], journal["name"])
    expected = journal["identity"]

    case identity(target) do
      {:ok, ^expected} ->
        with :ok <- remove_journal(tx), do: {:ok, 1}

      _ ->
        with :ok <- cleanup_new(tx, journal), do: {:ok, 1}
    end
  end

  defp recover_owned_transaction(tx, %{"phase" => "prepared"} = journal) do
    entries = journal["entries"]

    with {:ok, states} <- classify_entries(entries) do
      result =
        if Enum.all?(states, &(&1 == :new)) do
          :ok
        else
          rollback_entries(Enum.zip(entries, states))
        end

      with :ok <- result,
           :ok <- cleanup_candidates(entries),
           :ok <- remove_journal(tx) do
        {:ok, 1}
      end
    end
  end

  defp recover_owned_transaction(_tx, _journal), do: {:error, :pack_transaction_conflict}

  defp classify_entries(entries) do
    Enum.reduce_while(entries, {:ok, []}, fn entry, {:ok, states} ->
      case classify(entry) do
        {:ok, state} -> {:cont, {:ok, states ++ [state]}}
        error -> {:halt, error}
      end
    end)
  end

  defp classify(%{"old" => previous} = entry) do
    case File.lstat(entry["path"]) do
      {:error, :enoent} when is_nil(previous) ->
        {:ok, :old}

      {:ok, %{type: :regular}} ->
        with {:ok, bytes} <- File.read(entry["path"]), {:ok, id} <- identity(entry["path"]) do
          cond do
            digest(bytes) == entry["new"] and id == entry["identity"] -> {:ok, :new}
            entry["old"] && digest(bytes) == entry["old"]["sha"] -> {:ok, :old}
            true -> {:error, :pack_transaction_conflict}
          end
        else
          error -> normalize_io(error)
        end

      _ ->
        {:error, :pack_transaction_conflict}
    end
  end

  defp rollback_entries(entries) do
    # Validate every required backup before restoring anything. Retaining the
    # verified bytes also avoids rereading a backup after a partial rollback.
    with {:ok, actions} <- rollback_actions(entries) do
      Enum.reduce_while(actions, :ok, fn {entry, bytes}, :ok ->
        with {:ok, :new} <- classify(entry) do
          result =
            if is_nil(bytes),
              do: io(File.rm(entry["path"])),
              else: atomic_write(entry["path"], bytes)

          case result do
            :ok -> {:cont, :ok}
            error -> {:halt, error}
          end
        else
          _ -> {:halt, {:error, :pack_transaction_conflict}}
        end
      end)
    end
  end

  defp rollback_actions(entries) do
    Enum.reduce_while(entries, {:ok, []}, fn
      {_entry, :old}, acc ->
        {:cont, acc}

      {%{"old" => nil} = entry, :new}, {:ok, actions} ->
        {:cont, {:ok, actions ++ [{entry, nil}]}}

      {entry, :new}, {:ok, actions} ->
        with {:ok, %{type: :regular}} <- File.lstat(entry["backup"]),
             {:ok, bytes} <- File.read(entry["backup"]),
             true <- digest(bytes) == entry["old"]["sha"] do
          {:cont, {:ok, actions ++ [{entry, bytes}]}}
        else
          _ -> {:halt, {:error, :pack_transaction_conflict}}
        end
    end)
  end

  defp cleanup_candidates(entries) do
    Enum.reduce_while(entries, :ok, fn entry, :ok ->
      case File.lstat(entry["candidate"]) do
        {:error, :enoent} ->
          {:cont, :ok}

        {:ok, %{type: :regular}} ->
          expected = entry["identity"]

          case identity(entry["candidate"]) do
            {:ok, ^expected} ->
              case io(File.rm(entry["candidate"])) do
                :ok -> {:cont, :ok}
                error -> {:halt, error}
              end

            _ ->
              {:halt, {:error, :pack_transaction_conflict}}
          end

        _ ->
          {:halt, {:error, :pack_transaction_conflict}}
      end
    end)
  end

  defp cleanup_new(tx, journal) do
    candidate = journal["candidate"]

    with :ok <- cleanup_directory(candidate, journal["identity"]), do: remove_journal(tx)
  end

  defp cleanup_directory(nil, _identity), do: :ok

  defp cleanup_directory(path, expected) do
    case File.lstat(path) do
      {:error, :enoent} ->
        :ok

      {:ok, %{type: :directory}} ->
        case identity(path) do
          {:ok, ^expected} -> io_rm(File.rm_rf(path))
          _ -> {:error, :pack_transaction_conflict}
        end

      _ ->
        {:error, :pack_transaction_conflict}
    end
  end

  defp discard_unpublished(tx, journal) do
    case read_journal(tx, journal["root"]) do
      {:ok, %{"phase" => "building"} = current} ->
        with :ok <- cleanup_candidates(current["entries"]) do
          cleanup_new(tx, current)
        end

      _ ->
        :ok
    end
  end

  defp copy_manifest_files(tx, destination, manifest) do
    paths = Enum.uniq(Map.values(manifest["files"])) ++ ["pack.json"]

    Enum.reduce_while(paths, :ok, fn relative, :ok ->
      with :ok <- safe_parents(destination, relative),
           {:ok, bytes} <- File.read(Path.join(tx, "input/" <> relative)),
           :ok <- write_new(Path.join(destination, relative), bytes) do
        {:cont, :ok}
      else
        error -> {:halt, normalize_io(error)}
      end
    end)
  end

  defp verify_input(tx, manifest) do
    Enum.reduce_while(Map.values(manifest["files"]), :ok, fn relative, :ok ->
      case File.lstat(Path.join(tx, "input/" <> relative)) do
        {:ok, %{type: :regular, size: size}} when size > 0 -> {:cont, :ok}
        _ -> {:halt, {:error, :invalid_archive}}
      end
    end)
  end

  defp safe_parents(root, relative) do
    relative
    |> Path.dirname()
    |> Path.split()
    |> Enum.reject(&(&1 == "."))
    |> Enum.reduce_while({:ok, root}, fn component, {:ok, parent} ->
      path = Path.join(parent, component)

      case File.lstat(path) do
        {:ok, %{type: :directory}} ->
          {:cont, {:ok, path}}

        {:error, :enoent} ->
          case File.mkdir(path) do
            :ok -> {:cont, {:ok, path}}
            error -> {:halt, normalize_io(error)}
          end

        _ ->
          {:halt, {:error, :pack_transaction_conflict}}
      end
    end)
    |> case do
      {:ok, _} -> :ok
      error -> error
    end
  end

  defp valid_manifest(%{"files" => files, "pack" => metadata})
       when is_map(files) and is_map(metadata) do
    if Enum.all?(files, fn {code, path} ->
         is_binary(code) and code != "" and String.valid?(code) and valid_relative?(path)
       end), do: :ok, else: {:error, :invalid_archive}
  end

  defp valid_manifest(_), do: {:error, :invalid_archive}

  defp valid_relative?(path) when is_binary(path) do
    String.valid?(path) and path != "" and path != "pack.json" and
      not String.contains?(path, ["\\", <<0>>]) and
      not Enum.any?(Path.split(path), &reserved?/1) and
      match?({:ok, value} when value != ".", Path.safe_relative(path))
  end

  defp valid_relative?(_), do: false

  defp valid_name(name) when is_binary(name) do
    if String.valid?(name) and name not in ["", ".", ".."] and
         Path.basename(name) == name and not String.contains?(name, ["\\", <<0>>]) and
         not reserved?(name), do: :ok, else: {:error, :invalid_pack_name}
  end

  defp valid_name(_), do: {:error, :invalid_pack_name}

  defp read_manifest(path) do
    with {:ok, bytes} <- File.read(path), {:ok, manifest} <- Jason.decode(bytes) do
      {:ok, manifest}
    else
      _ -> {:error, :invalid_pack}
    end
  end

  defp persist(tx, journal) do
    with {:ok, bytes} <- Jason.encode(journal),
         true <- byte_size(bytes) <= @journal_limit do
      atomic_write(Path.join(tx, "journal.json"), bytes)
    else
      _ -> {:error, :pack_transaction_conflict}
    end
  end

  defp read_journal(tx, root) do
    with {:ok, %{type: :directory}} <- File.lstat(tx),
         {:ok, %{type: :regular, size: size}} when size <= @journal_limit <-
           File.lstat(Path.join(tx, "journal.json")),
         {:ok, bytes} <- File.read(Path.join(tx, "journal.json")),
         {:ok, %{"version" => 1, "root" => ^root} = journal} <- Jason.decode(bytes),
         :ok <- valid_name(journal["name"]),
         true <- Path.dirname(tx) == group_path(root, journal["name"]),
         true <- Path.basename(tx) == journal["id"],
         true <- is_list(journal["entries"]),
         true <- is_integer(journal["created"]),
         true <- is_binary(journal["host"]),
         true <- journal["phase"] in ["building", "new_ready", "prepared"],
         true <- valid_phase?(journal),
         true <- valid_candidate?(journal),
         true <- valid_entries?(tx, journal) do
      {:ok, journal}
    else
      _ -> {:error, :pack_transaction_conflict}
    end
  end

  defp valid_phase?(%{
         "phase" => "new_ready",
         "candidate" => candidate,
         "identity" => id,
         "entries" => []
       }),
       do: is_binary(candidate) and valid_identity?(id)

  defp valid_phase?(%{"phase" => "prepared", "entries" => entries}) do
    manifest_entry? = fn entry ->
      is_map(entry) and is_binary(entry["path"]) and
        Path.basename(entry["path"]) == "pack.json"
    end

    entries != [] and manifest_entry?.(List.last(entries)) and
      Enum.count(entries, manifest_entry?) == 1
  end

  defp valid_phase?(%{"phase" => "building"}), do: true
  defp valid_phase?(_), do: false

  defp valid_candidate?(%{"candidate" => candidate} = journal) do
    candidate == Path.join(journal["root"], @prefix <> journal["id"]) and
      (is_nil(journal["identity"]) or valid_identity?(journal["identity"]))
  end

  defp valid_candidate?(_), do: true

  defp valid_entries?(tx, journal) do
    target = Path.join(journal["root"], journal["name"])

    Enum.with_index(journal["entries"])
    |> Enum.all?(fn {entry, index} ->
      with %{
             "path" => path,
             "candidate" => candidate,
             "backup" => backup,
             "new" => sha,
             "identity" => id,
             "old" => old
           } <- entry,
           true <- is_binary(path),
           relative <- Path.relative_to(path, target),
           true <- relative == "pack.json" or valid_relative?(relative),
           true <- path == Path.join(target, relative),
           true <-
             candidate ==
               Path.join(Path.dirname(path), @prefix <> journal["id"] <> "-#{index}.tmp"),
           true <- backup == Path.join(tx, "old/#{index}"),
           true <- valid_digest?(sha) and valid_identity?(id) do
        is_nil(old) or
          (is_map(old) and valid_digest?(old["sha"]) and valid_identity?(old["identity"]))
      else
        _ -> false
      end
    end)
  end

  defp valid_identity?(values) when is_list(values) do
    length(values) == 3 and Enum.all?(values, &(is_integer(&1) and &1 >= 0))
  end

  defp valid_identity?(_), do: false
  defp valid_digest?(value) when is_binary(value), do: Regex.match?(~r/\A[0-9a-f]{64}\z/, value)
  defp valid_digest?(_), do: false

  defp remove_journal(tx) do
    with :ok <- io_rm(File.rm_rf(tx)) do
      # Only empty, namespace-owned parents are removed. Another live stage
      # makes rmdir fail harmlessly; new stage creation holds the same lock.
      File.rmdir(Path.dirname(tx))
      File.rmdir(Path.dirname(Path.dirname(tx)))
      :ok
    end
  end

  defp identity(path) do
    with {:ok, stat} <- File.lstat(path) do
      {:ok, [stat.major_device, stat.minor_device, stat.inode]}
    end
  end

  defp write_new(path, bytes) do
    with {:ok, file} <- File.open(path, [:write, :binary, :exclusive]) do
      with {:ok, expected} <- identity(path) do
        result =
          try do
            with :ok <- :file.write(file, bytes), :ok <- :file.sync(file), do: :ok
          after
            File.close(file)
          end

        if result == :ok do
          :ok
        else
          with :ok <- remove_owned_file(path, expected), do: normalize_io(result)
        end
      else
        error ->
          File.close(file)
          normalize_io(error)
      end
    end
    |> normalize_io()
  end

  defp remove_owned_file(path, expected) do
    case File.lstat(path) do
      {:error, :enoent} ->
        :ok

      {:ok, %{type: :regular}} ->
        case identity(path) do
          {:ok, ^expected} -> io(File.rm(path))
          _ -> {:error, :pack_transaction_conflict}
        end

      _ ->
        {:error, :pack_transaction_conflict}
    end
  end

  defp owner_alive?(%{"boot" => boot_id, "pid" => pid}) when is_binary(pid) do
    boot_id == boot() and byte_size(pid) < 64 and
      Regex.match?(~r/\A<0\.[0-9]+\.[0-9]+>\z/, pid) and
      Process.alive?(:erlang.list_to_pid(to_charlist(pid)))
  rescue
    ArgumentError -> false
  end

  defp owner_alive?(_), do: false

  defp boot do
    key = {__MODULE__, :boot}

    case :persistent_term.get(key, nil) do
      nil ->
        :global.trans(
          {key, self()},
          fn ->
            case :persistent_term.get(key, nil) do
              nil ->
                value = token()
                :persistent_term.put(key, value)
                value

              value ->
                value
            end
          end,
          [node()]
        )

      value ->
        value
    end
  end

  defp state_root(root) do
    base =
      Pleroma.Config.get([:emoji, :pack_transaction_dir]) ||
        Path.join(Path.dirname(Path.dirname(root)), ".unfathomably-emoji-transactions")

    Path.join(base, digest(Path.expand(root)))
  end

  defp group_path(root, name), do: Path.join(state_root(root), digest(name))

  defp host do
    {:ok, host} = :inet.gethostname()
    to_string(host)
  end

  defp token, do: Base.encode16(:crypto.strong_rand_bytes(16), case: :lower)
  defp digest(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
  defp io(:ok), do: :ok
  defp io({:error, reason}), do: {:error, {:file_error, reason}}
  defp io_rm({:ok, _}), do: :ok
  defp io_rm({:error, reason, _}), do: {:error, {:file_error, reason}}

  defp normalize_io({:error, reason})
       when reason in [:eacces, :enospc, :erofs, :enoent, :enotdir, :eio, :eexist],
       do: {:error, {:file_error, reason}}

  defp normalize_io(result), do: result
end

# end of transaction.ex
