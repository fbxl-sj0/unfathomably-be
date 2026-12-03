# Project: Unfathomably streaming permission qualification
# File: streaming_scope_wire_test.exs
# Purpose: Exercise consent and credentials over real local WS/SSE connections.
# Responsibilities: Handshakes, private frames, precedence and owned cleanup.
# Does not contact peers or production, or claim a browser/page soak.

defmodule Pleroma.Integration.StreamingScopeWireTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.FollowingRelationship
  alias Pleroma.Integration.WebsocketClient
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.Streamer

  @moduletag needs_streamer: true, capture_log: true
  @combined ["read:statuses", "read:notifications"]

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    clear_config([:activitypub, :authorized_fetch_mode], false)
    uri = URI.parse(Endpoint.url())
    assert Mix.env() == :test and uri.host in ["localhost", "127.0.0.1"]
    assert uri.scheme == "http" and uri.port in 4001..4099
    :ok
  end

  for transport <- [:websocket, :sse],
      scope <- ["push", "write", "read:statuses", "read:notifications"] do
    test "#{transport} rejects #{scope}-only combined reads over HTTP Bearer" do
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: [unquote(scope)])
      assert_denied(unquote(transport), "/api/v1/streaming/user", bearer(token))
    end
  end

  for transport <- [:websocket, :sse], scopes <- [["read"], @combined] do
    test "#{transport} accepts #{inspect(scopes)} over HTTP Bearer" do
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: unquote(scopes))
      open_stream(unquote(transport), "/api/v1/streaming/user", bearer(token), token)
      assert await_subscription(user, token)
    end
  end

  for transport <- [:websocket, :sse], style <- [:query, :header] do
    test "#{transport} accepts chat-only consent using #{style} credentials" do
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: ["read:chats"])
      path = "/api/v1/streaming?stream=user:pleroma_chat"
      {path, headers} = credentials(path, unquote(style), token)
      open_stream(unquote(transport), path, headers, token)
      assert await_subscription(user, token, "user:pleroma_chat")
    end
  end

  for transport <- [:websocket, :sse] do
    test "#{transport} retains explicit query precedence over a valid header" do
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: ["read"])

      assert_denied(
        unquote(transport),
        "/api/v1/streaming/user?access_token=invalid",
        bearer(token)
      )
    end

    test "#{transport} rejects ambiguous Authorization headers" do
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: ["read"])
      assert_denied(unquote(transport), "/api/v1/streaming/user", bearer(token) ++ bearer(token))
    end

    test "#{transport} checks current follow consent before sending a private frame" do
      user = insert(:user)
      token = insert(:oauth_token, user: user, scopes: @combined ++ ["read:follows"])
      connection = open_stream(unquote(transport), "/api/v1/streaming/user", bearer(token), token)
      assert await_subscription(user, token)
      item = %{follower: user, following: insert(:user), state: :follow_accept}

      token = token |> Ecto.Changeset.change(scopes: @combined) |> Repo.update!()
      Streamer.stream("follow_relationship", item)
      assert :ok = Streamer.wait_for_test_streams(self())
      assert_no_follow_frame(unquote(transport), connection)

      token |> Ecto.Changeset.change(scopes: @combined ++ ["read:follows"]) |> Repo.update!()
      Streamer.stream("follow_relationship", item)
      assert :ok = Streamer.wait_for_test_streams(self())
      assert_follow_frame(unquote(transport), connection, user.id)
    end
  end

  test "subprotocol credentials retain precedence over the new header fallback" do
    user = insert(:user)
    read = insert(:oauth_token, user: user, scopes: ["read"])
    limited = insert(:oauth_token, user: user, scopes: ["read:statuses"])

    assert_denied(:websocket, "/api/v1/streaming/user", [
      {"sec-websocket-protocol", limited.token} | bearer(read)
    ])
  end

  test "a live socket cannot subscribe beyond its narrow consent" do
    user = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["read:statuses"])
    socket = open_stream(:websocket, "/api/v1/streaming", bearer(token), token)
    WebsocketClient.send_text(socket, Jason.encode!(%{type: "subscribe", stream: "user"}))
    assert_receive {:text, text}, 1_000
    event = Jason.decode!(text)
    assert event["event"] == "pleroma:respond"

    assert Jason.decode!(event["payload"]) == %{
             "type" => "subscribe",
             "result" => "error",
             "error" => "unauthorized"
           }

    refute Enum.any?(Registry.lookup(Streamer.registry(), "user:#{user.id}"), fn {_pid, id} ->
             id == token.id
           end)
  end

  for direction <- [:followers, :following], scope <- ["push", "write"] do
    test "#{scope} cannot read the owner's hidden #{direction} page" do
      user = insert(:user, hide_followers: true, hide_follows: true)
      other = insert(:user)

      {follower, following} =
        if unquote(direction) == :followers, do: {other, user}, else: {user, other}

      assert {:ok, _, _} = FollowingRelationship.follow(follower, following, :follow_accept)
      read = insert(:oauth_token, user: user, scopes: ["read"])
      limited = insert(:oauth_token, user: user, scopes: [unquote(scope)])
      path = "/users/#{user.nickname}/#{unquote(direction)}?page=1"

      owner =
        build_conn() |> put_req_header("authorization", "Bearer " <> read.token) |> get(path)

      assert owner.status == 200 and owner.resp_body =~ other.ap_id
      assert get_resp_header(owner, "cache-control") == ["private, no-store, max-age=0"]

      hidden =
        build_conn() |> put_req_header("authorization", "Bearer " <> limited.token) |> get(path)

      if unquote(direction) == :followers do
        # Public counts remain readable, but list consent still hides identities.
        assert hidden.status == 200
        assert Jason.decode!(hidden.resp_body)["orderedItems"] == []
      else
        assert hidden.status == 403
      end

      refute hidden.resp_body =~ other.ap_id
    end
  end

  test "bearer-only private permalinks and embeds cannot bypass signed-fetch identity" do
    user = insert(:user)

    assert {:ok, activity} =
             CommonAPI.post(user, %{status: "private permalink fixture", visibility: "private"})

    object = Object.normalize(activity, fetch: false)
    assert :ok = Streamer.wait_for_test_streams(self())

    for scopes <- [["push"], ["write"], ["read"]] do
      token = insert(:oauth_token, user: user, scopes: scopes)

      for {path, accept} <- [
            {URI.parse(object.data["id"]).path, "application/activity+json"},
            {URI.parse(activity.data["id"]).path, "application/activity+json"},
            {"/notice/#{activity.id}", "text/html"},
            {"/notice/#{activity.id}/embed_player", "text/html"}
          ] do
        response =
          build_conn()
          |> put_req_header("authorization", "Bearer " <> token.token)
          |> put_req_header("accept", accept)
          |> get(path)

        assert response.status == 404
        refute response.resp_body =~ "private permalink fixture"
      end
    end
  end

  test "private REST status reads require read consent even for the token owner" do
    user = insert(:user)

    assert {:ok, activity} =
             CommonAPI.post(user, %{status: "private REST fixture", visibility: "private"})

    assert :ok = Streamer.wait_for_test_streams(self())

    for scopes <- [["read:statuses"], ["push"], ["write"]] do
      token = insert(:oauth_token, user: user, scopes: scopes)

      response =
        build_conn()
        |> put_req_header("authorization", "Bearer " <> token.token)
        |> get("/api/v1/statuses/#{activity.id}")

      if scopes == ["read:statuses"] do
        assert response.status == 200 and response.resp_body =~ "private REST fixture"
      else
        assert response.status in [401, 403, 404]
        refute response.resp_body =~ "private REST fixture"
      end
    end
  end

  defp bearer(token), do: [{"authorization", "Bearer " <> token.token}]
  defp credentials(path, :header, token), do: {path, bearer(token)}
  defp credentials(path, :query, token), do: {path <> "&access_token=" <> token.token, []}

  defp assert_denied(:websocket, path, headers) do
    assert {:error, %WebSockex.RequestError{code: 401}} =
             WebsocketClient.start_link(self(), ws_url(path), headers)
  end

  defp assert_denied(:sse, path, headers) do
    {socket, status, _headers, _body} = http_open(path, headers)
    :gen_tcp.close(socket)
    assert status == 401
  end

  defp open_stream(:websocket, path, headers, token) do
    assert {:ok, socket} = WebsocketClient.start_link(self(), ws_url(path), headers)
    connections = registered_connections(token.id)

    on_exit(fn ->
      WebsocketClient.close(socket)
      close_registered(connections)
    end)

    socket
  end

  defp open_stream(:sse, path, headers, token) do
    {socket, status, headers, body} = http_open(path, headers)
    connections = registered_connections(token.id)

    on_exit(fn ->
      :gen_tcp.close(socket)
      close_registered(connections)
    end)

    assert status == 200
    assert headers["content-type"] =~ "text/event-stream"
    assert headers["cache-control"] =~ "no-store"
    {socket, body}
  end

  defp ws_url(path),
    do: Endpoint.url() |> URI.merge(path) |> Map.put(:scheme, "ws") |> URI.to_string()

  defp http_open(path, headers) do
    uri = URI.parse(Endpoint.url())

    assert {:ok, socket} =
             :gen_tcp.connect(
               String.to_charlist(uri.host),
               uri.port,
               [:binary, active: false],
               2_000
             )

    request = [
      "GET ",
      path,
      " HTTP/1.1\r\nHost: ",
      uri.host,
      ":",
      to_string(uri.port),
      "\r\nConnection: close\r\n",
      Enum.map(headers, fn {name, value} -> [name, ": ", value, "\r\n"] end),
      "\r\n"
    ]

    assert :ok = :gen_tcp.send(socket, request)
    {head, body} = receive_headers(socket, "")
    [status | lines] = String.split(head, "\r\n")
    [_, code | _] = String.split(status, " ")

    headers =
      Map.new(lines, fn line ->
        [key, value] = String.split(line, ":", parts: 2)
        {String.downcase(key), String.trim(value)}
      end)

    {socket, String.to_integer(code), headers, body}
  end

  defp receive_headers(socket, buffer) do
    assert byte_size(buffer) < 65_536

    case String.split(buffer, "\r\n\r\n", parts: 2) do
      [head, body] ->
        {head, body}

      [_] ->
        assert {:ok, data} = :gen_tcp.recv(socket, 0, 2_000)
        receive_headers(socket, buffer <> data)
    end
  end

  defp await_subscription(user, token, stream \\ "user", remaining \\ 200)
  defp await_subscription(_user, _token, _stream, 0), do: false

  defp await_subscription(user, token, stream, remaining) do
    if Enum.any?(Registry.lookup(Streamer.registry(), "#{stream}:#{user.id}"), fn {_pid, id} ->
         id == token.id
       end) do
      true
    else
      Process.sleep(5)
      await_subscription(user, token, stream, remaining - 1)
    end
  end

  defp assert_no_follow_frame(:websocket, _socket), do: refute_receive({:text, _}, 200)

  defp assert_no_follow_frame(:sse, {socket, body}),
    do: assert({:error, :timeout} == receive_event(socket, body, deadline(200)))

  defp assert_follow_frame(:websocket, _socket, user_id) do
    assert_receive {:text, text}, 1_000
    event = Jason.decode!(text)
    assert event["event"] == "pleroma:follow_relationships_update"
    assert Jason.decode!(event["payload"])["follower"]["id"] == user_id
  end

  defp assert_follow_frame(:sse, {socket, body}, user_id) do
    assert {:ok, "pleroma:follow_relationships_update", payload} =
             receive_event(socket, body, deadline(1_000))

    assert Jason.decode!(payload)["follower"]["id"] == user_id
  end

  defp deadline(milliseconds), do: System.monotonic_time(:millisecond) + milliseconds

  defp receive_event(socket, buffer, expires) do
    assert byte_size(buffer) < 131_072

    case Regex.run(~r/(?:^|\n)event: ([^\n]+)\ndata: ([^\n]*)\n\n/, buffer) do
      [_, name, payload] ->
        {:ok, name, payload}

      nil ->
        left = expires - System.monotonic_time(:millisecond)

        if left > 0 do
          case :gen_tcp.recv(socket, 0, left) do
            {:ok, data} -> receive_event(socket, buffer <> data, expires)
            error -> error
          end
        else
          {:error, :timeout}
        end
    end
  end

  defp registered_connections(token_id) do
    for {pid, id} <-
          Registry.select(Streamer.registry(), [{{:_, :"$1", :"$2"}, [], [{{:"$1", :"$2"}}]}]),
        id == token_id,
        do: pid
  end

  defp close_registered(connections) do
    # These IDs were allocated in this private test. Retire owned connections
    # immediately rather than leaving SSE loops waiting for their heartbeat.
    # Capture PIDs before ExUnit stops the test-owned registry.
    for pid <- Enum.uniq(connections) do
      monitor = Process.monitor(pid)
      send(pid, :close)

      receive do
        {:DOWN, ^monitor, :process, ^pid, _} -> :ok
      after
        1_000 -> Process.exit(pid, :kill)
      end
    end
  end
end

# end of streaming_scope_wire_test.exs
