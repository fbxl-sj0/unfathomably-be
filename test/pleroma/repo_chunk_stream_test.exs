# Project: Unfathomably backend
# File: test/pleroma/repo_chunk_stream_test.exs
# Purpose: Protect stable keyset iteration over changing database rows.
# Responsibilities: Cover ordering, shrinking batches, ID boundaries and arguments.
# This file does not delete production data or decide janitor retention policy.

defmodule Pleroma.RepoChunkStreamTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Instances.Instance
  alias Pleroma.Repo

  setup do
    records =
      Enum.map(1..6, fn index ->
        Repo.insert!(%Instance{host: "keyset-#{index}.example"})
      end)

    ids = Enum.map(records, & &1.id)
    query = from(instance in Instance, where: instance.id in ^ids)
    %{ids: ids, query: query}
  end

  test "an existing descending order cannot skip or repeat records", %{ids: ids, query: query} do
    streamed_ids =
      query
      |> order_by([instance], desc: instance.id)
      |> Repo.chunk_stream(2)
      |> Enum.map(& &1.id)

    assert streamed_ids == ids
  end

  test "deleting each batch does not skip later rows or touch excluded records", %{
    ids: ids,
    query: query
  } do
    protected = Repo.insert!(%Instance{host: "protected-keyset.example"})

    deleted_ids =
      query
      |> order_by([instance], desc: instance.id)
      |> Repo.chunk_stream(2, :batches)
      |> Enum.flat_map(fn records ->
        batch_ids = Enum.map(records, & &1.id)
        Repo.delete_all(from(instance in Instance, where: instance.id in ^batch_ids))
        batch_ids
      end)

    assert deleted_ids == ids
    refute Repo.exists?(query)
    assert Repo.get!(Instance, protected.id).host == protected.host
  end

  test "the first batch includes zero and negative IDs" do
    ids = [-5, -3, 0]

    Enum.each(ids, fn id ->
      Repo.insert!(%Instance{id: id, host: "nonpositive-keyset-#{id}.example"})
    end)

    query = from(instance in Instance, where: instance.id in ^ids)
    assert Enum.map(Repo.chunk_stream(query, 2), & &1.id) == ids
  end

  test "batch grouping and explicit query options remain supported", %{ids: ids, query: query} do
    groups = Repo.chunk_stream(query, 2, :batches, timeout: 5_000) |> Enum.to_list()

    assert Enum.map(groups, &length/1) == [2, 2, 2]
    assert Enum.flat_map(groups, fn records -> Enum.map(records, & &1.id) end) == ids
  end

  test "an initial offset is not reapplied to each ascending cursor batch", %{
    ids: ids,
    query: query
  } do
    streamed_ids =
      query
      |> offset(2)
      |> Repo.chunk_stream(2)
      |> Enum.map(& &1.id)

    assert streamed_ids == Enum.drop(ids, 2)
  end

  test "grouped batches apply a non-aligned initial offset only once", %{ids: ids, query: query} do
    groups = query |> offset(1) |> Repo.chunk_stream(2, :batches) |> Enum.to_list()
    assert Enum.map(groups, &length/1) == [2, 2, 1]

    assert Enum.flat_map(groups, fn records -> Enum.map(records, & &1.id) end) ==
             Enum.drop(ids, 1)
  end

  test "invalid batch sizes fail before any query runs", %{query: query} do
    for size <- [0, -1, 1.5] do
      assert_raise ArgumentError, ~r/positive integer batch size/, fn ->
        Repo.chunk_stream(query, size)
      end
    end
  end

  test "unsupported batch modes are not silently treated as grouped records", %{query: query} do
    assert_raise ArgumentError, ~r/:one or :batches/, fn ->
      Repo.chunk_stream(query, 2, :unknown)
    end
  end
end

# end of test/pleroma/repo_chunk_stream_test.exs
