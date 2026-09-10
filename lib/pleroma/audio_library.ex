# Unfathomably BE
# ----------------
#
# File: audio_library.ex
#
# Purpose:
#   Manage local Funkwhale-compatible music library actors.
#
# Responsibilities:
#   - create bounded local Library actors owned by an authenticated user
#   - list and authorize the owner's libraries without accepting actor URLs
#   - expose safe REST metadata for the Worlds audio workflow
#   - resolve the remote followers that need direct Audio delivery
#
# This file intentionally does not upload media, create Audio objects, or
# implement the public ActivityPub collection controller.

defmodule Pleroma.AudioLibrary do
  import Ecto.Query

  alias Pleroma.Constants
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User

  require Pleroma.Constants

  @maximum_name_length 160
  @maximum_description_length 2_000

  @spec create(User.t(), map()) :: {:ok, User.t()} | {:error, term()}
  def create(%User{} = owner, params) when is_map(params) do
    with {:ok, name} <- required_text(param(params, "name"), @maximum_name_length),
         {:ok, description} <-
           optional_text(param(params, "description"), @maximum_description_length),
         {:ok, keys} <- Pleroma.Keys.generate_rsa_pem() do
      nickname = library_nickname(owner)
      ap_id = User.ap_id(%User{nickname: nickname})

      library = %User{
        actor_type: "Library",
        ap_id: ap_id,
        attributed_to_address: owner.ap_id,
        bio: description,
        email: nil,
        follower_address: ap_id <> "/followers",
        following_address: ap_id <> "/following",
        invisible: true,
        is_active: true,
        is_approved: true,
        is_confirmed: true,
        is_discoverable: true,
        is_indexable: true,
        is_locked: false,
        keys: keys,
        last_refreshed_at: NaiveDateTime.utc_now(),
        local: true,
        name: name,
        nickname: nickname,
        outbox_address: ap_id <> "/library",
        raw_bio: description,
        uri: ap_id
      }

      case Repo.insert(library) do
        {:ok, %User{} = library} ->
          User.set_cache(library)
          {:ok, library}

        error ->
          error
      end
    end
  end

  def create(_owner, _params), do: {:error, :invalid_request}

  @spec list_owned(User.t()) :: [User.t()]
  def list_owned(%User{} = owner) do
    from(library in User,
      where:
        library.local == true and library.actor_type == "Library" and
          library.attributed_to_address == ^owner.ap_id,
      order_by: [asc: library.name, asc: library.id]
    )
    |> Repo.all()
  end

  @spec get_owned(User.t(), String.t()) :: {:ok, User.t()} | {:error, :forbidden | :not_found}
  def get_owned(%User{} = owner, identifier) when is_binary(identifier) do
    case User.get_by_id(identifier) do
      %User{local: true, actor_type: "Library", attributed_to_address: owner_ap_id} = library
      when owner_ap_id == owner.ap_id ->
        {:ok, library}

      %User{local: true, actor_type: "Library"} ->
        {:error, :forbidden}

      _ ->
        {:error, :not_found}
    end
  rescue
    Ecto.Query.CastError -> {:error, :not_found}
  end

  def get_owned(_owner, _identifier), do: {:error, :not_found}

  @spec get_local_by_nickname(String.t()) :: User.t() | nil
  def get_local_by_nickname(nickname) when is_binary(nickname) do
    case User.get_cached_by_nickname(nickname) do
      %User{local: true, actor_type: "Library"} = library -> library
      _ -> nil
    end
  end

  def get_local_by_nickname(_nickname), do: nil

  @spec audience(User.t() | nil) :: [String.t()]
  def audience(%User{actor_type: "Library", follower_address: address}) when is_binary(address),
    do: [address]

  def audience(_library), do: []

  @spec delivery_actor_ids(User.t() | nil) :: [String.t()]
  def delivery_actor_ids(%User{actor_type: "Library"} = library) do
    library
    |> User.get_external_followers()
    |> Enum.map(& &1.ap_id)
    |> Enum.filter(&is_binary/1)
    |> Enum.uniq()
  end

  def delivery_actor_ids(_library), do: []

  @spec item_count(User.t()) :: non_neg_integer()
  def item_count(%User{actor_type: "Library", ap_id: ap_id}) when is_binary(ap_id) do
    public_json = Jason.encode!([Constants.as_public()])

    query =
      from(object in Object,
        where: fragment("?->>'library' = ?", object.data, ^ap_id),
        where: fragment("?->>'type' = 'Audio'", object.data),
        where:
          fragment(
            "(?->'to') @> ?::jsonb OR (?->'cc') @> ?::jsonb",
            object.data,
            ^public_json,
            object.data,
            ^public_json
          ),
        select: count(object.id)
      )

    Repo.one(query) || 0
  end

  def item_count(_library), do: 0

  @spec render(User.t()) :: map()
  def render(%User{actor_type: "Library"} = library) do
    %{
      actor_url: library.ap_id,
      description: library.raw_bio || library.bio || "",
      id: library.id,
      item_count: item_count(library),
      name: library.name || library.nickname
    }
  end

  defp param(params, "name"), do: Map.get(params, "name") || Map.get(params, :name)

  defp param(params, "description"),
    do: Map.get(params, "description") || Map.get(params, :description)

  defp required_text(value, maximum) when is_binary(value) do
    value = String.trim(value)

    cond do
      value == "" -> {:error, :name_required}
      String.length(value) > maximum -> {:error, :name_too_long}
      true -> {:ok, value}
    end
  end

  defp required_text(_value, _maximum), do: {:error, :name_required}

  defp optional_text(nil, _maximum), do: {:ok, ""}

  defp optional_text(value, maximum) when is_binary(value) do
    value = String.trim(value)

    if String.length(value) <= maximum,
      do: {:ok, value},
      else: {:error, :description_too_long}
  end

  defp optional_text(_value, _maximum), do: {:error, :invalid_description}

  # Library nicknames are implementation identifiers, not user input. Stock
  # Funkwhale derives its local library UUID from the final actor URL segment,
  # so using an RFC 4122 identifier here keeps that native import path usable.
  defp library_nickname(%User{}), do: Ecto.UUID.generate()
end

# end of audio_library.ex
