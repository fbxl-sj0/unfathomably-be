# Project: Unfathomably transient stream commit contracts
# File: repo_stream_commit_test.exs
# Purpose: Exercise stream publication against actual repository boundaries.
# Responsibilities: Rollback, nesting, coalescing, cache ordering and failures.
# This file does not implement or claim durable federation delivery.

defmodule Pleroma.RepoStreamCommitTest do
  use Pleroma.DataCase, async: false

  import ExUnit.CaptureLog

  alias Ecto.Multi
  alias Pleroma.Repo

  test "stream effects outside a transaction run immediately" do
    parent = self()

    assert {:ok, :sent} =
             Repo.after_commit_stream(:immediate, fn ->
               send(parent, :sent)
               {:ok, :sent}
             end)

    assert_received :sent
  end

  test "stream effects wait for the outer commit" do
    parent = self()

    assert {:ok, :done} =
             Repo.transaction(fn ->
               assert {:ok, :deferred} =
                        Repo.after_commit_stream(:outer, fn -> send(parent, :sent) end)

               refute_received :sent
               :done
             end)

    assert_received :sent
  end

  test "rollback discards stream effects" do
    parent = self()

    assert {:error, :fixture_rollback} =
             Repo.transaction(fn ->
               Repo.after_commit_stream(:rollback, fn -> send(parent, :sent) end)
               Repo.rollback(:fixture_rollback)
             end)

    refute_received :sent
  end

  test "exceptions discard streams and leave the next transaction usable" do
    parent = self()

    assert_raise ArgumentError, "fixture exception", fn ->
      Repo.transaction(fn ->
        Repo.after_commit_stream(:exception, fn -> send(parent, :discarded) end)
        raise ArgumentError, "fixture exception"
      end)
    end

    refute_received :discarded
    Repo.after_commit_stream(:next, fn -> send(parent, :next) end)
    assert_received :next
  end

  test "successful nested transactions do not announce their intermediate state" do
    parent = self()

    assert {:ok, :done} =
             Repo.transaction(fn ->
               assert {:ok, :inner} =
                        Repo.transaction(fn ->
                          Repo.after_commit_stream(:nested, fn -> send(parent, :sent) end)
                          :inner
                        end)

               refute_received :sent
               :done
             end)

    assert_received :sent
  end

  test "nested rollback discards both inner and outer streams" do
    parent = self()

    result =
      Repo.transaction(fn ->
        Repo.after_commit_stream(:outer, fn -> send(parent, :outer) end)

        assert {:error, :inner} =
                 Repo.transaction(fn ->
                   Repo.after_commit_stream(:inner, fn -> send(parent, :inner) end)
                   Repo.rollback(:inner)
                 end)

        :done
      end)

    assert match?({:error, _}, result)
    refute_received :outer
    refute_received :inner
  end

  test "the final callback wins for a repeated stream key" do
    parent = self()

    Repo.transaction(fn ->
      Repo.after_commit_stream(:same, fn -> send(parent, :first) end)
      Repo.after_commit_stream(:same, fn -> send(parent, :last) end)
    end)

    refute_received :first
    assert_received :last
  end

  test "all cache effects finish before stream publication regardless of registration order" do
    parent = self()

    Repo.transaction(fn ->
      Repo.after_commit_stream(:stream, fn ->
        send(parent, {:stream_observed, Process.get(:native149_ready)})
      end)

      Repo.after_commit_cache(:cache, fn -> Process.put(:native149_ready, true) end)
    end)

    assert_received {:stream_observed, true}
    Process.delete(:native149_ready)
  end

  test "an executed Multi failure discards cache and stream effects" do
    parent = self()

    multi =
      Multi.new()
      |> Multi.run(:first, fn _repo, _changes ->
        Repo.after_commit_cache(:cache, fn -> send(parent, :cache) end)
        Repo.after_commit_stream(:stream, fn -> send(parent, :stream) end)
        {:ok, :first}
      end)
      |> Multi.run(:second, fn _repo, %{first: :first} -> {:error, :rejected} end)

    assert {:error, :second, :rejected, %{first: :first}} = Repo.transaction(multi)
    refute_received :cache
    refute_received :stream
  end

  test "returned stream failures are logged without changing successful SQL results" do
    log =
      capture_log(fn ->
        assert {:ok, :committed} =
                 Repo.transaction(fn ->
                   Repo.after_commit_stream(:failed, fn -> {:error, :fixture_disconnected} end)
                   :committed
                 end)
      end)

    assert log =~ "Stream callback failed after commit"
    assert log =~ "fixture_disconnected"
  end

  test "cache failure does not suppress the final reload event" do
    parent = self()

    log =
      capture_log(fn ->
        Repo.transaction(fn ->
          Repo.after_commit_cache(:failed_cache, fn -> raise "fixture cache failure" end)
          Repo.after_commit_stream(:reload, fn -> send(parent, :reload) end)
        end)
      end)

    assert log =~ "Cache callback failed after commit"
    assert_received :reload
  end

  test "thrown stream failures are bounded diagnostics rather than transaction exceptions" do
    log =
      capture_log(fn ->
        assert {:ok, :committed} =
                 Repo.transaction(fn ->
                   Repo.after_commit_stream(:throw, fn -> throw(:fixture_throw) end)
                   :committed
                 end)
      end)

    assert log =~ "Stream callback failed after commit"
    assert log =~ "fixture_throw"
  end
end

# end of repo_stream_commit_test.exs
