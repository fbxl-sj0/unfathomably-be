# Unfathomably Mastodon-compatible hashtag API
# File: tag_controller.ex
# Purpose: Serve hashtag lookup and follow routes.
# Responsibilities: Show tags, manage follows, and list followed hashtags.
# This file does not implement hashtag persistence or pagination internals.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.TagController do
  @moduledoc "Hashtag routes for mastodon API"
  use Pleroma.Web, :controller

  alias Pleroma.Hashtag
  alias Pleroma.Pagination
  alias Pleroma.User

  import Ecto.Query, only: [exclude: 2]
  import Pleroma.Web.ControllerHelper, only: [add_link_headers: 2]

  plug(Pleroma.Web.ApiSpec.CastAndValidate)

  plug(
    Pleroma.Web.Plugs.OAuthScopesPlug,
    %{scopes: ["read"]} when action in [:show]
  )

  plug(
    Pleroma.Web.Plugs.OAuthScopesPlug,
    %{scopes: ["read:follows"]} when action in [:show_followed]
  )

  plug(
    Pleroma.Web.Plugs.OAuthScopesPlug,
    %{scopes: ["write:follows"]} when action in [:follow, :unfollow]
  )

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.TagOperation

  def show(conn, %{id: id}) do
    with %Hashtag{} = hashtag <- Hashtag.get_by_name(id) do
      render(conn, "show.json", tag: hashtag, for_user: conn.assigns.user)
    else
      _ -> render_error(conn, :not_found, "Hashtag not found")
    end
  end

  def follow(conn, %{id: id}) do
    with %Hashtag{} = hashtag <- Hashtag.get_by_name(id),
         %User{} = user <- conn.assigns.user,
         {:ok, _} <- User.follow_hashtag(user, hashtag) do
      render(conn, "show.json", tag: hashtag, for_user: user)
    else
      {:error, :follow_limit_reached} ->
        render_error(
          conn,
          :unprocessable_entity,
          "Cannot follow more than %{max} hashtags",
          %{max: User.HashtagFollow.max_follows()}
        )

      _ ->
        render_error(conn, :not_found, "Hashtag not found")
    end
  end

  def unfollow(conn, %{id: id}) do
    with %Hashtag{} = hashtag <- Hashtag.get_by_name(id),
         %User{} = user <- conn.assigns.user,
         {:ok, _} <- User.unfollow_hashtag(user, hashtag) do
      render(conn, "show.json", tag: hashtag, for_user: user)
    else
      _ -> render_error(conn, :not_found, "Hashtag not found")
    end
  end

  def show_followed(conn, params) do
    with %{assigns: %{user: %User{} = user}} <- conn do
      params = Map.put(params, :id_type, :integer)

      hashtags =
        user
        |> User.HashtagFollow.followed_hashtags_query()
        # The helper is newest-first for nonpaginated callers. Pagination must
        # select its own ascending min_id window before restoring display order.
        |> exclude(:order_by)
        |> Pagination.fetch_paginated(params)

      conn
      |> add_link_headers(hashtags)
      |> render("index.json", tags: hashtags, for_user: user)
    end
  end
end

# end of tag_controller.ex
