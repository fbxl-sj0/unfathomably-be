# Project: Unfathomably ActivityPub visibility
# File: cached_envelope_visibility_contract_test.exs
# Purpose: Prove object authority for unloaded envelopes and pinned timelines.
# Responsibilities: Viewer, follow-state, local-only and missing-object cases.
# This file does not fetch remote objects or change production accounts.

defmodule Pleroma.Web.ActivityPub.CachedEnvelopeVisibilityContractTest do
  use Pleroma.DataCase, async: false

  require Pleroma.Constants

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Visibility

  setup do
    clear_config([:restrict_unauthenticated, :activities, :local], false)
    clear_config([:restrict_unauthenticated, :activities, :remote], false)
    clear_config([:instance, :skip_thread_containment], true)
    %{author: insert(:user), viewer: insert(:user), booster: insert(:user)}
  end

  test "an unloaded complete public Create is visible", %{author: author} do
    activity = Fixture.note(author, :public)
    assert Visibility.visible_for_user?(Repo.get!(Activity, activity.id), nil)
  end

  for arity <- [2, 3] do
    test "a public wrapper does not expose a private object at arity #{arity}", context do
      post = Fixture.note(context.author, :private)
      boost = Fixture.announce(context.booster, post)
      unloaded = Repo.get!(Activity, boost.id)

      visible =
        if unquote(arity) == 2,
          do: Visibility.visible_for_user?(unloaded, context.viewer),
          else: Visibility.visible_for_user?(unloaded, context.viewer, [])

      refute visible
    end
  end

  test "an anonymous reader cannot use a public boost to read a private object", context do
    post = Fixture.note(context.author, :private)
    boost = Fixture.announce(context.booster, post)
    refute Visibility.visible_for_user?(Repo.get!(Activity, boost.id), nil)
  end

  test "a contradictory Public recipient does not turn a direct message public", context do
    post = Fixture.note(context.author, :public)

    object =
      Repo.update!(
        Ecto.Changeset.change(post.object, data: Map.put(post.object.data, "directMessage", true))
      )

    boost = Fixture.announce(context.booster, %{post | object: object})
    refute Visibility.visible_for_user?(Repo.get!(Activity, boost.id), nil)
    refute Visibility.visible_for_user?(Repo.get!(Activity, boost.id), context.viewer)
  end

  test "the original author retains access to their private object", context do
    boost = Fixture.announce(context.booster, Fixture.note(context.author, :private))
    assert Visibility.visible_for_user?(Repo.get!(Activity, boost.id), context.author)
  end

  test "an accepted follower can read the private original", context do
    Fixture.follow(context.viewer, context.author)
    boost = Fixture.announce(context.booster, Fixture.note(context.author, :private))
    assert Visibility.visible_for_user?(Repo.get!(Activity, boost.id), context.viewer)
  end

  test "a pending follow does not grant object access", context do
    Fixture.follow(context.viewer, context.author, :follow_pending)
    boost = Fixture.announce(context.booster, Fixture.note(context.author, :private))
    refute Visibility.visible_for_user?(Repo.get!(Activity, boost.id), context.viewer)
  end

  test "a public original does not expose a private wrapper", context do
    boost = Fixture.announce(context.booster, Fixture.note(context.author, :public), :private)
    refute Visibility.visible_for_user?(Repo.get!(Activity, boost.id), context.viewer)
    refute Visibility.visible_for_user?(Repo.get!(Activity, boost.id), nil)
  end

  test "a remote viewer cannot read local-only content through a public wrapper", context do
    remote = insert(:user, local: false)
    boost = Fixture.announce(context.booster, Fixture.note(context.author, :local))
    refute Visibility.visible_for_user?(Repo.get!(Activity, boost.id), remote)
  end

  test "a local viewer retains local-only access", context do
    boost = Fixture.announce(context.booster, Fixture.note(context.author, :local))
    assert Visibility.visible_for_user?(Repo.get!(Activity, boost.id), context.viewer)
  end

  test "an unloaded Tombstone is not exposed by its public wrapper", context do
    post = Fixture.note(context.author, :public)

    object =
      Repo.update!(
        Ecto.Changeset.change(post.object, data: Map.put(post.object.data, "type", "Tombstone"))
      )

    boost = Fixture.announce(context.booster, %{post | object: object})
    refute Visibility.visible_for_user?(Repo.get!(Activity, boost.id), context.viewer)
    refute Visibility.visible_for_user?(Repo.get!(Activity, boost.id), nil)
  end

  test "an uncached status target remains unavailable without hydration", context do
    post = Fixture.note(context.author, :public)
    boost = Fixture.announce(context.booster, post)
    missing = "https://uncached.example/objects/" <> Ecto.UUID.generate()

    boost =
      Repo.update!(Ecto.Changeset.change(boost, data: Map.put(boost.data, "object", missing)))

    refute Visibility.visible_for_user?(Repo.get!(Activity, boost.id), context.viewer)
  end

  test "non-status envelope audience handling is unchanged", context do
    message = %Activity{
      actor: context.author.ap_id,
      data: %{"type" => "Like", "to" => [Pleroma.Constants.as_public()]}
    }

    assert Visibility.visible_for_user?(message, nil)
  end

  test "authoring the envelope is not authority over someone else's object", context do
    boost = Fixture.announce(context.viewer, Fixture.note(context.author, :private))
    refute Visibility.visible_for_user?(Repo.get!(Activity, boost.id), context.viewer)
  end

  for viewer_type <- [:anonymous, :owner, :accepted, :pending, :stranger, :remote_local] do
    test "pinned timelines retain viewer scope for #{viewer_type}", context do
      private_type = if unquote(viewer_type) == :remote_local, do: :local, else: :private
      public = Fixture.note(context.author, :public)
      private = Fixture.note(context.author, private_type)

      author = %{
        context.author
        | pinned_objects: %{
            public.object.data["id"] => DateTime.utc_now(),
            private.object.data["id"] => DateTime.utc_now()
          }
      }

      viewer =
        case unquote(viewer_type) do
          :anonymous ->
            nil

          :owner ->
            author

          :accepted ->
            Fixture.follow(context.viewer, author)
            context.viewer

          :pending ->
            Fixture.follow(context.viewer, author, :follow_pending)
            context.viewer

          :remote_local ->
            insert(:user, local: false)

          :stranger ->
            context.viewer
        end

      ids =
        author |> ActivityPub.fetch_user_activities(viewer, %{pinned: true}) |> Enum.map(& &1.id)

      assert public.id in ids
      assert private.id in ids == unquote(viewer_type) in [:owner, :accepted]
    end
  end
end

# End of cached_envelope_visibility_contract_test.exs.
