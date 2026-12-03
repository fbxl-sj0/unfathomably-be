# Project: Unfathomably account security
# File: reauthentication_limiter_test.exs
# Purpose: Prove shared sensitive-action budgets and controller wiring.
# Responsibilities: Isolation, expiry, concurrency, cleanup and fail-closed behavior.
# Does not write production data or substitute node-local cache counters for SQL.

defmodule Pleroma.Security.ReauthenticationLimiterTest do
  use Pleroma.Web.ConnCase, async: false

  import Mock
  import Pleroma.Factory

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Repo
  alias Pleroma.Security.ReauthenticationLimiter, as: Limiter
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.Plugs.SensitiveReauthentication, as: Protection

  @table "unfathomably_reauthentication_buckets"

  setup do
    clear_config(:reauthentication_limit, window_seconds: 60, session_limit: 2, account_limit: 4)
    access = oauth_access(["write:accounts", "write:security"])
    Map.update!(access, :conn, fn conn -> %{conn | method: "POST"} end)
  end

  test "one session reaches a fixed shared allowance", %{user: user, token: token} do
    assert :ok = Limiter.consume(user.id, token.id)
    assert :ok = Limiter.consume(user.id, token.id)
    assert {:limited, seconds} = Limiter.consume(user.id, token.id)
    assert seconds in 1..60
    assert Repo.query!("SELECT attempts FROM #{@table} ORDER BY attempts").rows == [[2], [2]]
  end

  test "denied requests do not extend expiry or charge the account again", %{conn: conn} do
    refute Protection.call(conn, []).halted
    refute Protection.call(conn, []).halted
    before = Repo.query!("SELECT key, attempts, expires_at FROM #{@table} ORDER BY key").rows
    assert Protection.call(conn, []).status == 429
    assert Protection.call(conn, []).status == 429

    assert Repo.query!("SELECT key, attempts, expires_at FROM #{@table} ORDER BY key").rows ==
             before
  end

  test "another session remains usable without revoking tokens", %{user: user, token: token} do
    second = insert(:oauth_token, user: user)
    assert :ok = Limiter.consume(user.id, token.id)
    assert :ok = Limiter.consume(user.id, token.id)
    assert {:limited, _} = Limiter.consume(user.id, token.id)
    assert :ok = Limiter.consume(user.id, second.id)
    assert Repo.get(Token, token.id)
    assert Repo.get(Token, second.id)
  end

  test "account ceiling prevents rotating sessions to bypass the limit", %{user: user} do
    for session <- 1..4, do: assert(:ok == Limiter.consume(user.id, session))
    assert {:limited, _} = Limiter.consume(user.id, 5)
    assert Repo.query!("SELECT count(*) FROM #{@table}").rows == [[5]]
  end

  test "different accounts have independent allowances", %{user: user} do
    for session <- 1..4, do: assert(:ok == Limiter.consume(user.id, session))
    assert :ok = Limiter.consume("another-account", 1)
  end

  test "database expiry resets the same bounded rows", %{user: user, token: token} do
    assert :ok = Limiter.consume(user.id, token.id)
    assert :ok = Limiter.consume(user.id, token.id)
    Repo.query!("UPDATE #{@table} SET expires_at = statement_timestamp() - interval '1 second'")
    assert :ok = Limiter.consume(user.id, token.id)
    assert Repo.query!("SELECT attempts FROM #{@table}").rows == [[1], [1]]
  end

  test "responses are private, halted and carry a bounded retry", %{conn: conn} do
    Protection.call(conn, [])
    Protection.call(conn, [])
    response = Protection.call(conn, [])
    assert response.halted
    assert json_response(response, 429)["error"]
    assert get_resp_header(response, "cache-control") == ["private, no-store"]
    assert [retry] = get_resp_header(response, "retry-after")
    assert String.to_integer(retry) in 1..60
  end

  test "request parameters cannot choose the security identity", %{conn: conn} do
    conn = %{conn | params: %{"user_id" => "somebody-else", "token_id" => "rotated"}}
    Protection.call(conn, [])
    Protection.call(conn, [])
    assert Protection.call(%{conn | params: %{}}, []).status == 429
  end

  test "mismatched and absent credentials cannot allocate counters", %{conn: conn} do
    other = insert(:user)
    assert Protection.call(assign(conn, :user, other), []).status == 401
    assert Protection.call(build_conn(:post, "/"), []).status == 401
    assert Repo.query!("SELECT count(*) FROM #{@table}").rows == [[0]]
  end

  test "invalid configuration fails closed", %{conn: conn} do
    Pleroma.Config.put([:reauthentication_limit, :session_limit], 0)
    assert Protection.call(conn, []).status == 503
  end

  test "database unavailability cannot bypass password protection", %{conn: conn} do
    with_mock Repo, [:passthrough],
      transaction: fn _operation, _options -> raise DBConnection.ConnectionError end do
      assert Protection.call(conn, []).status == 503
    end
  end

  test "read-only settings do not consume a proof allowance", %{conn: conn} do
    refute Protection.call(%{conn | method: "GET"}, []).halted
    assert Repo.query!("SELECT count(*) FROM #{@table}").rows == [[0]]
  end

  test "account and MFA controllers share the same allowance", %{conn: conn, user: user} do
    Pleroma.Config.put([:reauthentication_limit, :session_limit], 1)

    conn = put_req_header(conn, "content-type", "application/json")

    first =
      post(
        conn,
        "/api/pleroma/change_email",
        Jason.encode!(%{password: "wrong", email: "new@example.org"})
      )

    assert json_response(first, 200)["error"] == "Invalid password."
    assert Repo.get(Pleroma.User, user.id).email == user.email

    second = delete(conn, "/api/pleroma/accounts/mfa/totp", Jason.encode!(%{password: "wrong"}))
    assert json_response(second, 429)["error"]
  end

  test "janitor retains live budgets and deletes only one bounded expired batch", %{user: user} do
    assert :ok = Limiter.consume(user.id, 1)

    Repo.query!("""
    INSERT INTO #{@table} (key, attempts, expires_at)
    SELECT decode(md5(g::text) || md5(g::text), 'hex'), 1,
      statement_timestamp() - interval '1 second'
    FROM generate_series(1, 5010) AS g
    """)

    assert Limiter.cleanup() == 5_000
    assert Limiter.cleanup() == 10
    assert Limiter.cleanup() == 0
    assert Repo.query!("SELECT count(*) FROM #{@table}").rows == [[2]]
  end

  test "independent SQL connections cannot over-admit concurrent requests" do
    user_id = Ecto.UUID.generate()
    session_id = 999
    parent = self()

    # These tasks deliberately leave the shared sandbox transaction. Distinct
    # backend PIDs prove real competing transactions, not serialized fake calls.
    tasks =
      for _ <- 1..4 do
        Task.async(fn ->
          Sandbox.unboxed_run(Repo, fn ->
            %{rows: [[pid]]} = Repo.query!("SELECT pg_backend_pid()")
            send(parent, {:ready, self(), pid})

            receive do
              :go -> Enum.map(1..3, fn _ -> Limiter.consume(user_id, session_id) end)
            after
              10_000 -> raise "concurrency barrier expired"
            end
          end)
        end)
      end

    ready = for _ <- tasks, do: receive(do: ({:ready, process, pid} -> {process, pid}))
    assert ready |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> length() == 4
    Enum.each(ready, fn {process, _pid} -> send(process, :go) end)
    results = Enum.flat_map(tasks, &Task.await(&1, 15_000))

    keys =
      for {kind, identity} <- [account: user_id, session: {user_id, session_id}] do
        :crypto.hash(:sha256, :erlang.term_to_binary({Limiter, kind, identity}))
      end

    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        Repo.query!("DELETE FROM #{@table} WHERE key = ANY($1::bytea[])", [keys])
      end)
    end)

    assert Enum.count(results, &(&1 == :ok)) == 2
    assert Enum.count(results, &match?({:limited, _}, &1)) == 10
  end
end

# end of reauthentication_limiter_test.exs
