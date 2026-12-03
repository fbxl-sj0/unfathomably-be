# Project: Unfathomably media proxy
# File: filename_ban_compatibility_test.exs
# Purpose: Keep media bans effective across cosmetic URL serialization changes.
# Responsibilities: Old/new cache identity and symmetric removal controls.
# Excludes: External cache-provider purges and production moderation actions.

defmodule Pleroma.Web.MediaProxy.FilenameBanCompatibilityTest do
  use ExUnit.Case, async: false
  use Pleroma.Tests.Helpers

  import Mox

  alias Pleroma.Web.MediaProxy

  setup do
    # MediaProxy captures the configured provider at compile time. Exercise
    # real cache contents through that provider, rather than bypassing it.
    stub(Pleroma.CachexMock, :exists?, &Cachex.exists?/2)
    stub(Pleroma.CachexMock, :put, &Cachex.put/3)
    stub(Pleroma.CachexMock, :del, &Cachex.del/2)
    stub(Pleroma.CachexMock, :execute!, &Cachex.execute!/2)

    clear_config([:media_proxy, :enabled], true)
    clear_config([:media_proxy, :base_url], "https://proxy.example")
    clear_config([:media_preview_proxy, :enabled], true)
    clear_config([:media_proxy, :whitelist], [])

    origin = "https://images.example/" <> "\u96EA cover[1].png"
    raw = MediaProxy.filename(origin)
    encoded = MediaProxy.encode_url(origin)
    preview = MediaProxy.encode_preview_url(origin)

    legacy = Path.dirname(encoded) <> "/" <> raw
    legacy_preview = Path.dirname(preview) <> "/" <> raw
    keys = Enum.uniq([encoded, preview, legacy, legacy_preview])

    Enum.each(keys, &Cachex.del(MediaProxy.cache_table(), &1))
    on_exit(fn -> Enum.each(keys, &Cachex.del(MediaProxy.cache_table(), &1)) end)

    {:ok, origin: origin, keys: keys, legacy: legacy}
  end

  test "a ban made by an older node is still enforced", %{origin: origin, legacy: legacy} do
    Cachex.put(MediaProxy.cache_table(), legacy, true)
    assert MediaProxy.in_banned_urls(origin)
  end

  for form <- [:single, :list] do
    test "#{form} admission preserves both node versions", %{origin: origin, keys: keys} do
      input = if unquote(form) == :list, do: [origin], else: origin
      MediaProxy.put_in_banned_urls(input)

      for key <- keys do
        assert {:ok, true} = Cachex.exists?(MediaProxy.cache_table(), key)
      end

      assert MediaProxy.in_banned_urls(origin)
    end

    test "#{form} removal retires all historical aliases", %{origin: origin, keys: keys} do
      Enum.each(keys, &Cachex.put(MediaProxy.cache_table(), &1, true))
      input = if unquote(form) == :list, do: [origin], else: origin
      MediaProxy.remove_from_banned_urls(input)

      for key <- keys do
        assert {:ok, false} = Cachex.exists?(MediaProxy.cache_table(), key)
      end

      refute MediaProxy.in_banned_urls(origin)
    end
  end
end

# end of filename_ban_compatibility_test.exs
