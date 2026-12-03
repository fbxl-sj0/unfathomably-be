# Project: Unfathomably block synchronization protocol
# File: protocol.ex
# Purpose: Decode bounded block sets without turning a hint into unblock authority.
# Responsibilities: Exact pair digests, header grammar and snapshot completeness.
# This file does not authenticate peers, fetch pages or mutate relationships.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.Protocol do
  @maximum_header_bytes 2_048
  @maximum_id_bytes 4_096
  @maximum_items 50_000
  @maximum_parameters 16
  @digest ~r/\A[0-9a-fA-F]{64}\z/
  @parameter ~r/\A([A-Za-z][A-Za-z0-9_-]*)[ \t]*=[ \t]*/
  @block "https://www.w3.org/ns/activitystreams#Block"

  # Actor IDs are hashed exactly as published. Only origin comparisons fold
  # DNS case or account for the default port; neither changes a digest input.
  def digest(pairs) when is_list(pairs) do
    pairs
    |> Enum.reduce_while({MapSet.new(), <<0::256>>, 0}, fn
      {actor, object} = pair, {seen, accumulator, count} ->
        cond do
          count >= @maximum_items ->
            {:halt, {:error, :too_many_pairs}}

          not valid_id?(actor) or not valid_id?(object) ->
            {:halt, {:error, :invalid_pair}}

          MapSet.member?(seen, pair) ->
            {:cont, {seen, accumulator, count + 1}}

          true ->
            hash = :crypto.hash(:sha256, actor <> " " <> object)
            {:cont, {MapSet.put(seen, pair), xor_bytes(accumulator, hash), count + 1}}
        end

      _pair, _state ->
        {:halt, {:error, :invalid_pair}}
    end)
    |> case do
      {_seen, bytes, _count} -> {:ok, Base.encode16(bytes, case: :lower)}
      {:error, _reason} = error -> error
    end
  end

  def digest(_pairs), do: {:error, :invalid_pairs}

  def parse_header(value) when is_binary(value) and byte_size(value) <= @maximum_header_bytes do
    with true <- String.valid?(value),
         {:ok, params} <- parameters(skip_space(value), %{}, 0),
         url when is_binary(url) <- params["url"],
         true <- valid_sync_url?(url),
         {:ok, digest} <- normalize_digest(params["digest"]) do
      {:ok, %{url: url, digest: digest}}
    else
      _ -> {:error, :invalid_header}
    end
  end

  def parse_header(_value), do: {:error, :invalid_header}

  def format_header(url, digest) do
    with true <- valid_sync_url?(url),
         {:ok, digest} <- normalize_digest(digest),
         value = ~s(url="#{url}", digest="#{digest}"),
         true <- byte_size(value) <= @maximum_header_bytes do
      {:ok, value}
    else
      _ -> {:error, :invalid_header}
    end
  end

  def collection_digest(%{} = document) do
    values =
      ["blockSynchronizationDigest", "https://w3id.org/fep/070c#blockSynchronizationDigest"]
      |> Enum.flat_map(fn key ->
        case Map.fetch(document, key) do
          {:ok, value} -> [value]
          :error -> []
        end
      end)

    case values do
      [value] ->
        normalize_digest(value)

      [left, right] ->
        with {:ok, digest} <- normalize_digest(left),
             {:ok, ^digest} <- normalize_digest(right) do
          {:ok, digest}
        else
          _ -> {:error, :invalid_digest}
        end

      _ ->
        {:error, :invalid_digest}
    end
  end

  def collection_digest(_document), do: {:error, :invalid_digest}

  # The caller supplies completeness only after fetching every page. The
  # fetched collection's own digest is required. A signed header is merely a
  # fetch hint and intentionally has no place in this removal decision.
  def snapshot(items, sender, receiver, options \\ [])

  def snapshot(items, sender, receiver, options) when is_list(items) and is_list(options) do
    with true <- Keyword.keyword?(options),
         true <- origin(sender) != nil and origin(receiver) != nil,
         false <- same_origin?(sender, receiver),
         limit = Keyword.get(options, :max_items, @maximum_items),
         true <- is_integer(limit) and limit in 1..@maximum_items,
         {:ok, state} <- collect(items, sender, receiver, limit),
         pairs = Enum.reverse(state.pairs),
         {:ok, computed} <- digest(pairs) do
      complete = Keyword.get(options, :complete) == true
      total = Keyword.get(options, :total_items)
      total_matches = is_nil(total) or (is_integer(total) and total == state.count)
      digest_matches = normalize_digest(Keyword.get(options, :digest)) == {:ok, computed}

      {:ok,
       %{
         pairs: pairs,
         digest: computed,
         complete?: complete,
         invalid_count: state.invalid,
         duplicate_count: state.duplicates,
         total_count: state.count,
         consistent?:
           complete and total_matches and digest_matches and state.invalid == 0 and
             state.duplicates == 0
       }}
    else
      {:error, _reason} = error -> error
      _ -> {:error, :invalid_snapshot}
    end
  end

  def snapshot(_items, _sender, _receiver, _options), do: {:error, :invalid_snapshot}

  # Resolution is a separate phase: an unresolved, tombstoned or budget-skipped
  # actor must never disappear from the desired set and become an unblock.
  # The worker must additionally protect recent/concurrently changed SQL rows.
  def removals_allowed?(%{consistent?: true}, true), do: true
  def removals_allowed?(_snapshot, _resolution_complete), do: false

  def same_origin?(left, right), do: origin(left) != nil and origin(left) == origin(right)

  def origin(value) when is_binary(value) and byte_size(value) in 1..@maximum_id_bytes do
    with true <- String.valid?(value),
         false <- Regex.match?(~r/[\x00-\x20\x7f]/u, value),
         {:ok, %URI{scheme: scheme, host: host, port: port, userinfo: nil}} <- URI.new(value),
         true <- is_binary(scheme) and is_binary(host) and host != "",
         scheme = String.downcase(scheme),
         true <- scheme in ["http", "https"],
         port = port || URI.default_port(scheme),
         true <- is_integer(port) and port in 1..65_535 do
      {scheme, String.downcase(host), port}
    else
      _ -> nil
    end
  end

  def origin(_value), do: nil

  defp valid_id?(value), do: origin(value) != nil

  defp valid_sync_url?(value) do
    with true <- valid_id?(value),
         {:ok, %URI{fragment: nil}} <- URI.new(value),
         false <- String.contains?(value, ["\"", "\\"]) do
      true
    else
      _ -> false
    end
  end

  defp normalize_digest(value) when is_binary(value) do
    if String.valid?(value) and Regex.match?(@digest, value),
      do: {:ok, String.downcase(value)},
      else: {:error, :invalid_digest}
  end

  defp normalize_digest(_value), do: {:error, :invalid_digest}

  defp parameters(value, params, count) when count < @maximum_parameters do
    with [prefix, name] <- Regex.run(@parameter, value),
         name = String.downcase(name),
         false <- Map.has_key?(params, name),
         rest = binary_part(value, byte_size(prefix), byte_size(value) - byte_size(prefix)),
         <<"\"", rest::binary>> <- rest,
         {:ok, content, tail} <- quoted(rest, []) do
      params = Map.put(params, name, content)

      case skip_space(tail) do
        "" -> {:ok, params}
        <<",", next::binary>> when next != "" -> parameters(skip_space(next), params, count + 1)
        _ -> {:error, :invalid_header}
      end
    else
      _ -> {:error, :invalid_header}
    end
  end

  defp parameters(_value, _params, _count), do: {:error, :invalid_header}

  defp quoted(<<"\"", rest::binary>>, pieces),
    do: {:ok, pieces |> Enum.reverse() |> IO.iodata_to_binary(), rest}

  defp quoted(<<"\\", codepoint::utf8, rest::binary>>, pieces)
       when (codepoint >= 32 or codepoint == 9) and codepoint != 127,
       do: quoted(rest, [<<codepoint::utf8>> | pieces])

  defp quoted(<<codepoint::utf8, rest::binary>>, pieces)
       when (codepoint >= 32 or codepoint == 9) and codepoint != 127 and codepoint != 92,
       do: quoted(rest, [<<codepoint::utf8>> | pieces])

  defp quoted(_value, _pieces), do: {:error, :invalid_header}

  defp skip_space(<<byte, rest::binary>>) when byte in [32, 9], do: skip_space(rest)
  defp skip_space(value), do: value

  defp collect(items, sender, receiver, limit) do
    initial = %{pairs: [], seen: MapSet.new(), count: 0, invalid: 0, duplicates: 0}

    Enum.reduce_while(items, {:ok, initial}, fn item, {:ok, state} ->
      if state.count >= limit do
        {:halt, {:error, :too_many_items}}
      else
        state = %{state | count: state.count + 1}

        case pair(item, sender, receiver) do
          {:ok, pair} ->
            if MapSet.member?(state.seen, pair) do
              {:cont, {:ok, %{state | duplicates: state.duplicates + 1}}}
            else
              {:cont,
               {:ok, %{state | pairs: [pair | state.pairs], seen: MapSet.put(state.seen, pair)}}}
            end

          :error ->
            {:cont, {:ok, %{state | invalid: state.invalid + 1}}}
        end
      end
    end)
  end

  defp pair(%{"type" => type, "actor" => actor, "object" => object}, sender, receiver) do
    actor = reference(actor)
    object = reference(object)
    types = if is_list(type), do: type, else: [type]

    if Enum.all?(types, &is_binary/1) and Enum.any?(types, &(&1 in ["Block", @block])) and
         same_origin?(actor, sender) and same_origin?(object, receiver) do
      {:ok, {actor, object}}
    else
      :error
    end
  end

  defp pair(_item, _sender, _receiver), do: :error
  defp reference(%{"id" => id}) when is_binary(id), do: id
  defp reference(id) when is_binary(id), do: id
  defp reference(_value), do: nil

  defp xor_bytes(left, right) do
    left
    |> :binary.bin_to_list()
    |> Enum.zip(:binary.bin_to_list(right))
    |> Enum.map(fn {left, right} -> Bitwise.bxor(left, right) end)
    |> :erlang.list_to_binary()
  end
end

# end of protocol.ex
