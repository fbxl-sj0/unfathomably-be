# Pleroma.Web.Plugs.DigestPlugBodyLimitTest
#
# Verifies that federation inbox JSON has an independent body limit when media
# uploads are configured to accept larger requests. This file does not test
# digest verification or multipart upload behavior.

defmodule Pleroma.Web.Plugs.DigestPlugBodyLimitTest do
  use ExUnit.Case, async: true

  import Plug.Test

  test "oversized inbox JSON is rejected when the upload limit is higher" do
    parser =
      Plug.Parsers.init(
        parsers: [:json],
        json_decoder: Jason,
        length: 20_000_000,
        body_reader: {Pleroma.Web.Plugs.DigestPlug, :read_body, []}
      )

    conn =
      :post
      |> conn("/users/alice/inbox", String.duplicate("a", 16_000_001))
      |> Plug.Conn.put_req_header("content-type", "application/activity+json")

    assert_raise Plug.Parsers.RequestTooLargeError, fn ->
      Plug.Parsers.call(conn, parser)
    end
  end
end

# end of digest_plug_body_limit_test.exs
