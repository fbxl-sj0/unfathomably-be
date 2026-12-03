# Unfathomably BE
# File: config_db/encryption_contract_test.exs
# Purpose: Qualify external-key encryption and legacy SQL compatibility.
# Responsibilities: Reader-first HA activation, rotation, bounds and atomic rewrites.
# Does not generate or modify production keys.

defmodule Pleroma.ConfigDB.EncryptionContractTest do
  use Pleroma.DataCase, async: false
  alias Pleroma.ConfigDB
  alias Pleroma.ConfigDB.Encryption
  alias Pleroma.EctoType.Config.BinaryValue
  alias Pleroma.Repo

  @variables ~w(UNFATHOMABLY_CONFIGDB_KEY UNFATHOMABLY_CONFIGDB_PREVIOUS_KEYS UNFATHOMABLY_CONFIGDB_ENCRYPT_WRITES)
  @first_key Base.url_encode64(:binary.copy(<<1>>, 32), padding: false)
  @second_key Base.url_encode64(:binary.copy(<<2>>, 32), padding: false)
  @value [api_key: "do-not-persist-plaintext", nested: %{enabled: true, module: Pleroma.ConfigDB}]

  setup do
    previous = Map.new(@variables, &{&1, System.get_env(&1)})
    Enum.each(@variables, &System.delete_env/1)

    on_exit(fn ->
      Enum.each(previous, fn
        {name, nil} -> System.delete_env(name)
        {name, value} -> System.put_env(name, value)
      end)
    end)

    :ok
  end

  defp enable(key \\ @first_key) do
    System.put_env("UNFATHOMABLY_CONFIGDB_KEY", key)
    System.put_env("UNFATHOMABLY_CONFIGDB_ENCRYPT_WRITES", "true")
  end

  defp stored(config) do
    %{rows: [[value]]} = Repo.query!("SELECT value FROM config WHERE id = $1", [config.id])
    value
  end

  test "unconfigured installations retain legacy term storage" do
    assert {:ok, binary} = BinaryValue.dump(@value)
    assert binary == :erlang.term_to_binary(@value)
    assert BinaryValue.load(binary) == {:ok, @value}
  end

  test "active encrypted values round-trip without the secret in ciphertext" do
    enable()
    assert {:ok, <<"UFCFG1:", _::binary>> = ciphertext} = BinaryValue.dump(@value)
    assert :binary.match(ciphertext, "do-not-persist-plaintext") == :nomatch
    assert BinaryValue.load(ciphertext) == {:ok, @value}
  end

  test "the same value receives independent ciphertexts" do
    enable()
    assert {:ok, first} = BinaryValue.dump(@value)
    assert {:ok, second} = BinaryValue.dump(@value)
    refute first == second
  end

  test "the Ecto field encrypts the actual SQL bytea value" do
    enable()

    config =
      Repo.insert!(%ConfigDB{group: :pleroma, key: :native_encryption_contract, value: @value})

    assert <<"UFCFG1:", _::binary>> = stored(config)
    assert Repo.get!(ConfigDB, config.id).value == @value
  end

  test "legacy rows remain readable after key installation" do
    binary = :erlang.term_to_binary(@value)
    enable()
    assert BinaryValue.load(binary) == {:ok, @value}
  end

  test "reader-first key installation does not enable encrypted writes" do
    System.put_env("UNFATHOMABLY_CONFIGDB_KEY", @first_key)
    assert {:ok, binary} = BinaryValue.dump(@value)
    assert binary == :erlang.term_to_binary(@value)
    System.put_env("UNFATHOMABLY_CONFIGDB_ENCRYPT_WRITES", "true")
    assert {:ok, ciphertext} = BinaryValue.dump(@value)
    System.delete_env("UNFATHOMABLY_CONFIGDB_ENCRYPT_WRITES")
    assert BinaryValue.load(ciphertext) == {:ok, @value}
  end

  test "ciphertext requires the external key" do
    enable()
    assert {:ok, ciphertext} = BinaryValue.dump(@value)
    System.delete_env("UNFATHOMABLY_CONFIGDB_KEY")
    assert BinaryValue.load(ciphertext) == :error
  end

  test "a wrong key cannot authenticate ciphertext" do
    enable()
    assert {:ok, ciphertext} = BinaryValue.dump(@value)
    enable(@second_key)
    assert BinaryValue.load(ciphertext) == :error
  end

  test "tampered ciphertext does not fall back to a legacy decoder" do
    enable()
    assert {:ok, ciphertext} = BinaryValue.dump(@value)
    assert BinaryValue.load(ciphertext <> "tampered") == :error
  end

  test "a bounded previous-key ring supports rotation" do
    enable()
    assert {:ok, old} = BinaryValue.dump(@value)
    enable(@second_key)
    System.put_env("UNFATHOMABLY_CONFIGDB_PREVIOUS_KEYS", @first_key)
    assert BinaryValue.load(old) == {:ok, @value}
    assert {:ok, new} = BinaryValue.dump(@value)
    System.delete_env("UNFATHOMABLY_CONFIGDB_PREVIOUS_KEYS")
    assert BinaryValue.load(new) == {:ok, @value}
    assert BinaryValue.load(old) == :error
  end

  test "malformed keys never fall back to plaintext writes" do
    for key <- ["", "weak", @first_key <> "=", String.duplicate("x", 44)] do
      enable(key)
      assert BinaryValue.dump(@value) == :error
    end
  end

  test "invalid or oversized previous-key rings fail closed" do
    enable()

    for previous <- [@second_key <> ",", "bad", Enum.join(List.duplicate(@second_key, 4), ",")] do
      System.put_env("UNFATHOMABLY_CONFIGDB_PREVIOUS_KEYS", previous)
      assert BinaryValue.dump(@value) == :error
    end
  end

  test "encrypted writes require a key and a recognized flag" do
    System.put_env("UNFATHOMABLY_CONFIGDB_ENCRYPT_WRITES", "true")
    assert BinaryValue.dump(@value) == :error
    System.put_env("UNFATHOMABLY_CONFIGDB_KEY", @first_key)
    System.put_env("UNFATHOMABLY_CONFIGDB_ENCRYPT_WRITES", "typo")
    assert BinaryValue.dump(@value) == :error
  end

  test "unknown envelope versions cannot become legacy terms" do
    assert BinaryValue.load("UFCFG2:untrusted") == :error
  end

  test "oversized serialized values are rejected before encryption" do
    assert Encryption.wrap(:binary.copy(<<0>>, 8 * 1024 * 1024 + 1)) == :error
  end

  test "invalid authenticated term data returns a type error" do
    enable()
    assert {:ok, ciphertext} = Encryption.wrap(<<0, 1, 2>>)
    assert BinaryValue.load(ciphertext) == :error
  end

  test "compressed expansion is bounded before decoding" do
    enable()
    bomb = <<131, 80, 8 * 1024 * 1024 + 1::unsigned-big-32, 0>>
    assert {:ok, ciphertext} = Encryption.wrap(bomb)
    assert BinaryValue.load(ciphertext) == :error
  end

  test "a rewrite encrypts SQL rows without changing logical settings" do
    first = Repo.insert!(%ConfigDB{group: :pleroma, key: :native_encryption_first, value: @value})

    second =
      Repo.insert!(%ConfigDB{
        group: :pleroma,
        key: :native_encryption_second,
        value: [enabled: true]
      })

    assert stored(first) == :erlang.term_to_binary(@value)
    enable()
    assert {:ok, count} = ConfigDB.reencrypt_values()
    assert count >= 2
    assert <<"UFCFG1:", _::binary>> = stored(first)
    assert <<"UFCFG1:", _::binary>> = stored(second)
    assert Repo.get!(ConfigDB, first.id).value == @value
    assert Repo.get!(ConfigDB, second.id).value == [enabled: true]
  end

  test "reader-only configuration cannot rewrite SQL values" do
    config =
      Repo.insert!(%ConfigDB{group: :pleroma, key: :native_encryption_reader, value: @value})

    original = stored(config)
    System.put_env("UNFATHOMABLY_CONFIGDB_KEY", @first_key)
    assert ConfigDB.reencrypt_values() == {:error, :config_encryption_not_enabled}
    assert stored(config) == original
  end

  test "a failed rewrite rolls back preceding row updates" do
    first =
      Repo.insert!(%ConfigDB{group: :pleroma, key: :native_encryption_rollback, value: @value})

    second =
      Repo.insert!(%ConfigDB{
        group: :pleroma,
        key: :native_encryption_corrupt,
        value: [enabled: true]
      })

    Repo.query!("UPDATE config SET value = $1 WHERE id = $2", [<<0, 1>>, second.id])
    original = stored(first)
    enable()
    assert_raise ArgumentError, fn -> ConfigDB.reencrypt_values() end
    assert stored(first) == original
  end
end

# end of config_db/encryption_contract_test.exs
