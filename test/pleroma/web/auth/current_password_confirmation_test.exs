# Project: Unfathomably sensitive account confirmation
# File: current_password_confirmation_test.exs
# Purpose: Prove credential confirmation uses current state and provider proof.
# Responsibilities: Stale credentials, LDAP binds, identity and lifecycle checks.
# Does not contact a directory, provision accounts or exercise production data.

defmodule Pleroma.Web.Auth.CurrentPasswordConfirmationTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query, only: [where: 2]
  import Mock
  import Pleroma.Factory

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.Auth.Authenticator
  alias Pleroma.Web.Auth.LDAPAuthenticator
  alias Pleroma.Web.Auth.PleromaAuthenticator
  alias Pleroma.Web.CommonAPI.Utils

  @moduletag capture_log: true
  @invalid {:error, "Invalid password."}

  # These fixtures deliberately do not implement a login interface. Confirmation
  # callbacks execute in the caller, so process-local proof functions cannot leak
  # into other tests or require global authenticator mocks.
  defmodule ConfirmationBackend do
    def confirm_current_password(user, password),
      do: Process.get({__MODULE__, :proof}).(user, password)

    def get_user(_conn), do: raise("confirmation must not call login")
  end

  defmodule LegacyBackend do
    def get_user(_conn), do: raise("legacy confirmation must not call login")
  end

  setup do
    Gettext.put_locale(Pleroma.Web.Gettext, "en")
    clear_config(Authenticator, PleromaAuthenticator)
    {:ok, user: insert(:user)}
  end

  test "a stale cached password cannot confirm after the database password changes", %{user: user} do
    assert User.get_cached_by_id(user.id).password_hash == user.password_hash
    hash = Pleroma.Password.Pbkdf2.hash_pwd_salt("changed-secret")
    {1, _} = Repo.update_all(where(User, id: ^user.id), set: [password_hash: hash])
    assert Utils.confirm_current_password(user, "test") == @invalid
  end

  test "the current database password works despite an older profile cache", %{user: user} do
    assert User.get_cached_by_id(user.id).password_hash == user.password_hash
    hash = Pleroma.Password.Pbkdf2.hash_pwd_salt("changed-secret")
    {1, _} = Repo.update_all(where(User, id: ^user.id), set: [password_hash: hash])

    assert {:ok, %User{password_hash: ^hash}} =
             Utils.confirm_current_password(user, "changed-secret")
  end

  test "LDAP confirms a directory-only password without a local hash or provisioning", %{
    user: user
  } do
    {1, _} = Repo.update_all(where(User, id: ^user.id), set: [password_hash: nil])
    count = Repo.aggregate(User, :count, :id)

    with_ldap_bind(:ok, fn ->
      assert {:ok, %User{id: id, password_hash: nil}} =
               Utils.confirm_current_password(user, "directory-only")

      assert id == user.id
      assert_received {:directory_bind, "cn=" <> _dn, "directory-only"}
      assert Repo.aggregate(User, :count, :id) == count
    end)
  end

  test "LDAP rejection cannot fall back to a matching local hash", %{user: user} do
    with_ldap_bind({:error, :invalidCredentials}, fn ->
      assert Utils.confirm_current_password(user, "test") == @invalid
      assert_received {:directory_bind, _dn, "test"}
    end)
  end

  test "a provider proving another identity cannot confirm this account", %{user: user} do
    other = insert(:user)
    use_confirmation_backend(fn _current, _password -> {:ok, other} end)
    assert Utils.confirm_current_password(user, "test") == @invalid
  end

  test "provider errors never downgrade to local password proof", %{user: user} do
    use_confirmation_backend(fn _current, _password -> {:error, :directory_unavailable} end)
    assert Utils.confirm_current_password(user, "test") == @invalid
  end

  test "a deactivated database account cannot confirm through an older cached profile", %{
    user: user
  } do
    assert User.get_cached_by_id(user.id).is_active
    {1, _} = Repo.update_all(where(User, id: ^user.id), set: [is_active: false])
    assert Utils.confirm_current_password(user, "test") == @invalid
  end

  test "remote database identities cannot be confirmed as local accounts", %{user: user} do
    User.get_cached_by_id(user.id)
    {1, _} = Repo.update_all(where(User, id: ^user.id), set: [local: false])
    assert Utils.confirm_current_password(user, "test") == @invalid
  end

  test "deleted accounts cannot confirm through a cached profile", %{user: user} do
    User.get_cached_by_id(user.id)
    {1, _} = Repo.delete_all(where(User, id: ^user.id))
    assert Utils.confirm_current_password(user, "test") == @invalid
  end

  test "confirmation returns current state rather than the provider snapshot", %{user: user} do
    use_confirmation_backend(fn current, password ->
      assert current.id == user.id and password == "test"
      {1, _} = Repo.update_all(where(User, id: ^current.id), set: [name: "Current after proof"])
      {:ok, current}
    end)

    assert {:ok, %User{name: "Current after proof"}} =
             Utils.confirm_current_password(user, "test")
  end

  test "an account disabled during provider proof is rejected", %{user: user} do
    use_confirmation_backend(fn current, _password ->
      {1, _} = Repo.update_all(where(User, id: ^current.id), set: [is_active: false])
      {:ok, current}
    end)

    assert Utils.confirm_current_password(user, "test") == @invalid
  end

  test "legacy custom authenticators retain pure current local-password confirmation", %{
    user: user
  } do
    clear_config(Authenticator, LegacyBackend)
    assert {:ok, %User{id: id}} = Utils.confirm_current_password(user, "test")
    assert id == user.id
    assert Utils.confirm_current_password(user, "incorrect") == @invalid
  end

  test "malformed or empty proof cannot call the configured provider", %{user: user} do
    use_confirmation_backend(fn _current, _password -> raise "invalid proof reached provider" end)

    for password <- [nil, "", %{}, [], 123] do
      assert Utils.confirm_current_password(user, password) == @invalid
    end

    assert Utils.confirm_current_password(nil, "test") == @invalid
  end

  test "native confirmation retains successful Argon2 migration", %{user: user} do
    hash = Argon2.hash_pwd_salt("migrate-secret")
    {1, _} = Repo.update_all(where(User, id: ^user.id), set: [password_hash: hash])

    assert {:ok, %User{password_hash: "$pbkdf2" <> _}} =
             Utils.confirm_current_password(user, "migrate-secret")
  end

  defp use_confirmation_backend(callback) do
    clear_config(Authenticator, ConfirmationBackend)
    Process.put({ConfirmationBackend, :proof}, callback)
  end

  defp with_ldap_bind(outcome, callback) do
    clear_config(Authenticator, LDAPAuthenticator)

    clear_config(:ldap,
      enabled: true,
      host: "localhost",
      port: 389,
      ssl: false,
      tls: false,
      uid: "cn",
      base: "dc=example,dc=test"
    )

    # Only the transport boundary is stubbed. The real LDAP confirmation path
    # performs its bind and cleanup. An unexpected search/registration cannot
    # use these three mock functions, and would fail the test.
    with_mock :eldap, [],
      open: fn _hosts, _options -> {:ok, self()} end,
      simple_bind: fn _connection, dn, password ->
        send(self(), {:directory_bind, dn, password})
        outcome
      end,
      close: fn _connection ->
        send(self(), :directory_closed)
        :ok
      end do
      result = callback.()
      assert_received :directory_closed
      result
    end
  end
end

# end of current_password_confirmation_test.exs
