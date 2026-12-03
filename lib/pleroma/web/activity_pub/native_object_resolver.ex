# Unfathomably native object resolver
# ------------------------------------
#
# File: native_object_resolver.ex
#
# Purpose:
#   Resolve one user-supplied ActivityPub object URL for the Worlds interface.
#
# Responsibilities:
#   - accept only bounded HTTP(S) object URLs
#   - use the ordinary contained, MRF-filtered object fetch pipeline
#   - return an existing visible status when the object has a Create activity
#   - project public source-only native resources into bounded display metadata
#
# This file intentionally does not search remote directories, follow actors,
# create synthetic social activity, or federate fetched resource documents.

defmodule Pleroma.Web.ActivityPub.NativeObjectResolver do
  require Pleroma.Constants

  alias Pleroma.Activity
  alias Pleroma.HTML
  alias Pleroma.HTTP.RemoteDocument, as: HTTP
  alias Pleroma.Object
  alias Pleroma.Object.Fetcher
  alias Pleroma.ObjectUrlAlias
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.MRF
  alias Pleroma.Web.ActivityPub.ObjectValidator
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.Federation.Platform

  @max_url_length 2_048
  @max_title_length 180
  @max_summary_length 800
  @max_field_length 500
  @max_fields 48
  @max_list_items 16
  @max_anonymous_resource_bytes 2_097_152
  @anonymous_resource_timeout 10_000

  @native_families ~w[
    audio
    books
    bookmarks
    coordination
    culture
    development
    events
    games
    groups
    longform
    marketplace
    models
    photo
    publishing
    routes
    video
  ]

  @doc """
  Resolves one exact native object URL.

  Existing Create-backed objects retain the ordinary status visibility rules.
  Direct resources are returned only when their validated shape belongs to a
  known Worlds family. An unaddressed resource must also be available without
  a signed fetch, as is common for public catalog records.
  """
  @spec resolve(User.t(), term()) ::
          {:ok, {:status, Activity.t()}}
          | {:ok, {:resource, map()}}
          | {:error, :invalid_url | :not_found}
  def resolve(%User{} = user, value) do
    with {:ok, url} <- normalize_url(value) do
      resolve_url(user, url)
    end
  end

  def resolve(_user, _value), do: {:error, :invalid_url}

  defp resolve_url(user, url) do
    case Pleroma.ATProto.Bridge.resolve_url(url) do
      {:ok, %Activity{} = activity} ->
        # A bridge may hydrate a post before returning it. Apply the same
        # local visibility check used for Create-backed ActivityPub objects.
        result_for_status(user, activity)

      _ ->
        resolve_stored_url(user, url)
    end
  end

  defp resolve_stored_url(user, url) do
    # A cached presentation is not a current public grant. In particular, a
    # missed peer eviction must not undo a committed audience withdrawal or
    # actor deactivation. Aliases already resolve their current database row.
    case Object.get_by_ap_id(url) || ObjectUrlAlias.get_fresh_object(url) do
      %Object{} = object -> result_for_object(user, object)
      nil -> resolve_actor_url(user, url)
    end
  end

  defp resolve_actor_url(user, url) do
    case User.get_by_ap_id(url) do
      %User{} = actor -> result_for_actor(actor)
      nil -> resolve_uncached_url(user, url)
    end
  end

  defp result_for_status(user, activity) do
    if Visibility.visible_for_user?(activity, user) do
      {:ok, {:status, activity}}
    else
      {:error, :not_found}
    end
  end

  defp result_for_actor(%User{is_active: true} = actor) do
    data =
      actor.actor_extensions
      |> actor_extensions()
      |> Map.put("id", actor.ap_id)
      |> put_actor_field("type", actor.actor_type)
      |> put_actor_field("name", actor.name)
      |> put_actor_field("summary", actor.bio)
      |> put_manyfold_model_url(actor)

    with {:ok, identity} <- native_identity(data),
         {:ok, data, source} <- public_resource_data(data),
         {:ok, identity} <- resource_identity(identity, data, source) do
      # Actor discovery may have used a signature too. For an unaddressed
      # native resource, project only the anonymous document, never cached
      # names, biographies or attachments that it did not make public.
      data =
        if source == :anonymous,
          do: put_manyfold_model_url(data, %User{ap_id: actor.ap_id}),
          else: data

      present_resource(data, identity)
    else
      _ -> {:error, :not_found}
    end
  end

  defp result_for_actor(_actor), do: {:error, :not_found}

  defp actor_extensions(extensions) when is_map(extensions), do: extensions
  defp actor_extensions(_extensions), do: %{}

  defp put_actor_field(data, key, value) when is_binary(value) and value != "" do
    Map.put_new(data, key, value)
  end

  defp put_actor_field(data, _key, _value), do: data

  defp put_manyfold_model_url(%{"f3di:concreteType" => "3DModel"} = data, actor) do
    if safe_http_reference(data["url"]) do
      data
    else
      with %URI{host: host, scheme: scheme} = uri when scheme in ["http", "https"] <-
             URI.parse(actor.ap_id),
           true <- is_binary(host),
           public_id when is_binary(public_id) <- manyfold_public_id(data, actor),
           true <- Regex.match?(~r/\A[A-Za-z0-9_-]+\z/, public_id) do
        model_uri = %URI{scheme: scheme, host: host, port: uri.port, path: "/models/#{public_id}"}
        Map.put(data, "url", URI.to_string(model_uri))
      else
        _ -> data
      end
    end
  end

  defp put_manyfold_model_url(data, _actor), do: data

  defp manyfold_public_id(data, actor) do
    case data["preferredUsername"] do
      value when is_binary(value) and value != "" -> value
      _ -> actor.nickname |> to_string() |> String.split("@", parts: 2) |> List.first()
    end
  end

  # Fetch once, then let the ordinary object pipeline ingest the contained
  # payload without issuing another request. If a source-only resource cannot
  # become a social status, the fallback examines that same validated input.
  defp resolve_uncached_url(user, url) do
    with {:ok, prefetched_object} <- Fetcher.fetch_prefetched_remote_object_from_id(url),
         {:ok, data} <- Fetcher.prefetched_object_data(prefetched_object) do
      case Fetcher.fetch_object_from_id(url, prefetched_object: prefetched_object) do
        {:ok, %Object{} = object} ->
          remember_resolved_object(url, object, result_for_object(user, object))

        _error ->
          resolve_source_resource(url, data)
      end
    else
      _error -> {:error, :not_found}
    end
  end

  # An alias must never make a hidden object discoverable. Record it only
  # after the same visibility and resource validation used for the response.
  defp remember_resolved_object(url, object, {:ok, _} = result) do
    _ = ObjectUrlAlias.remember(url, object)
    result
  end

  defp remember_resolved_object(_url, _object, error), do: error

  defp result_for_object(user, %Object{data: %{} = data} = object) do
    if tombstone_data?(data) do
      {:error, :not_found}
    else
      with {:ok, identity} <- native_identity(data) do
        case Activity.get_create_by_object_ap_id_with_object(data["id"]) do
          %Activity{} = activity ->
            result_for_status(user, activity)

          nil ->
            resource_result(object, identity)
        end
      end
    end
  end

  defp result_for_object(_user, _object), do: {:error, :not_found}

  # A Delete may leave both the original Create and its object row in storage.
  # Discovery must honor the object's current Tombstone state, not the stale
  # Create activity that still references it.
  defp tombstone_data?(%{"type" => "Tombstone"}), do: true

  defp tombstone_data?(%{"type" => types}) when is_list(types),
    do: Enum.member?(types, "Tombstone")

  defp tombstone_data?(_data), do: false

  defp resource_result(%Object{data: data}, identity) do
    with true <- CustomObject.direct_resource?(data),
         {:ok, display_data, source} <- public_resource_data(data),
         true <- CustomObject.direct_resource?(display_data),
         {:ok, identity} <- resource_identity(identity, display_data, source),
         {:ok, display_data} <- validate_anonymous_resource(display_data, source) do
      present_resource(display_data, identity)
    else
      _error -> {:error, :not_found}
    end
  end

  defp resource_identity(identity, _data, :stored), do: {:ok, identity}
  defp resource_identity(_identity, data, :anonymous), do: native_identity(data)

  defp validate_anonymous_resource(data, :stored), do: {:ok, data}

  defp validate_anonymous_resource(data, :anonymous) do
    validate_source_data(data, data["id"])
  end

  # Some specialized systems expose a public object directly without an
  # enclosing Create activity. If ordinary status ingestion cannot represent
  # that object, retain the fetcher's containment boundary and run the same
  # validator and MRF gates before returning display-only metadata. The raw
  # object is not persisted and no synthetic social activity is created.
  defp resolve_source_resource(url, data) do
    with true <- CustomObject.discoverable?(data),
         {:ok, data, _source} <- public_resource_data(data),
         true <- CustomObject.discoverable?(data),
         {:ok, identity} <- native_identity(data),
         {:ok, data} <- validate_source_data(data, url) do
      present_resource(data, identity)
    else
      _error -> {:error, :not_found}
    end
  end

  defp validate_source_data(data, url) do
    data = put_source_validation_audience(data)

    with {:ok, data, _meta} <- ObjectValidator.validate(data, local: false, fetched_from: url) do
      MRF.filter(data)
    end
  end

  @activitystreams_public "https://www.w3.org/ns/activitystreams#Public"
  @max_series_books 8

  defp bookwyrm_series_entries(series_url) when is_binary(series_url) do
    query = """
    SELECT data
    FROM objects
    WHERE data @> jsonb_build_object('type', 'SeriesBook', 'series', $1::text)
    ORDER BY data->>'seriesNumber' NULLS LAST, data->>'id'
    LIMIT $2
    """

    case Pleroma.Repo.query(query, [series_url, @max_list_items]) do
      {:ok, %{rows: rows}} ->
        rows
        |> Enum.map(fn [entry_data] -> entry_data end)
        |> Enum.flat_map(fn entry_data ->
          case bookwyrm_series_entry(entry_data) do
            nil -> []
            entry -> [entry]
          end
        end)
        |> Enum.sort_by(&bookwyrm_series_position_key/1)
        |> Enum.take(@max_series_books)

      _ ->
        []
    end
  end

  defp bookwyrm_series_entries(_series_url), do: []

  defp bookwyrm_series_entry(entry_data) when is_map(entry_data) do
    with true <- public_bookwyrm_data?(entry_data),
         book_url when is_binary(book_url) <- bookwyrm_object_url(Map.get(entry_data, "book")),
         true <- safe_bookwyrm_url?(book_url),
         %Pleroma.Object{data: book_data} when is_map(book_data) <-
           Pleroma.Object.get_by_ap_id(book_url),
         true <- public_bookwyrm_data?(book_data),
         title when is_binary(title) <- Map.get(book_data, "name") || Map.get(book_data, "title") do
      title = String.trim(title)

      if title == "" do
        nil
      else
        %{
          url: book_url,
          title: title,
          position: bookwyrm_series_position(Map.get(entry_data, "seriesNumber"))
        }
      end
    else
      _ -> nil
    end
  end

  defp bookwyrm_series_entry(_entry_data), do: nil

  defp bookwyrm_object_url(url) when is_binary(url), do: url
  defp bookwyrm_object_url(%{"id" => url}) when is_binary(url), do: url
  defp bookwyrm_object_url(_book), do: nil

  defp public_bookwyrm_data?(data) when is_map(data) do
    Enum.any?(["to", "cc", "audience"], fn key ->
      data
      |> Map.get(key)
      |> List.wrap()
      |> Enum.member?(@activitystreams_public)
    end)
  end

  defp safe_bookwyrm_url?(url) when is_binary(url) do
    uri = URI.parse(url)

    uri.scheme in ["http", "https"] and is_binary(uri.host) and uri.host != "" and
      is_nil(uri.userinfo)
  rescue
    ArgumentError -> false
  end

  defp bookwyrm_series_position(value) when is_binary(value), do: String.trim(value)
  defp bookwyrm_series_position(value) when is_integer(value), do: Integer.to_string(value)

  defp bookwyrm_series_position(value) when is_float(value),
    do: :erlang.float_to_binary(value, [:compact])

  defp bookwyrm_series_position(_value), do: nil

  defp bookwyrm_series_position_key(%{position: position}) when is_binary(position) do
    case Integer.parse(position) do
      {number, ""} -> {0, number}
      _ -> {1, String.downcase(position)}
    end
  end

  defp bookwyrm_series_position_key(_entry), do: {2, ""}

  defp present_resource(data, identity) do
    presentation = CustomObject.presentation(data) || %{}
    fields = presentation[:fields] || %{}

    fields =
      if data["type"] == "Series" do
        case bookwyrm_series_entries(data["id"]) do
          [] ->
            fields

          entries ->
            Map.merge(fields, %{
              series_books: Enum.map(entries, & &1.url),
              series_book_titles: Enum.map(entries, & &1.title)
            })
        end
      else
        fields
      end

    source_url = safe_http_reference(data["url"]) || safe_http_reference(data["id"])

    if source_url do
      {:ok,
       {:resource,
        %{
          canonical_url: safe_http_reference(data["id"]) || source_url,
          family: identity.family,
          fields: serializable_fields(fields),
          kind: field_value(fields, :kind),
          platform: identity.platform,
          source_host: source_host(source_url),
          source_url: source_url,
          summary: resource_summary(data, fields),
          title: resource_title(data, fields, presentation[:type]),
          type: presentation[:type] || data["type"]
        }}}
    else
      {:error, :not_found}
    end
  end

  defp native_identity(data) do
    presentation = CustomObject.presentation(data) || %{}
    fields = presentation[:fields] || %{}

    # NodeInfo describes the server and may advertise a compatibility name,
    # while an explicit native ActivityPub type describes this object itself.
    object_classification = Platform.classify_object(data)

    classification =
      if object_classification.family in @native_families do
        object_classification
      else
        Platform.classify(data)
      end

    family =
      fields
      |> field_value(:family)
      |> normalize_family()
      |> case do
        nil -> normalize_family(classification.family)
        value -> value
      end

    platform =
      field_value(fields, :platform) ||
        normalize_scalar(classification.platform, 80) ||
        "activitypub"

    if family in @native_families do
      {:ok, %{family: family, platform: platform}}
    else
      {:error, :not_found}
    end
  end

  defp normalize_family(value) when is_atom(value),
    do: value |> Atom.to_string() |> normalize_family()

  defp normalize_family("software"), do: "development"
  defp normalize_family("markets"), do: "marketplace"
  defp normalize_family(value) when value in @native_families, do: value
  defp normalize_family(_value), do: nil

  defp public_resource?(data) do
    recipients =
      recipient_ids(data["to"]) ++ recipient_ids(data["cc"]) ++ recipient_ids(data["audience"])

    blind_recipients = recipient_ids(data["bto"]) ++ recipient_ids(data["bcc"])

    blind_recipients == [] and
      (recipients == [] or Pleroma.Constants.as_public() in recipients)
  end

  # A signed fetch can see more than an anonymous visitor. Missing addressing
  # does not prove a resource is public, so use only the anonymous copy when a
  # publisher omits to/cc/audience on a direct catalog object.
  defp public_resource_data(data) do
    recipients =
      recipient_ids(data["to"]) ++ recipient_ids(data["cc"]) ++ recipient_ids(data["audience"])

    cond do
      not public_resource?(data) -> {:error, :not_found}
      recipients == [] -> fetch_anonymous_resource(data["id"])
      true -> {:ok, data, :stored}
    end
  end

  defp fetch_anonymous_resource(id) do
    with id when is_binary(id) <- safe_http_reference(id),
         {:ok, %Tesla.Env{status: 200, body: body, headers: headers}} <-
           HTTP.get(id, [{"accept", Pleroma.Constants.activity_json_accept_header()}],
             pool: :federation,
             redirects: false,
             public_only: true,
             follow_redirect: false,
             force_redirect: false,
             adapter: [max_body: @max_anonymous_resource_bytes],
             recv_timeout: @anonymous_resource_timeout
           ),
         true <- is_binary(body) and byte_size(body) <= @max_anonymous_resource_bytes,
         true <- activity_json_content_type?(headers),
         {:ok, %{"id" => ^id} = data} <- Jason.decode(body),
         true <- public_resource?(data) do
      {:ok, data, :anonymous}
    else
      _error -> {:error, :not_found}
    end
  end

  defp activity_json_content_type?(headers) when is_list(headers) do
    Enum.any?(headers, fn
      {name, value} when is_binary(name) and is_binary(value) ->
        String.downcase(name) == "content-type" and
          not is_nil(
            Pleroma.Web.MediaType.match(value, [
              {"application", "activity+json"},
              {"application", "ld+json"},
              {"application", "json"}
            ])
          )

      _header ->
        false
    end)
  end

  defp activity_json_content_type?(_headers), do: false

  # Object validators require an addressed Note. A source-only native resource
  # may omit addressing entirely, so validate a non-persisted public copy after
  # shape and visibility checks have already rejected private or blind data.
  defp put_source_validation_audience(data) do
    recipients =
      recipient_ids(data["to"]) ++ recipient_ids(data["cc"]) ++ recipient_ids(data["audience"])

    if recipients == [] do
      Map.put(data, "to", [Pleroma.Constants.as_public()])
    else
      data
    end
  end

  defp recipient_ids(value) when is_binary(value), do: [value]

  defp recipient_ids(value) when is_list(value) do
    value
    |> Enum.flat_map(&recipient_ids/1)
    |> Enum.uniq()
  end

  defp recipient_ids(%{"id" => id}) when is_binary(id), do: [id]
  defp recipient_ids(_value), do: []

  defp resource_title(data, fields, type) do
    [
      field_value(fields, :title),
      field_value(fields, :name),
      field_value(fields, :model_name),
      field_value(fields, :listing_name),
      data["name"],
      data["title"],
      type_label(type || data["type"])
    ]
    |> Enum.find_value(&plain_text(&1, @max_title_length))
    |> Kernel.||("Native resource")
  end

  defp resource_summary(data, fields) do
    [
      field_value(fields, :detail),
      data["summary"],
      data["content"]
    ]
    |> Enum.find_value(&plain_text(&1, @max_summary_length))
  end

  defp type_label(value) when is_binary(value) do
    value
    |> String.split(["#", "/", ":"])
    |> List.last()
  end

  defp type_label(_value), do: nil

  defp serializable_fields(fields) when is_map(fields) do
    fields
    |> Enum.sort_by(fn {key, _value} -> to_string(key) end)
    |> Enum.reduce_while(%{}, &put_serializable_field/2)
  end

  defp serializable_fields(_fields), do: %{}

  defp put_serializable_field(_field, result) when map_size(result) >= @max_fields,
    do: {:halt, result}

  defp put_serializable_field({key, value}, result) do
    key = to_string(key)
    value = serializable_value(value)

    if byte_size(key) <= 64 and not is_nil(value) do
      {:cont, Map.put(result, key, value)}
    else
      {:cont, result}
    end
  end

  defp serializable_value(value) when is_binary(value),
    do: normalize_scalar(value, @max_field_length)

  defp serializable_value(value) when is_number(value) or is_boolean(value), do: value

  defp serializable_value(value) when is_list(value) do
    values =
      value
      |> Enum.take(@max_list_items)
      |> Enum.map(&serializable_value/1)
      |> Enum.reject(&is_nil/1)

    if values == [], do: nil, else: values
  end

  defp serializable_value(_value), do: nil

  defp field_value(fields, key) when is_map(fields) do
    Map.get(fields, key) || Map.get(fields, to_string(key))
  end

  defp field_value(_fields, _key), do: nil

  defp plain_text(value, limit) when is_binary(value) do
    value
    |> HTML.strip_non_content()
    |> String.replace(~r/\s+/u, " ")
    |> String.trim()
    |> normalize_scalar(limit)
  end

  defp plain_text(_value, _limit), do: nil

  defp normalize_scalar(value, limit) when is_binary(value) and is_integer(limit) do
    value = String.trim(value)
    if value == "", do: nil, else: String.slice(value, 0, limit)
  end

  defp normalize_scalar(_value, _limit), do: nil

  defp safe_http_reference(value) when is_list(value) do
    Enum.find_value(value, &safe_http_reference/1)
  end

  defp safe_http_reference(%{"href" => value}), do: safe_http_reference(value)
  defp safe_http_reference(%{"id" => value}), do: safe_http_reference(value)
  defp safe_http_reference(%{"url" => value}), do: safe_http_reference(value)

  defp safe_http_reference(value) when is_binary(value) do
    case normalize_url(value) do
      {:ok, url} -> url
      _error -> nil
    end
  end

  defp safe_http_reference(_value), do: nil

  defp source_host(url) do
    case URI.parse(url) do
      %URI{host: host} when is_binary(host) -> String.downcase(host)
      _uri -> ""
    end
  end

  defp normalize_url(value) when is_binary(value) do
    url = String.trim(value)

    case URI.parse(url) do
      %URI{scheme: scheme, host: host, userinfo: nil}
      when byte_size(url) > 0 and byte_size(url) <= @max_url_length and
             scheme in ["http", "https"] and is_binary(host) and host != "" ->
        {:ok, url}

      _uri ->
        {:error, :invalid_url}
    end
  end

  defp normalize_url(_value), do: {:error, :invalid_url}
end

# end of lib/pleroma/web/activity_pub/native_object_resolver.ex
