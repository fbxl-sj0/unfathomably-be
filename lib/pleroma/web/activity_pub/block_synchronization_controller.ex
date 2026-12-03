# Project: Unfathomably block synchronization
# File: block_synchronization_controller.ex
# Purpose: Serve private block snapshots to explicitly authorized signing peers.
# Responsibilities: Authentication, bounded access and authenticated conditionals.
# This file does not accept client-selected identities or reconcile local blocks.
defmodule Pleroma.Web.ActivityPub.BlockSynchronizationController do
  use Pleroma.Web, :controller

  alias Pleroma.Web.ActivityPub.BlockSynchronization.Disclosure
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Requester
  alias Pleroma.Web.Plugs.RateLimiter

  require Logger

  def show(conn, _params) do
    conn =
      conn
      |> put_resp_header("cache-control", "private, no-store")
      |> put_resp_header("vary", "Accept, Signature, Signature-Input")
      |> put_resp_header("x-robots-tag", "noindex, nofollow")

    if Policy.enabled?(), do: authenticated_snapshot(conn), else: failure(conn, 404)
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.warning("Block synchronization database unavailable (#{inspect(error.__struct__)})")

      conn
      |> put_resp_header("cache-control", "private, no-store")
      |> failure(503)
  end

  defp authenticated_snapshot(conn) do
    # Cookie identities must not split rate buckets. The second bucket uses
    # only the verified origin, so rotating actor keys cannot multiply it.
    conn = %{conn | assigns: Map.delete(conn.assigns, :user)}
    limited = RateLimiter.call(conn, name: :block_sync_auth)

    if limited.halted do
      limited
    else
      case Requester.verify(limited) do
        {:ok, requester} -> peer_snapshot(limited, requester.origin)
        {:error, :unauthenticated} -> failure(limited, 401)
      end
    end
  end

  defp peer_snapshot(conn, peer) do
    limited =
      RateLimiter.call(%{conn | params: %{"block_sync_peer" => peer}},
        name: :block_sync_peer,
        identity: :params,
        params: ["block_sync_peer"]
      )

    cond do
      limited.halted -> limited
      not Policy.disclosing_to?(peer) -> failure(limited, 403)
      true -> render_snapshot(limited, peer)
    end
  end

  defp render_snapshot(conn, peer) do
    case Disclosure.fetch(peer) do
      {:ok, document} ->
        # Include the authorized destination even for an empty block set.
        digest = :crypto.hash(:sha256, peer <> " " <> document["blockSynchronizationDigest"])
        etag = ~s(W/"#{Base.encode16(digest, case: :lower)}")
        conn = put_resp_header(conn, "etag", etag)

        if unchanged?(conn, etag) do
          send_resp(conn, 304, "")
        else
          conn
          |> put_resp_content_type("application/activity+json")
          |> send_resp(200, Jason.encode!(document))
        end

      {:error, :forbidden} ->
        failure(conn, 403)

      {:error, _reason} ->
        failure(conn, 503)
    end
  end

  defp unchanged?(conn, etag) do
    case get_req_header(conn, "if-none-match") do
      [value] when byte_size(value) <= 4_096 ->
        candidates = String.split(value, ",")

        length(candidates) <= 32 and
          Enum.any?(candidates, fn candidate ->
            candidate = String.trim(candidate)

            candidate == "*" or
              String.trim_leading(candidate, "W/") == String.trim_leading(etag, "W/")
          end)

      _ ->
        false
    end
  end

  defp failure(conn, status) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(%{error: "Block synchronization unavailable"}))
  end
end

# end of block_synchronization_controller.ex
