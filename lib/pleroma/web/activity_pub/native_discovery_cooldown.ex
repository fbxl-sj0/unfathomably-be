# Project: Unfathomably native discovery compatibility
# File: native_discovery_cooldown.ex
# Purpose: Retain the existing admission API while sharing remote HTTP policy.
# Responsibilities: Delegate provider cooldowns to the common transport state.
# Does not own another cache, perform HTTP or schedule retries.
defmodule Pleroma.Web.ActivityPub.NativeDiscoveryCooldown do
  @moduledoc false

  alias Pleroma.HTTP.RemoteCooldown

  defdelegate request(url, fetch), to: RemoteCooldown

  defdelegate remaining_seconds(url, now \\ System.monotonic_time(:millisecond)),
    to: RemoteCooldown

  defdelegate record(
                url,
                headers,
                now \\ System.monotonic_time(:millisecond),
                utc_now \\ DateTime.utc_now()
              ),
              to: RemoteCooldown
end

# end of native_discovery_cooldown.ex
