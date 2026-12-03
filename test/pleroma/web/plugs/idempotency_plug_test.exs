# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.IdempotencyPlugTest do
  # Relies on Cachex, has to stay synchronous
  use Pleroma.DataCase

  import Plug.Conn
  import Plug.Test

  alias Pleroma.Web.Plugs.IdempotencyPlug
  alias Plug.Conn

  test "returns result from cache" do
    key = "test1"
    orig_request_id = "test1"
    second_request_id = "test2"
    body = "testing"
    status = 200

    :post
    |> conn("/cofe")
    |> put_req_header("idempotency-key", key)
    |> Conn.put_resp_header("x-request-id", orig_request_id)
    |> Conn.put_resp_content_type("application/json")
    |> IdempotencyPlug.call([])
    |> Conn.send_resp(status, body)

    conn =
      :post
      |> conn("/cofe")
      |> put_req_header("idempotency-key", key)
      |> Conn.put_resp_header("x-request-id", second_request_id)
      |> Conn.put_resp_content_type("application/json")
      |> IdempotencyPlug.call([])

    assert_raise Conn.AlreadySentError, fn ->
      Conn.send_resp(conn, :im_a_teapot, "no cofe")
    end

    assert conn.resp_body == body
    assert conn.status == status

    assert [^second_request_id] = Conn.get_resp_header(conn, "x-request-id")
    assert [^orig_request_id] = Conn.get_resp_header(conn, "x-original-request-id")
    assert [^key] = Conn.get_resp_header(conn, "idempotency-key")
    assert ["true"] = Conn.get_resp_header(conn, "idempotent-replayed")
    assert ["application/json; charset=utf-8"] = Conn.get_resp_header(conn, "content-type")
  end

  test "pass conn downstream if the cache not found" do
    key = "test2"
    orig_request_id = "test3"
    body = "testing"
    status = 200

    conn =
      :post
      |> conn("/cofe")
      |> put_req_header("idempotency-key", key)
      |> Conn.put_resp_header("x-request-id", orig_request_id)
      |> Conn.put_resp_content_type("application/json")
      |> IdempotencyPlug.call([])
      |> Conn.send_resp(status, body)

    assert conn.resp_body == body
    assert conn.status == status

    assert [] = Conn.get_resp_header(conn, "idempotent-replayed")
    assert [^key] = Conn.get_resp_header(conn, "idempotency-key")
  end

  test "serializes concurrent requests with the same scoped key" do
    key = "concurrent"
    parent = self()

    first =
      Task.async(fn ->
        conn =
          :post
          |> conn("/cofe")
          |> assign(:user, %{id: "alice"})
          |> put_req_header("idempotency-key", key)
          |> Conn.put_resp_header("x-request-id", "first")
          |> Conn.put_resp_content_type("application/json")
          |> IdempotencyPlug.call([])

        send(parent, :first_request_locked)

        receive do
          :finish_first_request -> Conn.send_resp(conn, 200, "first response")
        end
      end)

    assert_receive :first_request_locked

    second =
      Task.async(fn ->
        :post
        |> conn("/cofe")
        |> assign(:user, %{id: "alice"})
        |> put_req_header("idempotency-key", key)
        |> Conn.put_resp_header("x-request-id", "second")
        |> Conn.put_resp_content_type("application/json")
        |> IdempotencyPlug.call([])
      end)

    assert Task.yield(second, 50) == nil
    send(first.pid, :finish_first_request)

    Task.await(first)
    replayed = Task.await(second)

    assert replayed.status == 200
    assert replayed.resp_body == "first response"
    assert ["true"] = Conn.get_resp_header(replayed, "idempotent-replayed")
  end

  test "does not replay a key across authenticated users" do
    key = "user-scoped"

    :post
    |> conn("/cofe")
    |> assign(:user, %{id: "alice"})
    |> put_req_header("idempotency-key", key)
    |> Conn.put_resp_header("x-request-id", "alice-request")
    |> Conn.put_resp_content_type("application/json")
    |> IdempotencyPlug.call([])
    |> Conn.send_resp(200, "alice")

    bob =
      :post
      |> conn("/cofe")
      |> assign(:user, %{id: "bob"})
      |> put_req_header("idempotency-key", key)
      |> Conn.put_resp_header("x-request-id", "bob-request")
      |> Conn.put_resp_content_type("application/json")
      |> IdempotencyPlug.call([])

    refute bob.halted
    assert [] = Conn.get_resp_header(bob, "idempotent-replayed")
  end

  test "releases the claim for a response marked no-store" do
    request = fn ->
      :post
      |> conn("/cofe")
      |> put_req_header("idempotency-key", "transient-response")
      |> IdempotencyPlug.call([])
    end

    first =
      request.()
      |> put_resp_header("cache-control", "private, No-Store")
      |> send_resp(200, "first response")

    assert get_resp_header(first, "idempotency-key") == []

    next = request.()
    refute next.halted
    assert send_resp(next, 200, "fresh response").resp_body == "fresh response"
  end

  test "each OAuth session has its own replay scope" do
    request = fn token_id ->
      :post
      |> conn("/cofe")
      |> assign(:user, %{id: "reader"})
      |> assign(:token, %{id: token_id, scopes: ["write:statuses"]})
      |> put_req_header("idempotency-key", "session-retry")
      |> IdempotencyPlug.call([])
    end

    assert send_resp(request.("first-session"), 200, "posted").status == 200
    assert request.("first-session").halted

    other = request.("second-session")
    refute other.halted
    assert send_resp(other, 200, "posted independently").status == 200
  end

  test "an authenticated status response received from a peer replays in its own scope" do
    key = "peer-status"
    token = %{id: "status-session", scopes: ["write:statuses"]}
    user = %{id: "status-owner"}
    cache_key = {{:token, token.id, token.scopes, user.id}, "POST", "/api/v1/statuses", key}
    record = {"peer-request", "application/json", 200, ["{", ~s("id":"example"), "}"]}

    assert {:commit, ^record} = IdempotencyPlug.store_peer_response(cache_key, record)
    late = put_elem(record, 3, ~s({"id":"late"}))
    assert {:ignore, ^record} = IdempotencyPlug.store_peer_response(cache_key, late)

    retry =
      :post
      |> conn("/api/v1/statuses")
      |> assign(:user, user)
      |> assign(:token, token)
      |> put_req_header("idempotency-key", key)
      |> IdempotencyPlug.call([])

    assert retry.halted
    assert IO.iodata_to_binary(retry.resp_body) == ~s({"id":"example"})
    assert get_resp_header(retry, "x-original-request-id") == ["peer-request"]
  end

  test "only accepts bounded successful status responses from a peer" do
    key = {{:token, "session", ["write"], "owner"}, "POST", "/api/v1/statuses", "peer-policy"}
    ok = {"request", "application/json", 200, "{}"}
    large = put_elem(ok, 3, :binary.copy("x", 256 * 1024 + 1))

    assert {:error, :unsupported_peer_response} =
             IdempotencyPlug.store_peer_response(key, put_elem(ok, 2, 409))

    assert {:error, :unsupported_peer_response} =
             IdempotencyPlug.store_peer_response(key, large)

    assert {:error, :unsupported_peer_response} =
             IdempotencyPlug.store_peer_response(put_elem(key, 2, "/api/v1/apps"), ok)
  end

  test "passes conn downstream if idempotency is not present in headers" do
    orig_request_id = "test4"
    body = "testing"
    status = 200

    conn =
      :post
      |> conn("/cofe")
      |> Conn.put_resp_header("x-request-id", orig_request_id)
      |> Conn.put_resp_content_type("application/json")
      |> IdempotencyPlug.call([])
      |> Conn.send_resp(status, body)

    assert [] = Conn.get_resp_header(conn, "idempotency-key")
  end

  test "doesn't work with GET/DELETE" do
    key = "test3"
    body = "testing"
    status = 200

    conn =
      :get
      |> conn("/cofe")
      |> put_req_header("idempotency-key", key)
      |> IdempotencyPlug.call([])
      |> Conn.send_resp(status, body)

    assert [] = Conn.get_resp_header(conn, "idempotency-key")

    conn =
      :delete
      |> conn("/cofe")
      |> put_req_header("idempotency-key", key)
      |> IdempotencyPlug.call([])
      |> Conn.send_resp(status, body)

    assert [] = Conn.get_resp_header(conn, "idempotency-key")
  end
end
