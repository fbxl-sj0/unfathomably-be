# Unfathomably BE
# File: webhook/notify_failure_boundary_test.exs
# Keep real detached webhook failures observable without leaking wire secrets.
# Owns mocked delivery and log regressions, not live recipients or retry claims.

defmodule Pleroma.Webhook.NotifyFailureBoundaryTest do
  use Pleroma.DataCase, async: false
  use Oban.Testing, repo: Pleroma.Repo

  alias Pleroma.Webhook
  alias Pleroma.Webhook.Diagnostics
  alias Pleroma.Webhook.Notify
  alias Pleroma.Webhook.NotifyWorker

  import ExUnit.CaptureLog
  import Mock
  import Pleroma.Factory

  @secret_marker "DO-NOT-LOG-WEBHOOK-CREDENTIAL"

  for {name, result, expected} <- [
        {"rejected HTTP response",
         {:ok,
          %Tesla.Env{status: 403, body: @secret_marker, headers: [{"secret", @secret_marker}]}},
         "reason=http_status status=403"},
        {"retryable HTTP response", {:ok, %Tesla.Env{status: 503, body: @secret_marker}},
         "reason=http_status status=503"},
        {"opaque transport error", {:error, %{authorization: @secret_marker}},
         "reason=request_failed"},
        {"timeout", {:error, :timeout}, "reason=timeout"},
        {"TLS alert", {:error, {:tls_alert, @secret_marker}}, "reason=tls_failure"},
        {"invalid response status", {:ok, %{status: @secret_marker}}, "reason=request_failed"}
      ] do
    @result result
    @expected expected
    test "reports #{name} without credentials" do
      user = insert(:user)
      webhook = webhook()

      log =
        capture_log(fn ->
          with_mock Pleroma.HTTP, [], post: fn _url, _body, _headers -> @result end do
            notify_and_perform(user)
          end
        end)

      assert log =~ "id=#{webhook.id} event=account.created"
      assert log =~ @expected
      refute log =~ @secret_marker
      refute log =~ webhook.url
      assert {:ok, secret} = Webhook.signing_secret(webhook)
      refute log =~ secret
    end
  end

  for {name, kind} <- [{"exception", :exception}, {"throw", :throw}, {"exit", :exit}] do
    @kind kind
    test "contains transport #{name} inside queued delivery" do
      user = insert(:user)
      webhook()

      log =
        capture_log(fn ->
          with_mock Pleroma.HTTP, [],
            post: fn _url, _body, _headers ->
              case @kind do
                :exception -> raise ArgumentError, @secret_marker
                :throw -> throw(@secret_marker)
                :exit -> exit(@secret_marker)
              end
            end do
            notify_and_perform(user)
          end
        end)

      assert log =~ "Webhook delivery failed"
      refute log =~ @secret_marker
      refute log =~ "Process #PID"
    end
  end

  test "does not report successful signed requests as failures" do
    user = insert(:user)
    webhook = webhook()
    parent = self()
    assert {:ok, secret} = Webhook.signing_secret(webhook)

    log =
      capture_log(fn ->
        with_mock Pleroma.HTTP, [],
          post: fn url, body, headers ->
            send(parent, {:request, url, body, headers})
            {:ok, %Tesla.Env{status: 204, body: ""}}
          end do
          notify_and_perform(user)
        end
      end)

    refute log =~ "Webhook delivery failed"
    assert_receive {:request, url, body, headers}
    assert url == webhook.url
    assert Jason.decode!(body)["type"] == "account.created"

    assert {"X-Hub-Signature", "sha256=" <> signature} =
             List.keyfind(headers, "X-Hub-Signature", 0)

    assert signature == Base.encode16(:crypto.mac(:hmac, :sha256, secret, body), case: :lower)
  end

  test "does not let caller-supplied diagnostic identity become log data" do
    log =
      capture_log(fn ->
        assert :ok = Diagnostics.record(@secret_marker, @secret_marker, {:error, @secret_marker})
      end)

    assert log =~ "id=unknown event=unknown reason=request_failed"
    refute log =~ @secret_marker
  end

  defp webhook do
    Webhook.create(%{
      url: "https://example.com/hook?credential=" <> @secret_marker,
      events: [:"account.created"]
    })
  end

  defp notify_and_perform(user) do
    [{:ok, job}] = Notify.trigger_webhooks(user, :"account.created")
    assert :ok = perform_job(NotifyWorker, job.args)
  end
end

# end of webhook/notify_failure_boundary_test.exs
