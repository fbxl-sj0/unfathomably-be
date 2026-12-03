# Project: Unfathomably BE
# File: hackney_tls_test.exs
# Purpose: Keep Hackney partial-chain trust disabled by default.
# Responsibilities: Verify the TLS callback rejects peer-supplied trust anchors.
# This file intentionally does not test other HTTP adapter TLS policies.

defmodule Pleroma.HTTP.HackneyTLSTest do
  use ExUnit.Case, async: true

  test "rejects certificates offered as partial-chain trust anchors" do
    assert Pleroma.HTTP.HackneyTLS.reject_partial_chain([:certificate]) == :unknown_ca
  end
end

# end of hackney_tls_test.exs
