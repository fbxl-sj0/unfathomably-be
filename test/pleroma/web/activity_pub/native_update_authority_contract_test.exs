# Project: Unfathomably native update authorization
# File: native_update_authority_contract_test.exs
# Purpose: Authorize stored object and Create envelope before building an edit.
# Responsibilities: Exercise stable identity, aliases and malformed author bounds.
# This file does not publish updates or contact remote servers.

defmodule Pleroma.Web.ActivityPub.NativeUpdateAuthorityContractTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.NativeObject
  alias Pleroma.Web.CommonAPI.ActivityDraft

  @params %{
    "template" => "longform",
    "title" => "Native authority fixture",
    "content" => "A bounded local update fixture",
    "fields" => %{}
  }

  setup do
    author = insert(:user)
    stranger = insert(:user)
    post = Fixture.note(author, :public)

    data =
      post.object.data
      |> Map.put("type", "Article")
      |> Map.put("https://unfathomably.social/ns#family", "longform")

    object = Repo.update!(Ecto.Changeset.change(post.object, data: data))

    %{author: author, stranger: stranger, post: %{post | object: object, user_actor: author}}
  end

  defp attempt(user, post, params \\ @params) do
    with_mocks [
      {Activity, [:passthrough], get_by_id_with_object: fn _ -> post end},
      {ActivityDraft, [:passthrough], create: fn _, _ -> {:error, :draft_boundary_reached} end}
    ] do
      NativeObject.update(user, post.id, params)
    end
  end

  defp object_author(post, actor) do
    %{post | object: %{post.object | data: Map.put(post.object.data, "actor", actor)}}
  end

  test "an owned Create cannot authorize another account object", context do
    post = object_author(context.post, context.stranger.ap_id)
    assert attempt(context.author, post) == {:error, :forbidden}
  end

  test "an owned object cannot authorize another account Create", context do
    post = %{context.post | actor: context.stranger.ap_id, user_actor: context.stranger}
    assert attempt(context.author, post) == {:error, :forbidden}
  end

  test "an unresolved stored object author grants no edit authority", context do
    post = object_author(context.post, "https://unknown.example/actors/" <> Ecto.UUID.generate())
    assert attempt(context.author, post) == {:error, :forbidden}
  end

  test "a missing stored object author grants no edit authority", context do
    post = %{
      context.post
      | object: %{context.post.object | data: Map.delete(context.post.object.data, "actor")}
    }

    assert attempt(context.author, post) == {:error, :forbidden}
  end

  test "an embedded actor is not a persisted edit owner", context do
    post = object_author(context.post, %{"id" => context.author.ap_id})
    assert attempt(context.author, post) == {:error, :forbidden}
  end

  test "a numeric actor is not a persisted edit owner", context do
    assert attempt(context.author, object_author(context.post, 42)) == {:error, :forbidden}
  end

  test "owner snapshots use stable IDs instead of mutable profile fields", context do
    owner = %{context.author | bio: "A newer profile snapshot"}
    assert attempt(owner, context.post) == {:error, :draft_boundary_reached}
  end

  test "a confirmed cached actor alias retains the same stable edit owner", context do
    alias_uri = "https://aliases.example/actors/" <> Ecto.UUID.generate()
    post = object_author(context.post, alias_uri)
    author = context.author

    with_mock User, [:passthrough],
      get_cached_by_ap_id: fn
        ^alias_uri -> author
        _ -> nil
      end do
      assert attempt(author, post) == {:error, :draft_boundary_reached}
    end
  end

  test "an unpersisted editor cannot match an unpersisted author", context do
    editor = %User{ap_id: context.author.ap_id}
    post = %{context.post | user_actor: editor}

    with_mock User, [:passthrough], get_cached_by_ap_id: fn _ -> editor end do
      refute attempt(editor, post) == {:error, :draft_boundary_reached}
    end
  end

  test "copying an author URI does not grant another user its stable ID", context do
    impostor = %{context.stranger | ap_id: context.author.ap_id}
    assert attempt(impostor, context.post) == {:error, :forbidden}
  end
end

# end of native_update_authority_contract_test.exs
