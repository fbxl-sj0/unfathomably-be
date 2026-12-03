# Project: Unfathomably admin status API
# File: admin_status_unavailable_contract_test.exs
# Purpose: Keep missing status renders from becoming server exceptions.
# Responsibilities: Tombstones, missing objects and intentional admin access.
# This file does not change moderation authorization or publish test posts.

defmodule Pleroma.Web.AdminAPI.AdminStatusUnavailableContractTest do
  use Pleroma.DataCase, async: false

  import Pleroma.Factory

  alias Pleroma.NativeVisibilityContractFixture, as: Fixture
  alias Pleroma.Repo
  alias Pleroma.Web.AdminAPI.StatusController
  alias Pleroma.Web.AdminAPI.StatusView

  setup do
    author = insert(:user)
    post = Fixture.note(author, :public)
    %{author: author, post: post}
  end

  defp tombstone(post) do
    object =
      Repo.update!(
        Ecto.Changeset.change(post.object, data: Map.put(post.object.data, "type", "Tombstone"))
      )

    %{post | object: object}
  end

  test "a Tombstone render returns nil instead of BadMapError", context do
    assert StatusView.render("show.json", %{activity: tombstone(context.post)}) == nil
  end

  test "an unavailable object render returns nil instead of BadMapError", context do
    data =
      Map.put(
        context.post.data,
        "object",
        "https://missing.example/objects/" <> Ecto.UUID.generate()
      )

    activity = Repo.update!(Ecto.Changeset.change(context.post, data: data))
    activity = %{activity | object: nil}
    assert StatusView.render("show.json", %{activity: activity}) == nil
  end

  test "admin status lists skip the unavailable entry", context do
    rendered =
      StatusView.render("index.json", %{activities: [tombstone(context.post)], as: :activity})

    assert rendered == []
  end

  test "show reports a deleted object as not found", context do
    activity = tombstone(context.post)

    assert StatusController.show(Fixture.conn(context.author, StatusView), %{id: activity.id}) ==
             {:error, :not_found}
  end

  test "normal admin status enrichment still renders the account", context do
    rendered = StatusView.render("show.json", %{activity: context.post})
    assert rendered.id == context.post.id
    assert rendered.account.id == context.author.id
  end

  test "intentional admin inspection of a private ordinary post remains available", context do
    post = Fixture.note(context.author, :private)
    conn = StatusController.show(Fixture.conn(context.author, StatusView), %{id: post.id})
    assert conn.status == 200
    assert Jason.decode!(conn.resp_body)["id"] == post.id
  end
end

# End of admin_status_unavailable_contract_test.exs.
