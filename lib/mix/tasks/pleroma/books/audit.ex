# Unfathomably book library maintenance
# File: lib/mix/tasks/pleroma/books/audit.ex
# Run bounded, read-only native library diagnostics from the operator CLI.
# Owns option parsing and identity-only output, not repairs or public API access.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Mix.Tasks.Pleroma.Books.Audit do
  use Mix.Task

  import Mix.Pleroma

  alias Pleroma.BookShelfEntry.DataQuality

  @shortdoc "Audit one native book library page without modifying it"
  @moduledoc """
  Inspect native library metadata without fetching peers or publishing activity.

      mix pleroma.books.audit --limit 100 --after-id 0
      mix pleroma.books.audit --limit 100 --after-id 123 --json

  Continue with the returned next cursor while `has_more` is true. Duplicate
  candidates are limited to the current page and reader. They are not a global
  duplicate catalogue scan and are never automatically merged. Output contains
  entry identifiers and problem fields, not titles, URLs or reading state.
  """

  def run(arguments) do
    {options, remaining, invalid} =
      OptionParser.parse(arguments, strict: [limit: :integer, after_id: :integer, json: :boolean])

    with [] <- remaining,
         [] <- invalid,
         {:ok, scan} <- DataQuality.validate_options(Keyword.take(options, [:limit, :after_id])) do
      unless Process.whereis(Pleroma.Repo), do: start_pleroma()

      case DataQuality.audit(scan) do
        {:ok, report} ->
          render_report(report, Keyword.get(options, :json, false))

        {:error, _reason} ->
          Mix.raise("Book library quality query failed; inspect backend database health.")
      end
    else
      _ ->
        Mix.raise(
          "Expected --limit 1..500, --after-id a nonnegative PostgreSQL bigint, and optional --json."
        )
    end
  end

  defp render_report(report, true), do: shell_info(Jason.encode!(report))

  defp render_report(report, false) do
    shell_info(
      "Checked #{report.entries_checked} entries; #{length(report.issues)} need metadata review."
    )

    Enum.each(report.issues, fn issue ->
      shell_info("Entry #{issue.entry_id}: #{Enum.join(issue.fields, ", ")}")
    end)

    Enum.each(report.duplicate_candidates, fn candidate ->
      shell_info(
        "Duplicate candidate entries: #{Enum.join(candidate.entry_ids, ", ")}; review, do not auto-merge."
      )
    end)

    shell_info("Next cursor: #{report.next_cursor}; more entries: #{report.has_more}.")

    shell_info(
      "Duplicate comparison scope: one reader within this page, not the whole catalogue."
    )
  end
end

# end of audit.ex
