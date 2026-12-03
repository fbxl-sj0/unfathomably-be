# Unfathomably group API
# File: federated_group_controller.ex
# Purpose: Serve local and federated group workflows and client errors.
# This controller does not own admission locks, persistence or protocol publication.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.MastodonAPI.FederatedGroupController do
  use Pleroma.Web, :controller

  alias Pleroma.GroupMembership
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.GroupModeration
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.FederatedTarget
  alias Pleroma.Web.MastodonAPI.AccountView
  alias Pleroma.Web.MastodonAPI.FederatedTargetView
  alias Pleroma.Web.Plugs.OAuthScopesPlug

  plug(
    OAuthScopesPlug,
    %{scopes: ["read:accounts", "read:follows"]}
    when action in [:index, :search, :discover, :membership_requests, :blocks]
  )

  plug(
    OAuthScopesPlug,
    %{scopes: ["read:accounts", "read:follows"], fallback: :proceed_unauthenticated}
    when action in [:relationships]
  )

  plug(
    OAuthScopesPlug,
    %{scopes: ["read:accounts", "read:follows"], fallback: :proceed_unauthenticated}
    when action in [:show, :lookup, :preview, :memberships]
  )

  plug(
    OAuthScopesPlug,
    %{scopes: ["follow", "write:follows"]} when action in [:join, :leave, :follow, :unfollow]
  )

  plug(
    OAuthScopesPlug,
    %{scopes: ["write", "write:accounts"]}
    when action in [
           :create,
           :update,
           :delete,
           :authorize_membership_request,
           :reject_membership_request,
           :promote,
           :demote,
           :kick,
           :block,
           :unblock
         ]
  )

  @doc "POST /api/v1/groups"
  def create(%{assigns: %{user: user}} = conn, params) do
    case FederatedTarget.create_local_group(user, params) do
      {:ok, %User{} = group} ->
        conn
        |> put_view(FederatedTargetView)
        |> render("group.json", group: group, for: user)

      {:error, {:group_limit_reached, limit}} ->
        render_error(
          conn,
          :unprocessable_entity,
          "You have reached the limit of %{limit} owned groups",
          %{limit: limit}
        )

      {:error, :owner_not_found} ->
        render_error(conn, :not_found, "Record not found")

      {:error, :forbidden} ->
        render_error(conn, :forbidden, "Only active local accounts can create groups")

      {:error, reason} when reason in [:invalid_group_limit, :invalid_group_setup_repository] ->
        render_error(
          conn,
          :service_unavailable,
          "Group creation is unavailable due to configuration"
        )

      {:error, :nickname_taken} ->
        render_error(conn, :bad_request, "Group name is already taken")

      _ ->
        render_error(conn, :bad_request, "Could not create group")
    end
  end

  @doc "PUT /api/v1/groups/:id"
  def update(%{assigns: %{user: user}} = conn, %{"id" => id} = params) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, %User{} = group} <- FederatedTarget.update_local_group(group, user, params) do
      conn
      |> put_view(FederatedTargetView)
      |> render("group.json", group: group, for: user)
    else
      {:error, :not_found} ->
        render_error(conn, :not_found, "Record not found")

      {:error, :not_local_group} ->
        render_error(conn, :bad_request, "Only local groups can be updated")

      {:error, :forbidden} ->
        render_error(conn, :forbidden, "You cannot update this group")

      _ ->
        render_error(conn, :bad_request, "Could not update group")
    end
  end

  @doc "DELETE /api/v1/groups/:id"
  def delete(%{assigns: %{user: user}} = conn, %{"id" => id}) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, _group} <- FederatedTarget.delete_local_group(group, user) do
      json(conn, %{})
    else
      {:error, :not_found} ->
        render_error(conn, :not_found, "Record not found")

      {:error, :not_local_group} ->
        render_error(conn, :bad_request, "Only local groups can be deleted")

      {:error, :forbidden} ->
        render_error(conn, :forbidden, "You cannot delete this group")

      _ ->
        render_error(conn, :bad_request, "Could not delete group")
    end
  end

  @doc "GET /api/v1/groups"
  def index(%{assigns: %{user: user}} = conn, params) do
    groups = FederatedTarget.list_groups(user, params)

    conn
    |> put_view(FederatedTargetView)
    |> render("groups.json",
      groups: groups,
      for: user,
      include_interaction_score: false,
      refresh_counts: false
    )
  end

  @doc "GET /api/v1/groups/discover"
  def discover(%{assigns: %{user: user}} = conn, params) do
    groups = Pleroma.Nostr.CommunityDiscovery.discover_groups(params)

    conn
    |> put_view(FederatedTargetView)
    |> render("groups.json",
      groups: groups,
      for: user,
      refresh_counts: false,
      include_interaction_score: false
    )
  end

  @doc "GET /api/v1/groups/search"
  def search(%{assigns: %{user: user}} = conn, params) do
    groups = FederatedTarget.search_groups(params)

    conn
    |> put_view(FederatedTargetView)
    |> render("groups.json",
      groups: groups,
      for: user,
      include_interaction_score: false,
      refresh_counts: false
    )
  end

  @doc "GET /api/v1/groups/lookup"
  def lookup(conn, params) do
    user = conn.assigns[:user]

    case FederatedTarget.resolve_group(group_lookup_identifier(params)) do
      {:ok, %User{} = group} ->
        conn
        |> put_view(FederatedTargetView)
        |> render("group.json",
          group: group,
          for: user,
          include_interaction_score: false,
          refresh_status_count: false,
          refresh_counts: true
        )

      _ ->
        render_error(conn, :not_found, "Record not found")
    end
  end

  defp group_lookup_identifier(params) do
    params["name"] || params[:name] || params["acct"] || params[:acct] || params["uri"] ||
      params[:uri]
  end

  @doc "GET /api/v1/groups/relationships"
  def relationships(%{assigns: %{user: user}} = conn, params) do
    groups = params |> relationship_ids() |> relationship_groups()

    conn
    |> put_view(FederatedTargetView)
    |> render("group_relationships.json", groups: groups, user: user)
  end

  @doc "GET /api/v1/groups/:id"
  def show(conn, %{"id" => id}) do
    user = conn.assigns[:user]

    case FederatedTarget.resolve_group(id) do
      {:ok, %User{} = group} ->
        conn
        |> put_view(FederatedTargetView)
        |> render("group.json",
          group: group,
          for: user,
          include_interaction_score: false,
          refresh_status_count: false,
          refresh_counts: true
        )

      _ ->
        render_error(conn, :not_found, "Record not found")
    end
  end

  @doc "GET /api/v1/groups/:id/memberships"
  def memberships(conn, %{"id" => id} = params) do
    user = conn.assigns[:user]

    with {:ok, role} <- membership_role_param(params),
         {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         :ok <- allow_public_memberships(group, user) do
      memberships = visible_memberships(group, user, role)

      conn
      |> put_view(FederatedTargetView)
      |> render("group_memberships.json", memberships: memberships, for: user)
    else
      {:error, :invalid_role} -> render_error(conn, :bad_request, "Invalid membership role")
      {:error, :not_found} -> render_error(conn, :not_found, "Record not found")
      {:error, :unauthorized} -> render_error(conn, :unauthorized, "authorization required")
    end
  end

  # Unknown string roles retain the legacy empty-collection behavior. Structured
  # query values must not reach Ecto's scalar role comparison and raise a 500.
  defp membership_role_param(params) do
    role = params["role"] || params[:role] || "user"
    if is_binary(role), do: {:ok, role}, else: {:error, :invalid_role}
  end

  defp allow_public_memberships(%User{} = _group, %User{} = _user), do: :ok

  defp allow_public_memberships(%User{is_locked: false} = group, nil) do
    if Pleroma.Nostr.Identity.nostr_group?(group), do: :ok, else: {:error, :unauthorized}
  end

  defp allow_public_memberships(_group, _user), do: {:error, :unauthorized}

  # OAuth permits the endpoint, not access to a hidden member directory.
  # Keep account follower-list compatibility (an empty list) while allowing
  # the actor and authorized group managers to perform moderation workflows.
  defp visible_memberships(%User{hide_followers: true} = group, %User{} = viewer, role) do
    if viewer.id == group.id or GroupMembership.manager?(viewer, group) do
      GroupMembership.members(group, role)
    else
      []
    end
  end

  defp visible_memberships(%User{hide_followers: true}, _viewer, _role), do: []
  defp visible_memberships(group, _viewer, role), do: GroupMembership.members(group, role)

  @doc "GET /api/v1/groups/:id/membership_requests"
  def membership_requests(%{assigns: %{user: user}} = conn, %{"id" => id}) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         :ok <- GroupMembership.require_manager(user, group) do
      accounts = GroupMembership.membership_requests(group)

      conn
      |> put_view(AccountView)
      |> render("index.json", users: accounts, for: user, as: :user)
    else
      {:error, :not_found} ->
        render_error(conn, :not_found, "Record not found")

      {:error, :not_local_group} ->
        render_error(conn, :bad_request, "Only local groups have join requests")

      {:error, :forbidden} ->
        render_error(conn, :forbidden, "You cannot manage this group")
    end
  end

  @doc "POST /api/v1/groups/:id/membership_requests/:account_id/authorize"
  def authorize_membership_request(
        %{assigns: %{user: user}} = conn,
        %{"id" => id, "account_id" => account_id}
      ) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, %User{} = account} <- account_from_id(account_id),
         {:ok, _follower, _membership} <- GroupMembership.approve(user, group, account) do
      conn
      |> put_view(FederatedTargetView)
      |> render("group_relationship.json", user: account, group: group)
    else
      {:error, :not_found} ->
        render_error(conn, :not_found, "Record not found")

      {:error, :not_local_group} ->
        render_error(conn, :bad_request, "Only local groups have join requests")

      {:error, :forbidden} ->
        render_error(conn, :forbidden, "You cannot manage this group")

      _ ->
        render_error(conn, :bad_request, "Could not approve join request")
    end
  end

  @doc "POST /api/v1/groups/:id/membership_requests/:account_id/reject"
  def reject_membership_request(
        %{assigns: %{user: user}} = conn,
        %{"id" => id, "account_id" => account_id}
      ) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, %User{} = account} <- account_from_id(account_id),
         {:ok, _follower} <- GroupMembership.reject(user, group, account) do
      conn
      |> put_view(FederatedTargetView)
      |> render("group_relationship.json", user: account, group: group)
    else
      {:error, :not_found} ->
        render_error(conn, :not_found, "Record not found")

      {:error, :not_local_group} ->
        render_error(conn, :bad_request, "Only local groups have join requests")

      {:error, :forbidden} ->
        render_error(conn, :forbidden, "You cannot manage this group")

      _ ->
        render_error(conn, :bad_request, "Could not reject join request")
    end
  end

  @doc "GET /api/v1/groups/:id/preview"
  def preview(conn, %{"id" => id} = params) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, group_items} <-
           FederatedTarget.group_items_result(group, params, conn.assigns[:user]) do
      json(conn, group_items)
    else
      {:error, :not_found} ->
        render_error(conn, :not_found, "Record not found")

      {:error, reason} ->
        group_preview_error(conn, reason)
    end
  end

  @doc "POST /api/v1/groups/:id/join"
  def join(%{assigns: %{user: user}} = conn, %{"id" => id}) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, followed} <- join_group(user, group) do
      conn
      |> put_view(FederatedTargetView)
      |> render("group_relationship.json", user: user, group: followed)
    else
      {:error, :not_found} -> render_error(conn, :not_found, "Record not found")
      {:error, :banned} -> render_error(conn, :forbidden, "You are banned from this group")
      _ -> render_error(conn, :forbidden, "Could not join group")
    end
  end

  @doc "POST /api/v1/groups/:id/leave"
  def leave(%{assigns: %{user: user}} = conn, %{"id" => id}) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, _follower} <- leave_group(user, group) do
      conn
      |> put_view(FederatedTargetView)
      |> render("group_relationship.json", user: user, group: group)
    else
      {:error, :not_found} ->
        render_error(conn, :not_found, "Record not found")

      {:error, :owner} ->
        render_error(conn, :forbidden, "Group owners cannot leave their own groups")

      _ ->
        render_error(conn, :forbidden, "Could not leave group")
    end
  end

  def follow(conn, params), do: join(conn, params)
  def unfollow(conn, params), do: leave(conn, params)

  @doc "POST /api/v1/groups/:id/promote"
  def promote(%{assigns: %{user: user}} = conn, %{"id" => id} = params) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, %User{} = account} <- account_from_params(params),
         {:ok, [membership | _]} <-
           GroupMembership.promote(user, group, [account], Map.get(params, "role", "moderator")),
         {:ok, _activity} <- GroupModeration.publish_moderator_add(user, group, account) do
      conn
      |> put_view(FederatedTargetView)
      |> render("group_membership.json", membership: membership, for: user)
    else
      {:error, :not_found} ->
        render_error(conn, :not_found, "Record not found")

      {:error, :not_local_group} ->
        render_error(conn, :bad_request, "Only local groups have moderators")

      {:error, :forbidden} ->
        render_error(conn, :forbidden, "You cannot manage this group")

      _ ->
        render_error(conn, :bad_request, "Could not promote group member")
    end
  end

  @doc "POST /api/v1/groups/:id/demote"
  def demote(%{assigns: %{user: user}} = conn, %{"id" => id} = params) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, %User{} = account} <- account_from_params(params),
         {:ok, [membership | _]} <- GroupMembership.demote(user, group, [account], "user"),
         {:ok, _activity} <- GroupModeration.publish_moderator_remove(user, group, account) do
      conn
      |> put_view(FederatedTargetView)
      |> render("group_membership.json", membership: membership, for: user)
    else
      {:error, :not_found} ->
        render_error(conn, :not_found, "Record not found")

      {:error, :not_local_group} ->
        render_error(conn, :bad_request, "Only local groups have moderators")

      {:error, :forbidden} ->
        render_error(conn, :forbidden, "You cannot manage this group")

      _ ->
        render_error(conn, :bad_request, "Could not demote group moderator")
    end
  end

  @doc "POST /api/v1/groups/:id/kick"
  def kick(%{assigns: %{user: user}} = conn, %{"id" => id} = params) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, %User{} = account} <- account_from_params(params),
         :ok <- GroupMembership.kick(user, group, [account]) do
      json(conn, %{})
    else
      error -> group_management_error(conn, error, :kick)
    end
  end

  @doc "GET /api/v1/groups/:id/blocks"
  def blocks(%{assigns: %{user: user}} = conn, %{"id" => id}) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         :ok <- GroupMembership.require_manager(user, group) do
      accounts = GroupMembership.banned_accounts(group)

      conn
      |> put_view(AccountView)
      |> render("index.json", users: accounts, for: user, as: :user)
    else
      {:error, :not_found} ->
        render_error(conn, :not_found, "Record not found")

      {:error, :not_local_group} ->
        render_error(conn, :bad_request, "Only local groups have bans")

      {:error, :forbidden} ->
        render_error(conn, :forbidden, "You cannot manage this group")
    end
  end

  @doc "POST /api/v1/groups/:id/blocks"
  def block(%{assigns: %{user: user}} = conn, %{"id" => id} = params) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, %User{} = account} <- account_from_params(params),
         {:ok, _memberships} <- GroupMembership.ban(user, group, [account]),
         {:ok, _activity} <-
           GroupModeration.publish_group_ban(user, group, account,
             reason: Map.get(params, "reason"),
             remove_data: truthy_param?(Map.get(params, "remove_data"))
           ) do
      json(conn, %{})
    else
      error -> group_management_error(conn, error, :block)
    end
  end

  @doc "DELETE /api/v1/groups/:id/blocks"
  def unblock(%{assigns: %{user: user}} = conn, %{"id" => id} = params) do
    with {:ok, %User{} = group} <- FederatedTarget.resolve_group(id),
         {:ok, %User{} = account} <- account_from_params(params),
         :ok <- GroupMembership.unban(user, group, [account]),
         {:ok, _activity} <-
           GroupModeration.publish_group_unban(user, group, account,
             reason: Map.get(params, "reason")
           ) do
      json(conn, %{})
    else
      error -> group_management_error(conn, error, :unblock)
    end
  end

  defp join_group(%User{} = user, %User{local: true, actor_type: "Group"} = group) do
    with {:ok, _follower, followed, _activity} <- GroupMembership.join(user, group) do
      {:ok, followed}
    end
  end

  defp join_group(%User{} = user, %User{} = group) do
    if Pleroma.Nostr.Identity.nostr_group?(group) do
      Pleroma.Nostr.Community.join(user, group)
    else
      # A repeated Join is not a new subscription request. Strict peers can
      # reject a duplicate Follow, which would undo an already accepted local
      # relationship. Keep both accepted and outstanding requests unchanged.
      case User.get_follow_state(user, group) do
        state when state in [:follow_accept, :follow_pending] ->
          {:ok, group}

        _ ->
          with {:ok, _follower, followed, _activity} <- CommonAPI.follow(user, group) do
            {:ok, followed}
          end
      end
    end
  end

  defp leave_group(%User{} = user, %User{local: true, actor_type: "Group"} = group) do
    GroupMembership.leave(user, group)
  end

  defp leave_group(%User{} = user, %User{} = group) do
    if Pleroma.Nostr.Identity.nostr_group?(group) do
      Pleroma.Nostr.Community.leave(user, group)
    else
      CommonAPI.unfollow(user, group)
    end
  end

  defp truthy_param?(value) when value in [true, "true", "1", 1], do: true
  defp truthy_param?(_), do: false

  defp account_from_params(params) do
    params
    |> Map.get("account_id", Map.get(params, :account_id))
    |> List.wrap()
    |> Enum.concat(List.wrap(Map.get(params, "account_ids", Map.get(params, :account_ids, []))))
    |> Enum.concat(List.wrap(Map.get(params, "account_ids[]", [])))
    |> List.first()
    |> account_from_id()
  end

  defp account_from_id(id) when is_binary(id) do
    case User.get_cached_by_id(id) do
      %User{} = user -> {:ok, user}
      _ -> {:error, :not_found}
    end
  end

  defp account_from_id(_), do: {:error, :not_found}

  defp group_management_error(conn, error, action) do
    case {error, action} do
      {{:error, :not_found}, _} ->
        render_error(conn, :not_found, "Record not found")

      {{:error, :not_local_group}, _} ->
        render_error(conn, :bad_request, "Only local groups can be managed")

      {{:error, :forbidden}, _} ->
        render_error(conn, :forbidden, "You cannot manage this group")

      {_, :kick} ->
        render_error(conn, :bad_request, "Could not remove group member")

      {_, :block} ->
        render_error(conn, :bad_request, "Could not ban group member")

      {_, :unblock} ->
        render_error(conn, :bad_request, "Could not unban group member")
    end
  end

  defp relationship_ids(params) do
    params
    |> Map.get("id", Map.get(params, :id, []))
    |> List.wrap()
  end

  defp relationship_groups(identifiers) do
    groups_by_id = identifiers |> Enum.filter(&native_group_id?/1) |> Enum.uniq() |> group_index()

    Enum.flat_map(identifiers, fn identifier ->
      case groups_by_id[identifier] do
        %User{} = group -> [group]
        nil -> resolve_relationship_group(identifier)
      end
    end)
  end

  defp group_index([]), do: %{}

  defp group_index(ids) do
    ids
    |> User.get_all_by_ids()
    |> Enum.filter(&FederatedTarget.group?/1)
    |> Map.new(&{&1.id, &1})
  end

  defp resolve_relationship_group(identifier) do
    case FederatedTarget.resolve_group(identifier) do
      {:ok, %User{} = group} -> [group]
      _ -> []
    end
  end

  # Timeline clients submit lists of emitted Flake IDs. Ecto's compatibility
  # type also accepts integer IDs and noncanonical strings. A canonical
  # round trip keeps those and protocol identifiers on the existing resolver.
  defp native_group_id?(id) when is_binary(id) and byte_size(id) in 18..22 do
    with true <- String.valid?(id) and FlakeId.flake_id?(id),
         {:ok, stored} <- FlakeId.Ecto.CompatType.dump(id),
         {:ok, ^id} <- FlakeId.Ecto.CompatType.load(stored) do
      true
    else
      _ -> false
    end
  end

  defp native_group_id?(_), do: false

  defp group_preview_error(conn, reason) do
    case reason do
      :invalid_source ->
        render_error(conn, :unprocessable_entity, "Group is not a previewable ActivityPub actor")

      :invalid_body ->
        render_error(conn, :bad_gateway, "Remote group returned invalid ActivityPub JSON")

      :empty_collection ->
        render_error(conn, :bad_gateway, "Remote group did not expose preview items")

      _ ->
        render_error(conn, :bad_gateway, "Remote group preview is unavailable")
    end
  end
end

# end of federated_group_controller.ex
