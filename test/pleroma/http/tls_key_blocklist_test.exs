# Project: Unfathomably BE
# File: tls_key_blocklist_test.exs
#
# Purpose:
#   Protect the TLS key-blocklist adapter boundary and its callback contract.
#
# Responsibilities:
#   - Cover all source-listed compromised public-key hashes.
#   - Prove adapter TLS verification stays enabled.
#   - Prove wrapped verification callbacks retain their state contract.
#
# This file intentionally does NOT contain:
#   - Network access to remote certificate authorities.
#   - Integration tests against production federation peers.
#   - Changes to application behavior.
defmodule Pleroma.HTTP.TLSKeyBlocklistTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTTP.TLSKeyBlocklist

  @compromised_hashes [
    "49dd353dc2b919a3770645117d0e60c16115e7d1bc259eefe734b00ea434fe5f",
    "5c0660a2b164910d8ff589c18e14552e9e0ec237dcefe2cb736d41a4811f81a0",
    "63ecefee431d49523bc1136c4e72d0206a477086caf606cd5cf025686c109cf8",
    "92c063d67e8f14db71d288e11266ffdaf69cbf115f7bab14f3bc2f68d25e0e30",
    "ebed6475c2c2d80fcb199f3fe8dd6e6b3ce60b77eb15d4e42c3dec0c6f5b5105",
    "ec4ffa1ad0ac88081314b7aaffef6a91f97cd57291bb5ba686c5415f5eb4f6b6",
    "43bffa19d6ef651451f6841e019931e96f6f2eaeff28ab4b6f1ce4576de2717b",
    "e0254c7fcdc265e2f0f8a428dabb75ab4ae039b4872d62f5ee57f0877d5a8a41"
  ]

  test "blocks each compromised eMudhra subject public key hash" do
    assert length(@compromised_hashes) == 8
    assert Enum.all?(@compromised_hashes, &TLSKeyBlocklist.compromised_spki_hash?/1)
    refute TLSKeyBlocklist.compromised_spki_hash?(String.duplicate("0", 64))
  end

  test "forces peer validation while preserving adapter TLS settings" do
    options =
      TLSKeyBlocklist.protect_adapter_options(
        [
          tls_opts: [verify: :verify_none, cacertfile: "/tmp/custom-ca.pem"],
          connect_timeout: 2_000
        ],
        Tesla.Adapter.Gun
      )

    assert options[:connect_timeout] == 2_000
    assert options[:tls_opts][:verify] == :verify_peer
    assert options[:tls_opts][:cacertfile] == "/tmp/custom-ca.pem"
    assert {verify_fun, :default} = options[:tls_opts][:verify_fun]
    assert verify_fun == (&TLSKeyBlocklist.verify_fun/3)
  end

  test "preserves the wrapped verifier state and result" do
    verifier = fn _certificate, {:extension, :custom}, state -> {:unknown, {state, :kept}} end
    {wrapped, state} = TLSKeyBlocklist.wrap_verify_fun({verifier, :initial})

    assert {:unknown, {:delegated3, ^verifier, {:initial, :kept}}} =
             wrapped.(:unused, {:extension, :custom}, state)
  end

  test "preserves the certificate error shape required for OTP path selection" do
    {verify_fun, state} = TLSKeyBlocklist.wrap_verify_fun(nil)

    for reason <- [:unknown_ca, :hostname_check_failed, :cert_expired] do
      failure = {:bad_cert, reason}
      assert {:fail, ^failure} = verify_fun.(:unused, failure, state)
      assert {:fail, ^failure} = TLSKeyBlocklist.verify_fun4(:unused, <<>>, failure, state)
    end
  end

  test "fails closed when a valid certificate cannot be inspected" do
    {verify_fun, state} = TLSKeyBlocklist.wrap_verify_fun(nil)
    assert {:fail, :certificate_key_check_failed} = verify_fun.(:not_a_certificate, :valid, state)
  end
end

# end of tls_key_blocklist_test.exs
