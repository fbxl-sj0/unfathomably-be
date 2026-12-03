# Project: Unfathomably configuration database
# File: secret_redactor_test.exs
# Purpose: Verify that secrets stay hidden and blank edits retain saved values.
# Responsibilities: cover nested and encoded values, plus blank secret fields.
# This test does not exercise database persistence or controller authorization.
defmodule Pleroma.ConfigDB.SecretRedactorTest do
  use ExUnit.Case, async: true

  alias Pleroma.ConfigDB.SecretRedactor

  test "redacts nested and encoded secret values" do
    value = %{
      "tuple" => [":consumer_secret", "do-not-expose"],
      "nested" => %{"apiKey" => "also-private", "enabled" => true}
    }

    assert SecretRedactor.redact_json(value) == %{
             "tuple" => [":consumer_secret", ""],
             "nested" => %{"apiKey" => "", "enabled" => true}
           }
  end

  test "preserves blank secret fields beside an encoded tuple" do
    previous = %{"tuple" => [":enabled", true], "apiKey" => "saved-key"}
    incoming = %{"tuple" => [":enabled", false], "apiKey" => " "}

    assert SecretRedactor.preserve_blank(previous, incoming) == %{
             "tuple" => [":enabled", false],
             "apiKey" => "saved-key"
           }
  end

  test "blank secret fields retain their saved values by key, not list position" do
    previous = [
      %{"tuple" => [":client_secret", "saved-secret"]},
      %{"tuple" => [":enabled", true]}
    ]

    incoming = [
      %{"tuple" => [":enabled", false]},
      %{"tuple" => [":client_secret", "  "]}
    ]

    assert SecretRedactor.preserve_blank(previous, incoming) == [
             %{"tuple" => [":enabled", false]},
             %{"tuple" => [":client_secret", "saved-secret"]}
           ]
  end

  test "a nonblank replacement secret is accepted" do
    previous = %{"tuple" => [":access_token", "old-token"]}
    incoming = %{"tuple" => [":access_token", "new-token"]}

    assert SecretRedactor.preserve_blank(previous, incoming) == incoming
  end
end

# end of secret_redactor_test.exs
