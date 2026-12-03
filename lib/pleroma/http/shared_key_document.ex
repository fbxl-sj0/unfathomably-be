# Project: Unfathomably HTTP authentication
# File: shared_key_document.ex
# Purpose: Resolve a shared signing key only through its actor's delegation.
# Responsibilities: One lookup budget, exact identities and consistent material.
# Does not authenticate a request, cache keys or authorize portable gateways.
defmodule Pleroma.HTTP.SharedKeyDocument do
  alias Pleroma.Config
  alias Pleroma.HTTP
  alias Pleroma.HTTP.DocumentBudget
  alias Pleroma.Keys
  alias Pleroma.Web.ActivityPub.JSONSafety

  @maximum_document_bytes 65_536
  @maximum_public_key_bytes 16_384
  @maximum_uri_bytes 2_048
  @maximum_methods 16
  @maximum_timeout 30_000
  # Two small authoritative documents, with room for bounded redirect bodies.
  # This is one operation's byte allowance, not a larger per-response limit.
  @aggregate_document_bytes 262_144
  @accept "application/activity+json, application/ld+json; profile=\"https://www.w3.org/ns/activitystreams\""
  @media_types ["application/activity+json", "application/ld+json", "application/json"]
  @material_properties ~w(publicKeyPem publicKeyMultibase publicKeyJwk)
  @delegation_properties ~w(publicKey verificationMethod assertionMethod)

  @doc "Fetches one bounded shared key and checks the exact actor's delegation."
  def fetch(key_id, actor_id) do
    with {:ok, key_uri} <- https_uri(key_id),
         {:ok, actor_uri} <- https_uri(actor_id),
         true <- key_uri.fragment in [nil, ""],
         true <- same_origin?(key_uri, actor_uri),
         false <- key_id == actor_id do
      DocumentBudget.run(
        &resolve(&1, key_id, actor_id),
        timeout: timeout(),
        max_requests: 24,
        max_bytes: @aggregate_document_bytes
      )
    else
      _ -> {:error, :invalid_shared_key_document}
    end
  end

  defp resolve(budget, key_id, actor_id) do
    with :ok <- DocumentBudget.start(budget, key_id),
         {:ok, key_document} <- document(budget, key_id),
         ^key_id <- reference_id(key_document),
         true <- key_document["isShared"] == true,
         true <- control_origins?(key_document, actor_id, true),
         {:ok, public_key} <- public_key(key_document["publicKeyPem"]),
         :ok <- DocumentBudget.follow(budget, actor_id),
         {:ok, actor} <- document(budget, actor_id),
         ^actor_id <- reference_id(actor),
         true <- delegated?(actor, key_id, public_key) do
      {:ok, public_key}
    else
      {:error, _reason} = error -> error
      _ -> {:error, :invalid_shared_key_document}
    end
  end

  # Request, redirect, TLS replay and response accounting stay inside the same
  # owned worker. The actor request cannot receive a new lifetime or byte budget.
  defp document(budget, url) do
    with {:ok, %{status: 200, body: body, headers: headers} = response} <-
           HTTP.get(url, [{"accept", @accept}],
             public_only: true,
             document_budget: budget,
             adapter: [max_body: @maximum_document_bytes]
           ),
         true <- is_binary(body) and byte_size(body) <= @maximum_document_bytes,
         true <- json_content_type?(headers),
         {:ok, original} <- https_uri(url),
         {:ok, final} <- https_uri(final_url(response, budget, url)),
         true <- same_origin?(original, final),
         {:ok, value} when is_map(value) <- Jason.decode(body),
         true <- JSONSafety.storable?(value) do
      {:ok, value}
    else
      {:error, _reason} = error -> error
      _ -> {:error, :invalid_shared_key_document}
    end
  end

  defp delegated?(actor, key_id, public_key) do
    references =
      @delegation_properties
      |> Enum.flat_map(&(actor |> Map.get(&1) |> List.wrap() |> Enum.take(@maximum_methods)))
      |> Enum.filter(&names_key?(&1, key_id))

    # A URL reference is sufficient delegation. Embedded material must agree,
    # including every matching entry, rather than accepting the first match and
    # overlooking a contradictory assertion or publicKey entry.
    references != [] and
      Enum.all?(references, fn reference ->
        reference_id(reference) == key_id and
          embedded_material_agrees?(reference, actor["id"] || actor["@id"], public_key)
      end)
  end

  defp names_key?(value, key_id) when is_binary(value), do: value == key_id

  defp names_key?(value, key_id) when is_map(value),
    do: value["id"] == key_id or value["@id"] == key_id

  defp names_key?(_value, _key_id), do: false

  defp embedded_material_agrees?(value, _actor_id, _public_key) when is_binary(value),
    do: true

  defp embedded_material_agrees?(value, actor_id, public_key) when is_map(value) do
    properties = Enum.filter(@material_properties, &Map.has_key?(value, &1))

    with false <- Map.has_key?(value, "secretKeyMultibase"),
         false <- is_map(value["publicKeyJwk"]) and Map.has_key?(value["publicKeyJwk"], "d"),
         true <- control_origins?(value, actor_id, false) do
      case properties do
        [] -> true
        ["publicKeyPem"] -> public_key(value["publicKeyPem"]) == {:ok, public_key}
        [_modern] -> modern_public_key(value, actor_id) == {:ok, public_key}
        _ -> false
      end
    else
      _ -> false
    end
  end

  # The actor has already delegated the URI. This synthetic decoder input only
  # converts the advertised encoding; it neither grants a purpose nor caches it.
  defp modern_public_key(value, actor_id) do
    controller = reference_id(value["controller"] || value["owner"]) || actor_id
    method = Map.put(value, "controller", controller)

    case Keys.ed25519_public_key_pems(%{"id" => controller, "publicKey" => method}) do
      [pem] -> public_key(pem)
      _ -> {:error, :invalid_shared_key_document}
    end
  end

  defp public_key(pem) when is_binary(pem) and byte_size(pem) <= @maximum_public_key_bytes do
    case Keys.public_keys_from_pem(pem) do
      [{:RSAPublicKey, modulus, exponent} = key]
      when is_integer(modulus) and modulus > 0 and is_integer(exponent) and exponent > 1 ->
        {:ok, key}

      [{:ed25519, value} = key] when is_binary(value) and byte_size(value) == 32 ->
        {:ok, key}

      _ ->
        {:error, :invalid_shared_key_document}
    end
  end

  defp public_key(_pem), do: {:error, :invalid_shared_key_document}

  defp control_origins?(value, actor_id, required) do
    controls = Map.take(value, ["owner", "controller"]) |> Map.values()

    (not required or controls != []) and
      Enum.all?(controls, fn control ->
        with id when is_binary(id) <- reference_id(control),
             {:ok, uri} <- https_uri(id),
             {:ok, actor_uri} <- https_uri(actor_id) do
          same_origin?(uri, actor_uri)
        else
          _ -> false
        end
      end)
  end

  defp reference_id(value) when is_binary(value), do: value

  defp reference_id(value) when is_map(value) do
    case value |> Map.take(["id", "@id"]) |> Map.values() |> Enum.uniq() do
      [id] when is_binary(id) -> id
      _ -> nil
    end
  end

  defp reference_id(_value), do: nil

  defp json_content_type?(headers) when is_list(headers) do
    values =
      for {name, value} <- headers,
          is_binary(name),
          String.downcase(name) == "content-type",
          do: value

    case values do
      [value] when is_binary(value) ->
        media_type =
          value
          |> String.split(";", parts: 2)
          |> hd()
          |> String.trim()
          |> String.downcase()

        media_type in @media_types

      _ ->
        false
    end
  end

  defp json_content_type?(_headers), do: false

  defp final_url(%{url: %URI{} = uri}, _budget, _url), do: URI.to_string(uri)
  defp final_url(%{url: value}, _budget, _url) when is_binary(value), do: value
  defp final_url(_response, budget, url), do: DocumentBudget.current_url(budget, url)

  defp https_uri(value) when is_binary(value) and byte_size(value) in 1..@maximum_uri_bytes do
    with true <- String.valid?(value),
         false <- String.match?(value, ~r/[\x00-\x20\x7F]/u),
         %URI{scheme: "https", host: host, userinfo: nil} = uri <- URI.parse(value),
         true <- is_binary(host) and host != "" do
      {:ok, uri}
    else
      _ -> {:error, :invalid_shared_key_document}
    end
  rescue
    _ -> {:error, :invalid_shared_key_document}
  end

  defp https_uri(_value), do: {:error, :invalid_shared_key_document}

  defp same_origin?(left, right),
    do: String.downcase(left.host) == String.downcase(right.host) and left.port == right.port

  defp timeout do
    case Config.get([:http, :document_timeout], @maximum_timeout) do
      value when is_integer(value) and value in 1..@maximum_timeout -> value
      _ -> @maximum_timeout
    end
  end
end

# end of shared_key_document.ex
