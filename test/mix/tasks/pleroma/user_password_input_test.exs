# Unfathomably operator account tests
# File: user_password_input_test.exs
# Purpose: Verify password redaction and explicit stdin account creation.
# Responsibilities: Safe diagnostics, option conflicts, and input failures.
# This file does not change password-reset delivery or production accounts.

defmodule Mix.Tasks.Pleroma.UserPasswordInputTest do
  use Pleroma.DataCase

  import ExUnit.CaptureIO
  import Pleroma.Factory

  alias Pleroma.User

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    :ok
  end

  setup_all do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    :ok
  end

  test "does not print a supplied argv password" do
    user = build(:user)
    secret = "unique operator secret"

    Mix.Tasks.Pleroma.User.run([
      "new",
      user.nickname,
      user.email,
      "--password",
      secret,
      "--assume-yes"
    ])

    assert_received {:mix_shell, :info, [message]}
    assert message =~ "[provided; not displayed]"
    refute message =~ secret
    assert %User{} = User.get_cached_by_nickname(user.nickname)
  end

  test "creates a user from CRLF stdin without disclosing the secret" do
    user = build(:user)

    output =
      capture_io([input: "piped operator secret\r\n"], fn ->
        Mix.Tasks.Pleroma.User.run([
          "new",
          user.nickname,
          user.email,
          "--password-stdin",
          "--assume-yes"
        ])
      end)

    refute output =~ "piped operator secret"
    assert_received {:mix_shell, :info, [message]}
    assert message =~ "[provided; not displayed]"
    refute message =~ "piped operator secret"
    assert %User{} = User.get_cached_by_nickname(user.nickname)
  end

  test "rejects conflicting password transports without including the value" do
    error =
      assert_raise Mix.Error, fn ->
        Mix.Tasks.Pleroma.User.run([
          "new",
          "operator",
          "operator@example.org",
          "--password",
          "do not disclose",
          "--password-stdin"
        ])
      end

    refute Exception.message(error) =~ "do not disclose"
    assert Exception.message(error) =~ "cannot be used together"
  end

  test "rejects an empty stdin secret before creating a user" do
    user = build(:user)

    capture_io([input: "\n"], fn ->
      assert_raise Mix.Error, ~r/Unable to read a password from stdin/, fn ->
        Mix.Tasks.Pleroma.User.run([
          "new",
          user.nickname,
          user.email,
          "--password-stdin",
          "--assume-yes"
        ])
      end
    end)

    refute User.get_cached_by_nickname(user.nickname)
  end
end

# end of user_password_input_test.exs
