# Unfathomably Backend Test
#
# File: activity_pub_response_cache_plug_test.exs
#
# Purpose:
#   Verify that authorized-fetch responses cannot be stored by shared caches.
#
# Responsibilities:
#   - cover enabled authorized-fetch modes
#   - preserve an existing public cache policy when authorized fetch is disabled
#
# This file intentionally does not test ActivityPub signature validation.

defmodule Pleroma.Web.Plugs.ActivityPubResponseCachePlugTest do
  use Pleroma.DataCase, async: false

  import Plug.Test, only: [conn: 2]
  import Plug.Conn, only: [get_resp_header: 2, put_resp_header: 3, send_resp: 3]

  alias Pleroma.Web.Plugs.ActivityPubResponseCachePlug

  setup do
    clear_config([:activitypub, :authorized_fetch_mode], :disabled)
    :ok
  end

  test "marks responses private and non-cacheable in every enabled mode" do
    for mode <- [true, :strict, "strict", :essential, "essential"] do
      clear_config([:activitypub, :authorized_fetch_mode], mode)

      response =
        :get
        |> conn("/users/alice")
        |> ActivityPubResponseCachePlug.call([])
        |> send_resp(200, "{}")

      assert get_resp_header(response, "cache-control") == ["private, no-store"]
    end
  end

  test "preserves the public cache policy when authorized fetch is disabled" do
    clear_config([:activitypub, :authorized_fetch_mode], :disabled)

    response =
      :get
      |> conn("/users/alice")
      |> put_resp_header("cache-control", "public, max-age=180")
      |> ActivityPubResponseCachePlug.call([])
      |> send_resp(200, "{}")

    assert get_resp_header(response, "cache-control") == ["public, max-age=180"]
  end
end

# end of test/pleroma/web/plugs/activity_pub_response_cache_plug_test.exs
