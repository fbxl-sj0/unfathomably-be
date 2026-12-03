# Pleroma: A lightweight social networking server
# Copyright (c) 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: pack.ex
# Purpose: Manage emoji pack files, metadata and validated remote downloads.
# Owns the pack API and archives, not federation admission or HA replication.

defmodule Pleroma.Emoji.Pack do
  @derive {Jason.Encoder, only: [:files, :pack, :files_count]}
  defstruct files: %{},
            files_count: 0,
            pack_file: nil,
            path: nil,
            pack: %{},
            name: nil

  @type t() :: %__MODULE__{
          files: %{String.t() => Path.t()},
          files_count: non_neg_integer(),
          pack_file: Path.t(),
          path: Path.t(),
          pack: map(),
          name: String.t()
        }

  @cachex Pleroma.Config.get([:cachex, :provider], Cachex)

  alias Pleroma.Emoji
  alias Pleroma.Emoji.Pack
  alias Pleroma.Emoji.Pack.Transaction
  alias Pleroma.SafeZip
  alias Pleroma.Utils

  @spec create(String.t()) :: {:ok, t()} | {:error, File.posix()} | {:error, :empty_values}
  defp do_create(name) do
    with :ok <- validate_not_empty([name]),
         dir <- path_join_name_safe(emoji_path(), name),
         :ok <- File.mkdir(dir) do
      save_pack(%__MODULE__{pack_file: Path.join(dir, "pack.json")})
    end
  end

  defp paginate(entities, 1, page_size), do: Enum.take(entities, page_size)

  defp paginate(entities, page, page_size) do
    entities
    |> Enum.chunk_every(page_size)
    |> Enum.at(page - 1)
  end

  @spec show(keyword()) :: {:ok, t()} | {:error, atom()}
  defp do_show(opts) do
    name = opts[:name]

    with :ok <- validate_not_empty([name]),
         {:ok, pack} <- load_pack(name) do
      # Download metadata belongs to the complete inventory. Computing it from
      # a paginated projection would cache a truncated shared archive.
      pack = validate_pack(pack)

      shortcodes =
        pack.files
        |> Map.keys()
        |> Enum.sort()
        |> paginate(opts[:page], opts[:page_size])

      pack = Map.put(pack, :files, Map.take(pack.files, shortcodes))

      {:ok, pack}
    end
  end

  @spec delete(String.t()) ::
          {:ok, [binary()]} | {:error, File.posix(), binary()} | {:error, :empty_values}
  defp do_delete(name) do
    with :ok <- validate_not_empty([name]),
         pack_path <- path_join_name_safe(emoji_path(), name) do
      File.rm_rf(pack_path)
    end
  end

  @spec add_file(t(), String.t(), Path.t(), Plug.Upload.t()) ::
          {:ok, t()}
          | {:error, File.posix() | atom()}
  defp do_locked_add_file(
         %Pack{} = pack,
         _,
         _,
         %Plug.Upload{content_type: "application/zip"} = file
       ) do
    with {:ok, zip_files} <- SafeZip.list_dir_file(file.path),
         [_ | _] = emojies <- map_zip_emojies(zip_files),
         {:ok, tmp_dir} <- Utils.tmp_dir("emoji") do
      try do
        {:ok, _emoji_files} =
          SafeZip.unzip_file(file.path, tmp_dir, Enum.map(emojies, & &1[:path]))

        {_, updated_pack} =
          Enum.map_reduce(emojies, pack, fn item, emoji_pack ->
            emoji_file = %Plug.Upload{
              filename: item[:filename],
              path: Path.join(tmp_dir, item[:path])
            }

            {:ok, updated_pack} =
              do_add_file(
                emoji_pack,
                item[:shortcode],
                to_string(item[:filename]),
                emoji_file
              )

            {item, updated_pack}
          end)

        {:ok, updated_pack}
      after
        File.rm_rf(tmp_dir)
      end
    else
      {:error, _} = error ->
        error

      _ ->
        {:ok, pack}
    end
  end

  defp do_locked_add_file(%Pack{} = pack, shortcode, filename, %Plug.Upload{} = file) do
    with :ok <- validate_not_empty([shortcode, filename]),
         :ok <- validate_emoji_not_exists(shortcode),
         {:ok, updated_pack} <- do_add_file(pack, shortcode, filename, file) do
      {:ok, updated_pack}
    end
  end

  defp do_add_file(pack, shortcode, filename, file) do
    with :ok <- save_file(file, pack, filename) do
      pack
      |> put_emoji(shortcode, filename)
      |> save_pack()
    end
  end

  @spec delete_file(t(), String.t()) ::
          {:ok, t()} | {:error, File.posix() | atom()}
  defp do_locked_delete_file(%Pack{} = pack, shortcode) do
    with :ok <- validate_not_empty([shortcode]),
         :ok <- remove_file(pack, shortcode),
         {:ok, updated_pack} <- pack |> delete_emoji(shortcode) |> save_pack() do
      {:ok, updated_pack}
    end
  end

  @spec update_file(t(), String.t(), String.t(), String.t(), boolean()) ::
          {:ok, t()} | {:error, File.posix() | atom()}
  defp do_locked_update_file(%Pack{} = pack, shortcode, new_shortcode, new_filename, force) do
    with :ok <- validate_not_empty([shortcode, new_shortcode, new_filename]),
         {:ok, filename} <- get_filename(pack, shortcode),
         :ok <- validate_emoji_not_exists(new_shortcode, force),
         :ok <- rename_file(pack, filename, new_filename),
         {:ok, updated_pack} <-
           pack
           |> delete_emoji(shortcode)
           |> put_emoji(new_shortcode, new_filename)
           |> save_pack() do
      {:ok, updated_pack}
    end
  end

  @spec import_from_filesystem() :: {:ok, [String.t()]} | {:error, File.posix() | atom()}
  defp do_import_from_filesystem do
    emoji_path = emoji_path()

    with {:ok, %{access: :read_write}} <- File.stat(emoji_path),
         {:ok, results} <- File.ls(emoji_path) do
      names =
        results
        |> Enum.reject(&Transaction.reserved?/1)
        |> Enum.map(&Path.join(emoji_path, &1))
        |> Enum.reject(fn path ->
          File.dir?(path) and File.exists?(Path.join(path, "pack.json"))
        end)
        |> Enum.map(&write_pack_contents/1)
        |> Enum.reject(&is_nil/1)

      {:ok, names}
    else
      {:ok, %{access: _}} -> {:error, :no_read_write}
      e -> e
    end
  end

  @spec list_remote(keyword()) :: {:ok, map()} | {:error, atom()}
  def list_remote(opts) do
    with {:ok, uri} <- remote_uri(opts[:url]),
         :ok <- validate_shareable_packs_available(uri),
         {:ok, packs} when is_map(packs) <-
           uri
           |> remote_endpoint("/api/v1/pleroma/emoji/packs",
             page: opts[:page],
             page_size: opts[:page_size]
           )
           |> http_get() do
      {:ok, packs}
    else
      {:error, _reason} = error -> error
      _other -> {:error, :invalid_remote_response}
    end
  end

  @spec list_local(keyword()) :: {:ok, map(), non_neg_integer()}
  defp do_list_local(opts) do
    with {:ok, results} <- list_packs_dir() do
      all_packs =
        results
        |> Enum.map(fn name ->
          case load_pack(name) do
            {:ok, pack} -> pack
            _ -> nil
          end
        end)
        |> Enum.reject(&is_nil/1)

      packs =
        all_packs
        |> paginate(opts[:page], opts[:page_size])
        |> Map.new(fn pack -> {pack.name, validate_pack(pack)} end)

      {:ok, packs, length(all_packs)}
    end
  end

  @spec get_archive(String.t()) :: {:ok, binary()} | {:error, atom()}
  defp do_get_archive(name) do
    with {:ok, pack} <- load_pack(name),
         :ok <- validate_downloadable(pack) do
      {:ok, fetch_archive(pack)}
    end
  end

  def download_zip(name, opts \\ %{}) do
    with :ok <- validate_pack_name(name),
         :ok <- validate_new_pack(name),
         {:ok, archive} <- fetch_archive_data(opts),
         :ok <-
           Transaction.install(emoji_path(), name, :create, fn stage ->
             with :ok <- safe_unzip(archive, stage),
                  :ok <- ensure_pack_json(stage, archive, opts),
                  {:ok, bytes} <- File.read(Path.join(stage, "pack.json")),
                  {:ok, manifest} <- Jason.decode(bytes) do
               {:ok, manifest}
             else
               {:error, {:file_error, _}} = error -> error
               _ -> {:error, :invalid_archive}
             end
           end) do
      :ok
    else
      {:error, :invalid_pack_name} when name in [nil, ""] -> {:error, "Pack name cannot be empty"}
      {:error, :invalid_pack_name} -> {:error, "Pack name must be a single directory name"}
      {:error, :pack_exists} -> {:error, "Could not create the pack directory"}
      {:error, :invalid_archive} -> {:error, "Could not unzip pack"}
      {:error, _} = error -> error
    end
  end

  defp safe_unzip(archive_data, pack_path) do
    case SafeZip.unzip_data(archive_data, pack_path) do
      {:ok, _} -> :ok
      {:error, reason} when is_binary(reason) -> {:error, reason}
      _ -> {:error, "Could not unzip pack"}
    end
  end

  defp validate_new_pack(name) do
    pack_path = path_join_name_safe(emoji_path(), name)

    if File.exists?(pack_path) do
      {:error, "Pack already exists, refusing to import #{name}"}
    else
      :ok
    end
  end

  defp fetch_archive_data(%{url: url}) do
    with {:ok, uri} <- remote_uri(url),
         {:ok, %{status: 200, body: data}} when is_binary(data) <-
           Pleroma.HTTP.get(to_string(uri)) do
      {:ok, data}
    else
      _ -> {:error, "Could not download pack"}
    end
  end

  defp fetch_archive_data(%{file: %Plug.Upload{path: path}}) when is_binary(path) do
    case File.read(path) do
      {:ok, data} -> {:ok, data}
      _ -> {:error, "Could not read the uploaded pack file"}
    end
  end

  defp fetch_archive_data(_) do
    {:error, "Neither file nor URL was present in the request"}
  end

  defp ensure_pack_json(pack_path, archive_data, opts) do
    pack_json_path = Path.join(pack_path, "pack.json")

    if File.exists?(pack_json_path),
      do: :ok,
      else: create_pack_json(pack_path, pack_json_path, archive_data, opts)
  end

  defp create_pack_json(pack_path, pack_json_path, archive_data, opts) do
    emoji_map =
      Pleroma.Emoji.Loader.make_shortcode_to_file_map(
        pack_path,
        Map.get(opts, :exts, [".png", ".gif", ".jpg"])
      )

    archive_sha = :crypto.hash(:sha256, archive_data) |> Base.encode16()

    pack_json = %{
      pack: %{
        license: Map.get(opts, :license, ""),
        homepage: Map.get(opts, :homepage, ""),
        description: Map.get(opts, :description, ""),
        src: Map.get(opts, :url),
        src_sha256: archive_sha
      },
      files: emoji_map
    }

    with {:ok, json} <- Jason.encode(pack_json, pretty: true),
         do: Transaction.atomic_write(pack_json_path, json)
  end

  @spec download(String.t(), String.t(), String.t() | nil) ::
          {:ok, t()} | {:error, atom() | binary() | {:file_error, File.posix()}}
  def download(name, url, as) do
    local_name = if is_nil(as), do: name, else: as

    with :ok <- validate_pack_name(name),
         :ok <- validate_pack_name(local_name),
         {:ok, uri} <- remote_uri(url),
         :ok <- validate_shareable_packs_available(uri),
         {:ok, %{"files_count" => files_count}} when is_integer(files_count) and files_count >= 0 <-
           uri
           |> remote_endpoint("/api/v1/pleroma/emoji/pack", name: name, page_size: 0)
           |> http_get(),
         {:ok, remote_pack} <-
           uri
           |> remote_endpoint("/api/v1/pleroma/emoji/pack", name: name, page_size: files_count)
           |> http_get(),
         :ok <- validate_remote_pack(remote_pack),
         {:ok, %{sha: sha, url: url} = pack_info} <- fetch_pack_info(remote_pack, uri, name),
         {:ok, archive} <- download_archive(url, sha),
         :ok <- validate_archive_entries(archive, pack_info, remote_pack),
         pack <- copy_as(remote_pack, local_name),
         :ok <-
           Transaction.install(emoji_path(), local_name, :replace, fn stage ->
             staged = %{pack | path: stage, pack_file: Path.join(stage, "pack.json")}

             with {:ok, _} <- unzip(archive, pack_info, remote_pack, staged),
                  :ok <- validate_archived_manifest(stage, remote_pack, pack_info[:fallback]) do
               {:ok, %{"files" => pack.files, "pack" => pack.pack}}
             end
           end) do
      Emoji.reload()
      {:ok, pack}
    else
      {:error, _reason} = error -> error
      _other -> {:error, :invalid_remote_pack}
    end
  end

  @spec save_metadata(map(), t()) :: {:ok, t()} | {:error, File.posix()}
  defp do_locked_save_metadata(metadata, %__MODULE__{} = pack) do
    with {:ok, metadata} <- normalize_metadata(metadata) do
      pack
      |> Map.put(:pack, metadata)
      |> save_pack()
    end
  end

  @spec update_metadata(String.t(), map()) :: {:ok, t()} | {:error, File.posix()}
  def update_metadata(name, data) do
    with {:ok, data} <- normalize_metadata(data),
         {:ok, pack} <- load_pack(name) do
      if fallback_sha_changed?(pack, data) do
        update_sha_and_save_metadata(pack, data)
      else
        save_metadata(data, pack)
      end
    end
  end

  @spec load_pack(String.t()) :: {:ok, t()} | {:error, :file.posix()}
  defp do_load_pack(name) when is_binary(name) do
    with true <- String.valid?(name),
         name <- Path.basename(name),
         :ok <- validate_pack_name(name),
         pack_file <- path_join_name_safe(emoji_path(), name) |> Path.join("pack.json"),
         {:ok, _} <- File.stat(pack_file),
         {:ok, pack_data} <- File.read(pack_file),
         {:ok, pack} <-
           from_json(pack_data, %{
             pack_file: pack_file,
             path: Path.dirname(pack_file),
             name: name
           }) do
      {:ok, %{pack | files_count: map_size(pack.files)}}
    else
      false -> {:error, :invalid_pack_name}
      {:error, _} = error -> error
    end
  end

  defp do_load_pack(_), do: {:error, :invalid_pack_name}

  @spec emoji_path() :: Path.t()
  defp emoji_path do
    [:instance, :static_dir]
    |> Pleroma.Config.get!()
    |> Path.join("emoji")
  end

  defp validate_emoji_not_exists(shortcode, force \\ false)
  defp validate_emoji_not_exists(_shortcode, true), do: :ok

  defp validate_emoji_not_exists(shortcode, _) do
    if Emoji.exist?(shortcode) do
      {:error, :already_exists}
    else
      :ok
    end
  end

  defp write_pack_contents(path) do
    pack = %__MODULE__{
      files: files_from_path(path),
      path: path,
      pack_file: Path.join(path, "pack.json")
    }

    case save_pack(pack) do
      {:ok, _pack} -> Path.basename(path)
      _ -> nil
    end
  end

  defp files_from_path(path) do
    txt_path = Path.join(path, "emoji.txt")

    if File.exists?(txt_path) do
      # There's an emoji.txt file, it's likely from a pack installed by the pack manager.
      # Make a pack.json file from the contents of that emoji.txt file

      # Create a map of shortcodes to filenames from emoji.txt
      txt_path
      |> File.stream!()
      |> Emoji.Loader.load_from_file_stream([])
      |> Map.new(fn {name, file, _tags} ->
        file_dir_name = Path.dirname(file)

        if String.ends_with?(path, file_dir_name) do
          {name, Path.basename(file)}
        else
          {name, file}
        end
      end)
    else
      # If there's no emoji.txt, assume all files
      # that are of certain extensions from the config are emojis and import them all
      pack_extensions = Pleroma.Config.get!([:emoji, :pack_extensions])
      Emoji.Loader.make_shortcode_to_file_map(path, pack_extensions)
    end
  end

  defp validate_pack(pack) do
    info =
      if downloadable?(pack) do
        archive = fetch_archive(pack)
        archive_sha = :crypto.hash(:sha256, archive) |> Base.encode16()

        pack.pack
        |> Map.put("can-download", true)
        |> Map.put("download-sha256", archive_sha)
      else
        Map.put(pack.pack, "can-download", false)
      end

    Map.put(pack, :pack, info)
  end

  defp downloadable?(pack) do
    # If the pack is set as shared, check if it can be downloaded
    # That means that when asked, the pack can be packed and sent to the remote
    # Otherwise, they'd have to download it from external-src
    pack.pack["share-files"] &&
      Enum.all?(pack.files, fn {_, file} ->
        pack.path
        |> Path.join(file)
        |> File.exists?()
      end)
  end

  defp create_archive_and_cache(pack, hash) do
    pack_file_list = Enum.into(pack.files, [], fn {_, f} -> f end)
    files = ["pack.json" | pack_file_list]
    {:ok, {_, result}} = SafeZip.zip("#{pack.name}.zip", files, pack.path, true)

    ttl_per_file = Pleroma.Config.get!([:emoji, :shared_pack_cache_seconds_per_file])
    overall_ttl = :timer.seconds(ttl_per_file * Enum.count(files))

    @cachex.put(
      :emoji_packs_cache,
      pack.name,
      # if pack.json MD5 changes, the cache is not valid anymore
      %{hash: hash, pack_data: result},
      # Add a minute to cache time for every file in the pack
      expire: overall_ttl
    )

    result
  end

  defp save_pack(pack) do
    with {:ok, json} <- Jason.encode(pack, pretty: true),
         :ok <- Transaction.atomic_write(pack.pack_file, json) do
      {:ok, pack}
    end
  end

  defp from_json(json, attrs) do
    # A damaged or hand-edited manifest must not crash every catalogue request.
    # Keep the file untouched so an operator can inspect and repair it.
    with {:ok, map} <- Jason.decode(json),
         :ok <- validate_remote_pack(map) do
      pack_attrs = Map.merge(attrs, %{files: map["files"], pack: map["pack"]})
      {:ok, struct(__MODULE__, pack_attrs)}
    else
      _ -> {:error, :invalid_pack}
    end
  end

  defp validate_shareable_packs_available(uri) do
    with {:ok, %{"links" => links}} when is_list(links) <-
           uri |> URI.merge("/.well-known/nodeinfo") |> http_get(),
         {:ok, href} <- nodeinfo_href(links),
         {:ok, %{"metadata" => %{"features" => features}}} when is_list(features) <-
           http_get(href) do
      if Enum.member?(features, "shareable_emoji_packs") do
        :ok
      else
        {:error, :not_shareable}
      end
    else
      {:error, _reason} = error -> error
      _other -> {:error, :invalid_remote_response}
    end
  end

  defp nodeinfo_href(links) do
    links
    |> Enum.reverse()
    |> Enum.find_value({:error, :not_shareable}, fn
      %{"href" => href} when is_binary(href) and href != "" -> {:ok, href}
      _link -> false
    end)
  end

  defp remote_uri(url) when is_binary(url) do
    with true <- String.valid?(url),
         {:ok, %URI{scheme: scheme, host: host, userinfo: userinfo} = uri} <-
           URI.new(String.trim(url)),
         true <- is_binary(scheme) and String.downcase(scheme) in ["http", "https"],
         true <- is_binary(host) and host != "",
         true <- userinfo in [nil, ""] do
      {:ok, %{uri | scheme: String.downcase(scheme)}}
    else
      _other -> {:error, :invalid_url}
    end
  end

  defp remote_uri(_url), do: {:error, :invalid_url}

  defp remote_endpoint(uri, path, query) do
    # Pack names are query values, not URI syntax. In particular, an ampersand
    # in a valid shortcode pack name must not inject another request parameter.
    URI.merge(uri, path <> "?" <> URI.encode_query(query))
  end

  defp validate_pack_name(name) when is_binary(name) do
    if String.valid?(name) and String.trim(name) != "" and
         name == Path.basename(name) and not Transaction.reserved?(name) and
         name not in [".", ".."] and
         not String.contains?(name, ["\\", <<0>>]) do
      :ok
    else
      {:error, :invalid_pack_name}
    end
  end

  defp validate_pack_name(_name), do: {:error, :invalid_pack_name}

  defp validate_remote_pack(%{"files" => files, "pack" => metadata})
       when is_map(files) and is_map(metadata) do
    if Enum.all?(files, fn {shortcode, path} ->
         is_binary(shortcode) and shortcode != "" and String.valid?(shortcode) and
           safe_inventory_path?(path)
       end) do
      :ok
    else
      {:error, :invalid_remote_pack}
    end
  end

  defp validate_remote_pack(_pack), do: {:error, :invalid_remote_pack}

  defp safe_inventory_path?(path) when is_binary(path) do
    String.valid?(path) and path != "" and not String.contains?(path, ["\\", <<0>>]) and
      match?({:ok, relative} when relative != ".", Path.safe_relative(path))
  end

  defp safe_inventory_path?(_path), do: false

  defp validate_archive_entries(archive, pack_info, remote_pack) do
    paths = Map.values(remote_pack["files"])
    paths = if pack_info[:fallback], do: paths, else: ["pack.json" | paths]
    required = paths |> Enum.map(&to_charlist/1) |> MapSet.new()

    # Verify the complete inventory before extraction; an existing local file
    # must not disguise a missing member of the downloaded archive.
    if SafeZip.contains_all_data?(archive, required),
      do: :ok,
      else: {:error, :invalid_archive}
  end

  defp validate_not_empty(list) do
    if Enum.all?(list, fn i -> is_binary(i) and i != "" end) do
      :ok
    else
      {:error, :empty_values}
    end
  end

  defp save_file(%Plug.Upload{path: upload_path}, pack, filename) do
    file_path = path_join_safe(pack.path, filename)
    create_subdirs(file_path)

    with {:ok, _} <- File.copy(upload_path, file_path) do
      :ok
    end
  end

  defp put_emoji(pack, shortcode, filename) do
    files = Map.put(pack.files, shortcode, filename)
    %{pack | files: files, files_count: length(Map.keys(files))}
  end

  defp delete_emoji(pack, shortcode) do
    files = Map.delete(pack.files, shortcode)
    %{pack | files: files}
  end

  defp rename_file(pack, filename, new_filename) do
    old_path = path_join_safe(pack.path, filename)
    new_path = path_join_safe(pack.path, new_filename)
    create_subdirs(new_path)

    with :ok <- File.rename(old_path, new_path) do
      remove_dir_if_empty(old_path, filename)
    end
  end

  defp create_subdirs(file_path) do
    with true <- String.contains?(file_path, "/"),
         path <- Path.dirname(file_path),
         false <- File.exists?(path) do
      File.mkdir_p!(path)
    end
  end

  defp remove_file(pack, shortcode) do
    with {:ok, filename} <- get_filename(pack, shortcode),
         emoji <- path_join_safe(pack.path, filename),
         :ok <- File.rm(emoji) do
      remove_dir_if_empty(emoji, filename)
    end
  end

  defp remove_dir_if_empty(emoji, filename) do
    dir = Path.dirname(emoji)

    if String.contains?(filename, "/") and File.ls!(dir) == [] do
      File.rmdir!(dir)
    else
      :ok
    end
  end

  defp get_filename(pack, shortcode) do
    with %{^shortcode => filename} when is_binary(filename) <- pack.files,
         file_path <- path_join_safe(pack.path, filename),
         {:ok, _} <- File.stat(file_path) do
      {:ok, filename}
    else
      {:error, _} = error ->
        error

      _ ->
        {:error, :doesnt_exist}
    end
  end

  defp http_get(%URI{} = url), do: url |> to_string() |> http_get()

  defp http_get(url) do
    with {:ok, uri} <- remote_uri(url),
         {:ok, %{status: 200, body: body}} when is_binary(body) <-
           Pleroma.HTTP.get(to_string(uri), [], pool: :default),
         {:ok, data} <- Jason.decode(body) do
      {:ok, data}
    else
      {:error, %Jason.DecodeError{}} -> {:error, :invalid_remote_response}
      {:error, :invalid_url} -> {:error, :invalid_remote_response}
      _other -> {:error, :download_failed}
    end
  end

  defp list_packs_dir do
    emoji_path = emoji_path()
    # Create the directory first if it does not exist. This is probably the first request made
    # with the API so it should be sufficient
    with {:create_dir, :ok} <- {:create_dir, File.mkdir_p(emoji_path)},
         {:ls, {:ok, results}} <- {:ls, File.ls(emoji_path)} do
      {:ok, results |> Enum.reject(&Transaction.reserved?/1) |> Enum.sort()}
    else
      {:create_dir, {:error, e}} -> {:error, :create_dir, e}
      {:ls, {:error, e}} -> {:error, :ls, e}
    end
  end

  defp validate_downloadable(pack) do
    if downloadable?(pack), do: :ok, else: {:error, :cant_download}
  end

  defp copy_as(remote_pack, local_name) do
    path = path_join_name_safe(emoji_path(), local_name)

    %__MODULE__{
      name: local_name,
      path: path,
      files: remote_pack["files"],
      files_count: map_size(remote_pack["files"]),
      pack: remote_pack["pack"],
      pack_file: Path.join(path, "pack.json")
    }
  end

  defp unzip(archive, pack_info, remote_pack, local_pack) do
    with :ok <- File.mkdir_p(local_pack.path) do
      files = Enum.map(remote_pack["files"], fn {_, path} -> path end)
      # Fallback cannot contain a pack.json file
      files = if pack_info[:fallback], do: files, else: ["pack.json" | files]

      case SafeZip.unzip_data(archive, local_pack.path, files) do
        {:ok, _files} = result ->
          result

        {:error, reason} when reason in [:eacces, :enospc, :erofs, :enoent, :enotdir, :eio] ->
          {:error, {:file_error, reason}}

        _other ->
          {:error, :invalid_archive}
      end
    end
  end

  defp fetch_pack_info(remote_pack, uri, name) do
    case remote_pack["pack"] do
      %{"share-files" => true, "can-download" => true, "download-sha256" => sha} ->
        {:ok,
         %{
           sha: sha,
           url:
             uri
             |> remote_endpoint("/api/v1/pleroma/emoji/packs/archive", name: name)
             |> to_string()
         }}

      %{"fallback-src" => src, "fallback-src-sha256" => sha} when is_binary(src) ->
        {:ok,
         %{
           sha: sha,
           url: src,
           fallback: true
         }}

      _ ->
        {:error, "The pack was not set as shared and there is no fallback src to download from"}
    end
  end

  defp download_archive(url, sha) do
    with {:ok, checksum} <- decode_checksum(sha),
         {:ok, uri} <- remote_uri(url),
         {:ok, %{status: 200, body: archive}} when is_binary(archive) <-
           Pleroma.HTTP.get(to_string(uri)) do
      if checksum == :crypto.hash(:sha256, archive) do
        {:ok, archive}
      else
        {:error, :invalid_checksum}
      end
    else
      {:error, :invalid_checksum} = error -> error
      _other -> {:error, :download_failed}
    end
  end

  defp decode_checksum(sha) when is_binary(sha) and byte_size(sha) == 64 do
    case Base.decode16(sha, case: :mixed) do
      {:ok, checksum} when byte_size(checksum) == 32 -> {:ok, checksum}
      _other -> {:error, :invalid_checksum}
    end
  end

  defp decode_checksum(_sha), do: {:error, :invalid_checksum}

  defp fetch_archive(pack) do
    hash = :crypto.hash(:md5, File.read!(pack.pack_file))

    case @cachex.get!(:emoji_packs_cache, pack.name) do
      %{hash: ^hash, pack_data: archive} -> archive
      _ -> create_archive_and_cache(pack, hash)
    end
  end

  defp fallback_sha_changed?(pack, data) do
    source = data["fallback-src"]
    is_binary(source) and source != "" and source != pack.pack["fallback-src"]
  end

  defp update_sha_and_save_metadata(pack, data) do
    with {:ok, uri} <- remote_uri(data["fallback-src"]),
         {:ok, %{status: 200, body: zip}} when is_binary(zip) <-
           Pleroma.HTTP.get(to_string(uri)) do
      with_current_pack(pack, fn current ->
        with :ok <- validate_has_all_files(current, zip) do
          data
          |> Map.put("fallback-src-sha256", :sha256 |> :crypto.hash(zip) |> Base.encode16())
          |> do_locked_save_metadata(current)
        end
      end)
    else
      {:error, :invalid_url} = error -> error
      _ -> {:error, :download_failed}
    end
  end

  defp normalize_metadata(metadata) when is_map(metadata) do
    # OpenAPI-cast bodies use atoms; stored manifests and direct callers use
    # strings. Normalize without creating atoms or accepting ambiguous aliases.
    result =
      Enum.reduce_while(metadata, {:ok, %{}}, fn {key, value}, {:ok, normalized} ->
        key = if is_atom(key), do: Atom.to_string(key), else: key

        if is_binary(key) and String.valid?(key) and
             (not Map.has_key?(normalized, key) or normalized[key] == value) do
          {:cont, {:ok, Map.put(normalized, key, value)}}
        else
          {:halt, {:error, :invalid_metadata}}
        end
      end)

    with {:ok, normalized} <- result do
      case normalized["fallback-src"] do
        source when source in [nil, ""] ->
          {:ok, Map.delete(normalized, "fallback-src-sha256")}

        source when is_binary(source) ->
          with {:ok, uri} <- remote_uri(source) do
            {:ok, Map.put(normalized, "fallback-src", to_string(uri))}
          end

        _ ->
          {:error, :invalid_metadata}
      end
    end
  end

  defp normalize_metadata(_), do: {:error, :invalid_metadata}

  defp validate_has_all_files(pack, zip) do
    # Check if all files from the pack.json are in the archive
    eset =
      Enum.reduce(pack.files, MapSet.new(), fn
        {_, file}, s -> MapSet.put(s, to_charlist(file))
      end)

    if SafeZip.contains_all_data?(zip, eset),
      do: :ok,
      else: {:error, :incomplete}
  end

  defp path_join_name_safe(dir, name) do
    if to_string(name) != Path.basename(name) or name in ["..", ".", ""] do
      raise "Invalid or malicious pack name: #{name}"
    else
      Path.join(dir, name)
    end
  end

  defp path_join_safe(dir, path) do
    {:ok, safe_path} = Path.safe_relative(path)
    Path.join(dir, safe_path)
  end

  defp map_zip_emojies(zip_files) do
    Enum.reduce(zip_files, [], fn path, acc ->
      with(
        filename <- Path.basename(path),
        shortcode <- Path.basename(filename, Path.extname(filename)),
        # note: this only checks the shortcode, if an emoji already exists on the same path, but
        #       with a different shortcode, the existing one will be degraded to an alias of the new
        false <- Emoji.exist?(shortcode)
      ) do
        [%{path: path, filename: path, shortcode: shortcode} | acc]
      else
        _ -> acc
      end
    end)
  end

  # Fetch outside the coordinator and reload after releasing it. A synchronous
  # GenServer reload must not wait for a lock held by its own caller.
  def create(name), do: with_name(name, fn -> do_create(name) end)
  def delete(name), do: with_name(name, fn -> do_delete(name) end)
  def show(opts), do: Transaction.with_lock(emoji_path(), fn -> do_show(opts) end)
  def list_local(opts), do: Transaction.with_lock(emoji_path(), fn -> do_list_local(opts) end)
  def get_archive(name), do: with_name(name, fn -> do_get_archive(name) end)

  def import_from_filesystem do
    Transaction.with_lock(emoji_path(), fn ->
      with {:ok, _} <- Transaction.recover_pending(emoji_path()), do: do_import_from_filesystem()
    end)
  end

  def add_file(%Pack{} = pack, shortcode, filename, %Plug.Upload{} = file) do
    with_current_pack(pack, fn current ->
      do_locked_add_file(current, shortcode, filename, file)
    end)
    |> reload_result()
  end

  def delete_file(%Pack{} = pack, shortcode) do
    with_current_pack(pack, fn current -> do_locked_delete_file(current, shortcode) end)
    |> reload_result()
  end

  def update_file(%Pack{} = pack, shortcode, new_shortcode, new_filename, force) do
    with_current_pack(pack, fn current ->
      do_locked_update_file(current, shortcode, new_shortcode, new_filename, force)
    end)
    |> reload_result()
  end

  def save_metadata(metadata, %Pack{} = pack) do
    with_current_pack(pack, fn current -> do_locked_save_metadata(metadata, current) end)
  end

  def load_pack(name) when is_binary(name) do
    if String.valid?(name) and name != "" do
      Transaction.with_pack(emoji_path(), Path.basename(name), fn -> do_load_pack(name) end)
    else
      do_load_pack(name)
    end
  end

  def load_pack(name), do: do_load_pack(name)

  defp with_name(name, fun) when name in [nil, ""], do: fun.()
  defp with_name(name, fun), do: Transaction.with_pack(emoji_path(), name, fun)

  defp with_current_pack(pack, fun) do
    name = pack.name || (is_binary(pack.pack_file) && Path.basename(Path.dirname(pack.pack_file)))

    Transaction.with_pack(emoji_path(), name, fn ->
      with {:ok, current} <- do_load_pack(name), do: fun.(current)
    end)
  end

  defp reload_result({:ok, _} = result) do
    Emoji.reload()
    result
  end

  defp reload_result(error), do: error

  defp validate_archived_manifest(_stage, _remote, true), do: :ok

  defp validate_archived_manifest(stage, remote, _) do
    with {:ok, bytes} <- File.read(Path.join(stage, "pack.json")),
         {:ok, archived} <- Jason.decode(bytes),
         :ok <- validate_remote_pack(archived),
         true <- archived["files"] == remote["files"] do
      :ok
    else
      _ -> {:error, :invalid_archive}
    end
  end
end

# end of pack.ex
