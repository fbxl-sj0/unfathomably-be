# Project: Unfathomably publication activation boundaries
# File: publication_author_state_contract_test.exs
# Purpose: Keep disabled-author publications out of ordinary cached surfaces.
# Responsibilities: Current actor state, native roles, cleanup and API responses.
# This file does not publish posts or alter production users.

defmodule Pleroma.Web.ActivityPub.PublicationAuthorStateContractTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.NativeObject
  alias Pleroma.Web.ActivityPub.NativeObjectResolver
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.MastodonAPI.BookShelfController
  alias Pleroma.Web.MastodonAPI.NativeObjectController
  alias Pleroma.Web.MastodonAPI.StatusController
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.RichMedia.Card

  setup do
    clear_config([:instance, :skip_thread_containment], true)
    clear_config([:instance, :admin_privileges], [:users_manage_activation_state])
    clear_config([:instance, :moderator_privileges], [])
    clear_config([:restrict_unauthenticated, :activities, :local], false)
    clear_config([:restrict_unauthenticated, :activities, :remote], false)
    author = insert(:user)
    viewer = insert(:user)
    admin = insert(:user, is_admin: true)
    booster = insert(:user)

    %{
      author: author,
      viewer: viewer,
      admin: admin,
      booster: booster,
      post: Fixture.note(author, :public)
    }
  end

  defp disabled!(user) do
    {:ok, updated} = User.update_and_set_cache(Ecto.Changeset.change(user, is_active: false))
    updated
  end

  defp show(activity, viewer),
    do: StatusView.render("show.json", %{activity: activity, for: viewer})

  defp native_conn(user), do: Fixture.conn(user, StatusView)

  test "an active stored author is visible", context do
    assert User.publication_author_visible?(context.author.ap_id, context.viewer)
  end

  test "an anonymous reader cannot see a disabled author", context do
    author = disabled!(context.author)
    refute User.publication_author_visible?(author.ap_id)
  end

  test "a stranger cannot see a disabled author", context do
    author = disabled!(context.author)
    refute User.publication_author_visible?(author.ap_id, context.viewer)
  end

  test "the stored owner can inspect a disabled author", context do
    author = disabled!(context.author)
    assert User.publication_author_visible?(author.ap_id, context.author)
  end

  test "a native activation administrator retains inspection", context do
    author = disabled!(context.author)
    assert User.publication_author_visible?(author.ap_id, context.admin)
  end

  test "an unprivileged moderator does not gain inspection", context do
    author = disabled!(context.author)
    moderator = insert(:user, is_moderator: true)
    refute User.publication_author_visible?(author.ap_id, moderator)
  end

  test "a specifically privileged moderator retains inspection", context do
    clear_config([:instance, :moderator_privileges], [:users_manage_activation_state])
    author = disabled!(context.author)
    moderator = insert(:user, is_moderator: true)
    assert User.publication_author_visible?(author.ap_id, moderator)
  end

  test "foreign administrator flags do not grant native moderation", context do
    author = disabled!(context.author)
    remote = insert(:user, local: false, is_admin: true, is_moderator: true)
    refute User.publication_author_visible?(author.ap_id, remote)
  end

  test "a valid unknown actor does not lose its cached publication" do
    assert User.publication_author_visible?(
             "https://unknown.example/actors/" <> Ecto.UUID.generate()
           )
  end

  test "empty or missing identities are not publication authorities" do
    refute User.publication_author_visible?("")
    refute User.publication_author_visible?(nil)
  end

  test "malformed identities are not publication authorities" do
    refute User.publication_author_visible?(42)
    refute User.publication_author_visible?(%{"id" => "https://actor.example/a"})
  end

  test "invalid UTF-8 is rejected before cached actor lookup" do
    refute User.publication_author_visible?(<<255>>)
  end

  test "anonymous profile restrictions are not post audience restrictions", context do
    clear_config([:restrict_unauthenticated, :profiles, :local], true)
    assert User.visible_for(context.author, nil) == :restrict_unauthenticated
    assert Visibility.visible_for_user?(context.post, nil)
  end

  test "remote registration flags do not deactivate an active publication" do
    author = insert(:user, local: false, is_approved: false, is_confirmed: false)
    assert User.publication_author_visible?(author.ap_id)
  end

  test "a retained ordinary publication is hidden after activation changes", context do
    original = context.post.object.data
    assert show(context.post, context.viewer)
    disabled!(context.author)
    refute Visibility.visible_for_user?(context.post, context.viewer)
    assert show(context.post, context.viewer) == nil
    assert Repo.get!(Object, context.post.object.id).data == original
  end

  test "reactivation restores a retained publication without rewriting it", context do
    author = disabled!(context.author)
    assert show(context.post, context.viewer) == nil
    {:ok, _} = User.update_and_set_cache(Ecto.Changeset.change(author, is_active: true))
    assert show(context.post, context.viewer).id == context.post.id
  end

  test "a public boost cannot bypass the disabled original author", context do
    boost = Fixture.announce(context.booster, context.post)
    disabled!(context.author)
    assert show(boost, context.viewer) == nil
  end

  test "a public original does not bypass a disabled sharer", context do
    boost = Fixture.announce(context.booster, context.post)
    disabled!(context.booster)
    assert show(boost, context.viewer) == nil
  end

  test "index filtering precedes card lookup for disabled publications", context do
    disabled!(context.author)
    visible = Fixture.note(context.booster, :public)
    hidden_id = context.post.id

    with_mock Card, [:passthrough],
      get_by_activity: fn activity, _ ->
        refute activity.id == hidden_id
        nil
      end do
      assert [%{id: id}] =
               StatusView.render("index.json", %{
                 activities: [context.post, visible],
                 for: context.viewer,
                 as: :activity
               })

      assert id == visible.id
    end
  end

  test "Delete cleanup is not rejected by the publication lifecycle gate", context do
    disabled!(context.author)
    activity = %{context.post | data: Map.put(context.post.data, "type", "Delete")}
    assert Visibility.visible_for_user?(activity, nil)
  end

  test "Undo cleanup is not rejected by the publication lifecycle gate", context do
    disabled!(context.author)
    activity = %{context.post | data: Map.put(context.post.data, "type", "Undo")}
    assert Visibility.visible_for_user?(activity, context.viewer)
  end

  test "standalone actorless catalogue data retains its audience rules", context do
    data = context.post.object.data |> Map.delete("actor") |> Map.put("type", "Work")
    object = %{context.post.object | data: data}
    assert Visibility.visible_for_user?(object, nil)
  end

  test "disabled account libraries are unavailable to strangers", context do
    disabled!(context.author)

    assert BookShelfController.account_index(native_conn(context.viewer), %{
             "id" => context.author.id
           }) ==
             {:error, :not_found}
  end

  test "disabled account Worlds counters are unavailable to strangers", context do
    disabled!(context.author)

    assert BookShelfController.worlds(native_conn(context.viewer), %{"id" => context.author.id}) ==
             {:error, :not_found}
  end

  test "disabled account workspace lists are unavailable to strangers", context do
    disabled!(context.author)

    conn =
      NativeObjectController.account_workspace_states(native_conn(context.viewer), %{
        "id" => context.author.id
      })

    assert conn.status == 404
  end

  test "a disabled root cannot start context hydration", context do
    disabled!(context.author)

    assert StatusController.context(native_conn(context.viewer), %{id: context.post.id}) ==
             {:error, :not_found}
  end

  test "a disabled root cannot expose an ancestor slice", context do
    disabled!(context.author)

    assert StatusController.context_ancestors(native_conn(context.viewer), %{id: context.post.id}) ==
             {:error, :not_found}
  end

  test "a disabled root cannot expose a descendant slice", context do
    disabled!(context.author)

    assert StatusController.context_descendants(native_conn(context.viewer), %{
             id: context.post.id
           }) ==
             {:error, :not_found}
  end

  test "native resolution does not serialize an unavailable status as null", context do
    disabled!(context.author)
    post = context.post

    with_mock NativeObjectResolver, [:passthrough],
      resolve: fn _, _ -> {:ok, {:status, post}} end do
      conn =
        NativeObjectController.resolve(native_conn(context.viewer), %{
          "q" => post.object.data["id"]
        })

      assert conn.status == 404

      assert Jason.decode!(conn.resp_body)["error"] ==
               "No public native object was found at that URL"
    end
  end

  test "native creation does not serialize an unavailable status as null", context do
    disabled!(context.author)
    post = context.post

    with_mock NativeObject, [:passthrough], create: fn _, _ -> {:ok, post} end do
      assert NativeObjectController.create(native_conn(context.viewer), %{}) ==
               {:error, :not_found}
    end
  end

  test "native updates do not serialize an unavailable status as null", context do
    disabled!(context.author)
    post = context.post

    with_mock NativeObject, [:passthrough], update: fn _, _, _ -> {:ok, post} end do
      assert NativeObjectController.update(native_conn(context.viewer), %{"id" => post.id}) ==
               {:error, :not_found}
    end
  end

  test "native resolution still returns an available status body", context do
    post = context.post

    with_mock NativeObjectResolver, [:passthrough],
      resolve: fn _, _ -> {:ok, {:status, post}} end do
      conn =
        NativeObjectController.resolve(native_conn(context.viewer), %{
          "q" => post.object.data["id"]
        })

      assert conn.status == 200
      body = Jason.decode!(conn.resp_body)
      assert body["result_type"] == "status"
      assert body["status"]["id"] == post.id
    end
  end

  test "native resolution reports a retained Tombstone as unavailable", context do
    object =
      Repo.update!(
        Ecto.Changeset.change(context.post.object,
          data: Map.put(context.post.object.data, "type", "Tombstone")
        )
      )

    post = %{context.post | object: object}

    with_mock NativeObjectResolver, [:passthrough],
      resolve: fn _, _ -> {:ok, {:status, post}} end do
      conn =
        NativeObjectController.resolve(native_conn(context.viewer), %{
          "q" => post.object.data["id"]
        })

      assert conn.status == 404

      assert Jason.decode!(conn.resp_body)["error"] ==
               "No public native object was found at that URL"
    end
  end

  test "native resource resolution keeps its distinct response contract", context do
    resource = %{uri: "https://catalogue.example/books/fixture", family: "books"}

    with_mock NativeObjectResolver, [:passthrough],
      resolve: fn _, _ -> {:ok, {:resource, resource}} end do
      conn = NativeObjectController.resolve(native_conn(context.viewer), %{"q" => resource.uri})
      body = Jason.decode!(conn.resp_body)
      assert conn.status == 200
      assert body["result_type"] == "resource"
      assert body["resource"]["uri"] == resource.uri
    end
  end

  test "a valid unresolved original keeps its content during identity hydration", context do
    data =
      Map.put(
        context.post.object.data,
        "actor",
        "https://unknown.example/actors/" <> Ecto.UUID.generate()
      )

    object = Repo.update!(Ecto.Changeset.change(context.post.object, data: data))
    rendered = show(%{context.post | object: object}, context.viewer)
    assert rendered.content =~ "Visibility contract fixture"
  end
end

# End of publication_author_state_contract_test.exs.
