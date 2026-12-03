# Project: Unfathomably block synchronization
# File: disclosure.ex
# Purpose: Produce one complete destination-scoped local block snapshot.
# Responsibilities: Bounded SQL selection and digest/body consistency.
# This file does not authenticate requesters, cache sets or mutate blocks.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.Disclosure do
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Policy
  alias Pleroma.Web.ActivityPub.BlockSynchronization.Protocol
  alias Pleroma.Web.Endpoint

  import Ecto.Query

  def fetch(peer) do
    with true <- Policy.disclosing_to?(peer),
         {:ok, maximum} <- Policy.max_items(),
         {local_scheme, _, _} = local <- Protocol.origin(Endpoint.url()),
         {remote_scheme, _, _} = remote <- Protocol.origin(peer) do
      local_authority = authority_pattern(local)
      remote_authority = authority_pattern(remote)
      local_scheme = local_scheme <> ":"
      remote_scheme = remote_scheme <> ":"
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      pairs =
        from(source in User,
          join: relationship in UserRelationship,
          on: relationship.source_id == source.id,
          join: target in User,
          on: relationship.target_id == target.id,
          where: relationship.relationship_type == ^:block,
          where: is_nil(relationship.expires_at) or relationship.expires_at > ^now,
          where: source.local == true and source.is_active == true,
          where: target.local == false and target.is_active == true,
          where: fragment("lower(split_part(?, '/', 1))", source.ap_id) == ^local_scheme,
          where: fragment("lower(split_part(?, '/', 3)) ~ ?", source.ap_id, ^local_authority),
          where: fragment("lower(split_part(?, '/', 1))", target.ap_id) == ^remote_scheme,
          where: fragment("lower(split_part(?, '/', 3)) ~ ?", target.ap_id, ^remote_authority),
          order_by: [asc: source.ap_id, asc: target.ap_id],
          limit: ^(maximum + 1),
          select: {source.ap_id, target.ap_id}
        )
        |> Repo.all(timeout: 15_000)

      snapshot(pairs, maximum, peer)
    else
      false -> {:error, :forbidden}
      {:error, _reason} = error -> error
      _ -> {:error, :invalid_origin}
    end
  end

  defp snapshot(pairs, maximum, peer) do
    cond do
      length(pairs) > maximum ->
        {:error, :too_many_items}

      not Enum.all?(pairs, fn {actor, object} ->
        Protocol.same_origin?(actor, Endpoint.url()) and Protocol.same_origin?(object, peer)
      end) ->
        {:error, :invalid_snapshot}

      true ->
        {:ok, digest} = Protocol.digest(pairs)

        {:ok,
         %{
           "@context" => [
             "https://www.w3.org/ns/activitystreams",
             %{
               "blockSynchronizationDigest" =>
                 "https://w3id.org/fep/070c#blockSynchronizationDigest"
             }
           ],
           "id" => Endpoint.url() <> "/federation/block-sync",
           "type" => "OrderedCollection",
           "totalItems" => length(pairs),
           "blockSynchronizationDigest" => digest,
           "orderedItems" =>
             Enum.map(pairs, fn {actor, object} ->
               %{"type" => "Block", "actor" => actor, "object" => object}
             end)
         }}
    end
  end

  # SQL narrows the snapshot without loading every local block. URI validation
  # above checks the exact result again before any complete set is returned.
  defp authority_pattern({scheme, host, port}) do
    host = if String.contains?(host, ":"), do: "[" <> host <> "]", else: host
    host = Regex.escape(host)
    port_text = ":0*" <> Integer.to_string(port)

    # Numeric URI ports may contain leading zeroes. Exact actor IDs remain in
    # the result and digest, but equivalent authority spellings cannot vanish
    # from a collection advertised as complete. Every pattern is bound data.
    if port == URI.default_port(scheme),
      do: "^" <> host <> "(" <> port_text <> ")?$",
      else: "^" <> host <> port_text <> "$"
  end
end

# end of disclosure.ex
