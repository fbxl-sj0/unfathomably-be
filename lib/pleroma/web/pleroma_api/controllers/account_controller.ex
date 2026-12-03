# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Unfathomably BE: account_controller.ex
# Serve scoped account operations and privacy-preserving confirmation requests.
# Does not authorize registration or implement email transport.

defmodule Pleroma.Web.PleromaAPI.AccountController do
  use Pleroma.Web, :controller
  alias Pleroma.Web.ControllerHelper
  import Ecto.Query, only: [order_by: 2]

  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.MastodonAPI.StatusView
  alias Pleroma.Web.Plugs.OAuthScopesPlug
  alias Pleroma.Web.Plugs.RateLimiter

  require Pleroma.Constants

  plug(
    Majic.Plug,
    [pool: Pleroma.MajicPool] when action in [:update_avatar, :update_background, :update_banner]
  )

  plug(
    OpenApiSpex.Plug.PutApiSpec,
    [module: Pleroma.Web.ApiSpec] when action == :confirmation_resend
  )

  plug(Pleroma.Web.ApiSpec.CastAndValidate)

  plug(:skip_auth when action == :confirmation_resend)

  plug(
    OAuthScopesPlug,
    %{scopes: ["follow", "write:follows"]} when action in [:subscribe, :unsubscribe]
  )

  plug(
    OAuthScopesPlug,
    %{scopes: ["read:favourites"], fallback: :proceed_unauthenticated} when action == :favourites
  )

  plug(
    OAuthScopesPlug,
    %{fallback: :proceed_unauthenticated, scopes: ["read:accounts"]}
    when action == :endorsements
  )

  plug(
    OAuthScopesPlug,
    %{scopes: ["read:accounts"]} when action == :birthdays
  )

  plug(RateLimiter, [name: :account_confirmation_resend] when action == :confirmation_resend)

  plug(:normalize_confirmation_target when action == :confirmation_resend)

  plug(
    RateLimiter,
    [
      name: :account_confirmation_resend_target,
      params: ["confirmation_identity"],
      identity: :params
    ]
    when action == :confirmation_resend
  )

  plug(:restore_confirmation_target when action == :confirmation_resend)

  plug(
    :assign_account_by_id
    when action in [:favourites, :endorsements, :subscribe, :unsubscribe]
  )

  defdelegate open_api_operation(action), to: Pleroma.Web.ApiSpec.PleromaAccountOperation
  defp json_response(conn, status, json), do: ControllerHelper.json_response(conn, status, json)

  defp add_link_headers(conn, entries), do: ControllerHelper.add_link_headers(conn, entries)

  defp embed_relationships?(params), do: ControllerHelper.embed_relationships?(params)

  defp assign_account_by_id(conn, opts), do: ControllerHelper.assign_account_by_id(conn, opts)

  @doc "POST /api/v1/pleroma/accounts/confirmation_resend"
  def confirmation_resend(conn, params) do
    case confirmation_target(params) do
      target when is_binary(target) ->
        case User.get_by_nickname_or_email(target) do
          %User{local: true, is_active: true} = user ->
            User.maybe_send_confirmation_email(user)

          _ ->
            :ok
        end

      _ ->
        :ok
    end

    # The acknowledgement must not reveal whether a private email exists,
    # whether it is already confirmed, or whether the account is unavailable.
    json_response(conn, :no_content, "")
  end

  @doc "GET /api/v1/pleroma/accounts/:id/favourites"
  def favourites(%{assigns: %{account: %{hide_favorites: true}}} = conn, _params) do
    render_error(conn, :forbidden, "Can't get favorites")
  end

  def favourites(%{assigns: %{user: for_user, account: user}} = conn, params) do
    params =
      params
      |> Map.put(:type, "Create")
      |> Map.put(:favorited_by, user.ap_id)
      |> Map.put(:blocking_user, for_user)

    recipients =
      if for_user do
        [Pleroma.Constants.as_public()] ++ [for_user.ap_id | User.following(for_user)]
      else
        [Pleroma.Constants.as_public()]
      end

    activities =
      recipients
      |> ActivityPub.fetch_activities(params)
      |> Enum.reverse()

    conn
    |> add_link_headers(activities)
    |> put_view(StatusView)
    |> render("index.json",
      activities: activities,
      for: for_user,
      as: :activity
    )
  end

  @doc "GET /api/v1/pleroma/accounts/:id/endorsements"
  def endorsements(%{assigns: %{user: for_user, account: user}} = conn, params) do
    users =
      user
      |> User.endorsed_users_relation(_restrict_deactivated = true)
      |> order_by(asc: :id)
      |> Pleroma.Repo.all()

    conn
    |> render("index.json",
      for: for_user,
      users: users,
      as: :user,
      embed_relationships: embed_relationships?(params)
    )
  end

  @doc "POST /api/v1/pleroma/accounts/:id/subscribe"
  def subscribe(%{assigns: %{user: user, account: subscription_target}} = conn, _params) do
    with {:ok, _subscription} <- User.subscribe(user, subscription_target) do
      render(conn, "relationship.json", user: user, target: subscription_target)
    else
      {:error, message} -> json_response(conn, :forbidden, %{error: message})
    end
  end

  @doc "POST /api/v1/pleroma/accounts/:id/unsubscribe"
  def unsubscribe(%{assigns: %{user: user, account: subscription_target}} = conn, _params) do
    with {:ok, _subscription} <- User.unsubscribe(user, subscription_target) do
      render(conn, "relationship.json", user: user, target: subscription_target)
    else
      {:error, message} -> json_response(conn, :forbidden, %{error: message})
    end
  end

  @doc "GET /api/v1/pleroma/birthdays"
  def birthdays(%{assigns: %{user: %User{} = user}} = conn, %{day: day, month: month} = _params) do
    birthdays =
      User.get_friends_birthdays_query(user, day, month)
      |> Pleroma.Repo.all()

    conn
    |> render("index.json",
      for: user,
      users: birthdays,
      as: :user
    )
  end

  # The target limiter hashes conn.params. Restore the submitted values before lookup.
  defp normalize_confirmation_target(%{params: params} = conn, _opts) when is_map(params) do
    target = confirmation_target(params)

    # Hash only the target that the action actually uses. Varying an ignored
    # nickname alongside the same email must not create another mail budget.
    identity =
      if target, do: String.downcase(target), else: "invalid:#{inspect(conn.remote_ip)}"

    conn
    |> Plug.Conn.put_private(:confirmation_target_original_params, params)
    |> Map.put(:params, Map.put(params, "confirmation_identity", identity))
  end

  defp normalize_confirmation_target(conn, _opts), do: conn

  defp restore_confirmation_target(conn, _opts) do
    case conn.private[:confirmation_target_original_params] do
      nil -> conn
      params -> %{conn | params: params}
    end
  end

  defp confirmation_target(params) do
    Enum.find_value([:email, :nickname], fn key ->
      case Map.get(params, key) || Map.get(params, Atom.to_string(key)) do
        value when is_binary(value) ->
          case String.trim(value) do
            "" -> nil
            target -> target
          end

        _ ->
          nil
      end
    end)
  end
end

# end of account_controller.ex
