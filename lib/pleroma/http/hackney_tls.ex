# Project: Unfathomably BE
# File: hackney_tls.ex
# Purpose: Prevent Hackney's bundled trust store from promoting peer-chain certificates.
# Responsibilities: Provide a fail-closed partial-chain callback for Hackney TLS options.
# This file intentionally does not configure non-Hackney HTTP adapters.

# Pleroma: A lightweight social networking server
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.HackneyTLS do
  @moduledoc false

  @spec reject_partial_chain(term()) :: :unknown_ca
  def reject_partial_chain(_certificates), do: :unknown_ca
end

# end of hackney_tls.ex
