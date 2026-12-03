# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Unknown discovery endpoints must not masquerade as a working frontend page.
# Normal client-side routes still need the HTML fallback.
defmodule Pleroma.Web.Fallback.RedirectControllerTest do
  use Pleroma.Web.ConnCase, async: true

  test "an unknown well-known endpoint returns 404", %{conn: conn} do
    assert conn
           |> get("/.well-known/unfathomably-unknown-service")
           |> response(404) == "Not found"
  end

  test "an ordinary Worlds route still receives the frontend shell", %{conn: conn} do
    assert conn
           |> get("/worlds/books")
           |> response(200) =~ "<html"
  end
end

# end of redirect_controller_test.exs
