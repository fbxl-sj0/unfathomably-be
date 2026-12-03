# Unfathomably BE
#
# File: mfa_confirmation_input_test.exs
# Purpose: Exercise bounded MFA confirmation input and pending setup state.
# Responsibilities: Prevent failed inputs from generating recovery codes or changing MFA.
# This file intentionally does NOT contain HTTP routing or production authentication.

defmodule Pleroma.MFAConfirmationInputTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.MFA
  alias Pleroma.MFA.Settings
  alias Pleroma.MFA.TOTP
  alias Pleroma.Password.Pbkdf2
  alias Pleroma.User

  import Mock
  import Pleroma.Factory

  @secret "JBSWY3DPEHPK3PXP"

  for code <- [nil, 42, true, [], %{}, "", String.duplicate("1", 65)] do
    test "rejects malformed confirmation code #{inspect(code)} before persistence" do
      assert_invalid_confirmation(pending_user(), %{"code" => unquote(Macro.escape(code))})
    end
  end

  for attrs <- [nil, [], "not a request map"] do
    test "rejects malformed confirmation attributes #{inspect(attrs)}" do
      assert_invalid_confirmation(pending_user(), unquote(Macro.escape(attrs)))
    end
  end

  for state <- [
        nil,
        %Settings{},
        %Settings{totp: %Settings.TOTP{}},
        %Settings{totp: %Settings.TOTP{secret: ""}}
      ] do
    test "requires pending setup state #{inspect(state)}" do
      user = %User{multi_factor_authentication_settings: unquote(Macro.escape(state))}
      assert_invalid_confirmation(user, %{"code" => "123456"})
    end
  end

  test "requires a confirmation code" do
    assert_invalid_confirmation(pending_user(), %{})
  end

  test "preserves a cryptographic invalid-token result" do
    with_mock TOTP, validate_token: fn @secret, "123456" -> {:error, :invalid_token} end do
      assert {:error, :invalid_token} = MFA.confirm_totp(pending_user(), %{"code" => "123456"})

      assert {:error, :invalid_token} =
               MFA.confirm_totp_with_backup_codes(pending_user(), %{"code" => "123456"})
    end
  end

  test "legacy confirmation preserves existing recovery-code hashes" do
    user =
      insert(:user, multi_factor_authentication_settings: pending_settings(["existing hash"]))

    with_mock TOTP, validate_token: fn @secret, "123456" -> {:ok, :pass} end do
      assert {:ok, confirmed} = MFA.confirm_totp(user, %{"code" => "123456"})
      assert confirmed.multi_factor_authentication_settings.enabled
      assert confirmed.multi_factor_authentication_settings.totp.confirmed
      assert confirmed.multi_factor_authentication_settings.backup_codes == ["existing hash"]
    end
  end

  test "successful confirmation persists hashes of the newly returned recovery codes" do
    user = insert(:user, multi_factor_authentication_settings: pending_settings())

    with_mock TOTP, validate_token: fn @secret, "123456" -> {:ok, :pass} end do
      assert {:ok, confirmed, codes} =
               MFA.confirm_totp_with_backup_codes(user, %{"code" => "123456"})

      settings = confirmed.multi_factor_authentication_settings
      assert settings.enabled
      assert settings.totp.confirmed
      assert codes != []
      assert length(settings.backup_codes) == length(codes)

      for {code, stored_hash} <- Enum.zip(codes, settings.backup_codes) do
        assert Pbkdf2.verify_pass(code, stored_hash)
      end
    end
  end

  defp pending_user do
    %User{multi_factor_authentication_settings: pending_settings()}
  end

  defp pending_settings(backup_codes \\ []) do
    %Settings{totp: %Settings.TOTP{secret: @secret}, backup_codes: backup_codes}
  end

  defp assert_invalid_confirmation(user, attrs) do
    assert {:error, :invalid_secret_and_token} = MFA.confirm_totp(user, attrs)
    assert {:error, :invalid_secret_and_token} = MFA.confirm_totp_with_backup_codes(user, attrs)
  end
end

# end of mfa_confirmation_input_test.exs
