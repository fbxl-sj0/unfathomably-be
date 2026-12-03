# Project: Unfathomably native timeline qualification
# File: native_timeline_fixture.ex
# Purpose: Decouple stored object order, publication time and activity delivery.
# Responsibilities: Bounded valid factories and real hashtag membership rows.
# Does not send federation, modify production data or implement timeline queries.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.NativeTimelineFixture do
  import Pleroma.Factory

  alias Pleroma.Repo

  # Forty is the public pagination cap. Refuse invalid permutations before any
  # insert so a malformed fixture cannot quietly create an unrelated data set.
  @max_objects 40

  def create(user, tags, delivery_order) do
    count = length(delivery_order)

    unless count in 1..@max_objects and Enum.sort(delivery_order) == Enum.to_list(1..count) and
             is_list(tags) and tags != [] and length(tags) <= 16 and
             Enum.all?(tags, &(is_binary(&1) and String.valid?(&1) and byte_size(&1) in 1..100)) do
      raise ArgumentError, "Expected bounded tags and a complete delivery permutation"
    end

    hashtags = tags |> Enum.uniq() |> Enum.map(&insert(:hashtag, name: &1))

    objects =
      Enum.map(1..count, fn position ->
        # Deliberately reverse publication time too. The API cursor is neither
        # this timestamp nor the object's integer primary key.
        published =
          DateTime.add(~U[2020-01-01 00:00:00Z], count - position, :second)
          |> DateTime.to_iso8601()

        object =
          insert(:note,
            user: user,
            data: %{
              "content" => "Native cursor object #{position}",
              "published" => published,
              "tag" => Enum.map(hashtags, & &1.name),
              "cc" => []
            }
          )

        Repo.insert_all(
          "hashtags_objects",
          Enum.map(hashtags, &%{hashtag_id: &1.id, object_id: object.id})
        )

        object
      end)

    activities =
      Enum.map(delivery_order, fn position ->
        insert(:note_activity, user: user, note: Enum.at(objects, position - 1))
      end)

    %{objects: objects, activities: activities, hashtags: hashtags}
  end
end

# end of native_timeline_fixture.ex
