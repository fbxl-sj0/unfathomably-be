# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably outbound HTTP
# File: max_body_test.exs
# Purpose: Verify buffered response size limits and stream ownership boundaries.
# Responsibilities: Cover body bytes, Content-Length and bodyless responses.
# Does not measure peak adapter memory or drain response streams.

defmodule Pleroma.Tesla.Middleware.MaxBodyTest do
  use ExUnit.Case, async: true

  alias Pleroma.Tesla.Middleware.MaxBody

  defp client(adapter_opts, response) do
    client =
      Tesla.client([{MaxBody, nil}], fn env ->
        {:ok,
         %{
           env
           | status: Map.get(response, :status, 200),
             headers: response.headers,
             body: response.body
         }}
      end)

    {client, [opts: [adapter: adapter_opts]]}
  end

  defp get(adapter_opts, response) do
    {client, opts} = client(adapter_opts, response)
    Tesla.get(client, "http://example.test/", opts)
  end

  test "passes a body within the limit through unchanged" do
    assert {:ok, %Tesla.Env{status: 200, body: "hello"}} =
             get([max_body: 5], %{headers: [], body: "hello"})
  end

  test "rejects a body larger than the limit" do
    assert {:error, :body_too_large} =
             get([max_body: 4], %{headers: [], body: "hello"})
  end

  test "rejects an oversized Content-Length before returning the body" do
    assert {:error, :body_too_large} =
             get([max_body: 4], %{headers: [{"content-length", "1000"}], body: ""})
  end

  test "accepts a body and Content-Length exactly at the limit" do
    assert {:ok, %Tesla.Env{status: 200, body: "hello"}} =
             get([max_body: 5], %{headers: [{"content-length", "5"}], body: "hello"})
  end

  test "ignores malformed Content-Length when the body is within the limit" do
    assert {:ok, %Tesla.Env{status: 200, body: "hi"}} =
             get([max_body: 2], %{headers: [{"content-length", "banana"}], body: "hi"})
  end

  test "does nothing without a max_body option" do
    body = String.duplicate("x", 10_000)

    assert {:ok, %Tesla.Env{body: ^body}} =
             get([], %{headers: [{"content-length", "10000"}], body: body})
  end

  test "leaves a streaming response to its caller" do
    body = %{pid: self(), stream: make_ref()}

    assert {:ok, %Tesla.Env{body: ^body}} =
             get([max_body: 1], %{headers: [{"content-length", "20000000"}], body: body})
  end

  test "ignores Content-Length for HEAD and bodyless statuses" do
    {client, opts} = client([max_body: 4], %{headers: [{"content-length", "9000000"}], body: ""})

    assert {:ok, %Tesla.Env{status: 200}} = Tesla.head(client, "http://example.test/", opts)

    assert {:ok, %Tesla.Env{status: 304}} =
             get([max_body: 4], %{
               status: 304,
               headers: [{"content-length", "9000000"}],
               body: ""
             })
  end
end

# end of max_body_test.exs
