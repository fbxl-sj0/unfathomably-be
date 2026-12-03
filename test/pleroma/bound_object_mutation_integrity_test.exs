# Project: Unfathomably bound database mutations
# File: bound_object_mutation_integrity_test.exs
# Purpose: Keep update results, caches and opaque external values consistent.
# Responsibilities: Quote counters and real PostgreSQL JSON/array binding.
# This file does not authorize foreign activities or audit every SQL callsite.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.BoundObjectMutationIntegrityTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Utils

  setup do
    clear_config([:external_user_sync], false)
    :ok
  end

  test "quote increment returns and caches the changed row" do
    object = quoted_object(2)
    assert Object.get_cached_by_ap_id(object.data["id"]).data["quotesCount"] == 2

    assert {:ok, changed} = Object.increase_quotes_count(object.data["id"])
    assert changed.id == object.id
    assert changed.data["quotesCount"] == 3
    assert Repo.get!(Object, object.id).data["quotesCount"] == 3
    assert Object.get_cached_by_ap_id(object.data["id"]).data["quotesCount"] == 3
  end

  test "quote decrement returns and caches the changed row" do
    object = quoted_object(2)
    Object.get_cached_by_ap_id(object.data["id"])

    assert {:ok, changed} = Object.decrease_quotes_count(object.data["id"])
    assert changed.data["quotesCount"] == 1
    assert Object.get_cached_by_ap_id(object.data["id"]).data["quotesCount"] == 1
  end

  test "quote decrement never makes a zero count negative" do
    object = quoted_object(0)
    assert {:ok, changed} = Object.decrease_quotes_count(object.data["id"])
    assert changed.data["quotesCount"] == 0
  end

  test "quote increment initializes an absent count" do
    object = insert(:note)
    assert {:ok, changed} = Object.increase_quotes_count(object.data["id"])
    assert changed.data["quotesCount"] == 1
  end

  test "quote decrement initializes an absent count at zero" do
    object = insert(:note)
    assert {:ok, changed} = Object.decrease_quotes_count(object.data["id"])
    assert changed.data["quotesCount"] == 0
  end

  test "successive quote increments preserve the committed count" do
    object = quoted_object(2)
    assert {:ok, _} = Object.increase_quotes_count(object.data["id"])
    assert {:ok, changed} = Object.increase_quotes_count(object.data["id"])
    assert changed.data["quotesCount"] == 4
    assert Object.get_cached_by_ap_id(object.data["id"]).data["quotesCount"] == 4
  end

  test "missing quote increment remains an explicit miss" do
    assert {:error, "Not found"} = Object.increase_quotes_count("https://absent.example/quote")
  end

  test "missing quote decrement remains an explicit miss" do
    assert {:error, "Not found"} = Object.decrease_quotes_count("https://absent.example/quote")
  end

  test "SQL-looking object IDs only mutate their exact row" do
    object = quoted_object(2, "https://peer.example/quote' OR TRUE; --")
    other = quoted_object(7)

    assert {:ok, changed} = Object.increase_quotes_count(object.data["id"])
    assert changed.id == object.id
    assert {:ok, _} = Object.decrease_quotes_count(object.data["id"])
    assert Repo.get!(Object, object.id).data["quotesCount"] == 2
    assert Repo.get!(Object, other.id).data["quotesCount"] == 7
  end

  test "like arrays preserve punctuation in external actor IDs" do
    object = insert(:note)
    actor = "https://peer.example/users/o'hare,{reader}\\name"
    assert {:ok, changed} = Utils.update_element_in_object("like", [actor], object)
    assert changed.data["likes"] == [actor]
    assert Repo.get!(Object, object.id).data["likes"] == [actor]
  end

  test "emoji reaction add and remove bind external actor values" do
    object = insert(:note)
    actor = "https://peer.example/users/quote'},{actor}"
    # U+1F44D is a normal reaction; the opaque actor carries SQL punctuation.
    emoji = <<0x1F44D::utf8>>
    activity = %Activity{data: %{"actor" => actor, "content" => emoji}}

    assert {:ok, changed} = Utils.add_emoji_reaction_to_object(activity, object)
    assert changed.data["reactions"] == [[emoji, [actor], nil]]
    assert {:ok, removed} = Utils.remove_emoji_reaction_from_object(activity, changed)
    assert removed.data["reactions"] == []
    assert Repo.get!(Object, object.id)
  end

  test "poll option JSON preserves quoted labels and counts" do
    object = insert(:note)

    choices = [
      %{
        "type" => "Note",
        "name" => "reader's choice,{one}\\two",
        "replies" => %{"totalItems" => 1}
      }
    ]

    assert {:ok, changed} = Object.update_data(object, %{"oneOf" => choices})
    assert changed.data["oneOf"] == choices
    assert Repo.get!(Object, object.id).data["oneOf"] == choices
  end

  test "PostgreSQL string arrays preserve quote comma brace and backslash values" do
    user = insert(:user)
    values = ["o'hare.example", "comma,example", "brace{example}", "slash\\example"]

    assert {:ok, _} =
             User.update_and_set_cache(Ecto.Changeset.change(user, domain_blocks: values))

    assert Repo.get!(User, user.id).domain_blocks == values
  end

  test "profile field JSON stores link punctuation as data" do
    user = insert(:user)

    fields = [
      %{"name" => "reader's site", "value" => "https://peer.example/o'hare?ids={one,two}"}
    ]

    assert {:ok, _} = User.update_and_set_cache(Ecto.Changeset.change(user, fields: fields))
    assert Repo.get!(User, user.id).fields == fields
  end

  defp quoted_object(count, ap_id \\ nil) do
    object = build(:note)
    data = object.data |> Map.put("quotesCount", count)
    data = if ap_id, do: Map.put(data, "id", ap_id), else: data
    insert(:note, data: data)
  end
end

# end of bound_object_mutation_integrity_test.exs
