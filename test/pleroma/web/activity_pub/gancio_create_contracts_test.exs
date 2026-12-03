# Project: Unfathomably ActivityPub
# File: gancio_create_contracts_test.exs
# Purpose: Protect public Create ownership, persistence and replay behavior.
# Responsibilities: Native Note/Event contracts for unfollowed remote peers.
# This file does not verify HTTP signatures or contact production peers.
defmodule Pleroma.Web.ActivityPub.GancioCreateContractsTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Activity
  alias Pleroma.Activity.Queries
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Pipeline

  import Pleroma.Factory

  require Pleroma.Constants

  @origin "https://gancio-create.example.test"

  setup do
    actor =
      insert(:user,
        local: false,
        ap_id: @origin <> "/users/alice",
        nickname: "alice@gancio-create.example.test",
        follower_address: @origin <> "/users/alice/followers"
      )

    other =
      insert(:user,
        local: false,
        ap_id: @origin <> "/users/bob",
        nickname: "bob@gancio-create.example.test",
        follower_address: @origin <> "/users/bob/followers"
      )

    %{actor: actor, other: other, local: insert(:user)}
  end

  test "an unfollowed remote actor can create an ordinary public Note", context do
    create = remote_create(context.actor, "Note")

    refute User.following?(context.local, context.actor)
    assert {:ok, %Activity{}, _meta} = Pipeline.common_pipeline(create, local: false)
    assert Object.get_by_ap_id(create["object"]["id"]).data["content"] == "Public native content"
    assert create_count(create["object"]["id"]) == 1
    refute User.following?(context.local, context.actor)
  end

  test "an unfollowed remote actor can create a public Event", context do
    create = remote_create(context.actor, "Event")

    assert {:ok, %Activity{}, _meta} = Pipeline.common_pipeline(create, local: false)
    stored = Object.get_by_ap_id(create["object"]["id"])
    assert stored.data["type"] == "Event"
    assert stored.data["name"] == "Public native event"
    assert stored.data["actor"] == context.actor.ap_id
    assert create_count(stored.data["id"]) == 1
    refute User.following?(context.local, context.actor)
  end

  test "a same-host actor cannot create another actor's object", context do
    create = context.actor |> remote_create("Event") |> Map.put("actor", context.other.ap_id)
    before_count = User.get_by_id(context.actor.id).note_count

    assert {:error, _reason} = Pipeline.common_pipeline(create, local: false)
    refute Object.get_by_ap_id(create["object"]["id"])
    assert create_count(create["object"]["id"]) == 0
    assert User.get_by_id(context.actor.id).note_count == before_count
  end

  test "a repeated Create envelope cannot overwrite or duplicate its Event", context do
    create = remote_create(context.actor, "Event")
    assert {:ok, first, _meta} = Pipeline.common_pipeline(create, local: false)
    before_count = User.get_by_id(context.actor.id).note_count

    repeated =
      create
      |> Map.put("id", create["id"] <> "/repeat")
      |> put_in(["object", "content"], "A Create replay is not an Update")

    # Existing Create validation may reject the envelope or reuse its winner.
    # Both outcomes must preserve the committed object and its side effects.
    case Pipeline.common_pipeline(repeated, local: false) do
      {:ok, activity, _meta} -> assert activity.id == first.id
      {:error, _reason} -> :ok
    end

    assert Object.get_by_ap_id(create["object"]["id"]).data["content"] == "Public native content"
    assert create_count(create["object"]["id"]) == 1
    assert User.get_by_id(context.actor.id).note_count == before_count
    refute Activity.get_by_ap_id(repeated["id"])
  end

  defp remote_create(actor, type) do
    id = @origin <> "/objects/" <> Ecto.UUID.generate()
    published = DateTime.utc_now() |> DateTime.to_iso8601()

    object = %{
      "id" => id,
      "type" => type,
      "actor" => actor.ap_id,
      "attributedTo" => actor.ap_id,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => [],
      "context" => id,
      "content" => "Public native content",
      "published" => published
    }

    object =
      if type == "Event" do
        Map.merge(object, %{
          "name" => "Public native event",
          "startTime" => "2026-11-21T17:00:00Z"
        })
      else
        object
      end

    %{
      "id" => id <> "/create",
      "type" => "Create",
      "actor" => actor.ap_id,
      "to" => object["to"],
      "cc" => object["cc"],
      "context" => id,
      "object" => object,
      "published" => published
    }
  end

  defp create_count(object_id) do
    "Create"
    |> Queries.by_type()
    |> Queries.by_object_id(object_id)
    |> Repo.aggregate(:count, :id)
  end
end

# End of gancio_create_contracts_test.exs.
