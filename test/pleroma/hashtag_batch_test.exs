# Project: Unfathomably hashtag persistence
# File: hashtag_batch_test.exs
# Purpose: Cover canonical batched hashtag insertion and malformed metadata.
# Responsibilities: Check deduplication, empty batches, and input boundaries.
# Does not parse posts or exercise federation delivery.

defmodule Pleroma.HashtagBatchTest do
  use Pleroma.DataCase, async: false

  import Mock

  alias Pleroma.Hashtag
  alias Pleroma.Object
  alias Pleroma.Repo

  test "normalizes and deduplicates names before the bulk insert" do
    with_mock Repo, [:passthrough],
      insert_all: fn schema, entries, options ->
        send(self(), {:hashtag_insert, entries})
        :meck.passthrough([schema, entries, options])
      end do
      assert {:ok, hashtags} =
               Hashtag.get_or_create_by_names([" Alpha ", "ALPHA", "beta", "BETA", "alpha"])

      assert Enum.sort(Enum.map(hashtags, & &1.name)) == ["alpha", "beta"]
      assert_received {:hashtag_insert, entries}
      assert Enum.map(entries, & &1.name) == ["alpha", "beta"]
    end
  end

  test "malformed optional entries do not discard valid names" do
    assert {:ok, hashtags} =
             Hashtag.get_or_create_by_names([nil, 42, %{}, [], "", "  ", "Valid", "VALID"])

    assert Enum.map(hashtags, & &1.name) == ["valid"]
  end

  test "empty or wholly malformed batches do not start a database transaction" do
    with_mock Repo, [:passthrough], transaction: fn _ -> flunk("Unexpected empty batch") end do
      assert Hashtag.get_or_create_by_names([]) == {:ok, []}
      assert Hashtag.get_or_create_by_names([nil, %{}, "", " \n "]) == {:ok, []}
    end
  end

  test "non-list batches return a normal error tuple" do
    for names <- [nil, %{}, "valid", 42] do
      assert Hashtag.get_or_create_by_names(names) == {:error, :invalid_hashtags}
    end
  end

  test "repeated batches return the existing canonical records" do
    assert {:ok, first} = Hashtag.get_or_create_by_names(["stable", "STABLE"])
    assert {:ok, second} = Hashtag.get_or_create_by_names([" Stable ", "stable"])
    assert Enum.map(first, & &1.id) == Enum.map(second, & &1.id)
  end

  test "object creation preserves valid canonical associations among malformed optional tags" do
    data = %{
      "id" => "https://hashtag-batch.invalid/objects/" <> Ecto.UUID.generate(),
      "type" => "Note",
      "tag" => [
        %{"type" => "Hashtag", "name" => "#Alpha"},
        %{"type" => "Hashtag", "name" => " alpha "},
        %{"type" => "Hashtag", "name" => 42},
        %{"type" => "Mention", "name" => "someone"},
        nil,
        "Beta"
      ]
    }

    assert {:ok, object} = Object.create(data)
    stored = Repo.preload(object, :hashtags)
    assert Enum.sort(Enum.map(stored.hashtags, & &1.name)) == ["alpha", "beta"]
    assert stored.data["tag"] == data["tag"]
  end

  test "object edits replace associations while reusing existing canonical tag identities" do
    data = %{
      "id" => "https://hashtag-batch.invalid/objects/" <> Ecto.UUID.generate(),
      "type" => "Note",
      "tag" => [%{"type" => "Hashtag", "name" => "#Alpha"}, "beta"]
    }

    assert {:ok, object} = Object.create(data)
    alpha = Hashtag.get_by_name("alpha")
    edited = Map.put(data, "tag", [" ALPHA ", "gamma", "GAMMA", %{"name" => 42}])

    # Match the real write boundary: hold resolved tag locks until the object
    # and its replacement associations commit together.
    assert {:ok, {:ok, updated}} =
             Repo.transaction(fn ->
               object
               |> Object.change(%{data: edited})
               |> Repo.update()
             end)

    stored = Repo.preload(updated, :hashtags, force: true)
    assert Enum.sort(Enum.map(stored.hashtags, & &1.name)) == ["alpha", "gamma"]
    assert Enum.find(stored.hashtags, &(&1.name == "alpha")).id == alpha.id
    assert stored.data["tag"] == edited["tag"]
  end
end

# end of hashtag_batch_test.exs
