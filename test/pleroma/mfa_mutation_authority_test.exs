# Project: Unfathomably account security
# File: mfa_mutation_authority_test.exs
# Purpose: Protect verified MFA mutations from stale account snapshots.
# Responsibilities: Check persisted factors, recovery-code reuse, and rejected writes.
# Does not claim multi-connection HA concurrency or exercise production accounts.

defmodule Pleroma.MFAMutationAuthorityTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.MFA
  alias Pleroma.MFA.Settings
  alias Pleroma.MFA.TOTP
  alias Pleroma.Password.Pbkdf2
  alias Pleroma.Repo
  alias Pleroma.User

  import Mock
  import Pleroma.Factory

  @secret "JBSWY3DPEHPK3PXP"
  @code "recovery-code"

  test "recovery-code regeneration rejects reuse through a stale caller" do
    user = active_user()

    with_mock TOTP, validate_token: fn _, _ -> {:error, :invalid_token} end do
      assert {:ok, codes} = MFA.generate_backup_codes(user, @code)
      assert codes != []
      current = Repo.get!(User, user.id)
      hashes = current.multi_factor_authentication_settings.backup_codes
      assert Enum.any?(hashes, &Pbkdf2.verify_pass(hd(codes), &1))
      assert {:error, :invalid_token} = MFA.generate_backup_codes(user, @code)
      assert Repo.get!(User, user.id).multi_factor_authentication_settings.backup_codes == hashes
    end
  end

  test "a replaced recovery set cannot disable the current factor" do
    user = active_user()

    with_mock TOTP, validate_token: fn _, _ -> {:error, :invalid_token} end do
      assert {:ok, _codes} = MFA.generate_backup_codes(user, @code)
      assert {:error, :invalid_token} = MFA.disable_totp(user, @code)
      assert MFA.require?(Repo.get!(User, user.id))
    end
  end

  test "an old disabled snapshot cannot bypass a newly enabled factor" do
    user = insert(:user)
    current = enable_factor(user)

    assert {:error, :invalid_token} = MFA.disable(user, nil)

    assert Repo.get!(User, user.id).multi_factor_authentication_settings ==
             current.multi_factor_authentication_settings
  end

  test "disabling with a recovery code erases its hashes and TOTP secret" do
    user = active_user()

    with_mock TOTP, validate_token: fn _, _ -> {:error, :invalid_token} end do
      assert {:ok, disabled} = MFA.disable_totp(user, @code)
      assert disabled.multi_factor_authentication_settings.enabled == false
      assert disabled.multi_factor_authentication_settings.backup_codes == []
      assert disabled.multi_factor_authentication_settings.totp.secret == nil
    end
  end

  test "a current TOTP can authorize a settings mutation" do
    user = active_user()

    with_mock TOTP, validate_token: fn @secret, "123456" -> {:ok, :pass} end do
      assert {:ok, disabled} = MFA.disable(user, "123456")
      refute MFA.require?(disabled)
    end
  end

  test "a disabled account cannot mint recovery codes" do
    user = insert(:user)
    assert {:error, :invalid_token} = MFA.generate_backup_codes(user, "123456")
    refute MFA.require?(Repo.get!(User, user.id))
  end

  test "removing an already-disabled method remains idempotent" do
    user = insert(:user)
    assert {:ok, disabled} = MFA.disable_totp(user, nil)
    refute MFA.require?(disabled)
  end

  test "a missing persisted account does not reuse caller settings" do
    user = active_user()
    Repo.delete!(user)
    assert {:error, :invalid_token} = MFA.disable_totp(user, @code)
  end

  test "remote account settings are not a local MFA mutation authority" do
    user = insert(:user, local: false)
    assert {:error, :invalid_token} = MFA.disable(user, @code)
  end

  for code <- [nil, "", 42, %{}, [], String.duplicate("1", 65)] do
    test "rejects malformed mutation proof #{inspect(code)} without changing settings" do
      user = active_user()
      settings = user.multi_factor_authentication_settings

      assert {:error, :invalid_token} =
               MFA.generate_backup_codes(user, unquote(Macro.escape(code)))

      assert Repo.get!(User, user.id).multi_factor_authentication_settings == settings
    end
  end

  defp active_user, do: enable_factor(insert(:user))

  defp enable_factor(user) do
    settings = %Settings{
      enabled: true,
      totp: %Settings.TOTP{confirmed: true, secret: @secret},
      backup_codes: [Pbkdf2.hash_pwd_salt(@code)]
    }

    user
    |> Ecto.Changeset.change(multi_factor_authentication_settings: settings)
    |> Repo.update!()
  end
end

# end of mfa_mutation_authority_test.exs
