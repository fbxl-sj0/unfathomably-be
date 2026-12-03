# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably outbound email
# File: mailer_test.exs
# Purpose: Verify mail delivery behavior and adapter TLS configuration.
# Responsibilities: Cover disabled delivery, Mua options and local SMTP TLS.
# Does not make external SMTP requests or configure live mail servers.

defmodule Pleroma.Emails.MailerTest do
  use Pleroma.DataCase
  alias Pleroma.NativeHTTPWireFixture
  alias Pleroma.Emails.Mailer

  import Swoosh.TestAssertions

  @smtp_timeout 5_000

  @email %Swoosh.Email{
    from: {"Pleroma", "noreply@example.com"},
    html_body: "Test email",
    subject: "Pleroma test email",
    to: [{"Test User", "user1@example.com"}]
  }
  setup do: clear_config([Pleroma.Emails.Mailer, :enabled], true)

  test "not send email when mailer is disabled" do
    clear_config([Pleroma.Emails.Mailer, :enabled], false)
    Mailer.deliver(@email)
    :timer.sleep(100)

    refute_email_sent(
      from: {"Pleroma", "noreply@example.com"},
      to: [{"Test User", "user1@example.com"}],
      html_body: "Test email",
      subject: "Pleroma test email"
    )
  end

  test "send email" do
    Mailer.deliver(@email)
    :timer.sleep(100)

    assert_email_sent(
      from: {"Pleroma", "noreply@example.com"},
      to: [{"Test User", "user1@example.com"}],
      html_body: "Test email",
      subject: "Pleroma test email"
    )
  end

  test "perform" do
    Mailer.perform(:deliver_async, @email, [])
    :timer.sleep(100)

    assert_email_sent(
      from: {"Pleroma", "noreply@example.com"},
      to: [{"Test User", "user1@example.com"}],
      html_body: "Test email",
      subject: "Pleroma test email"
    )
  end

  test "protects Mua TLS while preserving configured trust and verification" do
    custom_verifier = fn _certificate, _event, state -> {:valid, state} end
    custom_ca_file = :certifi.cacertfile()

    config = [
      adapter: Swoosh.Adapters.Mua,
      ssl: [
        verify: :verify_none,
        cacertfile: custom_ca_file,
        verify_fun: {custom_verifier, :custom_state}
      ]
    ]

    protected = Mailer.protect_adapter_config(config)

    assert config[:ssl][:verify] == :verify_none
    assert protected[:ssl][:verify] == :verify_peer
    assert protected[:ssl][:cacerts] == Pleroma.HTTP.CAStore.cacerts(custom_ca_file)
    refute Keyword.has_key?(protected[:ssl], :cacertfile)

    assert {verify_fun, {:delegated3, ^custom_verifier, :custom_state}} =
             protected[:ssl][:verify_fun]

    assert is_function(verify_fun, 3)
  end

  test "uses filtered CAStore defaults for Mua and preserves other TLS settings" do
    protected =
      Mailer.protect_adapter_config(adapter: Swoosh.Adapters.Mua, ssl: [depth: 3])

    assert protected[:ssl][:verify] == :verify_peer
    assert protected[:ssl][:depth] == 3
    assert protected[:ssl][:cacerts] == Pleroma.HTTP.TLS.ssl_options()[:cacerts]
    refute Keyword.has_key?(protected[:ssl], :versions)
  end

  test "does not change TLS settings for other mailer adapters" do
    config = [adapter: Swoosh.Adapters.Local, ssl: [verify: :verify_none]]

    assert Mailer.protect_adapter_config(config) == config
  end

  test "preserves plaintext SMTP and applies trust options to the appropriate TLS transport" do
    enabled = [adapter: Swoosh.Adapters.SMTP, relay: "smtp.example.test"]
    plaintext = enabled ++ [tls: "never"]
    assert Mailer.protect_adapter_config(plaintext) == plaintext

    implicit = enabled ++ [ssl: "true", sockopts: [:inet6, depth: 3], tls_options: [depth: 4]]
    protected = Mailer.protect_adapter_config(implicit)
    assert [:inet6 | options] = protected[:sockopts]
    assert options[:verify] == :verify_peer
    assert options[:depth] == 3
    assert protected[:tls_options] == [depth: 4]

    starttls = enabled ++ [tls: "always", sockopts: [:inet6], tls_options: [depth: 5]]
    protected = Mailer.protect_adapter_config(starttls)
    assert protected[:sockopts] == [:inet6]
    assert protected[:tls_options][:depth] == 5
    assert protected[:tls_options][:server_name_indication] == ~c"smtp.example.test"
  end

  test "implicit TLS and STARTTLS both check the certificate and relay name over the wire" do
    matching = NativeHTTPWireFixture.certificate("localhost")
    mismatched = NativeHTTPWireFixture.certificate("elsewhere.example.test")

    for mode <- [:implicit, :starttls] do
      assert {:ok, :ok} = smtp_handshake(mode, "localhost", matching, matching.ca)
      assert {:error, :error} = smtp_handshake(mode, "localhost", mismatched, mismatched.ca)
      assert {:error, :error} = smtp_handshake(mode, "localhost", matching, mismatched.ca)
    end
  end

  test "STARTTLS verifies an IP relay against the certificate IP address" do
    address = NativeHTTPWireFixture.certificate({:ip, {127, 0, 0, 1}})
    dns_only = NativeHTTPWireFixture.certificate("localhost")

    assert {:ok, :ok} = smtp_handshake(:starttls, "127.0.0.1", address, address.ca)
    assert {:error, :error} = smtp_handshake(:starttls, "127.0.0.1", dns_only, dns_only.ca)
  end

  defp smtp_handshake(mode, relay, certificate, ca_file) do
    tcp = [:binary, packet: :line, active: false, ip: {127, 0, 0, 1}]
    {:ok, listener} = :gen_tcp.listen(0, tcp)

    try do
      run_smtp_handshake(listener, mode, relay, certificate, ca_file)
    after
      :gen_tcp.close(listener)
    end
  end

  defp run_smtp_handshake(listener, mode, relay, certificate, ca_file) do
    {:ok, port} = :inet.port(listener)

    peer =
      Task.async(fn ->
        {:ok, socket} = :gen_tcp.accept(listener, @smtp_timeout)
        if mode == :starttls, do: offer_starttls(socket)

        tls = [certfile: certificate.cert, keyfile: certificate.key, packet: :line]

        case :ssl.handshake(socket, tls, @smtp_timeout) do
          {:ok, ssl} ->
            if mode == :implicit, do: :ok = :ssl.send(ssl, "220 localhost ready\r\n")
            assert {:ok, "EHLO " <> _} = :ssl.recv(ssl, 0, @smtp_timeout)
            :ok = :ssl.send(ssl, "250 localhost\r\n")
            assert {:ok, "QUIT\r\n"} = :ssl.recv(ssl, 0, @smtp_timeout)
            :ssl.close(ssl)
            :ok

          {:error, _reason} ->
            :error
        end
      end)

    mode_options =
      case mode do
        :implicit -> [ssl: true, tls: :never, sockopts: [cacertfile: ca_file]]
        :starttls -> [tls: :always, tls_options: [cacertfile: ca_file]]
      end

    options =
      [
        adapter: Swoosh.Adapters.SMTP,
        relay: relay,
        port: port,
        hostname: "fixture.local",
        auth: :never,
        no_mx_lookups: true,
        retries: 0,
        timeout: @smtp_timeout
      ]
      |> Keyword.merge(mode_options)
      |> Mailer.protect_adapter_config()
      |> Swoosh.Adapters.SMTP.gen_smtp_config()

    result =
      case :gen_smtp_client.open(options) do
        {:ok, connection} ->
          :ok = :gen_smtp_client.close(connection)
          :ok

        {:error, _type, _reason} ->
          :error
      end

    {result, Task.await(peer, @smtp_timeout)}
  end

  defp offer_starttls(socket) do
    :ok = :gen_tcp.send(socket, "220 localhost ready\r\n")
    assert {:ok, "EHLO " <> _} = :gen_tcp.recv(socket, 0, @smtp_timeout)
    :ok = :gen_tcp.send(socket, "250-localhost\r\n250 STARTTLS\r\n")
    assert {:ok, "STARTTLS\r\n"} = :gen_tcp.recv(socket, 0, @smtp_timeout)
    :ok = :gen_tcp.send(socket, "220 upgrade ready\r\n")
  end
end

# end of mailer_test.exs
