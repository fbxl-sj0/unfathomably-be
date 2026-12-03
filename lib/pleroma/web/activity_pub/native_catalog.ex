# Unfathomably BE
# ----------------
#
# File: native_catalog.ex
#
# Purpose:
#   Find external metadata candidates for the bounded Worlds authoring flows.
#
# Responsibilities:
#   - normalize and bound human-entered catalog queries
#   - pace, identify, and cache calls to approved metadata providers
#   - map provider responses into small editable draft candidates
#   - preserve provider identity and source links for user review
#
# This file intentionally does not publish ActivityPub objects, accept arbitrary
# provider URLs, download remote artwork, or make external metadata authoritative.

defmodule Pleroma.Web.ActivityPub.NativeCatalog do
  @moduledoc false

  alias Pleroma.BookShelfEntry
  alias Pleroma.Config
  alias Pleroma.HTTP.RemoteDocument, as: HTTP
  alias Pleroma.Web.ActivityPub.NativeDiscovery

  require Logger

  @cachex Config.get([:cachex, :provider], Cachex)
  @cache :native_catalog_cache
  @cache_ttl :timer.minutes(5)
  @open_library_interval_ms 500
  @open_library_lock :unfathomably_open_library_catalog
  @musicbrainz_interval_ms 1_100
  @musicbrainz_lock :unfathomably_musicbrainz_catalog
  @max_response_bytes 1_000_000
  @result_limit 8
  @open_library_fields Enum.join(
                         [
                           "key",
                           "title",
                           "author_name",
                           "first_publish_year",
                           "isbn",
                           "language",
                           "editions",
                           "editions.key",
                           "editions.title",
                           "editions.language",
                           "editions.isbn",
                           "editions.publish_date"
                         ],
                         ","
                       )

  @language_names %{
    "ara" => "Arabic",
    "chi" => "Chinese",
    "deu" => "German",
    "dut" => "Dutch",
    "eng" => "English",
    "fre" => "French",
    "ger" => "German",
    "ita" => "Italian",
    "jpn" => "Japanese",
    "kor" => "Korean",
    "lat" => "Latin",
    "pol" => "Polish",
    "por" => "Portuguese",
    "rus" => "Russian",
    "spa" => "Spanish",
    "swe" => "Swedish",
    "zho" => "Chinese"
  }

  @culture_categories %{
    "album" => "music",
    "film" => "movie",
    "game" => "game",
    "podcast" => "podcast",
    "series" => "tv"
  }

  @spec search(String.t() | nil, String.t() | nil, String.t() | nil) ::
          {:ok, [map()]}
          | {:error,
             :invalid_category | :invalid_query | :provider_unavailable | :unsupported_template}
  def search(template, query, category \\ nil)

  def search("books", query, _category) do
    with {:ok, query} <- normalize_query(query) do
      bookwyrm_candidates = connected_bookwyrm_candidates(query)

      case cached_open_library_search(query) do
        {:ok, metadata_candidates} ->
          {:ok, merge_book_candidates(bookwyrm_candidates, metadata_candidates)}

        {:error, _reason} when bookwyrm_candidates != [] ->
          {:ok, bookwyrm_candidates}

        error ->
          error
      end
    end
  end

  def search("audio", query, _category) do
    with {:ok, query} <- normalize_query(query) do
      cached_musicbrainz_search(query)
    end
  end

  def search("culture", query, category) do
    with {:ok, query} <- normalize_query(query),
         {:ok, remote_category} <- culture_category(category) do
      connected_neodb_candidates(query, category || "film", remote_category)
    end
  end

  def search(_template, _query, _category), do: {:error, :unsupported_template}

  defp normalize_query(query) when is_binary(query) do
    if String.valid?(query) do
      query = String.trim(query)

      if String.length(query) in 2..100 do
        {:ok, normalize_isbn(query)}
      else
        {:error, :invalid_query}
      end
    else
      {:error, :invalid_query}
    end
  end

  defp normalize_query(_query), do: {:error, :invalid_query}

  defp normalize_isbn(query) do
    compact = String.replace(query, ~r/[\s-]/u, "")

    if Regex.match?(~r/^\d{13}$|^\d{9}[\dXx]$/, compact) do
      String.upcase(compact)
    else
      query
    end
  end

  defp cached_open_library_search(query) do
    cache_key = {:open_library_search, String.downcase(query)}

    case @cachex.get(@cache, cache_key) do
      {:ok, results} when is_list(results) ->
        {:ok, results}

      _ ->
        paced_open_library_search(cache_key, query)
    end
  end

  defp paced_open_library_search(cache_key, query) do
    lock = {@open_library_lock, self()}

    case :global.trans(lock, fn -> search_under_lock(cache_key, query) end, [node()]) do
      {:aborted, _reason} -> {:error, :provider_unavailable}
      result -> result
    end
  end

  defp search_under_lock(cache_key, query) do
    case @cachex.get(@cache, cache_key) do
      {:ok, results} when is_list(results) ->
        {:ok, results}

      _ ->
        pace_open_library()

        case fetch_open_library(query) do
          {:ok, results} = result ->
            _ = @cachex.put(@cache, cache_key, results, expire: @cache_ttl)
            result

          error ->
            error
        end
    end
  end

  defp pace_open_library do
    pace_provider(:open_library, @open_library_interval_ms)
  end

  defp pace_provider(provider, interval_ms) do
    key = {:provider_last_request, provider}
    now = System.system_time(:millisecond)

    last_request =
      case @cachex.get(@cache, key) do
        {:ok, value} when is_integer(value) -> value
        _ -> 0
      end

    wait_ms = max(last_request + interval_ms - now, 0)

    if wait_ms > 0 do
      Process.sleep(wait_ms)
    end

    _ = @cachex.put(@cache, key, System.system_time(:millisecond), expire: @cache_ttl)
  end

  defp cached_musicbrainz_search(query) do
    cache_key = {:musicbrainz_recording_search, String.downcase(query)}

    case @cachex.get(@cache, cache_key) do
      {:ok, results} when is_list(results) ->
        {:ok, results}

      _ ->
        paced_musicbrainz_search(cache_key, query)
    end
  end

  defp paced_musicbrainz_search(cache_key, query) do
    lock = {@musicbrainz_lock, self()}

    case :global.trans(lock, fn -> musicbrainz_search_under_lock(cache_key, query) end, [node()]) do
      {:aborted, _reason} -> {:error, :provider_unavailable}
      result -> result
    end
  end

  defp musicbrainz_search_under_lock(cache_key, query) do
    case @cachex.get(@cache, cache_key) do
      {:ok, results} when is_list(results) ->
        {:ok, results}

      _ ->
        pace_provider(:musicbrainz, @musicbrainz_interval_ms)

        case fetch_musicbrainz(query) do
          {:ok, results} = result ->
            _ = @cachex.put(@cache, cache_key, results, expire: @cache_ttl)
            result

          error ->
            error
        end
    end
  end

  defp fetch_musicbrainz(query) do
    query_string =
      URI.encode_query(%{
        "fmt" => "json",
        "limit" => Integer.to_string(@result_limit),
        "query" => query
      })

    url = "https://musicbrainz.org/ws/2/recording?" <> query_string
    headers = [{"accept", "application/json"}, {"user-agent", provider_user_agent()}]

    # Catalog responses are untrusted even though the initial URL is fixed.
    # Reject private redirect targets and bound the body before decoding it.
    case HTTP.get(url, headers,
           pool: :default,
           public_only: true,
           public_only: true,
           recv_timeout: 5_000,
           adapter: [max_body: @max_response_bytes]
         ) do
      {:ok, %{status: 200, body: body}} when is_binary(body) ->
        decode_musicbrainz(body)

      {:ok, %{status: status}} when status in [408, 425, 429, 500, 502, 503, 504] ->
        Logger.info("MusicBrainz catalog search deferred after HTTP #{status}")
        {:error, :provider_unavailable}

      {:ok, %{status: status}} ->
        Logger.warning("MusicBrainz catalog search returned HTTP #{status}")
        {:error, :provider_unavailable}

      {:error, reason} ->
        Logger.info("MusicBrainz catalog search failed: #{inspect(reason)}")
        {:error, :provider_unavailable}
    end
  end

  defp decode_musicbrainz(body) when byte_size(body) <= @max_response_bytes do
    case Jason.decode(body) do
      {:ok, %{"recordings" => recordings}} when is_list(recordings) ->
        {:ok,
         recordings
         |> Enum.take(@result_limit)
         |> Enum.flat_map(&musicbrainz_candidate/1)}

      _ ->
        Logger.warning("MusicBrainz catalog search returned malformed JSON")
        {:error, :provider_unavailable}
    end
  end

  defp decode_musicbrainz(_body) do
    Logger.warning("MusicBrainz catalog search exceeded the response size limit")
    {:error, :provider_unavailable}
  end

  defp musicbrainz_candidate(%{"id" => id, "title" => raw_title} = recording)
       when is_binary(id) and is_binary(raw_title) do
    title = bounded_string(raw_title, 300)

    if title != "" and Regex.match?(~r/^[0-9a-f-]{36}$/i, id) do
      artists = musicbrainz_artists(recording["artist-credit"])
      release = first_map(recording["releases"])
      album = bounded_string(release["title"], 300)
      release_date = bounded_string(recording["first-release-date"], 32)
      genres = musicbrainz_genres(recording["genres"] || recording["tags"])

      fields =
        %{}
        |> maybe_put("artist", Enum.join(artists, ", "))
        |> maybe_put("album", album)
        |> maybe_put("release_date", release_date)
        |> maybe_put("genres", Enum.join(genres, ", "))

      [
        %{
          id: "musicbrainz:" <> id,
          provider: "musicbrainz",
          provider_label: "MusicBrainz",
          source_url: "https://musicbrainz.org/recording/" <> id,
          subtitle:
            [Enum.join(artists, ", "), album, release_date]
            |> Enum.reject(&(&1 == ""))
            |> Enum.join(" | "),
          title: title,
          fields: fields
        }
      ]
    else
      []
    end
  end

  defp musicbrainz_candidate(_recording), do: []

  defp musicbrainz_artists(values) when is_list(values) do
    values
    |> Enum.flat_map(fn
      %{"name" => name} when is_binary(name) -> [bounded_string(name, 100)]
      %{"artist" => %{"name" => name}} when is_binary(name) -> [bounded_string(name, 100)]
      _ -> []
    end)
    |> Enum.reject(&(&1 == ""))
    |> Enum.take(5)
  end

  defp musicbrainz_artists(_values), do: []

  defp musicbrainz_genres(values) when is_list(values) do
    values
    |> Enum.flat_map(fn
      %{"name" => name} when is_binary(name) -> [bounded_string(name, 60)]
      _ -> []
    end)
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq()
    |> Enum.take(8)
  end

  defp musicbrainz_genres(_values), do: []

  defp first_map([value | _]) when is_map(value), do: value
  defp first_map(_values), do: %{}

  defp fetch_open_library(query) do
    query_string =
      URI.encode_query(%{
        "fields" => @open_library_fields,
        "limit" => Integer.to_string(@result_limit),
        "q" => query
      })

    url = "https://openlibrary.org/search.json?" <> query_string
    headers = [{"accept", "application/json"}, {"user-agent", provider_user_agent()}]

    case HTTP.get(url, headers,
           pool: :default,
           public_only: true,
           public_only: true,
           recv_timeout: 5_000,
           adapter: [max_body: @max_response_bytes]
         ) do
      {:ok, %{status: 200, body: body}} when is_binary(body) ->
        decode_open_library(body, query)

      {:ok, %{status: status}} when status in [408, 425, 429, 500, 502, 503, 504] ->
        Logger.info("Open Library catalog search deferred after HTTP #{status}")
        {:error, :provider_unavailable}

      {:ok, %{status: status}} ->
        Logger.warning("Open Library catalog search returned HTTP #{status}")
        {:error, :provider_unavailable}

      {:error, reason} ->
        Logger.info("Open Library catalog search failed: #{inspect(reason)}")
        {:error, :provider_unavailable}
    end
  end

  defp decode_open_library(body, query) when byte_size(body) <= @max_response_bytes do
    case Jason.decode(body) do
      {:ok, %{"docs" => docs}} when is_list(docs) ->
        {:ok,
         docs |> Enum.take(@result_limit) |> Enum.flat_map(&open_library_candidate(&1, query))}

      _ ->
        Logger.warning("Open Library catalog search returned malformed JSON")
        {:error, :provider_unavailable}
    end
  end

  defp decode_open_library(_body, _query) do
    Logger.warning("Open Library catalog search exceeded the response size limit")
    {:error, :provider_unavailable}
  end

  defp open_library_candidate(doc, query) when is_map(doc) do
    isbn_query = if valid_isbn?(query), do: query
    edition = preferred_edition(doc, isbn_query)

    with true <- is_nil(isbn_query) or catalog_has_isbn?(doc, isbn_query),
         {provider_id, source_url} <- source_identity(edition, doc),
         title when title != "" <- candidate_title(edition, doc) do
      authors = safe_strings(doc["author_name"], 3, 100)
      publication = publication_label(edition, doc)

      fields =
        %{}
        |> maybe_put("author", Enum.join(authors, ", "))
        |> maybe_put("edition", publication)
        |> maybe_put("isbn", preferred_isbn(edition, doc, isbn_query))
        |> maybe_put("language", preferred_language(edition, doc))

      [
        %{
          federatable: false,
          book_kind:
            if(String.starts_with?(source_url, "https://openlibrary.org/books/"),
              do: "edition",
              else: "work"
            ),
          id: "open_library:" <> provider_id,
          provider: "open_library",
          provider_label: "Open Library",
          source_url: source_url,
          subtitle:
            Enum.join(Enum.reject([Enum.join(authors, ", "), publication], &(&1 == "")), " | "),
          title: title,
          fields: fields
        }
      ]
    else
      _ -> []
    end
  end

  defp open_library_candidate(_doc, _query), do: []

  defp connected_bookwyrm_candidates(query) do
    items =
      %{"family" => "catalog", "category" => "book", "q" => query, "limit" => "8"}
      |> NativeDiscovery.search()
      |> Map.get(:items, [])

    # Provider HTML labels every result Book, so retain the stored concrete
    # type without an object/cache lookup for each returned candidate.
    book_kinds =
      items
      |> Enum.map(&discovery_value(&1, :url))
      |> BookShelfEntry.federatable_book_kinds()

    Enum.flat_map(items, &bookwyrm_candidate(&1, book_kinds))
  rescue
    _ -> []
  catch
    _, _ -> []
  end

  defp connected_neodb_candidates(query, category, remote_category) do
    result =
      %{
        "family" => "catalog",
        "category" => remote_category,
        "q" => query,
        "limit" => Integer.to_string(@result_limit)
      }
      |> NativeDiscovery.search()

    candidates =
      result
      |> Map.get(:items, [])
      |> Enum.flat_map(&neodb_candidate(&1, category))
      |> Enum.take(@result_limit)

    # Discovery preserves provider failures alongside any useful results.
    # An empty item list alone cannot distinguish no matches from an outage.
    if candidates == [] and unavailable_neodb_provider?(result) do
      Logger.warning("Connected NeoDB catalog search has an unavailable provider")
      {:error, :provider_unavailable}
    else
      {:ok, candidates}
    end
  rescue
    error ->
      # A failed lookup is not proof that the catalog has no matching works.
      # Log only the failure class, not provider payloads or user searches.
      Logger.warning("Connected NeoDB catalog search failed: #{inspect(error.__struct__)}")
      {:error, :provider_unavailable}
  catch
    kind, _reason ->
      Logger.warning("Connected NeoDB catalog search failed: #{kind}")
      {:error, :provider_unavailable}
  end

  defp unavailable_neodb_provider?(result) do
    result
    |> Map.get(:providers, [])
    |> Enum.any?(fn provider ->
      discovery_value(provider, :type) == "neodb" and
        discovery_value(provider, :status) != "ready"
    end)
  end

  defp neodb_candidate(item, category) when is_map(item) do
    id = discovery_value(item, :id)
    title = bounded_string(discovery_value(item, :title), 300)
    source_url = discovery_value(item, :url)
    source_host = bounded_string(discovery_value(item, :source_host), 255)
    year = bounded_string(discovery_value(item, :year), 20)

    credits = neodb_credit_names(discovery_value(item, :credits))

    if is_binary(id) and String.starts_with?(id, "neodb:") and title != "" and
         valid_http_url?(source_url) do
      [
        %{
          federatable: true,
          fields: %{"category" => category},
          id: id,
          provider: "neodb",
          provider_label: if(source_host == "", do: "NeoDB", else: "NeoDB at " <> source_host),
          reference_url: source_url,
          source_url: source_url,
          subtitle: Enum.join(Enum.reject([Enum.join(credits, ", "), year], &(&1 == "")), " | "),
          title: title
        }
      ]
    else
      []
    end
  end

  defp neodb_candidate(_item, _category), do: []

  defp culture_category(nil), do: {:ok, "movie"}

  defp culture_category(category) when is_binary(category) do
    case Map.fetch(@culture_categories, category) do
      {:ok, remote_category} -> {:ok, remote_category}
      :error -> {:error, :invalid_category}
    end
  end

  defp culture_category(_category), do: {:error, :invalid_category}

  defp bookwyrm_candidate(item, book_kinds) when is_map(item) do
    id = discovery_value(item, :id)
    title = bounded_string(discovery_value(item, :title), 300)
    source_url = discovery_value(item, :url)
    source_host = bounded_string(discovery_value(item, :source_host), 255)
    credits = discovery_value(item, :credits)

    authors = bookwyrm_author_names(credits)

    year = bounded_string(discovery_value(item, :year), 20)

    book_kind =
      if valid_http_url?(source_url),
        do: Map.get(book_kinds, String.trim(source_url))

    if is_binary(id) and title != "" and is_binary(book_kind) do
      fields =
        %{}
        |> maybe_put("author", Enum.join(authors, ", "))
        |> maybe_put("edition", year)
        |> maybe_put("series", series_name(discovery_value(item, :series)))
        |> maybe_put("series_number", series_number(discovery_value(item, :seriesNumber)))

      [
        %{
          federatable: true,
          book_kind: book_kind,
          fields: fields,
          id: id,
          provider: "bookwyrm",
          provider_label:
            if(source_host == "", do: "BookWyrm", else: "BookWyrm at " <> source_host),
          reference_url: source_url,
          source_url: source_url,
          subtitle: Enum.join(Enum.reject([Enum.join(authors, ", "), year], &(&1 == "")), " | "),
          title: title
        }
      ]
    else
      []
    end
  end

  defp bookwyrm_candidate(_item, _book_kinds), do: []

  defp neodb_credit_names(values) when is_list(values) do
    values
    |> Enum.flat_map(&credit_names/1)
    |> Enum.uniq()
    |> Enum.take(4)
  end

  defp neodb_credit_names(_values), do: []

  defp bookwyrm_author_names(values) when is_list(values) do
    values
    |> Enum.filter(&(discovery_value(&1, :role) == "author"))
    |> Enum.flat_map(&credit_names/1)
    |> Enum.take(4)
  end

  defp bookwyrm_author_names(_values), do: []

  defp credit_names(credit) do
    case bounded_string(discovery_value(credit, :name), 100) do
      "" -> []
      name -> [name]
    end
  end

  defp series_name(value) when is_binary(value), do: bounded_string(value, 160)

  defp series_name(%{} = value) do
    [Map.get(value, "name"), Map.get(value, "title"), Map.get(value, "label")]
    |> Enum.find_value(&series_name/1)
  end

  defp series_name(values) when is_list(values) do
    values
    |> Enum.map(&series_name/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Enum.join(", ")
    |> bounded_string(160)
  end

  defp series_name(_value), do: nil

  defp series_number(value) when is_integer(value), do: Integer.to_string(value)

  defp series_number(value) when is_float(value),
    do: value |> :erlang.float_to_binary(decimals: 3) |> bounded_string(80)

  defp series_number(value) when is_binary(value), do: bounded_string(value, 80)
  defp series_number(_value), do: nil

  defp merge_book_candidates(bookwyrm_candidates, metadata_candidates) do
    (bookwyrm_candidates ++ metadata_candidates)
    |> Enum.uniq_by(& &1.source_url)
    |> Enum.take(@result_limit)
  end

  defp discovery_value(map, key) when is_map(map),
    do: Map.get(map, key) || Map.get(map, Atom.to_string(key))

  defp valid_http_url?(value) when is_binary(value) do
    case URI.parse(value) do
      %URI{scheme: scheme, host: host}
      when scheme in ["http", "https"] and is_binary(host) ->
        true

      _ ->
        false
    end
  end

  defp valid_http_url?(_value), do: false

  # Search returns a work and its preferred edition, which may not be the ISBN
  # the reader entered. Use the matching edition or keep the work link instead.
  defp preferred_edition(%{"editions" => %{"docs" => editions}}, isbn)
       when is_list(editions) and is_binary(isbn) do
    Enum.find(editions, fn edition ->
      is_map(edition) and isbn_in?(edition["isbn"], isbn)
    end) || %{}
  end

  defp preferred_edition(%{"editions" => %{"docs" => [edition | _]}}, nil)
       when is_map(edition),
       do: edition

  defp preferred_edition(_doc, _isbn), do: %{}

  defp catalog_has_isbn?(doc, isbn) do
    isbn_in?(doc["isbn"], isbn) or
      case doc["editions"] do
        %{"docs" => editions} when is_list(editions) ->
          Enum.any?(editions, fn edition ->
            is_map(edition) and isbn_in?(edition["isbn"], isbn)
          end)

        _ ->
          false
      end
  end

  defp isbn_in?(values, isbn) when is_list(values),
    do: Enum.any?(values, &isbn_in?(&1, isbn))

  defp isbn_in?(value, isbn) when is_binary(value), do: normalize_isbn(value) == isbn
  defp isbn_in?(_value, _isbn), do: false

  defp source_identity(edition, doc) do
    case open_library_id(edition["key"], "books", "M") do
      nil ->
        case open_library_id(doc["key"], "works", "W") do
          nil -> nil
          id -> {id, "https://openlibrary.org/works/" <> id}
        end

      id ->
        {id, "https://openlibrary.org/books/" <> id}
    end
  end

  defp open_library_id(value, collection, suffix) when is_binary(value) do
    id = String.replace_prefix(value, "/#{collection}/", "")

    if Regex.match?(Regex.compile!("^OL[0-9]+#{suffix}$"), id), do: id
  end

  defp open_library_id(_value, _collection, _suffix), do: nil

  defp candidate_title(edition, doc) do
    edition["title"]
    |> bounded_string(300)
    |> fallback_string(bounded_string(doc["title"], 300))
  end

  defp publication_label(edition, doc) do
    edition["publish_date"]
    |> first_string(60)
    |> fallback_string(year_string(doc["first_publish_year"]))
  end

  defp preferred_isbn(_edition, _doc, isbn) when is_binary(isbn), do: isbn

  defp preferred_isbn(edition, doc, nil) do
    (safe_strings(edition["isbn"], 20, 32) ++ safe_strings(doc["isbn"], 20, 32))
    |> Enum.map(&normalize_isbn/1)
    |> Enum.find(&valid_isbn?/1)
  end

  @doc "Checks the digits and checksum of an ISBN-10 or ISBN-13."
  @spec valid_isbn?(term()) :: boolean()
  def valid_isbn?(isbn), do: Pleroma.ISBN.valid?(isbn)

  defp preferred_language(edition, doc) do
    code =
      edition["language"]
      |> first_string(12)
      |> fallback_string(first_string(doc["language"], 12))

    Map.get(@language_names, code, code)
  end

  defp provider_user_agent do
    contact = Config.get([:instance, :email])

    contact =
      if is_binary(contact) and contact != "", do: contact, else: Pleroma.Web.Endpoint.url()

    "#{Pleroma.Application.named_version()} (#{contact})"
  end

  defp safe_strings(values, count, length) when is_list(values) do
    values
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&bounded_string(&1, length))
    |> Enum.reject(&(&1 == ""))
    |> Enum.take(count)
  end

  defp safe_strings(_values, _count, _length), do: []

  defp first_string(values, length) when is_list(values) do
    values |> Enum.find(&is_binary/1) |> bounded_string(length)
  end

  defp first_string(value, length), do: bounded_string(value, length)

  defp bounded_string(value, length) when is_binary(value) do
    # Provider text can become part of a published JSONB object after a user
    # selects a catalog candidate. PostgreSQL cannot store U+0000 in JSONB.
    if String.valid?(value) and :binary.match(value, <<0>>) == :nomatch do
      value |> String.trim() |> String.slice(0, length)
    else
      ""
    end
  end

  defp bounded_string(_value, _length), do: ""

  defp fallback_string("", fallback), do: fallback
  defp fallback_string(value, _fallback), do: value

  defp year_string(value) when is_integer(value) and value >= 0 and value <= 9999,
    do: Integer.to_string(value)

  defp year_string(_value), do: ""

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, _key, ""), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)
end

# end of lib/pleroma/web/activity_pub/native_catalog.ex
