# Project: Unfathomably pooled proxy lifecycle
# File: proxy_retry_policy_test.exs
# Purpose: Prevent a retiring proxy worker from spawning unused TCP retries.
# Responsibilities: Actual worker option policy and unchanged direct retries.
# Does not open sockets, resolve peers or modify production configuration.
defmodule Pleroma.Gun.ProxyRetryPolicyTest do
  use Pleroma.DataCase, async: false
  import Mock

  alias Pleroma.Gun.Conn
  alias Pleroma.Gun.ConnectionPool

  test "proxy workers disable reconnects that cannot restore their tunnel" do
    assert_open_options([proxy: {{127, 0, 0, 1}, 3128}, retry: 5], 0)
  end

  test "direct workers retain the caller's retry policy" do
    assert_open_options([retry: 5], 5)
  end

  defp assert_open_options(options, expected) do
    owner = self()
    uri = URI.parse("http://pool-#{System.unique_integer([:positive])}.example/fixture")
    options = Keyword.put(options, :public_only, true)

    with_mock Conn,
      open: fn actual_uri, actual_options ->
        send(owner, {:owned_open_options, actual_uri, actual_options})
        {:error, :owned_connection_refusal}
      end do
      assert {:error, :owned_connection_refusal} = ConnectionPool.get_conn(uri, options)
      assert_receive {:owned_open_options, ^uri, actual}, 1_000
      assert actual[:retry] == expected
      assert Keyword.delete(actual, :retry) == Keyword.delete(options, :retry)
    end
  end
end

# end of proxy_retry_policy_test.exs
