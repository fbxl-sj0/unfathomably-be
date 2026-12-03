# Unfathomably BE: book_catalogue_controller_test.exs
# Check OAuth boundaries and actual owner editor records. No production writes.

defmodule Pleroma.Web.MastodonAPI.BookCatalogueControllerTest do
  use Pleroma.Web.ConnCase, async: true

  @catalogue_path "/api/v1/discovery/books/catalogue"
  @create_path "/api/v1/discovery/native-objects"

  test "requires authentication", %{conn: conn} do
    assert get(conn, @catalogue_path) |> json_response(401)
  end

  test "requires search scope" do
    %{conn: conn} = oauth_access(["read:statuses"])
    assert get(conn, @catalogue_path) |> json_response(403)
  end

  test "returns an empty bounded catalogue to an authenticated reader" do
    %{conn: conn} = oauth_access(["read:search"])

    assert %{"items" => [], "has_more" => false, "next_before" => nil} =
             get(conn, @catalogue_path) |> json_response(200)
  end

  test "rejects bad cursors as a client error" do
    %{conn: conn} = oauth_access(["read:search"])

    assert %{"error" => _} =
             get(conn, @catalogue_path, %{"before" => "undefined"}) |> json_response(400)
  end

  test "provides edit identity only to the actual local catalogue creator" do
    %{conn: conn, user: user} = oauth_access(["write:statuses", "read:search"])

    created =
      post(conn, @create_path, %{
        template: "book_work",
        title: "Local book",
        content: "Original book description",
        visibility: "public",
        fields: %{book_action: "work"}
      })
      |> json_response(200)

    id = created["catalogue_record"]["id"]
    activity_id = created["catalogue_record"]["activity_id"]
    own = get(conn, @catalogue_path, %{"owned" => "1"}) |> json_response(200)

    assert [
             %{
               "id" => ^id,
               "activity_id" => ^activity_id,
               "can_edit" => true,
               "last_edited_by" => %{"id" => editor_id, "title" => editor_title}
             }
           ] = own["items"]

    assert editor_id == user.ap_id
    assert is_binary(editor_title) and editor_title != ""

    %{conn: other} = oauth_access(["read:search"])
    public = get(other, @catalogue_path) |> json_response(200)
    assert [%{"id" => ^id, "activity_id" => nil, "can_edit" => false}] = public["items"]
    assert %{"items" => []} = get(other, @catalogue_path, %{"owned" => "1"}) |> json_response(200)
  end
end

# end of book_catalogue_controller_test.exs
