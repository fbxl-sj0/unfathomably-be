# Project: Unfathomably ActivityPub interaction reconciliation
# File: remote_like_generation_test.exs
# Purpose: Exercise persisted reused Like IDs and historical Undo activities.
# Responsibilities: Verify counters, retained history, and late-event handling.
# Does not publish activities or perform production verification writes.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.RemoteLikeGenerationTest do
  use Pleroma.DataCase

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.HTTP.RemoteDocument
  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.SideEffects
  alias Pleroma.Web.CommonAPI

  setup do
    poster = insert(:user)
    remote = insert(:user, local: false, ap_id: "https://nodebb.example/uid/7")
    {:ok, post} = CommonAPI.post(poster, %{status: "isolated vote generations"})
    object = Object.normalize(post, fetch: false)
    {:ok, like_data, _} = Builder.like(remote, object)
    encoded = URI.encode(object.data["id"], &(URI.char_unreserved?(&1) or &1 in ~c"!'()*"))
    like_data = Map.put(like_data, "id", remote.ap_id <> "#activity/like/" <> encoded)
    %{remote: remote, object: object, like_data: like_data}
  end

  defp persist_like(context) do
    {:ok, like, _} = ActivityPub.persist(context.like_data, local: false)
    like
  end

  defp undo(context) do
    data = %{
      "id" => context.remote.ap_id <> "#undo/" <> Ecto.UUID.generate(),
      "type" => "Undo",
      "actor" => context.remote.ap_id,
      "object" => context.like_data["id"],
      "to" => context.like_data["to"] || []
    }

    {:ok, undo, _} = ActivityPub.persist(data, local: false)
    undo
  end

  defp count(context) do
    Object.get_by_ap_id(context.object.data["id"]).data["like_count"] || 0
  end

  defp with_state(context, state, fun) do
    with_mock RemoteDocument, [],
      get: fn url, headers, options ->
        assert options[:federation_policy]
        assert options[:redirects] == false
        assert options[:recv_timeout] == 2_000
        assert options[:adapter][:max_body] == 65_536
        assert {"cache-control", "no-cache, no-store"} in headers
        refute Keyword.has_key?(options, :signer)

        if state == :unknown do
          {:error, :timeout}
        else
          base =
            "https://nodebb.example/api/v3/posts/" <>
              URI.encode_www_form(context.object.data["id"])

          assert url in [base, base <> "/voters"]
          voters = if state == :liked, do: [%{"uid" => 7, "isLocal" => true}], else: []

          response =
            if url == base do
              %{"pid" => context.object.data["id"], "deleted" => 0}
            else
              %{"showUpvotes" => true, "upvoteCount" => length(voters), "upvoters" => voters}
            end

          {:ok,
           %{
             status: 200,
             body:
               Jason.encode!(%{
                 "status" => %{"code" => "ok"},
                 "response" => response
               })
           }}
        end
      end do
      fun.()
    end
  end

  test "a real current vote restores the same Like ID and a final Undo removes it", context do
    like = persist_like(context)
    assert {:ok, _, _} = SideEffects.handle(like)
    assert count(context) == 1
    first_undo = undo(context)
    assert {:ok, _, _} = SideEffects.handle(first_undo)
    assert count(context) == 0
    refute Activity.get_by_ap_id(context.like_data["id"])

    with_state(context, :liked, fn ->
      repeated = persist_like(context)
      assert {:ok, _, _} = SideEffects.handle(repeated)
      assert Activity.get_by_ap_id(context.like_data["id"])
      assert count(context) == 1
      assert Activity.get_by_id(first_undo.id)
    end)

    with_state(context, :unliked, fn ->
      assert {:ok, _, _} = SideEffects.handle(undo(context))
      assert count(context) == 0
      refute Activity.get_by_ap_id(context.like_data["id"])
      assert Activity.get_by_id(first_undo.id)
    end)
  end

  for state <- [:unliked, :unknown] do
    @tag vote_state: state
    test "a delayed old Like stays suppressed when native state is #{state}", context do
      like = persist_like(context)
      assert {:ok, _, _} = SideEffects.handle(like)
      assert {:ok, _, _} = SideEffects.handle(undo(context))

      with_state(context, context.vote_state, fn ->
        assert {:ok, _, _} = SideEffects.handle(persist_like(context))
        assert count(context) == 0
        refute Activity.get_by_ap_id(context.like_data["id"])
      end)
    end
  end

  test "a distinct late Undo cannot erase a freshly confirmed later vote", context do
    assert {:ok, _, _} = SideEffects.handle(persist_like(context))
    assert {:ok, _, _} = SideEffects.handle(undo(context))

    with_state(context, :liked, fn ->
      assert {:ok, _, _} = SideEffects.handle(persist_like(context))
      assert {:ok, _, _} = SideEffects.handle(undo(context))
      assert count(context) == 1
      assert Activity.get_by_ap_id(context.like_data["id"])
    end)
  end

  test "unavailable state does not prevent a subsequent explicit Undo", context do
    assert {:ok, _, _} = SideEffects.handle(persist_like(context))
    assert {:ok, _, _} = SideEffects.handle(undo(context))

    with_state(context, :liked, fn ->
      assert {:ok, _, _} = SideEffects.handle(persist_like(context))
    end)

    with_state(context, :unknown, fn ->
      assert {:ok, _, _} = SideEffects.handle(undo(context))
      assert count(context) == 0
    end)
  end

  test "ordinary first Like and Undo need no native API probe", context do
    with_mock RemoteDocument, [], get: fn _, _, _ -> flunk("unexpected native lookup") end do
      assert {:ok, _, _} = SideEffects.handle(persist_like(context))
      assert count(context) == 1
      assert {:ok, _, _} = SideEffects.handle(undo(context))
      assert count(context) == 0
    end
  end
end

# end of remote_like_generation_test.exs
