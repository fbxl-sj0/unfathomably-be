# Project: Unfathomably registration integrity
# File: invite_concurrency_contract_test.exs
# Purpose: Prove invitation ownership across independent SQL connections.
# Covers real row-lock contention, capacity and rollback, not HA or HTTP delivery.

defmodule Pleroma.Web.TwitterAPI.InviteConcurrencyContractTest do
  use Pleroma.DataCase, async: false

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.UserInviteToken
  alias Pleroma.Web.TwitterAPI.TwitterAPI
  alias Pleroma.Webhook.Notify

  import Mock

  setup do
    clear_config([:instance, :registrations_open], false)
    clear_config([:instance, :account_activation_required], false)
    clear_config([:instance, :account_approval_required], false)
    :ok
  end

  test "two SQL sessions cannot spend the same final invitation use" do
    contend(false)
  end

  test "a failed locked claimant leaves capacity for the waiting SQL session" do
    contend(true)
  end

  defp contend(fail_first) do
    # Shared Sandbox ownership would serialize apparent concurrency on one
    # physical connection. Check out separate sessions and observe the actual
    # PostgreSQL blocker before permitting the first registration to finish.
    Sandbox.unboxed_run(Repo, fn ->
      suffix = Ecto.UUID.generate() |> String.replace("-", "") |> String.slice(0, 12)
      first_name = "invite_" <> suffix <> "a"
      second_name = "invite_" <> suffix <> "b"
      names = [first_name, second_name]
      {:ok, invite} = UserInviteToken.create_invite(%{max_use: 1})
      owner = self()

      try do
        with_mocks [
          {User, [:passthrough], post_register_action: fn user -> {:ok, user} end},
          {UserInviteToken, [:passthrough],
           update_usage!: fn current ->
             if Process.get(:invite_first_claimant) do
               assert Repo.in_transaction?()
               assert %User{} = Repo.get_by(User, nickname: first_name)
               send(owner, {:inserted_first, self()})

               receive do
                 :release_invite_claim -> :ok
               after
                 10_000 -> raise "invitation contention release deadline exceeded"
               end

               if fail_first do
                 raise "controlled invitation accounting rollback"
               end
             end

             :meck.passthrough([current])
           end},
          {Notify, [], trigger_webhooks: fn _user, _event -> [] end}
        ] do
          first = claimant(invite, first_name, owner, :first)
          # Keep the optional second task available to cleanup even if an
          # assertion fails before both handles exist. This state is test-local.
          second_key = make_ref()
          Process.put(second_key, nil)

          try do
            assert_receive {:sql_session, :first, first_sql}, 10_000
            assert_receive {:inserted_first, first_pid}, 10_000
            assert first_pid == first.pid
            second = claimant(invite, second_name, owner, :second)
            Process.put(second_key, second)
            assert_receive {:sql_session, :second, second_sql}, 10_000
            refute first_sql == second_sql
            assert_sql_waiter(second_sql, first_sql)
            send(first.pid, :release_invite_claim)
            first_result = Task.await(first, 15_000)
            second_result = Task.await(second, 15_000)

            if fail_first do
              assert {:accounting_rollback, "controlled invitation accounting rollback"} =
                       first_result

              assert {:ok, ^second_name, _id} = second_result
              refute Repo.get_by(User, nickname: first_name)
            else
              assert {:ok, ^first_name, _id} = first_result
              assert {:error, "Expired token"} = second_result
              refute Repo.get_by(User, nickname: second_name)
            end

            current = Repo.get!(UserInviteToken, invite.id)
            assert current.uses == 1
            assert current.used
            assert Repo.aggregate(from(user in User, where: user.nickname in ^names), :count) == 1
          after
            send(first.pid, :release_invite_claim)
            Task.shutdown(first, :brutal_kill)

            if second = Process.delete(second_key) do
              Task.shutdown(second, :brutal_kill)
            end
          end
        end
      after
        # Unboxed rows commit. Remove only this UUID-owned pair and invitation
        # after both test-owned connections have finished or rolled back.
        Repo.delete_all(from(user in User, where: user.nickname in ^names))
        Repo.delete_all(from(token in UserInviteToken, where: token.id == ^invite.id))
      end
    end)
  end

  defp claimant(invite, nickname, owner, role) do
    Task.async(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        Process.put(:invite_first_claimant, role == :first)
        %{rows: [[sql_pid]]} = Repo.query!("SELECT pg_backend_pid()")
        send(owner, {:sql_session, role, sql_pid})

        try do
          case TwitterAPI.register_user(%{
                 username: nickname,
                 email: nickname <> "@example.com",
                 password: "Correct-Horse-Invite-Contract!",
                 token: invite.token
               }) do
            # Task failure mailboxes must not expose a complete User struct,
            # which contains credentials even for an isolated test account.
            {:ok, %User{nickname: name, id: id}} -> {:ok, name, id}
            other -> other
          end
        rescue
          error in RuntimeError -> {:accounting_rollback, error.message}
        end
      end)
    end)
  end

  defp assert_sql_waiter(waiter, blocker) do
    locked =
      Enum.reduce_while(1..100, false, fn _, _ ->
        %{rows: [[blockers]]} = Repo.query!("SELECT pg_blocking_pids($1)", [waiter])

        if blocker in blockers do
          {:halt, true}
        else
          Process.sleep(20)
          {:cont, false}
        end
      end)

    assert locked, "the second native signup never waited on the first SQL claim"
  end
end

# end of invite_concurrency_contract_test.exs
