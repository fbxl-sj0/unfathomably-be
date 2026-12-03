# Project: Unfathomably media preview policy
# File: remote_preview_policy_test.exs
# Purpose: Prove actual preview reuse and current admission before cached reads.
# Responsibilities: Real WebP conversion, cache presence, revocation and origins.
# Does not prove connected-node cache purges or private attachment authorization.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MediaProxy.RemotePreviewPolicyTest do
  use Pleroma.Web.ConnCase, async: false

  import Mock
  import Mox

  alias Pleroma.Helpers.MediaHelper
  alias Pleroma.RemoteMediaFixture, as: Fixture
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.MediaProxy

  @moduletag capture_log: true

  setup do
    # Production uses Cachex; test modules capture CachexMock at compilation.
    # Delegate the whole exercised contract to real entries, not canned hits.
    stub(Pleroma.CachexMock, :exists?, &Cachex.exists?/2)
    stub(Pleroma.CachexMock, :put, &Cachex.put/3)
    stub(Pleroma.CachexMock, :del, &Cachex.del/2)
    stub(Pleroma.CachexMock, :get, &Cachex.get/2)
    stub(Pleroma.CachexMock, :fetch!, &Cachex.fetch!/3)
    stub(Pleroma.CachexMock, :execute!, &Cachex.execute!/2)
    clear_config([:media_proxy, :enabled], true)
    clear_config([:media_proxy, :internal_base_url], MediaProxy.base_url())
    clear_config([:media_proxy, :whitelist], [])
    clear_config([:media_preview_proxy, :enabled], true)
    clear_config([:media_preview_proxy, :min_content_length], 0)
    clear_config([:media_preview_proxy, :thumbnail_max_width], 16)
    clear_config([:media_preview_proxy, :thumbnail_max_height], 16)
    clear_config([Pleroma.Web.Endpoint, :secret_key_base], "native158-media-policy")
    context = Fixture.new()
    Fixture.install(context)
    {:ok, fixture: context}
  end

  test "repeated WebP previews reuse one real representation without temporary copies", %{
    fixture: f
  } do
    input_files = Fixture.input_files()
    owned_files = File.ls!(f.storage.root) |> Enum.sort()
    first = get(build_conn(), f.preview)
    second = get(build_conn(), f.preview)
    assert first.status == 200
    assert second.status == 200
    assert get_resp_header(first, "content-type") == ["image/jpeg"]
    assert <<0xFF, 0xD8, 0xFF, _rest::binary>> = first.resp_body
    assert first.resp_body == second.resp_body
    assert first.resp_body != f.bytes
    assert Fixture.requests(f) == [{"HEAD", f.proxy}, {"GET", f.proxy}]
    assert Fixture.request_count(f) == 2
    assert Fixture.input_files() == input_files
    assert File.ls!(f.storage.root) |> Enum.sort() == owned_files
    assert File.read!(f.storage.source) == f.storage.bytes
  end

  test "a warmed preview cannot bypass disabling the preview feature", %{fixture: f} do
    first = get(build_conn(), f.preview)
    assert first.status == 200
    clear_config([:media_preview_proxy, :enabled], false)
    assert get(build_conn(), f.preview).status == 404
    assert Fixture.request_count(f) == 2
    clear_config([:media_preview_proxy, :enabled], true)
    assert get(build_conn(), f.preview).resp_body == first.resp_body
    assert Fixture.request_count(f) == 2
  end

  test "a warmed preview cannot bypass disabling its parent proxy", %{fixture: f} do
    first = get(build_conn(), f.preview)
    assert first.status == 200
    clear_config([:media_proxy, :enabled], false)
    assert get(build_conn(), f.preview).status == 404
    assert get(build_conn(), f.proxy).status == 404
    assert Fixture.request_count(f) == 2
    clear_config([:media_proxy, :enabled], true)
    assert get(build_conn(), f.preview).resp_body == first.resp_body
    assert Fixture.request_count(f) == 2
  end

  test "a warmed preview cannot bypass a later media ban", %{fixture: f} do
    first = get(build_conn(), f.preview)
    assert first.status == 200
    MediaProxy.put_in_banned_urls(f.origin)
    assert get(build_conn(), f.preview).status == 404
    assert get(build_conn(), f.proxy).status == 404
    assert Fixture.request_count(f) == 2
  end

  test "retiring a ban restores the intact cached preview without redecoding", %{fixture: f} do
    first = get(build_conn(), f.preview)
    assert first.status == 200
    MediaProxy.put_in_banned_urls(f.origin)
    assert get(build_conn(), f.preview).status == 404
    MediaProxy.remove_from_banned_urls(f.origin)
    again = get(build_conn(), f.preview)
    assert again.status == 200
    assert again.resp_body == first.resp_body
    assert Fixture.request_count(f) == 2
  end

  test "a ban prevents first-view fetches on both original and preview routes", %{fixture: f} do
    MediaProxy.put_in_banned_urls(f.origin)
    assert get(build_conn(), f.preview).status == 404
    assert get(build_conn(), f.proxy).status == 404
    assert Fixture.request_count(f) == 0
  end

  for value <- [nil, false] do
    test "#{inspect(value)} ban entries are present rather than missing", %{fixture: f} do
      Cachex.put(MediaProxy.cache_table(), f.proxy, unquote(value))
      assert Cachex.exists?(MediaProxy.cache_table(), f.proxy) == {:ok, true}
      assert MediaProxy.in_banned_urls(f.origin)
      assert get(build_conn(), f.preview).status == 404
      assert get(build_conn(), f.proxy).status == 404
      assert Fixture.request_count(f) == 0
    end

    test "#{inspect(value)} failure entries suppress repeated preview work", %{fixture: f} do
      Cachex.put(:failed_media_helper_cache, f.proxy, unquote(value))
      assert Cachex.exists?(:failed_media_helper_cache, f.proxy) == {:ok, true}
      assert MediaHelper.preview_failed?(f.proxy)
      response = get(build_conn(), f.preview)
      assert response.status == 301
      assert redirected_to(response, 301) == f.proxy
      assert Fixture.request_count(f) == 0
    end
  end

  test "retiring a stored nil failure permits fresh preview work", %{fixture: f} do
    Cachex.put(:failed_media_helper_cache, f.proxy, nil)
    assert get(build_conn(), f.preview).status == 301
    Cachex.del(:failed_media_helper_cache, f.proxy)
    refute MediaHelper.preview_failed?(f.proxy)
    assert get(build_conn(), f.preview).status == 200
    assert Fixture.request_count(f) == 2
  end

  test "a failed HEAD is negatively cached without publishing a partial preview", %{fixture: f} do
    Fixture.install(f, fn _request -> %Tesla.Env{status: 503, body: "", headers: []} end)
    assert get(build_conn(), f.preview).status == 301
    assert get(build_conn(), f.preview).status == 301
    assert Fixture.requests(f) == [{"HEAD", f.proxy}]
    assert Cachex.get(:media_preview_cache, {f.proxy, false}) == {:ok, nil}
    assert File.read!(f.storage.source) == f.storage.bytes
  end

  test "another origin failure does not evict an intact cached avatar", %{fixture: f} do
    first = get(build_conn(), f.preview)
    assert first.status == 200
    bad = Fixture.new()
    Fixture.install(bad, fn _request -> %Tesla.Env{status: 503, body: "", headers: []} end)
    assert get(build_conn(), bad.preview).status == 301
    again = get(build_conn(), f.preview)
    assert again.status == 200
    assert again.resp_body == first.resp_body
    assert Fixture.request_count(f) == 2
    assert Fixture.requests(bad) == [{"HEAD", bad.proxy}]
  end

  test "static and transformed previews keep separate cache identities", %{fixture: f} do
    assert get(build_conn(), f.preview).status == 200
    static = get(build_conn(), f.preview <> "?static=true")
    assert static.status == 302
    refute URI.decode_query(URI.parse(redirected_to(static)).query || "")["static"]
    assert get(build_conn(), f.preview).status == 200
    assert Fixture.requests(f) == [{"HEAD", f.proxy}, {"GET", f.proxy}, {"HEAD", f.proxy}]
  end

  test "local media identity uses the actual origin including case-insensitive host" do
    endpoint = URI.parse(Endpoint.url())
    assert MediaProxy.local?(Endpoint.url() <> "/media/avatar.webp")

    assert MediaProxy.local?(
             URI.to_string(%{
               endpoint
               | host: String.upcase(endpoint.host),
                 path: "/media/avatar.webp"
             })
           )

    assert MediaProxy.browser_url(Endpoint.url() <> "/media/avatar.webp") ==
             Endpoint.url() <> "/media/avatar.webp"
  end

  test "lookalike host prefixes are remote and receive signed browser URLs" do
    # The test endpoint normally includes :4001. That textual port prevents
    # the vulnerable prefix from matching a spoofed hostname. Production's
    # default-port origin is the boundary this control must actually exercise.
    with_mock Endpoint, [:passthrough], url: fn -> "https://social.example" end do
      origin = "https://social.example.external.example/avatar.webp"
      refute MediaProxy.local?(origin)
      assert MediaProxy.browser_url(origin) == MediaProxy.encode_url(origin)
      refute MediaProxy.browser_url(origin) == origin
    end
  end

  test "different schemes and ports are not the configured local origin" do
    endpoint = URI.parse(Endpoint.url())
    scheme = if endpoint.scheme == "https", do: "http", else: "https"
    port = if endpoint.port == 65_535, do: 65_534, else: endpoint.port + 1

    for candidate <- [%{endpoint | scheme: scheme}, %{endpoint | port: port}] do
      origin = URI.to_string(%{candidate | path: "/avatar.webp"})
      refute MediaProxy.local?(origin)
      assert MediaProxy.browser_url(origin) == MediaProxy.encode_url(origin)
    end
  end

  test "credentials and malformed values are never local media identities" do
    endpoint = URI.parse(Endpoint.url())
    refute MediaProxy.local?(URI.to_string(%{endpoint | userinfo: "not-a-local-credential"}))

    for value <- [nil, %{}, "", "/media/avatar.webp", <<0xFF>>],
        do: refute(MediaProxy.local?(value))
  end
end

# end of remote_preview_policy_test.exs
