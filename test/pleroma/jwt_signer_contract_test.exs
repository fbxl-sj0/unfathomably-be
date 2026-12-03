# Unfathomably BE
# ----------------
# File: jwt_signer_contract_test.exs
# Purpose: Exercise algorithm/key-family policy on native mail-link JWTs.
# Responsibilities: Real signature round trips, configured-key rejection,
# algorithm pinning and preservation of valid asymmetric/symmetric signers.
# Does not send mail, create users, modify production config or authorize OAuth.

defmodule Pleroma.JWTSignerContractTest do
  use ExUnit.Case, async: false

  alias Joken.Signer
  alias Pleroma.JWT

  @secret "native-jwt-contract-private-fixture-secret"

  setup_all do
    rsa = JOSE.JWK.generate_key({:rsa, 2048})
    {_fields, rsa_map} = JOSE.JWK.to_map(rsa)
    {_fields, octet} = @secret |> JOSE.JWK.from_oct() |> JOSE.JWK.to_map()
    {_fields, ec256} = {:ec, "P-256"} |> JOSE.JWK.generate_key() |> JOSE.JWK.to_map()
    {_fields, ec384} = {:ec, "P-384"} |> JOSE.JWK.generate_key() |> JOSE.JWK.to_map()
    {_fields, ec521} = {:ec, "P-521"} |> JOSE.JWK.generate_key() |> JOSE.JWK.to_map()
    {_fields, ed25519} = {:okp, :Ed25519} |> JOSE.JWK.generate_key() |> JOSE.JWK.to_map()

    {:ok,
     rsa: rsa_map,
     rsa_key: rsa,
     octet: octet,
     ec256: ec256,
     ec384: ec384,
     ec521: ec521,
     ed25519: ed25519}
  end

  setup do
    previous = Application.fetch_env(:joken, :default_signer)

    on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:joken, :default_signer, value)
        :error -> Application.delete_env(:joken, :default_signer)
      end
    end)

    Application.put_env(:joken, :default_signer, @secret)
    :ok
  end

  test "the ordinary configured HMAC secret round-trips" do
    round_trip()
  end

  test "a binary symmetric secret need not be UTF-8" do
    Application.put_env(:joken, :default_signer, <<255, 254, 0, 1, 2, 3, 4, 5>>)
    round_trip()
  end

  test "a publicly known PEM cannot authenticate a forged HMAC token", %{rsa_key: rsa} do
    {_fields, public_pem} = rsa |> JOSE.JWK.to_public() |> JOSE.JWK.to_pem()
    Application.put_env(:joken, :default_signer, public_pem)
    attacker_signer = Signer.create("HS256", public_pem)
    assert {:ok, token} = Signer.sign(%{"sub" => "not-authorized"}, attacker_signer)
    assert {:error, :invalid_jwt_signer} = JWT.verify_and_validate(token)
  end

  test "absent signer configuration never permits unsigned verification" do
    Application.delete_env(:joken, :default_signer)
    assert {:error, _reason} = JWT.verify_and_validate("header.payload.signature")
    assert {:error, _reason} = JWT.generate_and_sign(%{"sub" => "not-authorized"})
  end

  test "empty and missing typed signers fail at both hooks" do
    for signer <- [nil, %Signer{}, %Signer{alg: "HS256", jwk: nil}] do
      assert {:halt, {:error, :invalid_jwt_signer}} = JWT.before_sign([], {%{}, signer})

      assert {:halt, {:error, :invalid_jwt_signer}} =
               JWT.before_verify([], {"header.payload.signature", signer})
    end
  end

  test "verification continues to pin the configured algorithm" do
    other_signer = Signer.create("HS512", @secret)
    assert {:ok, token, _claims} = JWT.generate_and_sign(%{"sub" => "signed-user"}, other_signer)
    assert {:error, :signature_error} = JWT.verify_and_validate(token)
  end

  test "malformed JOSE key state returns a finite secret-free failure" do
    key = %JOSE.JWK{kty: {:not_a_key_type, "must-not-be-diagnosed"}}
    signer = %Signer{alg: "HS256", jwk: key}
    assert {:halt, {:error, :invalid_jwt_signer}} = JWT.before_sign([], {%{}, signer})

    assert {:halt, {:error, :invalid_jwt_signer}} =
             JWT.before_verify([], {"header.payload.signature", signer})
  end

  test "existing non-expiring unsubscribe links retain their claim behavior" do
    claims = %{"sub" => "signed-user", "act" => %{"unsubscribe" => "digest"}, "exp" => false}
    assert {:ok, token, signed_claims} = JWT.generate_and_sign(claims)
    assert {:ok, ^signed_claims} = JWT.verify_and_validate(token)
    assert signed_claims["exp"] == false
    assert signed_claims["act"] == claims["act"]
  end

  for {label, secret} <- [
        {"public PEM", " \n-----BEGIN PUBLIC KEY-----\nfixture\n-----END PUBLIC KEY-----"},
        {"RSA private PEM", "-----BEGIN RSA PRIVATE KEY-----\nfixture"},
        {"EC private PEM", "-----BEGIN EC PRIVATE KEY-----\nfixture"},
        {"public certificate", "-----BEGIN CERTIFICATE-----\nfixture"},
        {"SSH RSA", "ssh-rsa fixture"},
        {"SSH Ed25519", "ssh-ed25519 fixture"},
        {"SSH ECDSA", "ecdsa-sha2-nistp256 fixture"},
        {"empty secret", ""}
      ] do
    test "rejects #{label} as a shared HMAC secret" do
      Application.put_env(:joken, :default_signer, unquote(secret))
      assert {:error, :invalid_jwt_signer} = JWT.generate_and_sign(%{})
      assert {:error, :invalid_jwt_signer} = JWT.verify_and_validate("header.payload.signature")
    end
  end

  for {label, algorithm, fixture} <- [
        {"HMAC with RSA", "HS256", :rsa},
        {"HMAC with EC", "HS256", :ec256},
        {"RSA with octet", "RS256", :octet},
        {"EC with octet", "ES256", :octet},
        {"EC with RSA", "ES256", :rsa},
        {"RSA with EC", "RS256", :ec256},
        {"wrong EC curve", "ES384", :ec256}
      ] do
    test "rejects configured #{label}", fixtures do
      Application.put_env(:joken, :default_signer,
        signer_alg: unquote(algorithm),
        key_map: Map.fetch!(fixtures, unquote(fixture))
      )

      assert {:error, :invalid_jwt_signer} = JWT.generate_and_sign(%{})
      assert {:error, :invalid_jwt_signer} = JWT.verify_and_validate("header.payload.signature")
    end
  end

  for {algorithm, fixture} <- [
        {"HS256", :octet},
        {"HS384", :octet},
        {"HS512", :octet},
        {"RS256", :rsa},
        {"PS256", :rsa},
        {"ES256", :ec256},
        {"ES384", :ec384},
        {"ES512", :ec521},
        {"EdDSA", :ed25519},
        {"Ed25519", :ed25519}
      ] do
    test "preserves valid configured #{algorithm} signatures", fixtures do
      Application.put_env(:joken, :default_signer,
        signer_alg: unquote(algorithm),
        key_map: Map.fetch!(fixtures, unquote(fixture))
      )

      round_trip()
    end
  end

  defp round_trip do
    assert {:ok, token, claims} = JWT.generate_and_sign(%{"sub" => "signed-user"})
    assert {:ok, ^claims} = JWT.verify_and_validate(token)
    assert claims["sub"] == "signed-user"
  end
end

# end of jwt_signer_contract_test.exs
