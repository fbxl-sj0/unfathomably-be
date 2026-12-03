# Unfathomably BE
# File: atproto/oauth/token.ex
# Validate OAuth token response types, bounds, scopes and optional DID binding.
# Owns pure response validation, not HTTP, persistence, diagnostics or key use.

defmodule Pleroma.ATProto.OAuth.Token do
  @moduledoc "Pure validation of DPoP-bound OAuth token responses."

  # Match the encrypted-session store and persisted OAuth request limits.
  @maximum_token_bytes 16_384
  @maximum_scope_bytes 4_096
  @maximum_subject_bytes 2_048

  @spec validate(term(), term(), term()) :: :ok | {:error, atom()}
  def validate(token, requested_scope, expected_subject \\ nil)

  def validate(token, requested_scope, expected_subject) when is_map(token) do
    cond do
      not dpop_type?(token["token_type"]) -> {:error, :invalid_token_type}
      not valid_tokens?(token) -> {:error, :invalid_token_fields}
      not granted_scope?(token["scope"], requested_scope) -> {:error, :insufficient_scope}
      true -> validate_subject(token["sub"], expected_subject)
    end
  end

  def validate(_token, _scope, _subject), do: {:error, :invalid_token_fields}

  defp dpop_type?(value) when is_binary(value) and byte_size(value) == 4,
    do: String.valid?(value) and String.downcase(value) == "dpop"

  defp dpop_type?(_value), do: false

  defp valid_tokens?(token) do
    valid_text?(token["access_token"], @maximum_token_bytes) and
      valid_text?(token["refresh_token"], @maximum_token_bytes)
  end

  defp valid_text?(value, maximum) when is_binary(value) do
    byte_size(value) in 1..maximum and String.valid?(value) and
      not String.contains?(value, [<<0>>, "\r", "\n"])
  end

  defp valid_text?(_value, _maximum), do: false

  defp granted_scope?(granted, requested) do
    if valid_text?(granted, @maximum_scope_bytes) and
         valid_text?(requested, @maximum_scope_bytes) do
      requested = requested |> String.split() |> MapSet.new()

      MapSet.size(requested) > 0 and
        MapSet.subset?(requested, granted |> String.split() |> MapSet.new())
    else
      false
    end
  end

  # Refresh responses may omit sub, but a supplied subject must be well formed.
  # Authorization-code responses must match the DID bound to callback state.
  defp validate_subject(nil, nil), do: :ok
  defp validate_subject(nil, _expected), do: {:error, :missing_subject}

  defp validate_subject(subject, expected) do
    cond do
      not valid_text?(subject, @maximum_subject_bytes) -> {:error, :invalid_subject}
      is_nil(expected) or subject == expected -> :ok
      true -> {:error, :subject_mismatch}
    end
  end
end

# end of atproto/oauth/token.ex
