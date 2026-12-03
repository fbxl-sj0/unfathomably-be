# Unfathomably BE
# File: nostr/relay_visibility.ex
# Purpose: Apply recipient and relay-scoped group authority to relay reads.
# Responsibilities: Shared history/live policy and bounded per-query group caching.
# Does not authenticate sockets, decrypt messages, fetch actors or grant memberships.

defmodule Pleroma.Nostr.RelayVisibility do
  import Ecto.Query

  alias Pleroma.GroupMembership
  alias Pleroma.Nostr.Entity
  alias Pleroma.Nostr.Identity
  alias Pleroma.Nostr.Protocol
  alias Pleroma.Nostr.Semantics
  alias Pleroma.Repo
  alias Pleroma.User

  @recipient_kinds [1_059, 21_059]
  @private_kinds [4, 13, 14, 1_059, 21_059, 22_242]

  def private_only?(filters) do
    Enum.all?(filters, fn filter ->
      kinds = Map.get(filter, "kinds", [])
      kinds != [] and Enum.all?(kinds, &(&1 in @private_kinds))
    end)
  end

  def group_event?(event), do: is_binary(group_reference(event))

  def allowed?(event, %MapSet{} = readers, relay_url) do
    envelope_allowed?(event, readers) and group_allowed?(event, readers, relay_url)
  end

  # Stored events carry their own verified relay provenance. Reuse a group
  # decision only within this query; a ban or roster replacement must affect
  # the next history request and the next live event on an existing socket.
  def filter(events, %MapSet{} = readers) do
    {visible, _decisions} =
      Enum.reduce(events, {[], %{}}, fn event, {visible, decisions} ->
        {group_allowed, decisions} = cached_group_allowed(event, readers, decisions)

        if group_allowed and envelope_allowed?(event.data, readers) do
          {[event | visible], decisions}
        else
          {visible, decisions}
        end
      end)

    Enum.reverse(visible)
  end

  defp cached_group_allowed(event, readers, decisions) do
    case group_reference(event.data) do
      nil ->
        {true, decisions}

      reference ->
        key = {event.relay_url, reference, metadata_event?(event.data)}

        case Map.fetch(decisions, key) do
          {:ok, allowed} ->
            {allowed, decisions}

          :error ->
            allowed = group_allowed?(event.data, readers, event.relay_url)
            {allowed, Map.put(decisions, key, allowed)}
        end
    end
  end

  defp envelope_allowed?(%{"kind" => kind}, _readers) when kind in [13, 14, 22_242],
    do: false

  defp envelope_allowed?(%{"kind" => kind} = event, readers) when kind in @recipient_kinds do
    not Semantics.expired?(event) and recipient?(event, readers)
  end

  defp envelope_allowed?(%{"kind" => 4} = event, readers) do
    not Semantics.expired?(event) and
      (MapSet.member?(readers, event["pubkey"]) or recipient?(event, readers))
  end

  defp envelope_allowed?(event, _readers), do: not Semantics.expired?(event)

  defp recipient?(event, readers) do
    event |> Protocol.tag_values("p") |> Enum.any?(&MapSet.member?(readers, &1))
  end

  defp group_allowed?(event, readers, relay_url) do
    case group_reference(event) do
      nil ->
        true

      reference when is_binary(relay_url) ->
        group_scope_allowed?(Identity.get_group(relay_url, reference), event, readers)

      _missing_relay ->
        false
    end
  end

  defp group_scope_allowed?(%Entity{metadata: metadata} = entity, event, readers)
       when is_map(metadata) do
    restricted = if metadata_event?(event), do: metadata["hidden"], else: metadata["private"]
    restricted != true or member?(entity, readers)
  end

  # Missing relay provenance or a missing mapping cannot identify which fork
  # of a NIP-29 group authorized the data. Do not substitute the local relay.
  defp group_scope_allowed?(_entity, _event, _readers), do: false

  defp member?(%Entity{kind: "local_group", user: %User{} = group}, readers) do
    Enum.any?(readers, fn pubkey ->
      case Identity.get_profile(pubkey) do
        %Entity{kind: "local_actor", user: %User{is_active: true} = account} ->
          GroupMembership
          |> where(group_id: ^group.id, account_id: ^account.id, state: "active")
          |> Repo.exists?()

        _not_local ->
          false
      end
    end)
  end

  defp member?(%Entity{metadata: metadata}, readers) do
    members = List.wrap(Map.get(metadata, "member_pubkeys", []))

    administrators =
      metadata
      |> Map.get("administrators", [])
      |> List.wrap()
      |> Enum.flat_map(fn
        %{"pubkey" => pubkey} when is_binary(pubkey) -> [pubkey]
        _invalid -> []
      end)

    Enum.any?(members ++ administrators, &MapSet.member?(readers, &1))
  end

  defp metadata_event?(event), do: event["kind"] in 39_000..39_005

  defp group_reference(event) do
    Protocol.tag_value(event, "h") ||
      Enum.find(
        Protocol.tag_values(event, "A") ++ Protocol.tag_values(event, "a"),
        &String.starts_with?(&1, "34550:")
      ) ||
      if(metadata_event?(event), do: Protocol.tag_value(event, "d"))
  end
end

# end of nostr/relay_visibility.ex
