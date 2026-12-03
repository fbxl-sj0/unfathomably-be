# Project: Unfathomably request protection
# File: remote_follow_rate_limiter_test.exs
# Purpose: Verify shared per-IP admission limits for remote-follow discovery.
# Responsibilities: Check limits, IP isolation, trust checks, and digest storage.
# Does not contain: Live federation requests or external peer dependencies.
defmodule Pleroma.Web.Plugs.RemoteFollowRateLimiterTest do
  use Pleroma.DataCase, async: false

  import Plug.Conn

  alias Pleroma.Repo
  alias Pleroma.Web.Plugs.RemoteFollowRateLimiter

  setup do
    Repo.query!("DELETE FROM shared_rate_limit_counters")
    previous_limit = Pleroma.Config.get([:rate_limit, :remote_follow])

    on_exit(fn ->
      Pleroma.Config.put([:rate_limit, :remote_follow], previous_limit || {60_000, 10})
    end)

    Pleroma.Config.put([:rate_limit, :remote_follow], {60_000, 1})
    :ok
  end

  test "limits remote follow lookup requests by caller IP" do
    first = request({192, 0, 2, 10}, 1) |> RemoteFollowRateLimiter.call([])
    second = request({192, 0, 2, 10}, 2) |> RemoteFollowRateLimiter.call([])

    assert first.state == :unset
    assert second.status == 429
    assert get_resp_header(second, "retry-after") != []
  end

  test "keeps callers on separate IPs in separate buckets" do
    first = request({192, 0, 2, 10}, 1) |> RemoteFollowRateLimiter.call([])
    second = request({192, 0, 2, 11}, 2) |> RemoteFollowRateLimiter.call([])

    assert first.state == :unset
    assert second.state == :unset
  end

  test "fails closed when the remote IP was not trusted" do
    conn = request({192, 0, 2, 10}, 1) |> assign(:remote_ip_found, false)
    limited = RemoteFollowRateLimiter.call(conn, [])

    assert limited.status == 503
    assert limited.halted
  end

  test "stores only a fixed-size digest rather than the caller IP" do
    _conn = request({192, 0, 2, 10}, 1) |> RemoteFollowRateLimiter.call([])

    assert {:ok, %{rows: [[digest]]}} =
             Repo.query("SELECT key_hash FROM shared_rate_limit_counters LIMIT 1")

    assert byte_size(digest) == 32
    refute digest == <<192, 0, 2, 10>>
  end

  defp request(ip, user_id) do
    Plug.Test.conn(:get, "/ostatus_subscribe")
    |> Map.put(:remote_ip, ip)
    |> assign(:remote_ip_found, true)
    |> assign(:user, %{id: user_id})
  end
end

# End of remote_follow_rate_limiter_test.exs
