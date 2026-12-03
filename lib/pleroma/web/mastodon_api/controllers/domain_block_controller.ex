# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably Mastodon API
# File: domain_block_controller.ex
# Purpose: Expose the authenticated user's domain block list and mutations.
# Domain admission and persistence belong to Pleroma.User.

defmodule Pleroma.Web.MastodonAPI.DomainBlockController do
  use Pleroma.Web, :controller

  alias Pleroma.User
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  plug(Pleroma.Web.ApiSpec.CastAndValidate)
  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.DomainBlockOperation

  plug(
    OAuthScopesPlug,
    %{scopes: ["follow", "read:blocks"]} when action == :index
  )

  plug(
    OAuthScopesPlug,
    %{scopes: ["follow", "write:blocks"]} when action != :index
  )

  @doc "GET /api/v1/domain_blocks"
  def index(%{assigns: %{user: user}} = conn, _) do
    json(conn, Map.get(user, :domain_blocks, []))
  end

  @doc "POST /api/v1/domain_blocks"
  def create(%{assigns: %{user: blocker}, body_params: %{domain: domain}} = conn, _params) do
    create_block(conn, blocker, domain)
  end

  def create(%{assigns: %{user: blocker}} = conn, %{domain: domain}) do
    create_block(conn, blocker, domain)
  end

  defp create_block(conn, blocker, domain) do
    case User.block_domain(blocker, domain) do
      {:ok, _user} ->
        json(conn, %{})

      {:error, :local_domain} ->
        render_error(conn, :unprocessable_entity, "Cannot block the local domain")

      {:error, _reason} ->
        render_error(conn, :unprocessable_entity, "Could not block the domain")
    end
  end

  @doc "DELETE /api/v1/domain_blocks"
  def delete(%{assigns: %{user: blocker}, body_params: %{domain: domain}} = conn, _params) do
    User.unblock_domain(blocker, domain)
    json(conn, %{})
  end

  def delete(%{assigns: %{user: blocker}} = conn, %{domain: domain}) do
    User.unblock_domain(blocker, domain)
    json(conn, %{})
  end
end

# end of domain_block_controller.ex
