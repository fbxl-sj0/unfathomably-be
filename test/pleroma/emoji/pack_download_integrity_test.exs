# Unfathomably emoji pack qualification
# File: pack_download_integrity_test.exs
# Purpose: Exercise remote pack wire validation, error responses and valid refreshes.
# Owns isolated files and authenticated private fixtures, not production actions.

defmodule Pleroma.Emoji.PackDownloadIntegrityTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Emoji.Pack

  @origin "https://packs.example"
  @local "managed"
  @remote "remote"

  setup do
    root =
      Path.join(System.tmp_dir!(), "uf-pack-054-#{Base.encode16(:crypto.strong_rand_bytes(8))}")

    target = Path.join([root, "emoji", @local])
    File.mkdir_p!(target)
    File.write!(Path.join(target, "known.png"), "working image")

    File.write!(
      Path.join(target, "pack.json"),
      Jason.encode!(%{files: %{"known" => "known.png"}, pack: %{"license" => "original"}})
    )

    clear_config([:instance, :static_dir], root)
    clear_config([:instance, :admin_privileges], [:emoji_manage_emoji])
    clear_config([:instance, :public], true)
    clear_config([:media_proxy, :enabled], false)
    on_exit(fn -> File.rm_rf!(root) end)
    %{root: root, target: target}
  end

  for {label, value} <- [
        {"nonhex", "not hex"},
        {"nil", nil},
        {"integer", 42},
        {"wrong length", "AA"}
      ] do
    @checksum value
    test "rejects a #{label} checksum without touching working files", %{target: target} do
      mock_remote(checksum: @checksum)
      assert {:error, :invalid_checksum} = Pack.download(@remote, @origin, @local)
      assert File.read!(Path.join(target, "known.png")) == "working image"
    end
  end

  test "accepts lowercase hexadecimal checksums", %{target: target} do
    mock_remote(lowercase_checksum: true)
    assert {:ok, _pack} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "replacement"
  end

  test "rejects a failed archive HTTP response even when its bytes match the checksum", %{
    target: target
  } do
    mock_remote(archive_status: 404)
    assert {:error, :download_failed} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "working image"
  end

  test "rejects failed pack metadata HTTP responses", %{target: target} do
    mock_remote(pack_status: 404)
    assert {:error, :download_failed} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "working image"
  end

  test "treats empty discovery links as unsupported sharing", %{target: target} do
    mock_remote(links: [])
    assert {:error, :not_shareable} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "working image"
  end

  test "rejects malformed feature lists", %{target: target} do
    mock_remote(features: nil)
    assert {:error, :invalid_remote_response} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "working image"
  end

  test "rejects non-integer file counts before forming another request", %{target: target} do
    mock_remote(files_count: "one")
    assert {:error, :invalid_remote_pack} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "working image"
  end

  test "rejects non-map file inventories", %{target: target} do
    mock_remote(files: ["known.png"])
    assert {:error, :invalid_remote_pack} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "working image"
  end

  test "rejects unsafe inventory paths before extraction", %{target: target, root: root} do
    mock_remote(files: %{"known" => "../outside.png"})
    assert {:error, :invalid_remote_pack} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "working image"
    refute File.exists?(Path.join(root, "outside.png"))
  end

  test "does not import outside the emoji namespace", %{root: root} do
    mock_remote()
    assert {:error, :invalid_pack_name} = Pack.download(@remote, @origin, "../outside")
    refute File.exists?(Path.join(root, "outside"))
  end

  test "rejects empty local aliases instead of writing in the emoji root", %{root: root} do
    mock_remote()
    assert {:error, :invalid_pack_name} = Pack.download(@remote, @origin, "")
    refute File.exists?(Path.join([root, "emoji", "pack.json"]))
  end

  for {label, value} <- [{"nil", nil}, {"map", %{}}, {"empty", ""}, {"relative", "packs.example"}] do
    @invalid_url value
    test "rejects a #{label} instance URL without fetching" do
      Tesla.Mock.mock(fn _env -> flunk("invalid instance URLs must not reach HTTP") end)
      assert {:error, :invalid_url} = apply(Pack, :download, [@remote, @invalid_url, @local])
    end
  end

  test "rejects malformed remote JSON as a normal error", %{target: target} do
    mock_remote(pack_body: "not JSON")
    assert {:error, :invalid_remote_response} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "working image"
  end

  test "encodes remote pack names rather than allowing query injection" do
    name = "remote & pack"
    mock_remote(remote_name: name)
    assert {:ok, _pack} = Pack.download(name, @origin, @local)
  end

  test "retains fallback metadata and permits a separate archive CDN", %{target: target} do
    mock_remote(fallback: true)
    assert {:ok, pack} = Pack.download(@remote, @origin, @local)
    assert pack.pack["license"] == "CC0"
    assert {:ok, loaded} = Pack.load_pack(@local)
    assert loaded.pack["license"] == "CC0"
    assert File.read!(Path.join(target, "known.png")) == "replacement"
  end

  test "retains the shared pack's metadata in its returned representation" do
    mock_remote()
    assert {:ok, pack} = Pack.download(@remote, @origin, @local)
    assert pack.pack["license"] == "CC0"
  end

  test "keeps valid refreshes of existing packs operational", %{target: target} do
    mock_remote()
    assert {:ok, _pack} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "replacement"
    assert {:ok, loaded} = Pack.load_pack(@local)
    assert loaded.files == %{"known" => "known.png"}
  end

  test "preserves case-insensitive URI schemes" do
    mock_remote()
    assert {:ok, _pack} = Pack.download(@remote, "HTTPS://packs.example", @local)
  end

  test "rejects a malformed archive with a matching digest without raising", %{target: target} do
    mock_remote(archive: "not a ZIP")
    assert {:error, :invalid_archive} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "working image"
  end

  test "rejects archives missing a declared file before replacing media", %{target: target} do
    mock_remote(files: %{"known" => "known.png", "missing" => "missing.png"})
    assert {:error, :invalid_archive} = Pack.download(@remote, @origin, @local)
    assert File.read!(Path.join(target, "known.png")) == "working image"
  end

  test "returns a client error for a path-escaping local alias", %{conn: conn} do
    mock_remote()

    response =
      admin_conn(conn)
      |> post_download(%{url: @origin, name: @remote, as: "../outside"})

    assert json_response_and_validate_schema(response, 400)["error"] ==
             "Pack name must be a single directory name"
  end

  test "returns a gateway error for a malformed remote checksum", %{conn: conn} do
    mock_remote(checksum: "not hex")
    response = admin_conn(conn) |> post_download(%{url: @origin, name: @remote, as: @local})

    assert json_response_and_validate_schema(response, 502)["error"] ==
             "SHA256 for the pack doesn't match the one sent by the server"
  end

  test "returns a gateway error for malformed discovery metadata", %{conn: conn} do
    mock_remote(features: nil)
    response = admin_conn(conn) |> get("/api/pleroma/emoji/packs/remote?url=#{@origin}")

    assert json_response_and_validate_schema(response, 502)["error"] ==
             "The remote instance returned an invalid emoji pack response"
  end

  defp admin_conn(conn) do
    admin = insert(:user, is_admin: true)
    token = insert(:oauth_admin_token, user: admin)
    conn |> assign(:user, admin) |> assign(:token, token)
  end

  defp post_download(conn, params) do
    conn
    |> put_req_header("content-type", "multipart/form-data")
    |> post("/api/pleroma/emoji/packs/download", params)
  end

  defp mock_remote(opts \\ []) do
    files = Keyword.get(opts, :files, %{"known" => "known.png"})
    metadata = %{"license" => "CC0", "share-files" => true, "can-download" => true}

    {:ok, {_name, default_archive}} =
      :zip.create(
        ~c"remote.zip",
        [
          {~c"known.png", "replacement"},
          {~c"pack.json", Jason.encode!(%{files: files, pack: metadata})}
        ],
        [:memory]
      )

    archive = Keyword.get(opts, :archive, default_archive)
    checksum = :crypto.hash(:sha256, archive) |> Base.encode16()
    checksum = if opts[:lowercase_checksum], do: String.downcase(checksum), else: checksum
    checksum = Keyword.get(opts, :checksum, checksum)

    metadata =
      if opts[:fallback],
        do: %{
          "license" => "CC0",
          "fallback-src" => "https://cdn.example/pack.zip",
          "fallback-src-sha256" => checksum
        },
        else: Map.put(metadata, "download-sha256", checksum)

    remote = %{"files" => files, "pack" => metadata}
    count = Keyword.get(opts, :files_count, 1)

    Tesla.Mock.mock(fn %{method: :get, url: url} ->
      uri = URI.parse(url)

      case uri.path do
        "/.well-known/nodeinfo" ->
          json_response_env(%{
            links: Keyword.get(opts, :links, [%{href: @origin <> "/nodeinfo/2.0"}])
          })

        "/nodeinfo/2.0" ->
          json_response_env(%{
            metadata: %{features: Keyword.get(opts, :features, ["shareable_emoji_packs"])}
          })

        "/api/v1/pleroma/emoji/pack" ->
          query = URI.decode_query(uri.query)
          assert query["name"] == Keyword.get(opts, :remote_name, @remote)

          if query["page_size"] == "0" do
            json_response_env(%{files_count: count})
          else
            %Tesla.Env{
              status: Keyword.get(opts, :pack_status, 200),
              body: Keyword.get(opts, :pack_body, Jason.encode!(remote))
            }
          end

        path when path in ["/api/v1/pleroma/emoji/packs/archive", "/pack.zip"] ->
          %Tesla.Env{status: Keyword.get(opts, :archive_status, 200), body: archive}
      end
    end)
  end

  defp json_response_env(data), do: %Tesla.Env{status: 200, body: Jason.encode!(data)}
end

# end of pack_download_integrity_test.exs
