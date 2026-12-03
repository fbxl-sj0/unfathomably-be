# Project: Unfathomably ActivityPub deletion privacy
# File: tombstone_visibility_test.exs
# Purpose: Keep deletion acknowledgements inside the original post audience.
# Responsibilities: Exercise persisted deletes, HTTP privacy and cache isolation.
# Does not exercise remote delivery or create production data.

defmodule Pleroma.Web.ActivityPub.TombstoneVisibilityTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.TombstoneVisibility
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  require Pleroma.Constants

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    clear_config([:restrict_unauthenticated, :activities, :local], false)
    clear_config([:restrict_unauthenticated, :activities, :remote], false)
    :ok
  end

  test "public deletion remains dereferenceable", %{conn: conn} do
    %{object: object, path: path} = deleted_post("public")
    assert %{"type" => "Tombstone", "id" => id} = json_response(fetch(conn, path), 410)
    assert id == object.data["id"]
  end

  test "unlisted deletion remains dereferenceable", %{conn: conn} do
    %{path: path} = deleted_post("unlisted")
    assert %{"type" => "Tombstone"} = json_response(fetch(conn, path), 410)
  end

  test "deletion retains the original addressing metadata" do
    %{object: original} = deleted_post("direct")
    tombstone = Object.get_by_ap_id(original.data["id"])
    fields = ["actor", "to", "cc", "directMessage", "listMessage"]
    assert Map.take(tombstone.data, fields) == Map.take(original.data, fields)
  end

  test "anonymous users cannot discover direct deletions", %{conn: conn} do
    %{path: path} = deleted_post("direct")
    json_response(fetch(conn, path), 404)
  end

  test "unrelated authenticated users cannot discover direct deletions", %{conn: conn} do
    %{path: path} = deleted_post("direct")
    json_response(fetch(conn, path, insert(:user)), 404)
  end

  test "direct deletion remains visible to its author", %{conn: conn} do
    %{path: path, author: author} = deleted_post("direct")
    json_response(fetch(conn, path, author), 410)
  end

  test "direct deletion remains visible to its addressed recipient", %{conn: conn} do
    %{path: path, recipient: recipient} = deleted_post("direct")
    json_response(fetch(conn, path, recipient), 410)
  end

  test "anonymous users cannot discover followers-only deletions", %{conn: conn} do
    %{path: path} = deleted_post("private")
    json_response(fetch(conn, path), 404)
  end

  test "unrelated authenticated users cannot discover followers-only deletions", %{conn: conn} do
    %{path: path} = deleted_post("private")
    json_response(fetch(conn, path, insert(:user)), 404)
  end

  test "followers can dereference followers-only deletions", %{conn: conn} do
    author = insert(:user)
    follower = insert(:user)
    assert {:ok, _, _} = User.follow(follower, author)
    %{path: path} = deleted_post("private", author)
    json_response(fetch(conn, path, follower), 410)
  end

  test "anonymous users cannot discover local-only deletions", %{conn: conn} do
    %{path: path} = deleted_post("local")
    json_response(fetch(conn, path), 404)
  end

  test "remote actors cannot discover local-only deletions", %{conn: conn} do
    %{path: path} = deleted_post("local")
    json_response(fetch(conn, path, insert(:user, local: false)), 404)
  end

  test "local readers can dereference local-only deletions", %{conn: conn} do
    %{path: path} = deleted_post("local")
    json_response(fetch(conn, path, insert(:user)), 410)
  end

  test "anonymous activity restrictions apply to public deletions", %{conn: conn} do
    clear_config([:restrict_unauthenticated, :activities, :local], true)
    %{path: path, author: author} = deleted_post("public")
    json_response(fetch(conn, path), 404)
    json_response(fetch(conn, path, author), 410)
  end

  test "unknown legacy tombstone audiences do not imply public visibility", %{conn: conn} do
    tombstone = insert(:tombstone)
    json_response(fetch(conn, URI.parse(tombstone.data["id"]).path), 404)
  end

  test "an authorized private response cannot populate the anonymous cache", %{conn: conn} do
    %{path: path, recipient: recipient} = deleted_post("direct")
    json_response(fetch(conn, path, recipient), 410)
    json_response(fetch(conn, path), 404)
    json_response(fetch(conn, path, insert(:user)), 404)
  end

  test "HEAD preserves public deletion status without a body", %{conn: conn} do
    %{path: path} = deleted_post("public")

    conn
    |> put_req_header("accept", "application/activity+json")
    |> head(path)
    |> response(410)
    |> then(&assert(&1 == ""))
  end

  test "HEAD cannot disclose a private deletion", %{conn: conn} do
    %{path: path} = deleted_post("direct")

    conn
    |> put_req_header("accept", "application/activity+json")
    |> head(path)
    |> response(404)
  end

  test "public tombstone responses contain no audience or post enrichment", %{conn: conn} do
    %{path: path} = deleted_post("public")
    body = json_response(fetch(conn, path), 410)
    assert Enum.sort(Map.keys(body)) == ["@context", "deleted", "formerType", "id", "type"]
  end

  test "authorized private tombstones do not expose recipients", %{conn: conn} do
    %{path: path, recipient: recipient} = deleted_post("direct")
    response = fetch(conn, path, recipient)
    body = json_response(response, 410)
    assert Enum.sort(Map.keys(body)) == ["@context", "deleted", "formerType", "id", "type"]
    assert get_resp_header(response, "cache-control") == ["private, no-store"]
  end

  test "deletion acknowledgements do not make erased objects visible in timelines" do
    %{object: original, author: author} = deleted_post("public")
    tombstone = Object.get_by_ap_id(original.data["id"])
    assert TombstoneVisibility.visible_for_user?(tombstone, author)
    refute Visibility.visible_for_user?(tombstone, author)
    refute Visibility.visible_for_user?(tombstone, nil)
    refute Visibility.is_public?(tombstone)
  end

  test "malformed former types cannot authorize a deletion" do
    public = Pleroma.Constants.as_public()

    Enum.each([nil, "", "Tombstone", %{"type" => "Note"}, ["Note"]], fn former_type ->
      tombstone = %Object{
        data: %{"type" => "Tombstone", "formerType" => former_type, "to" => [public]}
      }

      refute TombstoneVisibility.visible_for_user?(tombstone, nil)
    end)
  end

  test "a repeated deletion keeps its original access rule and acknowledgement", %{conn: conn} do
    %{path: path, object: original} = deleted_post("public")
    tombstone = Object.get_by_ap_id(original.data["id"])
    assert {:ok, repeated, _} = Object.delete(tombstone)
    assert repeated.data == tombstone.data
    assert json_response(fetch(conn, path), 410)
  end

  defp deleted_post(visibility, author \\ nil) do
    author = author || insert(:user)
    recipient = insert(:user)

    status =
      if visibility == "direct",
        do: "private fixture @#{recipient.nickname}",
        else: "deletion privacy fixture"

    assert {:ok, activity} = CommonAPI.post(author, %{status: status, visibility: visibility})
    object = Object.normalize(activity, fetch: false)
    assert {:ok, _, _} = Object.delete(object)

    %{
      author: author,
      recipient: recipient,
      object: object,
      path: URI.parse(object.data["id"]).path
    }
  end

  defp fetch(conn, path, user \\ nil) do
    conn
    |> assign(:user, user)
    |> put_req_header("accept", "application/activity+json")
    |> get(path)
  end
end

# end of tombstone_visibility_test.exs
