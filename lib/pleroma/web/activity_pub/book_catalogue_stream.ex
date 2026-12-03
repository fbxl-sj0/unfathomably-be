# Project: Unfathomably catalogue streaming
# File: book_catalogue_stream.ex
# Purpose: Queue quiet catalogue invalidation after a successful transaction.
# Responsibilities: Public catalogue eligibility and coalesced post-commit metadata.
# This module does not stream statuses, notifications, identities or private books.

defmodule Pleroma.Web.ActivityPub.BookCatalogueStream do
  @moduledoc """
  Catalogue records are resources rather than timeline posts. Queue a minimal
  invalidation through SideEffects' existing post-commit streamables so readers
  never refresh against an uncommitted or rolled-back catalogue mutation.
  """

  alias Pleroma.Object
  alias Pleroma.Web.ActivityPub.Visibility

  @streamable {["books:catalogue"], :book_catalogue_changed}
  @types ["Author", "Book", "Edition", "Series", "Work"]

  def queue(meta, %Object{data: data}), do: queue(meta, data)

  def queue(meta, %{"type" => type} = data) when type in @types do
    if Visibility.is_public?(data) do
      Keyword.update(meta, :streamables, [@streamable], fn existing ->
        if @streamable in existing, do: existing, else: [@streamable | existing]
      end)
    else
      meta
    end
  end

  def queue(meta, _data), do: meta
end

# end of book_catalogue_stream.ex
