# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: attachments_cleanup_worker.ex
# Purpose: reclaim owned uploads after their post references have disappeared.
# Responsibilities: protect live/revision references and preserve retryable failures.
# Does not authorize post deletion or remove unrelated upload ownership records.

defmodule Pleroma.Workers.AttachmentsCleanupWorker do
  import Ecto.Query

  alias Pleroma.MediaReference
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User

  use Pleroma.Workers.WorkerHelper, queue: "attachments_cleanup"

  # A failed protection query must retry, never turn into permission to delete.
  # Bound each database lookup so one large scan cannot occupy a worker forever.
  @query_timeout :timer.seconds(15)
  # A reused file must not cause an unbounded ownership expansion. More aliases
  # retain the batch for inspection/retry instead of authorizing a deletion.
  @maximum_aliases 512

  @impl Oban.Worker
  def perform(%Job{
        args: %{
          "op" => "cleanup_attachments",
          "object" => %{"data" => %{"attachment" => [_ | _] = attachments, "actor" => actor}}
        }
      })
      when is_binary(actor) do
    if Pleroma.Config.get([:instance, :cleanup_attachments], false) do
      names = attachment_names(attachments)

      case attachment_urls(attachments) do
        [] ->
          {:ok, :success}

        hrefs ->
          uploads = hrefs |> fetch_objects() |> Enum.filter(&MediaReference.upload_metadata?/1)
          upload_ids = Enum.map(uploads, & &1.id)

          uploads
          |> prepare_objects(actor, names, hrefs)
          |> reject_referenced_objects(upload_ids, uploads)
          |> filter_objects(uploads)
          |> do_clean
      end
    else
      {:ok, :success}
    end
  end

  def perform(%Job{args: %{"op" => "cleanup_attachments", "object" => _object}}), do: {:ok, :skip}

  def perform(%Job{}), do: {:ok, :skip}

  @impl Oban.Worker
  def timeout(_job), do: :timer.seconds(900)

  defp attachment_urls(attachments) do
    attachments
    |> Enum.flat_map(fn
      %{"url" => urls} when is_list(urls) ->
        Enum.flat_map(urls, fn
          %{"href" => href} when is_binary(href) -> [href]
          _ -> []
        end)

      _ ->
        []
    end)
  end

  defp attachment_names(attachments) do
    attachments
    |> Enum.flat_map(fn
      %{"name" => name} when is_binary(name) -> [name]
      _ -> []
    end)
  end

  defp do_clean({object_ids, attachment_urls}) do
    uploader = Pleroma.Config.get([Pleroma.Upload, :uploader])

    base_url =
      String.trim_trailing(
        Pleroma.Upload.base_url(),
        "/"
      )

    # Keep metadata until every storage deletion succeeds. A partial failure
    # may retry an already-removed file; uploaders must treat that idempotently.
    with :ok <- delete_files(attachment_urls, uploader, base_url) do
      delete_objects(object_ids)
      {:ok, :success}
    end
  end

  defp delete_files(hrefs, uploader, base_url) do
    # Do not short-circuit side effects: one failed file must not starve later
    # eligible files. Retain the first error and all metadata for a safe retry.
    Enum.reduce(hrefs, :ok, fn href, previous ->
      result =
        with {:ok, path} <- storage_path(href, base_url) do
          uploader.delete_file(path)
        end

      case result do
        :ok ->
          previous

        {:ok, _result} ->
          previous

        {:error, _reason} = error ->
          if(previous == :ok, do: error, else: previous)

        other ->
          if previous == :ok,
            do: {:error, {:unexpected_uploader_result, other}},
            else: previous
      end
    end)
  end

  defp storage_path(href, base_url) do
    # Upload.store escapes the storage key and may append a display-name query.
    # Compare parsed origins and the full directory boundary, then decode once.
    # Encoded separators/traversal must never choose a different stored file.
    with {:ok, %URI{userinfo: nil, query: nil, fragment: nil} = base} <- URI.new(base_url),
         {:ok, %URI{userinfo: nil} = target} <- URI.new(href),
         true <- storage_origin(base) != nil and storage_origin(base) == storage_origin(target),
         prefix = String.trim_trailing(base.path || "", "/") <> "/",
         path when is_binary(path) <- target.path,
         true <- String.starts_with?(path, prefix),
         encoded = String.replace_prefix(path, prefix, ""),
         false <- Regex.match?(~r/%(?:2f|5c)|%(?![0-9a-f]{2})/i, encoded),
         key = URI.decode(encoded),
         true <- safe_storage_key?(key) do
      {:ok, key}
    else
      _ -> {:error, :invalid_upload_url}
    end
  rescue
    ArgumentError -> {:error, :invalid_upload_url}
    URI.Error -> {:error, :invalid_upload_url}
  end

  defp storage_origin(%URI{scheme: scheme, host: host, port: port})
       when scheme in ["http", "https"] and is_binary(host) and host != "" do
    {scheme, String.downcase(host), port}
  end

  defp storage_origin(_uri), do: nil

  defp safe_storage_key?(key) do
    String.valid?(key) and not Regex.match?(~r/[\x00-\x1F\x7F\\]/u, key) and
      Enum.all?(String.split(key, "/"), fn part ->
        part not in ["", ".", ".."] and not Pleroma.Uploaders.LocalStore.reserved_name?(part)
      end)
  end

  defp delete_objects([_ | _] = object_ids) do
    Repo.delete_all(from(o in Object, where: o.id in ^object_ids))
  end

  defp delete_objects(_), do: :ok

  defp reject_referenced_objects(objects, upload_ids, uploads) do
    Enum.reject(objects, fn
      {href, %{id: id}} when is_integer(id) ->
        object_id =
          Enum.find_value(uploads, fn upload -> if upload.id == id, do: upload.data["id"] end)

        MediaReference.referenced?([href, object_id, canonical_storage_url(href)], upload_ids)

      _entry ->
        false
    end)
  end

  # we should delete 1 object for any given attachment, but don't delete
  # files if there are more than 1 object for it
  defp filter_objects(objects, uploads) do
    Enum.reduce(objects, {[], []}, fn
      {href, %{id: id, count: 1}}, {ids, hrefs} when is_integer(id) ->
        if shared_file_alias?(href, id, uploads),
          do: {ids ++ [id], hrefs},
          else: {ids ++ [id], hrefs ++ [href]}

      {_href, %{id: id}}, {ids, hrefs} when is_integer(id) ->
        {ids ++ [id], hrefs}

      _entry, acc ->
        acc
    end)
  end

  defp prepare_objects(objects, actor, names, requested_hrefs) do
    objects
    |> Enum.reduce(%{}, fn
      %{
        id: id,
        data: %{
          "url" => [%{"href" => href}],
          "actor" => obj_actor,
          "name" => name
        }
      },
      acc
      when is_binary(href) ->
        # A matching URL alone does not establish ownership of the upload.
        # Alias discovery adds protecting records, not new deletion authority.
        # Only the exact URL present in this job can select an owned record.
        matching_id = if obj_actor == actor and name in names and href in requested_hrefs, do: id

        Map.update(acc, href, %{id: matching_id, count: 1}, fn val ->
          %{val | id: matching_id || val.id, count: val.count + 1}
        end)

      _object, acc ->
        acc
    end)
  end

  defp fetch_objects(hrefs) do
    candidates = Enum.map(Enum.uniq(hrefs), fn href -> %{"url" => [%{"href" => href}]} end)

    # Containment can use the existing object-data GIN index. Expanding every
    # row's URL array first prevented index use and scanned the entire table.
    from(o in Object,
      where:
        fragment(
          "? @> ANY(?)",
          o.data,
          type(^candidates, {:array, :map})
        )
    )
    # A timeout raises into Oban's retry path rather than skipping protection.
    |> Repo.all(timeout: @query_timeout)
    |> Kernel.++(fetch_upload_aliases(hrefs))
    |> Enum.uniq_by(& &1.id)
  end

  defp canonical_storage_url(href) do
    case storage_path(href, Pleroma.Upload.base_url()) do
      {:ok, key} ->
        String.trim_trailing(Pleroma.Upload.base_url(), "/") <>
          "/" <>
          URI.encode(key, &Pleroma.Upload.char_unescaped?/1)

      _ ->
        nil
    end
  end

  defp storage_suffix(href) do
    case storage_path(href, Pleroma.Upload.base_url()) do
      {:ok, key} -> "/" <> URI.encode(key, &Pleroma.Upload.char_unescaped?/1)
      _ -> nil
    end
  end

  defp shared_file_alias?(href, id, uploads) do
    case storage_suffix(href) do
      nil ->
        false

      suffix ->
        Enum.any?(uploads, fn upload ->
          upload.id != id and
            Enum.any?(List.wrap(upload.data["url"]), fn
              %{"href" => alias_url} when is_binary(alias_url) ->
                same_storage_alias?(href, alias_url, suffix)

              _ ->
                false
            end)
        end)
    end
  end

  defp same_storage_alias?(href, alias_url, suffix) do
    base = Pleroma.Upload.base_url()

    case {storage_path(href, base), storage_path(alias_url, base)} do
      {{:ok, key}, {:ok, alias_key}} ->
        key == alias_key

      {{:ok, _key}, _unknown_origin} ->
        # An older configured public base can still identify this stored key.
        # Retain ambiguous old aliases rather than deleting a possibly shared file.
        alias_url |> String.split(["?", "#"], parts: 2) |> hd() |> String.ends_with?(suffix)

      _ ->
        false
    end
  end

  defp fetch_upload_aliases(hrefs) do
    patterns =
      hrefs
      |> Enum.map(&storage_suffix/1)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> Enum.map(fn suffix ->
        "%" <>
          (suffix
           |> String.replace("\\", "\\\\")
           |> String.replace("%", "\\%")
           |> String.replace("_", "\\_"))
      end)

    if patterns == [] do
      []
    else
      # Local upload actors/types use objects_actor_type, not a global scan of
      # federated objects. Queryless suffixes cover server-issued display-name
      # aliases and old public-base aliases without interpolating SQL patterns.
      local_actors =
        from(user in User,
          where: user.local == true,
          select: user.ap_id
        )

      aliases =
        from(object in Object,
          where: fragment("?->>'actor'", object.data) in subquery(local_actors),
          where: fragment("?->>'type'", object.data) in ["Document", "Image", "Audio", "Video"],
          where:
            fragment(
              "EXISTS (SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(?->'url') = 'array' THEN ?->'url' ELSE '[]'::jsonb END) AS link(value) WHERE split_part(split_part(link.value->>'href', chr(63), 1), '#', 1) LIKE ANY(?))",
              object.data,
              object.data,
              type(^patterns, {:array, :string})
            ),
          limit: @maximum_aliases + 1
        )
        |> Repo.all(timeout: @query_timeout)

      if length(aliases) > @maximum_aliases, do: raise("Media cleanup alias bound exceeded")
      aliases
    end
  end
end

# end of attachments_cleanup_worker.ex
