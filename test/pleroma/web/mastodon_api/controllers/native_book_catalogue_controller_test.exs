# Unfathomably BE: native_book_catalogue_controller_test.exs
# Exercise authenticated catalogue authoring through the public controller.
# This file does not contact peers or create production catalogue records.

defmodule Pleroma.Web.MastodonAPI.NativeBookCatalogueControllerTest do
  use Pleroma.Web.ConnCase

  import Pleroma.Factory

  alias Pleroma.Object
  alias Pleroma.Web.Streamer

  @moduletag needs_streamer: true
  @catalogue_path "/api/v1/discovery/native-objects"

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    oauth_access(["write:statuses"])
  end

  defp params(template, title, fields \\ %{}) do
    %{
      "content" => "Catalogue description.",
      "fields" => fields,
      "template" => template,
      "title" => title,
      "visibility" => "public"
    }
  end

  defp authenticated(conn, user, token) do
    conn |> recycle() |> assign(:user, user) |> assign(:token, token)
  end

  test "returns a catalogue resource rather than an invented status", %{conn: conn} do
    response =
      conn |> post(@catalogue_path, params("book_work", "A catalogue work")) |> json_response(200)

    assert %{
             "catalogue_record" => %{"activity_id" => activity_id, "id" => id, "object" => object}
           } = response

    assert is_binary(activity_id)
    assert object["id"] == id
    assert object["type"] == "Work"
    assert object["title"] == "A catalogue work"
    refute Map.has_key?(response, "id")
    refute Map.has_key?(object, "pleroma_internal")
    refute Map.has_key?(object, "bto")
    refute Map.has_key?(object, "bcc")
  end

  test "creates linked author, work and edition records", %{conn: conn, user: user, token: token} do
    author =
      conn |> post(@catalogue_path, params("book_author", "An author")) |> json_response(200)

    author_id = author["catalogue_record"]["id"]

    work =
      conn
      |> authenticated(user, token)
      |> post(@catalogue_path, params("book_work", "A work", %{"author_uri" => author_id}))
      |> json_response(200)

    assert work["catalogue_record"]["object"]["authors"] == [author_id]
    work_id = work["catalogue_record"]["id"]

    edition =
      conn
      |> authenticated(user, token)
      |> post(
        @catalogue_path,
        Map.put(
          params("book_edition", "An edition", %{"isbn" => "9780140328721"}),
          "reference_url",
          work_id
        )
      )
      |> json_response(200)

    assert edition["catalogue_record"]["object"]["type"] == "Edition"
    assert edition["catalogue_record"]["object"]["work"] == work_id
    assert edition["catalogue_record"]["object"]["isbn13"] == "9780140328721"
  end

  test "edits the owned work through its activity id", %{conn: conn, user: user, token: token} do
    created =
      conn |> post(@catalogue_path, params("book_work", "Original work")) |> json_response(200)

    record = created["catalogue_record"]

    edited =
      conn
      |> authenticated(user, token)
      |> put(@catalogue_path <> "/" <> record["activity_id"], params("book_work", "Revised work"))
      |> json_response(200)

    assert edited["catalogue_record"]["activity_id"] == record["activity_id"]
    assert edited["catalogue_record"]["id"] == record["id"]
    assert edited["catalogue_record"]["object"]["type"] == "Work"
    assert edited["catalogue_record"]["object"]["title"] == "Revised work"
  end

  test "rejects another user's catalogue edit", %{conn: conn} do
    created =
      conn |> post(@catalogue_path, params("book_work", "Owned work")) |> json_response(200)

    intruder = insert(:user)
    token = insert(:oauth_token, user: intruder, scopes: ["write:statuses"])

    conn
    |> authenticated(intruder, token)
    |> put(
      @catalogue_path <> "/" <> created["catalogue_record"]["activity_id"],
      params("book_work", "Stolen work")
    )
    |> json_response(403)

    assert Object.get_by_ap_id(created["catalogue_record"]["id"]).data["title"] == "Owned work"
  end

  test "rejects an uncached edition parent with an ordinary client error", %{conn: conn} do
    response =
      conn
      |> post(
        @catalogue_path,
        Map.put(
          params("book_edition", "An edition"),
          "reference_url",
          "https://books.example/missing-work"
        )
      )
      |> json_response(422)

    assert is_binary(response["error"])
    refute Map.has_key?(response, "catalogue_record")
  end

  test "uses an owned uploaded image as a cover", %{conn: conn, user: user} do
    attachment = insert(:attachment, user: user)

    response =
      conn
      |> post(
        @catalogue_path,
        Map.put(params("book_work", "Illustrated work"), "media_ids", [to_string(attachment.id)])
      )
      |> json_response(200)

    cover = response["catalogue_record"]["object"]["cover"]
    assert cover["type"] == "Image"
    assert is_binary(cover["url"])
    assert String.starts_with?(cover["mediaType"], "image/")
  end

  test "cannot reuse someone else's uploaded cover", %{conn: conn} do
    owner = insert(:user)
    attachment = insert(:attachment, user: owner)

    conn
    |> post(
      @catalogue_path,
      Map.put(params("book_work", "Unowned cover"), "media_ids", [to_string(attachment.id)])
    )
    |> json_response(422)
  end

  test "catalogue creation does not emit a normal status stream update", %{conn: conn, user: user} do
    token = insert(:oauth_token, user: user, scopes: ["read"])
    assert {:ok, _topic} = Streamer.get_topic_and_add_socket("user", user, token)

    conn
    |> post(@catalogue_path, params("book_work", "Quiet catalogue work"))
    |> json_response(200)

    refute_receive {:render_with_user, _, "update.json", _, _}, 100
    refute_receive {:text, _}, 100
  end

  test "catalogue creation is absent from public and home timelines", %{conn: conn, user: user} do
    created =
      conn |> post(@catalogue_path, params("book_work", "Quiet work")) |> json_response(200)

    assert {:ok, ordinary} =
             Pleroma.Web.CommonAPI.post(user, %{status: "An ordinary social post"})

    token = insert(:oauth_token, user: user, scopes: ["read:statuses"])

    for {route, query} <- [
          {"/api/v1/timelines/public", %{}},
          {"/api/v1/timelines/public", %{"local" => "true"}},
          {"/api/v1/timelines/home", %{}}
        ] do
      statuses = conn |> authenticated(user, token) |> get(route, query) |> json_response(200)
      ids = Enum.map(statuses, & &1["id"])
      assert ordinary.id in ids
      refute created["catalogue_record"]["activity_id"] in ids
    end
  end

  test "catalogue mentions are quiet while ordinary mentions still notify", %{
    conn: conn,
    user: user
  } do
    recipient = insert(:user)
    mention = "A biography mentioning @#{recipient.nickname}"
    payload = Map.put(params("book_author", "Quiet author"), "content", mention)
    response = conn |> post(@catalogue_path, payload) |> json_response(200)
    activity_id = response["catalogue_record"]["activity_id"]

    activity = Pleroma.Activity.get_by_id_with_object(activity_id)
    assert {:ok, []} = Pleroma.Notification.create_notifications(activity)
    refute Pleroma.Repo.get_by(Pleroma.Notification, activity_id: activity_id)
    assert {:ok, ordinary} = Pleroma.Web.CommonAPI.post(user, %{status: mention})
    assert {:ok, [_ | _]} = Pleroma.Notification.create_notifications(ordinary)
    assert Pleroma.Repo.get_by(Pleroma.Notification, activity_id: ordinary.id)
  end

  test "editing catalogue text preserves an existing owned cover", %{
    conn: conn,
    user: user,
    token: token
  } do
    attachment = insert(:attachment, user: user)

    payload =
      Map.put(params("book_work", "Illustrated work"), "media_ids", [to_string(attachment.id)])

    created = conn |> post(@catalogue_path, payload) |> json_response(200)
    record = created["catalogue_record"]

    edited =
      conn
      |> authenticated(user, token)
      |> put(
        @catalogue_path <> "/" <> record["activity_id"],
        params("book_work", "Illustrated work, revised")
      )
      |> json_response(200)

    assert edited["catalogue_record"]["object"]["cover"] == record["object"]["cover"]
    assert edited["catalogue_record"]["object"]["image"] == record["object"]["image"]
  end

  test "catalogue edits do not notify mentioned accounts", %{conn: conn, user: user, token: token} do
    recipient = insert(:user)
    mention = "An updated biography mentioning @#{recipient.nickname}"

    created =
      conn |> post(@catalogue_path, params("book_author", "Quiet author")) |> json_response(200)

    record = created["catalogue_record"]
    payload = Map.put(params("book_author", "Quiet author, revised"), "content", mention)

    conn
    |> authenticated(user, token)
    |> put(@catalogue_path <> "/" <> record["activity_id"], payload)
    |> json_response(200)

    update =
      Pleroma.Repo.all(Pleroma.Activity)
      |> Enum.find(
        &(&1.data["type"] == "Update" and get_in(&1.data, ["object", "id"]) == record["id"])
      )

    assert %Pleroma.Activity{} = update
    assert {:ok, []} = Pleroma.Notification.create_notifications(update)
    refute Pleroma.Repo.get_by(Pleroma.Notification, activity_id: update.id)
  end
end

# end of native_book_catalogue_controller_test.exs
