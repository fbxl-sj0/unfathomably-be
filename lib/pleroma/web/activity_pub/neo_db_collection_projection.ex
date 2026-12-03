# Project: Unfathomably
# File: neo_db_collection_projection.ex
# Purpose: Project received cultural collections into ordered, actionable items.
# Responsibilities: Batched cache page chains, typed aliases and honest limits.
# This file does not fetch peers, edit signed objects or publish shelf activity.

defmodule Pleroma.Web.ActivityPub.NeoDBCollectionProjection do
  @moduledoc """
  A bounded read-only view of received NeoDB collections.

  Membership completeness and metadata availability are different facts. Keep
  valid unresolved references in order, including references to private cached
  objects, without revealing whether a private object was found. A collection
  with no received members is not necessarily an empty collection.
  """

  import Ecto.Query

  alias Pleroma.NeoDBMetadataText
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.MediaProxy

  @public "https://www.w3.org/ns/activitystreams#Public"
  @maximum_collections 20
  @maximum_members 40
  # Four received pages bound both SQL batches and cyclic/empty page chains.
  @maximum_pages 4
  @catalog_types ~w(Album Book Edition Game Movie Performance PerformanceProduction
    Podcast PodcastEpisode Series TVEpisode TVSeason TVShow Work)
  @collection_types ~w(Collection OrderedCollection Shelf)
  @page_types ~w(CollectionPage OrderedCollectionPage)

  @doc """
  Loads collection roots, at most four batches of received pages, and one
  catalogue batch. Explicit user resolution, not page rendering, owns remote
  fetching. Returned maps are keyed by the enclosing post's ID.
  """
  @spec load(list()) :: map()
  def load(rows) when is_list(rows) do
    descriptors = rows |> Enum.take(@maximum_collections) |> Enum.flat_map(&descriptor/1)

    roots =
      descriptors
      |> Enum.reject(&inline_members?(&1.collection))
      |> Enum.map(& &1.url)
      |> cached_objects()

    descriptors = Enum.map(descriptors, &select_root(&1, roots))

    pages = load_pages(descriptors)

    snapshots = Enum.map(descriptors, &snapshot(&1, pages))

    catalog =
      snapshots
      |> Enum.flat_map(fn snapshot -> Enum.flat_map(snapshot.members, &aliases/1) end)
      |> cached_objects()

    Map.new(snapshots, fn snapshot ->
      items = Enum.map(snapshot.members, &member(&1, catalog))

      {snapshot.id,
       %{
         "collection_items" => items,
         "collection_items_complete" => snapshot.complete,
         "collection_items_truncated" => snapshot.truncated,
         "collection_pending_items" => Enum.count(items, &(!&1["resolved"]))
       }}
    end)
  end

  def load(_rows), do: %{}

  @doc "Normalize only NeoDB's leading catalogue alias, preserving the origin."
  @spec canonical_catalog_url(term()) :: String.t() | nil
  def canonical_catalog_url(value) do
    with url when is_binary(url) <- web_url(value) do
      case URI.parse(url) do
        %URI{path: "/~neodb~/" <> rest} = uri when rest != "" ->
          URI.to_string(%{uri | path: "/" <> rest})

        _uri ->
          url
      end
    end
  end

  defp descriptor({_activity, %{data: %{} = data}}) do
    collection =
      data["relatedWith"]
      |> List.wrap()
      |> Enum.take(@maximum_members)
      |> Enum.find(fn item ->
        is_map(item) and Enum.any?(types(item), &(&1 in @collection_types)) and
          is_binary(web_url(item["id"] || item["href"])) and
          is_binary(web_url(item["attributedTo"]))
      end)

    if public?(data) and is_map(collection) and inherited_public?(collection) do
      [
        %{
          id: data["id"],
          url: web_url(collection["id"] || collection["href"]),
          actor: web_url(collection["attributedTo"]),
          collection: collection
        }
      ]
    else
      []
    end
  end

  defp descriptor(_row), do: []

  defp select_root(descriptor, roots) do
    root = roots[descriptor.url]

    if not inline_members?(descriptor.collection) and is_map(root) and public?(root) and
         Enum.any?(types(root), &(&1 in @collection_types)) and
         web_url(root["attributedTo"]) == descriptor.actor do
      %{descriptor | collection: root}
    else
      descriptor
    end
  end

  defp snapshot(descriptor, pages) do
    root = descriptor.collection
    inline? = inline_members?(root)
    source = if inline?, do: root, else: page_for(root["first"], descriptor, pages)

    received =
      collect_pages(
        source,
        descriptor,
        pages,
        @maximum_pages + if(inline?, do: 1, else: 0),
        MapSet.new(),
        %{members: [], count: 0, complete: true, truncated: false}
      )

    complete =
      received.complete and not received.truncated and
        complete_count?(root["totalItems"], received.count)

    %{
      id: descriptor.id,
      members: received.members,
      complete: complete,
      truncated: received.truncated
    }
  end

  # Each depth is one shared cache query, not one query per collection. Missing
  # pages are remembered too, so a cyclic link cannot repeat a failed lookup.
  # Rendering never turns a next link into a request to a remote server.
  defp load_pages(descriptors) do
    frontier =
      Enum.map(descriptors, fn descriptor ->
        root = descriptor.collection
        reference = if inline_members?(root), do: root["next"], else: root["first"]
        {descriptor, reference}
      end)

    load_page_batches(frontier, %{}, MapSet.new(), @maximum_pages)
  end

  defp load_page_batches(_frontier, pages, _looked_up, 0), do: pages
  defp load_page_batches([], pages, _looked_up, _remaining), do: pages

  defp load_page_batches(frontier, pages, looked_up, remaining) do
    urls =
      Enum.flat_map(frontier, fn {descriptor, reference} ->
        url = if not embedded_page?(reference), do: web_url(reference)

        if is_binary(url) and same_origin?(url, descriptor.url) and
             not MapSet.member?(looked_up, url),
           do: [url],
           else: []
      end)

    pages = Map.merge(pages, cached_objects(urls))
    looked_up = Enum.reduce(urls, looked_up, &MapSet.put(&2, &1))

    next =
      Enum.flat_map(frontier, fn {descriptor, reference} ->
        case page_for(reference, descriptor, pages) do
          %{"next" => next} when next not in [nil, "", []] -> [{descriptor, next}]
          _page -> []
        end
      end)

    load_page_batches(next, pages, looked_up, remaining - 1)
  end

  defp collect_pages(_page, _descriptor, _pages, 0, _seen, received),
    do: %{received | complete: false, truncated: true}

  defp collect_pages(nil, _descriptor, _pages, _remaining, _seen, received),
    do: %{received | complete: false}

  defp collect_pages(page, descriptor, pages, remaining, seen, received) do
    identity = web_url(page["id"]) || page
    entries = item_list(page)

    if MapSet.member?(seen, identity) or not is_list(entries) do
      %{received | complete: false}
    else
      capacity = @maximum_members - received.count
      bounded = Enum.take(entries, capacity)
      members = Enum.flat_map(bounded, &member_reference/1)

      received = %{
        members: received.members ++ members,
        count: received.count + length(bounded),
        complete: received.complete and length(members) == length(bounded),
        truncated: length(entries) > capacity
      }

      cond do
        received.truncated ->
          %{received | complete: false}

        page["next"] in [nil, "", []] ->
          received

        received.count == @maximum_members ->
          %{received | complete: false, truncated: true}

        true ->
          collect_pages(
            page_for(page["next"], descriptor, pages),
            descriptor,
            pages,
            remaining - 1,
            MapSet.put(seen, identity),
            received
          )
      end
    end
  end

  # Embedded pages inherit the root's public delivery. Separately cached pages
  # need public addressing, the same origin and an exact partOf link. Cache
  # presence, a matching software name, or a next link grants no authority.
  defp page_for(reference, descriptor, pages) do
    if embedded_page?(reference) do
      id = web_url(reference["id"])

      if inherited_public?(reference) and valid_page?(reference, descriptor, false) and
           (is_nil(reference["id"]) or
              (is_binary(id) and same_origin?(id, descriptor.url))),
         do: reference
    else
      url = web_url(reference)
      page = pages[url]

      if is_binary(url) and is_map(page) and public?(page) and
           same_origin?(url, descriptor.url) and valid_page?(page, descriptor, true),
         do: page
    end
  end

  defp embedded_page?(%{} = page), do: Enum.any?(types(page), &(&1 in @page_types))
  defp embedded_page?(_reference), do: false

  defp valid_page?(page, descriptor, cached?) do
    part_of = web_url(page["partOf"])
    owner = web_url(page["attributedTo"])

    Enum.any?(types(page), &(&1 in @page_types)) and
      (part_of == descriptor.url or (not cached? and is_nil(part_of))) and
      (owner == descriptor.actor or is_nil(owner))
  end

  defp inline_members?(collection) do
    case item_list(collection) do
      [] -> collection["first"] in [nil, "", []]
      entries when is_list(entries) -> true
      _entries -> false
    end
  end

  defp item_list(%{"orderedItems" => entries}) when is_list(entries), do: entries
  defp item_list(%{"items" => entries}) when is_list(entries), do: entries
  defp item_list(_collection), do: nil

  defp member_reference(%{"withRegardTo" => value}) when is_binary(value),
    do: member_reference(value)

  defp member_reference(value) when is_binary(value) do
    case web_url(value) do
      nil -> []
      url -> [url]
    end
  end

  defp member_reference(_value), do: []

  defp member(url, catalog) do
    candidates =
      url
      |> aliases()
      |> Enum.map(&catalog[&1])
      |> Enum.filter(fn data ->
        is_map(data) and is_binary(catalog_type(data)) and catalogue_public?(data)
      end)

    # Conflicting typed aliases must not turn a film into a book. Keep the
    # reference unresolved until an unambiguous catalogue document is received.
    data = if length(Enum.uniq_by(candidates, &catalog_type/1)) == 1, do: List.first(candidates)
    title = if data, do: display_text(data, ["name", "title", "display_title", "localized_title"])
    resolved = is_binary(title)

    %{
      "url" => url,
      "catalog_url" => canonical_catalog_url(url),
      "catalog_type" => if(resolved, do: catalog_type(data)),
      "title" => title,
      "cover_url" => if(resolved, do: cover_url(data)),
      "resolved" => resolved
    }
  end

  defp catalog_type(data), do: Enum.find(types(data), &(&1 in @catalog_types))

  defp display_text(data, keys) do
    case NeoDBMetadataText.first(data, keys) do
      value when is_binary(value) ->
        value |> Pleroma.HTML.strip_non_content() |> String.trim() |> String.slice(0, 300)

      _value ->
        nil
    end
    |> empty_to_nil()
  end

  defp empty_to_nil(""), do: nil
  defp empty_to_nil(value), do: value

  defp cover_url(data) do
    case web_url(data["cover_image_url"] || data["image"]) do
      nil -> nil
      url -> MediaProxy.browser_url(url)
    end
  end

  defp aliases(value) do
    canonical = canonical_catalog_url(value)

    alternate =
      if is_binary(canonical) do
        uri = URI.parse(canonical)

        if is_binary(uri.path) and
             Regex.match?(
               ~r{^/(?:edition|book|movie|tv|tvshow|tvseason|tvepisode|album|game|podcast|performance)/},
               uri.path
             ) do
          URI.to_string(%{uri | path: "/~neodb~/" <> String.trim_leading(uri.path, "/")})
        end
      end

    [value, canonical, alternate] |> Enum.reject(&is_nil/1) |> Enum.uniq()
  end

  defp cached_objects(urls) do
    urls = urls |> Enum.reject(&is_nil/1) |> Enum.uniq()

    if urls == [] do
      %{}
    else
      Object
      |> where([object], fragment("?->>'id'", object.data) in ^urls)
      |> select([object], object.data)
      |> Repo.all(timeout: 10_000)
      |> Map.new(&{&1["id"], &1})
    end
  end

  defp complete_count?(nil, _length), do: true
  defp complete_count?(value, length) when is_integer(value), do: value == length

  defp complete_count?(value, length) when is_binary(value) and byte_size(value) <= 20 do
    case Integer.parse(value) do
      {integer, ""} -> integer == length
      _value -> false
    end
  end

  defp complete_count?(_value, _length), do: false

  defp public?(data) do
    Enum.any?(["to", "cc"], &(@public in List.wrap(data[&1])))
  end

  # Stock catalogue documents commonly omit delivery fields. This exception is
  # only for typed bibliographic/cultural metadata, never posts or collections.
  # An explicit private audience must remain indistinguishable from a miss.
  defp catalogue_public?(data) do
    public?(data) or Enum.all?(~w[to cc bto bcc audience], &(data[&1] in [nil, []]))
  end

  defp inherited_public?(data) do
    public?(data) or Enum.all?(~w[to cc bto bcc audience], &(data[&1] in [nil, [], ""]))
  end

  defp types(%{"type" => value}) do
    value |> List.wrap() |> Enum.take(8) |> Enum.filter(&is_binary/1)
  end

  defp types(_data), do: []

  defp same_origin?(left, right) do
    first = URI.parse(left)
    second = URI.parse(right)
    {first.scheme, first.host, first.port} == {second.scheme, second.host, second.port}
  end

  defp web_url(%{"id" => value}), do: web_url(value)
  defp web_url(%{"href" => value}), do: web_url(value)
  defp web_url(%{"url" => value}), do: web_url(value)

  defp web_url(value) when is_binary(value) and byte_size(value) <= 2_048 do
    value = String.trim(value)

    with false <- Regex.match?(~r/[\x00-\x20\x7f]/, value),
         %URI{scheme: scheme, host: host, userinfo: nil} <- URI.parse(value),
         true <- scheme in ["http", "https"] and is_binary(host) and host != "" do
      value
    else
      _value -> nil
    end
  rescue
    URI.Error -> nil
  end

  defp web_url(_value), do: nil
end

# end of neo_db_collection_projection.ex
