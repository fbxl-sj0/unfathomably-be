# Project: Unfathomably backend
# File: user_sensitive_inspection_test.exs
# Purpose: Ensure sensitive credentials are omitted from user inspection output.
# Responsibilities: Guard signing-key and password-hash redaction.
# This file does not test credential storage, authentication, or key rotation.

defmodule Pleroma.UserSensitiveInspectionTest do
  use ExUnit.Case, async: true

  alias Pleroma.User

  test "inspection does not expose signing keys or password hashes" do
    signing_key = "-----BEGIN PRIVATE KEY-----test-secret-----END PRIVATE KEY-----"
    password_hash = "$pbkdf2-sha512$test-secret-hash"
    user = %User{keys: signing_key, password_hash: password_hash}
    inspected = inspect(user)

    refute inspected =~ signing_key
    refute inspected =~ password_hash
  end
end

# end of user_sensitive_inspection_test.exs
