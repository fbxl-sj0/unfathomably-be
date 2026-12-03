# Unfathomably BE: byte_digest_parser_test.exs
# Purpose: Keep parser-produced integrity metadata bound to original wire bytes.
# Responsibilities: JSON normalization, raw-byte digests and one body consumer.
# Does not authorize signatures or add a Ghost webhook receiver.

defmodule Pleroma.Web.Plugs.ByteDigestParserTest do
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  test "JSON parsing preserves digests of exact original bytes" do
    body = " \n{ \"z\": 2, \"a\": 1 }\n"
    digest = :crypto.hash(:sha256, body) |> Base.encode64()
    request = parse(body, "sha-256=:#{digest}:")
    assert request.body_params == %{"z" => 2, "a" => 1}
    assert request.assigns.digest == "SHA-256=#{digest}"
    assert request.assigns.content_digest == "sha-256=:#{digest}:"
    assert request.assigns.content_digest_valid
  end

  test "reserialized JSON cannot substitute for the signed byte body" do
    body = " \n{ \"z\": 2, \"a\": 1 }\n"
    normalized = body |> Jason.decode!() |> Jason.encode!()
    refute normalized == body
    wrong_digest = :crypto.hash(:sha256, normalized) |> Base.encode64()
    request = parse(body, "sha-256=:#{wrong_digest}:")
    refute request.assigns.content_digest_valid
    actual_digest = :crypto.hash(:sha256, body) |> Base.encode64()
    assert request.assigns.content_digest == "sha-256=:#{actual_digest}:"
  end

  test "parser consumes the body once without losing integrity metadata" do
    body = ~s({"content":"owned body"})
    digest = :crypto.hash(:sha256, body) |> Base.encode64()
    request = parse(body, "sha-256=:#{digest}:")
    assert {:ok, "", after_read} = read_body(request)
    assert after_read.assigns.digest == "SHA-256=#{digest}"
    assert after_read.assigns.content_digest_valid
  end

  defp parse(body, digest) do
    parser =
      Plug.Parsers.init(
        parsers: [:json],
        json_decoder: Jason,
        length: 8192,
        body_reader: {Pleroma.Web.Plugs.DigestPlug, :read_body, []}
      )

    :post
    |> conn("/inbox", body)
    |> put_req_header("content-type", "application/json")
    |> put_req_header("content-digest", digest)
    |> Plug.Parsers.call(parser)
  end
end

# end of byte_digest_parser_test.exs
