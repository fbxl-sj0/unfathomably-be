# Unfathomably Nostr bridge
#
# File: identity_claims.ex
# Purpose: Parse NIP-39 identity claims and construct safe proof links.
# Responsibilities: Bound untrusted claims and preserve provider URL structure.
# This file intentionally does not fetch proofs, verify ownership, link accounts,
# or grant authentication, moderation, or ActivityPub authority.

defmodule Pleroma.Nostr.IdentityClaims do
  @providers ~w(github twitter mastodon telegram bluesky discord)
  @max_claims 16
  @max_identity_bytes 255
  @max_proof_bytes 512
  @control_characters ~r/[\x00-\x1F\x7F]/u
  @github_username ~r/\A[a-zA-Z0-9][a-zA-Z0-9-]{0,38}\z/
  @gist_id ~r/\A[0-9a-fA-F]{1,64}\z/
  @twitter_username ~r/\A[a-zA-Z0-9_]{1,15}\z/
  @numeric_id ~r/\A[1-9][0-9]{0,19}\z/
  @dns_host ~r/
    \A[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?
    (?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+\z
  /x
  @handle_suffix ~r/\.[a-zA-Z][a-zA-Z0-9-]*\z/
  @record_key ~r/\A[a-zA-Z0-9._~:-]+\z/
  @mastodon_username ~r/\A[a-zA-Z0-9_.-]{1,128}\z/
  @telegram_proof ~r/\A[a-zA-Z][a-zA-Z0-9_]{4,31}\/[1-9][0-9]{0,19}\z/
  @discord_proof ~r/\A[1-9][0-9]{0,19}\/[1-9][0-9]{0,19}\/[1-9][0-9]{0,19}\z/

  def providers, do: @providers

  def parse(%{"tags" => tags}) when is_list(tags) do
    tags
    |> Enum.flat_map(&parse_tag/1)
    |> Enum.uniq_by(&{&1["platform"], &1["identity"]})
    |> Enum.take(@max_claims)
  end

  def parse(_event), do: []

  def proof_url(%{"platform" => provider, "identity" => identity, "proof" => proof}) do
    if safe_part?(identity, @max_identity_bytes) and safe_part?(proof, @max_proof_bytes) do
      provider_url(provider, identity, proof)
    end
  end

  def proof_url(_claim), do: nil

  defp parse_tag(["i", identifier, proof | _extensions]) when is_binary(identifier) do
    case String.split(identifier, ":", parts: 2) do
      [provider, identity] when provider in @providers ->
        parse_claim(provider, identity, proof)

      _identifier ->
        []
    end
  end

  defp parse_tag(_tag), do: []

  defp parse_claim(provider, identity, proof) do
    if safe_part?(identity, @max_identity_bytes) and safe_part?(proof, @max_proof_bytes) do
      [
        %{
          "platform" => provider,
          "identity" => normalize_identity(provider, identity),
          "proof" => proof
        }
      ]
    else
      []
    end
  end

  defp normalize_identity(provider, identity) when provider in ~w(github twitter bluesky),
    do: String.downcase(identity)

  defp normalize_identity(_provider, identity), do: identity

  defp provider_url("github", identity, proof) do
    if Regex.match?(@github_username, identity) and Regex.match?(@gist_id, proof) do
      "https://gist.github.com/#{identity}/#{proof}"
    end
  end

  defp provider_url("twitter", identity, proof) do
    if Regex.match?(@twitter_username, identity) and Regex.match?(@numeric_id, proof) do
      "https://twitter.com/#{identity}/status/#{proof}"
    end
  end

  defp provider_url("mastodon", identity, proof) do
    # The instance is part of this provider's claim. Reject alternate authority
    # syntax rather than letting credentials, queries or fragments change it.
    with {:ok,
          %URI{host: host, userinfo: nil, query: nil, fragment: nil, path: "/@" <> username} = uri} <-
           URI.new("https://" <> identity),
         true <- is_binary(host) and Regex.match?(@dns_host, host),
         true <- uri.port in 1..65_535,
         true <- Regex.match?(@mastodon_username, username),
         true <- valid_record_key?(proof) do
      URI.to_string(%{uri | path: uri.path <> "/" <> encode_segment(proof)})
    else
      _invalid -> nil
    end
  end

  defp provider_url("telegram", identity, proof) do
    if Regex.match?(@numeric_id, identity) and Regex.match?(@telegram_proof, proof) do
      "https://t.me/#{proof}"
    end
  end

  defp provider_url("bluesky", identity, proof) do
    if byte_size(identity) <= 253 and Regex.match?(@dns_host, identity) and
         Regex.match?(@handle_suffix, identity) and valid_record_key?(proof) do
      "https://bsky.app/profile/#{identity}/post/#{encode_segment(proof)}"
    end
  end

  defp provider_url("discord", _identity, proof) do
    # Discord proof messages can require membership. A link is not evidence
    # that this instance can read the message or verify its author.
    if Regex.match?(@discord_proof, proof), do: "https://discord.com/channels/#{proof}"
  end

  defp provider_url(_provider, _identity, _proof), do: nil

  defp valid_record_key?(proof) do
    proof not in [".", ".."] and Regex.match?(@record_key, proof)
  end

  defp encode_segment(value), do: URI.encode(value, &URI.char_unreserved?/1)

  defp safe_part?(value, maximum) when is_binary(value) do
    byte_size(value) in 1..maximum and String.valid?(value) and
      not Regex.match?(@control_characters, value)
  end

  defp safe_part?(_value, _maximum), do: false
end

# end of identity_claims.ex
