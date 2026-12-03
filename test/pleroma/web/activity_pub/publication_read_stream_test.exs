# Unfathomably ActivityPub
# File: publication_read_stream_test.exs
# Purpose: Compare stored event rendering with current outbox and stream reads.
# Responsibilities: Stable identities/dates, edit parity and deletion suppression.
# Does not contact peers, run migrations or create production posts.

defmodule Pleroma.Web.ActivityPub.PublicationReadStreamTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.UserView
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.StreamerView

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    :ok
  end

  defp page(activity, author) do
    UserView.render("activity_collection_page.json", %{
      activities: [activity],
      iri: author.ap_id <> "/outbox",
      pagination: %{},
      total_items: 1
    })
  end

  defp same_instant?(first, second) do
    with {:ok, first, _offset} <- DateTime.from_iso8601(first),
         {:ok, second, _offset} <- DateTime.from_iso8601(second) do
      DateTime.compare(DateTime.truncate(first, :second), DateTime.truncate(second, :second)) ==
        :eq
    end
  end

  test "edited outbox and stream reads retain publication identity and use current content", %{
    conn: conn
  } do
    author = insert(:user)
    assert {:ok, post} = CommonAPI.post(author, %{status: "Original read projection"})
    original = Object.normalize(post, fetch: false)
    assert {:ok, _update} = CommonAPI.update(author, post, %{status: "Current edited projection"})

    # Database bookkeeping is not the publication date. Changing it must not
    # synthesize a new event identity or a later creation date during a read.
    current = Repo.get!(Activity, post.id)

    current =
      Repo.update!(
        Ecto.Changeset.change(current,
          inserted_at: ~N[2031-01-02 03:04:05],
          updated_at: ~N[2032-01-02 03:04:05]
        )
      )

    User.set_cache(author)
    body = conn |> get("/users/#{author.nickname}/outbox?page=true") |> json_response(200)
    assert [wire] = body["orderedItems"]
    assert wire["id"] == post.data["id"]
    assert wire["published"] == post.data["published"]
    assert wire["object"]["id"] == original.data["id"]
    assert wire["object"]["published"] == original.data["published"]
    assert wire["object"]["content"] =~ "Current edited projection"

    event = StreamerView.render("status_update.json", current, "public") |> Jason.decode!()
    status = Jason.decode!(event["payload"])
    assert event["event"] == "status.update"
    assert status["id"] == post.id
    assert status["content"] == wire["object"]["content"]
    assert same_instant?(status["created_at"], wire["object"]["published"])
    assert same_instant?(status["edited_at"], wire["object"]["updated"])
  end

  test "stored Update envelopes retain their revision after a later object edit" do
    author = insert(:user)
    assert {:ok, post} = CommonAPI.post(author, %{status: "Original object"})
    object = Object.normalize(post, fetch: false)

    revision =
      object.data
      |> Map.put("content", "Stored event revision")
      |> Map.put("updated", "2026-01-02T03:04:05Z")

    assert {:ok, data, _meta} = Builder.update(author, revision)
    assert {:ok, stored, _meta} = ActivityPub.persist(data, local: true)
    assert {:ok, _later} = CommonAPI.update(author, post, %{status: "Newer current object"})
    assert [wire] = page(Repo.get!(Activity, stored.id), author)["orderedItems"]
    assert wire["id"] == stored.data["id"]
    assert wire["published"] == stored.data["published"]
    assert wire["updated"] == stored.data["updated"]
    assert wire["object"]["content"] == "Stored event revision"
    assert wire["object"]["updated"] == "2026-01-02T03:04:05Z"
    assert Object.get_by_ap_id(object.data["id"]).data["content"] =~ "Newer current object"
  end

  test "an older loaded event renders the current persisted edit" do
    author = insert(:user)
    assert {:ok, post} = CommonAPI.post(author, %{status: "Old loaded content"})
    stale = Activity.get_by_id_with_object(post.id)
    assert {:ok, _update} = CommonAPI.update(author, post, %{status: "Current stored content"})

    event = StreamerView.render("status_update.json", stale, "public") |> Jason.decode!()
    status = Jason.decode!(event["payload"])
    assert status["content"] =~ "Current stored content"
    refute status["content"] =~ "Old loaded content"
    assert status["id"] == post.id
  end

  test "a deleted post cannot reappear through a stale loaded stream event" do
    author = insert(:user)
    assert {:ok, post} = CommonAPI.post(author, %{status: "Deleted read projection"})
    stale = Activity.get_by_id_with_object(post.id)
    assert {:ok, _delete} = CommonAPI.delete(post.id, author)
    assert StreamerView.render("update.json", stale, "public") == nil
    assert StreamerView.render("status_update.json", stale, "public") == nil
  end
end

# end of publication_read_stream_test.exs
