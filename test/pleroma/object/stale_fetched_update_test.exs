# Project: Unfathomably ActivityPub
# File: stale_fetched_update_test.exs
# Purpose: Recover stale public Update references through canonical posts.
# The fixture uses generated documents in an isolated application.

defmodule Pleroma.Object.StaleFetchedUpdateTest do
  use Pleroma.DataCase

  import ExUnit.CaptureLog
  import Pleroma.Factory
  import Tesla.Mock

  alias Pleroma.Activity
  alias Pleroma.Constants
  alias Pleroma.Object
  alias Pleroma.Workers.RemoteFetcherWorker

  require Pleroma.Constants

  setup do
    clear_config([:instance, :federating], true)
    host = "https://mastodon.example.org"
    actor = insert(:user, local: false, ap_id: host <> "/users/writer")
    target = host <> "/objects/canonical-article"
    reference = host <> "/objects/stale-update"
    public = Constants.as_public()

    article = %{
      "id" => target,
      "type" => "Article",
      "actor" => actor.ap_id,
      "attributedTo" => actor.ap_id,
      "content" => "Canonical article",
      "published" => "2022-12-05T17:57:57Z",
      "updated" => "2023-02-16T01:36:05Z",
      "to" => [public],
      "cc" => []
    }

    update = %{
      "id" => reference,
      "type" => "Update",
      "actor" => actor.ap_id,
      "object" => Map.put(article, "content", "Stale embedded copy"),
      "to" => [public],
      "cc" => []
    }

    %{reference: reference, target: target, update: update, article: article}
  end

  test "hydrates the independently fetched public Article from a stale Update reference",
       fixture do
    %{reference: reference, target: target} = fixture
    mock_documents(fixture)

    output = capture_log(fn -> assert :ok = fetch_reference(reference) end)
    refute output =~ "Unknown or stale object can't be updated"
    assert_received :update_read
    assert_received :canonical_read
    refute_received :canonical_read
    refute Object.get_by_ap_id(reference)
    refute Activity.get_by_ap_id(reference)

    assert %Object{data: %{"id" => ^target, "content" => "Canonical article"}} =
             Object.get_by_ap_id(target)
  end

  test "hydrates the independently fetched public Note from a stale Update reference", fixture do
    %{reference: reference, target: target, article: article, update: update} = fixture
    note = Map.merge(article, %{"type" => "Note", "content" => "Canonical note"})
    update = Map.put(update, "object", Map.put(note, "content", "Stale embedded copy"))
    mock_documents(%{fixture | update: update, article: note})

    output = capture_log(fn -> assert :ok = fetch_reference(reference) end)
    refute output =~ "Unknown or stale object can't be updated"
    assert_received :update_read
    assert_received :canonical_read
    refute_received :canonical_read
    refute Object.get_by_ap_id(reference)
    refute Activity.get_by_ap_id(reference)

    assert %Object{data: %{"id" => ^target, "type" => "Note", "content" => "Canonical note"}} =
             Object.get_by_ap_id(target)
  end

  test "rejects an embedded Note whose canonical resource is a different object type", fixture do
    %{reference: reference, target: target, update: update} = fixture
    update = put_in(update, ["object", "type"], "Note")
    mock_documents(%{fixture | update: update})

    assert capture_log(fn ->
             assert {:cancel, :remote_object_validation_failed} = fetch_reference(reference)
           end) =~ "Unknown or stale object can't be updated"

    assert_received :canonical_read
    refute Object.get_by_ap_id(target)
  end

  test "keeps rejecting the stale Update when the canonical author differs", fixture do
    %{reference: reference, target: target, article: article} = fixture
    actor = "https://mastodon.example.org/users/another-writer"
    article = Map.merge(article, %{"actor" => actor, "attributedTo" => actor})
    mock_documents(%{fixture | article: article})

    assert capture_log(fn ->
             assert {:cancel, :remote_object_validation_failed} = fetch_reference(reference)
           end) =~ "Unknown or stale object can't be updated"

    assert_received :canonical_read
    refute Object.get_by_ap_id(target)
  end

  test "does not follow a nonpublic stale Update reference", fixture do
    %{reference: reference, target: target, update: update} = fixture
    mock_documents(%{fixture | update: Map.put(update, "to", [update["actor"] <> "/followers"])})

    assert capture_log(fn ->
             assert {:cancel, :remote_object_validation_failed} = fetch_reference(reference)
           end) =~ "Unknown or stale object can't be updated"

    refute_received :canonical_read
    refute Object.get_by_ap_id(target)
  end

  test "does not follow an Article reference on another origin", fixture do
    %{reference: reference, update: update} = fixture
    foreign_id = "https://other.example.org/objects/article"
    update = put_in(update, ["object", "id"], foreign_id)
    mock_documents(%{fixture | update: update, target: foreign_id})

    assert capture_log(fn ->
             assert {:cancel, :remote_object_validation_failed} = fetch_reference(reference)
           end) =~ "hosts of [:id, :actor] aren't matching"

    refute_received :canonical_read
    refute Object.get_by_ap_id(foreign_id)
  end

  test "does not recover an Update for a stored Tombstone", fixture do
    %{reference: reference, target: target} = fixture
    assert {:ok, %Object{}} = Object.create(%{"id" => target, "type" => "Tombstone"})
    mock_documents(fixture)

    assert capture_log(fn ->
             assert {:cancel, :remote_object_validation_failed} = fetch_reference(reference)
           end) =~ "Deleted object can't be updated"

    refute_received :canonical_read
    assert %Object{data: %{"type" => "Tombstone"}} = Object.get_by_ap_id(target)
  end

  defp mock_documents(%{reference: reference, target: target, update: update, article: article}) do
    owner = self()

    mock(fn
      %{method: :get, url: ^reference} ->
        send(owner, :update_read)
        response(update)

      %{method: :get, url: ^target} ->
        send(owner, :canonical_read)
        response(article)

      env ->
        HttpRequestMock.request(env)
    end)
  end

  defp fetch_reference(reference) do
    RemoteFetcherWorker.perform(%Oban.Job{args: %{"op" => "fetch_remote", "id" => reference}})
  end

  defp response(data) do
    %Tesla.Env{
      status: 200,
      headers: HttpRequestMock.activitypub_object_headers(),
      body: Jason.encode!(data)
    }
  end
end

# end of stale_fetched_update_test.exs
