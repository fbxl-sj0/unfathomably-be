# Unfathomably BE
# ----------------
#
# File: atproto_well_known_controller.ex
#
# Purpose:
#   Publish HTTPS handle proofs for locally managed AT Protocol identities.
#
# Responsibilities:
#   - bind the request host to an exact managed AT Protocol link
#   - restrict proofs to the configured local handle domain
#   - return the linked DID using AT Protocol's well-known text format
#
# This file intentionally does NOT resolve remote handles, expose credentials,
# provision accounts, or assert ownership of externally linked identities.

defmodule Pleroma.Web.ATProtoWellKnownController do
  use Pleroma.Web, :controller

  import Ecto.Query

  alias Pleroma.ATProto.Link
  alias Pleroma.ATProto.Validation
  alias Pleroma.Config
  alias Pleroma.Repo

  @maximum_handle_bytes 253

  def show(conn, _params) do
    handle = conn.host |> String.trim() |> String.downcase()

    with true <- managed_handle?(handle),
         did when is_binary(did) <- managed_did(handle),
         true <- Validation.valid_did?(did) do
      conn
      |> put_resp_content_type("text/plain")
      |> put_resp_header("cache-control", "public, max-age=300")
      |> send_resp(:ok, did)
    else
      _reason -> send_resp(conn, :not_found, "")
    end
  end

  defp managed_did(handle) do
    Repo.one(
      from(link in Link,
        where: link.handle == ^handle and link.managed == true,
        select: link.did,
        limit: 1
      )
    )
  end

  defp managed_handle?(handle) when byte_size(handle) <= @maximum_handle_bytes do
    case Config.get([Pleroma.ATProto, :local_handle_domain]) do
      domain when is_binary(domain) ->
        domain = domain |> String.trim() |> String.trim_leading(".") |> String.downcase()
        handle != domain and String.ends_with?(handle, "." <> domain)

      _other ->
        false
    end
  end

  defp managed_handle?(_handle), do: false
end

# end of atproto_well_known_controller.ex
