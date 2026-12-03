# Unfathomably Web Push retry timing
# File: retry_after.ex
# Purpose: Preserve the Web Push retry timing API using the shared HTTP parser.
# Responsibilities: Delegate bounded header parsing without changing subscription callers.
# Does not fetch endpoints or apply provider-wide backoff.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Push.RetryAfter do
  def seconds(headers, now \\ DateTime.utc_now()) do
    Pleroma.HTTP.RetryAfter.seconds(headers, now)
  end
end

# end of retry_after.ex
