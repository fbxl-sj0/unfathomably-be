# Unfathomably BE
# File: nostr/relay_auth.ex
# Purpose: Validate connection-bound NIP-42 proofs without granting write roles.
# Responsibilities: Fresh challenges, signed proofs and exact relay authority.
# Does not store events, resolve identities or change group membership.

defmodule Pleroma.Nostr.RelayAuth do
  alias Pleroma.Nostr.Protocol

  # NIP-42 recommends a ten-minute window around the relay's current clock.
  @clock_window_seconds 600

  # A 256-bit unpredictable nonce binds the proof to this connection.
  def challenge do
    random_bytes = :crypto.strong_rand_bytes(32)
    Base.url_encode64(random_bytes, padding: false)
  end

  def authenticate(event, challenge, relay_url, now \\ System.system_time(:second)) do
    with {:ok, verified} <- Protocol.validate_event(event),
         22_242 <- verified["kind"],
         true <- is_binary(challenge) and challenge != "",
         [^challenge] <- Protocol.tag_values(verified, "challenge"),
         [claimed_relay] <- Protocol.tag_values(verified, "relay"),
         true <- same_relay?(claimed_relay, relay_url),
         true <- abs(verified["created_at"] - now) <= @clock_window_seconds do
      {:ok, verified["pubkey"]}
    else
      _invalid -> {:error, :invalid_auth}
    end
  end

  defp same_relay?(claimed, configured) do
    with {:ok, claimed_authority} <- relay_authority(claimed),
         {:ok, configured_authority} <- relay_authority(configured) do
      claimed_authority == configured_authority
    else
      _invalid -> false
    end
  end

  defp relay_authority(value) when is_binary(value) do
    case URI.new(value) do
      {:ok, %URI{scheme: scheme, host: host, userinfo: nil, query: nil, fragment: nil} = uri}
      when scheme in ["ws", "wss"] and is_binary(host) and host != "" ->
        port = uri.port || if(scheme == "wss", do: 443, else: 80)

        if port in 1..65_535 do
          {:ok, {scheme, String.downcase(host), port, String.trim_trailing(uri.path || "", "/")}}
        else
          {:error, :invalid_relay}
        end

      _invalid ->
        {:error, :invalid_relay}
    end
  end

  defp relay_authority(_value), do: {:error, :invalid_relay}
end

# end of nostr/relay_auth.ex
