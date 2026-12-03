# Project: Unfathomably authenticated federation headers
# File: authenticated_headers.ex
# Purpose: Bind an extension field to the signature format actually verified.
# Responsibilities: Authentication, singleton fields and selected-label coverage.
# This file does not verify signatures, fetch keys or authorize actor origins.
defmodule Pleroma.HTTP.AuthenticatedHeaders do
  alias Pleroma.HTTP.MessageSignatures

  @maximum_name_bytes 128
  @field_name ~r/\A[a-z0-9!#$%&'*+.^_`|~-]+\z/

  def covered?(%Plug.Conn{} = conn, name)
      when is_binary(name) and byte_size(name) in 1..@maximum_name_bytes do
    with true <- conn.assigns[:valid_signature] == true,
         true <- String.valid?(name),
         name = String.downcase(name),
         true <- Regex.match?(@field_name, name),
         [_value] <- Plug.Conn.get_req_header(conn, name) do
      if MessageSignatures.present?(conn) do
        # A different RFC 9421 dictionary member, or a legacy signature beside
        # RFC input, cannot lend components to the authenticated signature.
        case MessageSignatures.selected_components(conn) do
          {:ok, components} -> name in components
          {:error, _reason} -> false
        end
      else
        legacy_covered?(conn, name)
      end
    else
      _ -> false
    end
  rescue
    _ -> false
  end

  def covered?(_conn, _name), do: false

  defp legacy_covered?(conn, name) do
    signature = HTTPSignatures.signature_for_conn(conn)

    case signature["headers"] || signature[:headers] do
      names when is_list(names) -> name in Enum.map(names, &String.downcase/1)
      names when is_binary(names) -> name in (names |> String.downcase() |> String.split())
      _ -> false
    end
  end
end

# end of authenticated_headers.ex
