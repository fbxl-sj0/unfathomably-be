# Unfathomably BE - user_refresh_retry_test.exs
# Tests bounded profile-refresh recovery after transient network failures.
# Covers terminal security failures without network calls or production data.

defmodule Pleroma.Workers.UserRefreshRetryTest do
  use Pleroma.DataCase

  alias Pleroma.Object.Fetcher
  alias Pleroma.User
  alias Pleroma.Workers.UserRefreshWorker

  import ExUnit.CaptureLog
  import Mock

  setup do
    clear_config([:instance, :federating], true)
    :ok
  end

  test "DNS, routing and timeout failures retain the bounded retry path" do
    for reason <- [
          :nxdomain,
          :unresolvable_address,
          :econnrefused,
          :ehostunreach,
          :enetunreach,
          :unreachable_host,
          :connect_timeout,
          :recv_response_timeout,
          :timeout,
          {:error, :nxdomain},
          {:error, {:ehostunreach, "network recovering"}}
        ] do
      assert refresh_result(reason) == {:error, reason}
    end
  end

  test "TLS and SSRF failures remain terminal" do
    for reason <- [
          :invalid_address,
          :private_network_address,
          {:tls_alert, {:unknown_ca, "untrusted certificate"}},
          {:tls_alert, {:certificate_expired, "expired certificate"}},
          {:error, :private_network_address}
        ] do
      assert refresh_result(reason) == {:cancel, reason}
    end
  end

  test "actor refresh logs a certificate rejection and cancels the job" do
    reason = {:tls_alert, {:bad_certificate, ~c"peer presented a different hostname"}}
    job = %Oban.Job{args: %{"op" => "refresh", "ap_id" => actor_id()}}

    log =
      capture_log([level: :warning], fn ->
        with_mock Fetcher, [:passthrough],
          fetch_remote_actor_document: fn _ -> {:error, reason} end do
          assert UserRefreshWorker.perform(job) == {:cancel, reason}
        end
      end)

    assert log =~ "Could not read user at fetch"
    assert log =~ "bad_certificate"
  end

  test "permanent remote responses remain terminal while rate limits retry" do
    for status <- [400, 401, 403, 404, 405, 406, 410, 501] do
      assert refresh_result({:http, status}) == {:cancel, {:http, status}}
    end

    for status <- [429, 500, 502, 503] do
      assert refresh_result({:http, status}) == {:error, {:http, status}}
    end
  end

  test "refresh recovery remains finite and does not shorten the backoff" do
    changeset = UserRefreshWorker.new(%{"op" => "refresh", "ap_id" => actor_id()})
    assert Ecto.Changeset.get_field(changeset, :max_attempts) == 6

    assert Enum.map(1..6, fn attempt ->
             UserRefreshWorker.backoff(%Oban.Job{attempt: attempt})
           end) == [60, 240, 540, 960, 1_500, 1_800]

    assert UserRefreshWorker.timeout(%Oban.Job{}) == :timer.seconds(30)
  end

  test "persisted refresh retries spread without shortening the recovery window" do
    for {attempt, base_delay} <- [{1, 60}, {2, 240}, {3, 540}, {4, 960}, {5, 1_500}] do
      delays =
        for id <- 1..32 do
          job = %Oban.Job{id: id, attempt: attempt}
          delay = UserRefreshWorker.backoff(job)
          assert delay == UserRefreshWorker.backoff(job)
          assert delay in base_delay..(base_delay + 30)
          delay
        end

      assert length(Enum.uniq(delays)) > 1
    end

    assert UserRefreshWorker.backoff(%Oban.Job{id: 1, attempt: 6}) == 1_800
  end

  defp refresh_result(reason) do
    with_mock User, [:passthrough],
      get_cached_by_ap_id: fn _ -> nil end,
      fetch_by_ap_id: fn _ -> {:error, reason} end do
      UserRefreshWorker.perform(%Oban.Job{args: %{"op" => "refresh", "ap_id" => actor_id()}})
    end
  end

  defp actor_id, do: "https://remote.example/users/alice"
end

# end of user_refresh_retry_test.exs
