# Unfathomably BE
# ----------------
#
# File: test/pleroma/workers/atproto_reply_backlink_sync_worker_test.exs
#
# Purpose:
#   Verify that targeted ATProto reply discovery stays within its local-post
#   and visibility boundary.
#
# Responsibilities:
#   - reject followers-only posts before contacting the backlink index
#   - reject local records whose author is no longer linked
#
# This file intentionally does NOT contact external services or import replies.

defmodule Pleroma.Workers.ATProtoReplyBacklinkSyncWorkerTest do
  use Pleroma.DataCase

  import Pleroma.Factory
  import Tesla.Mock

  alias Pleroma.ATProto.Link
  alias Pleroma.ATProto.Record
  alias Pleroma.Repo
  alias Pleroma.Workers.ATProtoReplyBacklinkSyncWorker

  @author_did "did:plc:57vlzz2egy6eqr4nksacmbht"
  @author_handle "reply-author.social.fbxl.net"
  @record_uri "at://did:plc:57vlzz2egy6eqr4nksacmbht/app.bsky.feed.post/replyguard"

  setup do
    clear_config([Pleroma.ATProto, :enabled], true)
    clear_config([:instance, :federating], true)

    %{author: insert(:user, nickname: "reply-author")}
  end

  test "does not query backlinks for a followers-only post", %{author: author} do
    activity = insert(:followers_only_note_activity, user: author)
    uri = insert_local_record(author, activity)

    mock(fn _env -> flunk("followers-only posts must not query the backlink index") end)

    assert {:cancel, :post_not_public_or_mapping_changed} =
             ATProtoReplyBacklinkSyncWorker.perform(%Oban.Job{args: %{"uri" => uri}})
  end

  test "does not query backlinks after the local author's ATProto link is removed", %{
    author: author
  } do
    activity = insert(:note_activity, user: author)
    uri = insert_local_record(author, activity, link_author: false)

    mock(fn _env -> flunk("unlinked local records must not query the backlink index") end)

    assert {:cancel, :local_post_mapping_missing} =
             ATProtoReplyBacklinkSyncWorker.perform(%Oban.Job{args: %{"uri" => uri}})
  end

  defp insert_local_record(author, activity, opts \\ []) do
    # Activity factories use either an embedded AP object or its URI string.
    ap_object_id =
      case activity.data["object"] do
        %{"id" => uri} when is_binary(uri) -> uri
        uri when is_binary(uri) -> uri
        other -> raise ArgumentError, "unexpected AP object fixture shape: #{inspect(other)}"
      end

    if Keyword.get(opts, :link_author, true) do
      %Link{}
      |> Link.changeset(%{
        user_id: author.id,
        did: @author_did,
        handle: @author_handle,
        pds_url: "https://pds.social.fbxl.net",
        access_token_ciphertext: "encrypted-access",
        refresh_token_ciphertext: "encrypted-refresh",
        session_updated_at: DateTime.utc_now(),
        managed: true,
        auth_method: "password"
      })
      |> Repo.insert!()
    end

    %Record{}
    |> Record.changeset(%{
      uri: @record_uri,
      cid: "bafyreitestreplyguard",
      author_did: @author_did,
      collection: "app.bsky.feed.post",
      rkey: "replyguard",
      data: %{"record" => %{"text" => "local post"}},
      source: "local",
      local: true,
      ap_activity_id: activity.id,
      ap_activity_uri: activity.data["id"],
      ap_object_id: ap_object_id,
      indexed_at: DateTime.utc_now()
    })
    |> Repo.insert!()
    |> Map.fetch!(:uri)
  end
end

# end of test/pleroma/workers/atproto_reply_backlink_sync_worker_test.exs
