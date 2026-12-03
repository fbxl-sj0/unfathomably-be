# Project: Unfathomably FASP registration tests
# File: registration_test.exs
# Purpose: Verify that stored capability activations are usable only for current provider offers.
# Responsibilities: Cover exact version matching and malformed provider capability data.
# Does not contact remote providers, access the database, or change operator activation records.

defmodule Pleroma.FASP.RegistrationTest do
  use ExUnit.Case, async: true

  alias Pleroma.FASP.Registration

  test "an activated capability remains active while the provider advertises that version" do
    registration = registration([capability("0.1")], [capability("0.1")])

    assert Registration.capability_active?(registration, "account_search", "0.1")
  end

  test "an activation does not authorize a version the provider no longer advertises" do
    registration = registration([capability("0.1")], [capability("0.2")])

    refute Registration.capability_active?(registration, "account_search", "0.1")
  end

  test "an advertised capability still requires an operator activation" do
    registration = registration([capability("0.1")], [])

    refute Registration.capability_active?(registration, "account_search", "0.1")
  end

  test "malformed provider capability data fails closed" do
    registration = %Registration{
      provider_info: %{"capabilities" => "account_search"},
      active_capabilities: [capability("0.1")]
    }

    refute Registration.capability_active?(registration, "account_search", "0.1")
  end

  defp registration(provider_capabilities, active_capabilities) do
    %Registration{
      provider_info: %{"capabilities" => provider_capabilities},
      active_capabilities: active_capabilities
    }
  end

  defp capability(version) do
    %{"id" => "account_search", "version" => version}
  end
end

# end of registration_test.exs
