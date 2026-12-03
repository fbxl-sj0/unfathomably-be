# Project: Unfathomably hashtag persistence
# File: hashtag_pruning_association_integrity_test.exs
# Purpose: Exercise post/tag creation against concurrent metadata pruning.
# Responsibilities: Real independent SQL locks, transaction identity and rollback.
# Does not create production data or simulate locks with shared sandbox Tasks.

defmodule Pleroma.HashtagPruningAssociationIntegrityTest do
  use ExUnit.Case, async: false

  import Ecto.Query

  alias Ecto.Adapters.SQL.Sandbox
  alias Pleroma.Hashtag
  alias Pleroma.Object
  alias Pleroma.Repo

  setup tags do
    :ok = Sandbox.mode(Repo, :manual)
    unless tags[:independent_connections], do: Sandbox.checkout(Repo)
    prefix = "native141_" <> Integer.to_string(System.unique_integer([:positive]))
    names = [prefix <> "_a", prefix <> "_z"]

    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        objects =
          from(object in Object, where: fragment("?->>'content' = ?", object.data, ^prefix))

        ids = from(object in objects, select: object.id)
        Repo.delete_all(from(link in "hashtags_objects", where: link.object_id in subquery(ids)))
        Repo.delete_all(objects)
        Repo.delete_all(from(tag in Hashtag, where: tag.name in ^names))
      end)
    end)

    {:ok, prefix: prefix, names: names}
  end

  test "existing tag lookup does not rewrite hot rows", %{names: [name | _]} do
    assert {:ok, tag} = Hashtag.get_or_create_by_name(name)
    before = Repo.query!("SELECT ctid::text FROM hashtags WHERE id = $1", [tag.id]).rows
    assert {:ok, [found]} = Hashtag.get_or_create_by_names([name])
    assert found.id == tag.id
    assert Repo.query!("SELECT ctid::text FROM hashtags WHERE id = $1", [tag.id]).rows == before
  end

  test "resolved tags follow the janitor's stable id lock order", %{names: [first, second]} do
    assert {:ok, older} = Hashtag.get_or_create_by_name(second)
    assert {:ok, newer} = Hashtag.get_or_create_by_name(first)
    assert {:ok, tags} = Hashtag.get_or_create_by_names([first, second])
    assert Enum.map(tags, & &1.id) == Enum.sort([older.id, newer.id])
  end

  @tag :independent_connections
  @tag :baseline
  test "post association prevents pruning a resolved tag before commit", context do
    [name | _] = context.names

    tag =
      unboxed(fn ->
        assert {:ok, tag} = Hashtag.get_or_create_by_name(name)
        tag
      end)

    data = post_data(context, [name], true)

    {creator, creator_ref, creator_backend} =
      writer(fn parent, ref ->
        Repo.transaction(fn ->
          changeset = Object.change(%Object{}, %{data: data})
          send(parent, {:prepared, ref})
          wait_for_release(ref)
          assert {:ok, object} = Repo.insert(changeset)
          object
        end)
      end)

    assert_receive {:prepared, ^creator_ref}, 5_000

    {pruner, _pruner_ref, pruner_backend} =
      writer(fn _parent, _ref ->
        Hashtag.delete_unreferenced([tag.id])
      end)

    try do
      refute creator_backend == pruner_backend
      assert blocked_by?(pruner_backend, creator_backend)
      send(creator.pid, {:release, creator_ref})
      assert {:ok, object} = Task.await(creator, 10_000)
      assert {:ok, 0} = Task.await(pruner, 10_000)

      unboxed(fn ->
        assert Repo.get(Hashtag, tag.id)
        assert Enum.map(Repo.preload(object, :hashtags).hashtags, & &1.id) == [tag.id]
      end)
    after
      stop_writers([creator, pruner])
    end
  end

  @tag :independent_connections
  @tag :baseline
  test "lookup recreates every requested name when pruning wins first", context do
    [name | _] = context.names

    tag =
      unboxed(fn ->
        assert {:ok, tag} = Hashtag.get_or_create_by_name(name)
        tag
      end)

    {pruner, pruner_ref, pruner_backend} =
      writer(fn parent, ref ->
        Repo.transaction(fn ->
          Repo.all(from(tag in Hashtag, where: tag.id == ^tag.id, lock: "FOR UPDATE"))
          send(parent, {:locked, ref})
          wait_for_release(ref)
          Repo.delete_all(from(row in Hashtag, where: row.id == ^tag.id))
        end)
      end)

    assert_receive {:locked, ^pruner_ref}, 5_000

    {reader, _reader_ref, reader_backend} =
      writer(fn _parent, _ref ->
        Hashtag.get_or_create_by_names(context.names)
      end)

    try do
      refute reader_backend == pruner_backend
      assert blocked_by?(reader_backend, pruner_backend)
      send(pruner.pid, {:release, pruner_ref})
      assert {:ok, {1, nil}} = Task.await(pruner, 10_000)
      assert {:ok, tags} = Task.await(reader, 10_000)
      assert MapSet.new(tags, & &1.name) == MapSet.new(context.names)
      refute Enum.find(tags, &(&1.name == name)).id == tag.id
    after
      stop_writers([reader, pruner])
    end
  end

  @tag :independent_connections
  @tag :baseline
  test "idless post and its new tags commit in the same transaction", context do
    unboxed(fn ->
      assert {:ok, object} = Object.create(post_data(context, context.names, false))
      assert_one_transaction(object, context.names)
    end)
  end

  @tag :independent_connections
  @tag :baseline
  test "failed idless insertion rolls back newly created tags", context do
    unboxed(fn ->
      # This temporary-session trigger forces a real constraint failure after
      # tag resolution. It is installed only in the isolated test database.
      Repo.query!("""
      CREATE FUNCTION pg_temp.native141_reject_object() RETURNS trigger LANGUAGE plpgsql AS $$
      BEGIN
        IF NEW.data->>'content' = '#{context.prefix}' THEN
          RAISE EXCEPTION 'native141 forced object rejection'
            USING ERRCODE = '23514', CONSTRAINT = 'native141_object_boundary';
        END IF;
        RETURN NEW;
      END $$
      """)

      Repo.query!("""
      CREATE TRIGGER native141_object_boundary BEFORE INSERT ON objects
      FOR EACH ROW EXECUTE FUNCTION pg_temp.native141_reject_object()
      """)

      try do
        assert {:error, %Ecto.ConstraintError{}} =
                 Object.create(post_data(context, context.names, false))

        assert Repo.aggregate(from(tag in Hashtag, where: tag.name in ^context.names), :count) ==
                 0
      after
        Repo.query!("DROP TRIGGER native141_object_boundary ON objects")
        Repo.query!("DROP FUNCTION pg_temp.native141_reject_object()")
      end
    end)
  end

  @tag :independent_connections
  test "identified post and its new tags commit in the same transaction", context do
    unboxed(fn ->
      assert {:ok, object} = Object.create(post_data(context, context.names, true))
      assert_one_transaction(object, context.names)
    end)
  end

  @tag :independent_connections
  test "parent rollback removes both post and its tag metadata", context do
    unboxed(fn ->
      assert {:error, :fixture_rollback} =
               Repo.transaction(fn ->
                 assert {:ok, _object} = Object.create(post_data(context, context.names, true))
                 Repo.rollback(:fixture_rollback)
               end)

      assert Repo.aggregate(from(tag in Hashtag, where: tag.name in ^context.names), :count) == 0

      assert Repo.aggregate(
               from(object in Object,
                 where: fragment("?->>'content' = ?", object.data, ^context.prefix)
               ),
               :count
             ) == 0
    end)
  end

  test "janitor still removes unused tags but keeps post references", context do
    [used, unused] = context.names
    assert {:ok, _object} = Object.create(post_data(context, [used], true))
    assert {:ok, spare} = Hashtag.get_or_create_by_name(unused)
    used_tag = Hashtag.get_by_name(used)
    assert {:ok, 1} = Hashtag.delete_unreferenced([spare.id, used_tag.id])
    assert Repo.get(Hashtag, used_tag.id)
    refute Repo.get(Hashtag, spare.id)
  end

  defp post_data(context, names, identified) do
    data = %{
      "type" => "Note",
      "content" => context.prefix,
      "tag" => Enum.map(names, &%{"type" => "Hashtag", "name" => "#" <> &1})
    }

    if identified,
      do: Map.put(data, "id", "https://native141.invalid/objects/" <> context.prefix),
      else: data
  end

  defp assert_one_transaction(object, names) do
    object_transaction =
      Repo.one(from(row in Object, where: row.id == ^object.id, select: fragment("xmin::text")))

    %{rows: rows} = Repo.query!("SELECT xmin::text FROM hashtags WHERE name = ANY($1)", [names])
    assert length(rows) == length(names)
    assert Enum.all?(rows, &(&1 == [object_transaction]))
    assert MapSet.new(Repo.preload(object, :hashtags).hashtags, & &1.name) == MapSet.new(names)
  end

  defp unboxed(fun), do: Sandbox.unboxed_run(Repo, fun)

  defp writer(operation) do
    parent = self()
    ref = make_ref()

    task =
      Task.async(fn ->
        :ok = Sandbox.checkout(Repo, sandbox: false)

        try do
          %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
          send(parent, {:writer_ready, ref, backend})
          operation.(parent, ref)
        after
          Sandbox.checkin(Repo)
        end
      end)

    assert_receive {:writer_ready, ^ref, backend}, 5_000
    {task, ref, backend}
  end

  defp blocked_by?(waiter, blocker, attempts \\ 100)
  defp blocked_by?(_waiter, _blocker, 0), do: false

  defp blocked_by?(waiter, blocker, attempts) do
    %{rows: [[blockers]]} =
      unboxed(fn -> Repo.query!("SELECT pg_blocking_pids($1)", [waiter]) end)

    if blocker in blockers do
      true
    else
      Process.sleep(25)
      blocked_by?(waiter, blocker, attempts - 1)
    end
  end

  defp wait_for_release(ref) do
    receive do
      {:release, ^ref} -> :ok
    after
      10_000 -> raise "Independent pruning fixture was not released"
    end
  end

  defp stop_writers(tasks) do
    Enum.each(tasks, fn task ->
      if Process.alive?(task.pid), do: Task.shutdown(task, :brutal_kill)
    end)
  end
end

# end of hashtag_pruning_association_integrity_test.exs
