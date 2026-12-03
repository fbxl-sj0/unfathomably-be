# Unfathomably BE
# File: config_db/encryption.ex
# Purpose: Authenticate and encrypt serialized ConfigDB values at rest.
# Responsibilities: External keys, bounded envelopes and rolling key rotation.
# Does not persist master keys or protect against an authorized DBA.

defmodule Pleroma.ConfigDB.Encryption do
  alias Plug.Crypto.KeyGenerator
  alias Plug.Crypto.MessageEncryptor

  @prefix "UFCFG1:"
  @encryption_salt "unfathomably-configdb-value-v1"
  @signing_salt "unfathomably-configdb-value-sign-v1"
  # Settings are not uploads. Bound one serialized value to 8 MiB, with
  # ciphertext headroom for base64 and authentication overhead.
  @maximum_plaintext_bytes 8 * 1024 * 1024
  @maximum_ciphertext_bytes 16 * 1024 * 1024
  @maximum_previous_keys 3

  def enabled? do
    case {write_mode(), keyring()} do
      {{:ok, true}, {:ok, [_primary | _previous]}} -> true
      _ -> false
    end
  end

  def wrap(value) when is_binary(value) and byte_size(value) <= @maximum_plaintext_bytes do
    with {:ok, keys} <- keyring(), {:ok, encrypt?} <- write_mode() do
      case {encrypt?, keys} do
        {false, _keys} ->
          {:ok, value}

        {true, [primary | _previous]} ->
          {encryption_key, signing_key} = secret_pair(primary)
          {:ok, @prefix <> MessageEncryptor.encrypt(value, encryption_key, signing_key)}

        _ ->
          :error
      end
    end
  rescue
    _error -> :error
  catch
    _kind, _reason -> :error
  end

  def wrap(_value), do: :error

  def unwrap(<<"UFCFG1:", ciphertext::binary>>)
      when byte_size(ciphertext) <= @maximum_ciphertext_bytes do
    with {:ok, keys} <- keyring() do
      Enum.find_value(keys, :error, fn key ->
        {encryption_key, signing_key} = secret_pair(key)

        case MessageEncryptor.decrypt(ciphertext, encryption_key, signing_key) do
          {:ok, plaintext} when byte_size(plaintext) <= @maximum_plaintext_bytes ->
            {:ok, plaintext}

          _ ->
            false
        end
      end)
    end
  rescue
    _error -> :error
  catch
    _kind, _reason -> :error
  end

  # Never fall back to unauthenticated ETF for an unknown/oversized envelope.
  def unwrap(<<"UFCFG", _rest::binary>>), do: :error

  def unwrap(value) when is_binary(value) and byte_size(value) <= @maximum_plaintext_bytes,
    do: {:ok, value}

  def unwrap(_value), do: :error

  defp write_mode do
    case System.get_env("UNFATHOMABLY_CONFIGDB_ENCRYPT_WRITES") do
      value when value in [nil, "", "0", "false"] -> {:ok, false}
      value when value in ["1", "true"] -> {:ok, true}
      _ -> :error
    end
  end

  # The bootstrap key bypasses ConfigDB/Application configuration. Install
  # reader keys on every HA node before enabling encrypted writes.
  defp keyring do
    primary = System.get_env("UNFATHOMABLY_CONFIGDB_KEY")
    previous = System.get_env("UNFATHOMABLY_CONFIGDB_PREVIOUS_KEYS")

    cond do
      is_nil(primary) and previous in [nil, ""] ->
        {:ok, []}

      not is_binary(primary) ->
        :error

      true ->
        previous = if previous in [nil, ""], do: [], else: String.split(previous, ",")

        if length(previous) <= @maximum_previous_keys do
          [primary | previous]
          |> Enum.reduce_while({:ok, []}, fn encoded, {:ok, keys} ->
            case decode_key(encoded) do
              {:ok, key} -> {:cont, {:ok, [key | keys]}}
              :error -> {:halt, :error}
            end
          end)
          |> case do
            {:ok, keys} -> {:ok, Enum.reverse(keys)}
            :error -> :error
          end
        else
          :error
        end
    end
  end

  defp decode_key(encoded) when is_binary(encoded) and byte_size(encoded) == 43 do
    with {:ok, key} <- Base.url_decode64(encoded, padding: false),
         true <- byte_size(key) == 32,
         true <- Base.url_encode64(key, padding: false) == encoded do
      {:ok, key}
    else
      _ -> :error
    end
  end

  defp decode_key(_encoded), do: :error

  defp secret_pair(master) do
    {KeyGenerator.generate(master, @encryption_salt),
     KeyGenerator.generate(master, @signing_salt)}
  end
end

# end of config_db/encryption.ex
