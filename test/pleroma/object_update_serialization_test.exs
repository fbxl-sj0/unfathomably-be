# Project: Unfathomably backend
# File: object_update_serialization_test.exs
# Purpose: protect object association updates when a prepared writer is stale.
# Responsibilities: verify hashtag replacement against the current locked row.
# Does not publish production activities or test actor authorization.

defmodule Pleroma.ObjectUpdateSerializationTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Object
  alias Pleroma.Repo

  test "a stale hashtag replacement removes the intervening writer's joins" do
    data = %{
      "id" => "https://object-update.invalid/objects/#{Ecto.UUID.generate()}",
      "type" => "Note",
      "actor" => "https://object-update.invalid/users/author",
      "content" => "An association replacement fixture",
      "tag" => ["before"]
    }

    {:ok, object} = Object.create(data)
    object = Repo.preload(object, :hashtags)
    replacement = Map.put(data, "tag", ["after"])
    stale_changeset = Object.change(object, %{data: replacement})

    {:ok, _intervening} = Object.update_data(object, %{"tag" => ["during"]})
    {:ok, updated} = Object.update_and_set_cache(stale_changeset)
    persisted = Repo.get!(Object, updated.id) |> Repo.preload(:hashtags)

    assert persisted.data["tag"] == ["after"]
    assert Enum.map(persisted.hashtags, & &1.name) == ["after"]
    assert Enum.map(updated.hashtags, & &1.name) == ["after"]
  end
end

# end of object_update_serialization_test.exs
