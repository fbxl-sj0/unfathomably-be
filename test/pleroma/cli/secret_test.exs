# Unfathomably operator CLI tests
# File: secret_test.exs
# Purpose: Exercise bounded secret transport without production credentials.
# Responsibilities: Line endings, byte limits, and rejected input.
# This file does not create users or contact live services.

defmodule Pleroma.CLI.SecretTest do
  use ExUnit.Case, async: true

  alias Pleroma.CLI.Secret

  for {label, input, expected} <- [
        {"LF", "test password\n", {:ok, "test password"}},
        {"CRLF", "test password\r\n", {:ok, "test password"}},
        {"EOF without newline", "test password", {:ok, "test password"}},
        {"intentional spaces", "  test password  \n", {:ok, "  test password  "}},
        {"Unicode bytes", "password-" <> <<0xC3, 0xA9>> <> "\n",
         {:ok, "password-" <> <<0xC3, 0xA9>>}},
        {"first line only", "test password\nother secret\n", {:ok, "test password"}},
        {"literal CR at EOF", "test password\r", {:ok, "test password\r"}},
        {"empty EOF", "", {:error, :empty}},
        {"empty LF", "\n", {:error, :empty}},
        {"empty CRLF", "\r\n", {:error, :empty}},
        {"NUL", "test" <> <<0>> <> "password\n", {:error, :invalid_character}},
        {"invalid UTF-8", <<0xFF, 0x0A>>, {:error, :invalid_encoding}},
        {"maximum at EOF", String.duplicate("p", 4096), {:ok, String.duplicate("p", 4096)}},
        {"maximum with LF", String.duplicate("p", 4096) <> "\n",
         {:ok, String.duplicate("p", 4096)}},
        {"maximum with CRLF", String.duplicate("p", 4096) <> "\r\n",
         {:ok, String.duplicate("p", 4096)}},
        {"oversized EOF", String.duplicate("p", 4097), {:error, :too_long}},
        {"oversized LF", String.duplicate("p", 4097) <> "\n", {:error, :too_long}},
        {"unbounded stream", String.duplicate("p", 8192), {:error, :too_long}}
      ] do
    test "handles #{label}" do
      {:ok, device} = StringIO.open(unquote(input))
      assert Secret.read_line(device) == unquote(Macro.escape(expected))
    end
  end
end

# end of secret_test.exs
