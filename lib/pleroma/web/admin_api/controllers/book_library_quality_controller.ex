# Unfathomably book library administration
# File: book_library_quality_controller.ex
# Expose one bounded, identity-only library diagnostic to scoped administrators.
# Also reviews and corrects local presentation without changing reading state.
# Does not merge books, edit remote objects, fetch peers or publish activities.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.AdminAPI.BookLibraryQualityController do
  use Pleroma.Web, :controller

  alias Pleroma.BookShelfEntry.Corrections
  alias Pleroma.BookShelfEntry.DataQuality
  alias Pleroma.Web.ApiSpec.Admin.BookLibraryQualityOperation
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  plug(Pleroma.Web.ApiSpec.CastAndValidate)
  plug(OAuthScopesPlug, %{scopes: ["admin:read"]} when action in [:index, :show])
  plug(OAuthScopesPlug, %{scopes: ["admin:write"]} when action in [:correct])

  defdelegate open_api_operation(action), to: BookLibraryQualityOperation

  def index(conn, params) do
    conn = put_resp_header(conn, "cache-control", "private, no-store")

    with {:ok, cursor} <- cursor(Map.get(params, :after_id, "0")),
         {:ok, report} <- DataQuality.audit(limit: Map.get(params, :limit, 100), after_id: cursor) do
      # PostgreSQL bigint IDs are not necessarily exact JavaScript numbers.
      # Keep every browser-visible identity and resume cursor as decimal text.
      json(conn, wire_report(report))
    else
      {:error, :database_unavailable} ->
        conn
        |> put_status(:service_unavailable)
        |> json(%{error: "Book library checks are temporarily unavailable"})

      _error ->
        conn |> put_status(:bad_request) |> json(%{error: "Invalid book library scan options"})
    end
  end

  def show(conn, params) do
    with {:ok, id} <- cursor(parameter(params, :id)),
         {:ok, entry} <- Corrections.preview(conn.assigns.user, id) do
      conn |> put_resp_header("cache-control", "private, no-store") |> json(entry)
    else
      error -> correction_error(conn, error)
    end
  end

  def correct(conn, params) do
    with {:ok, id} <- cursor(parameter(params, :id)),
         {:ok, entry} <-
           Corrections.correct(
             conn.assigns.user,
             id,
             parameter(conn.body_params, :expected_revision),
             parameter(conn.body_params, :fields)
           ) do
      conn |> put_resp_header("cache-control", "private, no-store") |> json(entry)
    else
      error -> correction_error(conn, error)
    end
  end

  defp parameter(params, key), do: Map.get(params, key, Map.get(params, Atom.to_string(key)))

  defp correction_error(conn, {:error, reason}) do
    {status, message} =
      case reason do
        :forbidden ->
          {:forbidden, "An active local administrator is required"}

        :not_found ->
          {:not_found, "Library entry not found"}

        :stale_entry ->
          {:conflict, "Library entry changed; reload before correcting it"}

        :non_local_library ->
          {:bad_request, "Remote libraries cannot be corrected locally"}

        :invalid_metadata ->
          {:unprocessable_entity, "Stored library metadata is unsupported"}

        :database_unavailable ->
          {:service_unavailable, "Library corrections are temporarily unavailable"}

        _ ->
          {:bad_request, "Invalid library correction"}
      end

    conn
    |> put_resp_header("cache-control", "private, no-store")
    |> put_status(status)
    |> json(%{error: message})
  end

  defp correction_error(conn, _error), do: correction_error(conn, {:error, :invalid_input})

  defp wire_report(report) do
    %{
      report
      | next_cursor: Integer.to_string(report.next_cursor),
        issues: Enum.map(report.issues, &wire_issue/1),
        duplicate_candidates: Enum.map(report.duplicate_candidates, &wire_candidate/1)
    }
  end

  defp wire_issue(issue) do
    %{issue | entry_id: Integer.to_string(issue.entry_id)}
  end

  defp wire_candidate(candidate) do
    %{candidate | entry_ids: Enum.map(candidate.entry_ids, &Integer.to_string/1)}
  end

  defp cursor(value) when is_binary(value) do
    case Integer.parse(value) do
      {id, ""} -> {:ok, id}
      _ -> {:error, :invalid_options}
    end
  end

  defp cursor(_value), do: {:error, :invalid_options}
end

# end of book_library_quality_controller.ex
