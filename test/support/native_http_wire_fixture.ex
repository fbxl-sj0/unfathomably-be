# Project: Unfathomably transport qualification
# File: native_http_wire_fixture.ex
# Purpose: Own bounded loopback HTTP, TLS, CONNECT and SOCKS peers for tests.
# Responsibilities: Real socket observations, finite payloads and exact cleanup.
# Does not route to Internet origins or create social activities.
defmodule Pleroma.NativeHTTPWireFixture do
  import ExUnit.Assertions
  import ExUnit.Callbacks, only: [on_exit: 1]

  @body "owned native HTTP fixture"
  @timeout 2_000
  @header_limit 16_384
  @body_limit 65_536

  def body, do: @body

  def certificate(hosts) do
    directory = Path.join(System.tmp_dir!(), "uf-wire-cert-#{System.unique_integer([:positive])}")
    File.mkdir!(directory)
    cert = Path.join(directory, "cert.pem")
    key = Path.join(directory, "key.pem")
    hosts = List.wrap(hosts)

    san =
      Enum.map_join(hosts, ",", fn
        {:ip, ip} -> "IP:#{:inet.ntoa(ip)}"
        host -> "DNS:#{host}"
      end)

    common_name =
      case hd(hosts) do
        {:ip, ip} -> :inet.ntoa(ip)
        host -> host
      end

    on_exit(fn ->
      assert Path.dirname(Path.expand(directory)) == Path.expand(System.tmp_dir!())
      File.rm_rf!(directory)
    end)

    ca = Path.join(directory, "ca.pem")
    ca_key = Path.join(directory, "ca-key.pem")
    request = Path.join(directory, "request.pem")
    extensions = Path.join(directory, "extensions.txt")

    # Trust the issuing CA, not a self-signed server certificate. This keeps
    # hostname rejection independent of the certificate-chain rejection path.
    File.write!(
      extensions,
      "basicConstraints=critical,CA:FALSE\n" <>
        "keyUsage=critical,digitalSignature,keyEncipherment\n" <>
        "extendedKeyUsage=serverAuth\nsubjectAltName=#{san}\n"
    )

    openssl([
      "req",
      "-x509",
      "-nodes",
      "-newkey",
      "rsa:2048",
      "-keyout",
      ca_key,
      "-out",
      ca,
      "-subj",
      "/CN=Unfathomably private wire CA",
      "-days",
      "1",
      "-addext",
      "basicConstraints=critical,CA:TRUE",
      "-addext",
      "keyUsage=critical,keyCertSign,cRLSign"
    ])

    openssl([
      "req",
      "-nodes",
      "-newkey",
      "rsa:2048",
      "-keyout",
      key,
      "-out",
      request,
      "-subj",
      "/CN=#{common_name}"
    ])

    openssl([
      "x509",
      "-req",
      "-in",
      request,
      "-CA",
      ca,
      "-CAkey",
      ca_key,
      "-CAcreateserial",
      "-out",
      cert,
      "-days",
      "1",
      "-extfile",
      extensions
    ])

    %{cert: cert, key: key, ca: ca}
  end

  defp openssl(arguments) do
    {output, status} =
      System.cmd("timeout", ["10", "openssl" | arguments], stderr_to_stdout: true)

    assert status == 0, String.slice(output, 0, 2_000)
  end

  def start(options \\ []) do
    mode = Keyword.get(options, :mode, :http)
    tls = Keyword.get(options, :tls)
    ip = Keyword.get(options, :ip, {127, 0, 0, 1})
    listen_options = [:binary, active: false, ip: ip, reuseaddr: true]

    {transport, listener} =
      if mode == :tls do
        {:ok, listener} = :ssl.listen(0, listen_options ++ tls_options(tls))
        {:ssl, listener}
      else
        {:ok, listener} = :gen_tcp.listen(0, listen_options)
        {:gen_tcp, listener}
      end

    {:ok, {^ip, port}} = socket_name(transport, listener)
    parent = self()
    ref = make_ref()
    count = Keyword.get(options, :connections, 1)

    processes =
      for _ <- 1..count do
        spawn(fn -> accept(transport, listener, mode, options, parent, ref) end)
      end

    on_exit(fn ->
      Enum.each(processes, fn pid -> if Process.alive?(pid), do: Process.exit(pid, :kill) end)
      transport.close(listener)
    end)

    %{port: port, ref: ref}
  end

  defp socket_name(:gen_tcp, listener), do: :inet.sockname(listener)
  defp socket_name(:ssl, listener), do: :ssl.sockname(listener)

  defp tls_options(%{cert: cert, key: key}) do
    [
      certfile: String.to_charlist(cert),
      keyfile: String.to_charlist(key),
      alpn_preferred_protocols: ["http/1.1"]
    ]
  end

  defp accept(:ssl, listener, :tls, options, parent, ref) do
    case :ssl.transport_accept(listener, accept_timeout(options)) do
      {:ok, socket} ->
        case :ssl.handshake(socket, @timeout) do
          {:ok, socket} ->
            {:ok, info} = :ssl.connection_information(socket, [:sni_hostname])
            send(parent, {:wire_tls, ref, info[:sni_hostname]})
            serve(:ssl, socket, options, parent, ref)
            :ssl.close(socket)

          {:error, reason} ->
            send(parent, {:wire_tls_failed, ref, reason})
        end

      {:error, :closed} ->
        :ok

      {:error, reason} ->
        send(parent, {:wire_accept_failed, ref, reason})
    end
  end

  defp accept(:gen_tcp, listener, mode, options, parent, ref) do
    case :gen_tcp.accept(listener, accept_timeout(options)) do
      {:ok, socket} ->
        if options[:observe_accepts], do: send(parent, {:wire_accepted, ref})
        serve_mode(mode, socket, options, parent, ref)
        :gen_tcp.close(socket)

      {:error, :closed} ->
        :ok

      {:error, reason} ->
        send(parent, {:wire_accept_failed, ref, reason})
    end
  end

  defp accept_timeout(options) do
    # All finite-chain acceptors start together. Later redirect hops need a
    # listener beyond the first request's deadline, not a longer client timeout.
    timeout = Keyword.get(options, :accept_timeout, @timeout)
    assert is_integer(timeout) and timeout in 1..10_000
    timeout
  end

  defp serve_mode(:http, socket, options, parent, ref),
    do: serve(:gen_tcp, socket, options, parent, ref)

  defp serve_mode(:connect, socket, options, parent, ref) do
    case read_request(:gen_tcp, socket) do
      :closed ->
        :ok

      {request, _body} ->
        send(parent, {:wire_connect, ref, request})
        status = Keyword.get(options, :status, 200)

        if status == 200 do
          :ok = :gen_tcp.send(socket, "HTTP/1.1 200 Connection Established\r\n\r\n")
          serve(:gen_tcp, socket, options, parent, ref)
        else
          :ok = :gen_tcp.send(socket, "HTTP/1.1 #{status} Refused\r\nContent-Length: 0\r\n\r\n")
        end
    end
  end

  defp serve_mode(:socks, socket, options, parent, ref) do
    with {:ok, <<5, count>>} <- :gen_tcp.recv(socket, 2, @timeout),
         {:ok, methods} <- :gen_tcp.recv(socket, count, @timeout),
         true <- :binary.match(methods, <<0>>) != :nomatch,
         :ok <- :gen_tcp.send(socket, <<5, 0>>),
         {:ok, <<5, 1, 0, type>>} <- :gen_tcp.recv(socket, 4, @timeout),
         {:ok, host} <- socks_address(socket, type),
         {:ok, <<port::16>>} <- :gen_tcp.recv(socket, 2, @timeout) do
      send(parent, {:wire_socks, ref, type, host, port})
      :ok = :gen_tcp.send(socket, <<5, 0, 0, 1, 127, 0, 0, 1, 0, 0>>)
      serve(:gen_tcp, socket, options, parent, ref)
    else
      {:error, :closed} -> :ok
      error -> send(parent, {:wire_socks_failed, ref, error})
    end
  end

  defp socks_address(socket, 1) do
    with {:ok, <<a, b, c, d>>} <- :gen_tcp.recv(socket, 4, @timeout), do: {:ok, {a, b, c, d}}
  end

  defp socks_address(socket, 4) do
    with {:ok, <<a::16, b::16, c::16, d::16, e::16, f::16, g::16, h::16>>} <-
           :gen_tcp.recv(socket, 16, @timeout),
         do: {:ok, {a, b, c, d, e, f, g, h}}
  end

  defp socks_address(socket, 3) do
    with {:ok, <<size>>} <- :gen_tcp.recv(socket, 1, @timeout),
         do: :gen_tcp.recv(socket, size, @timeout)
  end

  defp serve(transport, socket, options, parent, ref) do
    requests = Keyword.get(options, :requests, 1)

    Enum.reduce_while(1..requests, :ok, fn _, _ ->
      case read_request(transport, socket) do
        :closed ->
          {:halt, :ok}

        {request, body} ->
          send(parent, {:wire_request, ref, request, body})
          connection = if requests > 1, do: "keep-alive", else: "close"

          response =
            case Keyword.get(options, :reply) do
              nil ->
                "HTTP/1.1 200 OK\r\nContent-Length: #{byte_size(@body)}\r\nConnection: #{connection}\r\n\r\n" <>
                  @body

              reply when is_function(reply, 2) ->
                reply.(request, body)
            end

          # Custom replies model real redirects, not an adapter stub. Bound
          # fixture output just as strictly as requests received from clients.
          assert is_binary(response) and byte_size(response) <= @header_limit + @body_limit
          :ok = transport.send(socket, response)

          {:cont, :ok}
      end
    end)
  end

  defp read_request(transport, socket, bytes \\ "") do
    assert byte_size(bytes) <= @header_limit

    case :binary.match(bytes, "\r\n\r\n") do
      {position, 4} ->
        size = position + 4
        headers = binary_part(bytes, 0, size)
        body = binary_part(bytes, size, byte_size(bytes) - size)

        length =
          case Regex.run(~r/\r\ncontent-length:\s*(\d+)\r\n/i, headers) do
            [_, value] -> String.to_integer(value)
            nil -> 0
          end

        assert length <= @body_limit and byte_size(body) <= length
        read_body(transport, socket, headers, body, length)

      :nomatch ->
        case transport.recv(socket, 0, @timeout) do
          {:ok, data} -> read_request(transport, socket, bytes <> data)
          {:error, :closed} -> :closed
          {:error, :timeout} -> :closed
        end
    end
  end

  defp read_body(_transport, _socket, headers, body, length) when byte_size(body) == length,
    do: {headers, body}

  defp read_body(transport, socket, headers, body, length) do
    case transport.recv(socket, length - byte_size(body), @timeout) do
      {:ok, data} -> read_body(transport, socket, headers, body <> data, length)
      {:error, :closed} -> :closed
    end
  end
end

# end of native_http_wire_fixture.ex
