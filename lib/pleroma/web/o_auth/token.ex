# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# credo:disable-for-this-file Credo.Check.Readability.PredicateFunctionNames

defmodule Pleroma.Web.OAuth.Token do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query

  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.OAuth.App
  alias Pleroma.Web.OAuth.Authorization
  alias Pleroma.Web.OAuth.Token
  alias Pleroma.Web.OAuth.Token.Query

  @type t :: %__MODULE__{}
  @derive {Inspect, except: [:token, :refresh_token]}

  schema "oauth_tokens" do
    field(:token, :string)
    field(:refresh_token, :string)
    field(:scopes, {:array, :string}, default: [])
    field(:valid_until, :naive_datetime_usec)
    belongs_to(:user, User, type: FlakeId.Ecto.CompatType)
    belongs_to(:app, App)

    timestamps()
  end

  def lifespan do
    Pleroma.Config.get!([:oauth2, :token_expires_in])
  end

  @doc "Gets token by unique access token"
  @spec get_by_token(String.t()) :: {:ok, t()} | {:error, :not_found}
  def get_by_token(token) do
    token
    |> Query.get_by_token()
    |> Repo.find_resource()
  end

  @doc "Gets token for app by access token"
  @spec get_by_token(App.t(), String.t()) :: {:ok, t()} | {:error, :not_found}
  def get_by_token(%App{id: app_id} = _app, token) do
    Query.get_by_app(app_id)
    |> Query.get_by_token(token)
    |> Repo.find_resource()
  end

  @doc "Gets token for app by refresh token"
  @spec get_by_refresh_token(App.t(), String.t()) :: {:ok, t()} | {:error, :not_found}
  def get_by_refresh_token(%App{id: app_id} = _app, token) do
    Query.get_by_app(app_id)
    |> Query.get_by_refresh_token(token)
    |> Query.preload([:user])
    |> Repo.find_resource()
  end

  @spec exchange_token(App.t(), Authorization.t(), map()) ::
          {:ok, Token.t()} | {:error, Changeset.t() | atom() | String.t()}
  def exchange_token(app, auth, params \\ %{}) do
    with :ok <- Authorization.validate_exchange(auth, params),
         {:ok, auth} <- Authorization.use_token(auth),
         true <- auth.app_id == app.id do
      user = if auth.user_id, do: User.get_cached_by_id(auth.user_id), else: %User{}

      create(
        app,
        user,
        %{scopes: auth.scopes}
      )
    end
  end

  defp put_token(changeset) do
    changeset
    |> change(%{token: Token.Utils.generate_token()})
    |> validate_required([:token])
    |> unique_constraint(:token)
  end

  defp put_refresh_token(changeset, attrs) do
    refresh_token = Map.get(attrs, :refresh_token, Token.Utils.generate_token())

    changeset
    |> change(%{refresh_token: refresh_token})
    |> validate_required([:refresh_token])
    |> unique_constraint(:refresh_token)
  end

  defp put_valid_until(changeset, attrs) do
    valid_until =
      Map.get(attrs, :valid_until, NaiveDateTime.add(NaiveDateTime.utc_now(), lifespan()))

    changeset
    |> change(%{valid_until: valid_until})
    |> validate_required([:valid_until])
  end

  @spec create(App.t(), User.t(), map()) :: {:ok, Token.t()} | {:error, Changeset.t()}
  def create(%App{} = app, %User{} = user, attrs \\ %{}) do
    with {:ok, token} <- do_create(app, user, attrs) do
      if Pleroma.Config.get([:oauth2, :clean_expired_tokens]) do
        Pleroma.Workers.PurgeExpiredToken.enqueue(%{
          token_id: token.id,
          valid_until: DateTime.from_naive!(token.valid_until, "Etc/UTC"),
          mod: __MODULE__
        })
      end

      {:ok, token}
    end
  end

  defp do_create(app, user, attrs) do
    %__MODULE__{user_id: user.id, app_id: app.id}
    |> cast(%{scopes: attrs[:scopes] || app.scopes}, [:scopes])
    |> validate_required([:scopes, :app_id])
    |> put_valid_until(attrs)
    |> put_token()
    |> put_refresh_token(attrs)
    |> Repo.insert()
  end

  @doc "Deletes the oldest active OAuth sessions above the per-user limit."
  @spec prune_excess_active_tokens(pos_integer()) :: non_neg_integer()
  def prune_excess_active_tokens(limit) when is_integer(limit) and limit > 0 do
    now = NaiveDateTime.utc_now()

    ranked_tokens =
      from(token in Token,
        where:
          not is_nil(token.user_id) and
            (is_nil(token.valid_until) or token.valid_until > ^now),
        windows: [
          user_tokens: [
            partition_by: token.user_id,
            order_by: [desc: token.inserted_at, desc: token.id]
          ]
        ],
        select: %{id: token.id, position: over(row_number(), :user_tokens)}
      )

    tokens =
      Token
      |> join(:inner, [token], ranked in subquery(ranked_tokens), on: ranked.id == token.id)
      |> where([_token, ranked], ranked.position > ^limit)
      |> Repo.all()

    Enum.each(tokens, &Pleroma.Web.Streamer.close_streams_by_oauth_token/1)

    case Enum.map(tokens, & &1.id) do
      [] ->
        0

      token_ids ->
        {count, _} = Token |> where([token], token.id in ^token_ids) |> Repo.delete_all()
        count
    end
  end

  def delete_user_tokens(%User{id: user_id}) do
    query = Query.get_by_user(user_id)

    query
    |> Repo.all()
    |> Enum.each(&Pleroma.Web.Streamer.close_streams_by_oauth_token/1)

    Repo.delete_all(query)
  end

  def delete_user_token(%User{id: user_id}, token_id) do
    query = Query.get_by_user(user_id) |> Query.get_by_id(token_id)
    token = Repo.one(query)
    result = Repo.delete_all(query)

    case {result, token} do
      {{count, _}, %Token{} = token} when count > 0 ->
        Pleroma.Web.Streamer.close_streams_by_oauth_token(token)

      _ ->
        :ok
    end

    result
  end

  def get_user_tokens(%User{id: user_id}) do
    Query.get_by_user(user_id)
    |> Query.preload([:app])
    |> Repo.all()
  end

  def is_expired?(%__MODULE__{valid_until: valid_until}) do
    NaiveDateTime.diff(NaiveDateTime.utc_now(), valid_until) > 0
  end

  def is_expired?(_), do: false
end
