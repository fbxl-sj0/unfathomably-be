# Unfathomably media warming regression tests.
# File: media_proxy_warming_worker_test.exs
# Covers deferred work, rollback, deduplication and bounded HTTP options.
# Does not contact live media origins or publish content.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.MediaProxyWarmingWorkerTest do
  use Pleroma.DataCase

  import Mock

  alias Pleroma.HTTP
  alias Pleroma.Web.ActivityPub.MRF.MediaProxyWarmingPolicy
  alias Pleroma.Web.MediaProxy
  alias Pleroma.Workers.MediaProxyWarmingWorker

  @url "https://media.example/attachment.jpg"

  setup do
    clear_config([:media_proxy, :enabled], true)
    :ok
  end

  test "warming is deferred and repeated URLs share one job" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      message = %{
        "type" => "Create",
        "object" => %{"attachment" => [%{"url" => [%{"href" => @url}]}]}
      }

      with_mock HTTP, get: fn _, _, _ -> flunk("HTTP inside federation transaction") end do
        assert {:ok, ^message} = MediaProxyWarmingPolicy.filter(message)
        assert {:ok, first} = MediaProxyWarmingWorker.enqueue(@url)
        assert {:ok, second} = MediaProxyWarmingWorker.enqueue(@url)
        assert first.id == second.id
        assert first.queue == "media_warming"
        assert first.max_attempts == 1
      end
    end)
  end

  test "rejecting the enclosing transaction rolls back warming" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      url = @url <> "?rollback"

      assert {:error, :rejected} =
               Repo.transaction(fn ->
                 assert {:ok, _job} = MediaProxyWarmingWorker.enqueue(url)
                 Repo.rollback(:rejected)
               end)

      refute Repo.exists?(from(job in Oban.Job, where: job.args == ^%{"url" => url}))
    end)
  end

  test "fetches the preview without following redirects and with bounded resources" do
    clear_config([:media_proxy, :proxy_opts, :http],
      proxy: "http://proxy.example:8080",
      follow_redirect: true
    )

    expected = MediaProxy.preview_url(@url)

    with_mock HTTP,
      get: fn url, [], opts ->
        assert url == expected
        assert opts[:proxy] == "http://proxy.example:8080"
        assert opts[:pool] == :media
        assert opts[:max_body] == 8 * 1024 * 1024
        assert opts[:recv_timeout] == 10_000

        assert opts[:redirect_middleware] ==
                 [{Tesla.Middleware.Timeout, timeout: 20_000}]

        assert opts[:follow_redirect] == false
        refute Keyword.has_key?(opts, :force_redirect)
        {:ok, %Tesla.Env{status: 200}}
      end do
      assert :ok = MediaProxyWarmingWorker.perform(%Oban.Job{args: %{"url" => @url}})
      assert MediaProxyWarmingWorker.timeout(%Oban.Job{}) == 25_000
    end
  end

  test "an expected preview redirect does not fetch the original media" do
    proxy_url = MediaProxy.url(@url)

    with_mock HTTP,
      get: fn _, [], opts ->
        assert opts[:follow_redirect] == false
        {:ok, %Tesla.Env{status: 301, headers: [{"location", proxy_url}]}}
      end do
      assert :ok = MediaProxyWarmingWorker.perform(%Oban.Job{args: %{"url" => @url}})
    end
  end

  test "optional warming failures are retained without retrying" do
    for {result, expected} <- [
          {{:error, :timeout}, {:cancel, :timeout}},
          {{:ok, %Tesla.Env{status: 503}}, {:cancel, {:http, 503}}}
        ] do
      with_mock HTTP, get: fn _, _, _ -> result end do
        assert ^expected = MediaProxyWarmingWorker.perform(%Oban.Job{args: %{"url" => @url}})
      end
    end
  end

  test "disabled media proxy does not fetch stale queued jobs" do
    clear_config([:media_proxy, :enabled], false)

    with_mock HTTP, get: fn _, _, _ -> flunk("disabled media proxy was fetched") end do
      assert :ok = MediaProxyWarmingWorker.perform(%Oban.Job{args: %{"url" => @url}})
    end
  end

  test "malformed jobs cancel without HTTP" do
    assert {:cancel, :invalid_url} =
             MediaProxyWarmingWorker.perform(%Oban.Job{args: %{"url" => nil}})
  end

  test "old optional downloads expire without contacting the origin" do
    with_mock HTTP, get: fn _, _, _ -> flunk("obsolete warming contacted an origin") end do
      assert {:cancel, :stale_warming} =
               MediaProxyWarmingWorker.perform(%Oban.Job{
                 args: %{"url" => @url},
                 inserted_at: DateTime.add(DateTime.utc_now(), -86_400, :second)
               })
    end
  end
end

# end of media_proxy_warming_worker_test.exs
