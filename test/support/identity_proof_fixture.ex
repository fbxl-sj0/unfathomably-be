# Unfathomably test identity statements
#
# File: identity_proof_fixture.ex
# Purpose: Construct real Ed25519 FEP-c390 statements for API fixtures.
# Responsibilities: Bind the DID, actor URI and signed canonical JSON.
# This file intentionally does NOT load production keys or publish actors.

defmodule Pleroma.Tests.IdentityProofFixture do
  @base58btc_alphabet "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"

  def signed_statement(actor_id) when is_binary(actor_id) do
    {public_key, private_key} = :crypto.generate_key(:eddsa, :ed25519)

    # The unsigned varint 0xed identifies an Ed25519 public key in did:key.
    subject = "did:key:" <> multibase(<<0xED, 0x01, public_key::binary>>)

    proof_config = %{
      "type" => "DataIntegrityProof",
      "cryptosuite" => "eddsa-jcs-2022",
      "created" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "verificationMethod" => subject,
      "proofPurpose" => "assertionMethod"
    }

    statement = %{
      "type" => "VerifiableIdentityStatement",
      "subject" => subject,
      "alsoKnownAs" => actor_id
    }

    hash_data =
      :crypto.hash(:sha256, Jcs.encode(proof_config)) <>
        :crypto.hash(:sha256, Jcs.encode(statement))

    signature = :crypto.sign(:eddsa, :none, hash_data, [private_key, :ed25519])
    Map.put(statement, "proof", Map.put(proof_config, "proofValue", multibase(signature)))
  end

  defp multibase(binary) do
    leading_zeroes = binary |> :binary.bin_to_list() |> Enum.take_while(&(&1 == 0)) |> length()
    integer = :binary.decode_unsigned(binary)
    "z" <> String.duplicate("1", leading_zeroes) <> encode_integer(integer, [])
  end

  defp encode_integer(0, characters), do: IO.iodata_to_binary(characters)

  defp encode_integer(integer, characters) do
    character = binary_part(@base58btc_alphabet, rem(integer, 58), 1)
    encode_integer(div(integer, 58), [character | characters])
  end
end

# end of identity_proof_fixture.ex
