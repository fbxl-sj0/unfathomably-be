# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Fallback.RedirectController do
  use Pleroma.Web, :controller

  require Logger

  alias Pleroma.User
  alias Pleroma.Web.Metadata
  alias Pleroma.Web.Preload

  @fallback_index """
  <!DOCTYPE html>
  <html>
    <head><!--server-generated-meta--></head>
    <body><div id="soapbox"></div></body>
  </html>
  """

  @static_fallback_roots ~w(.well-known doc emoji finmoji images instance packs schemas sounds static static-fe)
  @static_fallback_files ~w(embed.css embed.js favicon.png manifest.json manifest.webmanifest robots.txt sw.js sw.mjs sw-pleroma.js)
  @scanner_probe_roots ~w(.git .svn __debug__ actuator backup backups cgi-bin config private wp-admin wp-content wp-includes)
  @scanner_probe_extensions ~w(.bak .backup .conf .env .ini .old .sql .tar .tgz .yml .yaml .zip)
  @scanner_script_extensions ~w(.asp .aspx .ashx .asmx .cgi .cfm .jsp .jspx .phar .php .php3 .php4 .php5 .php7 .php8 .phtml .shtml)

  def api_not_implemented(conn, _params) do
    conn
    |> put_status(404)
    |> json(%{error: "Not implemented"})
  end

  def redirector(conn, params, code \\ 200) do
    redirector_with_ssr(conn, params, [:title, :favicon, :manifest], code)
  end

  def redirector_with_meta(conn, %{"maybe_nickname_or_id" => maybe_nickname_or_id} = params) do
    if static_fallback_miss?(conn) do
      static_not_found(conn)
    else
      with %User{} = user <- User.get_cached_by_nickname_or_id(maybe_nickname_or_id) do
        redirector_with_meta(conn, %{user: user})
      else
        nil ->
          redirector_with_preload(conn, params)
      end
    end
  end

  def redirector_with_meta(conn, params) do
    redirector_with_ssr(conn, params, [:tags, :preload, :title, :favicon, :manifest])
  end

  def redirector_with_preload(conn, %{"path" => ["pleroma", "admin"]}) do
    redirect(conn, to: "/pleroma/admin/")
  end

  def redirector_with_preload(conn, params) do
    redirector_with_ssr(conn, params, [:preload, :title, :favicon, :manifest])
  end

  defp redirector_with_ssr(conn, params, keys, code \\ 200) do
    if static_fallback_miss?(conn) do
      static_not_found(conn)
    else
      index_content = read_index_content()

      keys = maybe_drop_existing_manifest(keys, index_content)
      meta = compose_meta(conn, params, keys)

      response =
        index_content
        |> String.replace("<!--server-generated-meta-->", Enum.join(meta))

      conn
      |> put_resp_content_type("text/html")
      |> send_resp(code, response)
    end
  end

  defp maybe_drop_existing_manifest(keys, index_content) do
    has_manifest? =
      String.contains?(index_content, "rel=\"manifest\"") or
        String.contains?(index_content, "rel='manifest'")

    if has_manifest?, do: List.delete(keys, :manifest), else: keys
  end

  def registration_page(conn, params) do
    redirector(conn, params)
  end

  def empty(conn, _params) do
    conn
    |> put_status(204)
    |> text("")
  end

  defp index_file_path do
    Pleroma.Web.Plugs.InstanceStatic.file_path("index.html")
  end

  defp static_fallback_miss?(%{path_info: [root | _], request_path: "/" <> path}) do
    scanner_probe_path?(root, path) or root in @static_fallback_roots or
      path in @static_fallback_files
  end

  defp static_fallback_miss?(_), do: false

  defp scanner_probe_path?(root, path) do
    if String.valid?(root) and String.valid?(path) do
      lower_root = String.downcase(root)
      lower_path = String.downcase(path)

      lower_root in @scanner_probe_roots or String.contains?(lower_path, "%c0") or
        String.contains?(lower_path, "%2e") or scanner_script_path?(lower_path) or
        Enum.any?(@scanner_probe_extensions, &String.ends_with?(lower_path, &1))
    else
      true
    end
  end

  defp scanner_script_path?(path) do
    path
    |> String.split("/", trim: true)
    |> Enum.any?(fn segment ->
      candidate = segment |> String.split([";", "%00"], parts: 2) |> hd()
      Enum.any?(@scanner_script_extensions, &String.ends_with?(candidate, &1))
    end)
  end

  defp static_not_found(conn) do
    if String.ends_with?(String.downcase(conn.request_path), [".json", ".webmanifest"]) do
      conn
      |> put_status(:not_found)
      |> json(%{error: "not found"})
    else
      conn
      |> put_status(:not_found)
      |> put_resp_content_type("text/plain")
      |> text("Not found")
    end
  end

  defp read_index_content do
    index_path = index_file_path()

    case File.read(index_path) do
      {:ok, index_content} ->
        index_content

      {:error, reason} ->
        Logger.warning("Could not read frontend index at #{index_path}: #{inspect(reason)}")
        @fallback_index
    end
  end

  defp compose_meta(conn, params, attrs) when is_list(attrs) do
    Enum.map(attrs, fn attr ->
      build_meta(attr, {conn, params})
    end)
  end

  defp build_meta(:tags, {conn, params}) do
    try do
      Metadata.build_tags(params)
    rescue
      e ->
        Logger.error(
          "Metadata rendering for #{conn.request_path} failed.\n" <>
            Exception.format(:error, e, __STACKTRACE__)
        )

        ""
    end
  end

  defp build_meta(:preload, {conn, params}) do
    try do
      Preload.build_tags(conn, params)
    rescue
      e ->
        Logger.error(
          "Preloading for #{conn.request_path} failed.\n" <>
            Exception.format(:error, e, __STACKTRACE__)
        )

        ""
    end
  end

  defp build_meta(:title, _) do
    instance_name =
      Pleroma.Config.get([:instance, :name])
      |> to_string()
      |> Phoenix.HTML.html_escape()
      |> Phoenix.HTML.safe_to_string()

    "<title>#{instance_name}</title>" <>
      "<meta name=\"application-name\" content=\"#{instance_name}\">"
  end

  defp build_meta(:favicon, _) do
    "<link rel=\"icon\" href=\"#{Pleroma.Config.get([:instance, :favicon])}\">"
  end

  defp build_meta(:manifest, _) do
    "<link rel=\"manifest\" href=\"/manifest.json\">"
  end
end
