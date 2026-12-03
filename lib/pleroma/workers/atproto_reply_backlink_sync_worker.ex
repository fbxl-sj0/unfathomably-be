# Unfathomably BE
# ----------------
#
# File: workers/atproto_reply_backlink_sync_worker.ex
#
# Purpose:
#   Discover and hydrate a small number of replies to public local ATProto posts.
#
# Responsibilities:
#   - query the configured public backlink index at most once per post per six hours
#   - limit discovery to exported, public posts owned by locally linked accounts
#   - re-fetch every candidate through the ATProto bridge and verify its parent
#
# This file intentionally does NOT subscribe to the firehose, import arbitrary
# backlinks, or treat a partial index page as evidence that content was deleted.

defmodule Pleroma.Workers.ATProtoReplyBacklinkSyncWorker do
  require Logger

  use Pleroma.Workers.WorkerHelper,
    queue: "atproto",
    max_attempts: 1,
    unique: [
      period: 21_600,
      states: [
        :available,
        :scheduled,
        :executing,
        :retryable,
        :suspended,
        :completed,
        :cancelled,
        :discarded
      ],
      keys: [:uri]
    ]

  alias Pleroma.Activity
  alias Pleroma.ATProto
  alias Pleroma.ATProto.Backlinks
  alias Pleroma.ATProto.Bridge
  alias Pleroma.ATProto.Client
  alias Pleroma.ATProto.Link
  alias Pleroma.ATProto.Record
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Visibility

  @post_collection "app.bsky.feed.post"
  @reply_source "app.bsky.feed.post:reply.parent.uri"
  @page_size 100

  @impl Oban.Worker
  def perform(%Job{args: %{"uri" => uri}}) when is_binary(uri) do
    cond do
      not ATProto.enabled?() -> {:cancel, :atproto_disabled}
      not Pleroma.Federation.enabled?() -> {:cancel, :federation_disabled}
      true -> sync_post(uri)
    end
  end

  def perform(%Job{}), do: {:cancel, :bad_request}

  defp sync_post(uri) do
    case Repo.get(Record, uri) do
      %Record{
        local: true,
        collection: @post_collection,
        author_did: did,
        ap_activity_id: activity_id,
        ap_object_id: object_id
      }
      when is_binary(did) and is_binary(object_id) ->
        with %User{local: true} = author <- linked_author(did),
             %Activity{local: true, data: %{"type" => "Create", "actor" => actor_id}} <-
               Activity.get_by_id(activity_id),
             true <- actor_id == author.ap_id,
             %Object{} = object <- Object.get_by_ap_id(object_id),
             true <- Visibility.is_public?(object),
             {:ok, response} <- Client.get_backlinks(uri, @reply_source, nil, @page_size, true),
             {:ok, reply_uris} <- Backlinks.reply_uris(uri, response) do
          import_replies(uri, reply_uris)
        else
          nil ->
            {:cancel, :local_post_mapping_missing}

          false ->
            {:cancel, :post_not_public_or_mapping_changed}

          {:error, :backlink_service_disabled} ->
            {:cancel, :backlink_service_disabled}

          {:error, reason} ->
            Logger.warning("ATProto reply backlink lookup failed for #{uri}: #{inspect(reason)}")
            {:cancel, :backlink_lookup_failed}

          _ ->
            {:cancel, :not_exported_public_post}
        end

      _ ->
        {:cancel, :not_exported_public_post}
    end
  end

  defp linked_author(did) do
    case Repo.get_by(Link, did: did) do
      %Link{} = link -> link |> Repo.preload(:user) |> Map.get(:user)
      nil -> nil
    end
  end

  defp import_replies(parent_uri, reply_uris) do
    {imported, failed} =
      Enum.reduce(reply_uris, {0, 0}, fn reply_uri, {imported, failed} ->
        case Bridge.resolve_reply_uri(reply_uri, parent_uri) do
          {:ok, _activity} ->
            {imported + 1, failed}

          {:error, reason} when reason in [:not_found, :reply_parent_mismatch] ->
            {imported, failed}

          {:error, _reason} ->
            {imported, failed + 1}
        end
      end)

    if failed > 0 do
      Logger.warning(
        "ATProto reply backlink hydration was incomplete for #{parent_uri}: " <>
          "#{imported} imported, #{failed} failed"
      )
    end

    :ok
  end
end

# end of workers/atproto_reply_backlink_sync_worker.ex
