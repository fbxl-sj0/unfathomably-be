# Unfathomably BE: plaintext_boundary_test.exs
# Purpose: Prove plaintext boundaries on real unauthenticated StaticFE routes.
# Responsibilities: Names, titles, warnings, rich bodies and native emoji.
# Does not perform production writes or test frontend application navigation.

defmodule Pleroma.Web.StaticFE.PlaintextBoundaryTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  setup %{conn: conn} do
    clear_config([:static_fe, :enabled], true)
    clear_config([:media_proxy, :enabled], false)
    %{conn: put_req_header(conn, "accept", "text/html")}
  end

  test "profile display names preserve literal markup", %{conn: conn} do
    name = "Alice <strong>reader</strong> & friends"
    user = insert(:user, name: name, emoji: %{})
    html = conn |> get("/users/#{user.nickname}") |> html_response(200)
    assert html =~ "&lt;strong&gt;reader&lt;/strong&gt;"
    assert Floki.find(Floki.parse_document!(html), "header h3 strong") == []
  end

  test "notice author names cannot inject elements", %{conn: conn} do
    name = ~s|<img src=x onerror="alert(1)"> reader|
    user = insert(:user, name: name, emoji: %{})
    {:ok, activity} = CommonAPI.post(user, %{status: "Owned fixture post"})
    html = conn |> get("/notice/#{activity.id}") |> html_response(200)
    names = Floki.find(Floki.parse_document!(html), ".h-card .p-name")
    assert Floki.text(names) == name
    assert Floki.find(names, "img") == []
  end

  test "Page names remain plaintext on notice routes", %{conn: conn} do
    title = ~s|<img src=x onerror="alert(1)"> A title|
    activity = post_with_data(%{"type" => "Page", "name" => title})
    html = conn |> get("/notice/#{activity.id}") |> html_response(200)
    titles = Floki.find(Floki.parse_document!(html), ".activity-content summary.p-name")
    assert Floki.text(titles) == title
    assert Floki.find(titles, "img") == []
  end

  test "content warnings remain plaintext on notice routes", %{conn: conn} do
    title = ~s|<a href="javascript:alert(1)">warning</a>|
    activity = post_with_data(%{"summary" => title}, ["name"])
    html = conn |> get("/notice/#{activity.id}") |> html_response(200)
    titles = Floki.find(Floki.parse_document!(html), ".activity-content summary.p-name")
    assert Floki.text(titles) == title
    assert Floki.find(titles, "a") == []
  end

  test "allowed rich post bodies stay separate from escaped titles", %{conn: conn} do
    activity =
      post_with_data(%{
        "name" => "<b>literal title</b>",
        "content" => "<p>Allowed <strong>body</strong></p>"
      })

    html = conn |> get("/notice/#{activity.id}") |> html_response(200)
    nodes = Floki.parse_document!(html)
    assert Floki.text(Floki.find(nodes, ".activity-content .e-content strong")) == "body"
    assert Floki.find(nodes, ".activity-content summary.p-name b") == []
  end

  test "profile names retain trusted emoji rendering", %{conn: conn} do
    user =
      insert(:user,
        name: "Alice :scope:",
        emoji: %{"scope" => "https://cdn.example.test/scope.png"}
      )

    html = conn |> get("/users/#{user.nickname}") |> html_response(200)

    assert Floki.attribute(Floki.find(Floki.parse_document!(html), "header h3 img.emoji"), "alt") ==
             ["scope"]
  end

  test "missing title metadata retains ordinary body rendering", %{conn: conn} do
    activity = post_with_data(%{}, ["name", "summary"])
    html = conn |> get("/notice/#{activity.id}") |> html_response(200)
    nodes = Floki.parse_document!(html)
    assert Floki.find(nodes, ".activity-content summary.p-name") == []
    assert Floki.text(Floki.find(nodes, ".activity-content .e-content")) =~ "Owned fixture post"
  end

  defp post_with_data(changes, removed \\ []) do
    user = insert(:user)
    {:ok, activity} = CommonAPI.post(user, %{status: "Owned fixture post"})
    object = Object.normalize(activity, fetch: false)
    data = object.data |> Map.drop(removed) |> Map.merge(changes)
    Repo.update!(Object.change(object, %{data: data}))
    activity
  end
end

# end of plaintext_boundary_test.exs
