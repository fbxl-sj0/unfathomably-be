# Project: Unfathomably
# File: admin_owned_o_auth_app_guard.ex
# Purpose: Keep moderator access to OAuth applications below administrator-owned records.
# Responsibilities: Reject moderator requests for administrator-owned apps.
# Does not authenticate requests or replace the controller's OAuth scope checks.

defmodule Pleroma.Web.Plugs.AdminOwnedOAuthAppGuard do
  @moduledoc false
  @behaviour Plug

  import Plug.Conn, only: [halt: 1, put_resp_content_type: 2, send_resp: 3]

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.OAuth.App

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{} = conn, _opts) do
    if moderator?(conn.assigns[:user]) and item_request?(conn.method) and
         administrator_owned_app?(Map.get(conn.params, "id")) do
      conn
      |> put_resp_content_type("application/json")
      |> send_resp(:forbidden, ~s({"error":"forbidden"}))
      |> halt()
    else
      conn
    end
  end

  defp moderator?(%User{is_moderator: true, is_admin: false}), do: true
  defp moderator?(_user), do: false

  defp item_request?(method), do: method in ["GET", "PATCH", "PUT", "DELETE"]

  defp administrator_owned_app?(app_id) do
    with {:ok, app_id} <- parse_app_id(app_id),
         %App{user_id: owner_id} when not is_nil(owner_id) <- Repo.get(App, app_id),
         %User{is_admin: true} <- Repo.get(User, owner_id) do
      true
    else
      _ -> false
    end
  end

  defp parse_app_id(app_id) when is_integer(app_id) and app_id > 0, do: {:ok, app_id}

  defp parse_app_id(app_id) when is_binary(app_id) do
    case Integer.parse(app_id) do
      {id, ""} when id > 0 -> {:ok, id}
      _ -> :error
    end
  end

  defp parse_app_id(_app_id), do: :error
end

# end of admin_owned_o_auth_app_guard.ex
