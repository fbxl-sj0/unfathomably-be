# Project: Unfathomably BE staff HTTP authorization
# File: ensure_privileged_plug.ex
# Purpose: Enforce the shared local active-account staff privilege policy.
# Responsibilities: Request rejection and the public staff assignment check.
# This file does not own policy configuration, OAuth scopes, or report storage.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Unfathomably moderation: ensure_privileged_plug.ex
# Shares runtime staff privilege checks between request authorization and
# moderation assignment. OAuth scopes and report persistence belong elsewhere.

defmodule Pleroma.Web.Plugs.EnsurePrivilegedPlug do
  @moduledoc """
  Ensures staff are privileged enough to do certain tasks.
  """
  import Pleroma.Web.TranslationHelpers
  import Plug.Conn

  alias Pleroma.User
  alias Pleroma.User.Privileges

  def init(options) do
    options
  end

  def call(%{assigns: %{user: %User{is_admin: false, is_moderator: false}}} = conn, _) do
    conn
    |> render_error(:forbidden, "User isn't privileged.")
    |> halt()
  end

  def call(
        %{
          assigns: %{
            user: %User{} = user
          }
        } = conn,
        privilege
      ) do
    if privileged?(user, privilege) do
      conn
    else
      conn
      |> render_error(:forbidden, "User isn't privileged.")
      |> halt()
    end
  end

  def call(conn, _) do
    conn
    |> render_error(:forbidden, "User isn't privileged.")
    |> halt()
  end

  @doc "Checks the same runtime privilege policy used by staff request authorization."
  @spec privileged?(User.t(), atom()) :: boolean()
  def privileged?(user, privilege), do: Privileges.permitted?(user, privilege)
end

# End of ensure_privileged_plug.ex
