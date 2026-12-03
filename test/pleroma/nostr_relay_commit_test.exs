# Project: Unfathomably Nostr subscription maintenance
# File: nostr_relay_commit_test.exs
# Purpose: Keep derived relay subscriptions behind the owning SQL commit.
# Responsibilities: Actual sync requests, nesting, deduplication and rollback.
# Does not connect to relays or replace identity allocation and SQL behavior.

defmodule Pleroma.NostrRelayCommitTest do
  use Pleroma.DataCase, async: false

  alias Ecto.Multi
  alias Pleroma.Nostr.RelayManager
  alias Pleroma.Repo

  setup do
    # Observe the real public function's GenServer request without starting a
    # relay transport. The name is released when this test process terminates.
    assert Process.whereis(RelayManager) == nil
    assert Process.register(self(), RelayManager)
    :ok
  end

  test "an absent manager does not require a running repository" do
    Process.unregister(RelayManager)
    previous = Repo.get_dynamic_repo()
    Repo.put_dynamic_repo(:unstarted_relay_fixture)

    try do
      assert :ok = RelayManager.sync_now()
    after
      Repo.put_dynamic_repo(previous)
    end
  end

  test "a refresh outside a transaction is requested immediately" do
    assert :ok = RelayManager.sync_now()
    assert_received {:"$gen_cast", :sync}
  end

  test "nested refreshes wait for the outer commit and coalesce" do
    assert {:ok, :outer} =
             Repo.transaction(fn ->
               assert :ok = RelayManager.sync_now()

               assert {:ok, :inner} =
                        Repo.transaction(fn ->
                          assert :ok = RelayManager.sync_now()
                          :inner
                        end)

               refute_received {:"$gen_cast", :sync}
               :outer
             end)

    assert_received {:"$gen_cast", :sync}
    refute_received {:"$gen_cast", :sync}
  end

  test "an outer rollback discards its subscription refresh" do
    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               assert :ok = RelayManager.sync_now()
               Repo.rollback(:fixture_rollback)
             end)

    refute_received {:"$gen_cast", :sync}
  end

  test "a failed Multi discards its subscription refresh" do
    multi =
      Multi.new()
      |> Multi.run(:refresh, fn _repo, _changes ->
        assert :ok = RelayManager.sync_now()
        {:ok, :queued}
      end)
      |> Multi.run(:failure, fn _repo, _changes -> {:error, :fixture_failure} end)

    assert {:error, :failure, :fixture_failure, %{refresh: :queued}} = Repo.transaction(multi)
    refute_received {:"$gen_cast", :sync}
  end

  test "an exception discards the refresh without poisoning the next request" do
    assert_raise ArgumentError, "fixture failure", fn ->
      Repo.transaction(fn ->
        assert :ok = RelayManager.sync_now()
        raise ArgumentError, "fixture failure"
      end)
    end

    refute_received {:"$gen_cast", :sync}
    assert :ok = RelayManager.sync_now()
    assert_received {:"$gen_cast", :sync}
  end
end

# end of nostr_relay_commit_test.exs
