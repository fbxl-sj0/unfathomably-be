# Unfathomably BE
# ----------------
#
# File: workers/atproto_engagement_sync_worker.ex
#
# Purpose:
#   Reconcile Bluesky likes on posts exported by local linked accounts.
#
# Responsibilities:
#   - scan recent posts and rotate fairly through older exported posts
#   - read bounded, complete AppView like collections without a firehose
#   - project likes and unlikes through the normal status and notification path
#   - keep every projected activity local to this instance and idempotent
#
# This file intentionally does NOT crawl unrelated posts, publish ActivityPub
# reactions, or treat a partial AppView collection as proof of an unlike.

defmodule Pleroma.Workers.ATProtoEngagementSyncWorker do
  require Logger

  use Pleroma.Workers.WorkerHelper,
    queue: "atproto",
    max_attempts: 4,
    unique: [period: :infinity, states: :incomplete]

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Activity.Queries
  alias Pleroma.ATProto
  alias Pleroma.ATProto.Client
  alias Pleroma.ATProto.Identities
  alias Pleroma.ATProto.Link
  alias Pleroma.ATProto.Record
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.Endpoint
  alias Pleroma.Workers.ATProtoReplyBacklinkSyncWorker

  @post_collection "app.bsky.feed.post"
  @recent_limit 20
  @sweep_limit 20
  @page_size 100
  @max_pages 10

  @impl Oban.Worker
  def perform(%Job{args: %{"uri" => uri}}) when is_binary(uri) do
    if ATProto.enabled?() do
      case sync_uri(uri) do
        :ok -> enqueue_reply_backlinks(uri)
        result -> result
      end
    else
      {:cancel, :atproto_disabled}
    end
  end

  def perform(%Job{args: args}) when args == %{} do
    if ATProto.enabled?(), do: enqueue_posts(), else: :ok
  end

  def perform(%Job{}), do: {:cancel, :bad_request}

  defp local_posts do
    Record
    |> where(
      [record],
      record.local == true and record.collection == ^@post_collection and
        not is_nil(record.ap_object_id)
    )
  end

  defp enqueue_posts do
    recent =
      local_posts()
      |> order_by([record], desc: record.indexed_at)
      |> limit(^@recent_limit)
      |> select([record], record.uri)
      |> Repo.all()

    sweep =
      local_posts()
      |> order_by(
        [record],
        asc_nulls_first: record.last_engagement_checked_at,
        asc: record.indexed_at
      )
      |> limit(^@sweep_limit)
      |> select([record], record.uri)
      |> Repo.all()

    (recent ++ sweep)
    |> Enum.uniq()
    |> Enum.reduce_while(:ok, fn uri, :ok ->
      case __MODULE__.new(%{"uri" => uri}) |> Oban.insert() do
        {:ok, _job} -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp sync_uri(uri) do
    case Repo.get(Record, uri) do
      %Record{local: true, collection: @post_collection, ap_object_id: object_id} = record
      when is_binary(object_id) ->
        sync_post(record)

      _ ->
        {:cancel, :not_exported_post}
    end
  end

  defp enqueue_reply_backlinks(uri) do
    case ATProtoReplyBacklinkSyncWorker.new(%{"uri" => uri}) |> Oban.insert() do
      {:ok, _job} ->
        :ok

      {:error, reason} ->
        Logger.warning(
          "Unable to enqueue ATProto reply backlink sync for #{uri}: #{inspect(reason)}"
        )

        :ok
    end
  end

  defp sync_post(record) do
    with %User{local: true} = author <- linked_author(record.author_did),
         %Activity{local: true, data: %{"type" => "Create", "actor" => actor_id}} <-
           Activity.get_by_id(record.ap_activity_id),
         true <- actor_id == author.ap_id,
         %Object{} = object <- Object.get_by_ap_id(record.ap_object_id),
         true <- Visibility.is_public?(object),
         {:ok, views} <- fetch_likes(record.uri, nil, 0, MapSet.new(), []),
         {:ok, likes} <- normalize_likes(views),
         :ok <- reconcile_likes(record.uri, object, author, likes) do
      Record
      |> where(uri: ^record.uri)
      |> Repo.update_all(set: [last_engagement_checked_at: DateTime.utc_now()])

      :ok
    else
      nil -> {:cancel, :local_post_missing}
      false -> {:cancel, :post_not_public}
      {:error, _reason} = error -> error
      _ -> {:cancel, :post_mapping_changed}
    end
  end

  defp linked_author(did) do
    case Repo.get_by(Link, did: did) do
      %Link{} = link -> link |> Repo.preload(:user) |> Map.get(:user)
      nil -> nil
    end
  end

  # A cursor or page-limit failure must not turn an incomplete collection into
  # mass unlikes. Request without CID so likes of older edited post versions
  # are not silently excluded by the AppView's optional CID filter.
  defp fetch_likes(_uri, _cursor, page, _cursors, _likes) when page >= @max_pages,
    do: {:error, :like_page_limit}

  defp fetch_likes(uri, cursor, page, cursors, likes) do
    case Client.get_likes(uri, nil, cursor, @page_size) do
      {:ok, %{"uri" => ^uri, "likes" => entries} = response} when is_list(entries) ->
        likes = likes ++ entries

        case response["cursor"] do
          nil ->
            {:ok, likes}

          "" ->
            {:ok, likes}

          next when is_binary(next) ->
            if MapSet.member?(cursors, next) do
              {:error, :repeated_like_cursor}
            else
              fetch_likes(uri, next, page + 1, MapSet.put(cursors, next), likes)
            end

          _ ->
            {:error, :invalid_like_cursor}
        end

      {:ok, _response} ->
        {:error, :invalid_like_collection}

      error ->
        error
    end
  end

  defp normalize_likes(views) do
    Enum.reduce_while(views, {:ok, %{}}, fn view, {:ok, by_did} ->
      case view do
        %{"actor" => %{"did" => did} = profile, "createdAt" => created_at}
        when is_binary(did) and is_binary(created_at) ->
          case DateTime.from_iso8601(created_at) do
            {:ok, datetime, _offset} ->
              if Pleroma.ATProto.Validation.valid_did?(did) do
                like = %{did: did, profile: profile, created_at: datetime}

                by_did =
                  case Map.get(by_did, did) do
                    %{created_at: previous} ->
                      if DateTime.compare(previous, datetime) == :lt do
                        Map.put(by_did, did, like)
                      else
                        by_did
                      end

                    _ ->
                      Map.put(by_did, did, like)
                  end

                {:cont, {:ok, by_did}}
              else
                {:halt, {:error, :invalid_like_actor}}
              end

            _ ->
              {:halt, {:error, :invalid_like_timestamp}}
          end

        _ ->
          {:halt, {:error, :invalid_like_record}}
      end
    end)
    |> case do
      {:ok, by_did} -> {:ok, by_did |> Map.values() |> Enum.sort_by(& &1.did)}
      error -> error
    end
  end

  defp reconcile_likes(uri, object, author, likes) do
    expected_ids = MapSet.new(likes, &like_id(uri, &1))
    existing = existing_bridge_likes(object.data["id"])

    # The aggregate can include actors omitted from a public AppView listing.
    # Add visible likes, but only interpret absence as an unlike when the
    # complete list and the advertised count agree.
    prune? = current_like_count(uri) == length(likes)

    with :ok <- maybe_remove_missing(existing, expected_ids, prune?) do
      Enum.reduce_while(likes, :ok, fn like, :ok ->
        case ensure_like(uri, object, author, like) do
          :ok -> {:cont, :ok}
          error -> {:halt, error}
        end
      end)
    end
  end

  defp current_like_count(uri) do
    case Client.get_post_thread(uri, 0, 0) do
      {:ok, %{"thread" => %{"post" => %{"likeCount" => count}}}}
      when is_integer(count) and count >= 0 ->
        count

      _ ->
        nil
    end
  end

  defp existing_bridge_likes(object_id) do
    prefix = like_prefix() <> "%"

    object_id
    |> Queries.by_object_id()
    |> Queries.by_type("Like")
    |> where([activity], fragment("?->>'id' LIKE ?", activity.data, ^prefix))
    |> Repo.all()
  end

  defp maybe_remove_missing(_existing, _expected_ids, false), do: :ok

  defp maybe_remove_missing(existing, expected_ids, true) do
    existing
    |> Enum.reject(&MapSet.member?(expected_ids, &1.data["id"]))
    |> Enum.reduce_while(:ok, fn activity, :ok ->
      case undo_like(activity) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp ensure_like(uri, object, author, like) do
    id = like_id(uri, like)

    if Activity.get_by_ap_id(id) do
      :ok
    else
      with {:ok, actor} <- like_actor(like),
           false <- User.blocks?(author, actor),
           nil <- Utils.get_existing_like(actor.ap_id, object),
           {:ok, data, meta} <- Builder.like(actor, object),
           {:ok, _activity, _meta} <-
             data
             |> Map.put("id", id)
             |> Map.put("published", DateTime.to_iso8601(like.created_at))
             |> Pipeline.common_pipeline(bridge_meta(meta)) do
        :ok
      else
        true -> :ok
        %Activity{} -> :ok
        {:error, _reason} = error -> error
        error -> {:error, {:like_projection_failed, error}}
      end
    end
  end

  defp like_actor(%{did: did, profile: profile}) do
    case linked_author(did) do
      %User{} = user -> {:ok, user}
      nil -> Identities.upsert_profile(profile)
    end
  end

  defp undo_like(%Activity{} = activity) do
    with %User{} = actor <- User.get_cached_by_ap_id(activity.actor),
         {:ok, undo, meta} <- Builder.undo(actor, activity),
         {:ok, _activity, _meta} <- Pipeline.common_pipeline(undo, bridge_meta(meta)) do
      :ok
    else
      nil -> {:error, :like_actor_missing}
      {:error, _reason} = error -> error
      error -> {:error, {:unlike_projection_failed, error}}
    end
  end

  defp bridge_meta(meta) do
    meta
    |> Keyword.put(:local, false)
    |> Keyword.put(:do_not_federate, true)
    |> Keyword.put(:atproto_ingest, true)
  end

  defp like_prefix do
    String.trim_trailing(Endpoint.url(), "/") <> "/activities/atproto-like-"
  end

  defp like_id(uri, %{did: did, created_at: created_at}) do
    digest =
      :crypto.hash(:sha256, uri <> <<0>> <> did <> <<0>> <> DateTime.to_iso8601(created_at))
      |> Base.encode16(case: :lower)

    like_prefix() <> digest
  end
end

# end of workers/atproto_engagement_sync_worker.ex
