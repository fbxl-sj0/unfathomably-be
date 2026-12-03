# Project: Unfathomably request identity integrity
# File: parameter_rate_limit_identity_test.exs
# Purpose: Qualify normalized parameter-only buckets without assuming an IP.
# Responsibilities: Check shared identity, privacy and proxy-independent limits.
# Does not prove distributed HA counters or change account email lookup policy.

defmodule Pleroma.Web.Plugs.ParameterRateLimitIdentityTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.User
  alias Pleroma.Web.Plugs.RateLimiter
  alias Plug.Conn

  @opts [name: :native140_identity, identity: :params, params: [:email]]

  setup do
    clear_config([:rate_limit, :native140_identity], {60_000, 1})
    :ok
  end

  defp email, do: "native140#{System.unique_integer([:positive])}@example.org"

  defp request(value, ip \\ {192, 0, 2, 1}) do
    conn = Plug.Test.conn(:post, "/")
    %{conn | params: %{email: value}, remote_ip: ip}
  end

  test "case and whitespace variants share one bucket across different IPs" do
    address = email()
    refute RateLimiter.call(request(address), @opts).halted

    refused =
      RateLimiter.call(request("  #{String.upcase(address)}  ", {192, 0, 2, 2}), @opts)

    assert refused.status == 429
    assert refused.halted
    assert Conn.get_resp_header(refused, "retry-after") != []
  end

  test "different parameter identities retain separate budgets on the same IP" do
    refute RateLimiter.call(request(email()), @opts).halted
    refute RateLimiter.call(request(email()), @opts).halted
  end

  test "parameter-only protection works without IP or forwarded metadata" do
    address = email()
    conn = request(address, nil) |> Conn.assign(:remote_ip_found, false)
    refute RateLimiter.call(conn, @opts).halted
    assert RateLimiter.call(conn, @opts).status == 429
  end

  test "IP-only protection retains the missing-proxy bypass instead of guessing an address" do
    conn = request(email(), nil) |> Conn.assign(:remote_ip_found, false)
    refute RateLimiter.call(conn, name: :native140_identity).halted
  end

  test "malformed structured identities share a bounded bucket rather than raising" do
    refute RateLimiter.call(request(%{"unexpected" => true}, nil), @opts).halted
    assert RateLimiter.call(request([], nil), @opts).status == 429
  end

  test "authenticated parameter buckets do not split by account identity" do
    address = email()
    first = request(address, nil) |> Conn.assign(:user, %User{id: "native140_first"})
    second = request(address, nil) |> Conn.assign(:user, %User{id: "native140_second"})

    refute RateLimiter.call(first, @opts).halted
    assert RateLimiter.call(second, @opts).status == 429
  end

  test "parameter identity keys do not retain the submitted email address" do
    address = email()
    refute RateLimiter.call(request(address), @opts).halted
    assert {:ok, keys} = Cachex.keys(:"anon:native140_identity")

    assert Enum.all?(
             keys,
             &(String.starts_with?(&1, "params:") and not String.contains?(&1, "@"))
           )
  end
end

# end of parameter_rate_limit_identity_test.exs
