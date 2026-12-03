# Project: Unfathomably BE
# ------------------------
#
# File: instance_description_test.exs
#
# Purpose:
#   Keep plain-text instance description responses free of markup payloads.
#
# Responsibilities:
#   - cover NodeInfo's nodeDescription field
#   - cover the web-app manifest description
#
# This file intentionally does not change Mastodon API rich-description output.

defmodule Pleroma.Web.InstanceDescriptionTest do
  use Pleroma.Web.ConnCase, async: false

  setup do: clear_config([:instance, :description])

  test "uses plain text in NodeInfo and the web-app manifest", %{conn: conn} do
    clear_config([:instance, :description], "FBXL<br>Social<script>SECRET</script>")

    node_info =
      conn
      |> get("/nodeinfo/2.1.json")
      |> json_response(200)

    manifest =
      build_conn()
      |> get("/manifest.json")
      |> json_response(200)

    assert node_info["metadata"]["nodeDescription"] == "FBXL Social"
    assert manifest["description"] == "FBXL Social"
  end
end

# end of test/pleroma/web/instance_description_test.exs
