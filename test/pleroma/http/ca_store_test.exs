#
# Project: Unfathomably BE
#
# File: ca_store_test.exs
#
# Purpose:
#
#     Verify that outbound HTTP CA loading excludes the affected emSign ECC
#     cross-signed certificate without dropping unrelated trust anchors.
#
# Responsibilities:
#
#     - compare the filtered PEM bundle with the Certifi certificate set
#     - keep the exact cross-certificate fingerprint covered by regression test
#
# This file intentionally does not contain:
#
#     - network-dependent TLS integration tests
#     - changes to operator-supplied per-request CA overrides
#

defmodule Pleroma.HTTP.CAStoreTest do
  use ExUnit.Case, async: true

  alias Pleroma.HTTP.CAStore

  @affected_em_sign_cross_certificate_sha256 Base.decode16!(
                                               "86A1ECBA089C4A8D3BBE2734C612BA341D813E043CF9E8A862CD5C57A36BBE6B",
                                               case: :mixed
                                             )

  test "filters the affected emSign cross-certificate and preserves other trust anchors" do
    source_certificates = :certifi.cacerts()
    filtered_certificates = CAStore.cacerts(:certifi.cacertfile())

    expected_certificates =
      Enum.reject(source_certificates, fn certificate ->
        :crypto.hash(:sha256, certificate) == @affected_em_sign_cross_certificate_sha256
      end)

    assert MapSet.new(CAStore.filter_cacerts(source_certificates)) ==
             MapSet.new(expected_certificates)

    refute Enum.any?(filtered_certificates, fn certificate ->
             :crypto.hash(:sha256, certificate) == @affected_em_sign_cross_certificate_sha256
           end)

    assert MapSet.new(filtered_certificates) == MapSet.new(expected_certificates)
  end

  test "rejects malformed certificate lists and accepts an explicitly empty trust list" do
    assert CAStore.filter_cacerts([]) == []

    assert_raise ArgumentError, "CA list must contain DER certificates", fn ->
      CAStore.filter_cacerts([:not_der])
    end

    assert_raise ArgumentError, "CA list must contain DER certificates", fn ->
      CAStore.filter_cacerts(:not_a_list)
    end
  end
end

# end of ca_store_test.exs
