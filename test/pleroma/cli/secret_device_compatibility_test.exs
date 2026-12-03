# Project: Unfathomably operator input
# File: secret_device_compatibility_test.exs
# Purpose: Keep bounded byte reads compatible with real StringIO devices.
# Responsibilities: CRLF, UTF-8, EOF, invalid bytes and allocation bounds.
# Does not create accounts or print operator secrets.

defmodule Pleroma.CLI.SecretDeviceCompatibilityTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Pleroma.CLI.Secret

  test "reads CRLF through the standard IO group leader" do
    assert read("operator input\r\n") == {:ok, "operator input"}
  end

  test "preserves UTF-8 bytes rather than counting Unicode characters" do
    value = <<195, 169, 195, 169>>
    assert read(value <> "\n") == {:ok, value}
  end

  test "accepts a final bounded secret without a newline" do
    assert read("operator input") == {:ok, "operator input"}
  end

  test "rejects empty input without killing its IO device" do
    assert read("\n") == {:error, :empty}
  end

  test "rejects invalid UTF-8 without killing its IO device" do
    assert read(<<255, 10>>) == {:error, :invalid_encoding}
  end

  test "rejects input beyond the byte allocation limit" do
    assert read(String.duplicate("a", 4_097) <> "\n") == {:error, :too_long}
  end

  defp read(input) do
    capture_io([input: input], fn ->
      send(self(), {:secret_read_result, Secret.read_line()})
      assert Process.alive?(Process.group_leader())
    end)

    assert_received {:secret_read_result, result}
    result
  end
end

# end of secret_device_compatibility_test.exs
