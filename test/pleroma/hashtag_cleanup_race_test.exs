# Unfathomably: hashtag_cleanup_race_test.exs
# Checks tag retention and real two-connection follow/cleanup serialization.
# This suite uses the isolated test database, not production federation data.

defmodule Pleroma.HashtagCleanupRaceTest do
  use Pleroma.DataCase, async: false

  import Ecto.Query
  import Pleroma.Factory

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Hashtag
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.User.HashtagFollow
  alias Pleroma.Workers.Cron.HashtagsCleanupWorker

  # Bound lock observations and transaction handshakes so a broken lock order
  # fails the test rather than leaving a worker waiting indefinitely.
  @lock_wait_ms 5_000
  @lock_poll_ms 10

  test "empty candidates are a no-op" do
    assert {:ok, 0} = Hashtag.delete_unreferenced([])
  end

  test "removes a tag with neither posts nor followers" do
    tag = insert(:hashtag)
    assert {:ok, 1} = Hashtag.delete_unreferenced([tag.id])
    refute Repo.get(Hashtag, tag.id)
  end

  test "keeps a tag referenced by a post" do
    tag = insert(:hashtag)
    object = insert(:note)
    Repo.insert_all("hashtags_objects", [%{hashtag_id: tag.id, object_id: object.id}])

    assert {:ok, 0} = Hashtag.delete_unreferenced([tag.id])
    assert Repo.get(Hashtag, tag.id)
  end

  test "keeps a followed tag with no posts" do
    user = insert(:user)
    tag = insert(:hashtag)
    assert {:ok, follow} = HashtagFollow.new(user, tag)

    assert {:ok, 0} = Hashtag.delete_unreferenced([tag.id])
    assert Repo.get(Hashtag, tag.id)
    assert Repo.get(HashtagFollow, follow.id)
  end

  test "unlinking the last post preserves a followed tag" do
    user = insert(:user)
    tag = insert(:hashtag)
    object = insert(:note)
    Repo.insert_all("hashtags_objects", [%{hashtag_id: tag.id, object_id: object.id}])
    assert {:ok, follow} = HashtagFollow.new(user, tag)

    assert {:ok, 1, 0} = Hashtag.unlink(object)
    assert Repo.get(Hashtag, tag.id)
    assert Repo.get(HashtagFollow, follow.id)
  end

  test "normalization reuses the tag identity and its subscription" do
    user = insert(:user)
    assert {:ok, tag} = Hashtag.get_or_create_by_name("  MixedCase  ")
    assert {:ok, follow} = HashtagFollow.new(user, tag)
    assert {:ok, same_tag} = Hashtag.get_or_create_by_name("mixedcase")

    assert same_tag.id == tag.id
    assert HashtagFollow.get(user, same_tag).id == follow.id
  end

  test "a stale tag yields an ordinary follow error" do
    user = insert(:user)
    tag = insert(:hashtag)
    assert {:ok, 1} = Hashtag.delete_unreferenced([tag.id])

    assert {:error, :hashtag_not_found} = HashtagFollow.new(user, tag)
  end

  test "a direct stale-tag changeset reports its foreign key error" do
    user = insert(:user)
    tag = insert(:hashtag)
    Repo.delete!(tag)

    changeset = HashtagFollow.changeset(%HashtagFollow{}, %{user_id: user.id, hashtag_id: tag.id})
    assert {:error, invalid} = Repo.insert(changeset)
    assert invalid.errors[:hashtag_id]
  end

  test "cleanup waits for a concurrent follow and preserves it" do
    with_committed_pair(fn user, tag ->
      follow = hold_transaction(:follow_locked, fn -> HashtagFollow.new(user, tag) end)
      assert_receive {:follow_locked, follow_pid, follow_backend, {:ok, row}}, @lock_wait_ms
      cleanup = start_operation(:cleanup_started, fn -> Hashtag.delete_unreferenced([tag.id]) end)

      try do
        assert_receive {:cleanup_started, cleanup_backend}, @lock_wait_ms
        assert_blocked_by(cleanup_backend, follow_backend)
        send(follow_pid, :commit)

        assert {:ok, {:ok, _}} = Task.await(follow, @lock_wait_ms)
        assert {:ok, 0} = Task.await(cleanup, @lock_wait_ms)
        assert Repo.get(Hashtag, tag.id)
        assert Repo.get(HashtagFollow, row.id)
      after
        Task.shutdown(follow, :brutal_kill)
        Task.shutdown(cleanup, :brutal_kill)
      end
    end)
  end

  test "a follow waits for cleanup and fails normally if cleanup wins" do
    with_committed_pair(fn user, tag ->
      cleanup = hold_transaction(:cleanup_locked, fn -> Hashtag.delete_unreferenced([tag.id]) end)
      assert_receive {:cleanup_locked, cleanup_pid, cleanup_backend, {:ok, 1}}, @lock_wait_ms
      follow = start_operation(:follow_started, fn -> HashtagFollow.new(user, tag) end)

      try do
        assert_receive {:follow_started, follow_backend}, @lock_wait_ms
        assert_blocked_by(follow_backend, cleanup_backend)
        send(cleanup_pid, :commit)

        assert {:ok, {:ok, 1}} = Task.await(cleanup, @lock_wait_ms)
        assert {:error, :hashtag_not_found} = Task.await(follow, @lock_wait_ms)
        refute Repo.get(Hashtag, tag.id)
      after
        Task.shutdown(cleanup, :brutal_kill)
        Task.shutdown(follow, :brutal_kill)
      end
    end)
  end

  test "the scheduled janitor preserves a follow committed after candidate selection" do
    with_committed_pair(fn user, tag ->
      old =
        NaiveDateTime.utc_now()
        |> NaiveDateTime.add(-2 * 24 * 60 * 60, :second)
        |> NaiveDateTime.truncate(:second)

      Repo.update_all(from(row in Hashtag, where: row.id == ^tag.id), set: [updated_at: old])

      follow = hold_transaction(:janitor_follow_locked, fn -> HashtagFollow.new(user, tag) end)

      assert_receive {:janitor_follow_locked, follow_pid, follow_backend, {:ok, row}},
                     @lock_wait_ms

      janitor =
        start_operation(:janitor_started, fn -> HashtagsCleanupWorker.perform(%Oban.Job{}) end)

      try do
        assert_receive {:janitor_started, janitor_backend}, @lock_wait_ms
        assert_blocked_by(janitor_backend, follow_backend)
        send(follow_pid, :commit)

        assert {:ok, {:ok, _}} = Task.await(follow, @lock_wait_ms)
        assert {:ok, %{hashtags: _}} = Task.await(janitor, @lock_wait_ms)
        assert Repo.get(Hashtag, tag.id)
        assert Repo.get(HashtagFollow, row.id)
      after
        Task.shutdown(follow, :brutal_kill)
        Task.shutdown(janitor, :brutal_kill)
      end
    end)
  end

  defp with_committed_pair(operation) do
    suffix = Ecto.UUID.generate() |> String.replace("-", "")

    {:ok, {user, tag}} =
      Sandbox.unboxed_run(Repo, fn ->
        insert_committed_pair(suffix)
      end)

    # ExUnit cleanup survives linked-task exits that bypass a test's after
    # block. These committed fixtures must not leak into the next test run.
    on_exit(fn ->
      delete_committed_pair(user, tag)
    end)

    Sandbox.unboxed_run(Repo, fn -> operation.(user, tag) end)
  end

  defp insert_committed_pair(suffix) do
    Repo.transaction(fn ->
      {
        insert(:user, nickname: "tag_race_#{suffix}", email: "#{suffix}@example.com"),
        insert(:hashtag, name: "tag-race-#{suffix}")
      }
    end)
  end

  defp delete_committed_pair(user, tag) do
    Sandbox.unboxed_run(Repo, fn ->
      Repo.delete_all(from(follow in HashtagFollow, where: follow.user_id == ^user.id))
      Repo.delete_all(from(row in User, where: row.id == ^user.id))
      Repo.delete_all(from(row in Hashtag, where: row.id == ^tag.id))
    end)
  end

  defp hold_transaction(label, operation) do
    owner = self()

    Task.async(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        hold_operation(label, operation, owner)
      end)
    end)
  end

  defp hold_operation(label, operation, owner) do
    Repo.transaction(fn ->
      result = operation.()
      %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
      send(owner, {label, self(), backend, result})

      receive do
        :commit -> result
      after
        @lock_wait_ms -> Repo.rollback(:handshake_timeout)
      end
    end)
  end

  defp start_operation(label, operation) do
    owner = self()

    Task.async(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
        send(owner, {label, backend})
        operation.()
      end)
    end)
  end

  defp assert_blocked_by(waiter, holder) do
    deadline = System.monotonic_time(:millisecond) + @lock_wait_ms
    wait_for_blocker(waiter, holder, deadline)
  end

  defp wait_for_blocker(waiter, holder, deadline) do
    %{rows: [[blocked]]} = Repo.query!("SELECT $1 = ANY(pg_blocking_pids($2))", [holder, waiter])

    if blocked do
      :ok
    else
      assert System.monotonic_time(:millisecond) < deadline,
             "expected PostgreSQL backend #{waiter} to wait for #{holder}"

      Process.sleep(@lock_poll_ms)
      wait_for_blocker(waiter, holder, deadline)
    end
  end
end

# end of hashtag_cleanup_race_test.exs
