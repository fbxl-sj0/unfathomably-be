# Unfathomably Backend
#
# File: federated_target_curation_controller.ex
#
# Purpose:
#   Provide an authorized administration workflow for featured remote Groups.
#
# Responsibilities:
#   - resolve identifiers through the existing safe target resolver
#   - reject local accounts and non-Group actors
#   - add, enable, disable, reorder, and remove curation rows
#
# This file intentionally does not follow actors or mutate remote state.

defmodule Pleroma.Web.AdminAPI.FederatedTargetCurationController do
  use Pleroma.Web, :controller

  alias FlakeId.Ecto.CompatType
  alias Pleroma.FederatedTargetCuration
  alias Pleroma.Web.AdminAPI.FederatedTargetCurationView
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  @maximum_identifier_bytes 2048
  # A 128-bit Flake needs at most 22 base-62 characters. Legacy decimal IDs
  # remain supported through the schema's compatibility type.
  @maximum_id_bytes 22

  plug(OAuthScopesPlug, %{scopes: ["admin:read"]} when action == :index)

  plug(
    OAuthScopesPlug,
    %{scopes: ["admin:write"]} when action in [:create, :update, :delete]
  )

  def index(%{assigns: %{user: user}} = conn, _params) do
    conn
    |> put_view(FederatedTargetCurationView)
    |> render("index.json", curations: FederatedTargetCuration.list(), for: user)
  end

  def create(%{assigns: %{user: user}} = conn, %{"identifier" => identifier})
      when is_binary(identifier) and byte_size(identifier) <= @maximum_identifier_bytes do
    identifier = String.trim(identifier)

    with false <- identifier == "",
         {:ok, group} <- FederatedTarget.resolve_group(identifier),
         false <- group.local,
         true <- FederatedTarget.group?(group),
         {:ok, curation} <- FederatedTargetCuration.put(group) do
      conn
      |> put_status(:created)
      |> put_view(FederatedTargetCurationView)
      |> render("show.json", curation: curation, for: user)
    else
      true ->
        error(conn, :unprocessable_entity, "Only remote Group actors can be featured.")

      {:error, :curation_limit_reached} ->
        error(conn, :conflict, "The featured Group limit has been reached.")

      {:error, _reason} ->
        error(conn, :unprocessable_entity, "That remote Group could not be resolved.")

      _ ->
        error(conn, :unprocessable_entity, "That identifier is not a remote Group actor.")
    end
  end

  def create(conn, _params) do
    error(conn, :bad_request, "A remote Group handle or URL is required.")
  end

  def update(%{assigns: %{user: user}} = conn, %{"id" => id} = params) do
    attrs = Map.take(params, ["enabled", "position"])

    with false <- map_size(attrs) == 0,
         {:ok, curation_id} <- curation_id(id),
         %FederatedTargetCuration{} = curation <- FederatedTargetCuration.get(curation_id),
         {:ok, curation} <- FederatedTargetCuration.update(curation, attrs) do
      conn
      |> put_view(FederatedTargetCurationView)
      |> render("show.json", curation: curation, for: user)
    else
      true ->
        error(conn, :bad_request, "An enabled state or catalog position is required.")

      nil ->
        error(conn, :not_found, "Featured Group not found.")

      {:error, :not_found} ->
        error(conn, :not_found, "Featured Group not found.")

      {:error, _reason} ->
        error(conn, :unprocessable_entity, "The featured Group could not be updated.")
    end
  end

  def delete(conn, %{"id" => id}) do
    with {:ok, curation_id} <- curation_id(id),
         %FederatedTargetCuration{} = curation <- FederatedTargetCuration.get(curation_id),
         {:ok, _curation} <- FederatedTargetCuration.delete(curation) do
      send_resp(conn, :no_content, "")
    else
      nil ->
        error(conn, :not_found, "Featured Group not found.")

      {:error, :not_found} ->
        error(conn, :not_found, "Featured Group not found.")

      {:error, _reason} ->
        error(conn, :unprocessable_entity, "The featured Group could not be removed.")
    end
  end

  # API IDs use the compatibility type, not its UUID storage encoding. A
  # bounded round trip rejects overflow and aliases before querying Ecto.
  defp curation_id(id) when is_binary(id) and byte_size(id) in 1..@maximum_id_bytes do
    with true <- FlakeId.flake_id?(id),
         {:ok, <<_::128>> = stored} <- CompatType.dump(id),
         {:ok, ^id} <- CompatType.load(stored) do
      {:ok, id}
    else
      _ -> {:error, :not_found}
    end
  rescue
    ArgumentError -> {:error, :not_found}
  end

  defp curation_id(_id), do: {:error, :not_found}

  defp error(conn, status, message) do
    conn
    |> put_status(status)
    |> json(%{error: message})
  end
end

# end of lib/pleroma/web/admin_api/controllers/federated_target_curation_controller.ex
