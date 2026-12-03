# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: instance_static_test.exs
# Purpose: Verify instance static overrides and missing-file responses.
# Responsibilities: Check content types, mutable files and frontend precedence.
# Excludes: Asset generation and deployment orchestration.

defmodule Pleroma.Web.Plugs.InstanceStaticTest do
  use Pleroma.Web.ConnCase

  @dir "test/tmp/instance_static"

  setup do
    File.mkdir_p!(@dir)
    on_exit(fn -> File.rm_rf(@dir) end)
  end

  setup do: clear_config([:instance, :static_dir], @dir)

  test "serves mutable release notes as plain text instead of the frontend shell" do
    path = @dir <> "/changelog.txt"
    File.write!(path, "Release notes\n")

    conn = get(build_conn(), "/changelog.txt")
    assert response(conn, 200) == "Release notes\n"
    assert ["text/plain"] = get_resp_header(conn, "content-type")
    assert [cache_control] = get_resp_header(conn, "cache-control")
    assert cache_control =~ "no-cache"

    File.write!(path, "Updated release notes\n")
    assert response(get(build_conn(), "/changelog.txt"), 200) == "Updated release notes\n"
  end

  test "overrides index" do
    bundled_index = get(build_conn(), "/")
    refute html_response(bundled_index, 200) == "hello world"

    File.write!(@dir <> "/index.html", "hello world")

    index = get(build_conn(), "/")
    assert html_response(index, 200) == "hello world"
  end

  test "also overrides frontend files", %{conn: conn} do
    name = "pelmora"
    ref = "uguu"

    clear_config([:frontends, :primary], %{"name" => name, "ref" => ref})

    bundled_index = get(conn, "/")
    refute html_response(bundled_index, 200) == "from frontend plug"

    path = "#{@dir}/frontends/#{name}/#{ref}"
    File.mkdir_p!(path)
    File.write!("#{path}/index.html", "from frontend plug")

    index = get(conn, "/")
    assert html_response(index, 200) == "from frontend plug"

    File.write!(@dir <> "/index.html", "from instance static")

    index = get(conn, "/")
    assert html_response(index, 200) == "from instance static"
  end

  test "overrides any file in static/static" do
    bundled_index = get(build_conn(), "/static/terms-of-service.html")

    assert html_response(bundled_index, 200) ==
             File.read!("priv/static/static/terms-of-service.html")

    File.mkdir!(@dir <> "/static")
    File.write!(@dir <> "/static/terms-of-service.html", "plz be kind")

    index = get(build_conn(), "/static/terms-of-service.html")
    assert html_response(index, 200) == "plz be kind"

    File.write!(@dir <> "/static/kaniini.html", "<h1>rabbit hugs as a service</h1>")
    index = get(build_conn(), "/static/kaniini.html")
    assert html_response(index, 200) == "<h1>rabbit hugs as a service</h1>"
  end

  test "does not sanitize dangerous files in general" do
    File.mkdir!(@dir <> "/static")
    File.write!(@dir <> "/static/malicious.json", "{\"type\":\"ActivityPub\"}")

    conn = get(build_conn(), "/static/malicious.json")

    assert conn.status == 200
    assert ["application/json"] = get_resp_header(conn, "content-type")

    File.write!(@dir <> "/static/safe.jpg", "fake image data")

    conn = get(build_conn(), "/static/safe.jpg")

    assert conn.status == 200
    assert ["image/jpeg"] = get_resp_header(conn, "content-type")
  end

  test "always sanitizes emojis to images" do
    File.mkdir!(@dir <> "/emoji")
    File.write!(@dir <> "/emoji/malicious.html", "<script>HACKED</script>")

    conn = get(build_conn(), "/emoji/malicious.html")

    assert conn.status == 200
    assert ["application/octet-stream"] = get_resp_header(conn, "content-type")

    File.write!(@dir <> "/emoji/safe.jpg", "fake image data")

    conn = get(build_conn(), "/emoji/safe.jpg")

    assert conn.status == 200
    assert ["image/jpeg"] = get_resp_header(conn, "content-type")
  end

  describe "404s for missing files in static-only paths" do
    test "returns 404 for non-existent static-only JSON files" do
      conn = get(build_conn(), "/static/non-existent.json")

      assert conn.status == 404
      assert ["application/json"] = get_resp_header(conn, "content-type")
      assert Jason.decode!(conn.resp_body) == %{"error" => "not found"}
    end

    test "returns 404 for missing instance configuration JSON instead of the frontend shell" do
      conn = get(build_conn(), "/instance/soapbox.json")

      assert conn.status == 404
      assert ["application/json"] = get_resp_header(conn, "content-type")
      assert Jason.decode!(conn.resp_body) == %{"error" => "not found"}
    end

    test "returns 404 for missing instance about documents instead of the frontend shell" do
      conn = get(build_conn(), "/instance/about/index.html")

      assert conn.status == 404
      assert conn.resp_body == "Not found"
      assert ["text/plain"] = get_resp_header(conn, "content-type")
    end

    test "returns 404 for non-existent static-only non-JSON files" do
      conn = get(build_conn(), "/static/non-existent.txt")

      assert conn.status == 404
      assert conn.resp_body == "Not found"
      assert ["text/plain"] = get_resp_header(conn, "content-type")
    end

    test "returns 404 for non-existent .css files" do
      conn = get(build_conn(), "/static/non-existent.css")

      assert conn.status == 404
      assert conn.resp_body == "Not found"
      assert ["text/plain"] = get_resp_header(conn, "content-type")
    end

    test "returns 404 for non-existent files without an extension" do
      conn = get(build_conn(), "/static/non-existent")

      assert conn.status == 404
      assert conn.resp_body == "Not found"
      assert ["text/plain"] = get_resp_header(conn, "content-type")
    end

    test "returns 200 for non-static-only paths" do
      conn = get(build_conn(), "/some-route")

      assert conn.status == 200
      assert ["text/html; charset=utf-8"] = get_resp_header(conn, "content-type")
    end
  end
end

# end of instance_static_test.exs
