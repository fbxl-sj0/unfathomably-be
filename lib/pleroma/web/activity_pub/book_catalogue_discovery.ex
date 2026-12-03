# Unfathomably BE: book_catalogue_discovery.ex
# Serve a bounded, local-only catalogue of public authors, works and editions.
# This module owns discovery and editor DTOs, not fetching or catalogue writes.

defmodule Pleroma.Web.ActivityPub.BookCatalogueDiscovery do
  import Ecto.Query

  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.BookCatalogue
  alias Pleroma.Web.ActivityPub.CatalogueVisibility

  @public "https://www.w3.org/ns/activitystreams#Public"
  @types %{"author" => "Author", "work" => "Work", "edition" => "Edition"}
  # One extra row determines pagination without counting the entire catalogue.
  @page_size 16
  # Scan at most four pages, with one lookahead row. Exclusions must advance
  # the cursor even when the entire bounded window contains blocked records.
  @scan_size @page_size * 4

  def search(params, %User{id: id} = user) when is_binary(id) do
    with {:ok, kind} <- kind(params["kind"]),
         {:ok, query} <- search_text(params["q"]),
         {:ok, before_id} <- cursor(params["before"]),
         {:ok, work} <- work_filter(params["work"], kind),
         true <- params["owned"] in [nil, "0", "1"],
         %User{is_active: true} = current <- Repo.get(User, user.id),
         :ok <- visible_work(work, current) do
      candidates =
        Object
        |> where([object], fragment("? @> ?", object.data, ^%{"type" => @types[kind]}))
        |> public_only()
        |> editions_of(work)
        |> search_title(query)
        |> before_cursor(before_id)
        |> owned_only(params["owned"], current)
        |> order_by([object], desc: object.id)
        |> limit(@scan_size + 1)
        |> Repo.all()

      window = Enum.take(candidates, @scan_size)
      context = CatalogueVisibility.prepare(current, window)
      visible = Enum.filter(window, &CatalogueVisibility.visible?(&1, context))
      page = Enum.take(visible, @page_size)
      more_visible = length(visible) > @page_size
      has_more = more_visible or length(candidates) > @scan_size
      frontier = if more_visible, do: List.last(page), else: List.last(window)

      {:ok,
       %{
         items: Enum.map(page, &render(&1, current, kind, context)),
         has_more: has_more,
         next_before: if(has_more, do: to_string(frontier.id), else: nil)
       }}
    else
      nil -> {:error, "An authenticated reader is required."}
      %User{} -> {:error, "An authenticated reader is required."}
      _ -> {:error, "Invalid book catalogue filters."}
    end
  end

  def search(_, _), do: {:error, "An authenticated reader is required."}

  defp kind(nil), do: {:ok, "work"}
  defp kind(value) when is_map_key(@types, value), do: {:ok, value}
  defp kind(_), do: :error

  # A work selector is a cached bibliographic identity, never a fetch target.
  # Validate its visibility before listing editions so private/blocked parents
  # cannot become a side channel through otherwise public edition records.
  defp work_filter(nil, _kind), do: {:ok, nil}

  defp work_filter(value, "edition") when is_binary(value) and byte_size(value) <= 2048 do
    case URI.new(value) do
      {:ok, %URI{scheme: scheme, host: host, userinfo: nil, fragment: nil}}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        {:ok, value}

      _ ->
        :error
    end
  end

  defp work_filter(_, _), do: :error
  defp visible_work(nil, _user), do: :ok

  defp visible_work(id, user) do
    parent =
      Object
      |> where([object], fragment("? @> ?", object.data, ^%{"id" => id, "type" => "Work"}))
      |> public_only()
      |> Repo.one()

    case parent do
      %Object{} ->
        context = CatalogueVisibility.prepare(user, [parent])
        if CatalogueVisibility.visible?(parent, context), do: :ok, else: :error

      _ ->
        :error
    end
  end

  defp editions_of(query, nil), do: query

  defp editions_of(query, id) do
    where(
      query,
      [object],
      fragment(
        "? @> ? OR ? @> ?",
        object.data,
        ^%{"work" => id},
        object.data,
        ^%{"work" => %{"id" => id}}
      )
    )
  end

  defp search_text(nil), do: {:ok, ""}

  defp search_text(value) when is_binary(value) and byte_size(value) <= 800 do
    # PostgreSQL text cannot contain NUL, and malformed UTF-8 must not reach
    # either String trimming or a database parameter.
    if String.valid?(value) and not String.contains?(value, <<0>>) and String.length(value) <= 200,
      do: {:ok, String.trim(value)},
      else: :error
  end

  defp search_text(_), do: :error
  defp cursor(nil), do: {:ok, nil}

  defp cursor(value) when is_binary(value) and byte_size(value) <= 19 do
    case Integer.parse(value) do
      {id, ""} when id > 0 and id <= 9_223_372_036_854_775_807 -> {:ok, id}
      _ -> :error
    end
  end

  defp cursor(_), do: :error

  # Bibliographic objects may be unaddressed public resources. A private or
  # malformed audience must not be confused with that unaddressed case.
  defp public_only(query) do
    where(
      query,
      [object],
      fragment("?->'to' @> ? OR ?->'cc' @> ?", object.data, ^[@public], object.data, ^[@public]) or
        fragment(
          "coalesce(?->'to', '[]'::jsonb) IN ('[]'::jsonb, 'null'::jsonb) AND coalesce(?->'cc', '[]'::jsonb) IN ('[]'::jsonb, 'null'::jsonb) AND coalesce(?->'bto', '[]'::jsonb) IN ('[]'::jsonb, 'null'::jsonb) AND coalesce(?->'bcc', '[]'::jsonb) IN ('[]'::jsonb, 'null'::jsonb) AND coalesce(?->'audience', '[]'::jsonb) IN ('[]'::jsonb, 'null'::jsonb)",
          object.data,
          object.data,
          object.data,
          object.data,
          object.data
        )
    )
  end

  defp search_title(query, ""), do: query

  defp search_title(query, text) do
    literal =
      text
      |> String.replace("\\", "\\\\")
      |> String.replace("%", "\\%")
      |> String.replace("_", "\\_")

    pattern = "%" <> literal <> "%"

    where(
      query,
      [object],
      fragment(
        "coalesce(?->>'title', ?->>'name', '') ILIKE ?",
        object.data,
        object.data,
        ^pattern
      )
    )
  end

  defp before_cursor(query, nil), do: query
  defp before_cursor(query, id), do: where(query, [object], object.id < ^id)
  defp owned_only(query, owned, _) when owned != "1", do: query

  defp owned_only(query, "1", user) do
    where(
      query,
      [object],
      fragment(
        "EXISTS (SELECT 1 FROM activities AS owner WHERE owner.local = true AND owner.actor = ? AND owner.data->>'type' = 'Create' AND associated_object_id(owner.data) = ?->>'id')",
        ^user.ap_id,
        object.data
      )
    )
  end

  defp render(%Object{data: data}, user, kind, context) do
    activity = Map.get(context.creators, data["id"])

    editable =
      match?(%{local: true, actor: actor} when actor == user.ap_id, activity) and
        user.local == true and user.is_active == true and BookCatalogue.catalogue_object?(data)

    authors =
      data["authors"]
      |> List.wrap()
      |> Enum.take(8)
      |> Enum.flat_map(&CatalogueVisibility.reference(&1, "Author", context))

    work = data["work"] |> CatalogueVisibility.reference("Work", context) |> List.first()

    # An editor must see every reference before replacing the author list.
    # Do not grant editability after hiding private or uncached co-authors.
    editable =
      editable and length(List.wrap(data["authors"])) <= 8 and
        length(authors) == length(List.wrap(data["authors"]))

    %{
      id: data["id"],
      kind: kind,
      title: text(data["title"]) || text(data["name"]) || "Untitled",
      description: original_description(data),
      cover_url: image_url(data["cover"]) || image_url(data["image"]),
      activity_id: if(editable, do: activity.id, else: nil),
      can_edit: editable,
      revision: data["updated"] || data["published"],
      last_edited_by: CatalogueVisibility.actor_reference(data["lastEditedBy"], context),
      authors: authors,
      work: work,
      fields: %{
        author_uri: authors |> List.first() |> reference_id(),
        work: if(kind == "edition", do: reference_id(work), else: nil),
        subtitle: data["subtitle"],
        language: data["languages"] |> List.wrap() |> List.first(),
        series: data["series"],
        series_number: data["seriesNumber"],
        published_at: data[if(kind == "work", do: "firstPublishedDate", else: "publishedDate")],
        isbn: data["isbn13"] || data["isbn10"],
        bnf_id: data["bnfId"],
        librarything_key: data["librarythingKey"],
        viaf: viaf_id(data["viaf"]),
        pages: data["pages"],
        publisher: data["publishers"] |> List.wrap() |> List.first(),
        format: data["physicalFormat"]
      }
    }
  end

  defp original_description(data) do
    case data["source"] do
      %{"content" => value} when is_binary(value) -> value
      _ -> Pleroma.HTML.strip_non_content(text(data["description"]) || text(data["bio"]) || "")
    end
  end

  defp image_url(%{"url" => url}) when is_binary(url) and byte_size(url) <= 2048 do
    case URI.new(url) do
      {:ok, %URI{scheme: scheme, host: host, userinfo: nil}}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        Pleroma.Web.MediaProxy.url(url)

      _ ->
        nil
    end
  end

  defp image_url(_), do: nil
  defp reference_id(%{id: id}), do: id
  defp reference_id(_), do: nil

  defp viaf_id(value) when is_binary(value) and byte_size(value) <= 20 do
    if Regex.match?(~r/\A[0-9]{1,20}\z/, value), do: value, else: nil
  end

  defp viaf_id(value) when is_integer(value) and value > 0 do
    identifier = to_string(value)
    if byte_size(identifier) <= 20, do: identifier, else: nil
  end

  defp viaf_id(_), do: nil

  defp text(value) when is_binary(value), do: value
  defp text(_), do: nil
end

# end of book_catalogue_discovery.ex
