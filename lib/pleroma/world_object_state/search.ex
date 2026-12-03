# Project: Unfathomably BE
# File: search.ex
# Purpose: Apply bounded text search to saved native-object state queries.
# Responsibilities: Match every search term against presentation metadata and
#   the canonical object URI before the caller applies its response limit.
# Does not paginate, change saved state, or expose private notes.

defmodule Pleroma.WorldObjectState.Search do
  import Ecto.Query

  @max_query_chars 160
  @max_terms 8

  def filter(query, search) when is_binary(search) do
    if String.valid?(search) do
      terms =
        search
        |> String.replace(<<0>>, "")
        |> String.trim()
        |> String.slice(0, @max_query_chars)
        |> String.split(~r/\s+/u, trim: true)
        |> Enum.take(@max_terms)

      Enum.reduce(terms, query, fn term, query ->
        where(
          query,
          [state],
          fragment(
            "strpos(lower(CAST(? AS TEXT)), lower(?)) > 0 OR strpos(lower(?), lower(?)) > 0",
            state.presentation,
            ^term,
            state.object_uri,
            ^term
          )
        )
      end)
    else
      query
    end
  end

  def filter(query, _search), do: query
end

# end of search.ex
