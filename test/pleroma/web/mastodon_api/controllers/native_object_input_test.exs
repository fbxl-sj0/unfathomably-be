# Unfathomably BE
# File: native_object_input_test.exs
# Purpose: Cover local Worlds authoring input and storage boundaries.
# Responsibilities: Reject malformed shapes, preserve valid scalars and prove
# failed creates and edits do not commit content, jobs or notifications.
# Does not contact peers, rewrite incoming signatures or modify production data.

defmodule Pleroma.Web.MastodonAPI.NativeObjectInputTest do
  use Pleroma.Web.ConnCase

  alias Pleroma.Activity
  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.NativeObject

  @path "/api/v1/discovery/native-objects"

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], false)
    oauth_access(["write:statuses"])
  end

  test "rejects object enum values with a client error", %{conn: conn} do
    input = params("culture") |> Map.put("fields", %{"status" => %{"bad" => "shape"}})
    assert_rejected(conn, input, "Status is invalid")
  end

  test "rejects array enum values with a client error", %{conn: conn} do
    input = params("culture") |> Map.put("fields", %{"status" => ["complete"]})
    assert_rejected(conn, input, "Status is invalid")
  end

  test "rejects object integer values with a client error", %{conn: conn} do
    input = params("culture") |> Map.put("fields", %{"rating" => %{"bad" => "shape"}})
    assert_rejected(conn, input, "Rating is invalid")
  end

  test "rejects array integer values with a client error", %{conn: conn} do
    input = params("culture") |> Map.put("fields", %{"rating" => ["3"]})
    assert_rejected(conn, input, "Rating is invalid")
  end

  test "rejects object decimal values with a client error", %{conn: conn} do
    input = params("markets") |> Map.put("fields", %{"price" => %{"bad" => "shape"}})
    assert_rejected(conn, input, "Price is invalid")
  end

  test "rejects array decimal values with a client error", %{conn: conn} do
    input = params("markets") |> Map.put("fields", %{"price" => ["12.50"]})
    assert_rejected(conn, input, "Price is invalid")
  end

  test "rejects object half-star ratings with a client error", %{conn: conn} do
    input = params("books") |> Map.put("fields", %{"rating" => %{"bad" => "shape"}})
    assert_rejected(conn, input, "Rating is invalid")
  end

  test "rejects array half-star ratings with a client error", %{conn: conn} do
    input = params("books") |> Map.put("fields", %{"rating" => ["4.5"]})
    assert_rejected(conn, input, "Rating is invalid")
  end

  test "rejects object coordinates with a client error", %{conn: conn} do
    input = params("markets") |> Map.put("fields", %{"latitude" => %{"bad" => "shape"}})
    assert_rejected(conn, input, "Latitude is invalid")
  end

  test "rejects array coordinates with a client error", %{conn: conn} do
    input = params("markets") |> Map.put("fields", %{"latitude" => ["45.0"]})
    assert_rejected(conn, input, "Latitude is invalid")
  end

  test "rejects object content warnings", %{conn: conn} do
    input = params("longform") |> Map.put("spoiler_text", %{"bad" => "shape"})
    assert_rejected(conn, input, "Content warning is invalid")
  end

  test "rejects array content warnings", %{conn: conn} do
    input = params("longform") |> Map.put("spoiler_text", ["Careful"])
    assert_rejected(conn, input, "Content warning is invalid")
  end

  test "rejects numeric content warnings", %{conn: conn} do
    input = params("longform") |> Map.put("spoiler_text", 123)
    assert_rejected(conn, input, "Content warning is invalid")
  end

  test "rejects true boolean content warnings", %{conn: conn} do
    input = params("longform") |> Map.put("spoiler_text", true)
    assert_rejected(conn, input, "Content warning is invalid")
  end

  test "rejects false boolean content warnings", %{conn: conn} do
    input = params("longform") |> Map.put("spoiler_text", false)
    assert_rejected(conn, input, "Content warning is invalid")
  end

  test "rejects NUL in titles before publication", %{conn: conn} do
    input = params("longform") |> Map.put("title", "Bad" <> <<0>>)
    assert_rejected(conn, input, "Title is invalid")
  end

  test "rejects NUL in descriptions before publication", %{conn: conn} do
    input = params("longform") |> Map.put("content", "Bad" <> <<0>>)
    assert_rejected(conn, input, "Description is invalid")
  end

  test "rejects NUL in content warnings before publication", %{conn: conn} do
    input = params("longform") |> Map.put("spoiler_text", "Bad" <> <<0>>)
    assert_rejected(conn, input, "Content warning is invalid")
  end

  test "rejects NUL in workflow text before publication", %{conn: conn} do
    input = params("longform") |> Map.put("fields", %{"byline" => "Bad" <> <<0>>})
    assert_rejected(conn, input, "Byline is invalid")
  end

  test "rejects NUL in reference URLs before publication", %{conn: conn} do
    input = params("longform") |> Map.put("reference_url", "https://catalog.example/" <> <<0>>)
    assert_rejected(conn, input, "Reference URL must be an absolute HTTP or HTTPS URL")
  end

  test "rejects NUL in workflow field names before publication", %{conn: conn} do
    input = params("longform") |> Map.put("fields", %{("byline" <> <<0>>) => "An author"})
    assert_rejected(conn, input, "Workflow field names are invalid")
  end

  test "rejects invalid titles in direct callers", %{user: user} do
    input = params("longform") |> Map.put("title", <<255>>)
    before = publication_counts()
    assert NativeObject.create(user, input) == {:error, "Title is invalid"}
    assert publication_counts() == before
  end

  test "rejects invalid descriptions in direct callers", %{user: user} do
    input = params("longform") |> Map.put("content", <<255>>)
    before = publication_counts()
    assert NativeObject.create(user, input) == {:error, "Description is invalid"}
    assert publication_counts() == before
  end

  test "rejects invalid content warnings in direct callers", %{user: user} do
    input = params("longform") |> Map.put("spoiler_text", <<255>>)
    before = publication_counts()
    assert NativeObject.create(user, input) == {:error, "Content warning is invalid"}
    assert publication_counts() == before
  end

  test "rejects invalid workflow text in direct callers", %{user: user} do
    input = params("longform") |> Map.put("fields", %{"byline" => <<255>>})
    before = publication_counts()
    assert NativeObject.create(user, input) == {:error, "Byline is invalid"}
    assert publication_counts() == before
  end

  test "rejects invalid reference URLs in direct callers", %{user: user} do
    input = params("longform") |> Map.put("reference_url", <<"https://catalog.example/", 255>>)
    before = publication_counts()

    assert NativeObject.create(user, input) ==
             {:error, "Reference URL must be an absolute HTTP or HTTPS URL"}

    assert publication_counts() == before
  end

  test "rejects invalid workflow field names in direct callers", %{user: user} do
    input = params("longform") |> Map.put("fields", %{<<255>> => "An author"})
    before = publication_counts()
    assert NativeObject.create(user, input) == {:error, "Workflow field names are invalid"}
    assert publication_counts() == before
  end

  test "rejects invalid numeric workflow field names in direct callers", %{user: user} do
    input = params("longform") |> Map.put("fields", %{123 => "An author"})
    before = publication_counts()
    assert NativeObject.create(user, input) == {:error, "Workflow field names are invalid"}
    assert publication_counts() == before
  end

  test "rejects invalid object workflow field names in direct callers", %{user: user} do
    input = params("longform") |> Map.put("fields", %{%{} => "An author"})
    before = publication_counts()
    assert NativeObject.create(user, input) == {:error, "Workflow field names are invalid"}
    assert publication_counts() == before
  end

  test "rejects unbounded numeric text before parsing", %{conn: conn} do
    input = params("culture") |> Map.put("fields", %{"rating" => String.duplicate("9", 65)})
    assert_rejected(conn, input, "Rating is invalid")
  end

  test "preserves international text and empty optional fields", %{user: user} do
    input =
      params("longform")
      |> Map.put("title", "Caf\u00e9 & \u65e5\u672c\u8a9e")
      |> Map.put("content", "A description by Zo\u00eb.")
      |> Map.put("spoiler_text", nil)
      |> Map.put("fields", %{"byline" => "Zo\u00eb", "subtitle" => ""})

    assert {:ok, activity} = NativeObject.create(user, input)
    object = Object.normalize(activity, fetch: false)
    assert object.data["name"] == input["title"]
    assert object.data["source"]["content"] == input["content"]
  end

  test "preserves integer forms and the required-reference workflow", %{user: user} do
    base = params("culture") |> Map.put("reference_url", nil)
    assert {:error, reason} = expected = NativeObject.create(user, base)
    refute reason =~ "rating"

    for value <- [1, 7, 10, "1", "7", "10"] do
      input = Map.put(base, "fields", %{"rating" => value})
      assert NativeObject.create(user, input) == expected
    end
  end

  test "preserves decimal forms and the required-reference workflow", %{user: user} do
    base = params("routes") |> Map.put("reference_url", nil)
    assert {:error, reason} = expected = NativeObject.create(user, base)
    refute reason =~ "distance"

    for value <- [12, 12.5, "12", "12.50"] do
      input = Map.put(base, "fields", %{"distance" => value})
      assert NativeObject.create(user, input) == expected
    end
  end

  test "preserves coordinate forms and the required-reference workflow", %{user: user} do
    base = params("routes") |> Map.put("reference_url", nil)
    assert {:error, reason} = expected = NativeObject.create(user, base)
    refute reason =~ "latitude"

    for value <- [0, -12.5, "0", "-12.50"] do
      input = Map.put(base, "fields", %{"latitude" => value})
      assert NativeObject.create(user, input) == expected
    end
  end

  test "preserves half-star rating forms and the required-reference workflow", %{user: user} do
    base = params("books") |> Map.put("reference_url", nil)
    assert {:error, reason} = expected = NativeObject.create(user, base)
    refute reason =~ "rating"

    for value <- [1, 4.5, "1", "4.5", "5"] do
      input = Map.put(base, "fields", %{"rating" => value})
      assert NativeObject.create(user, input) == expected
    end
  end

  test "preserves normalized enum forms and the required-reference workflow", %{user: user} do
    base = params("culture") |> Map.put("reference_url", nil)
    assert {:error, reason} = expected = NativeObject.create(user, base)
    refute reason =~ "status"

    for value <- ["complete", "  COMPLETE  "] do
      input = Map.put(base, "fields", %{"status" => value})
      assert NativeObject.create(user, input) == expected
    end
  end

  test "rejects an edit with NUL title without changing stored content", %{conn: conn, user: user} do
    original = params("longform")
    assert {:ok, activity} = NativeObject.create(user, original)
    object = Object.normalize(activity, fetch: false)
    before = publication_counts()
    input = Map.put(original, "title", "Bad" <> <<0>>)

    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> put(@path <> "/" <> activity.id, Jason.encode!(input))
      |> json_response(422)

    assert response["error"] == "Title is invalid"
    assert Repo.get!(Object, object.id).data == object.data
    assert publication_counts() == before
  end

  test "rejects an edit with NUL description without changing stored content", %{
    conn: conn,
    user: user
  } do
    original = params("longform")
    assert {:ok, activity} = NativeObject.create(user, original)
    object = Object.normalize(activity, fetch: false)
    before = publication_counts()
    input = Map.put(original, "content", "Bad" <> <<0>>)

    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> put(@path <> "/" <> activity.id, Jason.encode!(input))
      |> json_response(422)

    assert response["error"] == "Description is invalid"
    assert Repo.get!(Object, object.id).data == object.data
    assert publication_counts() == before
  end

  test "rejects an edit with object content warning without changing stored content", %{
    conn: conn,
    user: user
  } do
    original = params("longform")
    assert {:ok, activity} = NativeObject.create(user, original)
    object = Object.normalize(activity, fetch: false)
    before = publication_counts()
    input = Map.put(original, "spoiler_text", %{"bad" => "shape"})

    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> put(@path <> "/" <> activity.id, Jason.encode!(input))
      |> json_response(422)

    assert response["error"] == "Content warning is invalid"
    assert Repo.get!(Object, object.id).data == object.data
    assert publication_counts() == before
  end

  test "rejects an edit with NUL workflow text without changing stored content", %{
    conn: conn,
    user: user
  } do
    original = params("longform")
    assert {:ok, activity} = NativeObject.create(user, original)
    object = Object.normalize(activity, fetch: false)
    before = publication_counts()
    input = Map.put(original, "fields", %{"byline" => "Bad" <> <<0>>})

    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> put(@path <> "/" <> activity.id, Jason.encode!(input))
      |> json_response(422)

    assert response["error"] == "Byline is invalid"
    assert Repo.get!(Object, object.id).data == object.data
    assert publication_counts() == before
  end

  test "rejects an edit with NUL reference URL without changing stored content", %{
    conn: conn,
    user: user
  } do
    original = params("longform")
    assert {:ok, activity} = NativeObject.create(user, original)
    object = Object.normalize(activity, fetch: false)
    before = publication_counts()
    input = Map.put(original, "reference_url", "https://catalog.example/" <> <<0>>)

    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> put(@path <> "/" <> activity.id, Jason.encode!(input))
      |> json_response(422)

    assert response["error"] == "Reference URL must be an absolute HTTP or HTTPS URL"
    assert Repo.get!(Object, object.id).data == object.data
    assert publication_counts() == before
  end

  defp assert_rejected(conn, input, error) do
    before = publication_counts()

    response =
      conn
      |> put_req_header("content-type", "application/json")
      |> post(@path, Jason.encode!(input))
      |> json_response(422)

    assert response["error"] == error
    assert publication_counts() == before
  end

  defp params(template) do
    %{
      "template" => template,
      "title" => "Input boundary",
      "content" => "A description",
      "reference_url" => "https://catalog.example/item"
    }
  end

  defp publication_counts do
    %{
      activities: Repo.aggregate(Activity, :count, :id),
      objects: Repo.aggregate(Object, :count, :id),
      jobs: Repo.aggregate(Oban.Job, :count, :id),
      notifications: Repo.aggregate(Notification, :count, :id)
    }
  end
end

# end of native_object_input_test.exs
