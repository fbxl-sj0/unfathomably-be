# Project: Unfathomably signed transport qualification
# File: signature_authentication_failure_test.exs
# Purpose: Keep format retries distinct from deliberate access refusals.
# Responsibilities: Confirmed diagnostic, response bounds and terminal denials.
# This file does not make HTTP requests or select signer identities.
defmodule Pleroma.HTTP.SignatureAuthenticationFailureTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTTP.SignatureAuthenticationFailure

  @diagnostic "Unauthorized: authentication NOT PASSED for public key"

  test "recognizes the explicit failed-signature diagnostic" do
    assert SignatureAuthenticationFailure.retryable?(%{status: 401, body: @diagnostic})
  end

  test "generic unauthorized remains terminal" do
    refute SignatureAuthenticationFailure.retryable?(%{status: 401, body: "Unauthorized"})
  end

  test "forbidden remains terminal even with a signature diagnostic" do
    refute SignatureAuthenticationFailure.retryable?(%{status: 403, body: @diagnostic})
  end

  test "other statuses cannot request authentication fallback" do
    refute SignatureAuthenticationFailure.retryable?(%{status: 400, body: @diagnostic})
    refute SignatureAuthenticationFailure.retryable?(%{status: 500, body: @diagnostic})
  end

  test "oversized diagnostics do not expand retry authority" do
    refute SignatureAuthenticationFailure.retryable?(%{
             status: 401,
             body: @diagnostic <> String.duplicate("x", 8_192)
           })
  end

  test "missing and nonbinary response bodies are terminal" do
    for response <- [
          nil,
          %{},
          %{status: 401},
          %{status: 401, body: nil},
          %{status: 401, body: %{}}
        ] do
      refute SignatureAuthenticationFailure.retryable?(response)
    end
  end
end

# end of signature_authentication_failure_test.exs
