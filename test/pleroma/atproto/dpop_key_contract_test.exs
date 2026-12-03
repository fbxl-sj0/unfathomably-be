# Unfathomably BE
# ----------------
# File: atproto/dpop_key_contract_test.exs
# Purpose: Exercise the persisted OAuth DPoP key and public proof boundary.
# Responsibilities: Validate P-256 shape, key-pair consistency, key purpose,
# proof claims, and rejection before HTTP delivery.
# This file does not discover servers, authorize users, or store OAuth tokens.

defmodule Pleroma.ATProto.DPoPKeyContractTest do
  use ExUnit.Case, async: false

  import Mock

  alias Pleroma.ATProto.DPoP
  alias Pleroma.HTTP

  @url "https://pds.example/xrpc/app.bsky.feed.post?cursor=private#fragment"
  @p256_order 0xFFFFFFFF_00000000_FFFFFFFF_FFFFFFFF_BCE6FAAD_A7179E84_F3B9CAC2_FC632551

  test "generated session keys round-trip through proof signing" do
    assert {:ok, encoded_key} = DPoP.generate_key()
    assert {:ok, compact} = DPoP.proof(:get, @url, encoded_key)
    assert {true, _claims, _header} = verify_proof(compact)
  end

  test "proofs bind the method, target, nonce and access token" do
    key = fixture_key()

    assert {:ok, compact} =
             DPoP.proof(:post, @url, Jason.encode!(key), "server-nonce", "access-token")

    assert {true, %JOSE.JWT{fields: claims}, %JOSE.JWS{fields: header}} = verify_proof(compact)
    assert header["typ"] == "dpop+jwt"
    assert header["jwk"] == Map.take(key, ~w(kty crv x y))
    assert claims["htm"] == "POST"
    assert claims["htu"] == "https://pds.example/xrpc/app.bsky.feed.post"
    assert claims["nonce"] == "server-nonce"

    assert claims["ath"] ==
             :crypto.hash(:sha256, "access-token") |> Base.url_encode64(padding: false)

    assert abs(System.system_time(:second) - claims["iat"]) <= 5
  end

  test "each proof receives a new replay identifier" do
    encoded_key = Jason.encode!(fixture_key())
    assert {:ok, first} = DPoP.proof(:get, @url, encoded_key)
    assert {:ok, second} = DPoP.proof(:get, @url, encoded_key)
    {true, %JOSE.JWT{fields: first_claims}, _header} = verify_proof(first)
    {true, %JOSE.JWT{fields: second_claims}, _header} = verify_proof(second)
    refute first_claims["jti"] == second_claims["jti"]
    assert byte_size(Base.url_decode64!(first_claims["jti"], padding: false)) == 24
  end

  test "unauthenticated proofs omit token hashes and absent nonces" do
    assert {:ok, compact} = DPoP.proof(:get, @url, Jason.encode!(fixture_key()))
    {true, %JOSE.JWT{fields: claims}, _header} = verify_proof(compact)
    refute Map.has_key?(claims, "ath")
    refute Map.has_key?(claims, "nonce")
  end

  test "stored metadata is not copied into the public proof key" do
    key =
      Map.merge(fixture_key(), %{
        "alg" => "ES256",
        "use" => "sig",
        "key_ops" => ["sign"],
        "kid" => "internal-session-id",
        "x5u" => "https://internal.example/key",
        "secret" => "private-session-metadata"
      })

    assert {:ok, compact} = DPoP.proof(:get, @url, Jason.encode!(key))
    {true, _claims, %JOSE.JWS{fields: header}} = verify_proof(compact)
    assert header["jwk"] == Map.take(key, ~w(kty crv x y))
    assert map_size(header["jwk"]) == 4
  end

  test "full-width coordinates preserve leading zero bytes" do
    key = fixture_key(43)
    x = Base.url_decode64!(key["x"], padding: false)
    y = Base.url_decode64!(key["y"], padding: false)
    assert :binary.first(x) == 0 or :binary.first(y) == 0
    assert {:ok, compact} = DPoP.proof(:get, @url, Jason.encode!(key))
    assert {true, _claims, _header} = verify_proof(compact)
  end

  test "the last valid scalar remains accepted" do
    assert {:ok, compact} =
             DPoP.proof(:get, @url, Jason.encode!(fixture_key(@p256_order - 1)))

    assert {true, _claims, _header} = verify_proof(compact)
  end

  test "invalid keys are rejected before HTTP or nonce callbacks" do
    with_mock HTTP, [:passthrough],
      request: fn _method, _url, _body, _headers, _options ->
        flunk("invalid signing keys must not reach HTTP delivery")
      end do
      assert {:error, :invalid_dpop_key} =
               DPoP.request(
                 :post,
                 @url,
                 "",
                 [],
                 "access-token",
                 Jason.encode!(Map.delete(fixture_key(), "d")),
                 nil,
                 fn _nonce -> flunk("invalid signing keys must not rotate a nonce") end,
                 []
               )
    end
  end

  test "malformed, non-map, missing and oversized serialized keys fail closed" do
    for encoded <- [
          "{",
          "[]",
          "null",
          "123",
          Jason.encode!("key"),
          nil,
          String.duplicate("x", 8_193)
        ] do
      assert {:error, :invalid_dpop_key} = DPoP.proof(:get, @url, encoded)
    end
  end

  test "every required key field must be present" do
    for field <- ~w(kty crv x y d) do
      assert {:error, :invalid_dpop_key} =
               DPoP.proof(:get, @url, Jason.encode!(Map.delete(fixture_key(), field)))
    end
  end

  test "public coordinates must belong to the stored private scalar" do
    key = Map.merge(fixture_key(), Map.take(fixture_key(2), ~w(x y)))
    assert {:error, :invalid_dpop_key} = DPoP.proof(:get, @url, Jason.encode!(key))
  end

  test "an off-curve public point is rejected" do
    zero = Base.url_encode64(<<0::256>>, padding: false)
    key = Map.merge(fixture_key(), %{"x" => zero, "y" => zero})
    assert {:error, :invalid_dpop_key} = DPoP.proof(:get, @url, Jason.encode!(key))
  end

  test "parameters from another key class are rejected" do
    for field <- ~w(k n e p q dp dq qi oth) do
      key = Map.put(fixture_key(), field, "mixed-key-material")
      assert {:error, :invalid_dpop_key} = DPoP.proof(:get, @url, Jason.encode!(key))
    end
  end

  for {label, changes} <- [
        {"RSA key class", %{"kty" => "RSA"}},
        {"symmetric key class", %{"kty" => "oct"}},
        {"OKP key class", %{"kty" => "OKP"}},
        {"P-384 curve", %{"crv" => "P-384"}},
        {"P-521 curve", %{"crv" => "P-521"}},
        {"null curve", %{"crv" => nil}},
        {"symmetric algorithm", %{"alg" => "HS256"}},
        {"wrong signing algorithm", %{"alg" => "ES384"}},
        {"unsigned algorithm", %{"alg" => "none"}},
        {"null algorithm", %{"alg" => nil}},
        {"encryption purpose", %{"use" => "enc"}},
        {"null purpose", %{"use" => nil}},
        {"verify-only operations", %{"key_ops" => ["verify"]}},
        {"encryption operations", %{"key_ops" => ["sign", "encrypt"]}},
        {"duplicate operations", %{"key_ops" => ["sign", "sign"]}},
        {"empty operations", %{"key_ops" => []}},
        {"null operations", %{"key_ops" => nil}},
        {"string operations", %{"key_ops" => "sign"}}
      ] do
    test "rejects #{label}" do
      key = Map.merge(fixture_key(), unquote(Macro.escape(changes)))
      assert {:error, :invalid_dpop_key} = DPoP.proof(:get, @url, Jason.encode!(key))
    end
  end

  for field <- ~w(x y d),
      {label, encoded} <- [
        {"short", Base.url_encode64(<<1::248>>, padding: false)},
        {"long", Base.url_encode64(<<1::264>>, padding: false)},
        {"padded", Base.url_encode64(<<1::256>>, padding: true)},
        {"invalid alphabet", String.duplicate("+", 43)},
        {"noncanonical trailing bits", String.duplicate("A", 42) <> "B"}
      ] do
    test "rejects #{label} #{field}" do
      key = Map.put(fixture_key(), unquote(field), unquote(encoded))
      assert {:error, :invalid_dpop_key} = DPoP.proof(:get, @url, Jason.encode!(key))
    end
  end

  for {label, scalar} <- [
        {"zero", 0},
        {"curve order", @p256_order},
        {"above curve order", @p256_order + 1}
      ] do
    test "rejects #{label} private scalars" do
      private = Base.url_encode64(<<unquote(scalar)::256>>, padding: false)
      key = Map.put(fixture_key(), "d", private)
      assert {:error, :invalid_dpop_key} = DPoP.proof(:get, @url, Jason.encode!(key))
    end
  end

  test "valid signing operation declarations remain compatible" do
    for operations <- [["sign"], ["sign", "verify"], ["verify", "sign"]] do
      key = Map.put(fixture_key(), "key_ops", operations)
      assert {:ok, compact} = DPoP.proof(:get, @url, Jason.encode!(key))
      assert {true, _claims, _header} = verify_proof(compact)
    end
  end

  defp fixture_key(scalar \\ 1) do
    private = <<scalar::256>>

    {<<4, x::binary-size(32), y::binary-size(32)>>, _private} =
      :crypto.generate_key(:ecdh, :secp256r1, private)

    %{
      "kty" => "EC",
      "crv" => "P-256",
      "x" => Base.url_encode64(x, padding: false),
      "y" => Base.url_encode64(y, padding: false),
      "d" => Base.url_encode64(private, padding: false)
    }
  end

  defp verify_proof(compact) do
    %JOSE.JWS{fields: header} = JOSE.JWT.peek_protected(compact)
    key = JOSE.JWK.from_map(header["jwk"])
    JOSE.JWT.verify_strict(key, ["ES256"], compact)
  end
end

# end of atproto/dpop_key_contract_test.exs
