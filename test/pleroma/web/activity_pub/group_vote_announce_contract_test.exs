# Project: Unfathomably group vote federation
# File: group_vote_announce_contract_test.exs
# Purpose: Confirm votes through an author-origin canonical Announce.
# Responsibilities: Recovery, authority boundaries and ordinary Like ingestion.
# This file does not trust Group signatures as another account's signature.

defmodule Pleroma.Web.ActivityPub.GroupVoteAnnounceContractTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.Web.ActivityPub.GroupActivityVerifier
  alias Pleroma.Web.ActivityPub.Transmogrifier
  alias Pleroma.Web.CommonAPI

  @group "https://vote.example/c/testing"
  @actor "https://vote.example/u/reader"
  @announce_id "https://vote.example/activities/announce/1"
  @vote_id "https://vote.example/activities/like/1"
  @options [allow_same_origin_vote_announce_fallback: true]

  defp vote(type \\ "Like") do
    %{
      "id" => @vote_id,
      "type" => type,
      "actor" => @actor,
      "object" => "https://post.example/objects/1"
    }
  end

  defp announce(activity) do
    %{"id" => @announce_id, "type" => "Announce", "actor" => @group, "object" => activity}
  end

  test "recovers missing Like, Dislike and Undo identifiers from a canonical wrapper" do
    for type <- ~w(Like Dislike Undo) do
      activity = vote(type)

      activity =
        if type == "Undo",
          do: Map.put(activity, "object", Map.put(vote(), "id", @vote_id <> "/original")),
          else: activity

      assert {:ok, ^activity} =
               GroupActivityVerifier.canonicalize(
                 announce(activity),
                 activity,
                 fn
                   @vote_id -> {:error, :not_found}
                   @announce_id -> {:ok, announce(activity)}
                 end,
                 @options
               )
    end
  end

  test "canonical wrapper recovery remains opt-in" do
    activity = vote()

    assert {:error, :not_found} =
             GroupActivityVerifier.canonicalize(announce(activity), activity, fn
               @vote_id -> {:error, :not_found}
               _ -> flunk("disabled fallback must not fetch a wrapper")
             end)
  end

  test "a Group cannot authenticate an independently hosted voter's missing activity" do
    for actor <- [
          "https://other.example/u/reader",
          "http://vote.example/u/reader",
          "https://vote.example:8443/u/reader"
        ] do
      id = actor <> "/likes/1"
      activity = Map.merge(vote(), %{"id" => id, "actor" => actor})

      assert {:error, :not_found} =
               GroupActivityVerifier.canonicalize(
                 announce(activity),
                 activity,
                 fn
                   ^id -> {:error, :not_found}
                   _ -> flunk("another origin cannot be vouched for by this wrapper")
                 end,
                 @options
               )
    end
  end

  test "rejects canonical wrappers which change the wrapper or vote identity" do
    activity = vote()
    wrapper = announce(activity)

    mismatches = [
      Map.put(wrapper, "id", @announce_id <> "/other"),
      Map.put(wrapper, "type", "Create"),
      Map.put(wrapper, "actor", @actor),
      put_in(wrapper, ["object", "id"], @vote_id <> "/other"),
      put_in(wrapper, ["object", "type"], "Dislike"),
      put_in(wrapper, ["object", "actor"], "https://vote.example/u/other"),
      put_in(wrapper, ["object", "object"], "https://post.example/objects/other")
    ]

    for canonical <- mismatches do
      assert {:error, {:reject, :group_activity_origin_mismatch}} =
               GroupActivityVerifier.canonicalize(
                 wrapper,
                 activity,
                 fn
                   @vote_id -> {:error, :not_found}
                   @announce_id -> {:ok, canonical}
                 end,
                 @options
               )
    end
  end

  test "authentication failures and transient misses do not trigger another fetch" do
    activity = vote()

    for error <- [:forbidden, :unauthorized, :timeout, {:http, 429}, {:http, 500}] do
      assert {:error, ^error} =
               GroupActivityVerifier.canonicalize(
                 announce(activity),
                 activity,
                 fn
                   @vote_id -> {:error, error}
                   _ -> flunk("only a deterministic missing activity enables this fallback")
                 end,
                 @options
               )
    end
  end

  test "an unavailable canonical wrapper leaves the original activity unverified" do
    activity = vote()

    assert {:error, :not_found} =
             GroupActivityVerifier.canonicalize(
               announce(activity),
               activity,
               fn _ -> {:error, :not_found} end,
               @options
             )
  end

  test "this recovery path does not authorize Create, Update or Delete" do
    for type <- ~w(Create Update Delete) do
      activity = vote(type)

      assert {:error, :not_found} =
               GroupActivityVerifier.canonicalize(
                 announce(activity),
                 activity,
                 fn
                   @vote_id -> {:error, :not_found}
                   _ -> flunk("vote proof must not broaden other activity authority")
                 end,
                 @options
               )
    end
  end

  test "uses canonical recipient data rather than forwarded extensions" do
    canonical = Map.put(vote(), "to", ["https://www.w3.org/ns/activitystreams#Public"])
    forwarded = Map.put(vote(), "to", ["https://untrusted.example/u/private"])

    assert {:ok, ^canonical} =
             GroupActivityVerifier.canonicalize(
               announce(forwarded),
               forwarded,
               fn
                 @vote_id -> {:error, :not_found}
                 @announce_id -> {:ok, announce(canonical)}
               end,
               @options
             )
  end

  test "known remote Groups enable canonical vote recovery through normal ingestion" do
    insert(:user,
      local: false,
      actor_type: "Group",
      ap_id: @group,
      nickname: "testing@vote.example"
    )

    reader = insert(:user, local: false, ap_id: @actor, nickname: "reader@vote.example")
    author = insert(:user)
    {:ok, post} = CommonAPI.post(author, %{status: "A real local post"})
    target = Object.normalize(post).data["id"]
    activity = Map.put(vote(), "object", target)
    wrapper = announce(activity)

    with_mock Fetcher, [:passthrough],
      fetch_and_contain_remote_object_from_id: fn
        @vote_id -> {:error, :not_found}
        @announce_id -> {:ok, wrapper}
        id -> flunk("unexpected canonical fetch: #{id}")
      end do
      assert {:ok, _} = Transmogrifier.handle_incoming(wrapper)
    end

    assert %Activity{data: %{"type" => "Like", "actor" => actor}} =
             Activity.get_by_ap_id(@vote_id)

    assert actor == reader.ap_id
    assert reader.ap_id in Object.get_by_ap_id(target).data["likes"]
  end
end

# end of group_vote_announce_contract_test.exs
