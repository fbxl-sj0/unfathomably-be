# Unfathomably BE
#
# File: digest_plug.ex
# Purpose: Compute and validate request-body digest metadata for the parser.
# Responsibilities: Preserve parser read limits and reject unsupported algorithms.
# Does not contain signature authorization or a separate request-body consumer.

# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.Plugs.DigestPlug do
  alias Plug.Conn

  @hash_context_private_key :pleroma_digest_plug_hash_context

  def read_body(conn, opts) do
    # Inbox JSON must stay bounded even when the instance accepts larger media uploads.
    # Plug.Parsers passes this option to the body reader before decoding the JSON.
    opts =
      if List.last(conn.path_info) == "inbox" do
        case Keyword.get(opts, :length) do
          limit when is_integer(limit) and limit > 0 ->
            Keyword.put(opts, :length, min(limit, 16_000_000))

          _ ->
            Keyword.put(opts, :length, 16_000_000)
        end
      else
        opts
      end

    digest_algorithm =
      with [digest_header] <- Conn.get_req_header(conn, "digest") do
        digest_header
        |> String.split("=", parts: 2)
        |> List.first()
      else
        _ -> "SHA-256"
      end

    unless String.downcase(digest_algorithm) == "sha-256" do
      # The parser owns the request body. Unsupported wire algorithms are
      # client errors, not server faults, and must not bypass digest checks.
      raise Plug.BadRequestError, message: "unsupported digest algorithm"
    end

    # Plug.Parsers may invoke the reader repeatedly for one request. Keep only
    # the SHA-256 context between chunks; the parser owns and consumes the body.
    case Conn.read_body(conn, opts) do
      {:more, body, conn} ->
        hash_context =
          Map.get(conn.private, @hash_context_private_key) || :crypto.hash_init(:sha256)

        conn =
          Conn.put_private(
            conn,
            @hash_context_private_key,
            :crypto.hash_update(hash_context, body)
          )

        {:more, body, conn}

      {:ok, body, conn} ->
        hash_context =
          Map.get(conn.private, @hash_context_private_key) || :crypto.hash_init(:sha256)

        encoded_digest =
          hash_context
          |> :crypto.hash_update(body)
          |> :crypto.hash_final()
          |> Base.encode64()

        content_digest = "sha-256=:#{encoded_digest}:"

        content_digest_valid =
          case Conn.get_req_header(conn, "content-digest") do
            [^content_digest] -> true
            _ -> false
          end

        conn =
          conn
          |> Conn.put_private(@hash_context_private_key, nil)
          |> Conn.assign(:digest, "#{digest_algorithm}=#{encoded_digest}")
          |> Conn.assign(:content_digest, content_digest)
          |> Conn.assign(:content_digest_valid, content_digest_valid)

        {:ok, body, conn}

      other ->
        other
    end
  end
end

# end of digest_plug.ex
