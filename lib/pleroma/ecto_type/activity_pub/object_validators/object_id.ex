# Project: Unfathomably ActivityPub validation
# File: object_id.ex
# Purpose: Cast canonical HTTP object identifiers without rewriting their identity.
# Responsibilities: Reject malformed text, credentials and unusable authorities.
# Does not fetch identifiers, resolve portable gateways or enforce storage-specific limits.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.EctoType.ActivityPub.ObjectValidators.ObjectID do
  use Ecto.Type

  def type, do: :string

  def cast(object) when is_binary(object) do
    # Identifiers participate in ownership and signature checks. Reject invalid
    # wire text rather than trimming, decoding or normalizing it into another ID.
    # Actual column/index budgets remain the responsibility of each stored field.
    # A destination port must fit the transport\'s 16-bit field and cannot be zero.
    with true <- String.valid?(object),
         false <- Regex.match?(~r/[\x00-\x20\x7F]/, object),
         %URI{scheme: scheme, host: host, port: port, userinfo: nil} = uri <- URI.parse(object),
         true <- scheme in ["https", "http"],
         true <- is_binary(host) and host != "",
         true <- is_integer(port) and port > 0 and port <= 65_535,
         true <- usable_authority?(uri) do
      {:ok, object}
    else
      _ -> :error
    end
  rescue
    ArgumentError -> :error
    URI.Error -> :error
  end

  # JSON-LD serializers can encode a single-valued reference as a one-item
  # array. Object identifiers stay scalar here, so reject ambiguous lists.
  def cast([object]), do: cast(object)

  def cast(%{"id" => object}), do: cast(object)

  def cast(_), do: :error

  # URI.parse/1 is permissive: an invalid ":port" may become part of the
  # hostname while the URI still gets the scheme's default port. Check the
  # original authority too, preserving leading zeroes and exact identifier text.
  # Empty userinfo can also collapse to nil; raw credential separators stay invalid.
  defp usable_authority?(%URI{authority: authority, host: host}) do
    Regex.match?(~r/\A(?:\[[^\[\]]+\]|[^:@\[\]]+)(?::[0-9]+)?\z/, authority) and
      if String.starts_with?(authority, "[") do
        case :inet.parse_address(String.to_charlist(host)) do
          {:ok, address} when tuple_size(address) == 8 -> true
          _ -> false
        end
      else
        not String.contains?(host, [":", "[", "]"])
      end
  end

  def dump(data), do: {:ok, data}

  def load(data), do: {:ok, data}
end

# end of object_id.ex
