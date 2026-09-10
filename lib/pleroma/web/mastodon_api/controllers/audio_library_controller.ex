# Unfathomably BE
# ----------------
#
# File: audio_library_controller.ex
#
# Purpose:
#   Expose the user's music libraries to the Worlds audio editor.
#
# Responsibilities:
#   - list libraries owned by the authenticated user
#   - create a bounded local library through an ordinary name/description form
#   - keep ActivityPub actor identifiers out of the public write contract
#
# This file intentionally does not upload audio or publish ActivityPub objects.

defmodule Pleroma.Web.MastodonAPI.AudioLibraryController do
  use Pleroma.Web, :controller

  alias Pleroma.AudioLibrary
  alias Pleroma.Web.Plugs.OAuthScopesPlug
  alias Pleroma.Web.Plugs.RateLimiter

  plug(OAuthScopesPlug, %{scopes: ["read:statuses"]} when action in [:index])
  plug(OAuthScopesPlug, %{scopes: ["write:statuses"]} when action in [:create])
  plug(RateLimiter, [name: :statuses_post] when action in [:create])

  @doc "GET /api/v1/audio_libraries"
  def index(%{assigns: %{user: user}} = conn, _params) do
    libraries = user |> AudioLibrary.list_owned() |> Enum.map(&AudioLibrary.render/1)
    json(conn, libraries)
  end

  @doc "POST /api/v1/audio_libraries"
  def create(%{assigns: %{user: user}} = conn, params) do
    case AudioLibrary.create(user, params) do
      {:ok, library} ->
        conn
        |> put_status(:created)
        |> json(AudioLibrary.render(library))

      {:error, :name_required} ->
        render_audio_library_error(conn, :unprocessable_entity, "Enter a library name")

      {:error, :name_too_long} ->
        render_audio_library_error(
          conn,
          :unprocessable_entity,
          "Library names may contain up to 160 characters"
        )

      {:error, :description_too_long} ->
        render_audio_library_error(
          conn,
          :unprocessable_entity,
          "Library descriptions may contain up to 2000 characters"
        )

      _ ->
        render_audio_library_error(
          conn,
          :unprocessable_entity,
          "The music library could not be created"
        )
    end
  end

  defp render_audio_library_error(conn, status, message) do
    conn
    |> put_status(status)
    |> json(%{error: message})
  end
end

# end of audio_library_controller.ex
