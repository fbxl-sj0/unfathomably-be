# Project: Unfathomably native mail-link signing policy
# File: jwt_key_material_encoding_test.exs
# Purpose: Reject recognizable asymmetric key documents as HMAC secrets.
# Responsibilities: Encoding/prefix variants at actual signing and verify hooks.
# Does not change OAuth, DPoP algorithms or production signer configuration.

defmodule Pleroma.JWTKeyMaterialEncodingTest do
  use ExUnit.Case, async: false

  alias Pleroma.JWT

  setup do
    previous = Application.fetch_env(:joken, :default_signer)

    on_exit(fn ->
      case previous do
        {:ok, value} -> Application.put_env(:joken, :default_signer, value)
        :error -> Application.delete_env(:joken, :default_signer)
      end
    end)

    :ok
  end

  for {label, material} <- [
        {"UTF-8 BOM public PEM", "\uFEFF-----BEGIN PUBLIC KEY-----\nfixture"},
        {"SSH DSA", "ssh-dss fixture"},
        {"OpenSSH certificate", "ssh-rsa-cert-v01@openssh.com fixture"},
        {"security-key Ed25519", "sk-ssh-ed25519@openssh.com fixture"},
        {"security-key ECDSA", "sk-ecdsa-sha2-nistp256@openssh.com fixture"}
      ] do
    test "rejects #{label} at both mail-link boundaries" do
      Application.put_env(:joken, :default_signer, unquote(material))
      assert {:error, :invalid_jwt_signer} = JWT.generate_and_sign(%{"sub" => "fixture-user"})
      assert {:error, :invalid_jwt_signer} = JWT.verify_and_validate("header.payload.signature")
    end
  end
end

# end of jwt_key_material_encoding_test.exs
