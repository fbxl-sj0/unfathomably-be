# Project: Unfathomably shared status authorization
# File: shared_status_access_contract_test.exs
# Purpose: Prevent cached envelopes from becoming permission grants.
# Responsibilities: Viewer roles, reposts, prefetch order and safe authors.
# This file does not publish activities or exercise production accounts.

defmodule Pleroma.Web.MastodonAPI.SharedStatusAccessContractTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  require Pleroma.Constants

  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Repo
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.RichMedia.Card

  setup do
    clear_config([:instance, :skip_thread_containment], true)
    clear_config([:restrict_unauthenticated, :activities, :local], false)
    clear_config([:restrict_unauthenticated, :activities, :remote], false)
    author = insert(:user)
    viewer = insert(:user)
    booster = insert(:user)
    %{author: author, viewer: viewer, booster: booster, post: Fixture.note(author, :public)}
  end

  defp show(activity, viewer \\ nil),
    do: StatusView.render("show.json", %{activity: activity, for: viewer})

  defp object_data(post, changes) do
    object =
      Repo.update!(Ecto.Changeset.change(post.object, data: Map.merge(post.object.data, changes)))

    %{post | object: object}
  end

  test "anonymous readers can see a public post", context do
    assert show(context.post).id == context.post.id
  end

  test "anonymous readers can see an unlisted post", context do
    post = Fixture.note(context.author, :unlisted)
    assert show(post).id == post.id
  end

  test "authenticated strangers can see a public post", context do
    assert show(context.post, context.viewer).id == context.post.id
  end

  test "the original author can see their private post", context do
    post = Fixture.note(context.author, :private)
    assert show(post, context.author).id == post.id
  end

  test "an accepted follower can see a private post", context do
    Fixture.follow(context.viewer, context.author)
    post = Fixture.note(context.author, :private)
    assert show(post, context.viewer).id == post.id
  end

  test "a pending follow is not a private-post grant", context do
    Fixture.follow(context.viewer, context.author, :follow_pending)
    assert show(Fixture.note(context.author, :private), context.viewer) == nil
  end

  test "a stranger cannot see a private post", context do
    assert show(Fixture.note(context.author, :private), context.viewer) == nil
  end

  test "an anonymous reader cannot see a private post", context do
    assert show(Fixture.note(context.author, :private)) == nil
  end

  test "a directly addressed reader can see the post", context do
    post = Fixture.note(context.author, :direct, recipient: context.viewer)
    assert show(post, context.viewer).id == post.id
  end

  test "an unaddressed reader cannot see a direct post", context do
    post = Fixture.note(context.author, :direct, recipient: context.booster)
    assert show(post, context.viewer) == nil
  end

  test "a public Create envelope cannot expose its private object", context do
    post = Fixture.note(context.author, :private)
    data = Map.put(post.data, "to", [Pleroma.Constants.as_public()])
    activity = %{post | data: data, recipients: [Pleroma.Constants.as_public()]}
    assert show(activity) == nil
    assert show(activity, context.viewer) == nil
  end

  test "owning an envelope does not grant another author's private object", context do
    post = Fixture.note(context.author, :private)

    data =
      Map.merge(post.data, %{
        "actor" => context.viewer.ap_id,
        "to" => [Pleroma.Constants.as_public()]
      })

    activity = %{post | actor: context.viewer.ap_id, data: data}
    assert show(activity, context.viewer) == nil
  end

  test "a private boost remains private even when the original is public", context do
    boost = Fixture.announce(context.booster, context.post, :private)
    assert show(boost, context.viewer) == nil
    assert show(boost) == nil
  end

  test "a private boost remains visible to its owner", context do
    boost = Fixture.announce(context.booster, context.post, :private)
    assert show(boost, context.booster).reblog.id == context.post.id
  end

  test "a public boost cannot grant a private original", context do
    post = Fixture.note(context.author, :private)
    boost = Fixture.announce(context.booster, post)
    assert show(boost) == nil
    assert show(boost, context.viewer) == nil
  end

  test "a public boost respects an accepted original-author follow", context do
    Fixture.follow(context.viewer, context.author)
    post = Fixture.note(context.author, :private)
    boost = Fixture.announce(context.booster, post)
    assert show(boost, context.viewer).reblog.id == post.id
  end

  test "index authorization precedes card lookup", context do
    post = Fixture.note(context.author, :private)

    with_mock Card, [:passthrough],
      get_by_activity: fn _, _ -> flunk("private card lookup") end do
      assert StatusView.render("index.json", %{
               activities: [post],
               for: context.viewer,
               as: :activity
             }) == []
    end
  end

  test "an index keeps only the visible stored slice", context do
    private = Fixture.note(context.author, :private)

    assert [%{id: id}] =
             StatusView.render("index.json", %{
               activities: [private, context.post, nil],
               for: context.viewer,
               as: :activity
             })

    assert id == context.post.id
  end

  test "context never exposes an inaccessible ancestor of a visible reply", context do
    thread_context = "https://example.test/contexts/private-ancestor"
    private_ancestor = Fixture.note(context.author, :private, context: thread_context)

    visible_reply =
      Fixture.note(context.viewer, :public, context: thread_context)
      |> object_data(%{"inReplyTo" => private_ancestor.object.data["id"]})

    visible_leaf =
      Fixture.note(context.viewer, :public, context: thread_context)
      |> object_data(%{"inReplyTo" => visible_reply.object.data["id"]})

    rendered =
      StatusView.render("context.json", %{
        activity: visible_leaf,
        activities: [private_ancestor, visible_reply],
        user: context.viewer
      })

    assert [%{id: visible_reply_id}] = rendered.ancestors
    assert visible_reply_id == to_string(visible_reply.id)
    refute to_string(private_ancestor.id) in Enum.map(rendered.ancestors, & &1.id)
  end

  test "a Tombstone is excluded before index prefetch", context do
    post = object_data(context.post, %{"type" => "Tombstone"})

    with_mock Card, [:passthrough],
      get_by_activity: fn _, _ -> flunk("Tombstone card lookup") end do
      assert StatusView.render("index.json", %{
               activities: [post],
               for: context.author,
               as: :activity
             }) == []
    end
  end

  test "a Tombstone has no ordinary status render", context do
    assert show(object_data(context.post, %{"type" => "Tombstone"}), context.author) == nil
  end

  test "a missing cached object is not hydrated by the renderer", context do
    data =
      Map.put(
        context.post.data,
        "object",
        "https://missing.example/objects/" <> Ecto.UUID.generate()
      )

    assert show(%{context.post | data: data, object: nil}, context.author) == nil
  end

  for {label, actor} <- [
        {"empty", ""},
        {"numeric", 42},
        {"embedded", %{"id" => "https://actor.example/a"}}
      ] do
    test "a #{label} object actor is not a renderable identity", context do
      assert show(
               object_data(context.post, %{"actor" => unquote(Macro.escape(actor))}),
               context.author
             ) == nil
    end
  end

  test "an entirely missing author returns nil", context do
    post = object_data(context.post, %{"actor" => nil})
    data = Map.delete(post.data, "actor")
    assert show(%{post | actor: nil, data: data}) == nil
  end

  test "a missing object actor keeps a valid envelope-author fallback", context do
    rendered = show(object_data(context.post, %{"actor" => nil}))
    assert rendered.account.id == context.author.id
  end

  test "a valid unresolved actor retains the real post with a placeholder account", context do
    post =
      object_data(context.post, %{
        "actor" => "https://unknown.example/actors/" <> Ecto.UUID.generate()
      })

    rendered = show(post)
    assert is_map(rendered.account)
    assert rendered.content =~ "Visibility contract fixture"
  end

  test "moderation inspection is explicit rather than an ordinary render flag", context do
    post = Fixture.note(context.author, :private)
    opts = %{activity: post, for: context.viewer}
    assert StatusView.render("show.json", opts) == nil
    assert StatusView.render_for_moderation(opts).id == post.id
  end

  test "a malformed envelope author is unavailable even to the moderation renderer", context do
    data = Map.put(context.post.data, "actor", 42)
    opts = %{activity: %{context.post | data: data}, for: context.author}
    assert StatusView.render("show.json", opts) == nil
    assert Pleroma.Web.AdminAPI.StatusView.render("show.json", opts) == nil
  end

  test "admin enrichment uses the valid stored envelope actor fallback", context do
    data = Map.delete(context.post.data, "actor")
    activity = %{context.post | data: data}
    rendered = Pleroma.Web.AdminAPI.StatusView.render("show.json", %{activity: activity})
    assert rendered.account.id == context.author.id
  end
end

# End of shared_status_access_contract_test.exs.
