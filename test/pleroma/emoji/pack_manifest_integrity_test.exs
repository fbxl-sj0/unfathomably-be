# Project: Unfathomably emoji pack administration
# File: pack_manifest_integrity_test.exs
# Purpose: Prove safe manifest loading and metadata/download error boundaries.
# Responsibilities: Preserve operator files and exercise native HTTP/API contracts.
# This file does not exercise crash-safe activation or replicated HA ownership.

defmodule Pleroma.Emoji.PackManifestIntegrityTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory
  import Tesla.Mock

  alias Pleroma.Emoji.Pack

  @source "https://packs.example/fallback.zip"

  setup do
    root =
      Path.join(
        System.tmp_dir!(),
        "unfathomably-pack-manifest-" <> Base.encode16(:crypto.strong_rand_bytes(8))
      )

    pack_path = Path.join([root, "emoji", "managed"])
    File.mkdir_p!(pack_path)
    File.write!(Path.join(pack_path, "image.png"), "working image")

    manifest = %{
      "files" => %{"image" => "image.png"},
      "pack" => %{"description" => "Working pack", "share-files" => false}
    }

    manifest_path = Path.join(pack_path, "pack.json")
    original = Jason.encode!(manifest)
    File.write!(manifest_path, original)

    clear_config([:instance, :static_dir], root)
    clear_config([:instance, :public], true)
    clear_config([:instance, :admin_privileges], [:emoji_manage_emoji])

    on_exit(fn -> File.rm_rf!(root) end)

    {:ok,
     root: root,
     pack_path: pack_path,
     manifest_path: manifest_path,
     manifest: manifest,
     original: original}
  end

  for {label, value} <- [
        {"invalid JSON", "{"},
        {"array root", "[]"},
        {"missing inventory", ~s({"pack":{}})},
        {"missing metadata", ~s({"files":{}})},
        {"array inventory", ~s({"files":[],"pack":{}})},
        {"null metadata", ~s({"files":{},"pack":null})},
        {"non-string file", ~s({"files":{"image":null},"pack":{}})},
        {"escaping file", ~s({"files":{"image":"../outside.png"},"pack":{}})},
        {"empty shortcode", ~s({"files":{"":"image.png"},"pack":{}})}
      ] do
    @invalid_manifest value

    test "loading rejects #{label} without rewriting it", ctx do
      File.write!(ctx.manifest_path, @invalid_manifest)
      assert {:error, :invalid_pack} = Pack.load_pack("managed")
      assert File.read!(ctx.manifest_path) == @invalid_manifest
      assert File.read!(Path.join(ctx.pack_path, "image.png")) == "working image"
    end
  end

  for {label, name} <- [
        {"nil", nil},
        {"map", %{}},
        {"list", []},
        {"empty", ""},
        {"dot", "."},
        {"parent", ".."},
        {"invalid UTF-8", <<255>>}
      ] do
    @invalid_name name

    test "loading rejects #{label} names", ctx do
      assert {:error, :invalid_pack_name} = apply(Pack, :load_pack, [@invalid_name])
      assert_unchanged(ctx)
    end
  end

  test "a valid manifest retains legacy basename lookup and its count", ctx do
    assert {:ok, pack} = Pack.load_pack("../../managed")
    assert pack.files_count == 1
    assert pack.path == ctx.pack_path
    assert pack.files == ctx.manifest["files"]
  end

  test "a damaged pack does not hide valid catalogue entries", ctx do
    broken = Path.join([ctx.root, "emoji", "broken"])
    File.mkdir_p!(broken)
    File.write!(Path.join(broken, "pack.json"), "{")

    assert {:ok, packs, 1} = Pack.list_local(page: 1, page_size: 20)
    assert Map.keys(packs) == ["managed"]
    assert File.read!(Path.join(broken, "pack.json")) == "{"
  end

  test "string-keyed fallback metadata is checked before its checksum is saved", ctx do
    archive = archive()
    mock(fn %{method: :get, url: @source} -> text(archive) end)

    assert {:ok, pack} =
             Pack.update_metadata("managed", %{
               "description" => "Replacement metadata",
               "fallback-src" => @source
             })

    digest = Base.encode16(:crypto.hash(:sha256, archive))
    assert pack.pack["fallback-src-sha256"] == digest
    assert Jason.decode!(File.read!(ctx.manifest_path))["pack"] == pack.pack
    assert File.read!(Path.join(ctx.pack_path, "image.png")) == "working image"
  end

  test "OpenAPI atom keys preserve the same metadata contract", ctx do
    archive = archive()
    mock(fn %{method: :get, url: @source} -> text(archive) end)

    assert {:ok, pack} =
             Pack.update_metadata("managed", %{
               description: "Replacement metadata",
               "fallback-src": @source
             })

    assert pack.pack["description"] == "Replacement metadata"
    assert pack.pack["fallback-src-sha256"] == Base.encode16(:crypto.hash(:sha256, archive))
    assert Jason.decode!(File.read!(ctx.manifest_path))["pack"] == pack.pack
  end

  test "unchanged fallback URLs do not fetch another archive", ctx do
    metadata = Map.put(ctx.manifest["pack"], "fallback-src", @source)
    File.write!(ctx.manifest_path, Jason.encode!(%{ctx.manifest | "pack" => metadata}))
    mock(fn _ -> flunk("An unchanged fallback must not be fetched") end)

    assert {:ok, pack} = Pack.update_metadata("managed", metadata)
    assert pack.pack == metadata
  end

  test "clearing a fallback also clears its checksum", ctx do
    metadata = %{"fallback-src" => "", "fallback-src-sha256" => "stale"}
    mock(fn _ -> flunk("A cleared fallback must not be fetched") end)

    assert {:ok, pack} = Pack.update_metadata("managed", metadata)
    refute Map.has_key?(pack.pack, "fallback-src-sha256")
    assert pack.pack["fallback-src"] == ""
    assert File.read!(Path.join(ctx.pack_path, "image.png")) == "working image"
  end

  for {label, metadata} <- [
        {"non-map", []},
        {"non-string key", %{1 => "invalid"}},
        {"ambiguous aliases", %{"description" => "one", description: "two"}},
        {"non-string fallback", %{"fallback-src" => %{}}},
        {"invalid UTF-8 key", %{<<255>> => "invalid"}}
      ] do
    @invalid_metadata metadata

    test "metadata rejects #{label} without modifying the manifest", ctx do
      assert {:error, :invalid_metadata} =
               apply(Pack, :update_metadata, ["managed", @invalid_metadata])

      assert_unchanged(ctx)
    end
  end

  for {label, url} <- [
        {"file scheme", "file:///tmp/archive.zip"},
        {"credentials", "https://user:password@emoji.example.test/archive.zip"},
        {"relative path", "/archive.zip"}
      ] do
    @invalid_url url

    test "metadata rejects #{label} before HTTP", ctx do
      mock(fn _ -> flunk("Invalid fallback URL reached HTTP") end)

      assert {:error, :invalid_url} =
               Pack.update_metadata("managed", %{"fallback-src" => @invalid_url})

      assert_unchanged(ctx)
    end
  end

  for status <- [204, 302, 404, 500] do
    @http_status status

    test "fallback HTTP #{status} cannot become a stored checksum", ctx do
      mock(fn %{method: :get, url: @source} -> text(archive(), status: @http_status) end)

      assert {:error, :download_failed} =
               Pack.update_metadata("managed", %{"fallback-src" => @source})

      assert_unchanged(ctx)
    end
  end

  for {label, body} <- [{"nil", nil}, {"map", %{}}, {"list", []}] do
    @invalid_body body

    test "fallback rejects #{label} response bodies", ctx do
      mock(fn %{method: :get, url: @source} ->
        %Tesla.Env{status: 200, body: @invalid_body}
      end)

      assert {:error, :download_failed} =
               Pack.update_metadata("managed", %{"fallback-src" => @source})

      assert_unchanged(ctx)
    end
  end

  test "a transport failure leaves the old metadata intact", ctx do
    mock(fn %{method: :get, url: @source} -> {:error, :timeout} end)

    assert {:error, :download_failed} =
             Pack.update_metadata("managed", %{"fallback-src" => @source})

    assert_unchanged(ctx)
  end

  test "a fallback missing a declared file retains the old metadata", ctx do
    {:ok, {_, empty}} = :zip.create(~c"empty.zip", [], [:memory])
    mock(fn %{method: :get, url: @source} -> text(empty) end)

    assert {:error, :incomplete} =
             Pack.update_metadata("managed", %{"fallback-src" => @source})

    assert_unchanged(ctx)
  end

  for {label, url} <- [
        {"nil", nil},
        {"map", %{}},
        {"file scheme", "file:///tmp/archive.zip"},
        {"credentials", "https://user:password@emoji.example.test/archive.zip"}
      ] do
    @invalid_download_url url

    test "direct import rejects #{label} URLs before HTTP", ctx do
      mock(fn _ -> flunk("Invalid import URL reached HTTP") end)

      assert {:error, "Could not download pack"} =
               Pack.download_zip("new-pack", %{url: @invalid_download_url})

      refute File.exists?(Path.join([ctx.root, "emoji", "new-pack"]))
      assert_unchanged(ctx)
    end
  end

  test "direct import rejects a non-binary successful response before mkdir", ctx do
    mock(fn %{method: :get, url: @source} -> %Tesla.Env{status: 200, body: %{}} end)
    assert {:error, "Could not download pack"} = Pack.download_zip("new-pack", %{url: @source})
    refute File.exists?(Path.join([ctx.root, "emoji", "new-pack"]))
  end

  test "direct import rejects escaping names before HTTP", ctx do
    mock(fn _ -> flunk("Invalid pack name reached HTTP") end)

    assert {:error, "Pack name must be a single directory name"} =
             Pack.download_zip("../outside", %{url: @source})

    refute File.exists?(Path.join(ctx.root, "outside"))
    assert_unchanged(ctx)
  end

  test "a pack created during HTTP is not overwritten by import", ctx do
    destination = Path.join([ctx.root, "emoji", "new-pack"])

    mock(fn %{method: :get, url: @source} ->
      File.mkdir!(destination)
      File.write!(Path.join(destination, "image.png"), "concurrent winner")
      File.write!(Path.join(destination, "pack.json"), ctx.original)
      text(archive())
    end)

    assert {:error, "Could not create the pack directory"} =
             Pack.download_zip("new-pack", %{url: @source})

    assert File.read!(Path.join(destination, "image.png")) == "concurrent winner"
    assert File.read!(Path.join(destination, "pack.json")) == ctx.original
    assert_unchanged(ctx)
  end

  test "valid direct imports retain their native success contract", ctx do
    mock(fn %{method: :get, url: @source} -> text(archive()) end)
    assert :ok = Pack.download_zip("new-pack", %{url: @source})
    assert {:ok, pack} = Pack.load_pack("new-pack")
    assert pack.files == %{"image" => "image.png"}
    assert File.read!(Path.join(pack.path, "image.png")) == "replacement image"
    assert_unchanged(ctx)
  end

  test "the real pack API reports a corrupt manifest without an exception", ctx do
    File.write!(ctx.manifest_path, "{")

    response =
      build_conn()
      |> get("/api/pleroma/emoji/pack?name=managed")
      |> json_response_and_validate_schema(500)

    assert response["error"] =~ "invalid manifest"
    assert File.read!(ctx.manifest_path) == "{"
  end

  test "the real metadata API attributes a failed fallback to the peer", ctx do
    admin = insert(:user, is_admin: true)
    token = insert(:oauth_admin_token, user: admin)
    mock(fn %{method: :get, url: @source} -> text(archive(), status: 404) end)

    response =
      build_conn()
      |> assign(:user, admin)
      |> assign(:token, token)
      |> put_req_header("content-type", "application/json")
      |> patch("/api/pleroma/emoji/pack?name=managed", %{
        "metadata" => %{"fallback-src" => @source}
      })
      |> json_response_and_validate_schema(502)

    assert response["error"] == "Could not download the remote emoji pack"
    assert_unchanged(ctx)
  end

  defp archive do
    {:ok, {_, archive}} =
      :zip.create(~c"fallback.zip", [{~c"image.png", "replacement image"}], [:memory])

    archive
  end

  defp assert_unchanged(ctx) do
    assert File.read!(ctx.manifest_path) == ctx.original
    assert File.read!(Path.join(ctx.pack_path, "image.png")) == "working image"
  end
end

# end of pack_manifest_integrity_test.exs
