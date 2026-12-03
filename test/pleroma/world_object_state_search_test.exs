# Project: Unfathomably BE
# File: world_object_state_search_test.exs
# Purpose: Verify saved-world search reaches metadata and later result pages.
# Responsibilities: Exercise query-term matching in catalog identifiers,
#   keyset pagination, and the public workspace boundary.
# Does not test frontend rendering or change saved workflow state.

defmodule Pleroma.WorldObjectStateSearchTest do
  use Pleroma.DataCase, async: true

  import Pleroma.Factory

  alias Pleroma.WorldObjectState

  test "searches every term in saved presentation metadata before limiting results" do
    user = insert(:user)

    {:ok, expected} =
      WorldObjectState.put(user, %{
        "object_uri" => "https://books.example/works/blade-of-the-betrayer",
        "family" => "longform",
        "state" => "reading",
        "public" => true,
        "presentation" => %{
          "title" => "Blade of the Betrayer",
          "author" => "S. J. Firth",
          "subtitle" => "A Blade saga"
        }
      })

    {:ok, _other} =
      WorldObjectState.put(user, %{
        "object_uri" => "https://books.example/works/the-long-earth",
        "family" => "longform",
        "state" => "finished",
        "public" => true,
        "presentation" => %{
          "title" => "The Long Earth",
          "author" => "Terry Pratchett"
        }
      })

    params = %{"family" => "longform", "q" => "Blade Firth"}

    assert [%WorldObjectState{id: id}] = WorldObjectState.list(user, params)
    assert id == expected.id

    assert [%WorldObjectState{id: public_id}] = WorldObjectState.list_public(user, params)
    assert public_id == expected.id
  end

  test "ignores non-text search values" do
    user = insert(:user)

    assert WorldObjectState.list(user, %{"q" => ["invalid", "shape"]}) == []
  end

  test "paginates matching private and public entries without exposing private rows" do
    user = insert(:user)

    entries =
      for index <- 1..3 do
        {:ok, entry} =
          WorldObjectState.put(user, %{
            "object_uri" => "https://books.example/works/saved-#{index}",
            "family" => "longform",
            "state" => "reading",
            "public" => index != 2,
            "presentation" => %{
              "title" => "Saved book #{index}",
              "author" => "Shared Catalog Author"
            }
          })

        entry
      end

    params = %{"family" => "longform", "q" => "Catalog Author", "limit" => "2"}

    assert {:ok, %{states: first_page, has_more: true, next_cursor: cursor}} =
             WorldObjectState.list_page(user, params)

    assert is_binary(cursor)
    assert length(first_page) == 2

    assert {:ok, %{states: second_page, has_more: false, next_cursor: nil}} =
             WorldObjectState.list_page(user, Map.put(params, "cursor", cursor))

    assert MapSet.new(Enum.map(first_page ++ second_page, & &1.id)) ==
             MapSet.new(Enum.map(entries, & &1.id))

    public_params = Map.put(params, "limit", "1")

    assert {:ok, %{states: first_public_page, has_more: true, next_cursor: public_cursor}} =
             WorldObjectState.list_public_page(user, public_params)

    assert {:ok, %{states: second_public_page, has_more: false}} =
             WorldObjectState.list_public_page(
               user,
               Map.put(public_params, "cursor", public_cursor)
             )

    public_ids = MapSet.new(Enum.map(first_public_page ++ second_public_page, & &1.id))
    private_id = Enum.at(entries, 1).id

    assert public_ids ==
             MapSet.new(entries |> Enum.reject(&(&1.id == private_id)) |> Enum.map(& &1.id))
  end

  test "rejects malformed and oversized workspace cursors" do
    user = insert(:user)

    assert {:error, :invalid_cursor} = WorldObjectState.list_page(user, %{"cursor" => "bad"})

    assert {:error, :invalid_cursor} =
             WorldObjectState.list_page(user, %{"cursor" => String.duplicate("a", 129)})
  end
end

# end of world_object_state_search_test.exs
