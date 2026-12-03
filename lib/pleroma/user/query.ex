# Project: Unfathomably BE account queries
# File: query.ex
# Purpose: Compose account selection predicates, including staff recipients.
# Responsibilities: SQL filters, stable pagination and runtime role-policy selection.
# This file does not authorize HTTP requests or dispatch notifications.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.User.Query do
  @moduledoc """
  User query builder module. Builds query from new query or another user query.

    ## Example:
        query = Pleroma.User.Query.build(%{nickname: "nickname"})
        another_query = Pleroma.User.Query.build(query, %{email: "email@example.com"})
        Pleroma.Repo.all(query)
        Pleroma.Repo.all(another_query)

  Adding new rules:
    - *ilike criteria*
      - add field to @ilike_criteria list
      - pass non empty string
      - e.g. Pleroma.User.Query.build(%{nickname: "nickname"})
    - *equal criteria*
      - add field to @equal_criteria list
      - pass non empty string
      - e.g. Pleroma.User.Query.build(%{email: "email@example.com"})
    - *contains criteria*
      - add field to @containns_criteria list
      - pass values list
      - e.g. Pleroma.User.Query.build(%{ap_id: ["http://ap_id1", "http://ap_id2"]})
  """
  import Ecto.Query
  import Pleroma.Web.Utils.Guards, only: [not_empty_string: 1]

  alias Pleroma.FollowingRelationship
  alias Pleroma.Instances
  alias Pleroma.User
  alias Pleroma.User.Privileges

  @type criteria ::
          %{
            query: String.t(),
            tags: [String.t()],
            name: String.t(),
            email: String.t(),
            local: boolean(),
            account_local: boolean(),
            account_external: boolean(),
            external: boolean(),
            active: boolean(),
            is_active: boolean(),
            deactivated: boolean(),
            need_approval: boolean(),
            unconfirmed: boolean(),
            is_admin: boolean(),
            is_moderator: boolean(),
            is_suggested: boolean(),
            is_discoverable: boolean(),
            super_users: boolean(),
            is_privileged: atom(),
            invisible: boolean(),
            internal: boolean(),
            followers: User.t(),
            friends: User.t(),
            recipients_from_activity: term(),
            nickname: [String.t()] | String.t(),
            ap_id: [String.t()],
            order_by: term(),
            select: term(),
            limit: pos_integer(),
            actor_types: [String.t()],
            birthday_day: pos_integer(),
            birthday_month: pos_integer(),
            staff: boolean()
          }
          | map()

  @ilike_criteria [:nickname, :name, :query]
  @equal_criteria [:email]
  @contains_criteria [:ap_id, :nickname]

  @spec build(Query.t(), criteria()) :: Query.t()
  def build(query \\ base_query(), criteria) do
    prepare_query(query, criteria)
  end

  @spec paginate(Ecto.Query.t(), pos_integer(), pos_integer()) :: Ecto.Query.t()
  def paginate(query, page, page_size) do
    query = Ecto.Queryable.to_query(query)

    # Offset pages need a stable order even when the caller supplied only
    # filters. Keep deliberate caller sorting, including its tie-breakers.
    query = if query.order_bys == [], do: order_by(query, [u], desc: u.id), else: query

    from(u in query,
      limit: ^page_size,
      offset: ^((page - 1) * page_size)
    )
  end

  defp base_query do
    from(u in User)
  end

  defp prepare_query(query, criteria) do
    criteria
    |> Map.put_new(:internal, false)
    |> Enum.reduce(query, &compose_query/2)
  end

  defp compose_query({key, value}, query)
       when key in @ilike_criteria and not_empty_string(value) do
    # hack for :query key
    key = if key == :query, do: :nickname, else: key
    where(query, [u], ilike(field(u, ^key), ^"%#{value}%"))
  end

  defp compose_query({:invisible, bool}, query) when is_boolean(bool) do
    where(query, [u], u.invisible == ^bool)
  end

  defp compose_query({key, value}, query)
       when key in @equal_criteria and not_empty_string(value) do
    where(query, [u], ^[{key, value}])
  end

  defp compose_query({key, values}, query) when key in @contains_criteria and is_list(values) do
    where(query, [u], field(u, ^key) in ^values)
  end

  defp compose_query({:tags, tags}, query) when is_list(tags) and tags != [] do
    where(query, [u], fragment("? && ?", u.tags, ^tags))
  end

  defp compose_query({:is_admin, bool}, query) do
    where(query, [u], u.is_admin == ^bool)
  end

  defp compose_query({:actor_types, actor_types}, query) when is_list(actor_types) do
    where(query, [u], u.actor_type in ^actor_types)
  end

  defp compose_query({:is_moderator, bool}, query) do
    where(query, [u], u.is_moderator == ^bool)
  end

  defp compose_query({:accepts_email_list, bool}, query) do
    where(query, [u], u.accepts_email_list == ^bool)
  end

  defp compose_query({:super_users, _}, query) do
    where(
      query,
      [u],
      u.is_admin or u.is_moderator
    )
  end

  defp compose_query({:is_privileged, privilege}, query) do
    moderator_privileged = Privileges.role?(:moderator_privileges, privilege)
    admin_privileged = Privileges.role?(:admin_privileges, privilege)

    query = compose_query({:active, true}, query)
    query = compose_query({:local, true}, query)

    case {admin_privileged, moderator_privileged} do
      {false, false} ->
        where(
          query,
          false
        )

      {true, true} ->
        where(
          query,
          [u],
          u.is_admin or u.is_moderator
        )

      {true, false} ->
        where(
          query,
          [u],
          u.is_admin
        )

      {false, true} ->
        where(
          query,
          [u],
          u.is_moderator
        )
    end
  end

  defp compose_query({:account_local, _}, query), do: account_location_query(query, true)

  defp compose_query({:account_external, _}, query), do: account_location_query(query, false)

  defp compose_query({:local, _}, query), do: location_query(query, true)

  defp compose_query({:external, _}, query), do: location_query(query, false)

  defp compose_query({:is_active, bool}, query) when is_boolean(bool) do
    where(query, [u], u.is_active == ^bool)
  end

  defp compose_query({:active, false}, query) do
    where(query, [u], u.is_active == false or u.is_approved == false or u.is_confirmed == false)
  end

  defp compose_query({:active, _}, query) do
    query
    |> where([u], u.is_active == true)
    |> where([u], u.is_approved == true)
    |> where([u], u.is_confirmed == true)
  end

  defp compose_query({:legacy_active, _}, query) do
    query
    |> where([u], fragment("not (?->'deactivated' @> 'true')", u.info))
  end

  defp compose_query({:deactivated, false}, query) do
    where(query, [u], u.is_active == true)
  end

  defp compose_query({:deactivated, true}, query) do
    where(query, [u], u.is_active == false)
  end

  defp compose_query({:confirmation_pending, bool}, query) do
    where(query, [u], u.is_confirmed != ^bool)
  end

  defp compose_query({:need_approval, false}, query) do
    where(query, [u], u.is_approved == true)
  end

  defp compose_query({:need_approval, _}, query) do
    where(query, [u], u.is_approved == false)
  end

  defp compose_query({:unconfirmed, _}, query) do
    where(query, [u], u.is_confirmed == false)
  end

  defp compose_query({:is_suggested, bool}, query) do
    where(query, [u], u.is_suggested == ^bool)
  end

  defp compose_query({:is_discoverable, bool}, query) do
    where(query, [u], u.is_discoverable == ^bool)
  end

  defp compose_query({:followers, %User{id: id}}, query) do
    query
    |> where([u], u.id != ^id)
    |> join(:inner, [u], r in FollowingRelationship,
      as: :relationships,
      on: r.following_id == ^id and r.follower_id == u.id
    )
    |> where([relationships: r], r.state == ^:follow_accept)
    |> where([u], u.is_active == true)
    |> without_dormant_remote_users()
  end

  defp compose_query({:friends, %User{id: id}}, query) do
    query
    |> where([u], u.id != ^id)
    |> join(:inner, [u], r in FollowingRelationship,
      as: :relationships,
      on: r.following_id == u.id and r.follower_id == ^id
    )
    |> where([relationships: r], r.state == ^:follow_accept)
    |> where([u], u.is_active == true)
    |> without_dormant_remote_users()
  end

  defp compose_query({:recipients_from_activity, to}, query) do
    to = recipient_ap_ids(to)

    direct_query =
      from(u in User,
        where: u.ap_id in ^to,
        select: %{id: u.id}
      )

    following_query =
      from(u in User,
        join: f in FollowingRelationship,
        on: u.id == f.following_id,
        where: f.state == ^:follow_accept,
        where: u.follower_address in ^to,
        select: %{id: f.follower_id}
      )

    # Keep direct recipients and follower expansion as separate indexed paths.
    # Combining them with OR makes PostgreSQL scan every local user before it
    # can apply either lookup, which is expensive on federation-heavy servers.
    recipient_query = union(direct_query, ^following_query)

    from(u in query,
      join: recipient in subquery(recipient_query),
      on: recipient.id == u.id
    )
  end

  defp compose_query({:order_by, key}, query) do
    order_by(query, [u], field(u, ^key))
  end

  defp compose_query({:select, keys}, query) do
    select(query, [u], ^keys)
  end

  defp compose_query({:limit, limit}, query) do
    limit(query, ^limit)
  end

  defp compose_query({:internal, false}, query) do
    query
    |> where([u], not is_nil(u.nickname))
    |> where([u], not like(u.nickname, "internal.%"))
  end

  defp compose_query({:birthday_day, day}, query) do
    query
    |> where([u], u.show_birthday == true)
    |> where([u], not is_nil(u.birthday))
    |> where([u], fragment("date_part('day', ?)", u.birthday) == ^day)
  end

  defp compose_query({:birthday_month, month}, query) do
    query
    |> where([u], u.show_birthday == true)
    |> where([u], not is_nil(u.birthday))
    |> where([u], fragment("date_part('month', ?)", u.birthday) == ^month)
  end

  defp compose_query({:staff, false}, query) do
    where(query, [u], u.is_admin == false and u.is_moderator == false)
  end

  defp compose_query({:staff, _}, query) do
    where(query, [u], u.is_admin == true or u.is_moderator == true)
  end

  defp compose_query(_unsupported_param, query), do: query

  defp recipient_ap_ids(recipients) when is_list(recipients) do
    recipients
    |> Enum.flat_map(&recipient_ap_ids/1)
    |> Enum.uniq()
  end

  defp recipient_ap_ids(recipient) when is_binary(recipient), do: [recipient]
  defp recipient_ap_ids(%{"id" => id}) when is_binary(id), do: [id]
  defp recipient_ap_ids(%{"href" => href}) when is_binary(href), do: [href]
  defp recipient_ap_ids(_), do: []

  defp without_dormant_remote_users(query) do
    dormant_datetime_threshold = Instances.dormant_datetime_threshold()

    # Keep reachability filtering correlated with each remote actor instead of
    # expanding the main query through an instances join. Missing host rows
    # and recent failures remain visible; only old unreachable hosts match.
    query
    |> where(
      [u],
      u.local == true or
        fragment(
          """
          NOT EXISTS (
            SELECT 1
            FROM instances AS dormant_instance
            WHERE lower(dormant_instance.host) = ap_id_host(?)
              AND dormant_instance.unreachable_since <= ?
          )
          """,
          u.ap_id,
          ^dormant_datetime_threshold
        )
    )
  end

  defp location_query(query, local) do
    where(query, [u], u.local == ^local)
  end

  defp account_location_query(query, local) do
    mirror_kinds = ["mirror_profile", "mirror_group"]

    query =
      join(
        query,
        :left,
        [u],
        entity in Pleroma.Nostr.Entity,
        as: :nostr_account_origin,
        on: entity.user_id == u.id and entity.kind in ^mirror_kinds
      )
      |> join(:left, [u], identity in Pleroma.ATProto.Identity,
        as: :atproto_account_origin,
        on: identity.user_id == u.id
      )
      |> join(:left, [u], entity in Pleroma.Diaspora.Entity,
        as: :diaspora_account_origin,
        on: entity.user_id == u.id
      )

    if local do
      where(
        query,
        [
          u,
          nostr_account_origin: nostr,
          atproto_account_origin: atproto,
          diaspora_account_origin: diaspora
        ],
        u.local == true and is_nil(nostr.id) and is_nil(atproto.id) and is_nil(diaspora.id)
      )
    else
      where(
        query,
        [
          u,
          nostr_account_origin: nostr,
          atproto_account_origin: atproto,
          diaspora_account_origin: diaspora
        ],
        u.local == false or not is_nil(nostr.id) or not is_nil(atproto.id) or
          not is_nil(diaspora.id)
      )
    end
  end
end

# End of query.ex
