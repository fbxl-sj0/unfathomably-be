# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: test/pleroma/hashtag_identity_integrity_test.exs
# Covers canonical tag identity and independent SQL writers, not content parsing.

defmodule Pleroma.HashtagIdentityIntegrityTest do
  use ExUnit.Case, async: false

  import Ecto.Query

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Hashtag
  alias Pleroma.Repo

  setup tags do
    :ok = Sandbox.mode(Repo, :manual)
    unless tags[:independent_connections], do: Sandbox.checkout(Repo)
    :ok
  end

  test "scalar creation keeps c and c++ as distinct names" do
    assert {:ok, c} = Hashtag.get_or_create_by_name("c")
    assert {:ok, cpp} = Hashtag.get_or_create_by_name("c++")
    refute c.id == cpp.id
    assert c.name == "c"
    assert cpp.name == "c++"
  end

  test "batch creation keeps distinct names that an external slugger might collapse" do
    assert {:ok, tags} = Hashtag.get_or_create_by_names(["c", "c++"])
    assert MapSet.new(Enum.map(tags, & &1.name)) == MapSet.new(["c", "c++"])
    assert length(Enum.uniq_by(tags, & &1.id)) == 2
  end

  test "canonical case and whitespace variants reuse one scalar identity" do
    assert {:ok, first} = Hashtag.get_or_create_by_name(" C++ ")
    assert {:ok, repeated} = Hashtag.get_or_create_by_name("c++")
    assert first.id == repeated.id
  end

  test "scalar and batch creation reuse the existing identity" do
    assert {:ok, first} = Hashtag.get_or_create_by_name("c++")
    assert {:ok, [repeated]} = Hashtag.get_or_create_by_names([" C++ ", "c++"])
    assert repeated.id == first.id
  end

  test "accented names are not transliterated into another tag" do
    # U+00E9 is an e with an acute accent, not the plain ASCII e.
    accented = "caf" <> <<0x00E9::utf8>>
    assert {:ok, plain} = Hashtag.get_or_create_by_name("cafe")
    assert {:ok, separate} = Hashtag.get_or_create_by_name(accented)
    refute plain.id == separate.id
    assert separate.name == accented
  end

  test "malformed optional batch metadata does not merge valid distinct names" do
    assert {:ok, tags} = Hashtag.get_or_create_by_names([nil, " C ", %{}, "c++", " ", "c"])
    assert MapSet.new(Enum.map(tags, & &1.name)) == MapSet.new(["c", "c++"])
  end

  @tag :independent_connections
  test "independent scalar writers resolve the same new tag to one committed identity" do
    names = unique_names(1)
    cleanup_names(names)
    [name] = names
    results = independent_writers(fn _index -> Hashtag.get_or_create_by_name(name) end)
    assert Enum.all?(results, &match?({:ok, %Hashtag{}}, &1))
    assert length(Enum.uniq(Enum.map(results, fn {:ok, tag} -> tag.id end))) == 1

    Sandbox.unboxed_run(Repo, fn ->
      assert Repo.aggregate(from(tag in Hashtag, where: tag.name == ^name), :count) == 1
    end)
  end

  @tag :independent_connections
  test "independent batch writers share identities regardless of input order" do
    names = unique_names(2)
    cleanup_names(names)

    results =
      independent_writers(fn index ->
        batch = if index == 1, do: names, else: Enum.reverse(names)
        Hashtag.get_or_create_by_names(batch)
      end)

    assert Enum.all?(results, &match?({:ok, [_ | _]}, &1))
    identities = Enum.map(results, fn {:ok, tags} -> Map.new(tags, &{&1.name, &1.id}) end)
    assert [first, second] = identities
    assert first == second
    assert MapSet.new(Map.keys(first)) == MapSet.new(names)
  end

  defp unique_names(count) do
    prefix = "native138_" <> Integer.to_string(System.unique_integer([:positive]))
    Enum.map(1..count, &"#{prefix}_#{&1}")
  end

  defp cleanup_names(names) do
    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        Repo.delete_all(from(tag in Hashtag, where: tag.name in ^names))
      end)
    end)
  end

  defp independent_writers(operation) do
    parent = self()
    ref = make_ref()

    # These checkouts bypass the SQL sandbox transaction deliberately. Shared
    # sandbox Tasks would serialize on one connection and would not prove a race.
    tasks =
      Enum.map(1..2, fn index ->
        Task.async(fn ->
          :ok = Sandbox.checkout(Repo, sandbox: false)

          try do
            %{rows: [[backend_pid]]} = Repo.query!("SELECT pg_backend_pid()")
            send(parent, {:ready, ref, self(), backend_pid})

            receive do
              {:start, ^ref} -> operation.(index)
            after
              # Bound the barrier so a broken worker cannot leave a checkout open.
              5_000 -> raise "Independent hashtag writer did not start"
            end
          after
            Sandbox.checkin(Repo)
          end
        end)
      end)

    try do
      backends =
        Enum.map(tasks, fn task ->
          pid = task.pid
          assert_receive {:ready, ^ref, ^pid, backend_pid}, 5_000
          backend_pid
        end)

      assert length(Enum.uniq(backends)) == 2
      Enum.each(tasks, &send(&1.pid, {:start, ref}))
      Enum.map(tasks, &Task.await(&1, 10_000))
    after
      Enum.each(tasks, fn task ->
        if Process.alive?(task.pid), do: Task.shutdown(task, :brutal_kill)
      end)
    end
  end
end

# end of hashtag_identity_integrity_test.exs
