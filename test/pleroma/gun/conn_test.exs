# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Gun.ConnTest do
  use Pleroma.DataCase, async: false

  import Mox

  alias Pleroma.Gun.Conn

  setup :verify_on_exit!

  setup do
    original = System.get_env("SSL_CERT_FILE")

    on_exit(fn ->
      if is_nil(original) do
        System.delete_env("SSL_CERT_FILE")
      else
        System.put_env("SSL_CERT_FILE", original)
      end
    end)
  end

  @tag :tmp_dir
  test "uses SSL_CERT_FILE for HTTPS connection CA verification when provided", %{tmp_dir: dir} do
    bundle = Path.join(dir, "trust.pem")
    [certificate | _] = :certifi.cacerts()
    File.write!(bundle, :public_key.pem_encode([{:Certificate, certificate, :not_encrypted}]))
    System.put_env("SSL_CERT_FILE", bundle)

    expect(Pleroma.GunMock, :open, fn _host, _port, opts ->
      assert opts.tls_opts[:cacerts] == [certificate]
      assert opts.tls_opts[:verify] == :verify_peer
      {:error, :stop}
    end)

    assert {:error, :stop} = Conn.open(URI.parse("https://example.com/"), [])
  end
end
