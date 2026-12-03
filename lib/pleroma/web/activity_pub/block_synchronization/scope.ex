# Project: Unfathomably block synchronization
# File: scope.ex
# Purpose: Select remote-to-local repair state by exact URI authority.
# Responsibilities: Shared named-query scope and equivalent numeric port spellings.
# This file does not authenticate peers or infer policy from software names.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.Scope do
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.Endpoint

  import Ecto.Query

  def query(query, peer) do
    with {remote_scheme, _, _} = remote <- Protocol.origin(peer),
         {local_scheme, _, _} = local <- Protocol.origin(Endpoint.url()) do
      remote_scheme = remote_scheme <> ":"
      local_scheme = local_scheme <> ":"
      remote_authority = authority_pattern(remote)
      local_authority = authority_pattern(local)

      {:ok,
       where(
         query,
         [source: source, target: target],
         source.local == false and target.local == true and
           source.is_active == true and target.is_active == true and
           fragment("lower(split_part(?, '/', 1))", source.ap_id) == ^remote_scheme and
           fragment("lower(split_part(?, '/', 3)) ~ ?", source.ap_id, ^remote_authority) and
           fragment("lower(split_part(?, '/', 1))", target.ap_id) == ^local_scheme and
           fragment("lower(split_part(?, '/', 3)) ~ ?", target.ap_id, ^local_authority)
       )}
    else
      _ -> {:error, :invalid_origin}
    end
  end

  defp authority_pattern({scheme, host, port}) do
    host = if String.contains?(host, ":"), do: "[" <> host <> "]", else: host
    host = Regex.escape(host)
    explicit = ":0*" <> Integer.to_string(port)

    if port == URI.default_port(scheme),
      do: "^" <> host <> "(" <> explicit <> ")?$",
      else: "^" <> host <> explicit <> "$"
  end
end

# end of scope.ex
