# Pleroma: A lightweight social networking server
# SPDX-FileCopyrightText: 2026 Unfathomably Authors
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: message_signatures.ex
# Purpose: Parse, canonicalize and verify the supported HTTP signature subsets.
# Responsibilities: Consistent label selection, signing and signature validation.
# This module does not resolve actors or authenticate from component names alone.

defmodule Pleroma.HTTP.MessageSignatures do
  @moduledoc """
  Implements the RSA ActivityPub, Ed25519 FASP and ML-DSA-44 subsets of RFC
  9421 HTTP Message Signatures.

  The module intentionally accepts one selected signature and the components
  needed by federation requests. It does not implement symmetric MACs or
  arbitrary Structured Field component parameters.
  """

  alias Pleroma.Web.Endpoint
  alias Plug.Conn

  @algorithm "rsa-v1_5-sha256"
  @mldsa44_algorithm "ml-dsa-44"
  # C2SP profile sizes for the ML-DSA-44 public key and signature encodings.
  @mldsa44_public_key_bytes 1_312
  @mldsa44_signature_bytes 2_420
  @clock_skew div(:timer.hours(1), 1_000)
  @default_lifetime div(:timer.minutes(5), 1_000)
  @expiration_window div(:timer.hours(12), 1_000)
  @label_pattern ~r/\A[a-zA-Z*][a-zA-Z0-9_.*-]*\z/
  @component_pattern ~r/\A[@a-z0-9!#$%&'*+\-.^_|~]+\z/
  @parameter_pattern ~r/\A([a-z][a-z0-9_-]*)=("(?:\\.|[^"])*"|-?[0-9]+|[A-Za-z*][A-Za-z0-9_.*:\/-]*)(.*)\z/s
  @signature_pattern ~r/\A([a-zA-Z*][a-zA-Z0-9_.*-]*)=:([A-Za-z0-9+\/=]+):\z/

  # Native federation verifies one selected signature. Bound the surrounding
  # dictionaries before decoding or key discovery so unused members cannot
  # turn that single verification into unbounded parsing work. These limits
  # allow normal multi-signature peers without implementing gateway forwarding.
  @maximum_signature_header_bytes 16_384
  @maximum_signature_members 8
  @maximum_signature_components 32
  @maximum_signature_parameters 16

  # ---------------------------------------------------------------------------
  # Public API
  # ---------------------------------------------------------------------------

  def present?(request), do: header_values(request, "signature-input") != []

  def key_id(request) do
    with {:ok, signature} <- parse_request(request),
         key_id when is_binary(key_id) and key_id != "" <- signature.parameters["keyid"] do
      {:ok, key_id}
    else
      {:error, reason} -> {:error, reason}
      _ -> {:error, :missing_key_id}
    end
  end

  @doc """
  Returns the components of the signature selected by this verifier.

  This is parsed coverage, not authentication. Callers must first authenticate
  the same request and signer. Selecting through the same parser prevents an
  unverified dictionary member from lending coverage to the verified signature.
  """
  def selected_components(request) do
    with {:ok, signature} <- parse_request(request) do
      {:ok, signature.components}
    end
  end

  @doc """
  Checks request syntax, freshness, coverage, digest and target before discovery.

  This is not authentication. A caller must still verify the selected signature
  with an actor-controlled key; parsed components or a fresh date are not proof.
  """
  def validate_request_metadata(request) do
    with {:ok, signature} <- parse_request(request),
         :ok <- validate_parameters(signature.parameters),
         :ok <- validate_components(request, signature.components),
         :ok <- validate_body_digest(request, signature.components),
         {:ok, _base} <-
           signature_base(request, signature.components, signature.signature_parameters) do
      :ok
    else
      {:error, reason} -> {:error, reason}
      _ -> {:error, :malformed_signature}
    end
  rescue
    _ -> {:error, :malformed_signature}
  catch
    _, _ -> {:error, :malformed_signature}
  end

  def validate(request, public_key) do
    validate_result(request, public_key) == :ok
  end

  def validate_result(request, public_key) do
    with {:ok, signature} <- parse_request(request),
         :ok <- validate_parameters(signature.parameters),
         :ok <- validate_key_algorithm(signature.parameters, public_key),
         :ok <- validate_components(request, signature.components),
         :ok <- validate_body_digest(request, signature.components),
         {:ok, signature_base} <-
           signature_base(request, signature.components, signature.signature_parameters),
         true <- verify(signature_base, signature.signature, public_key) do
      :ok
    else
      false -> {:error, :invalid_signature}
      {:error, reason} -> {:error, reason}
      _ -> {:error, :invalid_signature}
    end
  rescue
    _ -> {:error, :malformed_signature}
  catch
    _, _ -> {:error, :malformed_signature}
  end

  def validate_response_result(response, public_key) do
    with {:ok, signature} <- parse_request(response),
         :ok <- validate_parameters(signature.parameters),
         :ok <- validate_key_algorithm(signature.parameters, public_key),
         :ok <- validate_response_components(signature.components),
         :ok <- validate_body_digest(response, signature.components),
         {:ok, signature_base} <-
           signature_base(response, signature.components, signature.signature_parameters),
         true <- verify(signature_base, signature.signature, public_key) do
      :ok
    else
      false -> {:error, :invalid_signature}
      {:error, reason} -> {:error, reason}
      _ -> {:error, :invalid_signature}
    end
  rescue
    _ -> {:error, :malformed_signature}
  catch
    _, _ -> {:error, :malformed_signature}
  end

  def sign(private_key, key_id, method, target_uri, headers, opts \\ [])
      when is_binary(key_id) and is_binary(target_uri) do
    created = Keyword.get(opts, :created, System.system_time(:second))

    components = request_components(headers)

    signature_parameters =
      "(" <>
        Enum.map_join(components, " ", &quoted/1) <>
        ");created=#{created};keyid=#{quoted(key_id)};alg=#{quoted(@algorithm)}"

    request = %{method: method, target_uri: target_uri, headers: headers}

    with {:ok, base} <- signature_base(request, components, signature_parameters),
         signature when is_binary(signature) <- :public_key.sign(base, :sha256, private_key) do
      {:ok,
       [
         {"Signature-Input", "sig1=#{signature_parameters}"},
         {"Signature", "sig1=:#{Base.encode64(signature)}:"}
       ]}
    else
      _ -> {:error, :signature_failed}
    end
  rescue
    _ -> {:error, :signature_failed}
  catch
    _, _ -> {:error, :signature_failed}
  end

  def sign_ed25519(private_key, key_id, method, target_uri, headers, opts \\ [])
      when is_binary(private_key) and is_binary(key_id) and is_binary(target_uri) do
    created = Keyword.get(opts, :created, System.system_time(:second))

    components = request_components(headers)

    signature_parameters =
      "(" <>
        Enum.map_join(components, " ", &quoted/1) <>
        ");created=#{created};keyid=#{quoted(key_id)};alg=#{quoted("ed25519")}"

    request = %{method: method, target_uri: target_uri, headers: headers}

    with {:ok, base} <- signature_base(request, components, signature_parameters),
         signature when is_binary(signature) <-
           :crypto.sign(:eddsa, :none, base, [private_key, :ed25519]) do
      {:ok,
       [
         {"Signature-Input", "sig1=#{signature_parameters}"},
         {"Signature", "sig1=:#{Base.encode64(signature)}:"}
       ]}
    else
      _ -> {:error, :signature_failed}
    end
  rescue
    _ -> {:error, :signature_failed}
  catch
    _, _ -> {:error, :signature_failed}
  end

  def sign_response_ed25519(private_key, key_id, status, headers, opts \\ [])
      when is_binary(private_key) and is_binary(key_id) and is_integer(status) do
    created = Keyword.get(opts, :created, System.system_time(:second))
    components = ["@status", "content-digest"]

    signature_parameters =
      "(" <>
        Enum.map_join(components, " ", &quoted/1) <>
        ");created=#{created};keyid=#{quoted(key_id)};alg=#{quoted("ed25519")}"

    response = %{status: status, headers: headers}

    with {:ok, base} <- signature_base(response, components, signature_parameters),
         signature when is_binary(signature) <-
           :crypto.sign(:eddsa, :none, base, [private_key, :ed25519]) do
      {:ok,
       [
         {"Signature-Input", "sig1=#{signature_parameters}"},
         {"Signature", "sig1=:#{Base.encode64(signature)}:"}
       ]}
    else
      _ -> {:error, :signature_failed}
    end
  rescue
    _ -> {:error, :signature_failed}
  catch
    _, _ -> {:error, :signature_failed}
  end

  def content_digest(body) when is_binary(body) do
    hash = :crypto.hash(:sha256, body)
    "sha-256=:#{Base.encode64(hash)}:"
  end

  defp request_components(headers) do
    header_components =
      headers
      |> Enum.map(fn {name, _value} -> String.downcase(to_string(name)) end)
      |> Enum.reject(&(&1 in ["signature", "signature-input"]))
      |> Enum.sort()

    Enum.uniq(["@method", "@target-uri" | header_components])
  end

  # ---------------------------------------------------------------------------
  # Signature parsing
  # ---------------------------------------------------------------------------

  defp parse_request(request) do
    with [signature_input] <- header_values(request, "signature-input"),
         [signature_header] <- header_values(request, "signature"),
         true <- bounded_signature_header?(signature_input),
         true <- bounded_signature_header?(signature_header),
         {:ok, inputs} <- parse_input_dictionary(signature_input),
         {:ok, signatures} <- parse_signature_dictionary(signature_header),
         {:ok, label} <- select_label(inputs, signatures),
         {:ok, input} <- Map.fetch(inputs, label),
         {:ok, signature} <- Map.fetch(signatures, label) do
      {:ok, Map.put(input, :signature, signature)}
    else
      _ -> {:error, :malformed_signature}
    end
  end

  defp bounded_signature_header?(value) when is_binary(value) do
    byte_size(value) <= @maximum_signature_header_bytes and String.valid?(value)
  end

  defp bounded_signature_header?(_value), do: false

  defp parse_input_dictionary(value) do
    with {:ok, members} <- split_dictionary(value) do
      reduce_dictionary(members, &parse_input_member/1)
    end
  end

  defp parse_signature_dictionary(value) do
    with {:ok, members} <- split_dictionary(value) do
      reduce_dictionary(members, &parse_signature_member/1)
    end
  end

  defp reduce_dictionary(members, parser) do
    if length(members) <= @maximum_signature_members do
      Enum.reduce_while(members, {:ok, %{}}, fn member, {:ok, acc} ->
        with {:ok, {label, value}} <- parser.(member),
             false <- Map.has_key?(acc, label) do
          {:cont, {:ok, Map.put(acc, label, value)}}
        else
          _ -> {:halt, {:error, :malformed_dictionary}}
        end
      end)
    else
      {:error, :too_many_signatures}
    end
  end

  defp parse_input_member(member) do
    with [label, value] <- String.split(member, "=", parts: 2),
         label <- String.trim(label),
         true <- Regex.match?(@label_pattern, label),
         value <- String.trim(value),
         true <- String.starts_with?(value, "("),
         {closing_offset, 1} <- :binary.match(value, ")"),
         inner <- binary_part(value, 1, closing_offset - 1),
         parameters_text <-
           binary_part(value, closing_offset + 1, byte_size(value) - closing_offset - 1),
         {:ok, components} <- parse_components(inner),
         {:ok, parameters} <- parse_parameters(parameters_text) do
      {:ok,
       {label,
        %{
          components: components,
          parameters: parameters,
          signature_parameters: value
        }}}
    else
      _ -> {:error, :malformed_signature_input}
    end
  end

  defp parse_components(inner) do
    matches = Regex.scan(~r/"([^"]+)"/, inner, capture: :all_but_first)
    components = List.flatten(matches)

    canonical = Enum.map_join(components, " ", &quoted/1)

    if components != [] and length(components) <= @maximum_signature_components and
         canonical == inner and
         Enum.all?(components, &Regex.match?(@component_pattern, &1)) do
      {:ok, components}
    else
      {:error, :unsupported_components}
    end
  end

  defp parse_parameters(text), do: parse_parameters(text, %{})

  defp parse_parameters("", parameters), do: {:ok, parameters}

  defp parse_parameters(";" <> text, parameters) do
    case map_size(parameters) < @maximum_signature_parameters and
           Regex.run(@parameter_pattern, text, capture: :all_but_first) do
      [name, raw_value, remaining] ->
        with false <- Map.has_key?(parameters, name),
             {:ok, value} <- parse_parameter_value(raw_value) do
          parse_parameters(remaining, Map.put(parameters, name, value))
        else
          _ -> {:error, :duplicate_parameter}
        end

      _ ->
        {:error, :malformed_parameter}
    end
  end

  defp parse_parameters(_, _), do: {:error, :malformed_parameter}

  defp parse_parameter_value("\"" <> _ = raw_value) do
    if String.ends_with?(raw_value, "\"") do
      raw_value
      |> binary_part(1, byte_size(raw_value) - 2)
      |> unescape_string([])
    else
      {:error, :malformed_string}
    end
  end

  defp parse_parameter_value(raw_value) do
    case Integer.parse(raw_value) do
      {value, ""} -> {:ok, value}
      _ -> {:ok, raw_value}
    end
  end

  defp unescape_string(<<>>, acc),
    do: {:ok, acc |> Enum.reverse() |> IO.iodata_to_binary()}

  defp unescape_string(<<?\\, char, rest::binary>>, acc) when char in [?", ?\\],
    do: unescape_string(rest, [<<char>> | acc])

  defp unescape_string(<<?\\, _char, _rest::binary>>, _acc),
    do: {:error, :malformed_escape}

  defp unescape_string(<<char, rest::binary>>, acc),
    do: unescape_string(rest, [<<char>> | acc])

  defp parse_signature_member(member) do
    case Regex.run(@signature_pattern, String.trim(member), capture: :all_but_first) do
      [label, encoded_signature] ->
        case Base.decode64(encoded_signature) do
          {:ok, signature} -> {:ok, {label, signature}}
          :error -> {:error, :invalid_base64}
        end

      _ ->
        {:error, :malformed_signature}
    end
  end

  defp select_label(inputs, signatures) do
    common_labels =
      inputs
      |> Map.keys()
      |> Enum.filter(&Map.has_key?(signatures, &1))

    cond do
      "sig1" in common_labels -> {:ok, "sig1"}
      length(common_labels) == 1 -> {:ok, hd(common_labels)}
      true -> {:error, :ambiguous_signature}
    end
  end

  # ---------------------------------------------------------------------------
  # Validation and canonicalization
  # ---------------------------------------------------------------------------

  # Check the creation-time type before deriving an expiry. Malformed wire
  # parameters should follow the normal validation path, not raise arithmetic.
  defp signature_expiry(created, expires) when is_integer(created) do
    case expires do
      value when is_integer(value) -> min(value, created + @expiration_window)
      nil -> created + @default_lifetime
      _ -> nil
    end
  end

  defp signature_expiry(_, _), do: nil

  defp validate_parameters(parameters) do
    created = parameters["created"]
    expires = parameters["expires"]
    algorithm = parameters["alg"]
    now = System.system_time(:second)

    effective_expires = signature_expiry(created, expires)

    cond do
      not is_binary(parameters["keyid"]) or parameters["keyid"] == "" ->
        {:error, :missing_key_id}

      not is_integer(created) ->
        {:error, :missing_created}

      algorithm not in [nil, @algorithm, "rsa-sha256", "ed25519", @mldsa44_algorithm] ->
        {:error, :unsupported_algorithm}

      created > now + @clock_skew ->
        {:error, :created_in_future}

      not is_integer(effective_expires) or now > effective_expires + @clock_skew ->
        {:error, :expired}

      true ->
        :ok
    end
  end

  defp validate_components(request, components) do
    method = request_method(request)

    cond do
      length(components) != MapSet.size(MapSet.new(components)) ->
        {:error, :duplicate_component}

      "@method" not in components or "@target-uri" not in components ->
        {:error, :missing_required_component}

      method in ["POST", "PUT", "PATCH"] and "content-digest" not in components ->
        {:error, :missing_content_digest}

      true ->
        :ok
    end
  end

  defp validate_response_components(components) do
    cond do
      length(components) != MapSet.size(MapSet.new(components)) ->
        {:error, :duplicate_component}

      "@status" not in components ->
        {:error, :missing_required_component}

      "content-digest" not in components ->
        {:error, :missing_content_digest}

      true ->
        :ok
    end
  end

  defp validate_body_digest(request, components) do
    if "content-digest" in components do
      case request do
        %{assigns: %{content_digest_valid: true}} -> :ok
        %{assigns: %{content_digest_valid: false}} -> {:error, :invalid_content_digest}
        _ -> validate_content_digest_header(request)
      end
    else
      :ok
    end
  end

  defp validate_content_digest_header(request) do
    case header_values(request, "content-digest") do
      [value] -> validate_content_digest_request(request, value)
      _ -> {:error, :invalid_content_digest}
    end
  end

  defp validate_content_digest_request(%{body: body}, value) when is_binary(body) do
    if value == content_digest(body),
      do: :ok,
      else: {:error, :invalid_content_digest}
  end

  defp validate_content_digest_request(_request, value) do
    validate_content_digest_value(value)
  end

  defp validate_content_digest_value(value) do
    case Regex.run(~r/\Asha-256=:([A-Za-z0-9+\/=]+):\z/, value, capture: :all_but_first) do
      [encoded] ->
        case Base.decode64(encoded) do
          {:ok, digest} when byte_size(digest) == 32 -> :ok
          _ -> {:error, :invalid_content_digest}
        end

      _ ->
        {:error, :invalid_content_digest}
    end
  end

  defp signature_base(request, components, signature_parameters) do
    with {:ok, lines} <- signature_lines(request, components) do
      base =
        lines
        |> Enum.reverse()
        |> Kernel.++([quoted("@signature-params") <> ": " <> signature_parameters])
        |> Enum.join("\n")

      {:ok, base}
    end
  end

  defp signature_lines(request, components) do
    Enum.reduce_while(components, {:ok, []}, fn component, {:ok, acc} ->
      case component_value(request, component) do
        {:ok, value} -> {:cont, {:ok, [quoted(component) <> ": " <> value | acc]}}
        error -> {:halt, error}
      end
    end)
  end

  defp component_value(request, "@method"), do: {:ok, request_method(request)}
  defp component_value(request, "@target-uri"), do: target_uri(request)

  defp component_value(request, "@authority") do
    # RFC 9421 section 2.2.3 derives authority from the same request target as
    # @target-uri, not a client-supplied field named "@authority". Normalize
    # DNS case/default ports while retaining IPv6 brackets and explicit ports.
    with {:ok, target} <- target_uri(request),
         %URI{scheme: scheme, authority: authority, host: host, port: port, userinfo: nil} <-
           URI.parse(target),
         true <- is_binary(scheme) and is_binary(authority) and is_binary(host),
         scheme <- String.downcase(scheme),
         true <- scheme in ["http", "https"] and valid_authority?(scheme, authority) do
      host = String.downcase(host)
      host = if String.contains?(host, ":"), do: "[" <> host <> "]", else: host
      port = if port == URI.default_port(scheme), do: "", else: ":" <> Integer.to_string(port)
      {:ok, host <> port}
    else
      _ -> {:error, :invalid_target_uri}
    end
  end

  defp component_value(%{status: status}, "@status") when is_integer(status),
    do: {:ok, Integer.to_string(status)}

  defp component_value(request, component) do
    case header_values(request, component) do
      [] -> {:error, :missing_component}
      values -> {:ok, Enum.join(values, ", ")}
    end
  end

  # An explicit algorithm is covered by the signature and must agree with the
  # key actually used. Inferring the primitive from the key is safe for omitted
  # labels, but must not authenticate an RSA signature advertised as Ed25519.
  defp validate_key_algorithm(parameters, {:RSAPublicKey, _, _}) do
    if parameters["alg"] in [nil, @algorithm, "rsa-sha256"],
      do: :ok,
      else: {:error, :algorithm_key_mismatch}
  end

  defp validate_key_algorithm(parameters, {:ed25519, public_key})
       when is_binary(public_key) and byte_size(public_key) == 32 do
    if parameters["alg"] in [nil, "ed25519"],
      do: :ok,
      else: {:error, :algorithm_key_mismatch}
  end

  # The C2SP profile requires the complete label, bound to the exact ML-DSA-44
  # key encoding. Other algorithm spellings must not select this verifier.
  defp validate_key_algorithm(%{"alg" => @mldsa44_algorithm}, {:mldsa44, public_key})
       when is_binary(public_key) and byte_size(public_key) == @mldsa44_public_key_bytes,
       do: :ok

  defp validate_key_algorithm(_parameters, _public_key), do: {:error, :invalid_public_key}

  defp verify(base, signature, {:RSAPublicKey, _, _} = public_key) do
    :public_key.verify(base, :sha256, signature, public_key)
  end

  defp verify(base, signature, {:ed25519, public_key})
       when is_binary(public_key) and byte_size(public_key) == 32 do
    :crypto.verify(:eddsa, :none, base, signature, [public_key, :ed25519])
  end

  defp verify(base, signature, {:mldsa44, public_key})
       when is_binary(public_key) and byte_size(public_key) == @mldsa44_public_key_bytes and
              byte_size(signature) == @mldsa44_signature_bytes do
    :crypto.verify(:mldsa44, :none, base, signature, public_key)
  end

  defp verify(_base, _signature, _public_key), do: false

  # ---------------------------------------------------------------------------
  # Request access helpers
  # ---------------------------------------------------------------------------

  defp request_method(%{method: method}) when is_atom(method),
    do: method |> Atom.to_string() |> String.upcase()

  defp request_method(%{method: method}) when is_binary(method), do: String.upcase(method)
  defp request_method(_), do: ""

  defp target_uri(%{target_uri: target_uri}) when is_binary(target_uri),
    do: {:ok, target_uri}

  defp target_uri(%Conn{} = conn) do
    with [authority] <- header_values(conn, "host"),
         scheme when scheme in ["http", "https"] <- endpoint_scheme(),
         true <- valid_authority?(scheme, authority) do
      path = if conn.request_path in [nil, ""], do: "/", else: conn.request_path
      query = if conn.query_string in [nil, ""], do: "", else: "?" <> conn.query_string
      {:ok, scheme <> "://" <> authority <> path <> query}
    else
      _ -> {:error, :invalid_target_uri}
    end
  end

  defp target_uri(_), do: {:error, :invalid_target_uri}

  defp endpoint_scheme do
    Endpoint.url()
    |> URI.parse()
    |> Map.get(:scheme)
  rescue
    URI.Error -> nil
  end

  defp valid_authority?(scheme, authority) do
    # A DNS host (253 bytes), IPv6 literal and port all fit comfortably in this
    # allowance. Userinfo and URL delimiters are never part of HTTP authority.
    with true <- byte_size(authority) <= 512 and String.valid?(authority),
         false <- Regex.match?(~r/[\x00-\x20\x7F\/\\?#@]/, authority),
         %URI{host: host, port: port, userinfo: nil, query: nil, fragment: nil, path: path} <-
           URI.parse(scheme <> "://" <> authority),
         true <- is_binary(host) and host != "" and path in [nil, ""],
         true <- is_integer(port) and port > 0 and port <= 65_535 do
      true
    else
      _ -> false
    end
  rescue
    URI.Error -> false
    ArgumentError -> false
  end

  defp header_values(%Conn{} = conn, name), do: Conn.get_req_header(conn, name)

  defp header_values(%{req_headers: headers}, name) when is_list(headers) do
    headers
    |> Enum.flat_map(fn
      {key, value} when is_binary(key) and is_binary(value) ->
        if String.downcase(key) == name, do: [value], else: []

      _ ->
        []
    end)
  end

  defp header_values(%{headers: headers}, name) when is_map(headers) do
    headers
    |> Enum.flat_map(fn {key, value} ->
      if key |> to_string() |> String.downcase() == name do
        value |> List.wrap() |> Enum.map(&to_string/1)
      else
        []
      end
    end)
  end

  defp header_values(%{headers: headers}, name) when is_list(headers) do
    headers
    |> Enum.flat_map(fn
      {key, value} when is_binary(key) and is_binary(value) ->
        if String.downcase(key) == name, do: [value], else: []

      _ ->
        []
    end)
  end

  defp header_values(_, _), do: []

  defp quoted(value) do
    escaped =
      value
      |> String.replace("\\", "\\\\")
      |> String.replace("\"", "\\\"")

    "\"" <> escaped <> "\""
  end

  @doc """
  Builds bounded, independent request projections for inbox authentication.

  Each projection retains exactly one matching Signature-Input/Signature pair.
  The existing single-signature parser still validates that member's metadata,
  digest binding and cryptography. Unmatched members cannot supply credentials.
  Keep sig1's established preference, then try the other labels in wire order.
  Low-level key and component accessors retain their single-selection contract.
  """
  @spec verification_candidates(map()) :: {:ok, [map()]} | {:error, :malformed_signature}
  def verification_candidates(%{req_headers: headers} = conn) when is_list(headers) do
    with [input] <- header_values(conn, "signature-input"),
         [signature] <- header_values(conn, "signature"),
         {:ok, inputs} <- candidate_dictionary(input),
         {:ok, signatures} <- candidate_dictionary(signature),
         signature_map = Map.new(signatures),
         [_ | _] = pairs <-
           Enum.filter(inputs, fn {label, _} -> Map.has_key?(signature_map, label) end) do
      remaining =
        Enum.reject(headers, fn
          {name, _value} -> name in ["signature-input", "signature"]
          _ -> false
        end)

      candidates =
        pairs
        |> Enum.sort_by(fn {label, _value} -> if label == "sig1", do: 0, else: 1 end)
        |> Enum.map(fn {label, value} ->
          %{
            conn
            | req_headers: [
                {"signature-input", label <> "=" <> value},
                {"signature", label <> "=" <> Map.fetch!(signature_map, label)}
                | remaining
              ]
          }
        end)

      {:ok, candidates}
    else
      _ -> {:error, :malformed_signature}
    end
  end

  def verification_candidates(_conn), do: {:error, :malformed_signature}

  defp candidate_dictionary(value) when is_binary(value) and byte_size(value) <= 16_384 do
    # Match the existing parser's 16 KiB header and eight-member ceilings before
    # any key discovery. Unknown and unmatched labels still consume this budget.
    with true <- String.valid?(value),
         {:ok, members} <- split_dictionary(value),
         true <- length(members) <= 8 do
      Enum.reduce_while(members, {:ok, []}, fn member, {:ok, pairs} ->
        case String.split(member, "=", parts: 2) do
          [label, parameters] ->
            label = String.trim(label)

            if Regex.match?(~r/\A[a-z*][a-z0-9_.*-]*\z/, label) and
                 not Enum.any?(pairs, fn {name, _value} -> name == label end) do
              {:cont, {:ok, pairs ++ [{label, String.trim(parameters)}]}}
            else
              {:halt, {:error, :malformed_signature}}
            end

          _ ->
            {:halt, {:error, :malformed_signature}}
        end
      end)
    else
      _ -> {:error, :malformed_signature}
    end
  end

  defp candidate_dictionary(_value), do: {:error, :malformed_signature}

  # Structured Field dictionaries can contain commas inside strings and inner
  # lists. Splitting only at top-level commas avoids label confusion.
  defp split_dictionary(value) when is_binary(value) do
    do_split_dictionary(value, [], [], false, false, 0)
  end

  defp split_dictionary(_), do: {:error, :malformed_dictionary}

  defp do_split_dictionary(<<>>, current, parts, false, false, 0) do
    append_dictionary_member(current, parts)
  end

  defp do_split_dictionary(<<>>, _current, _parts, _quoted, _escaped, _depth),
    do: {:error, :malformed_dictionary}

  # Escaped and quoted characters stay inside their current member. Only an
  # unquoted comma outside inner lists separates Structured Field members.
  defp do_split_dictionary(<<char, rest::binary>>, current, parts, quoted, true, depth) do
    do_split_dictionary(rest, [<<char>> | current], parts, quoted, false, depth)
  end

  defp do_split_dictionary(<<?\\, rest::binary>>, current, parts, true, false, depth) do
    do_split_dictionary(rest, [<<?\\>> | current], parts, true, true, depth)
  end

  defp do_split_dictionary(<<?", rest::binary>>, current, parts, quoted, false, depth) do
    do_split_dictionary(rest, [<<?">> | current], parts, not quoted, false, depth)
  end

  defp do_split_dictionary(<<?(, rest::binary>>, current, parts, false, false, depth) do
    do_split_dictionary(rest, [<<?(>> | current], parts, false, false, depth + 1)
  end

  defp do_split_dictionary(<<?), rest::binary>>, current, parts, false, false, depth)
       when depth > 0 do
    do_split_dictionary(rest, [<<?)>> | current], parts, false, false, depth - 1)
  end

  defp do_split_dictionary(<<?), _rest::binary>>, _current, _parts, false, false, _depth),
    do: {:error, :malformed_dictionary}

  defp do_split_dictionary(<<?,, rest::binary>>, current, parts, false, false, 0) do
    with {:ok, parts} <- append_dictionary_member(current, parts) do
      do_split_dictionary(rest, [], Enum.reverse(parts), false, false, 0)
    end
  end

  defp do_split_dictionary(<<char, rest::binary>>, current, parts, quoted, false, depth) do
    do_split_dictionary(rest, [<<char>> | current], parts, quoted, false, depth)
  end

  defp append_dictionary_member(current, parts) do
    member =
      current
      |> Enum.reverse()
      |> IO.iodata_to_binary()
      |> String.trim()

    if member == "" do
      {:error, :empty_dictionary_member}
    else
      {:ok, Enum.reverse([member | parts])}
    end
  end
end

# end of message_signatures.ex
