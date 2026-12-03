# Unfathomably BE
# File: invite_transaction_contract_test.exs
# Qualify the existing SQL-owned invitation claim and registration rollback.
# Owns native signup cases, not independent-connection or HA concurrency proof.

defmodule Pleroma.Web.TwitterAPI.InviteTransactionContractTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserInviteToken
  alias Pleroma.Web.TwitterAPI.TwitterAPI
  alias Pleroma.Webhook.Notify

  import Mock
  import Pleroma.Factory

  setup do
    clear_config([:instance, :registrations_open], false)
    clear_config([:instance, :account_activation_required], false)
    clear_config([:instance, :account_approval_required], false)
    :ok
  end

  test "a failed registration preserves the one-time claim" do
    existing = insert(:user)
    {:ok, invite} = UserInviteToken.create_invite()

    with_registration_io(fn ->
      assert {:error, _reason} = signup(invite, existing.nickname)
    end)

    current = Repo.get!(UserInviteToken, invite.id)
    refute current.used
    assert current.uses == 0
  end

  test "a committed one-time claim cannot be replayed" do
    {:ok, invite} = UserInviteToken.create_invite()

    with_registration_io(fn ->
      assert {:ok, first} = signup(invite, "invitefirst191")
      assert {:error, "Expired token"} = signup(invite, "invitesecond191")
      assert Repo.get!(User, first.id)
    end)

    assert Repo.get!(UserInviteToken, invite.id).used
    refute Repo.get_by(User, nickname: "invitesecond191")
  end

  test "reusable claims read current usage rather than caller snapshots" do
    {:ok, invite} = UserInviteToken.create_invite(%{max_use: 2})

    with_registration_io(fn ->
      assert {:ok, _} = signup(invite, "inviteuseone191")
      assert {:ok, _} = signup(invite, "inviteusetwo191")
      assert {:error, "Expired token"} = signup(invite, "inviteusethree191")
    end)

    current = Repo.get!(UserInviteToken, invite.id)
    assert current.uses == 2
    assert current.used
    refute Repo.get_by(User, nickname: "inviteusethree191")
  end

  test "a revoked invitation cannot be admitted through an old snapshot" do
    {:ok, invite} = UserInviteToken.create_invite()
    assert {:ok, _} = UserInviteToken.update_invite(invite, %{used: true})

    with_registration_io(fn ->
      assert {:error, "Expired token"} = signup(invite, "inviterevoked191")
    end)

    refute Repo.get_by(User, nickname: "inviterevoked191")
  end

  test "expired date-limited invitations cannot create an account" do
    {:ok, invite} = UserInviteToken.create_invite(%{expires_at: Date.add(Date.utc_today(), -1)})

    with_registration_io(fn ->
      assert {:error, "Expired token"} = signup(invite, "inviteexpired191")
    end)

    refute Repo.get_by(User, nickname: "inviteexpired191")
  end

  test "date-only invitations retain their through-today reusable policy" do
    {:ok, invite} = UserInviteToken.create_invite(%{expires_at: Date.utc_today()})

    with_registration_io(fn ->
      assert {:ok, _} = signup(invite, "invitedateone191")
      assert {:ok, _} = signup(invite, "invitedatetwo191")
    end)

    current = Repo.get!(UserInviteToken, invite.id)
    refute current.used
    assert current.uses == 0
  end

  test "a failed reusable signup leaves capacity for a corrected retry" do
    existing = insert(:user)
    {:ok, invite} = UserInviteToken.create_invite(%{max_use: 1})

    with_registration_io(fn ->
      assert {:error, _} = signup(invite, existing.nickname)
      assert Repo.get!(UserInviteToken, invite.id).uses == 0
      assert {:ok, _} = signup(invite, "invitecorrected191")
    end)

    assert Repo.get!(UserInviteToken, invite.id).uses == 1
  end

  test "invitation accounting exceptions roll back the account and invitation together" do
    {:ok, invite} = UserInviteToken.create_invite()

    with_mocks [
      {UserInviteToken, [:passthrough],
       update_usage!: fn _invite ->
         assert %User{} = Repo.get_by(User, nickname: "inviterollback191")
         raise RuntimeError, "controlled invitation accounting failure"
       end},
      {Notify, [], trigger_webhooks: fn _user, _event -> [] end}
    ] do
      assert_raise RuntimeError, "controlled invitation accounting failure", fn ->
        signup(invite, "inviterollback191")
      end
    end

    refute Repo.get_by(User, nickname: "inviterollback191")
    refute Repo.get!(UserInviteToken, invite.id).used
  end

  defp signup(invite, username) do
    TwitterAPI.register_user(%{
      username: username,
      email: username <> "@example.com",
      password: "Correct-Horse-Stage191!",
      token: invite.token
    })
  end

  # Preserve real changeset validation, account insertion and invite updates;
  # only post-registration mail/federation work is replaced in this SQL suite.
  defp with_registration_io(callback) do
    with_mocks [
      {User, [:passthrough], post_register_action: fn user -> {:ok, user} end},
      {Notify, [], trigger_webhooks: fn _user, _event -> [] end}
    ] do
      callback.()
    end
  end
end

# end of invite_transaction_contract_test.exs
