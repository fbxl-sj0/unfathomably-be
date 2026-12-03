# Unfathomably BE
# File: test/pleroma/atproto/oauth_diagnostics_test.exs
# Prove finite stage/status diagnostics cannot reflect credential-bearing errors.
# Does not contact providers, construct credentials or exercise browser redirects.

defmodule Pleroma.ATProto.OAuthDiagnosticsTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Pleroma.ATProto.OAuth.Diagnostics

  for stage <- [
        :resource_metadata,
        :server_metadata,
        :authorization,
        :callback,
        :token_exchange,
        :token_refresh
      ] do
    test "retains the fixed #{stage} stage" do
      assert %{stage: unquote(stage), reason: :invalid_json, status: nil} ==
               Diagnostics.classify(unquote(stage), :invalid_json)
    end
  end

  for reason <- [
        :timeout,
        :nxdomain,
        :econnrefused,
        :missing_dpop_nonce,
        :invalid_token_type,
        :missing_subject,
        :subject_mismatch,
        :insufficient_scope
      ] do
    test "retains #{reason} without inspecting its surrounding request" do
      assert %{stage: :token_exchange, reason: unquote(reason), status: nil} ==
               Diagnostics.classify(:token_exchange, {:error, unquote(reason)})
    end
  end

  test "retains only bounded numeric HTTP statuses" do
    for status <- [400, 401, 403, 429, 500, 504] do
      assert %{stage: :server_metadata, reason: :http_status, status: ^status} =
               Diagnostics.classify(:server_metadata, {:http_status, status})
    end
  end

  test "malformed status values cannot enter diagnostics" do
    for status <- [nil, "500-secret", %{}, -1, 600] do
      assert %{reason: :invalid_response, status: nil} =
               Diagnostics.classify(:server_metadata, {:http_status, status})
    end
  end

  test "unknown stage data is not a dynamic log category" do
    assert %{stage: :unknown} = Diagnostics.classify(%{token: "private"}, :timeout)
  end

  test "opaque transport errors are reduced without nested inspection" do
    input = {:error, %{body: "access-secret", headers: [{"authorization", "refresh-secret"}]}}
    assert %{reason: :request_failed, status: nil} = Diagnostics.classify(:token_refresh, input)
  end

  test "TLS failures retain their class but not certificate or connection details" do
    assert %{reason: :tls_failure, status: nil} =
             Diagnostics.classify(:token_exchange, {:error, {:tls_alert, "private detail"}})
  end

  test "known non-secret error atoms retain compatible return shapes" do
    for reason <- [:timeout, :nxdomain, :missing_dpop_nonce, :invalid_dpop_key] do
      assert {:error, ^reason} = Diagnostics.safe_error({:error, reason})
    end
  end

  test "credential-bearing and unexpected errors are not returned to callers" do
    for error <- [{:error, %{token: "secret"}}, {:error, "secret"}, {:ok, "secret"}, nil] do
      assert {:error, :oauth_failed} == Diagnostics.safe_error(error)
    end
  end

  test "central warning output contains no attacker-controlled text" do
    secrets = ["access-secret", "refresh-secret", "pkce-secret", "https://user:password@host"]
    input = {:error, %{token: hd(secrets), body: secrets, private_key: Enum.at(secrets, 2)}}

    log =
      capture_log(fn ->
        assert :ok == Diagnostics.record(Enum.at(secrets, 3), input)
        assert :ok == Diagnostics.record(:token_exchange, {:http_status, 503})
      end)

    assert log =~ "stage=unknown reason=request_failed"
    assert log =~ "stage=token_exchange reason=http_status status=503"
    Enum.each(secrets, fn value -> refute log =~ value end)
  end
end

# end of test/pleroma/atproto/oauth_diagnostics_test.exs
