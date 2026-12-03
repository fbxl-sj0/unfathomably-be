# Project: Unfathomably request protection
# File: rate_limiter_request_accounting_test.exs
# Purpose: Exercise request-local accounting and native endpoint admission.
# Responsibilities: Caller isolation, fixed expiry and cache-safe backoff.
# Does not contact peers, publish content or create production credentials.

defmodule Pleroma.Web.Plugs.RateLimiterRequestAccountingTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.User
  alias Pleroma.Web.Plugs.RateLimiter
  alias Pleroma.Web.Plugs.RemoteIp
  alias Plug.Conn

  import Pleroma.Tests.Helpers, only: [clear_config: 1, clear_config: 2]

  setup do: clear_config(:rate_limit)
  setup do: clear_config([RemoteIp, :enabled], false)

  # TEST-NET-2 addresses keep identities deterministic without real clients.
  defp request(ip \\ {198, 51, 100, 166}) do
    %{build_conn(:get, "/") | remote_ip: ip}
  end

  defp limiter(name, limit \\ 3) do
    clear_config([:rate_limit, name], {60_000, limit})
    RateLimiter.init(name: name)
  end

  test "accepted requests expose private caller-bound credits" do
    opts = limiter(:contract_allowed_headers)
    conn = RateLimiter.call(request(), opts)

    refute conn.halted
    assert ["3"] = Conn.get_resp_header(conn, "ratelimit-limit")
    assert ["2"] = Conn.get_resp_header(conn, "ratelimit-remaining")
    assert [reset] = Conn.get_resp_header(conn, "ratelimit-reset")
    assert String.to_integer(reset) in 1..60
    assert ["private, no-store"] = Conn.get_resp_header(conn, "cache-control")
    assert [] = Conn.get_resp_header(conn, "retry-after")
  end

  test "repeated admission of one returned connection charges once" do
    opts = limiter(:contract_repeated_admission)
    admitted = RateLimiter.call(request(), opts)
    repeated = RateLimiter.call(admitted, opts)

    refute repeated.halted
    assert {1, 2} = RateLimiter.inspect_bucket(repeated, :contract_repeated_admission, opts)
    assert ["2"] = Conn.get_resp_header(repeated, "ratelimit-remaining")
  end

  test "aliases of the same actual counter share one request receipt" do
    opts = limiter(:contract_shared_counter)
    clear_config([:rate_limit, :contract_counter_alias], {60_000, 3})

    alias_opts =
      RateLimiter.init(name: :contract_counter_alias, bucket_name: :contract_shared_counter)

    admitted = request() |> RateLimiter.call(opts) |> RateLimiter.call(alias_opts)

    assert {1, 2} = RateLimiter.inspect_bucket(admitted, :contract_shared_counter, alias_opts)
  end

  test "separate endpoint buckets each consume their own request credit" do
    first_opts = limiter(:contract_first_endpoint)
    second_opts = limiter(:contract_second_endpoint)
    conn = request() |> RateLimiter.call(first_opts) |> RateLimiter.call(second_opts)

    assert {1, 2} = RateLimiter.inspect_bucket(conn, :contract_first_endpoint, first_opts)
    assert {1, 2} = RateLimiter.inspect_bucket(conn, :contract_second_endpoint, second_opts)
  end

  test "normalized target identity is reused but a new target is charged" do
    opts = limiter(:contract_normalized_target) |> Keyword.put(:params, ["id"])
    conn = %{request() | params: %{"id" => "  TARGET  "}}
    admitted = RateLimiter.call(conn, opts)
    repeated = RateLimiter.call(%{admitted | params: %{"id" => "target"}}, opts)
    changed = RateLimiter.call(%{repeated | params: %{"id" => "other"}}, opts)

    assert {1, 2} = RateLimiter.inspect_bucket(repeated, :contract_normalized_target, opts)
    assert {1, 2} = RateLimiter.inspect_bucket(changed, :contract_normalized_target, opts)
  end

  test "changing account identity cannot reuse another account's receipt" do
    opts = limiter(:contract_account_binding)

    first =
      request()
      |> Conn.assign(:user, %User{id: "request-account-first"})
      |> RateLimiter.call(opts)

    second =
      first
      |> Conn.assign(:user, %User{id: "request-account-second"})
      |> RateLimiter.call(opts)

    assert {1, 2} = RateLimiter.inspect_bucket(first, :contract_account_binding, opts)
    assert {1, 2} = RateLimiter.inspect_bucket(second, :contract_account_binding, opts)
  end

  test "changing client address cannot reuse another caller's receipt" do
    opts = limiter(:contract_address_binding)
    first = RateLimiter.call(request(), opts)
    second = RateLimiter.call(%{first | remote_ip: {198, 51, 100, 167}}, opts)

    assert {1, 2} = RateLimiter.inspect_bucket(first, :contract_address_binding, opts)
    assert {1, 2} = RateLimiter.inspect_bucket(second, :contract_address_binding, opts)
  end

  test "missing account ids use independent anonymous address buckets" do
    name = :contract_invalid_account_ids
    clear_config([:rate_limit, name], [{60_000, 1}, {60_000, 10}])
    opts = RateLimiter.init(name: name)
    first = Conn.assign(request(), :user, %User{id: nil})
    second = Conn.assign(request({198, 51, 100, 168}), :user, %User{id: ""})

    refute RateLimiter.call(first, opts).halted
    refute RateLimiter.call(second, opts).halted
    assert {1, 0} = RateLimiter.inspect_bucket(first, name, opts)
    assert {1, 0} = RateLimiter.inspect_bucket(second, name, opts)
    assert RateLimiter.call(first, opts).halted
    assert RateLimiter.call(second, opts).halted
  end

  test "accepted counter updates do not renew the fixed expiry window" do
    name = :contract_fixed_allowed_expiry
    opts = limiter(name)
    original = request()
    RateLimiter.call(original, opts)

    assert {:ok, true} =
             Cachex.expire(:"anon:contract_fixed_allowed_expiry", "ip::198.51.100.166", 2_500)

    admitted = RateLimiter.call(original, opts)
    assert {:ok, ttl} = Cachex.ttl(:"anon:contract_fixed_allowed_expiry", "ip::198.51.100.166")
    assert ttl > 0 and ttl <= 2_500
    assert {2, 1} = RateLimiter.inspect_bucket(admitted, name, opts)
    assert [reset] = Conn.get_resp_header(admitted, "ratelimit-reset")
    assert String.to_integer(reset) in 1..3
  end

  test "refused requests do not renew expiry and expose actual backoff" do
    opts = limiter(:contract_fixed_refused_expiry, 1)
    original = request()
    RateLimiter.call(original, opts)

    assert {:ok, true} =
             Cachex.expire(:"anon:contract_fixed_refused_expiry", "ip::198.51.100.166", 1_800)

    refused = RateLimiter.call(original, opts)
    assert refused.halted
    assert %{"error" => "Throttled"} = json_response(refused, :too_many_requests)
    assert {:ok, ttl} = Cachex.ttl(:"anon:contract_fixed_refused_expiry", "ip::198.51.100.166")
    assert ttl > 0 and ttl <= 1_800
    assert [reset] = Conn.get_resp_header(refused, "ratelimit-reset")
    assert String.to_integer(reset) in 1..2
    assert [^reset] = Conn.get_resp_header(refused, "retry-after")
    assert ["private, no-store"] = Conn.get_resp_header(refused, "cache-control")
  end

  test "the last credit is admitted before a separate request is refused" do
    opts = limiter(:contract_last_credit, 1)
    allowed = RateLimiter.call(request(), opts)
    refused = RateLimiter.call(request(), opts)

    refute allowed.halted
    assert ["0"] = Conn.get_resp_header(allowed, "ratelimit-remaining")
    assert refused.halted
    assert ["0"] = Conn.get_resp_header(refused, "ratelimit-remaining")
  end

  test "client parameters cannot provide a request-private accounting receipt" do
    opts = limiter(:contract_private_receipt, 1)

    original = %{
      request()
      | params: %{"pleroma_rate_limiter" => %{"contract_private_receipt" => 1}}
    }

    refute RateLimiter.call(original, opts).halted
    assert RateLimiter.call(original, opts).halted
  end

  test "changing the configured policy requires fresh admission" do
    opts = limiter(:contract_policy_binding, 3)
    first = RateLimiter.call(request(), opts)
    clear_config([:rate_limit, :contract_policy_binding], {60_000, 1})

    assert RateLimiter.call(first, opts).halted
    assert {1, 0} = RateLimiter.inspect_bucket(first, :contract_policy_binding, opts)
  end

  test "native OAuth requests enforce independent caller budgets before grant dispatch" do
    limiter(:oauth_token, 1)
    first = post(request({198, 51, 100, 169}), "/oauth/token", %{"grant_type" => "unsupported"})
    assert %{"error" => "Bad request"} = json_response(first, :bad_request)
    assert ["0"] = Conn.get_resp_header(first, "ratelimit-remaining")

    # ConnTest recycles the prior response. A new request must not inherit
    # the request-local receipt even when made by the same browser session.
    second = post(first, "/oauth/token", %{"grant_type" => "unsupported"})
    assert %{"error" => "Throttled"} = json_response(second, :too_many_requests)
    assert ["private, no-store"] = Conn.get_resp_header(second, "cache-control")

    other = post(request({198, 51, 100, 170}), "/oauth/token", %{"grant_type" => "unsupported"})
    assert %{"error" => "Bad request"} = json_response(other, :bad_request)
  end

  test "concurrent callers cannot spend more than the configured budget" do
    opts = limiter(:contract_concurrent_budget, 5)

    outcomes =
      1..20
      |> Enum.map(fn _ -> Task.async(fn -> RateLimiter.call(request(), opts) end) end)
      |> Task.await_many(5_000)

    assert Enum.count(outcomes, &(not &1.halted)) == 5
    assert Enum.count(outcomes, & &1.halted) == 15
    assert {5, 0} = RateLimiter.inspect_bucket(request(), :contract_concurrent_budget, opts)
  end
end

# end of rate_limiter_request_accounting_test.exs
