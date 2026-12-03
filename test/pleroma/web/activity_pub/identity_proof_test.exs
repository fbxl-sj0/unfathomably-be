# Unfathomably ActivityPub identity-proof tests
# ----------------------------------------------
#
# File: identity_proof_test.exs
#
# Purpose:
#   Prove FEP-c390 binding and W3C eddsa-jcs-2022 signature verification.
# Responsibilities: Real signatures, original-map integrity, and validity dates.
# This file does not authenticate inbox deliveries or authorize migrations.

defmodule Pleroma.Web.ActivityPub.IdentityProofTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.IdentityProof

  @actor "https://social.example/users/alice"
  @base58btc_alphabet "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
  @ed25519_multicodec <<0xED, 0x01>>

  test "accepts a valid FEP-c390 eddsa-jcs-2022 statement" do
    statement = signed_statement(@actor)

    assert {:ok, ^statement} = IdentityProof.verify(statement, @actor)

    assert [^statement] =
             IdentityProof.extract(%{"id" => @actor, "attachment" => [statement]})
  end

  test "rejects a statement after protected content changes" do
    statement = signed_statement(@actor) |> Map.put("alsoKnownAs", @actor <> "/other")

    assert {:error, :invalid_identity_proof} = IdentityProof.verify(statement, @actor)
  end

  test "discards a valid signature that names a different actor" do
    statement = signed_statement(@actor)

    assert [] =
             IdentityProof.extract(%{
               "id" => "https://social.example/users/mallory",
               "attachment" => [statement]
             })
  end

  test "accepts the independently published FEP-c390 interoperability vector" do
    subject = "did:key:z6MkrJVnaZkeFzdQyMZu1cgjg7k1pZZ6pvBQ7XJPt4swbTQ2"
    actor = "https://server.example/users/alice"

    statement = %{
      "type" => "VerifiableIdentityStatement",
      "subject" => subject,
      "alsoKnownAs" => actor,
      "proof" => %{
        "type" => "DataIntegrityProof",
        "cryptosuite" => "eddsa-jcs-2022",
        "created" => "2023-02-24T23:36:38Z",
        "verificationMethod" => subject,
        "proofPurpose" => "assertionMethod",
        "proofValue" =>
          "z26W7TfJYD9DrGqnem245zNbeCbTwjb8avpduzi1JPhFrwML99CpP6gGXSKSXAcQdpGFBXF4kx7VwtXKhu7VDZJ54"
      }
    }

    assert {:ok, ^statement} = IdentityProof.verify(statement, actor)
  end

  test "rejects a correctly signed but expired statement" do
    statement = signed_statement(@actor, %{"expires" => timestamp(-60)})

    assert {:error, :invalid_identity_proof} = IdentityProof.verify(statement, @actor)
  end

  test "accepts a correctly signed statement with a future expiry unchanged" do
    statement = signed_statement(@actor, %{"expires" => timestamp(3_600)})

    assert {:ok, ^statement} = IdentityProof.verify(statement, @actor)
    assert [^statement] = IdentityProof.current([statement])
  end

  test "rejects malformed optional expiry even when the signature verifies" do
    for expires <- [nil, false, [], %{}, "not-a-date", "2030-01-01T00:00:00"] do
      statement = signed_statement(@actor, %{"expires" => expires})

      assert {:error, :invalid_identity_proof} = IdentityProof.verify(statement, @actor)
    end
  end

  test "rejects expiry before creation rather than ignoring the signed validity interval" do
    statement =
      signed_statement(@actor, %{"created" => timestamp(-60), "expires" => timestamp(-120)})

    assert {:error, :invalid_identity_proof} = IdentityProof.verify(statement, @actor)
  end

  test "rejects creation beyond the small clock-skew allowance" do
    statement = signed_statement(@actor, %{"created" => timestamp(3_600)})

    assert {:error, :invalid_identity_proof} = IdentityProof.verify(statement, @actor)
    assert [] = IdentityProof.current([statement])
  end

  test "permits small clock differences without extending expired proofs" do
    statement = signed_statement(@actor, %{"created" => timestamp(120)})

    assert {:ok, ^statement} = IdentityProof.verify(statement, @actor)
    assert [^statement] = IdentityProof.current([statement])
  end

  test "cached presentation filters expired statements without rewriting originals" do
    valid = signed_statement(@actor)
    expired = signed_statement(@actor, %{"expires" => timestamp(-60)})

    assert [^valid] = IdentityProof.current([expired, valid])
    assert [] = IdentityProof.current(nil)
    assert [] = IdentityProof.current([nil, %{}, "invalid"])
  end

  test "duplicate proofs do not consume the distinct-identity capacity" do
    first = signed_statement(@actor)
    second = signed_statement(@actor)
    attachments = List.duplicate(first, 8) ++ [second]

    assert [^first, ^second] =
             IdentityProof.extract(%{"id" => @actor, "attachment" => attachments})
  end

  test "extraction still stops at eight distinct identities" do
    statements = Enum.map(1..9, fn _index -> signed_statement(@actor) end)

    assert IdentityProof.extract(%{"id" => @actor, "attachment" => statements}) ==
             Enum.take(statements, 8)
  end

  test "additional signed properties remain covered and are returned unchanged" do
    extra = %{"signature" => %{"type" => "example", "value" => "covered"}}
    statement = signed_statement(@actor, %{}, extra)

    assert {:ok, ^statement} = IdentityProof.verify(statement, @actor)

    assert {:error, :invalid_identity_proof} =
             statement |> Map.delete("signature") |> IdentityProof.verify(@actor)
  end

  defp timestamp(offset) do
    DateTime.utc_now() |> DateTime.add(offset, :second) |> DateTime.to_iso8601()
  end

  defp signed_statement(actor_id, proof_options \\ %{}, extra \\ %{}) do
    {public_key, private_key} = :crypto.generate_key(:eddsa, :ed25519)
    subject = "did:key:" <> multibase(@ed25519_multicodec <> public_key)

    proof_config =
      %{
        "type" => "DataIntegrityProof",
        "cryptosuite" => "eddsa-jcs-2022",
        "created" => "2026-08-10T12:00:00Z",
        "verificationMethod" => subject,
        "proofPurpose" => "assertionMethod"
      }
      |> Map.merge(proof_options)

    unsecured_statement =
      %{
        "type" => "VerifiableIdentityStatement",
        "subject" => subject,
        "alsoKnownAs" => actor_id
      }
      |> Map.merge(extra)

    hash_data =
      :crypto.hash(:sha256, Jcs.encode(proof_config)) <>
        :crypto.hash(:sha256, Jcs.encode(unsecured_statement))

    signature = :crypto.sign(:eddsa, :none, hash_data, [private_key, :ed25519])

    Map.put(
      unsecured_statement,
      "proof",
      Map.put(proof_config, "proofValue", multibase(signature))
    )
  end

  defp multibase(binary), do: "z" <> encode_base58btc(binary)

  defp encode_base58btc(binary) do
    leading_zeroes = binary |> :binary.bin_to_list() |> Enum.take_while(&(&1 == 0)) |> length()
    integer = :binary.decode_unsigned(binary)

    encoded =
      if integer == 0 do
        ""
      else
        encode_base58btc_integer(integer, [])
      end

    String.duplicate("1", leading_zeroes) <> encoded
  end

  defp encode_base58btc_integer(0, characters), do: IO.iodata_to_binary(characters)

  defp encode_base58btc_integer(integer, characters) do
    character = binary_part(@base58btc_alphabet, rem(integer, 58), 1)
    encode_base58btc_integer(div(integer, 58), [character | characters])
  end
end

# end of test/pleroma/web/activity_pub/identity_proof_test.exs
