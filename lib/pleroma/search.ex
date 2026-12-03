defmodule Pleroma.Search do
  require Logger
  alias Pleroma.Object
  alias Pleroma.Workers.SearchIndexingWorker

  require Pleroma.Constants

  @status_search_tokens %{
    "is:reply" => {:is_reply, true},
    "is:notreply" => {:is_reply, false},
    "is:sensitive" => {:sensitive, true},
    "is:notsensitive" => {:sensitive, false},
    "is:local" => {:local, true},
    "is:remote" => {:local, false},
    "has:media" => {:has_media, true},
    "has:nomedia" => {:has_media, false},
    "has:image" => {:has_image, true},
    "has:video" => {:has_video, true},
    "has:audio" => {:has_audio, true},
    "has:poll" => {:has_poll, true},
    "has:nopoll" => {:has_poll, false},
    "relation:following" => {:relation, :following},
    "relation:followers" => {:relation, :followers}
  }

  @search_token_regex ~r/"(?:\\.|[^"\\])*"|[^\s"]+/u

  def add_to_index(%Pleroma.Activity{id: activity_id}) do
    SearchIndexingWorker.enqueue("add_to_index", %{"activity" => activity_id})
  end

  def remove_from_index(%Pleroma.Object{id: object_id}) do
    SearchIndexingWorker.enqueue("remove_from_index", %{"object" => object_id})
  end

  def search(query, options) when is_binary(query) do
    if String.trim(query) == "" do
      []
    else
      search_module = Pleroma.Config.get([Pleroma.Search, :module])

      search_module.search(options[:for_user], query, options)
    end
  end

  def search(_query, _options), do: []

  # Search operators are recognized only as unquoted, standalone tokens.
  # Keeping quoted phrases intact prevents text such as "is:reply" from
  # unexpectedly changing the result set.
  def parse_status_query(query) when is_binary(query) do
    if balanced_search_quotes?(query) do
      tokens = Regex.scan(@search_token_regex, query)

      {terms, filters} =
        Enum.reduce(tokens, {[], %{}}, fn [token], {terms, filters} ->
          case parse_status_token(token) do
            {:ok, {:search_field, field}} ->
              {terms, add_search_field(filters, field)}

            {:ok, {:search_field_term, field, value}} ->
              {[value | terms], add_search_field(filters, field)}

            {:ok, {field, value}} ->
              updated =
                Map.update(filters, field, [value], fn values ->
                  Enum.uniq([value | values])
                end)

              {terms, updated}

            :error ->
              {[token | terms], filters}
          end
        end)

      {terms |> Enum.reverse() |> Enum.join(" "), filters}
    else
      {query, %{}}
    end
  rescue
    _ -> {query, %{}}
  end

  def parse_status_query(query), do: {query, %{}}

  defp parse_status_token(token) do
    case Map.fetch(@status_search_tokens, String.downcase(token)) do
      {:ok, filter} ->
        {:ok, filter}

      :error ->
        case parse_search_field_token(token) do
          :error -> parse_author_search_token(token)
          filter -> filter
        end
    end
  end

  defp parse_search_field_token(token) do
    case String.split(token, ":", parts: 2) do
      [operator, value] ->
        case String.downcase(operator) do
          "content" -> search_field_token(:content, value)
          "content_warning" -> search_field_token(:summary, value)
          _ -> :error
        end

      _ ->
        :error
    end
  end

  defp search_field_token(field, ""), do: {:ok, {:search_field, field}}

  defp search_field_token(field, value) when byte_size(value) <= 512 do
    {:ok, {:search_field_term, field, value}}
  end

  defp search_field_token(_field, _value), do: :error

  defp add_search_field(filters, field) do
    Map.update(filters, :search_field, [field], fn fields ->
      Enum.uniq([field | fields])
    end)
  end

  defp parse_author_search_token(token) do
    case String.split(token, ":", parts: 2) do
      [operator, handle] when byte_size(handle) in 1..255 ->
        if String.downcase(operator) == "from" do
          nickname = handle |> String.trim_leading("@") |> String.downcase()

          if nickname == "", do: :error, else: {:ok, {:from, nickname}}
        else
          :error
        end

      _ ->
        :error
    end
  end

  def healthcheck_endpoints do
    search_module = Pleroma.Config.get([Pleroma.Search, :module])

    search_module.healthcheck_endpoints()
  end

  def object_to_search_data(%Object{} = object) do
    data = object.data

    if search_indexable_object?(data) do
      with {:ok, content} <- index_content(data["content"]),
           {:ok, published} <- index_published(data["published"], object.inserted_at),
           id when is_binary(id) and id != "" <- data["id"] do
        %{
          id: object.id,
          content: content,
          ap: id,
          published: published,
          is_reply: search_field_present?(data["inReplyTo"]),
          has_media: search_has_media?(data["attachment"]),
          has_image: search_has_media_type?(data["attachment"], "image"),
          has_video: search_has_media_type?(data["attachment"], "video"),
          has_audio: search_has_media_type?(data["attachment"], "audio"),
          has_poll: search_has_poll?(data),
          sensitive: data["sensitive"] == true
        }
      else
        reason ->
          # A remote object's malformed fields must not stop the rest of a
          # streamed index rebuild or make its individual Oban job retry.
          Logger.warning("Skipping search document #{inspect(object.id)}: #{inspect(reason)}")
          nil
      end
    end
  end

  def object_to_search_data(_), do: nil

  defp index_content(value) do
    with {:ok, raw} <- raw_index_content(value),
         {:ok, scrubbed} <-
           FastSanitize.Sanitizer.scrub(raw, Pleroma.HTML.Scrubber.SearchIndexing),
         trimmed when is_binary(trimmed) and trimmed != "" <- String.trim(scrubbed) do
      {:ok, trimmed}
    else
      _ -> {:error, :invalid_content}
    end
  rescue
    _ -> {:error, :invalid_content}
  end

  defp raw_index_content(value) when is_binary(value), do: {:ok, value}

  defp raw_index_content([nil | rest]) do
    {:ok, to_string(rest)}
  rescue
    _ -> {:error, :invalid_content}
  end

  defp raw_index_content(_value), do: {:error, :invalid_content}

  defp index_published(value, inserted_at) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, published, _offset} -> {:ok, DateTime.to_unix(published)}
      _ -> inserted_at_unix(inserted_at)
    end
  end

  defp index_published(_value, inserted_at), do: inserted_at_unix(inserted_at)

  defp inserted_at_unix(%NaiveDateTime{} = inserted_at) do
    case DateTime.from_naive(inserted_at, "Etc/UTC") do
      {:ok, date_time} -> {:ok, DateTime.to_unix(date_time)}
      _ -> {:error, :invalid_published}
    end
  end

  defp inserted_at_unix(%DateTime{} = inserted_at), do: {:ok, DateTime.to_unix(inserted_at)}
  defp inserted_at_unix(_inserted_at), do: {:error, :invalid_published}

  defp balanced_search_quotes?(query) do
    {quoted, _escaped} =
      Enum.reduce(String.to_charlist(query), {false, false}, fn char, {quoted, escaped} ->
        cond do
          escaped -> {quoted, false}
          char == ?\\ -> {quoted, true}
          char == ?" -> {not quoted, false}
          true -> {quoted, false}
        end
      end)

    not quoted
  end

  defp search_field_present?(nil), do: false
  defp search_field_present?(""), do: false
  defp search_field_present?([]), do: false
  defp search_field_present?(value) when is_map(value), do: map_size(value) > 0
  defp search_field_present?(_value), do: true

  defp search_has_media?(attachments) when is_list(attachments) do
    Enum.any?(attachments, &search_field_present?/1)
  end

  defp search_has_media?(attachment), do: search_field_present?(attachment)

  defp search_has_media_type?(attachments, media_type) when is_list(attachments) do
    Enum.any?(attachments, &search_has_media_type?(&1, media_type))
  end

  defp search_has_media_type?(%{} = attachment, media_type) do
    mime_type = attachment["mediaType"]
    attachment_type = attachment["type"]

    (is_binary(mime_type) and
       String.starts_with?(String.downcase(mime_type), media_type <> "/")) or
      (is_binary(attachment_type) and String.downcase(attachment_type) == media_type)
  end

  defp search_has_media_type?(_attachment, _media_type), do: false

  defp search_has_poll?(data) do
    Enum.any?(["anyOf", "oneOf"], fn key ->
      case data[key] do
        options when is_list(options) -> options != []
        _ -> false
      end
    end)
  end

  defp search_indexable_object?(%{"type" => "Note", "content" => content} = data)
       when not is_nil(content) and content not in ["", "."] do
    to = Map.get(data, "to", [])
    cc = Map.get(data, "cc", [])

    not discovery_opted_out?(data) and
      (Pleroma.Constants.as_public() in List.wrap(to) or
         Pleroma.Constants.as_public() in List.wrap(cc))
  end

  defp search_indexable_object?(_), do: false

  # FEP-5feb is primarily an actor-level indexing preference, but specialized
  # publishers such as Manyfold also attach the Mastodon `indexable` term to
  # individual objects. Direct resolution remains available; only discovery
  # and full-text indexing are suppressed.
  defp discovery_opted_out?(data) do
    data["indexable"] == false or data["discoverable"] == false
  end
end
