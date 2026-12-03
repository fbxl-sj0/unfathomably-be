# Pleroma: A lightweight social networking server
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: repo_cache_commit_test.exs
# Purpose: Exercise real repository commit/rollback cache-effect boundaries.
# Responsibilities: Legacy/current APIs, nesting, Multi and failure cleanup.
# This file does not use production data or simulate a distributed cache.

defmodule Pleroma.RepoCacheCommitTest do
  use Pleroma.DataCase, async: false

  import ExUnit.CaptureLog

  alias Ecto.Multi
  alias Pleroma.Object
  alias Pleroma.Repo

  test "cache effects outside a transaction run immediately" do
    parent = self()

    assert {:ok, :done} =
             Repo.after_commit_cache(:immediate, fn ->
               send(parent, :immediate)
               {:ok, :done}
             end)

    assert_received :immediate
  end

  test "cache effects wait for the outer commit" do
    parent = self()

    assert {:ok, :committed} =
             Repo.transaction(fn ->
               assert {:ok, :deferred} =
                        Repo.after_commit_cache(:outer, fn -> send(parent, :outer) end)

               refute_received :outer
               :committed
             end)

    assert_received :outer
  end

  test "rollback discards queued cache effects" do
    parent = self()

    assert {:error, :rollback} =
             Repo.transaction(fn ->
               Repo.after_commit_cache(:rollback, fn -> send(parent, :rolled_back_effect) end)
               Repo.rollback(:rollback)
             end)

    refute_received :rolled_back_effect
  end

  test "exceptions discard the journal and leave the next call usable" do
    parent = self()

    assert_raise ArgumentError, "fixture rollback", fn ->
      Repo.transaction(fn ->
        Repo.after_commit_cache(:exception, fn -> send(parent, :exception_effect) end)
        raise ArgumentError, "fixture rollback"
      end)
    end

    refute_received :exception_effect
    Repo.after_commit_cache(:next, fn -> send(parent, :next_effect) end)
    assert_received :next_effect
  end

  test "successful nested transactions do not flush their own callbacks" do
    parent = self()

    assert {:ok, :outer} =
             Repo.transaction(fn ->
               assert {:ok, :inner} =
                        Repo.transaction(fn ->
                          Repo.after_commit_cache(:nested, fn -> send(parent, :nested_effect) end)
                          :inner
                        end)

               refute_received :nested_effect
               :outer
             end)

    assert_received :nested_effect
  end

  test "a nested rollback cannot publish inner or outer effects" do
    parent = self()

    result =
      Repo.transaction(fn ->
        Repo.after_commit_cache(:before, fn -> send(parent, :before_effect) end)

        assert {:error, :inner} =
                 Repo.transaction(fn ->
                   Repo.after_commit_cache(:inner, fn -> send(parent, :inner_effect) end)
                   Repo.rollback(:inner)
                 end)

        :outer
      end)

    assert match?({:error, _}, result)
    refute_received :before_effect
    refute_received :inner_effect
  end

  test "repeated cache keys retain only the final effect" do
    parent = self()

    assert {:ok, :ok} =
             Repo.transaction(fn ->
               Repo.after_commit_cache(:same, fn -> send(parent, :first_effect) end)
               Repo.after_commit_cache(:same, fn -> send(parent, :last_effect) end)
               :ok
             end)

    refute_received :first_effect
    assert_received :last_effect
  end

  test "legacy repository callbacks still receive the repository argument" do
    parent = self()

    assert {:ok, :legacy} =
             Repo.transaction(fn repo ->
               assert repo == Repo
               repo.after_commit_cache(:legacy, fn -> send(parent, :legacy_effect) end)
               :legacy
             end)

    assert_received :legacy_effect
  end

  test "transact preserves the tagged success contract" do
    parent = self()

    assert {:ok, :current} =
             Repo.transact(fn ->
               Repo.after_commit_cache(:current, fn -> send(parent, :current_effect) end)
               {:ok, :current}
             end)

    assert_received :current_effect
  end

  test "successful Multi effects wait until all operations succeed" do
    parent = self()

    multi =
      Multi.new()
      |> Multi.run(:first, fn repo, _changes ->
        repo.after_commit_cache(:multi, fn -> send(parent, :multi_effect) end)
        {:ok, :first}
      end)
      |> Multi.run(:second, fn _repo, %{first: :first} ->
        refute_received :multi_effect
        {:ok, :second}
      end)

    assert {:ok, %{first: :first, second: :second}} = Repo.transaction(multi)
    assert_received :multi_effect
  end

  test "failed Multi preserves its result and discards earlier effects" do
    parent = self()

    multi =
      Multi.new()
      |> Multi.run(:first, fn repo, _changes ->
        repo.after_commit_cache(:failed_multi, fn -> send(parent, :failed_multi_effect) end)
        {:ok, :first}
      end)
      |> Multi.run(:second, fn _repo, %{first: :first} -> {:error, :rejected} end)

    assert {:error, :second, :rejected, %{first: :first}} = Repo.transaction(multi)
    refute_received :failed_multi_effect
  end

  test "failed cache callbacks are logged without claiming a database rollback" do
    id = "https://private.invalid/native146/" <> Ecto.UUID.generate()

    log =
      capture_log(fn ->
        assert {:ok, :committed} =
                 Repo.transaction(fn ->
                   Repo.insert!(%Object{
                     data: %{"id" => id, "type" => "Note", "content" => "committed"}
                   })

                   Repo.after_commit_cache(:broken, fn -> raise "fixture cache failure" end)
                   :committed
                 end)
      end)

    assert log =~ "Cache callback failed after commit"
    assert log =~ "fixture cache failure"
    assert Object.get_by_ap_id(id).data["content"] == "committed"
  end
end

# end of repo_cache_commit_test.exs
