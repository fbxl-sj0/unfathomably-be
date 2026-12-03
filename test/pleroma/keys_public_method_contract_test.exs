# Unfathomably BE
# File: keys_public_method_contract_test.exs
# Exercise actor-controlled public-key representation and purpose checks.
# Owns import regressions, not signature verification or live peer coverage.

defmodule Pleroma.KeysPublicMethodContractTest do
  use ExUnit.Case, async: true

  alias Pleroma.Keys

  @actor_id "https://peer.example/users/reader"
  @key_id @actor_id <> "#key"

  setup do
    {public_key, _private_key} = :crypto.generate_key(:eddsa, :ed25519)

    method = %{
      "id" => @key_id,
      "controller" => @actor_id,
      "publicKeyJwk" => %{
        "kty" => "OKP",
        "crv" => "Ed25519",
        "x" => Base.url_encode64(public_key, padding: false)
      }
    }

    %{method: method, public_key: public_key}
  end

  for {name, fields} <- [
        {"omitted purpose", %{}},
        {"signature use", %{"use" => "sig"}},
        {"legacy algorithm", %{"alg" => "EdDSA"}},
        {"fully specified algorithm", %{"alg" => "Ed25519"}},
        {"verification operation", %{"key_ops" => ["verify"]}},
        {"combined signature operations", %{"key_ops" => ["sign", "verify"]}},
        {"reverse signature operations", %{"key_ops" => ["verify", "sign"]}}
      ] do
    @fields fields
    test "accepts compatible #{name}", %{method: method, public_key: key} do
      method = Map.update!(method, "publicKeyJwk", &Map.merge(&1, @fields))
      assert Keys.ed25519_public_key_pems(actor(method)) == [Keys.ed25519_public_key_to_pem(key)]
      assert {:ok, ^key} = Keys.ed25519_assertion_key(actor(method), @key_id)
    end
  end

  for {name, fields} <- [
        {"private scalar", %{"d" => "secret"}},
        {"null private scalar", %{"d" => nil}},
        {"encryption use", %{"use" => "enc"}},
        {"null use", %{"use" => nil}},
        {"HMAC algorithm", %{"alg" => "HS256"}},
        {"wrong asymmetric algorithm", %{"alg" => "ES256"}},
        {"null algorithm", %{"alg" => nil}},
        {"sign-only operations", %{"key_ops" => ["sign"]}},
        {"mixed encryption operations", %{"key_ops" => ["verify", "encrypt"]}},
        {"duplicate operations", %{"key_ops" => ["verify", "verify"]}},
        {"empty operations", %{"key_ops" => []}},
        {"string operations", %{"key_ops" => "verify"}},
        {"null operations", %{"key_ops" => nil}},
        {"wrong curve", %{"crv" => "X25519"}},
        {"wrong key class", %{"kty" => "oct"}}
      ] do
    @fields fields
    test "rejects #{name}", %{method: method} do
      method = Map.update!(method, "publicKeyJwk", &Map.merge(&1, @fields))
      assert Keys.ed25519_public_key_pems(actor(method)) == []
      assert {:error, :invalid_assertion_key} = Keys.ed25519_assertion_key(actor(method), @key_id)
    end
  end

  for {name, fields} <- [
        {"foreign owner", %{"owner" => "https://peer.example/users/other"}},
        {"null owner", %{"owner" => nil}},
        {"foreign controller", %{"controller" => "https://peer.example/users/other"}},
        {"null controller", %{"controller" => nil, "owner" => @actor_id}},
        {"conflicting alternate ID", %{"@id" => @actor_id <> "#other"}},
        {"ambiguous encodings", %{"publicKeyMultibase" => "z6Mkambiguous"}},
        {"secret Multibase", %{"secretKeyMultibase" => "zsecret"}}
      ] do
    @fields fields
    test "rejects method with #{name}", %{method: method} do
      method = Map.merge(method, @fields)
      assert Keys.ed25519_public_key_pems(actor(method)) == []
      assert {:error, :invalid_assertion_key} = Keys.ed25519_assertion_key(actor(method), @key_id)
    end
  end

  test "retains historical owner-only public key documents", %{method: method, public_key: key} do
    method = method |> Map.delete("controller") |> Map.put("owner", @actor_id)
    document = %{"id" => @actor_id, "publicKey" => method}
    assert Keys.ed25519_public_key_pems(document) == [Keys.ed25519_public_key_to_pem(key)]
  end

  test "accepts agreeing owner, controller and alternate method ID", %{
    method: method,
    public_key: key
  } do
    method = Map.merge(method, %{"owner" => @actor_id, "@id" => @key_id})
    assert Keys.ed25519_public_key_pems(actor(method)) == [Keys.ed25519_public_key_to_pem(key)]
    assert {:ok, ^key} = Keys.ed25519_assertion_key(actor(method), @key_id)
  end

  test "preserves padded coordinate compatibility", %{method: method, public_key: key} do
    method = Map.update!(method, "publicKeyJwk", &Map.update!(&1, "x", fn x -> x <> "=" end))
    assert Keys.ed25519_public_key_pems(actor(method)) == [Keys.ed25519_public_key_to_pem(key)]
  end

  defp actor(method) do
    %{"id" => @actor_id, "assertionMethod" => [@key_id], "verificationMethod" => [method]}
  end
end

# end of keys_public_method_contract_test.exs
