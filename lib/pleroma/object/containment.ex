# Unfathomably BE - containment.ex
# Resolves object authority through HTTP origins and actor references.
# Does not authenticate signatures, fetch remote data or persist objects.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Object.Containment do
  @moduledoc """
  This module contains some useful functions for containing objects to specific
  origins and determining those origins. They previously lived in the
  ActivityPub `Transmogrifier` module.

  Object containment is an important step in validating remote objects to prevent
  spoofing, therefore removal of object containment functions is NOT recommended.
  """
  @actor_types [
    "Application",
    "Factory",
    "Group",
    "Organization",
    "PatchTracker",
    "Person",
    "Project",
    "ReleaseTracker",
    "Repository",
    "Roadmap",
    "Service",
    "Team",
    "TicketTracker",
    "Workflow"
  ]
  @preferred_array_actor_types ["Application", "Person", "Service"]

  def get_actor(%{"actor" => actor}) when is_binary(actor), do: actor

  def get_actor(%{"actor" => actor}) when is_list(actor), do: actor_id(actor)

  def get_actor(%{"actor" => %{"id" => id}}) when is_binary(id), do: id

  def get_actor(%{"actor" => nil, "attributedTo" => actor}) when not is_nil(actor),
    do: get_actor(%{"actor" => actor})

  def get_actor(%{"attributedTo" => actor}), do: actor_id(actor)

  def get_actor(%{"id" => id, "type" => type}) when is_binary(id) and type in @actor_types,
    do: id

  def get_actor(_), do: nil

  def get_object(%{"object" => id}) when is_binary(id), do: id

  def get_object(%{"object" => %{"id" => id}}) when is_binary(id), do: id

  def get_object(_), do: nil

  @doc "Compares the scheme, DNS host and effective port of two HTTP identifiers."
  @spec same_origin?(term(), term()) :: boolean()
  def same_origin?(left, right) do
    with {:ok, left_uri} <- parse_uri(left),
         {:ok, right_uri} <- parse_uri(right) do
      compare_uris(left_uri, right_uri) == :ok
    else
      _ -> false
    end
  end

  @doc "Compares normalized HTTP(S) host names while ignoring scheme and port."
  @spec same_host?(term(), term()) :: boolean()
  def same_host?(left, right) do
    with {:ok, left_uri} <- parse_uri(left),
         {:ok, right_uri} <- parse_uri(right),
         {:ok, left_host} <- normalize_host(left_uri.host),
         {:ok, right_host} <- normalize_host(right_uri.host) do
      left_host == right_host
    else
      _ -> false
    end
  end

  # RFC 6454 uses the complete origin tuple, not a shared hostname. Normalize
  # DNS names through IDNA, plus scheme case and implicit default ports, without
  # rewriting either ID. Different services on one host must not acquire each
  # other's authority.
  defp compare_uris(left, right) do
    with {:ok, left_host} <- normalize_host(left.host),
         {:ok, right_host} <- normalize_host(right.host),
         true <-
           left.scheme == right.scheme and left_host == right_host and
             left.port == right.port do
      :ok
    else
      _ -> :error
    end
  end

  defp normalize_host(host) when is_binary(host) do
    address_host =
      if String.starts_with?(host, "[") and String.ends_with?(host, "]") and
           String.contains?(host, ":") do
        host |> String.trim_leading("[") |> String.trim_trailing("]")
      else
        host
      end

    case :inet.parse_address(String.to_charlist(address_host)) do
      {:ok, address} ->
        {:ok, address |> :inet.ntoa() |> to_string() |> String.downcase()}

      {:error, :einval} ->
        normalize_dns_host(host)

      _ ->
        :error
    end
  end

  defp normalize_host(_host), do: :error

  defp normalize_dns_host(host) do
    try do
      normalized = host |> String.to_charlist() |> :idna.encode() |> to_string()
      {:ok, String.downcase(normalized)}
    rescue
      _ -> :error
    catch
      _kind, _reason -> :error
    end
  end

  @doc "Checks that an imported AP object's actor matches its HTTP origin."
  def contain_origin(id, %{"actor" => nil, "attributedTo" => actor} = params)
      when not is_nil(actor),
      do: contain_origin(id, Map.put(params, "actor", actor))

  def contain_origin(_id, %{"actor" => nil}), do: :error

  def contain_origin(id, %{"actor" => _actor} = params) do
    with actor when is_binary(actor) <- get_actor(params),
         {:ok, id_uri} <- parse_uri(id),
         {:ok, actor_uri} <- parse_uri(actor) do
      compare_uris(actor_uri, id_uri)
    else
      _ -> :error
    end
  end

  def contain_origin(id, %{"attributedTo" => actor} = params),
    do: contain_origin(id, Map.put(params, "actor", actor))

  def contain_origin(_id, _data), do: :error

  def contain_origin_from_id(id, %{"id" => other_id}) when is_binary(other_id) do
    if same_origin?(id, other_id), do: :ok, else: :error
  end

  # Mastodon pin activities can omit id; the pinned object supplies its origin.
  def contain_origin_from_id(id, %{"object" => object}) when is_binary(object) do
    if same_origin?(id, object), do: :ok, else: :error
  end

  def contain_origin_from_id(_id, _data), do: :error

  def contain_child(%{"object" => %{"id" => id, "attributedTo" => _} = object}),
    do: contain_origin(id, object)

  def contain_child(_), do: :ok

  defp actor_id(actor) when is_binary(actor), do: actor

  defp actor_id(%{"id" => id}) when is_binary(id), do: id

  defp actor_id([actor | _]) when is_binary(actor), do: actor

  defp actor_id(actors) when is_list(actors) do
    actor =
      Enum.find(actors, fn
        %{"type" => type, "id" => id} when is_binary(id) ->
          type in @preferred_array_actor_types

        _ ->
          false
      end) ||
        Enum.find(actors, fn
          %{"type" => type, "id" => id} when is_binary(id) ->
            type in @actor_types

          _ ->
            false
        end)

    actor_id(actor)
  end

  defp actor_id(_), do: nil

  defp parse_uri(value) when is_binary(value) do
    with true <- String.valid?(value),
         false <- String.match?(value, ~r/[\x00-\x20\x7F]/u),
         {:ok, normalized_value} <- normalize_uri_host(origin_reference(value)),
         {:ok, %URI{scheme: scheme, host: host, userinfo: nil} = uri} <-
           URI.new(normalized_value),
         true <- is_binary(scheme) and is_binary(host) and host != "",
         scheme = String.downcase(scheme),
         true <- scheme in ["http", "https"],
         port = uri.port || URI.default_port(scheme),
         true <- is_integer(port) and port in 1..65_535 do
      {:ok, %{uri | scheme: scheme, port: port}}
    else
      _ -> :error
    end
  rescue
    URI.Error -> :error
    ArgumentError -> :error
  end

  defp parse_uri(_), do: :error

  # URI.new/1 rejects Unicode in the host before IDNA normalization can run.
  # Convert only the authority hostname to an A-label and leave the rest of the
  # input untouched so URI.new/1 still validates the original path and port.
  defp normalize_uri_host(value) do
    case Regex.run(~r/\A([A-Za-z][A-Za-z0-9+.-]*):\/\/([^\/?#]*)(.*)\z/s, value,
           capture: :all_but_first
         ) do
      [scheme, authority, remainder] ->
        if String.contains?(authority, "@") do
          :error
        else
          normalize_uri_authority(scheme, authority, remainder)
        end

      _ ->
        :error
    end
  end

  defp normalize_uri_authority(scheme, authority, remainder) do
    if String.starts_with?(authority, "[") do
      {:ok, scheme <> "://" <> authority <> remainder}
    else
      {host, port_suffix} =
        case :binary.match(authority, ":") do
          {index, 1} ->
            {binary_part(authority, 0, index),
             binary_part(authority, index, byte_size(authority) - index)}

          :nomatch ->
            {authority, ""}
        end

      with {:ok, normalized_host} <- normalize_host(host) do
        {:ok, scheme <> "://" <> normalized_host <> port_suffix <> remainder}
      end
    end
  end

  # BookWyrm appends #undo to Follow IDs that already contain a fragment.
  # Fragments do not participate in HTTP origins and are never sent to a server.
  # Parse the strict pre-fragment URL without rewriting the stored identifier;
  # the complete input still passes the UTF-8 and control-character checks above.
  defp origin_reference(value) do
    value |> String.split("#", parts: 2) |> hd()
  end
end

# end of containment.ex
