# Unfathomably BE: signature key identifier normalization
# File: signature_key_id_normalization_test.exs
# Purpose: preserve actor paths while resolving legacy signing-key endpoints.
# Responsibilities: suffix boundaries, repeated components and URL metadata.
# This file does not fetch remote actors or send federation traffic.

defmodule Pleroma.SignatureKeyIdNormalizationTest do
  use ExUnit.Case, async: true

  alias Pleroma.Signature

  test "publickey endpoint preserves an earlier publickey path component" do
    assert {:ok, "https://example.org/publickey/actors/alice"} =
             Signature.key_id_to_actor_id(
               "https://example.org/publickey/actors/alice/publickey#key"
             )
  end

  test "main-key endpoint preserves an earlier main-key path component" do
    assert {:ok, "https://example.org/main-key/actors/alice"} =
             Signature.key_id_to_actor_id(
               "https://example.org/main-key/actors/alice/main-key#key"
             )
  end

  test "repeated publickey endpoints remove only the final component" do
    assert {:ok, "https://example.org/actors/alice/publickey"} =
             Signature.key_id_to_actor_id("https://example.org/actors/alice/publickey/publickey")
  end

  test "repeated main-key endpoints remove only the final component" do
    assert {:ok, "https://example.org/actors/alice/main-key"} =
             Signature.key_id_to_actor_id("https://example.org/actors/alice/main-key/main-key")
  end

  test "suffix removal preserves the query and removes the key fragment" do
    assert {:ok, "https://example.org/main-key/actors/alice?version=2"} =
             Signature.key_id_to_actor_id(
               "https://example.org/main-key/actors/alice/main-key?version=2#key"
             )
  end

  test "ordinary legacy key endpoints remain compatible" do
    for suffix <- ["/publickey", "/main-key", "#main-key"] do
      assert {:ok, "https://example.org/actors/alice"} =
               Signature.key_id_to_actor_id("https://example.org/actors/alice" <> suffix)
    end
  end

  test "non-final key-shaped components and similarly named actors are unchanged" do
    for actor <- [
          "https://example.org/publickey/actors/alice",
          "https://example.org/main-key/actors/alice-publickey",
          "https://example.org/actors/alice-main-key"
        ] do
      assert {:ok, ^actor} = Signature.key_id_to_actor_id(actor <> "#custom-key")
    end
  end
end

# end of signature_key_id_normalization_test.exs
