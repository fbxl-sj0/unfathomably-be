# Project: Unfathomably object metadata integrity
# File: hashtag_metadata_integrity_test.exs
# Purpose: Keep malformed optional federation tags from rejecting valid posts.
# Responsibilities: Exercise name extraction, changesets and real persistence.
# Does not test signed peer delivery, hashtag pruning races or frontend views.

defmodule Pleroma.Object.HashtagMetadataIntegrityTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Object
  alias Pleroma.Repo

  defp hashtag(name), do: %{"type" => "Hashtag", "name" => name}

  defp object_data(tags) do
    %{
      "id" => "https://example.org/objects/native139-#{System.unique_integer([:positive])}",
      "type" => "Note",
      "content" => "The post remains usable when optional metadata is malformed.",
      "tag" => tags
    }
  end

  test "valid named tags retain prefix stripping and case normalization" do
    assert Object.object_data_hashtags(%{"tag" => [hashtag("#Reading"), hashtag("BOOKS")]}) ==
             ["reading", "books"]
  end

  test "legacy text tags retain their existing prefix semantics" do
    assert Object.object_data_hashtags(%{"tag" => ["Reading", "#Books"]}) ==
             ["reading", "#books"]
  end

  test "non-text names are ignored without discarding valid named tags" do
    malformed = Enum.map([nil, true, 42, 3.5, [], %{"value" => "books"}], &hashtag/1)

    assert Object.object_data_hashtags(%{"tag" => malformed ++ [hashtag("#Books")]}) ==
             ["books"]
  end

  test "missing names and unrelated tag types do not become hashtags" do
    tags = [
      %{"type" => "Hashtag"},
      %{"type" => "Mention", "name" => "@reader"},
      %{"type" => "Emoji", "name" => ":book:"},
      %{"name" => "#not-a-hashtag"},
      hashtag("#Reading")
    ]

    assert Object.object_data_hashtags(%{"tag" => tags}) == ["reading"]
  end

  test "malformed plain entries do not reach string normalization" do
    assert Object.object_data_hashtags(%{"tag" => [nil, false, 12, [], %{}, "Reading"]}) ==
             ["reading"]
  end

  test "non-byte-aligned bitstrings are not accepted as text metadata" do
    assert Object.object_data_hashtags(%{"tag" => [<<1::size(1)>>, "Reading"]}) ==
             ["reading"]
  end

  test "empty names and duplicate normalized tags do not add identities" do
    tags = [hashtag(""), hashtag("#"), "", hashtag("#Books"), hashtag("BOOKS"), "books"]

    assert Object.object_data_hashtags(%{"tag" => tags}) == ["books"]
  end

  test "absent and non-list tag containers remain optional" do
    assert Object.object_data_hashtags(%{}) == []

    for tags <- [nil, "Reading", 12, %{"name" => "#Reading"}] do
      assert Object.object_data_hashtags(%{"tag" => tags}) == []
    end
  end

  test "a malformed optional tag does not invalidate the object changeset" do
    data = object_data([hashtag(nil), hashtag("#Native139Valid")])
    changeset = Object.change(%Object{}, %{data: data})

    assert changeset.valid?
    assert Ecto.Changeset.get_field(changeset, :data) == data

    assert Enum.map(Ecto.Changeset.get_change(changeset, :hashtags), fn tag ->
             Ecto.Changeset.get_field(tag, :name)
           end) == ["native139valid"]
  end

  test "persisted posts keep valid hashtags alongside malformed remote metadata" do
    data =
      object_data([hashtag(%{"value" => "bad"}), hashtag("#Native139Alpha"), "Native139Beta"])

    assert {:ok, object} = Object.create(data)
    stored = object |> Repo.reload() |> Repo.preload(:hashtags)

    assert stored.data == data

    assert Enum.sort(Enum.map(stored.hashtags, & &1.name)) ==
             ["native139alpha", "native139beta"]
  end

  test "posts containing only malformed tags still persist with their content" do
    data = object_data([hashtag(nil), hashtag(123), %{"type" => "Hashtag"}])

    assert {:ok, object} = Object.create(data)
    stored = object |> Repo.reload() |> Repo.preload(:hashtags)

    assert stored.data["content"] == data["content"]
    assert stored.hashtags == []
  end

  test "embedded hashtag rendering uses the same safe metadata boundary" do
    object = %Object{data: object_data([hashtag(false), hashtag("#Native139Visible")])}

    assert Object.embedded_hashtags(object) == ["native139visible"]
    assert Object.hashtags(object) == ["native139visible"]
  end
end

# end of hashtag_metadata_integrity_test.exs
