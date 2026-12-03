# Project: Unfathomably dependency security
# File: decimal_security_contract_test.exs
# Purpose: Keep numeric rounding on a bounded, security-fixed dependency line.
# Responsibilities: Dependency admission and precision/exponent guard regressions.
# This file does not exercise attacker-sized allocations or application data.
defmodule Pleroma.DecimalSecurityContractTest do
  use ExUnit.Case, async: true

  setup_all do
    {:ok, _applications} = Application.ensure_all_started(:decimal)
    version = :decimal |> Application.spec(:vsn) |> to_string()
    assert Version.match?(version, "~> 3.2")
    :ok
  end

  setup do
    # Decimal contexts are process-local. Each test uses a deliberately small
    # range so rejection is meaningful without allocating large coefficients.
    Decimal.Context.set(%Decimal.Context{
      precision: 8,
      emin: -32,
      emax: 32,
      traps: [:invalid_operation]
    })

    :ok
  end

  test "the loaded dependency cannot regress below the admitted release line" do
    version = :decimal |> Application.spec(:vsn) |> to_string()
    assert Version.match?(version, "~> 3.2")
  end

  test "ordinary fractional rounding retains expected values" do
    result = Decimal.round(Decimal.new("1.235"), 2)
    assert Decimal.compare(result, Decimal.new("1.24")) == :eq
  end

  test "ordinary negative places still round to hundreds" do
    result = Decimal.round(Decimal.new("1234"), -2)
    assert Decimal.compare(result, Decimal.new("1200")) == :eq
  end

  test "padding past context precision is rejected" do
    assert_raise Decimal.Error, fn -> Decimal.round(Decimal.new("1.5"), 9) end
  end

  test "positive places outside the exponent range are rejected" do
    assert_raise Decimal.Error, fn -> Decimal.round(Decimal.new("1.5"), 1_000) end
  end

  test "negative places outside the exponent range are rejected" do
    assert_raise Decimal.Error, fn -> Decimal.round(Decimal.new("1.5"), -1_000) end
  end

  test "untrapped invalid rounding returns NaN and records the signal" do
    Decimal.Context.set(%{Decimal.Context.get() | traps: []})
    assert %Decimal{coef: :NaN} = Decimal.round(Decimal.new("1.5"), 1_000)
    assert :invalid_operation in Decimal.Context.get().flags
  end
end

# end of decimal_security_contract_test.exs
