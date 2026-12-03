# Project: Unfathomably BE
# File: user_inspect_test.exs
# Purpose: Verify safe diagnostic inspection of user structs.
# Responsibilities: Keep identity fields visible while omitting private data.
# Does not test authentication or authorization.

defmodule Pleroma.UserInspectTest do
  use ExUnit.Case, async: true

  alias Pleroma.User

  test "inspection keeps useful identity fields and omits private values" do
    user = %User{
      id: "safe-user-id",
      nickname: "diagnostic-user",
      ap_id: "https://social.example/users/diagnostic-user",
      local: true,
      is_active: true,
      email: "private-email-marker@example.invalid",
      password_hash: "password-hash-marker",
      password: "password-marker",
      password_confirmation: "password-confirmation-marker",
      keys: "private-key-marker",
      confirmation_token: "confirmation-token-marker",
      pleroma_settings_store: %{"private-setting" => "private-setting-marker"}
    }

    inspected = inspect(user)

    assert inspected =~ "safe-user-id"
    assert inspected =~ "diagnostic-user"

    for private_value <- [
          "private-email-marker",
          "password-hash-marker",
          "password-marker",
          "password-confirmation-marker",
          "private-key-marker",
          "confirmation-token-marker",
          "private-setting-marker"
        ] do
      refute inspected =~ private_value
    end
  end
end

# end of user_inspect_test.exs
