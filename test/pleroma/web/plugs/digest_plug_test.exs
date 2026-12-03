# Unfathomably BE
#
# File: digest_plug_test.exs
# Purpose: Exercise request digest input and parser continuation contracts.
# Responsibilities: Cover supported hashes, client errors and unchanged size handling.
# This file intentionally does NOT contain production requests or signature-authority fixtures.

# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.DigestPlugTest do
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  test "digest algorithm is taken from digest header" do
    body = "{\"hello\": \"world\"}"
    digest = "X48E9qOokqqrvdts8nOJRJN3OWDUoyWxBf7kbu9DBPE="

    {:ok, ^body, conn} =
      :get
      |> conn("/", body)
      |> put_req_header("content-type", "application/json")
      |> put_req_header("digest", "sha-256=" <> digest)
      |> Pleroma.Web.Plugs.DigestPlug.read_body([])

    assert conn.assigns[:digest] == "sha-256=" <> digest
    assert conn.assigns[:content_digest] == "sha-256=:#{digest}:"
    refute conn.assigns[:content_digest_valid]

    {:ok, ^body, conn} =
      :get
      |> conn("/", body)
      |> put_req_header("content-type", "application/json")
      |> put_req_header("digest", "SHA-256=" <> digest)
      |> Pleroma.Web.Plugs.DigestPlug.read_body([])

    assert conn.assigns[:digest] == "SHA-256=" <> digest
  end

  test "validates an RFC 9530 SHA-256 content digest against the parsed body" do
    body = "{\"hello\": \"world\"}"
    digest = "X48E9qOokqqrvdts8nOJRJN3OWDUoyWxBf7kbu9DBPE="
    content_digest = "sha-256=:#{digest}:"

    {:ok, ^body, conn} =
      :post
      |> conn("/", body)
      |> put_req_header("content-type", "application/json")
      |> put_req_header("content-digest", content_digest)
      |> Pleroma.Web.Plugs.DigestPlug.read_body([])

    assert conn.assigns[:content_digest] == content_digest
    assert conn.assigns[:content_digest_valid]
  end

  test "oversized JSON reaches the parser's request-too-large response" do
    parser =
      Plug.Parsers.init(
        parsers: [:json],
        json_decoder: Jason,
        length: 8,
        body_reader: {Pleroma.Web.Plugs.DigestPlug, :read_body, []}
      )

    assert_raise Plug.Parsers.RequestTooLargeError, fn ->
      :post
      |> conn("/inbox", ~s({"content":"long enough to exceed the limit"}))
      |> put_req_header("content-type", "application/json")
      |> Plug.Parsers.call(parser)
    end
  end

  test "error if digest algorithm is invalid" do
    body = "{\"hello\": \"world\"}"
    digest = "X48E9qOokqqrvdts8nOJRJN3OWDUoyWxBf7kbu9DBPE="

    assert_raise Plug.BadRequestError, "unsupported digest algorithm", fn ->
      :get
      |> conn("/", body)
      |> put_req_header("content-type", "application/json")
      |> put_req_header("digest", "MD5=" <> digest)
      |> Pleroma.Web.Plugs.DigestPlug.read_body([])
    end

    assert_raise Plug.BadRequestError, "unsupported digest algorithm", fn ->
      :get
      |> conn("/", body)
      |> put_req_header("content-type", "application/json")
      |> put_req_header("digest", "md5=" <> digest)
      |> Pleroma.Web.Plugs.DigestPlug.read_body([])
    end
  end

  for algorithm <- ["", "SHA-512", "sha-256-extra"] do
    test "unsupported #{inspect(algorithm)} digest has HTTP client-error status" do
      request =
        :post
        |> conn("/inbox", "body")
        |> put_req_header("digest", unquote(algorithm) <> "=untrusted")

      error =
        assert_raise Plug.BadRequestError, "unsupported digest algorithm", fn ->
          Pleroma.Web.Plugs.DigestPlug.read_body(request, [])
        end

      assert Plug.Exception.status(error) == 400
    end
  end

  test "missing legacy Digest retains SHA-256 body metadata" do
    {:ok, "body", request} =
      :post
      |> conn("/inbox", "body")
      |> Pleroma.Web.Plugs.DigestPlug.read_body([])

    assert String.starts_with?(String.downcase(request.assigns.digest), "sha-256=")
  end

  test "a mismatching content digest remains invalid" do
    {:ok, "body", request} =
      :post
      |> conn("/inbox", "body")
      |> put_req_header("content-digest", "sha-256=:untrusted:")
      |> Pleroma.Web.Plugs.DigestPlug.read_body([])

    refute request.assigns.content_digest_valid
  end

  test "validates a content digest across multiple body-reader calls" do
    body = "multi-chunk request body"
    digest = Base.encode64(:crypto.hash(:sha256, body))
    content_digest = "sha-256=:#{digest}:"

    request =
      :post
      |> conn("/inbox", body)
      |> put_req_header("content-digest", content_digest)

    {read_body, request, chunk_count} = read_digest_body(request, length: 8, read_length: 8)

    assert chunk_count > 1
    assert read_body == body
    assert request.assigns.content_digest == content_digest
    assert request.assigns.content_digest_valid
  end

  test "a partial body read preserves the parser continuation contract" do
    assert {:more, _body, request} =
             :post
             |> conn("/inbox", "a body longer than the configured limit")
             |> Pleroma.Web.Plugs.DigestPlug.read_body(length: 4)

    refute Map.has_key?(request.assigns, :digest)
  end

  defp read_digest_body(conn, opts, chunks \\ []) do
    case Pleroma.Web.Plugs.DigestPlug.read_body(conn, opts) do
      {:more, body, conn} ->
        read_digest_body(conn, opts, [body | chunks])

      {:ok, body, conn} ->
        chunks = Enum.reverse([body | chunks])
        {IO.iodata_to_binary(chunks), conn, length(chunks)}

      other ->
        flunk("unexpected body-reader result: #{inspect(other)}")
    end
  end
end

# end of digest_plug_test.exs
