# Unfathomably BE - native_dns_fixture.ex
# Purpose: Serve counted DNS packets to the real OTP resolver in a test VM.
# Responsibilities: loopback-only UDP, owned responses, resolver restoration.
# Does not mock inet functions, contact public nameservers or clear shared caches.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.NativeDNSFixture do
  use GenServer

  import ExUnit.Callbacks, only: [on_exit: 1]

  @loopback {127, 0, 0, 1}
  @maximum_requests 64
  @resolver_options [
    :lookup,
    :nameservers,
    :alt_nameservers,
    :search,
    :domain,
    :timeout,
    :retry,
    :servfail_retry_timeout,
    :usevc,
    :edns,
    :resolv_conf
  ]

  def start(responses \\ %{}, options \\ []) when is_map(responses) and is_list(options) do
    if Mix.env() != :test, do: raise("Native DNS fixtures require the test environment")
    validate_sequences!(responses)

    original = Enum.map(@resolver_options, &{&1, :inet_db.res_option(&1)})
    host = Keyword.get(options, :host, "dns-#{System.unique_integer([:positive])}.example")

    if not is_binary(host) or byte_size(host) not in 1..253 do
      raise ArgumentError, "DNS fixture host must be a non-empty DNS name"
    end

    {:ok, server} = GenServer.start(__MODULE__, {host, responses, Keyword.get(options, :port, 0)})

    # Register restoration before altering process-global inet_db options.
    # Tests using this fixture must be async:false. There is no cache purge:
    # each owned hostname is unique and successful answers have a zero TTL.
    on_exit(fn ->
      restore(original)
      if Process.alive?(server), do: GenServer.stop(server)
    end)

    try do
      port = GenServer.call(server, :port)
      :ok = :inet_db.res_option(:resolv_conf, [])
      :ok = :inet_db.res_option(:lookup, [:dns])
      :ok = :inet_db.res_option(:nameservers, [{@loopback, port}])
      :ok = :inet_db.res_option(:alt_nameservers, [])
      :ok = :inet_db.res_option(:search, [])
      :ok = :inet_db.res_option(:domain, [])
      :ok = :inet_db.res_option(:timeout, 200)
      :ok = :inet_db.res_option(:retry, 1)
      :ok = :inet_db.res_option(:servfail_retry_timeout, 1)
      :ok = :inet_db.res_option(:usevc, false)
      :ok = :inet_db.res_option(:edns, false)
      %{server: server, host: host, port: port}
    rescue
      exception ->
        restore(original)
        if Process.alive?(server), do: GenServer.stop(server)
        reraise exception, __STACKTRACE__
    end
  end

  def requests(fixture), do: GenServer.call(fixture.server, :requests)

  def replace_responses(fixture, responses) do
    validate_sequences!(responses)
    GenServer.call(fixture.server, {:replace_responses, responses})
  end

  def snapshot_options, do: Enum.map(@resolver_options, &{&1, :inet_db.res_option(&1)})

  def restore(options) do
    # Setting resolv_conf reparses the file and changes nameservers/search.
    # Perform that synchronous reload first, then restore the exact captured
    # values, including intentionally empty lists. No shared cache is cleared.
    options
    |> Enum.sort_by(fn {option, _} -> option != :resolv_conf end)
    |> Enum.each(fn {option, value} -> :ok = :inet_db.res_option(option, value) end)
  end

  @impl true
  def init({host, responses, port}) do
    {:ok, socket} = :gen_udp.open(port, [:binary, {:ip, @loopback}, {:active, true}])
    {:ok, {@loopback, port}} = :inet.sockname(socket)

    {:ok,
     %{socket: socket, port: port, host: host, responses: responses, requests: [], timers: []}}
  end

  @impl true
  def handle_call(:port, _from, state), do: {:reply, state.port, state}
  def handle_call(:requests, _from, state), do: {:reply, Enum.reverse(state.requests), state}

  # A wire peer may change its owned zero-TTL answers after returning a
  # redirect. Keep the resolver and hostname intact so the next hop must
  # independently admit that same name, even when a socket could be reused.
  def handle_call({:replace_responses, responses}, _from, state),
    do: {:reply, :ok, %{state | responses: responses}}

  @impl true
  def handle_info({:udp, socket, ip, port, packet}, %{socket: socket} = state) do
    if length(state.requests) >= @maximum_requests,
      do: raise("Native DNS fixture request budget exceeded")

    case query(packet) do
      {:ok, id, host, family, question} ->
        request = %{host: host, family: family, at: System.monotonic_time(:millisecond)}
        state = %{state | requests: [request | state.requests]}

        action =
          if host == state.host do
            position = Enum.count(state.requests, &(&1.host == host and &1.family == family)) - 1
            sequence_action(Map.get(state.responses, family, :nxdomain), position)
          else
            :nxdomain
          end

        {:noreply, reply(state, ip, port, id, family, question, action)}

      :error ->
        {:stop, :invalid_owned_dns_query, state}
    end
  end

  def handle_info({:reply, ip, port, packet}, state) do
    :ok = :gen_udp.send(state.socket, ip, port, packet)
    {:noreply, state}
  end

  # Zero-TTL sequences model a name changing between validation and dialing.
  # A and AAAA advance independently. Keep the last answer after exhaustion,
  # rather than cycling back to a public address and hiding a repeated lookup.
  defp sequence_action({:sequence, actions}, position) do
    Enum.at(actions, min(position, length(actions) - 1))
  end

  defp sequence_action(action, _position), do: action

  defp validate_sequences!(responses) do
    Enum.each(responses, fn
      {_family, {:sequence, actions}} ->
        unless is_list(actions) and length(actions) in 1..@maximum_requests and
                 Enum.all?(actions, &(not match?({:sequence, _}, &1))) do
          raise ArgumentError, "DNS sequences require 1..64 non-sequence answers"
        end

      _response ->
        :ok
    end)
  end

  @impl true
  def terminate(_reason, state) do
    Enum.each(state.timers, &Process.cancel_timer/1)
    :gen_udp.close(state.socket)
  end

  # DNS packet layout (network byte order): 12-byte header, QNAME labels,
  # QTYPE and QCLASS. Replies copy that exact question and point each answer
  # name back to offset 12 with c00c. No production decoder is used here.
  defp query(
         <<id::16, _flags::16, 1::16, _answers::16, _authority::16, _extra::16, rest::binary>>
       )
       when byte_size(rest) <= 500 do
    with {:ok, labels, <<type::16, 1::16, _extra::binary>> = tail} <- labels(rest, [], 0),
         family when family in [:inet, :inet6] <- family(type) do
      size = byte_size(rest) - byte_size(tail) + 4
      question = binary_part(rest, 0, size)
      {:ok, id, Enum.join(labels, ".") |> String.downcase(), family, question}
    else
      _ -> :error
    end
  end

  defp query(_), do: :error

  defp labels(<<0, tail::binary>>, labels, _size), do: {:ok, Enum.reverse(labels), tail}

  defp labels(<<length, rest::binary>>, labels, size)
       when length in 1..63 and size + length + 1 <= 254 and byte_size(rest) >= length do
    <<label::binary-size(^length), tail::binary>> = rest
    labels(tail, [label | labels], size + length + 1)
  end

  defp labels(_, _, _), do: :error
  defp family(1), do: :inet
  defp family(28), do: :inet6
  defp family(_), do: :invalid

  defp reply(state, _ip, _port, _id, _family, _question, :drop), do: state

  defp reply(state, ip, port, id, family, question, {:delay, delay, action})
       when is_integer(delay) and delay in 0..1_000 do
    packet = response(id, family, question, action)
    timer = Process.send_after(self(), {:reply, ip, port, packet}, delay)
    %{state | timers: [timer | state.timers]}
  end

  defp reply(state, ip, port, id, family, question, action) do
    :ok = :gen_udp.send(state.socket, ip, port, response(id, family, question, action))
    state
  end

  defp response(id, _family, question, :nxdomain),
    do: <<id::16, 0x8183::16, 1::16, 0::16, 0::16, 0::16, question::binary>>

  defp response(id, _family, question, {:nxdomain_soa, zone, ttl, minimum}) do
    owner = encode_name(zone)
    server = encode_name("native-dns-fixture.example")
    # SOA contains the primary server and mailbox followed by five 32-bit fields.
    # These fixtures use an arbitrary serial and one-second maintenance timers.
    fields = <<server::binary, server::binary, 1::32, 1::32, 1::32, 1::32, minimum::32>>
    soa = <<owner::binary, 6::16, 1::16, ttl::32, byte_size(fields)::16, fields::binary>>
    <<id::16, 0x8183::16, 1::16, 0::16, 1::16, 0::16, question::binary, soa::binary>>
  end

  defp response(id, _family, question, :servfail),
    do: <<id::16, 0x8182::16, 1::16, 0::16, 0::16, 0::16, question::binary>>

  defp response(id, family, question, {:addresses, addresses}) when length(addresses) <= 16 do
    answers = Enum.map_join(addresses, &answer(family, &1))
    count = length(addresses)
    <<id::16, 0x8180::16, 1::16, count::16, 0::16, 0::16, question::binary, answers::binary>>
  end

  defp answer(:inet, {a, b, c, d}),
    do: <<0xC00C::16, 1::16, 1::16, 0::32, 4::16, a, b, c, d>>

  defp answer(:inet6, {a, b, c, d, e, f, g, h}),
    do:
      <<0xC00C::16, 28::16, 1::16, 0::32, 16::16, a::16, b::16, c::16, d::16, e::16, f::16, g::16,
        h::16>>

  defp encode_name(name) do
    labels =
      name |> String.split(".", trim: true) |> Enum.map_join(&<<byte_size(&1), &1::binary>>)

    labels <> <<0>>
  end
end

# end of native_dns_fixture.ex
