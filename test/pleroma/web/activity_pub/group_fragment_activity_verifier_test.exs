# Unfathomably BE - group_fragment_activity_verifier_test.exs
# Verifies canonical-object proof for fragment-addressed group Create relays.
# Does not replace author authorization, signature checks or live peer tests.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.GroupFragmentActivityVerifierTest do
  use ExUnit.Case, async: true

  alias Pleroma.Web.ActivityPub.GroupActivityVerifier

  @group "https://forum.example/category/7"
  @author "https://forum.example/uid/1"
  @object_id "https://forum.example/post/3"

  defp fixture do
    object = %{
      "id" => @object_id,
      "type" => "Article",
      "attributedTo" => @author,
      "content" => "canonical content",
      "to" => ["https://www.w3.org/ns/activitystreams#Public", @group],
      "audience" => @group
    }

    create = %{
      "id" => @object_id <> "#activity/create/1",
      "type" => "Create",
      "actor" => @author,
      "object" => Map.put(object, "content", "untrusted forwarded content")
    }

    announce = %{
      "id" => @object_id <> "#activity/announce/1",
      "type" => "Announce",
      "actor" => @group,
      "object" => create
    }

    {announce, create, object}
  end

  test "rebuilds a fragment-addressed Create using freshly fetched canonical content" do
    {announce, create, object} = fixture()
    activity_id = create["id"]
    parent = self()

    fetcher = fn
      ^activity_id ->
        {:ok, object}

      @object_id ->
        send(parent, :canonical_object_fetched)
        {:ok, object}
    end

    assert {:ok, canonical} =
             GroupActivityVerifier.canonicalize(announce, create, fetcher,
               allow_same_origin_create_object_fallback: true
             )

    assert_received :canonical_object_fetched
    assert canonical["object"] == object
    assert canonical["actor"] == @author
    assert canonical["id"] == announce["id"] <> "#unfathomably-forwarded-create"
    assert canonical["to"] == object["to"]
  end

  test "the fragment fallback remains explicit opt-in" do
    {announce, create, object} = fixture()
    activity_id = create["id"]

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(announce, create, fn
               ^activity_id -> {:ok, object}
               _ -> flunk("must not fetch an object without caller opt-in")
             end)
  end

  test "a non-fragment activity URI does not turn an arbitrary object response into proof" do
    {announce, create, object} = fixture()
    create = Map.put(create, "id", "https://forum.example/activities/create/1")
    activity_id = create["id"]

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(
               announce,
               create,
               fn
                 ^activity_id -> {:ok, object}
                 _ -> flunk("an unrelated activity URI must not authorize fallback")
               end,
               allow_same_origin_create_object_fallback: true
             )
  end

  test "a fragment base must exactly identify the forwarded object" do
    {announce, create, object} = fixture()
    create = Map.put(create, "id", "https://forum.example/post/other#activity/create/1")
    activity_id = create["id"]

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(
               announce,
               create,
               fn
                 ^activity_id -> {:ok, object}
                 _ -> flunk("a different fragment base must not authorize fallback")
               end,
               allow_same_origin_create_object_fallback: true
             )
  end

  test "a canonical object attributed to somebody else remains rejected" do
    {announce, create, object} = fixture()
    object = Map.put(object, "attributedTo", "https://forum.example/uid/victim")

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(announce, create, fn _ -> {:ok, object} end,
               allow_same_origin_create_object_fallback: true
             )
  end

  test "a canonical object that changes type remains rejected" do
    {announce, create, object} = fixture()
    object = Map.put(object, "type", "Note")

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(announce, create, fn _ -> {:ok, object} end,
               allow_same_origin_create_object_fallback: true
             )
  end

  test "fragment fallback never authenticates other activity types" do
    {announce, create, object} = fixture()

    for type <- ~w(Update Delete Like Undo Add Remove Lock) do
      activity = Map.put(create, "type", type)

      assert {:error, {:reject, :group_activity_origin_mismatch}} =
               GroupActivityVerifier.canonicalize(announce, activity, fn _ -> {:ok, object} end,
                 allow_same_origin_create_object_fallback: true
               )
    end
  end

  test "a group-origin identifier cannot authenticate a foreign author" do
    {announce, create, _object} = fixture()
    create = Map.put(create, "actor", "https://foreign.example/u/alice")

    assert {:error, {:reject, :group_activity_origin_mismatch}} =
             GroupActivityVerifier.canonicalize(
               announce,
               create,
               fn _ ->
                 flunk("foreign author rejection must happen before any fetch")
               end,
               allow_same_origin_create_object_fallback: true
             )
  end
end

# end of group_fragment_activity_verifier_test.exs
