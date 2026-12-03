# Project: Unfathomably moderation response contracts
# File: moderation_response_state_contract_test.exs
# Purpose: Keep administrative status results explicit after privacy changes.
# Responsibilities: Native viewer context, request keys and unavailable results.
# This file does not bypass production authorization or publish test posts.

defmodule Pleroma.Web.AdminAPI.ModerationResponseStateContractTest do
  use Pleroma.DataCase, async: false

  import Mock
  import Pleroma.Factory

  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.AdminAPI.StatusController
  alias Pleroma.Web.AdminAPI.StatusView

  setup do
    clear_config([:instance, :skip_thread_containment], true)
    clear_config([:instance, :admin_privileges], [:users_manage_activation_state])
    clear_config([:restrict_unauthenticated, :activities, :local], false)
    clear_config([:restrict_unauthenticated, :activities, :remote], false)
    author = insert(:user)
    admin = insert(:user, is_admin: true)
    %{author: author, admin: admin, post: Fixture.note(author, :public)}
  end

  defp edit(context, params, post \\ nil) do
    post = post || context.post
    conn = Fixture.conn(context.admin, StatusView) |> Map.put(:body_params, params)
    StatusController.update(conn, %{id: post.id})
  end

  test "an unrelated administrator receives the private status after changing scope", context do
    conn = edit(context, %{visibility: "private"})
    assert conn.status == 200
    body = Jason.decode!(conn.resp_body)
    assert body["id"] == context.post.id
    assert body["visibility"] == "private"
    assert body["account"]["id"] == context.author.id
  end

  test "an already-private status remains inspectable after a sensitivity edit", context do
    post = Fixture.note(context.author, :private)
    conn = edit(context, %{sensitive: true}, post)
    body = Jason.decode!(conn.resp_body)
    assert body["id"] == post.id
    assert body["visibility"] == "private"
    assert body["sensitive"]
  end

  test "string request keys preserve false sensitivity and private visibility", context do
    conn = edit(context, %{"visibility" => "private", "sensitive" => false})
    body = Jason.decode!(conn.resp_body)
    assert body["visibility"] == "private"
    assert body["sensitive"] == false
  end

  test "an explicit atom false value is not replaced by a string alias", context do
    conn = edit(context, %{:sensitive => false, "sensitive" => true})
    assert Jason.decode!(conn.resp_body)["sensitive"] == false
  end

  test "administrative show passes the current moderator into boost rendering", context do
    boost = Fixture.announce(context.author, Fixture.note(context.admin, :public))
    {:ok, _} = User.update_and_set_cache(Ecto.Changeset.change(context.author, is_active: false))
    conn = StatusController.show(Fixture.conn(context.admin, StatusView), %{id: boost.id})
    assert conn.status == 200
    assert Jason.decode!(conn.resp_body)["id"] == boost.id
  end

  test "administrative index passes viewer context without an implicit reader bypass", context do
    boost = Fixture.announce(context.author, Fixture.note(context.admin, :public))
    {:ok, _} = User.update_and_set_cache(Ecto.Changeset.change(context.author, is_active: false))
    params = %{godmode: true, local_only: false, page_size: 40, page: 1, with_reblogs: true}

    with_mock ActivityPub, [:passthrough], fetch_statuses: fn _, _ -> [boost] end do
      conn = StatusController.index(Fixture.conn(context.admin, StatusView), params)
      assert [%{"id" => id}] = Jason.decode!(conn.resp_body)
      assert id == boost.id
    end
  end

  test "editing an unavailable activity remains an ordinary not-found result", context do
    Repo.delete!(context.post)
    assert edit(context, %{sensitive: true}) == {:error, :not_found}
  end
end

# End of moderation_response_state_contract_test.exs.
