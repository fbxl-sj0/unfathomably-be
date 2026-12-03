# Unfathomably provider_state.ex
# Purpose: Validate native client context separately from a provider's CSRF nonce.
# Owns bounded state encoding/types, not identity verification or client secrets.
defmodule Pleroma.Web.OAuth.ProviderState do
  alias Pleroma.Web.OAuth.Scopes

  @fields ~w(client_id redirect_uri scope scopes state)
  # Native context is stored in the signed session alongside ordinary login
  # state. Bound it below a browser cookie's limit rather than storing wire data.
  @maximum_context_bytes 2_048
  @maximum_legacy_state_bytes 16_384

  def prepare(attributes) when is_map(attributes) do
    with {:ok, _} <- validate(attributes),
         scope = attributes |> Scopes.fetch_scopes([]) |> Scopes.to_string(),
         context =
           attributes |> Map.take(@fields) |> Map.delete("scopes") |> Map.put("scope", scope),
         {:ok, state} <- Jason.encode(context),
         true <- byte_size(state) <= @maximum_context_bytes,
         parameters =
           attributes
           |> Map.drop(~w(scope scopes client_id redirect_uri))
           |> Map.put("state", state),
         true <- Enum.all?(parameters, fn {_key, value} -> scalar_parameter?(value) end) do
      {:ok, parameters}
    else
      _ -> {:error, :invalid_provider_state}
    end
  end

  def prepare(_attributes), do: {:error, :invalid_provider_state}

  def decode(parameters) when is_map(parameters) do
    with {:ok, expanded} <- expand(parameters), do: validate(expanded)
  end

  def decode(_parameters), do: {:error, :invalid_provider_state}

  def callback_parameters(parameters, context) when is_map(parameters) and is_map(context) do
    # Once bound to the provider nonce, only the signed native context owns
    # grant parameters. Do not carry provider codes or wire overrides onward.
    context |> Map.take(@fields) |> validate()
  end

  def callback_parameters(parameters, _context), do: decode(parameters)

  def request_context(parameters) do
    with {:ok, decoded} <- decode(parameters),
         %{"client_id" => client, "redirect_uri" => redirect}
         when is_binary(client) and is_binary(redirect) <- decoded,
         context = Map.take(decoded, @fields),
         {:ok, encoded} <- Jason.encode(context),
         true <- byte_size(encoded) <= @maximum_context_bytes do
      {:ok, context}
    else
      %{} -> :none
      _ -> {:error, :invalid_provider_state}
    end
  end

  def validate(parameters) when is_map(parameters) do
    if valid_optional_text?(parameters, "client_id", 1_024) and
         valid_optional_text?(parameters, "redirect_uri", 8_192) and
         valid_client_state?(Map.get(parameters, "state")) and
         valid_scope?(Map.get(parameters, "scope")) and
         valid_scope?(Map.get(parameters, "scopes")) do
      {:ok, parameters}
    else
      {:error, :invalid_provider_state}
    end
  end

  def validate(_parameters), do: {:error, :invalid_provider_state}

  defp expand(%{"state" => state} = parameters)
       when is_binary(state) and byte_size(state) <= @maximum_legacy_state_bytes do
    if String.valid?(state) do
      case Jason.decode(state) do
        {:ok, context} when is_map(context) ->
          {:ok, Map.merge(Map.delete(parameters, "state"), Map.take(context, @fields))}

        _ ->
          {:ok, parameters}
      end
    else
      {:error, :invalid_provider_state}
    end
  end

  defp expand(%{"state" => nil} = parameters), do: {:ok, parameters}
  defp expand(%{"state" => _invalid}), do: {:error, :invalid_provider_state}
  defp expand(parameters), do: {:ok, parameters}

  defp valid_optional_text?(parameters, key, maximum) do
    not Map.has_key?(parameters, key) or text?(parameters[key], maximum)
  end

  defp text?(value, maximum) do
    is_binary(value) and byte_size(value) <= maximum and String.valid?(value) and
      not Regex.match?(~r/[\x00-\x1F\x7F]/u, value)
  end

  # Client state is opaque data, not a URL/header. Preserve valid UTF-8 exactly;
  # the existing authorization redirect encodes it rather than interpreting it.
  defp valid_client_state?(nil), do: true

  defp valid_client_state?(value),
    do:
      is_binary(value) and byte_size(value) <= @maximum_legacy_state_bytes and
        String.valid?(value)

  defp valid_scope?(nil), do: true
  defp valid_scope?(value) when is_binary(value), do: text?(value, 4_096)

  defp valid_scope?(values) when is_list(values),
    do: length(values) <= 64 and Enum.all?(values, &(&1 == nil or text?(&1, 256)))

  defp valid_scope?(_value), do: false

  defp scalar_parameter?(value),
    do:
      is_nil(value) or is_integer(value) or is_boolean(value) or
        (is_binary(value) and byte_size(value) <= @maximum_legacy_state_bytes and
           String.valid?(value))
end

# end of provider_state.ex
