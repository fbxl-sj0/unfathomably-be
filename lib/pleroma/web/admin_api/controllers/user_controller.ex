# Pleroma: A lightweight social networking server
# Copyright Ã‚Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: lib/pleroma/web/admin_api/controllers/user_controller.ex
# Purpose: Serve authorized account administration requests.
# Responsibilities: Validate targets and report actual moderation outcomes.
# This file does not define ActivityPub ownership or execute slow cleanup jobs.

# credo:disable-for-this-file Credo.Check.Readability.PredicateFunctionNames

defmodule Pleroma.Web.AdminAPI.UserController do
  use Pleroma.Web, :controller

  alias Pleroma.ModerationLog
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.AdminAPI
  alias Pleroma.Web.AdminAPI.Search
  alias Pleroma.Web.ControllerHelper
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  @users_page_size 50

  plug(Pleroma.Web.ApiSpec.CastAndValidate)

  plug(
    OAuthScopesPlug,
    %{scopes: ["admin:read:accounts"]}
    when action in [:index, :show]
  )

  plug(
    OAuthScopesPlug,
    %{scopes: ["admin:write:accounts"]}
    when action in [
           :delete,
           :create,
           :toggle_activation,
           :activate,
           :deactivate,
           :approve,
           :suggest,
           :unsuggest
         ]
  )

  plug(
    OAuthScopesPlug,
    %{scopes: ["admin:write:follows"]}
    when action in [:follow, :unfollow]
  )

  action_fallback(AdminAPI.FallbackController)

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.Admin.UserOperation

  defp fetch_integer_param(params, name, default),
    do: ControllerHelper.fetch_integer_param(params, name, default)

  def delete(conn, %{nickname: nickname}) do
    conn
    |> Map.put(:body_params, %{"nicknames" => [nickname]})
    |> delete(%{})
  end

  def delete(%{assigns: %{user: admin}} = conn, _) do
    nicknames = body_param(conn, :nicknames) || []
    users = Enum.map(nicknames, &User.get_cached_by_nickname/1)

    cond do
      Enum.any?(users, &is_nil/1) ->
        {:error, :not_found}

      not Enum.all?(users, &is_higher_role(admin, &1)) ->
        {:error, :forbidden}

      true ->
        case delete_users(admin, users) do
          {:ok, deleted_users} ->
            log_deleted_users(admin, deleted_users)
            json(conn, nicknames)

          {:error, deleted_users} ->
            log_deleted_users(admin, deleted_users)
            {:error, dgettext("errors", "Could not delete all requested accounts")}
        end
    end
  end

  # Each pipeline commits its own deletion and can enqueue federation work.
  # Preserve that existing per-account behavior rather than rolling back a
  # surrounding batch after streams or caches have already changed. Stop at
  # the first failure and retain an audit trail for completed removals only.
  defp delete_users(admin, users) do
    users
    |> Enum.reduce_while({:ok, []}, fn user, {:ok, deleted_users} ->
      with {:ok, delete_data, _} <- Builder.delete(admin, user.ap_id),
           {:ok, _activity, _meta} <- Pipeline.common_pipeline(delete_data, local: true) do
        {:cont, {:ok, [user | deleted_users]}}
      else
        _ -> {:halt, {:error, deleted_users}}
      end
    end)
    |> case do
      {result, deleted_users} -> {result, Enum.reverse(deleted_users)}
    end
  end

  defp log_deleted_users(_admin, []), do: :ok

  defp log_deleted_users(admin, users) do
    ModerationLog.insert_log(%{actor: admin, subject: users, action: "delete"})
  end

  # true if actor is greater OR EQUAL in role to target
  defp is_higher_role(%User{} = actor, %User{} = target) do
    role_weight(actor) >= role_weight(target)
  end

  defp role_weight(%User{is_admin: true}), do: 2
  defp role_weight(%User{is_moderator: true}), do: 1
  defp role_weight(_), do: 0

  def follow(%{assigns: %{user: admin}} = conn, _) do
    follower_nick = body_param(conn, :follower)
    followed_nick = body_param(conn, :followed)

    with %User{} = follower <- User.get_cached_by_nickname(follower_nick),
         %User{} = followed <- User.get_cached_by_nickname(followed_nick) do
      User.follow(follower, followed)

      ModerationLog.insert_log(%{
        actor: admin,
        followed: followed,
        follower: follower,
        action: "follow"
      })
    end

    json(conn, "ok")
  end

  def unfollow(%{assigns: %{user: admin}} = conn, _) do
    follower_nick = body_param(conn, :follower)
    followed_nick = body_param(conn, :followed)

    with %User{} = follower <- User.get_cached_by_nickname(follower_nick),
         %User{} = followed <- User.get_cached_by_nickname(followed_nick) do
      User.unfollow(follower, followed)

      ModerationLog.insert_log(%{
        actor: admin,
        followed: followed,
        follower: follower,
        action: "unfollow"
      })
    end

    json(conn, "ok")
  end

  def create(%{assigns: %{user: admin}} = conn, _) do
    users = body_param(conn, :users) || []

    changesets =
      users
      |> Enum.map(fn user ->
        nickname = map_param(user, :nickname)
        email = map_param(user, :email)
        password = map_param(user, :password)

        user_data = %{
          nickname: nickname,
          name: nickname,
          email: email,
          password: password,
          password_confirmation: password,
          bio: "."
        }

        User.register_changeset(%User{}, user_data, need_confirmation: false)
      end)
      |> Enum.reduce(Ecto.Multi.new(), fn changeset, multi ->
        Ecto.Multi.insert(multi, Ecto.UUID.generate(), changeset)
      end)

    case Pleroma.Repo.transaction(changesets) do
      {:ok, users_map} ->
        users =
          users_map
          |> Map.values()
          |> Enum.map(fn user ->
            {:ok, user} = User.post_register_action(user)

            user
          end)

        ModerationLog.insert_log(%{
          actor: admin,
          subjects: users,
          action: "create"
        })

        render(conn, "created_many.json", users: users)

      {:error, id, changeset, _} ->
        changesets =
          Enum.map(changesets.operations, fn
            {^id, {:changeset, _current_changeset, _}} ->
              changeset

            {_, {:changeset, current_changeset, _}} ->
              current_changeset
          end)

        conn
        |> put_status(:conflict)
        |> render("create_errors.json", changesets: changesets)
    end
  end

  def show(%{assigns: %{user: admin}} = conn, %{nickname: nickname}) do
    with %User{} = user <- User.get_cached_by_nickname_or_id(nickname, for: admin) do
      render(conn, "show.json", %{user: user})
    else
      _ -> {:error, :not_found}
    end
  end

  def toggle_activation(%{assigns: %{user: admin}} = conn, %{nickname: nickname}) do
    user = User.get_cached_by_nickname(nickname)

    {:ok, updated_user} = User.set_activation(user, !user.is_active)

    action = if !user.is_active, do: "activate", else: "deactivate"

    ModerationLog.insert_log(%{
      actor: admin,
      subject: [user],
      action: action
    })

    render(conn, "show.json", user: updated_user)
  end

  def activate(%{assigns: %{user: admin}} = conn, _) do
    nicknames = body_param(conn, :nicknames) || []
    users = Enum.map(nicknames, &User.get_cached_by_nickname/1)
    {:ok, updated_users} = User.set_activation(users, true)

    ModerationLog.insert_log(%{
      actor: admin,
      subject: users,
      action: "activate"
    })

    render(conn, "index.json", users: updated_users)
  end

  def deactivate(%{assigns: %{user: admin}} = conn, _) do
    nicknames = body_param(conn, :nicknames) || []
    users = Enum.map(nicknames, &User.get_cached_by_nickname/1)
    {:ok, updated_users} = User.set_activation(users, false)

    ModerationLog.insert_log(%{
      actor: admin,
      subject: users,
      action: "deactivate"
    })

    render(conn, "index.json", users: updated_users)
  end

  def approve(%{assigns: %{user: admin}} = conn, _) do
    nicknames = body_param(conn, :nicknames) || []
    users = Enum.map(nicknames, &User.get_cached_by_nickname/1)
    {:ok, updated_users} = User.approve(users)

    ModerationLog.insert_log(%{
      actor: admin,
      subject: users,
      action: "approve"
    })

    render(conn, "index.json", users: updated_users)
  end

  def suggest(%{assigns: %{user: admin}} = conn, _) do
    nicknames = body_param(conn, :nicknames) || []
    users = Enum.map(nicknames, &User.get_cached_by_nickname/1)
    {:ok, updated_users} = User.set_suggestion(users, true)

    ModerationLog.insert_log(%{
      actor: admin,
      subject: users,
      action: "add_suggestion"
    })

    render(conn, "index.json", users: updated_users)
  end

  def unsuggest(%{assigns: %{user: admin}} = conn, _) do
    nicknames = body_param(conn, :nicknames) || []
    users = Enum.map(nicknames, &User.get_cached_by_nickname/1)
    {:ok, updated_users} = User.set_suggestion(users, false)

    ModerationLog.insert_log(%{
      actor: admin,
      subject: users,
      action: "remove_suggestion"
    })

    render(conn, "index.json", users: updated_users)
  end

  def index(conn, params) do
    {page, page_size} = page_params(params)
    filters = maybe_parse_filters(params[:filters])

    search_params =
      %{
        query: params[:query],
        page: page,
        page_size: page_size,
        tags: params[:tags],
        name: params[:name],
        email: params[:email],
        actor_types: params[:actor_types]
      }
      |> Map.merge(filters)

    with {:ok, users, count} <- Search.user(search_params) do
      render(conn, "index.json", users: users, count: count, page_size: page_size)
    end
  end

  @filters ~w(local external active deactivated need_approval unconfirmed is_admin is_moderator)

  @spec maybe_parse_filters(String.t()) :: %{required(String.t()) => true} | %{}
  defp maybe_parse_filters(filters) when is_nil(filters) or filters == "", do: %{}

  defp maybe_parse_filters(filters) do
    filters
    |> String.split(",")
    |> Enum.filter(&Enum.member?(@filters, &1))
    |> Map.new(&{String.to_existing_atom(&1), true})
  end

  defp page_params(params) do
    {
      fetch_integer_param(params, :page, 1),
      fetch_integer_param(params, :page_size, @users_page_size)
    }
  end

  defp body_param(%Plug.Conn{body_params: body_params}, key) do
    Map.get(body_params, key) || Map.get(body_params, Atom.to_string(key))
  end

  defp map_param(map, key) do
    Map.get(map, key) || Map.get(map, Atom.to_string(key))
  end
end

# end of lib/pleroma/web/admin_api/controllers/user_controller.ex
