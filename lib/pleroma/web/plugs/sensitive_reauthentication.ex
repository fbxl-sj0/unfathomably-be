# Project: Unfathomably account security
# File: sensitive_reauthentication.ex
# Purpose: Protect authenticated sensitive actions before credential verification.
# Responsibilities: Server-owned budget identity and private retry/error responses.
# Does not grant scopes, check passwords or revoke any user's sessions.

defmodule Pleroma.Web.Plugs.SensitiveReauthentication do
  import Plug.Conn

  alias Pleroma.Security.ReauthenticationLimiter
  alias Pleroma.User
  alias Pleroma.Web.OAuth.Token

  def init(options), do: options

  def call(%{method: method} = conn, _options) when method in ["GET", "HEAD", "OPTIONS"],
    do: conn

  def call(
        %{assigns: %{user: %User{id: id}, token: %Token{id: token_id, user_id: id}}} = conn,
        _options
      )
      when is_binary(id) and not is_nil(token_id) do
    case ReauthenticationLimiter.consume(id, token_id) do
      :ok -> conn
      {:limited, seconds} -> respond(conn, 429, "Too many sensitive account requests.", seconds)
      {:error, _reason} -> respond(conn, 503, "Account security verification is unavailable.", 5)
    end
  end

  def call(conn, _options), do: respond(conn, 401, "Invalid credentials.", nil)

  defp respond(conn, status, message, retry_after) do
    conn =
      if retry_after, do: put_resp_header(conn, "retry-after", to_string(retry_after)), else: conn

    conn
    |> put_resp_header("cache-control", "private, no-store")
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(%{error: message}))
    |> halt()
  end
end

# end of sensitive_reauthentication.ex
