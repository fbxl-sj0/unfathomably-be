# Project: Unfathomably personal Worlds workspace
# File: world_workspace_value_contract_test.exs
# Purpose: Preserve explicit values and reject invalid partial updates atomically.
# Responsibilities: Omission, clears, cache merging, privacy and HTTP scope contracts.
# Excludes: Remote author edits and production activity publication.
defmodule Pleroma.WorldWorkspaceValueContractTest do
  use Pleroma.Web.ConnCase, async: false

  import Pleroma.Factory

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.WorldObjectState

  setup %{conn: conn} do
    user = insert(:user)
    token = insert(:oauth_token, user: user, scopes: ["write:statuses"])
    uri = "https://books.example/editions/" <> Ecto.UUID.generate()

    attrs = %{
      "object_uri" => uri,
      "family" => "books",
      "state" => "progress",
      "progress" => 20,
      "progress_total" => 100,
      "progress_unit" => "page",
      "rating" => 8,
      "note" => "Reader note",
      "public" => true,
      "presentation" => %{
        "title" => "Book",
        "author" => "Writer",
        "image" => "https://books.example/cover.png"
      }
    }

    {:ok, entry} = WorldObjectState.put(user, attrs)

    %{
      user: user,
      uri: uri,
      entry: entry,
      conn: conn |> assign(:user, user) |> assign(:token, token)
    }
  end

  defp patch_state(context, fields),
    do: WorldObjectState.put(context.user, Map.put(fields, "object_uri", context.uri))

  test "omitted values retain their stored values", context do
    assert {:ok, updated} = patch_state(context, %{"note" => "Changed note"})
    assert updated.family == "books"
    assert updated.state == "progress"
    assert updated.progress == 20.0
    assert updated.rating == 8
    assert updated.public
    assert updated.presentation == context.entry.presentation
  end

  test "explicit false and zero replace stored values", context do
    assert {:ok, updated} = patch_state(context, %{"public" => false, "progress" => 0})
    assert updated.progress == 0.0
    refute updated.public
    assert WorldObjectState.list_public(context.user) == []
    assert WorldObjectState.public_counts(context.user) == %{}
  end

  test "explicit null clears nullable fields without losing omitted values", context do
    fields = Map.new(~w[progress progress_total progress_unit rating note], &{&1, nil})
    assert {:ok, updated} = patch_state(context, fields)

    assert Enum.all?(
             ~w[progress progress_total progress_unit rating note]a,
             &is_nil(Map.fetch!(updated, &1))
           )

    assert updated.public
    assert updated.presentation == context.entry.presentation
  end

  test "empty and partial cache maps retain omitted display fields", context do
    assert {:ok, unchanged} = patch_state(context, %{"presentation" => %{}})
    assert unchanged.presentation == context.entry.presentation
    assert {:ok, updated} = patch_state(context, %{"presentation" => %{"title" => "Corrected"}})
    assert updated.presentation == Map.put(context.entry.presentation, "title", "Corrected")
  end

  test "null removes only the selected optional cached field", context do
    fields = %{"presentation" => %{"image" => nil, "unsupported" => nil}}
    assert {:ok, updated} = patch_state(context, fields)
    assert updated.presentation == Map.delete(context.entry.presentation, "image")
    assert fields == %{"presentation" => %{"image" => nil, "unsupported" => nil}}
  end

  for value <- [nil, [], "invalid", false, 42] do
    test "invalid cache container #{inspect(value)} is rejected without partial writes",
         context do
      assert {:error, changeset} =
               patch_state(context, %{
                 "presentation" => unquote(Macro.escape(value)),
                 "note" => "Must not persist"
               })

      assert Keyword.has_key?(changeset.errors, :presentation)
      assert Repo.reload!(context.entry) == context.entry
    end
  end

  for {field, values} <- [{"family", [nil, false]}, {"state", [nil, false]}, {"public", [nil]}],
      value <- values do
    test "explicit #{field} #{inspect(value)} is invalid rather than omitted", context do
      assert {:error, changeset} =
               patch_state(context, %{
                 unquote(field) => unquote(value),
                 "note" => "Must not persist"
               })

      assert Keyword.has_key?(changeset.errors, String.to_existing_atom(unquote(field)))
      assert Repo.reload!(context.entry) == context.entry
    end
  end

  test "null public cannot create a row with an invalid privacy value", context do
    uri = context.uri <> "-new"

    assert {:error, changeset} =
             WorldObjectState.put(context.user, %{
               "object_uri" => uri,
               "family" => "books",
               "state" => "wishlist",
               "public" => nil
             })

    assert Keyword.has_key?(changeset.errors, :public)
    assert WorldObjectState.get(context.user, uri) == nil
  end

  test "atom-key callers retain the same explicit-value semantics", context do
    assert {:ok, updated} =
             WorldObjectState.put(context.user, %{
               object_uri: context.uri,
               public: false,
               progress: 0,
               presentation: %{image: nil}
             })

    refute updated.public
    assert updated.progress == 0.0
    assert updated.presentation == Map.delete(context.entry.presentation, "image")
  end

  test "workspace changes do not create status objects or activities", context do
    activities = Repo.aggregate(Activity, :count, :id)
    objects = Repo.aggregate(Object, :count, :id)

    assert {:ok, _} =
             patch_state(context, %{
               "public" => false,
               "progress" => 0,
               "presentation" => %{"image" => nil}
             })

    assert Repo.aggregate(Activity, :count, :id) == activities
    assert Repo.aggregate(Object, :count, :id) == objects
  end

  test "stale partial updates cannot change privacy or cached fields", context do
    assert {:error, :stale_world_object_state} =
             patch_state(context, %{
               "expected_updated_at" => "2000-01-01T00:00:00",
               "public" => false,
               "presentation" => %{"image" => nil},
               "progress" => 0
             })

    assert Repo.reload!(context.entry) == context.entry
  end

  for fields <- [
        %{"public" => nil},
        %{"presentation" => nil},
        %{"family" => nil},
        %{"state" => nil}
      ] do
    test "HTTP invalid explicit values #{inspect(fields)} return 422", context do
      response =
        context.conn
        |> put_req_header("content-type", "application/json")
        |> put(
          "/api/v1/discovery/native-objects/state",
          Map.put(unquote(Macro.escape(fields)), "object_uri", context.uri)
        )

      assert %{"error" => _} = json_response(response, 422)
      assert Repo.reload!(context.entry) == context.entry
    end
  end

  test "HTTP preserves false and zero while clearing selected cached metadata", context do
    response =
      context.conn
      |> put_req_header("content-type", "application/json")
      |> put("/api/v1/discovery/native-objects/state", %{
        "object_uri" => context.uri,
        "public" => false,
        "progress" => 0,
        "presentation" => %{"image" => nil}
      })

    assert %{
             "state" => %{
               "public" => false,
               "progress" => progress,
               "presentation" => presentation
             }
           } = json_response(response, 200)

    assert progress == 0.0
    assert presentation == Map.delete(context.entry.presentation, "image")
  end

  test "partial update handling does not bypass write scope", context do
    token = insert(:oauth_token, user: context.user, scopes: ["read:statuses"])

    response =
      context.conn
      |> assign(:token, token)
      |> put_req_header("content-type", "application/json")
      |> put("/api/v1/discovery/native-objects/state", %{
        "object_uri" => context.uri,
        "public" => false
      })

    assert response.status == 403
    assert Repo.reload!(context.entry) == context.entry
  end

  test "new rows retain private and empty-cache defaults", context do
    assert {:ok, entry} =
             WorldObjectState.put(context.user, %{
               "object_uri" => context.uri <> "-defaults",
               "family" => "books",
               "state" => "wishlist"
             })

    refute entry.public
    assert entry.presentation == %{}
  end

  for invalid <- ["bad" <> <<0>>, <<255>>] do
    test "invalid URI text #{inspect(invalid)} never reaches a lookup", context do
      uri = context.uri <> unquote(invalid)
      assert {:error, changeset} = WorldObjectState.put(context.user, %{"object_uri" => uri})
      assert Keyword.has_key?(changeset.errors, :object_uri)
      assert WorldObjectState.get(context.user, uri) == nil
      assert WorldObjectState.remove(context.user, uri) == {:error, :invalid_object_uri}
      assert Repo.reload!(context.entry) == context.entry
    end

    test "invalid note text #{inspect(invalid)} is rejected before SQL", context do
      assert {:error, changeset} = patch_state(context, %{"note" => unquote(invalid)})
      assert Keyword.has_key?(changeset.errors, :note)
      assert Repo.reload!(context.entry) == context.entry
    end

    test "invalid cached text #{inspect(invalid)} is rejected before JSONB storage", context do
      assert {:error, changeset} =
               patch_state(context, %{"presentation" => %{"title" => unquote(invalid)}})

      assert Keyword.has_key?(changeset.errors, :presentation)
      assert Repo.reload!(context.entry) == context.entry
    end
  end

  for field <- ["object_uri", "note"] do
    test "HTTP rejects NUL text in #{field} without a database exception", context do
      attrs = %{"object_uri" => context.uri} |> Map.put(unquote(field), context.uri <> <<0>>)

      response =
        context.conn
        |> put_req_header("content-type", "application/json")
        |> put("/api/v1/discovery/native-objects/state", attrs)

      assert %{"error" => _} = json_response(response, 422)
      assert Repo.reload!(context.entry) == context.entry
    end
  end
end

# end of world_workspace_value_contract_test.exs
