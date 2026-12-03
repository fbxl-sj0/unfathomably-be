# Project: Unfathomably block synchronization
# File: requester.ex
# Purpose: Identify synchronization requesters from verified signing-key ownership.
# Responsibilities: Real signature verification, Host and key-origin binding.
# This file does not infer identity from cookies or decide disclosure policy.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.Requester do
  alias Pleroma.HTTP.MessageSignatures
  alias Pleroma.Signature
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.Plugs.EnsureHostMatchesPlug

  import Plug.Conn

  def verify(%Plug.Conn{method: "GET"} = conn) do
    with [signature] <- get_req_header(conn, "signature"),
         true <- byte_size(signature) <= 16_384,
         true <- String.valid?(signature),
         conn = normalize_legacy_separator(conn, signature),
         {:ok, actor_id, verified} <- Signature.validate_signature_identity_with_request(conn) do
      verified
      |> assign(:valid_signature, true)
      |> assign(:actor_id, actor_id)
      |> assign(:signature_error, nil)
      |> from_verified()
    else
      _ -> {:error, :unauthenticated}
    end
  end

  def verify(_conn), do: {:error, :unauthenticated}

  # This boundary is for the selected connection returned by the signature
  # plug, never a raw request or a claimed activity actor. GET disclosure still
  # performs its own verification above rather than trusting cookie assigns.
  def from_verified(
        %Plug.Conn{
          halted: false,
          method: method,
          assigns: %{valid_signature: true, actor_id: actor_id}
        } = verified
      )
      when method in ["GET", "POST"] and is_binary(actor_id) do
    with true <- is_nil(verified.assigns[:signature_error]),
         [signature] <- get_req_header(verified, "signature"),
         true <- byte_size(signature) <= 16_384 and String.valid?(signature),
         key_id when is_binary(key_id) <- key_id(verified),
         origin when not is_nil(origin) <- Protocol.origin(actor_id),
         ^origin <- Protocol.origin(key_id),
         %User{ap_id: ^actor_id, local: false, is_active: true} <-
           User.get_cached_by_ap_id(actor_id),
         %{halted: false, assigns: %{valid_host_header: true}} <-
           verified |> assign(:valid_signature, true) |> EnsureHostMatchesPlug.call([]) do
      {scheme, host, port} = origin
      peer = URI.to_string(%URI{scheme: scheme, host: host, port: port})
      {:ok, %{actor_id: actor_id, key_id: key_id, origin: peer}}
    else
      _ -> {:error, :unauthenticated}
    end
  end

  def from_verified(_conn), do: {:error, :unauthenticated}

  # Keep the same legacy separator compatibility as the shared inbox plug.
  # Verification still covers the original request fields; only parameter
  # separator whitespace in the Signature envelope is normalized.
  defp normalize_legacy_separator(conn, signature) do
    normalized = String.replace(signature, ~r/,[ \t]+(?=[A-Za-z][A-Za-z0-9_-]*=)/, ",")
    put_req_header(conn, "signature", normalized)
  end

  defp key_id(conn) do
    if MessageSignatures.present?(conn) do
      case MessageSignatures.key_id(conn) do
        {:ok, id} -> id
        _ -> nil
      end
    else
      case HTTPSignatures.signature_for_conn(conn) do
        %{"keyId" => id} -> id
        _ -> nil
      end
    end
  end
end

# end of requester.ex
