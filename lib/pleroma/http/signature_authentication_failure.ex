# Project: Unfathomably signed federation transport
# File: signature_authentication_failure.ex
# Purpose: Recognize explicit signature failures without weakening access denials.
# Responsibilities: Bounded, shared classification of confirmed authentication diagnostics.
# This file does not retry requests, change signer identity or authorize access.
defmodule Pleroma.HTTP.SignatureAuthenticationFailure do
  def retryable?(%{status: 401, body: body})
      when is_binary(body) and byte_size(body) <= 8_192 do
    # This is GoToSocial's documented failed-signature diagnostic. A generic
    # 401 can instead mean deliberate access refusal; 403 is never negotiation.
    String.contains?(body, "authentication NOT PASSED for public key")
  end

  def retryable?(_response), do: false
end

# end of signature_authentication_failure.ex
