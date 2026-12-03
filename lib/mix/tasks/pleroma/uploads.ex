# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: uploads.ex
# Purpose: Migrate local media through an explicitly selected uploader.
# Owns CLI validation and progress, not filesystem traversal or HA configuration.

defmodule Mix.Tasks.Pleroma.Uploads do
  use Mix.Task
  import Mix.Pleroma
  alias Pleroma.Upload
  alias Pleroma.Uploaders.Local
  alias Pleroma.Uploaders.LocalMigration
  alias Pleroma.Uploaders.Uploader

  # Bound successful progress while still reporting each failed file.
  @log_every 50

  @shortdoc "Migrates uploads from local to remote storage"
  @moduledoc File.read!("docs/administration/CLI_tasks/uploads.md")

  def run(["migrate_local", target_uploader | args]) do
    options = migration_options!(args)
    delete? = Keyword.get(options, :delete, false)
    start_pleroma()
    local_path = Pleroma.Config.get!([Local, :uploads])
    uploader = Module.concat(Pleroma.Uploaders, target_uploader)

    unless Code.ensure_loaded?(uploader) do
      raise("The uploader #{inspect(uploader)} is not an existing/loaded module.")
    end

    if uploader == Local,
      do: Mix.raise("Cannot migrate local uploads into the same local uploader")

    shell_info("Migrating files from local #{local_path} to #{to_string(uploader)}")

    confirm_deletion(options)

    shell_info("Scanning regular media files; local backend configuration remains unchanged")
    callback = &upload_file(uploader, &1)

    case LocalMigration.run(local_path, callback,
           delete: delete?,
           allow_replicated_delete: Keyword.get(options, :allow_replicated_delete, false),
           report: &report/1
         ) do
      {:ok, counts} ->
        shell_info(
          "Uploaded #{counts.migrated} files; failed #{counts.failed}; skipped #{counts.skipped}"
        )

        if counts.failed > 0,
          do: Mix.raise("Media migration incomplete; failed local sources were retained")

      {:error, reason} ->
        Mix.raise("Cannot migrate local media: #{inspect(reason)}")
    end

    shell_info("Done!")
  end

  defp migration_options!(args) do
    {options, remainder, invalid} =
      OptionParser.parse(args,
        strict: [delete: :boolean, yes: :boolean, allow_replicated_delete: :boolean]
      )

    unless remainder == [] and invalid == [], do: Mix.raise("Invalid upload migration options")

    if Keyword.get(options, :allow_replicated_delete, false) and
         not Keyword.get(options, :delete, false),
       do: Mix.raise("--allow-replicated-delete requires --delete")

    options
  end

  defp confirm_deletion(options) do
    if Keyword.get(options, :delete, false) do
      if Keyword.get(options, :allow_replicated_delete, false) do
        shell_info(
          "Replicated media deletion acknowledged; pause and coordinate every replica first"
        )
      end

      shell_info(
        "Attention: uploaded files will be deleted, hope you have backups! (--delete ; cancel with ^C)"
      )

      unless Keyword.get(options, :yes, false), do: :timer.sleep(:timer.seconds(5))
    end
  end

  defp upload_file(uploader, entry) do
    upload = %Upload{
      id: Path.dirname(entry.relative_path),
      name: Path.basename(entry.relative_path),
      path: entry.relative_path,
      tempfile: entry.source
    }

    # URL-only backends without an original-path read method cannot preserve
    # existing /media links. Their successful put must not consume the source.
    with true <- Uploader.migration_path_supported?(uploader, entry.relative_path),
         {:ok, {method, value}} when method in [:url, :static_dir] and is_binary(value) <-
           uploader.get_file(entry.relative_path),
         {:ok, _metadata} <-
           Upload.store(upload, uploader: uploader, filters: [], size_limit: nil) do
      :ok
    else
      _error -> {:error, :upload_failed}
    end
  end

  defp report(%{status: :failed, entry: entry, reason: reason}) do
    shell_error("Failed to migrate #{inspect(entry.relative_path)}: #{inspect(reason)}")
  end

  defp report(%{counts: counts}) do
    processed = counts.migrated + counts.failed + counts.skipped
    if rem(processed, @log_every) == 0, do: shell_info("Processed #{processed} files")
  end
end

# end of uploads.ex
