# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.GroupActivityVerifierTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.GroupActivityVerifier

  @group "https://group.example/c/testing"
  @announce_id "https://group.example/activities/announce/1"

  test "trusts an embedded activity owned by the wrapper origin" do
    activity = embedded_activity("https://group.example/activities/create/1", @group)

    assert {:ok, ^activity} =
             GroupActivityVerifier.canonicalize(group_announce(activity), activity, fn _id ->
               flunk("same-origin activities must not be fetched")
             end)
  end

  test "fetches a cross-origin embedded activity from its canonical identifier" do
    activity_id = "https://author.example/activities/create/1"
    actor = "https://author.example/users/alice"
    forwarded = embedded_activity(activity_id, actor) |> put_in(["object", "name"], "changed")
    canonical = embedded_activity(activity_id, actor)

    assert {:ok, ^canonical} =
             GroupActivityVerifier.canonicalize(group_announce(forwarded), forwarded, fn
               ^activity_id -> {:ok, canonical}
             end)
  end

  test "rebuilds a same-origin Group Create from its canonical object when the activity is unavailable" do
    activity_id = "https://group.example/activities/create/1"
    actor = "https://group.example/users/alice"

    activity =
      embedded_activity(activity_id, actor)
      |> put_in(["object", "content"], "forwarded content")

    object_id = activity["object"]["id"]

    canonical_object = %{
      "id" => object_id,
      "type" => "Page",
      "attributedTo" => actor,
      "content" => "canonical content",
      "to" => ["https://www.w3.org/ns/activitystreams#Public"],
      "cc" => []
    }

    fetcher = fn
      ^activity_id -> {:error, {:http, 500}}
      ^object_id -> {:ok, canonical_object}
    end

    assert {:ok, canonical} =
             GroupActivityVerifier.canonicalize(
               group_announce(activity),
               activity,
               fetcher,
               allow_same_origin_create_object_fallback: true
             )

    assert canonical["id"] == @announce_id <> "#unfathomably-forwarded-create"
    assert canonical["id"] != activity_id
    assert canonical["actor"] == actor
    assert canonical["object"] == canonical_object
    assert canonical["object"]["content"] == "canonical content"
    assert canonical["to"] == canonical_object["to"]
    assert canonical["cc"] == []
  end

  test "does not use canonical-object fallback unless the caller enables it" do
    activity_id = "https://group.example/activities/create/1"
    activity = embedded_activity(activity_id, "https://group.example/users/alice")

    assert {:error, {:http, 500}} =
             GroupActivityVerifier.canonicalize(
               group_announce(activity),
               activity,
               fn
                 ^activity_id -> {:error, {:http, 500}}
                 _object_id -> flunk("fallback must remain opt-in")
               end
             )
  end

  test "rejects a canonical object attributed to a different actor" do
    activity_id = "https://group.example/activities/create/1"
    actor = "https://group.example/users/alice"
    activity = embedded_activity(activity_id, actor)
    object_id = activity["object"]["id"]

    canonical_object = %{
      "id" => object_id,
      "type" => "Page",
      "attributedTo" => "https://group.example/users/victim"
    }

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(
               group_announce(activity),
               activity,
               fn
                 ^activity_id -> {:error, {:http, 500}}
                 ^object_id -> {:ok, canonical_object}
               end,
               allow_same_origin_create_object_fallback: true
             )
  end

  test "uses author-origin Update content instead of forged embedded content" do
    activity_id = "https://author.example/activities/update/1"
    actor = "https://author.example/users/alice"

    forwarded =
      embedded_activity(activity_id, actor)
      |> Map.put("type", "Update")
      |> put_in(["object", "content"], "forged group content")

    canonical =
      embedded_activity(activity_id, actor)
      |> Map.put("type", "Update")
      |> put_in(["object", "content"], "canonical author content")

    assert forwarded["object"]["content"] != canonical["object"]["content"]

    assert {:ok, ^canonical} =
             GroupActivityVerifier.canonicalize(group_announce(forwarded), forwarded, fn
               ^activity_id -> {:ok, canonical}
             end)
  end

  test "rejects a fetched activity whose identifier or type changed" do
    activity_id = "https://author.example/activities/create/1"
    activity = embedded_activity(activity_id, "https://author.example/users/alice")
    mismatched = %{activity | "id" => activity_id <> "/other"}

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(group_announce(activity), activity, fn
               ^activity_id -> {:ok, mismatched}
             end)
  end

  test "accepts an idless embedded activity only for an actor on the wrapper origin" do
    local_activity = embedded_activity(nil, @group)
    remote_activity = embedded_activity(nil, "https://author.example/users/alice")

    assert {:ok, ^local_activity} =
             GroupActivityVerifier.canonicalize(
               group_announce(local_activity),
               local_activity,
               fn _id -> flunk("idless activities cannot be fetched") end
             )

    assert {:error, {:reject, :invalid_group_activity}} =
             GroupActivityVerifier.canonicalize(
               group_announce(remote_activity),
               remote_activity,
               fn _id -> flunk("idless activities cannot be fetched") end
             )
  end

  test "rejects a wrapper-owned ID claiming a foreign actor before fetching" do
    for type <- ~w(Create Update Delete Undo Like Add Remove Lock Flag) do
      activity =
        embedded_activity(
          "https://group.example/activities/forged",
          "https://victim.example/u/alice"
        )
        |> Map.put("type", type)

      assert {:error, {:reject, :group_activity_origin_mismatch}} =
               GroupActivityVerifier.canonicalize(group_announce(activity), activity, fn _ ->
                 flunk("an inconsistent authority must not trigger a fetch")
               end)
    end
  end

  test "rejects a canonical response that changes its actor" do
    activity =
      embedded_activity("https://author.example/activities/1", "https://author.example/u/a")

    canonical = Map.put(activity, "actor", "https://victim.example/u/a")

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(group_announce(activity), activity, fn _ ->
               {:ok, canonical}
             end)
  end

  test "keeps group-owned moderation of remote objects available to normal validators" do
    activity = %{
      "id" => "https://group.example/activities/delete/1",
      "actor" => @group,
      "type" => "Delete",
      "object" => "https://author.example/post/1"
    }

    assert {:ok, ^activity} =
             GroupActivityVerifier.canonicalize(group_announce(activity), activity, fn _ ->
               flunk("group moderation should not be fetched from the target author")
             end)
  end

  test "a fragment Delete returning its Tombstone uses fresh owned-object proof" do
    actor = "https://group.example/users/alice"
    object = cached_delete_target(actor, @group)
    object_id = object.data["id"]
    activity = delete_activity(actor, object_id) |> Map.put("id", object_id <> "#delete/1")
    activity_id = activity["id"]
    tombstone = %{"id" => object_id, "type" => "Tombstone"}
    parent = self()

    assert {:ok, canonical} =
             GroupActivityVerifier.canonicalize(
               group_announce(activity),
               Map.put(activity, "to", ["https://untrusted.example/u/other"]),
               fn
                 ^activity_id ->
                   {:ok, tombstone}

                 ^object_id ->
                   send(parent, :fresh_delete_target_checked)
                   {:ok, tombstone}
               end,
               allow_same_origin_delete_object_fallback: true
             )

    assert_received :fresh_delete_target_checked
    assert canonical["actor"] == actor
    assert canonical["object"] == object_id
    assert canonical["to"] == object.data["to"]
  end

  test "a live fragment target still needs verified current group moderation" do
    actor = "https://group.example/users/alice"
    object = cached_delete_target(actor, @group)
    object_id = object.data["id"]
    activity = delete_activity(actor, object_id) |> Map.put("id", object_id <> "#delete/1")

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(
               group_announce(activity),
               activity,
               fn _ -> {:ok, object.data} end,
               allow_same_origin_delete_object_fallback: true
             )
  end

  test "a fragment Delete of a live group topic uses the established moderator proof" do
    actor = "https://group.example/users/alice"
    moderators = @group <> "/moderators"

    Pleroma.Factory.insert(:user, local: false, ap_id: actor)

    Pleroma.Factory.insert(:user,
      local: false,
      actor_type: "Group",
      ap_id: @group,
      attributed_to_address: moderators
    )

    object = cached_delete_target(actor, @group)
    object_id = object.data["id"]
    activity = delete_activity(actor, object_id) |> Map.put("id", object_id <> "#delete/1")
    activity_id = activity["id"]

    assert {:ok, canonical} =
             GroupActivityVerifier.canonicalize(
               group_announce(activity),
               activity,
               fn
                 ^activity_id ->
                   {:ok, object.data}

                 ^object_id ->
                   {:ok, object.data}

                 ^moderators ->
                   {:ok, %{"id" => moderators, "type" => "Collection", "items" => [actor]}}
               end,
               allow_same_origin_delete_object_fallback: true,
               allow_group_moderation_delete_fallback: true
             )

    assert canonical["object"] == object_id
    assert canonical["actor"] == actor
  end

  test "fragment Delete proof stays opt-in" do
    actor = "https://group.example/users/alice"
    object = cached_delete_target(actor, @group)
    object_id = object.data["id"]
    activity = delete_activity(actor, object_id) |> Map.put("id", object_id <> "#delete/1")
    activity_id = activity["id"]

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(group_announce(activity), activity, fn
               ^activity_id -> {:ok, %{"id" => object_id, "type" => "Tombstone"}}
               _ -> flunk("disabled fallback must not fetch the target")
             end)
  end

  test "fragment Delete cannot borrow another object's canonical response" do
    actor = "https://group.example/users/alice"
    object = cached_delete_target(actor, @group)
    object_id = object.data["id"]
    activity = delete_activity(actor, object_id) |> Map.put("id", object_id <> "#delete/1")
    activity_id = activity["id"]

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(
               group_announce(activity),
               activity,
               fn
                 ^activity_id -> {:ok, %{"id" => object_id <> "/other", "type" => "Tombstone"}}
                 _ -> flunk("a mismatched object response is not authority")
               end,
               allow_same_origin_delete_object_fallback: true
             )
  end

  test "an unrelated fragment base cannot authorize Delete fallback" do
    actor = "https://group.example/users/alice"
    object = cached_delete_target(actor, @group)
    object_id = object.data["id"]
    activity = delete_activity(actor, object_id) |> Map.put("id", @group <> "#delete/1")
    activity_id = activity["id"]

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(
               group_announce(activity),
               activity,
               fn
                 ^activity_id -> {:ok, %{"id" => object_id, "type" => "Tombstone"}}
                 _ -> flunk("an unrelated fragment base must remain rejected")
               end,
               allow_same_origin_delete_object_fallback: true
             )
  end

  test "fragment Delete cannot replace cached owner or group membership" do
    actor = "https://group.example/users/alice"

    for {claimed_actor, group} <- [
          {"https://group.example/users/other", @group},
          {actor, "https://group.example/c/other"}
        ] do
      object = cached_delete_target(actor, group)
      object_id = object.data["id"]

      activity =
        delete_activity(claimed_actor, object_id) |> Map.put("id", object_id <> "#delete/1")

      activity_id = activity["id"]

      assert {:error, {:reject, :group_activity_origin_mismatch}} =
               GroupActivityVerifier.canonicalize(
                 group_announce(activity),
                 activity,
                 fn
                   ^activity_id -> {:ok, %{"id" => object_id, "type" => "Tombstone"}}
                   _ -> flunk("an unauthorized target must not be fetched again")
                 end,
                 allow_same_origin_delete_object_fallback: true
               )
    end
  end

  defp group_announce(activity) do
    %{
      "id" => @announce_id,
      "type" => "Announce",
      "actor" => @group,
      "object" => activity
    }
  end

  test "reconstructs a forwarded Delete only after the owned target is gone" do
    actor = "https://group.example/users/alice"
    object = cached_delete_target(actor, @group)
    object_id = object.data["id"]
    activity = delete_activity(actor, object_id)
    public = "https://www.w3.org/ns/activitystreams#Public"

    assert {:ok, canonical} =
             GroupActivityVerifier.canonicalize(
               group_announce(activity),
               Map.put(activity, "to", ["https://untrusted.example/users/bob"]),
               fn
                 "https://group.example/activities/delete/1" -> {:error, :not_found}
                 ^object_id -> {:error, :not_found}
               end,
               allow_same_origin_delete_object_fallback: true
             )

    assert canonical["id"] == @announce_id <> "#unfathomably-forwarded-delete"
    assert canonical["object"] == object.data["id"]
    assert canonical["actor"] == actor
    assert canonical["to"] == [public]
  end

  test "a live or temporarily unreachable target cannot authorize a forwarded Delete" do
    actor = "https://group.example/users/alice"
    object = cached_delete_target(actor, @group)
    object_id = object.data["id"]
    activity = delete_activity(actor, object_id)

    for result <- [{:ok, object.data}, {:error, :forbidden}, {:error, :timeout}] do
      assert {:error, :not_found} =
               GroupActivityVerifier.canonicalize(
                 group_announce(activity),
                 activity,
                 fn
                   "https://group.example/activities/delete/1" -> {:error, :not_found}
                   ^object_id -> result
                 end,
                 allow_same_origin_delete_object_fallback: true
               )
    end
  end

  test "Delete fallback stays opt-in and requires the cached owner and group" do
    actor = "https://group.example/users/alice"
    object = cached_delete_target(actor, @group)
    activity = delete_activity(actor, object.data["id"])

    assert {:error, :not_found} =
             GroupActivityVerifier.canonicalize(
               group_announce(activity),
               activity,
               fn "https://group.example/activities/delete/1" -> {:error, :not_found} end
             )

    for {claimed_actor, cached_group} <- [
          {"https://group.example/users/other", @group},
          {actor, "https://group.example/c/other"}
        ] do
      target = cached_delete_target(actor, cached_group)
      candidate = delete_activity(claimed_actor, target.data["id"])

      assert {:error, {:reject, :group_activity_origin_mismatch}} =
               GroupActivityVerifier.canonicalize(
                 group_announce(candidate),
                 candidate,
                 fn
                   "https://group.example/activities/delete/1" -> {:error, :not_found}
                   _ -> flunk("an unauthorized cached target must not be fetched")
                 end,
                 allow_same_origin_delete_object_fallback: true
               )
    end
  end

  defp cached_delete_target(actor, group) do
    Pleroma.Repo.insert!(%Pleroma.Object{
      data: %{
        "id" => "https://group.example/objects/#{Ecto.UUID.generate()}",
        "type" => "Note",
        "actor" => actor,
        "attributedTo" => actor,
        "to" => ["https://www.w3.org/ns/activitystreams#Public"],
        "audience" => group
      }
    })
  end

  defp delete_activity(actor, object_id) do
    %{
      "id" => "https://group.example/activities/delete/1",
      "actor" => actor,
      "type" => "Delete",
      "object" => object_id
    }
  end

  defp embedded_activity(id, actor) do
    %{
      "id" => id,
      "type" => "Create",
      "actor" => actor,
      "object" => %{
        "id" => "https://group.example/post/1",
        "type" => "Page",
        "attributedTo" => actor
      }
    }
  end
end

# end of group_activity_verifier_test.exs
