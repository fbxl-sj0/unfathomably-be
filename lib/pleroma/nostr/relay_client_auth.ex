# Unfathomably BE
# File: nostr/relay_client_auth.ex
# Purpose: Authenticate eligible local recipients to approved private relays.
# Responsibilities: Challenge binding, signer eligibility and acknowledgement state.
# Does not authenticate writers, grant memberships or expose private keys.

defmodule Pleroma.Nostr.RelayClientAuth do
  alias Nostr.Crypto
  alias Pleroma.Nostr, as: NostrBridge
  alias Pleroma.Nostr.Entity
  alias Pleroma.Nostr.Keys
  alias Pleroma.Nostr.Protocol
  alias Pleroma.Repo
  alias Pleroma.User

  # Bridge filters contain at most 100 recipients. Keep the connection's
  # authentication work and waiting subscription state bounded independently.
  @max_keys 128
  @max_waiters 64
  @max_challenge_bytes 1_024
  @challenge_window_ms 60_000
  @max_challenges_per_window 8
  @private_kinds [1_059, 21_059]

  def new do
    %{
      challenge: nil,
      pending: %{},
      accepted: MapSet.new(),
      attempted: MapSet.new(),
      waiting: %{},
      replayed: MapSet.new(),
      challenge_count: 0,
      challenge_window: 0
    }
  end

  def challenge(auth, value) when is_binary(value) do
    cond do
      byte_size(value) == 0 or byte_size(value) > @max_challenge_bytes or not String.valid?(value) ->
        {:error, :invalid_challenge}

      value == auth.challenge ->
        {:ok, auth}

      true ->
        replace_challenge(auth, value)
    end
  end

  def challenge(_auth, _value), do: {:error, :invalid_challenge}

  def request(auth, relay_url, subscription_id, filters) do
    with false <- MapSet.member?(auth.replayed, subscription_id),
         true <-
           map_size(auth.waiting) < @max_waiters or Map.has_key?(auth.waiting, subscription_id),
         {:ok, pubkeys} <- private_recipients(filters),
         {:ok, _readers} <- local_readers(pubkeys),
         true <- MapSet.size(MapSet.union(auth.attempted, MapSet.new(pubkeys))) <= @max_keys,
         true <- available_signers?(auth, pubkeys) do
      waiter = %{filters: filters, pubkeys: MapSet.new(pubkeys), token: make_ref()}

      if MapSet.subset?(waiter.pubkeys, auth.accepted) do
        auth = %{auth | replayed: MapSet.put(auth.replayed, subscription_id)}
        {:ready, auth, waiter}
      else
        auth = %{auth | waiting: Map.put(auth.waiting, subscription_id, waiter)}
        prepare(auth, relay_url)
      end
    else
      _ineligible -> {:error, :private_auth_not_applicable}
    end
  rescue
    _error -> {:error, :private_auth_signer_unavailable}
  end

  def prepare(%{challenge: nil} = auth, _relay_url), do: {:ok, auth, []}

  def prepare(auth, relay_url) do
    pubkeys =
      auth.waiting |> Map.values() |> Enum.flat_map(&MapSet.to_list(&1.pubkeys)) |> Enum.uniq()

    with {:ok, realm} <- relay_authority(relay_url),
         {:ok, readers} <- local_readers(pubkeys) do
      sign_readers(readers, auth, realm)
    end
  rescue
    _error -> {:error, :private_auth_signer_unavailable}
  end

  def acknowledge(auth, event_id, accepted) when is_boolean(accepted) do
    case Map.pop(auth.pending, event_id) do
      {nil, _pending} ->
        :unknown

      {pubkey, pending} ->
        auth = %{auth | pending: pending}
        settle_acknowledgement(auth, pubkey, accepted)
    end
  end

  def drop(auth, subscription_id) do
    waiting = Map.delete(auth.waiting, subscription_id)

    required =
      waiting |> Map.values() |> Enum.flat_map(&MapSet.to_list(&1.pubkeys)) |> MapSet.new()

    pending = Map.filter(auth.pending, fn {_id, pubkey} -> MapSet.member?(required, pubkey) end)

    abandoned =
      MapSet.difference(MapSet.new(Map.values(auth.pending)), MapSet.new(Map.values(pending)))

    %{
      auth
      | waiting: waiting,
        pending: pending,
        attempted: MapSet.difference(auth.attempted, abandoned),
        replayed: MapSet.delete(auth.replayed, subscription_id)
    }
  end

  def invalidate(auth) do
    %{
      auth
      | challenge: nil,
        pending: %{},
        accepted: MapSet.new(),
        attempted: MapSet.new(),
        waiting: %{},
        replayed: MapSet.new()
    }
  end

  def readable?(filters) do
    with {:ok, pubkeys} <- private_recipients(filters),
         {:ok, _readers} <- local_readers(pubkeys) do
      true
    else
      _unavailable -> false
    end
  rescue
    _error -> false
  end

  # Challenge rotation invalidates old acknowledgements, but does not extend
  # a waiting request's deadline. Bound repeated signing by an approved relay.
  defp replace_challenge(auth, value) do
    now = System.monotonic_time(:millisecond)
    expired? = auth.challenge_count == 0 or now - auth.challenge_window >= @challenge_window_ms
    count = if expired?, do: 1, else: auth.challenge_count + 1
    window = if expired?, do: now, else: auth.challenge_window

    if count <= @max_challenges_per_window do
      {:ok,
       %{
         new()
         | challenge: value,
           waiting: auth.waiting,
           challenge_count: count,
           challenge_window: window
       }}
    else
      {:error, :challenge_rate_limited}
    end
  end

  defp available_signers?(auth, pubkeys) do
    available = MapSet.union(auth.accepted, MapSet.new(Map.values(auth.pending)))
    failed = MapSet.difference(auth.attempted, available)
    MapSet.disjoint?(MapSet.new(pubkeys), failed)
  end

  defp sign_readers(readers, auth, realm) do
    readers
    |> Enum.reject(fn {pubkey, _reader} -> MapSet.member?(auth.attempted, pubkey) end)
    |> Enum.reduce_while({:ok, auth, []}, fn {pubkey, reader}, {:ok, auth, events} ->
      case sign_reader(reader, pubkey, auth, realm) do
        {:ok, auth, event} -> {:cont, {:ok, auth, [event | events]}}
        error -> {:halt, error}
      end
    end)
    |> reverse_events()
  end

  defp sign_reader(reader, pubkey, auth, realm) do
    with {:ok, key} <- Keys.private_key("actor:#{reader.id}"),
         true <- Crypto.pubkey(key) == pubkey,
         {:ok, event} <-
           Protocol.sign_event(22_242, [["relay", realm], ["challenge", auth.challenge]], "", key) do
      auth = %{
        auth
        | pending: Map.put(auth.pending, event["id"], pubkey),
          attempted: MapSet.put(auth.attempted, pubkey)
      }

      {:ok, auth, event}
    else
      _unavailable -> {:error, :private_auth_signer_unavailable}
    end
  end

  defp settle_acknowledgement(auth, pubkey, true) do
    auth = %{auth | accepted: MapSet.put(auth.accepted, pubkey)}

    {ready, waiting} =
      Enum.split_with(auth.waiting, fn {_id, waiter} ->
        MapSet.subset?(waiter.pubkeys, auth.accepted)
      end)

    replayed = Enum.reduce(ready, auth.replayed, fn {id, _}, set -> MapSet.put(set, id) end)
    {:ok, %{auth | waiting: Map.new(waiting), replayed: replayed}, ready, []}
  end

  defp settle_acknowledgement(auth, pubkey, false) do
    {failed, waiting} =
      Enum.split_with(auth.waiting, fn {_id, waiter} ->
        MapSet.member?(waiter.pubkeys, pubkey)
      end)

    {:ok, %{auth | waiting: Map.new(waiting)}, [], failed}
  end

  defp reverse_events({:ok, auth, events}), do: {:ok, auth, Enum.reverse(events)}
  defp reverse_events(error), do: error

  defp private_recipients(filters) when is_list(filters) and filters != [] do
    Enum.reduce_while(filters, {:ok, []}, fn
      %{"kinds" => kinds, "#p" => pubkeys}, {:ok, found}
      when is_list(kinds) and is_list(pubkeys) ->
        if kinds != [] and Enum.all?(kinds, &(&1 in @private_kinds)) and pubkeys != [] and
             length(pubkeys) <= 100 and Enum.all?(pubkeys, &valid_pubkey?/1) do
          {:cont, {:ok, Enum.uniq(found ++ pubkeys)}}
        else
          {:halt, {:error, :private_auth_not_applicable}}
        end

      _other, _acc ->
        {:halt, {:error, :private_auth_not_applicable}}
    end)
  end

  defp private_recipients(_filters), do: {:error, :private_auth_not_applicable}

  defp local_readers(pubkeys) do
    Enum.reduce_while(pubkeys, {:ok, []}, fn pubkey, {:ok, readers} ->
      entity = Repo.get_by(Entity, kind: "local_actor", pubkey: pubkey)

      case preload_reader(entity) do
        %Entity{user: %User{local: true, is_active: true} = reader}
        when reader.accepts_chat_messages != false ->
          {:cont, {:ok, [{pubkey, reader} | readers]}}

        _ineligible ->
          {:halt, {:error, :private_auth_not_applicable}}
      end
    end)
  end

  defp preload_reader(nil), do: nil
  defp preload_reader(entity), do: Repo.preload(entity, :user)

  defp valid_pubkey?(pubkey) when is_binary(pubkey),
    do: Regex.match?(~r/\A[0-9a-f]{64}\z/, pubkey)

  defp valid_pubkey?(_pubkey), do: false

  defp relay_authority(relay_url) when is_binary(relay_url) do
    case URI.parse(relay_url) do
      %URI{scheme: scheme, host: host, userinfo: nil, query: nil, fragment: nil}
      when scheme in ["ws", "wss"] and is_binary(host) and host != "" ->
        if NostrBridge.allowed_relay?(relay_url),
          do: {:ok, relay_url},
          else: {:error, :relay_not_allowed}

      _invalid ->
        {:error, :invalid_relay_authority}
    end
  end

  defp relay_authority(_relay_url), do: {:error, :invalid_relay_authority}
end

# end of nostr/relay_client_auth.ex
