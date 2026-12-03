# Unfathomably rich-media storage
# File: card.ex
# Purpose: Persist URL-keyed previews and serve cached cards.
# Responsibilities: Validated changesets, card lookups and backfill scheduling.
# Does not fetch metadata or publish stream updates itself.

defmodule Pleroma.Web.RichMedia.Card do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.HTML
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.Web.RichMedia.CardFields
  alias Pleroma.Web.RichMedia.Parser
  alias Pleroma.Workers.RichMediaWorker

  defp cache_provider, do: Pleroma.Config.get([:cachex, :provider], Cachex)
  @config_impl Application.compile_env(:pleroma, [__MODULE__, :config_impl], Pleroma.Config)

  @type t :: %Pleroma.Web.RichMedia.Card{}

  schema "rich_media_card" do
    field(:url_hash, :binary)
    field(:fields, :map)

    timestamps()
  end

  @doc false
  def changeset(card, attrs) do
    card
    |> cast(attrs, [:url_hash, :fields])
    |> normalize_fields()
    |> validate_required([:url_hash, :fields])
    |> unique_constraint(:url_hash)
  end

  @spec create(String.t(), map()) :: {:ok, t()} | {:error, :invalid_metadata | Ecto.Changeset.t()}
  def create(url, fields) when is_map(fields) do
    with true <- CardFields.valid_url?(url),
         %Ecto.Changeset{valid?: true} = changeset <-
           changeset(%__MODULE__{}, %{
             url_hash: url_to_hash(url),
             fields: Map.put_new(fields, "url", url)
           }) do
      Repo.insert(changeset, on_conflict: {:replace, [:fields]}, conflict_target: :url_hash)
    else
      _ -> {:error, :invalid_metadata}
    end
  end

  def create(_url, _fields), do: {:error, :invalid_metadata}

  defp normalize_fields(changeset) do
    with {:ok, fields} <- fetch_change(changeset, :fields),
         {:ok, fields} <- CardFields.normalize(fields) do
      put_change(changeset, :fields, fields)
    else
      :error -> changeset
      {:error, :invalid_metadata} -> add_error(changeset, :fields, "has invalid preview metadata")
    end
  end

  @spec delete(String.t()) :: {:ok, Ecto.Schema.t()} | {:error, Ecto.Changeset.t()} | :ok
  def delete(url) do
    if CardFields.valid_url?(url) do
      url_hash = url_to_hash(url)
      cache_provider().del(:rich_media_cache, url_hash)

      case get_by_url(url) do
        %__MODULE__{} = card -> Repo.delete(card)
        _ -> :ok
      end
    else
      :ok
    end
  end

  @spec get_by_url(String.t() | nil) :: t() | nil | :error
  def get_by_url(url) when is_binary(url) do
    with true <- CardFields.valid_url?(url),
         true <- @config_impl.get([:rich_media, :enabled]),
         host when is_binary(host) <- Pleroma.Instances.host(url),
         true <- host not in @config_impl.get([:rich_media, :ignore_hosts], []) do
      url |> url_to_hash() |> cached_card()
    else
      _ -> :error
    end
  end

  def get_by_url(nil), do: nil
  def get_by_url(_url), do: :error

  defp cached_card(url_hash) do
    case cache_provider().get(:rich_media_cache, url_hash) do
      {:ok, %__MODULE__{} = card} -> card
      {:ok, :error} -> :error
      _ -> stored_card(url_hash)
    end
  end

  defp stored_card(url_hash) do
    __MODULE__
    |> where(url_hash: ^url_hash)
    |> Repo.one()
    |> cache_stored_card(url_hash)
  end

  defp cache_stored_card(%__MODULE__{} = card, url_hash) do
    cache_provider().put(:rich_media_cache, url_hash, card)
    card
  end

  defp cache_stored_card(card, _url_hash), do: card

  @spec get_or_backfill_by_url(String.t(), keyword()) :: t() | nil
  def get_or_backfill_by_url(url, opts \\ []) do
    # Validate decoded input before URI parsing or an Oban JSONB argument write.
    with true <- CardFields.valid_url?(url),
         true <- @config_impl.get([:rich_media, :enabled]),
         host when is_binary(host) <- Pleroma.Instances.host(url),
         true <- host not in @config_impl.get([:rich_media, :ignore_hosts], []) do
      maybe_backfill_card(get_by_url(url), url, opts)
    else
      _ -> nil
    end
  end

  defp maybe_backfill_card(%__MODULE__{} = card, _url, _opts), do: card
  defp maybe_backfill_card(:error, _url, _opts), do: nil

  defp maybe_backfill_card(nil, url, opts) do
    activity_id = Keyword.get(opts, :activity_id, nil)
    stream = opts |> Keyword.get(:opts, %{}) |> Map.get(:stream, true)

    args = %{"op" => "backfill", "url" => url}
    args = if activity_id, do: Map.put(args, "activity_id", activity_id), else: args
    args = if stream == false, do: Map.put(args, "stream", false), else: args

    args |> RichMediaWorker.new() |> Oban.insert()
    nil
  end

  @spec get_by_object(Object.t()) :: t() | nil | :error
  def get_by_object(object) do
    case HTML.extract_first_external_url_from_object(object) do
      nil -> nil
      url -> get_or_backfill_by_url(url)
    end
  end

  @spec get_by_activity(Activity.t(), %{}) :: t() | nil | :error
  def get_by_activity(activity, opts \\ %{})

  # Fake/Draft activity
  def get_by_activity(%Activity{id: "pleroma:fakeid"} = activity, _opts) do
    with {_, true} <- {:config, @config_impl.get([:rich_media, :enabled])},
         %Object{} = object <- Object.normalize(activity, fetch: false),
         false <- sensitive?(object),
         true <- preview_candidate?(object),
         url when not is_nil(url) <- HTML.extract_first_external_url_from_object(object) do
      draft_card(get_by_url(url), url)
    else
      _ ->
        nil
    end
  end

  def get_by_activity(activity, opts) do
    with %Object{} = object <- Object.normalize(activity, fetch: false),
         false <- sensitive?(object),
         true <- preview_candidate?(object),
         {_, nil} <- {:cached, get_cached_url(object, activity.id)} do
      nil
    else
      true ->
        nil

      false ->
        nil

      {:cached, url} ->
        get_or_backfill_by_url(url, activity_id: activity.id, opts: opts)

      _ ->
        :error
    end
  end

  defp draft_card(%__MODULE__{} = card, _url), do: card

  defp draft_card(_cached, url) do
    # Draft rendering may fetch synchronously; ordinary status rendering only
    # schedules a backfill. Keep this existing boundary explicit.
    with {:ok, fields} <- Parser.parse(url),
         {:ok, card} <- create(url, fields) do
      card
    else
      _ -> nil
    end
  end

  @spec url_to_hash(String.t()) :: String.t()
  def url_to_hash(url) do
    digest = :crypto.hash(:sha256, url)
    Base.encode16(digest, case: :lower)
  end

  defp get_cached_url(object, activity_id) do
    key = "URL|#{activity_id}"

    cache_provider().fetch!(:scrubber_cache, key, fn _ ->
      url = HTML.extract_first_external_url_from_object(object)
      Activity.HTML.add_cache_key_for(activity_id, key)

      {:commit, url}
    end)
  end

  defp sensitive?(%Object{data: data}) when is_map(data) do
    data["sensitive"] == true || nsfw_tag?(data["tag"])
  end

  defp preview_candidate?(%Object{data: data}) when is_map(data) do
    not has_attachments?(data) and not has_quote?(data)
  end

  defp has_attachments?(%{"attachment" => attachments}) when is_list(attachments) do
    Enum.any?(attachments, &is_nil(HTML.link_attachment_url(&1)))
  end

  defp has_attachments?(_), do: false

  defp has_quote?(data) do
    Enum.any?(["quoteUrl", "quoteUri", "_misskey_quote"], fn key ->
      case Map.get(data, key) do
        value when is_binary(value) -> String.trim(value) != ""
        _ -> false
      end
    end)
  end

  defp nsfw_tag?(tags) when is_list(tags), do: Enum.any?(tags, &nsfw_tag?/1)

  defp nsfw_tag?(%{"name" => name}) when is_binary(name) do
    name
    |> String.trim_leading("#")
    |> String.downcase()
    |> Kernel.==("nsfw")
  end

  defp nsfw_tag?({_tag_text, tag}) when is_binary(tag), do: String.downcase(tag) == "nsfw"
  defp nsfw_tag?(tag) when is_binary(tag), do: String.downcase(tag) == "nsfw"
  defp nsfw_tag?(_), do: false
end

# end of card.ex
