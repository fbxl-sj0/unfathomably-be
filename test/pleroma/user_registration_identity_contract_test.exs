# Project: Unfathomably registration identity contracts
# File: user_registration_identity_contract_test.exs
# Purpose: Exercise database-backed identity uniqueness across signup paths.
# Responsibilities: Case-insensitive constraints, safe conflicts and preserved input.
# Does not contact LDAP, send mail, publish activities or migrate production.

defmodule Pleroma.UserRegistrationIdentityContractTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Repo
  alias Pleroma.User

  import Pleroma.Factory

  test "nickname and email retain case-insensitive unique database identities" do
    assert Repo.query!("""
           SELECT column_name, udt_name FROM information_schema.columns
           WHERE table_schema = 'public' AND table_name = 'users'
             AND column_name IN ('email', 'nickname') ORDER BY column_name
           """).rows == [["email", "citext"], ["nickname", "citext"]]

    assert Repo.query!("""
           SELECT count(*) FROM pg_indexes WHERE schemaname = 'public'
             AND tablename = 'users'
             AND indexname IN ('users_email_index', 'users_nickname_index')
             AND indexdef LIKE 'CREATE UNIQUE INDEX%'
           """).rows == [[2]]
  end

  for mode <- [:password, :ldap], field <- [:nickname, :email] do
    test "#{mode} registration returns a changeset for a case-variant #{field}" do
      field = unquote(field)
      existing = insert(:user, nickname: "ExistingReader", email: "Existing.Local@Example.test")
      value = existing |> Map.fetch!(field) |> String.upcase()
      changeset = registration(unquote(mode), %{field => value})

      assert changeset.valid?
      assert {:error, rejected} = Repo.insert(changeset)
      assert "has already been taken" in errors_on(rejected)[field]
    end
  end

  test "LDAP email uniqueness handles an insertion after the changeset was prepared" do
    changeset = registration(:ldap, %{email: "Late.Reader@Example.test"})
    assert changeset.valid?
    insert(:user, email: "late.reader@example.test")

    assert {:error, rejected} = Repo.insert(changeset)
    assert "has already been taken" in errors_on(rejected).email
  end

  for mode <- [:password, :ldap] do
    test "#{mode} registration preserves valid nickname and email spelling" do
      changeset = registration(unquote(mode), %{})
      assert {:ok, user} = Repo.insert(changeset)
      assert user.nickname == "NewReader"
      assert user.email == "Reader.Local@Example.test"
    end

    test "#{mode} registration rejects structured identity fields without string coercion" do
      changeset =
        registration(unquote(mode), %{nickname: ["reader"], email: %{value: "a@b.test"}})

      refute changeset.valid?
      assert errors_on(changeset).nickname
      assert errors_on(changeset).email
    end
  end

  test "LDAP registration still permits accounts without an email address" do
    assert {:ok, user} = registration(:ldap, %{email: nil}) |> Repo.insert()
    assert is_nil(user.email)
  end

  defp registration(mode, overrides) do
    params =
      Map.merge(
        %{
          name: "Reader",
          nickname: "NewReader",
          email: "Reader.Local@Example.test",
          password: "registration-test-password",
          password_confirmation: "registration-test-password"
        },
        overrides
      )

    case mode do
      :password -> User.register_changeset(%User{}, params, confirmed: true, approved: true)
      :ldap -> User.register_changeset_ldap(%User{}, Map.put(params, :password, nil))
    end
  end
end

# end of user_registration_identity_contract_test.exs
