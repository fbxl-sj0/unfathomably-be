# Unfathomably BE
# ----------------
#
# File: atproto/publisher.ex
#
# Purpose:
#   Publish eligible local ActivityPub interactions to a linked AT repository.
#
# Responsibilities:
#   - translate posts, replies, quotes, likes, reposts, follows, and removals
#   - use URI/CID strong references retained by the selective ingest store
#   - upload compatible local attachments and build native media embeds
#   - make retries idempotent through ActivityPub-to-AT record mappings
#
# This file intentionally does NOT expose session tokens, truncate user text
# silently, consume a firehose, or publish as an unlinked local account.

defmodule Pleroma.ATProto.Publisher do
  alias Pleroma.Activity
  alias Pleroma.ATProto.Blobs
  alias Pleroma.ATProto.Client
  alias Pleroma.ATProto.Identities
  alias Pleroma.ATProto.Links
  alias Pleroma.ATProto.Record
  alias Pleroma.ATProto.RichText
  alias Pleroma.ATProto.Store
  alias Pleroma.HTML
  alias Pleroma.Object
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Transmogrifier

  @post_collection "app.bsky.feed.post"
  @public "https://www.w3.org/ns/activitystreams#Public"
  @maximum_post_graphemes 300
  @maximum_post_bytes 3_000

  @doc false
  def prepare_rich_text(data, fallback_urls \\ [])

  def prepare_rich_text(data, fallback_urls) when is_map(data) and is_list(fallback_urls) do
    content = Pleroma.EventText.plain(data, authored_text(data))

    text =
      [content | Enum.filter(fallback_urls, &is_binary/1)]
      |> Enum.reject(&(&1 == ""))
      |> Enum.join("\n\n")

    tags =
      data
      |> Transmogrifier.add_mention_tags()
      |> Map.get("tag", [])
      |> List.wrap()

    RichText.outbound(text, tags)
  end

  def prepare_rich_text(_data, _fallback_urls), do: {"", []}

  @doc false
  def prepare_post_text(data, fallback_urls \\ [])

  def prepare_post_text(data, fallback_urls) when is_map(data) and is_list(fallback_urls) do
    prepare_post_text(data, fallback_urls, canonical_permalink(data))
  end

  def prepare_post_text(_data, _fallback_urls), do: {:error, :atproto_invalid_text}

  defp prepare_post_text(data, fallback_urls, permalink) do
    {text, facets} = prepare_rich_text(data, fallback_urls)

    cond do
      not String.valid?(text) ->
        {:error, :atproto_invalid_text}

      String.length(text) <= @maximum_post_graphemes and
          byte_size(text) <= @maximum_post_bytes ->
        {:ok, text, facets}

      true ->
        text = bounded_post_text(text, permalink)
        {text, facets} = RichText.outbound(text, [])
        {:ok, text, facets}
    end
  end

  @doc false
  def exportable_post?(data) when is_map(data) do
    recipients = List.wrap(data["to"]) ++ List.wrap(data["cc"])

    data["type"] != "ChatMessage" and data["localOnly"] != true and
      data["unfathomably:atproto_export"] != false and @public in recipients and
      Pleroma.Web.ActivityPub.Visibility.is_public?(%Object{data: data})
  end

  def exportable_post?(_data), do: false

  def publish(%Activity{} = activity) do
    with %User{id: id} when not is_nil(id) <- User.get_cached_by_ap_id(activity.data["actor"]),
         %User{} = actor <- User.get_by_id(id),
         true <- actor.local,
         true <- actor.is_active or activity.data["type"] in ["Delete", "Undo", "Update"],
         false <- Identities.mirror?(actor),
         false <- Pleroma.Nostr.Identity.mirror?(actor),
         false <- Pleroma.Diaspora.Identities.mirror?(actor),
         false <- activity.data["unfathomably:atproto_ingest"] == true,
         false <- activity.data["unfathomably:nostr_ingest"] == true,
         false <- activity.data["unfathomably:diaspora_ingest"] == true,
         true <- Links.linked?(actor) do
      case activity.data["type"] do
        "Create" -> publish_create(activity, actor)
        "Update" -> publish_update(activity, actor)
        "Like" -> publish_subject_record(activity, actor, "app.bsky.feed.like")
        "EmojiReact" -> publish_subject_record(activity, actor, "app.bsky.feed.like")
        "Announce" -> publish_subject_record(activity, actor, "app.bsky.feed.repost")
        "Follow" -> publish_follow(activity, actor)
        "Delete" -> publish_delete(activity, actor)
        "Undo" -> publish_undo(activity, actor)
        _ -> :ok
      end
    else
      _ -> :ok
    end
  end

  def publish(_activity), do: :ok

  defp publish_create(activity, actor) do
    case Store.get_by_ap_activity_id(activity.id) do
      %Record{} ->
        :ok

      nil ->
        with %Object{} = object <- Object.normalize(activity, fetch: false),
             true <- exportable_post?(object.data),
             {:ok, response, session, record} <-
               create_post_record(actor, object, activity) do
          retain_local_record(
            response,
            session,
            @post_collection,
            record,
            activity,
            object.data["id"]
          )
        else
          false -> :ok
          nil -> :ok
          error -> error
        end
    end
  end

  defp publish_update(activity, actor) do
    target = object_id(activity.data["object"])

    with %Record{local: true} = existing <- Store.get_by_ap_object_id(target),
         %Object{} = object <- Object.normalize(activity, fetch: false) do
      # A retained AT record is an independent public artifact. Losing the
      # object's export grant requires withdrawal, never another public edit.
      # Disabled owners may finish cleanup but cannot publish new public data.
      cond do
        not exportable_post?(object.data) -> delete_record(actor, existing)
        actor.is_active -> publish_public_update(actor, existing, object, activity)
        true -> :ok
      end
    else
      nil -> :ok
      error -> error
    end
  end

  defp publish_public_update(actor, existing, object, activity) do
    with {:ok, response, session, record} <- update_post_record(actor, existing, object) do
      retain_local_record(
        response,
        session,
        @post_collection,
        record,
        activity,
        object.data["id"]
      )
    end
  end

  defp publish_subject_record(activity, actor, collection) do
    case Store.get_by_ap_activity_id(activity.id) do
      %Record{} ->
        :ok

      nil ->
        with %Record{} = target <- target_record(activity.data["object"]),
             record = %{
               "$type" => collection,
               "subject" => strong_reference(target),
               "createdAt" => published_at(activity)
             },
             {:ok, response, session} <- create_record(actor, collection, record, activity) do
          retain_local_record(response, session, collection, record, activity, nil)
        else
          nil -> :ok
          error -> error
        end
    end
  end

  defp publish_follow(activity, actor) do
    case Store.get_by_ap_activity_id(activity.id) do
      %Record{} ->
        :ok

      nil ->
        with target when is_binary(target) <- object_id(activity.data["object"]),
             %User{} = followed <- User.get_cached_by_ap_id(target),
             identity when not is_nil(identity) <- Identities.get_by_user(followed),
             record = %{
               "$type" => "app.bsky.graph.follow",
               "subject" => identity.did,
               "createdAt" => published_at(activity)
             },
             {:ok, response, session} <-
               create_record(actor, "app.bsky.graph.follow", record, activity) do
          retain_local_record(
            response,
            session,
            "app.bsky.graph.follow",
            record,
            activity,
            nil
          )
        else
          nil -> :ok
          error -> error
        end
    end
  end

  defp publish_delete(activity, actor) do
    target = object_id(activity.data["object"])

    case Store.get_by_ap_object_id(target) || Store.get_by_ap_activity_uri(target) do
      %Record{local: true} = record -> delete_record(actor, record)
      _ -> :ok
    end
  end

  defp publish_undo(activity, actor) do
    target = object_id(activity.data["object"])

    record =
      Store.get_by_ap_activity_uri(target) ||
        case Activity.get_by_ap_id(target) do
          %Activity{id: id} -> Store.get_by_ap_activity_id(id)
          _ -> nil
        end

    case record do
      %Record{local: true} -> delete_record(actor, record)
      _ -> :ok
    end
  end

  defp post_record(object, session) do
    attachments = object.data |> Map.get("attachment", []) |> List.wrap()

    with {:ok, reply} <- reply_target(object.data["inReplyTo"]),
         {:ok, media_embed, fallback_urls} <- Blobs.prepare(attachments, session),
         {:ok, text, facets} <-
           prepare_post_text(
             object.data,
             fallback_urls ++ reply_urls(reply),
             reply_permalink(reply, object.data)
           ) do
      record = %{
        "$type" => @post_collection,
        "text" => text,
        "createdAt" => object.data["published"] || DateTime.to_iso8601(DateTime.utc_now())
      }

      record = if facets == [], do: record, else: Map.put(record, "facets", facets)

      with {:ok, record} <- maybe_put_reply(record, reply) do
        {:ok, record |> maybe_put_embed(object) |> merge_media_embed(media_embed)}
      end
    end
  end

  defp bounded_post_text(text, permalink) when is_binary(permalink) do
    suffix = "\n\n" <> permalink
    available = max(@maximum_post_graphemes - String.length(suffix) - 3, 0)

    text
    |> String.slice(0, available)
    |> String.trim_trailing()
    |> Kernel.<>("..." <> suffix)
    |> String.slice(0, @maximum_post_graphemes)
  end

  defp bounded_post_text(text, _permalink) do
    text
    |> String.slice(0, @maximum_post_graphemes - 3)
    |> String.trim_trailing()
    |> Kernel.<>("...")
  end

  defp canonical_permalink(%{"id" => "https://" <> _rest = id})
       when byte_size(id) <= 2_048,
       do: id

  defp canonical_permalink(_data), do: nil

  # Local plain-text source retains authored spacing around formatter-generated
  # mention markup. Other source formats keep the existing sanitized HTML
  # fallback rather than leaking markup syntax into Bluesky posts.
  defp authored_text(%{
         "source" => %{"content" => content, "mediaType" => "text/plain"}
       })
       when is_binary(content) do
    String.trim(content)
  end

  defp authored_text(data) do
    data
    |> Map.get("content", "")
    |> to_string()
    |> HTML.strip_tags()
    |> String.trim()
  end

  defp reply_target(parent_id) when is_binary(parent_id) do
    case target_record(parent_id) do
      %Record{} = parent ->
        {:ok, {:mapped, parent}}

      nil ->
        # A remote ActivityPub parent cannot acquire an AT record merely by
        # retrying our export. Keep its URL so the standalone post has context.
        if String.starts_with?(parent_id, "https://") and byte_size(parent_id) <= 280 and
             not local_reply_parent?(parent_id) do
          {:ok, {:external, parent_id}}
        else
          {:error, :atproto_reply_target_not_mapped}
        end
    end
  end

  defp reply_target(_parent_id), do: {:ok, nil}

  defp local_reply_parent?(parent_id) do
    String.starts_with?(parent_id, Pleroma.Web.Endpoint.url() <> "/") or
      case Object.get_by_ap_id(parent_id) do
        %Object{data: %{"actor" => actor_id}} when is_binary(actor_id) ->
          match?(%User{local: true}, User.get_cached_by_ap_id(actor_id))

        _ ->
          false
      end
  end

  defp reply_urls({:external, url}), do: [url]
  defp reply_urls(_reply), do: []

  defp reply_permalink({:external, url}, _data), do: url
  defp reply_permalink(_reply, data), do: canonical_permalink(data)

  defp maybe_put_reply(record, {:mapped, parent}) do
    root = reply_root(parent) || strong_reference(parent)

    {:ok,
     Map.put(record, "reply", %{
       "root" => root,
       "parent" => strong_reference(parent)
     })}
  end

  defp maybe_put_reply(record, _reply), do: {:ok, record}

  defp maybe_put_embed(record, %Object{data: %{"quoteUrl" => quote_url}})
       when is_binary(quote_url) do
    case Store.get_by_ap_object_id(quote_url) do
      %Record{} = quoted ->
        Map.put(record, "embed", %{
          "$type" => "app.bsky.embed.record",
          "record" => strong_reference(quoted)
        })

      nil ->
        external_embed(record, quote_url, "Quoted federated post")
    end
  end

  # AT Protocol external cards are the lossless common denominator for local
  # Worlds objects whose richer ActivityPub type has no Bluesky Lexicon.
  defp maybe_put_embed(record, %Object{data: data}) do
    url = data["url"] || data["id"]

    if data["type"] not in ["Article", "Note", "Page"] and is_binary(url) do
      external_embed(record, url, data["name"] || data["type"] || "Federated object")
    else
      record
    end
  end

  defp external_embed(record, "https://" <> _rest = uri, title) do
    Map.put(record, "embed", %{
      "$type" => "app.bsky.embed.external",
      "external" => %{
        "uri" => String.slice(uri, 0, 2_048),
        "title" => title |> to_string() |> String.slice(0, 300),
        "description" => "Shared from #{URI.parse(uri).host || "the fediverse"}"
      }
    })
  end

  defp external_embed(record, _uri, _title), do: record

  defp merge_media_embed(record, nil), do: record

  defp merge_media_embed(
         %{"embed" => %{"$type" => "app.bsky.embed.record"} = quoted} = record,
         media
       ) do
    Map.put(record, "embed", %{
      "$type" => "app.bsky.embed.recordWithMedia",
      "record" => quoted,
      "media" => media
    })
  end

  defp merge_media_embed(record, media), do: Map.put(record, "embed", media)

  defp create_post_record(actor, object, activity) do
    rkey = deterministic_rkey(activity)

    Links.with_session(actor, fn session ->
      with {:ok, record} <- post_record(object, session),
           {:ok, response} <-
             Client.put_record(
               session.pds_url,
               session.authorization,
               session.did,
               @post_collection,
               rkey,
               record
             ) do
        {:ok, response, session, record}
      end
    end)
  end

  defp update_post_record(actor, %Record{} = existing, object) do
    Links.with_session(actor, fn session ->
      with true <- existing.author_did == session.did,
           {:ok, record} <- post_record(object, session),
           {:ok, response} <-
             Client.put_record(
               session.pds_url,
               session.authorization,
               session.did,
               existing.collection,
               existing.rkey,
               record
             ) do
        {:ok, response, session, record}
      else
        false -> {:error, :atproto_record_owner_mismatch}
        error -> error
      end
    end)
  end

  defp create_record(actor, collection, record, activity) do
    rkey = deterministic_rkey(activity)

    Links.with_session(actor, fn session ->
      case Client.put_record(
             session.pds_url,
             session.authorization,
             session.did,
             collection,
             rkey,
             record
           ) do
        {:ok, response} -> {:ok, response, session}
        error -> error
      end
    end)
  end

  defp retain_local_record(
         %{"uri" => uri, "cid" => cid},
         session,
         _collection,
         native_record,
         activity,
         object_id
       ) do
    view = %{
      "uri" => uri,
      "cid" => cid,
      "author" => %{"did" => session.did, "handle" => session.handle},
      "record" => native_record,
      "indexedAt" => DateTime.to_iso8601(DateTime.utc_now())
    }

    with {:ok, _record} <-
           Store.put(view, "local",
             local: true,
             ap_activity_id: activity.id,
             ap_activity_uri: activity.data["id"],
             ap_object_id: object_id
           ) do
      :ok
    end
  end

  defp retain_local_record(_response, _session, _collection, _record, _activity, _object_id),
    do: {:error, :invalid_create_record_response}

  defp delete_record(actor, record) do
    result =
      Links.with_cleanup_session(actor, fn session ->
        # Local mapping alone is not ownership of this provider repository.
        # Denial must preserve the mapping as well as the remote record.
        if record.author_did == session.did do
          Client.delete_record(
            session.pds_url,
            session.authorization,
            session.did,
            record.collection,
            record.rkey
          )
        else
          {:error, :atproto_record_owner_mismatch}
        end
      end)

    case result do
      {:ok, _response} ->
        Store.delete(record)
        :ok

      {:error, {:http, 400, %{"error" => "RecordNotFound"}}} ->
        Store.delete(record)
        :ok

      error ->
        error
    end
  end

  defp target_record(value) do
    object_id = object_id(value)
    Store.get_by_ap_object_id(object_id) || embedded_target_record(object_id)
  end

  defp embedded_target_record(object_id) when is_binary(object_id) do
    with %Object{data: data} <- Object.get_by_ap_id(object_id),
         %{"uri" => uri, "cid" => cid} <- data["unfathomably:atproto"],
         true <- is_binary(cid) and byte_size(cid) in 1..256,
         {:ok, did, @post_collection, rkey} <- Store.split_uri(uri),
         actor_id when is_binary(actor_id) <- data["actor"],
         %User{} = actor <- User.get_cached_by_ap_id(actor_id),
         identity when not is_nil(identity) <- Identities.get_by_user(actor),
         true <- identity.did == did do
      %Record{
        uri: uri,
        cid: cid,
        author_did: did,
        collection: @post_collection,
        rkey: rkey
      }
    else
      _reason -> nil
    end
  end

  defp embedded_target_record(_object_id), do: nil

  defp object_id(%{"id" => id}) when is_binary(id), do: id
  defp object_id(id) when is_binary(id), do: id
  defp object_id(_value), do: nil

  defp strong_reference(record), do: %{"uri" => record.uri, "cid" => record.cid}

  defp reply_root(%Record{data: %{"record" => %{"reply" => %{"root" => root}}}})
       when is_map(root),
       do: Map.take(root, ["uri", "cid"])

  defp reply_root(_record), do: nil

  defp published_at(%Activity{data: %{"published" => published}}) when is_binary(published) do
    case DateTime.from_iso8601(published) do
      {:ok, datetime, _offset} ->
        tolerance =
          case Pleroma.Config.get([Pleroma.ATProto, :future_tolerance_seconds], 900) do
            value when is_integer(value) and value >= 0 -> value
            _value -> 900
          end

        maximum = DateTime.add(DateTime.utc_now(), tolerance, :second)
        if DateTime.compare(datetime, maximum) == :gt, do: DateTime.utc_now(), else: datetime

      _error ->
        DateTime.utc_now()
    end
    |> DateTime.to_iso8601()
  end

  defp published_at(_activity), do: DateTime.to_iso8601(DateTime.utc_now())

  # AT Protocol TIDs reserve 53 bits for microseconds and 10 bits for a clock
  # identifier. The persisted activity timestamp keeps retries stable, while a
  # hash-derived clock component separates activities created in the same
  # microsecond without introducing process-local state.
  @tid_alphabet "234567abcdefghijklmnopqrstuvwxyz"
  @tid_clock_values 1_024
  @tid_length 13
  @tid_max_timestamp 9_007_199_254_740_991

  @doc false
  def deterministic_rkey(%Activity{} = activity) do
    seed = activity.data["id"] || to_string(activity.id)
    <<clock_seed::unsigned-big-16, _rest::binary>> = :crypto.hash(:sha256, seed)

    timestamp =
      activity
      |> activity_timestamp_microseconds()
      |> max(0)
      |> min(@tid_max_timestamp)

    tid_value = timestamp * @tid_clock_values + rem(clock_seed, @tid_clock_values)
    digits = Integer.digits(tid_value, 32)
    padding = List.duplicate(0, @tid_length - length(digits))

    Enum.map_join(padding ++ digits, fn digit ->
      binary_part(@tid_alphabet, digit, 1)
    end)
  end

  defp activity_timestamp_microseconds(%Activity{inserted_at: %DateTime{} = inserted_at}),
    do: DateTime.to_unix(inserted_at, :microsecond)

  defp activity_timestamp_microseconds(%Activity{inserted_at: %NaiveDateTime{} = inserted_at}) do
    inserted_at
    |> DateTime.from_naive!("Etc/UTC")
    |> DateTime.to_unix(:microsecond)
  end

  defp activity_timestamp_microseconds(_activity), do: 0
end

# end of atproto/publisher.ex
