# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# credo:disable-for-this-file Credo.Check.Readability.PredicateFunctionNames

# File: emoji.ex
# Owns the loaded cache and bounded recovery timer, not pack writes.

defmodule Pleroma.Emoji do
  @moduledoc """
  This GenServer stores in an ETS table the list of the loaded emojis,
  and also allows to reload the list at runtime.
  """
  use GenServer

  require Logger

  alias Pleroma.Emoji.Combinations
  alias Pleroma.Emoji.Loader
  alias Pleroma.Emoji.Pack.Transaction
  alias Pleroma.Utils.URIEncoding
  alias Pleroma.Web.Endpoint

  # Recovery is bounded and never polls federation peers.
  @pack_janitor_interval :timer.minutes(10)

  @ets __MODULE__.Ets
  @ets_options [
    :ordered_set,
    :protected,
    :named_table,
    {:read_concurrency, true}
  ]

  defstruct [:code, :file, :tags, :safe_code, :safe_file]

  @type t :: %__MODULE__{}

  @doc "Build emoji struct"
  def build({code, file, tags}) do
    %__MODULE__{
      code: code,
      file: file,
      tags: tags,
      safe_code: Pleroma.HTML.strip_tags(code),
      safe_file: Pleroma.HTML.strip_tags(file)
    }
  end

  def build({code, file}), do: build({code, file, []})

  @doc false
  def start_link(_) do
    GenServer.start_link(__MODULE__, [], name: __MODULE__)
  end

  @doc "Reloads the emojis from disk."
  @spec reload() :: :ok
  def reload do
    GenServer.call(__MODULE__, :reload)
  end

  @doc "Returns the path of the emoji `name`."
  @spec get(String.t()) :: String.t() | nil
  def get(name) do
    name = maybe_strip_name(name)

    case :ets.lookup(@ets, name) do
      [{_, path}] -> path
      _ -> nil
    end
  end

  @spec exist?(String.t()) :: boolean()
  def exist?(name), do: not is_nil(get(name))

  @doc "Returns all the emojos!!"
  @spec get_all() :: list({String.t(), String.t(), String.t()})
  def get_all do
    :ets.tab2list(@ets)
  end

  @doc "Returns whether an emoji entry can produce a usable client media URL."
  @spec renderable?({String.t(), t()}) :: boolean()
  def renderable?({_shortcode, %__MODULE__{file: file}}), do: renderable_file?(file)
  def renderable?(_entry), do: false

  defp renderable_file?(file) when is_binary(file) do
    case String.trim(file) do
      "" ->
        false

      value ->
        http_url?(value) or local_media_path?(value)
    end
  end

  defp renderable_file?(_file), do: false

  defp http_url?(url) when is_binary(url) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host, userinfo: nil}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        true

      _ ->
        false
    end
  rescue
    URI.Error -> false
  end

  defp http_url?(_url), do: false

  defp local_media_path?(path) when is_binary(path) do
    case URI.parse(path) do
      %URI{scheme: nil, host: nil, userinfo: nil, path: parsed_path}
      when is_binary(parsed_path) and parsed_path != "" ->
        not String.starts_with?(parsed_path, ["//", "\\\\"])

      _ ->
        false
    end
  rescue
    URI.Error -> false
  end

  defp local_media_path?(_path), do: false

  @doc "Clear out old emojis"
  def clear_all, do: :ets.delete_all_objects(@ets)

  @doc false
  def init(_) do
    @ets = :ets.new(@ets, @ets_options)
    GenServer.cast(self(), :reload)
    Process.send_after(self(), :pack_transaction_janitor, @pack_janitor_interval)
    {:ok, nil}
  end

  @doc false
  def handle_cast(:reload, state) do
    reload_from_disk()
    {:noreply, state}
  end

  @doc false
  def handle_call(:reload, _from, state) do
    reload_from_disk()
    {:reply, :ok, state}
  end

  @doc false
  def terminate(_, _) do
    :ok
  end

  @doc false
  def code_change(_old_vsn, state, _extra) do
    reload_from_disk()
    {:ok, state}
  end

  @doc false
  def handle_info(:pack_transaction_janitor, state) do
    case Transaction.recover_pending(emoji_root()) do
      {:error, {:pack_recovery_partial, reason, recovered}} ->
        Logger.error(
          "Emoji pack recovery retained a conflict after recovering #{recovered} packs: #{inspect(reason)}"
        )

        reload_from_disk()

      {:ok, recovered} when recovered > 0 ->
        reload_from_disk()

      {:ok, _} ->
        :ok

      {:error, reason} ->
        Logger.error("Emoji pack recovery needs attention: #{inspect(reason)}")
    end

    Process.send_after(self(), :pack_transaction_janitor, @pack_janitor_interval)
    {:noreply, state}
  end

  defp reload_from_disk do
    root = emoji_root()

    Transaction.with_lock(root, fn ->
      case Transaction.recover_pending(root) do
        {:ok, _} ->
          :ok

        {:error, reason} ->
          Logger.error("Emoji pack recovery needs attention: #{inspect(reason)}")
      end

      update_emojis(Loader.load())
    end)
  end

  defp emoji_root, do: Path.join(Pleroma.Config.get!([:instance, :static_dir]), "emoji")

  defp update_emojis(emojis) do
    wanted = MapSet.new(emojis, &elem(&1, 0))
    existing = :ets.tab2list(@ets)
    :ets.insert(@ets, emojis)
    # Retire absent keys after insertion, without emptying the whole cache.
    Enum.each(existing, fn entry ->
      key = elem(entry, 0)
      unless MapSet.member?(wanted, key), do: :ets.delete(@ets, key)
    end)
  end

  @external_resource "lib/pleroma/emoji-test.txt"

  regional_indicators =
    Enum.map(127_462..127_487, fn codepoint ->
      <<codepoint::utf8>>
    end)

  emojis =
    @external_resource
    |> File.read!()
    |> String.split("\n")
    |> Enum.filter(fn line ->
      line != "" and not String.starts_with?(line, "#") and
        String.contains?(line, "fully-qualified")
    end)
    |> Enum.map(fn line ->
      line
      |> String.split(";", parts: 2)
      |> hd()
      |> String.trim()
      |> String.split()
      |> Enum.map(fn codepoint ->
        <<String.to_integer(codepoint, 16)::utf8>>
      end)
      |> Enum.join()
    end)
    |> Enum.uniq()

  emojis = emojis ++ regional_indicators

  for emoji <- emojis do
    def is_unicode_emoji?(unquote(emoji)), do: true
  end

  def is_unicode_emoji?(_), do: false

  @emoji_regex ~r/:[A-Za-z0-9_+-]+(@.+)?:/

  def is_custom_emoji?(s) when is_binary(s), do: Regex.match?(@emoji_regex, s)

  def is_custom_emoji?(_), do: false

  def maybe_strip_name(name) when is_binary(name), do: String.trim(name, ":")

  def maybe_strip_name(name), do: name

  def maybe_quote(name) when is_binary(name) do
    if is_unicode_emoji?(name) do
      name
    else
      if String.starts_with?(name, ":") do
        name
      else
        ":#{name}:"
      end
    end
  end

  def maybe_quote(name), do: name

  def emoji_url(%{"type" => "EmojiReact", "content" => emoji, "tag" => tags})
      when is_binary(emoji) and is_list(tags) do
    emoji = maybe_strip_name(emoji)

    case Enum.find(tags, fn
           %{"type" => "Emoji", "name" => name} when is_binary(name) -> name == emoji
           _ -> false
         end) do
      %{"icon" => %{"url" => url}} when is_binary(url) ->
        if http_url?(url), do: url, else: nil

      _ ->
        nil
    end
  end

  def emoji_url(_), do: nil

  @spec local_url(String.t() | nil) :: String.t() | nil
  def local_url(nil), do: nil

  def local_url("http" <> _ = url) do
    URIEncoding.encode_url(url)
  end

  def local_url("/" <> _ = path) do
    path = URIEncoding.encode_url(path, bypass_parse: true, bypass_decode: true)
    Endpoint.url() <> path
  end

  def local_url(path) when is_binary(path), do: local_url("/" <> path)

  def build_emoji_tag({name, url}) do
    url = URIEncoding.encode_url(url)

    %{
      "icon" => %{"url" => "#{url}", "type" => "Image"},
      "name" => ":" <> name <> ":",
      "type" => "Emoji",
      "updated" => "1970-01-01T00:00:00Z",
      "id" => url
    }
  end

  def emoji_name_with_instance(name, url) do
    url = url |> URI.parse() |> Map.get(:host)
    "#{name}@#{url}"
  end

  emoji_qualification_map =
    emojis
    |> Enum.filter(&String.contains?(&1, "\uFE0F"))
    |> Combinations.variate_emoji_qualification()

  for {qualified, unqualified_list} <- emoji_qualification_map do
    for unqualified <- unqualified_list do
      def fully_qualify_emoji(unquote(unqualified)), do: unquote(qualified)
    end
  end

  def fully_qualify_emoji(emoji), do: emoji
end

# end of emoji.ex
