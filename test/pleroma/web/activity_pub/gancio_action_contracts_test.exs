# Project: Unfathomably ActivityPub tests
# File: gancio_action_contracts_test.exs
# Purpose: Protect authorization and state preservation through the real pipeline.
# Responsibilities: Exercise forged actions and repeated delivery with private fixtures.
# This file does not verify HTTP signatures or contact production peers.

defmodule Pleroma.Web.ActivityPub.GancioActionContractsTest do
  use Pleroma.DataCase, async: false

  alias Pleroma.Activity
  alias Pleroma.Activity.Queries
  alias Pleroma.FollowingRelationship
  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.CommonAPI

  import Ecto.Query
  import Pleroma.Factory

  require Pleroma.Constants

  @origin "https://gancio-contract.example.test"

  # Deterministically insert a winning delivery after the other delivery has
  # validated but before it takes its object lock. This proves that specific
  # ordering contract without pretending a shared sandbox connection is two
  # independent database transactions. The process state belongs to one test.
  defmodule InterleavingValidator do
    alias Pleroma.Web.ActivityPub.ObjectValidator
    alias Pleroma.Web.ActivityPub.Pipeline

    def arm(trigger_id, winner) do
      Process.put({__MODULE__, :winner}, {trigger_id, winner})
    end

    def validate(message, meta) do
      result = ObjectValidator.validate(message, meta)

      if match?({:ok, _, _}, result) do
        trigger_id = message["id"]

        case Process.get({__MODULE__, :winner}) do
          {^trigger_id, winner} ->
            Process.delete({__MODULE__, :winner})
            {:ok, activity, _meta} = Pipeline.common_pipeline(winner, local: false)
            send(self(), {__MODULE__, :winner, activity})

          _ ->
            :ok
        end
      end

      result
    end
  end

  setup do
    author = remote_user("alice")
    other = remote_user("bob")
    local = insert(:user)

    object =
      insert(:note,
        user: author,
        data: %{
          "id" => @origin <> "/objects/owned-note",
          "content" => "Original content",
          "to" => [Pleroma.Constants.as_public()],
          "cc" => []
        }
      )

    %{author: author, other: other, local: local, object: object}
  end

  test "a same-host actor cannot delete another actor's stored content", context do
    original = context.object.data
    delete = activity("Delete", context.other, original["id"])

    assert {:error, _reason} = Pipeline.common_pipeline(delete, local: false)
    assert Object.get_by_ap_id(original["id"]).data == original
    assert activity_count("Delete", original["id"]) == 0
  end

  test "claimed incoming attribution cannot authorize an edit of another actor's object",
       context do
    original = context.object.data

    changed =
      original
      |> Map.put("actor", context.other.ap_id)
      |> Map.put("attributedTo", context.other.ap_id)
      |> Map.put("content", "Forged content")
      |> Map.put("updated", DateTime.utc_now() |> DateTime.to_iso8601())

    update = activity("Update", context.other, changed)

    assert {:error, _reason} = Pipeline.common_pipeline(update, local: false)
    assert Object.get_by_ap_id(original["id"]).data == original
    assert activity_count("Update", original["id"]) == 0
  end

  test "the real author can edit public content without a followed-or-trusted prerequisite",
       context do
    changed =
      context.object.data
      |> Map.put("content", "Owned edit")
      |> Map.put("updated", DateTime.utc_now() |> DateTime.to_iso8601())

    assert {:ok, _activity, _meta} =
             Pipeline.common_pipeline(activity("Update", context.author, changed), local: false)

    stored = Object.get_by_ap_id(changed["id"])
    assert stored.data["content"] == "Owned edit"
    assert stored.data["actor"] == context.author.ap_id
  end

  test "a forged Undo cannot remove another actor's Like", context do
    {post, like} = liked_post(context.author, context.local)
    original = Object.get_by_ap_id(post.data["object"]).data

    assert {:error, _reason} =
             Pipeline.common_pipeline(activity("Undo", context.other, like.data["id"]),
               local: false
             )

    assert Activity.get_by_ap_id(like.data["id"]).id == like.id
    assert Object.get_by_ap_id(post.data["object"]).data == original
    assert activity_count("Undo", like.data["id"]) == 0
  end

  test "a sequential repeated Like does not create another activity or notification", context do
    {post, first} = liked_post(context.author, context.local)

    repeated = activity("Like", context.author, post.data["object"])
    assert {:error, _reason} = Pipeline.common_pipeline(repeated, local: false)

    assert activity_count("Like", post.data["object"]) == 1
    assert notifications_for(context.local) == 1
    assert Activity.get_by_ap_id(first.data["id"]).id == first.id
  end

  test "a Like that loses the post-validation race reuses the winner without notifying again",
       context do
    {:ok, post} = CommonAPI.post(context.local, %{status: "Private QA Like interleaving"})
    winner = activity("Like", context.author, post.data["object"])
    loser = activity("Like", context.author, post.data["object"])
    clear_config([:pipeline, :object_validator], InterleavingValidator)
    InterleavingValidator.arm(loser["id"], winner)

    assert {:ok, result, _meta} = Pipeline.common_pipeline(loser, local: false)
    assert_receive {InterleavingValidator, :winner, first}

    assert result.id == first.id
    assert activity_count("Like", post.data["object"]) == 1
    assert notifications_for(context.local) == 1
    assert Object.get_by_ap_id(post.data["object"]).data["like_count"] == 1
    refute Activity.get_by_ap_id(loser["id"])
  end

  test "Likes from different actors remain independent", context do
    {post, _first} = liked_post(context.author, context.local)

    assert {:ok, _second, _meta} =
             Pipeline.common_pipeline(activity("Like", context.other, post.data["object"]),
               local: false
             )

    assert activity_count("Like", post.data["object"]) == 2
    assert notifications_for(context.local) == 2
    assert Object.get_by_ap_id(post.data["object"]).data["like_count"] == 2
  end

  test "a repeated Follow preserves one relationship and responds to both envelope IDs",
       context do
    {:ok, first, []} = Builder.follow(context.author, context.local)
    second = Map.put(first, "id", first["id"] <> "/repeat")

    assert {:ok, _first, _meta} = Pipeline.common_pipeline(first, local: false)
    count = Repo.get!(User, context.local.id).follower_count
    assert {:ok, _second, _meta} = Pipeline.common_pipeline(second, local: false)

    assert User.following?(context.author, context.local)
    assert FollowingRelationship.get(context.author, context.local)
    assert Repo.get!(User, context.local.id).follower_count == count
    assert activity_count("Accept", first["id"]) == 1
    assert activity_count("Accept", second["id"]) == 1
    assert notifications_for(context.local) == 1
  end

  test "a forged Unfollow preserves the original relationship and counter", context do
    {:ok, follow_data, []} = Builder.follow(context.author, context.local)
    {:ok, follow, _meta} = Pipeline.common_pipeline(follow_data, local: false)
    original = FollowingRelationship.get(context.author, context.local)
    count = Repo.get!(User, context.local.id).follower_count

    assert {:error, _reason} =
             Pipeline.common_pipeline(activity("Undo", context.other, follow.data["id"]),
               local: false
             )

    assert FollowingRelationship.get(context.author, context.local) == original
    assert Repo.get!(User, context.local.id).follower_count == count
    assert activity_count("Undo", follow.data["id"]) == 0
  end

  test "the follower's own Unfollow remains effective", context do
    {:ok, follow_data, []} = Builder.follow(context.author, context.local)
    {:ok, follow, _meta} = Pipeline.common_pipeline(follow_data, local: false)
    {:ok, undo, []} = Builder.undo(context.author, follow)

    assert {:ok, _undo} = Transmogrifier.handle_incoming(undo)
    refute User.following?(context.author, context.local)
  end

  test "repeated Deletes reuse the stored deletion without another deletion activity", context do
    first = activity("Delete", context.author, context.object.data["id"])

    assert {:ok, deleted, _meta} = Pipeline.common_pipeline(first, local: false)

    assert {:ok, repeated, _meta} =
             Pipeline.common_pipeline(Map.put(first, "id", first["id"] <> "/repeat"),
               local: false
             )

    assert repeated.id == deleted.id
    assert activity_count("Delete", context.object.data["id"]) == 1
    assert Object.get_by_ap_id(context.object.data["id"]).data["type"] == "Tombstone"
  end

  test "a missing deletion target cannot change existing stored content", context do
    original = context.object.data

    assert {:error, _reason} =
             Pipeline.common_pipeline(
               activity("Delete", context.author, @origin <> "/objects/missing"),
               local: false
             )

    assert Object.get_by_ap_id(original["id"]).data == original
  end

  defp remote_user(name) do
    insert(:user,
      local: false,
      ap_id: @origin <> "/users/" <> name,
      nickname: name <> "@gancio-contract.example.test",
      follower_address: @origin <> "/users/" <> name <> "/followers"
    )
  end

  defp activity(type, actor, object) do
    %{
      "id" => actor.ap_id <> "/activities/" <> Ecto.UUID.generate(),
      "type" => type,
      "actor" => actor.ap_id,
      "object" => object,
      "to" => [Pleroma.Constants.as_public()],
      "cc" => []
    }
  end

  defp liked_post(actor, recipient) do
    {:ok, post} = CommonAPI.post(recipient, %{status: "Private QA Like target"})

    {:ok, like, _meta} =
      Pipeline.common_pipeline(activity("Like", actor, post.data["object"]), local: false)

    {post, like}
  end

  defp activity_count(type, object_id) do
    Activity
    |> Queries.by_type(type)
    |> Queries.by_object_id(object_id)
    |> Repo.aggregate(:count, :id)
  end

  defp notifications_for(user) do
    Notification
    |> where([notification], notification.user_id == ^user.id)
    |> Repo.aggregate(:count, :id)
  end
end

# end of gancio_action_contracts_test.exs
