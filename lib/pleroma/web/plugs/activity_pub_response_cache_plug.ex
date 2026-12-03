# Unfathomably Backend
#
# File: activity_pub_response_cache_plug.ex
#
# Purpose:
#   Prevent shared caches from storing ActivityPub responses when authorized
#   fetch makes the response depend on a signed requester.
#
# Responsibilities:
#   - apply private, no-store caching while authorized fetch is enabled
#   - preserve ordinary public cache policy when authorized fetch is disabled
#
# This file intentionally does not authenticate requests or change federation
# visibility decisions.

defmodule Pleroma.Web.Plugs.ActivityPubResponseCachePlug do
  import Plug.Conn, only: [put_resp_header: 3, register_before_send: 2]

  alias Pleroma.Config

  @authorized_fetch_modes [true, :strict, "strict", :essential, "essential"]

  def init(opts), do: opts

  def call(conn, _opts) do
    if authorized_fetch_enabled?() do
      register_before_send(conn, fn response_conn ->
        # A signed GET can vary by requester without a local user being
        # assigned. A shared cache cannot safely reuse that response.
        put_resp_header(response_conn, "cache-control", "private, no-store")
      end)
    else
      conn
    end
  end

  defp authorized_fetch_enabled? do
    Config.get([:activitypub, :authorized_fetch_mode], :disabled) in @authorized_fetch_modes
  end
end

# end of lib/pleroma/web/plugs/activity_pub_response_cache_plug.ex
