# Unfathomably ActivityPub
# File: activity_pub_client_scopes_plug.ex
# Purpose: Apply OAuth scopes to ActivityPub client routes.
# Responsibilities: Limit bearer-token reads and writes, and prevent owner data
# from entering shared HTTP caches.
# This file does not authenticate users or authorize individual objects.

defmodule Pleroma.Web.Plugs.ActivityPubClientScopesPlug do
  @behaviour Plug

  import Plug.Conn

  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  def init(options), do: options

  def call(conn, _options) do
    conn =
      register_before_send(conn, fn conn ->
        if conn.assigns[:user] do
          put_resp_header(conn, "cache-control", "private, no-store, max-age=0")
        else
          conn
        end
      end)

    # Scopes constrain delegated bearer tokens. Existing password or session
    # authentication has no token scope to inspect and retains its account access.
    case conn.assigns[:token] do
      %Token{} -> OAuthScopesPlug.call(conn, OAuthScopesPlug.init(scope_options(conn)))
      _ -> conn
    end
  end

  defp scope_options(%{method: method}) when method in ["GET", "HEAD"] do
    # An insufficient token may still fetch the public representation, but it
    # must not be treated as the owner on any collection or item read path.
    %{scopes: ["read"], fallback: :proceed_unauthenticated}
  end

  defp scope_options(%{request_path: "/api/ap/upload_media"}), do: %{scopes: ["write:media"]}
  defp scope_options(_conn), do: %{scopes: ["write"]}
end

# end of activity_pub_client_scopes_plug.ex
