# Project: Unfathomably catalogue streaming
# File: book_catalogue_stream_test.exs
# Purpose: Exercise quiet metadata, topic access and actual socket messages.
# This suite does not prove production or cross-node wire delivery.

defmodule Pleroma.Web.BookCatalogueStreamTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.BookCatalogueStream
  alias Pleroma.Web.Streamer

  @moduletag needs_streamer: true
  @public "https://www.w3.org/ns/activitystreams#Public"

  test "public catalogue changes queue exactly one post-commit invalidation" do
    for type <- ["Author", "Book", "Edition", "Series", "Work"] do
      data = %{"type" => type, "to" => [@public]}
      meta = BookCatalogueStream.queue([], data)
      assert meta == [streamables: [{["books:catalogue"], :book_catalogue_changed}]]
      assert BookCatalogueStream.queue(meta, data) == meta
    end
  end

  test "private resources, reviews and tombstones do not invalidate the public catalogue" do
    for data <- [
          nil,
          %{"type" => "Edition"},
          %{"type" => "Review", "to" => [@public]},
          %{"type" => "Tombstone", "to" => [@public]}
        ] do
      assert BookCatalogueStream.queue([], data) == []
    end
  end

  test "catalogue subscriptions require the matching account and read scope" do
    user = insert(:user)
    %{token: token} = oauth_access(["read:statuses"], user: user)
    %{token: notifications} = oauth_access(["read:notifications"], user: user)
    other = insert(:user)
    assert {:ok, "books:catalogue"} = Streamer.get_topic("books:catalogue", user, token)
    assert {:error, :unauthorized} = Streamer.get_topic("books:catalogue", nil, nil)
    assert {:error, :unauthorized} = Streamer.get_topic("books:catalogue", user, notifications)
    assert {:error, :unauthorized} = Streamer.get_topic("books:catalogue", other, token)
    Streamer.add_socket("books:catalogue", token)
    Streamer.stream("books:catalogue", :book_catalogue_changed)
    assert_receive {:text, text}
    assert Jason.decode!(text) == %{"event" => "book_catalogue.changed", "payload" => "{}"}
    Streamer.remove_socket("books:catalogue")
  end

  test "rollback discards the queued catalogue signal" do
    %{token: token} = oauth_access(["read:statuses"])
    Streamer.add_socket("books:catalogue", token)
    meta = BookCatalogueStream.queue([], %{"type" => "Edition", "to" => [@public]})

    assert {:error, :catalogue_abort} =
             Pleroma.Repo.transaction(fn ->
               Pleroma.Repo.after_commit_stream(:catalogue_rollback_check, fn ->
                 Pleroma.Web.ActivityPub.SideEffects.handle_after_transaction(meta)
               end)

               Pleroma.Repo.rollback(:catalogue_abort)
             end)

    refute_receive {:text, _}, 100
    Streamer.remove_socket("books:catalogue")
  end

  test "an owning commit dispatches the catalogue signal" do
    %{token: token} = oauth_access(["read:statuses"])
    Streamer.add_socket("books:catalogue", token)
    meta = BookCatalogueStream.queue([], %{"type" => "Edition", "to" => [@public]})

    assert {:ok, :queued} =
             Pleroma.Repo.transaction(fn ->
               Pleroma.Repo.after_commit_stream(:catalogue_commit_check, fn ->
                 Pleroma.Web.ActivityPub.SideEffects.handle_after_transaction(meta)
               end)

               refute_receive {:text, _}, 25
               :queued
             end)

    assert_receive {:text, text}
    assert Jason.decode!(text) == %{"event" => "book_catalogue.changed", "payload" => "{}"}
    Streamer.remove_socket("books:catalogue")
  end
end

# end of book_catalogue_stream_test.exs
