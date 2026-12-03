# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# File: following_relationship.ex, Unfathomably follow relationship state.
# FollowingRelationship owns follow state, counters and relationship queries.
# Pending request claims belong to the caller's SQL transaction; this module
# does not construct or deliver ActivityPub response activities.
defmodule Pleroma.FollowingRelationship do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query

  alias Ecto.Changeset
  alias FlakeId.Ecto.CompatType
  alias Pleroma.FollowingRelationship.State
  alias Pleroma.Instances
  alias Pleroma.Pagination
  alias Pleroma.Repo
  alias Pleroma.User

  schema "following_relationships" do
    field(:state, State, default: :follow_pending)

    belongs_to(:follower, User, type: CompatType)
    belongs_to(:following, User, type: CompatType)

    timestamps()
  end

  @doc "Returns underlying integer code for state atom"
  def state_int_code(state_atom), do: State.__enum_map__() |> Keyword.fetch!(state_atom)

  def accept_state_code, do: state_int_code(:follow_accept)

  def changeset(%__MODULE__{} = following_relationship, attrs) do
    following_relationship
    |> cast(attrs, [:state])
    |> put_assoc(:follower, attrs.follower)
    |> put_assoc(:following, attrs.following)
    |> validate_required([:state, :follower, :following])
    |> unique_constraint(:follower_id,
      name: :following_relationships_follower_id_following_id_index
    )
    |> validate_not_self_relationship()
  end

  def state_to_enum(state) when state in ["pending", "accept", "reject"] do
    String.to_existing_atom("follow_#{state}")
  end

  def state_to_enum(state) do
    raise "State is not convertible to Pleroma.FollowingRelationship.State: #{state}"
  end

  def get(%User{} = follower, %User{} = following) do
    __MODULE__
    |> where(follower_id: ^follower.id, following_id: ^following.id)
    |> Repo.one()
  end

  @doc false
  def lock_pending_request(%User{} = follower, %User{} = following) do
    unless Repo.in_transaction?() do
      raise ArgumentError, "pending follow requests must be claimed inside a transaction"
    end

    # PostgreSQL rechecks this predicate after waiting for a concurrent update.
    # An approval that won the row lock must not become a stale rejection.
    __MODULE__
    |> where(
      [relationship],
      relationship.follower_id == ^follower.id and
        relationship.following_id == ^following.id and
        relationship.state == :follow_pending
    )
    |> lock("FOR UPDATE")
    |> Repo.one()
  end

  def update(follower, following, :follow_reject), do: unfollow(follower, following)

  def update(%User{} = follower, %User{} = following, state) do
    case get(follower, following) do
      nil ->
        follow(follower, following, state)

      following_relationship ->
        with {:ok, _following_relationship} <-
               following_relationship
               |> cast(%{state: state}, [:state])
               |> validate_required([:state])
               |> Repo.update() do
          after_update(state, follower, following)
        end
    end
  end

  def follow(%User{} = follower, %User{} = following, state \\ :follow_accept) do
    with {:ok, _following_relationship} <-
           %__MODULE__{}
           |> changeset(%{follower: follower, following: following, state: state})
           |> Repo.insert(on_conflict: :nothing) do
      after_update(state, follower, following)
    end
  end

  def unfollow(%User{} = follower, %User{} = following) do
    # Delete and claim the transition in one statement. A concurrent remover
    # must not delete a stale struct or refresh counters for an absent row.
    __MODULE__
    |> where(follower_id: ^follower.id, following_id: ^following.id)
    |> Repo.delete_all()
    |> after_conditional_update(:unfollow, follower, following)
  end

  @doc """
  Accept the same pending request selected by a reconciliation snapshot.

  The database rechecks the state after waiting for concurrent updates.
  A cancellation or replacement must not be recreated by delayed repair.
  """
  def accept_if_pending(
        %User{} = follower,
        %User{} = following,
        %__MODULE__{id: id}
      )
      when is_integer(id) do
    changed_at = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    __MODULE__
    |> where(
      [relationship],
      relationship.id == ^id and relationship.follower_id == ^follower.id and
        relationship.following_id == ^following.id and
        relationship.state == :follow_pending
    )
    |> Repo.update_all(set: [state: :follow_accept, updated_at: changed_at])
    |> after_conditional_update(:follow_accept, follower, following)
  end

  @doc """
  Remove only the same accepted relationship last changed before the cutoff.

  Compare-and-delete preserves a replacement, a recent acceptance, and a state
  transition that wins a concurrent row lock. Counters and cache invalidation
  run only when a row was actually removed.
  """
  def unfollow_if_stale(
        %User{} = follower,
        %User{} = following,
        %__MODULE__{id: id},
        %NaiveDateTime{} = cutoff
      )
      when is_integer(id) do
    __MODULE__
    |> where(
      [relationship],
      relationship.id == ^id and relationship.follower_id == ^follower.id and
        relationship.following_id == ^following.id and
        relationship.state == :follow_accept and relationship.updated_at <= ^cutoff
    )
    |> Repo.delete_all()
    |> after_conditional_update(:unfollow, follower, following)
  end

  defp after_conditional_update({1, _}, state, follower, following) do
    after_update(state, follower, following)
  end

  defp after_conditional_update({0, _}, _state, _follower, _following), do: {:ok, nil}

  defp after_update(_requested_state, %User{} = follower, %User{} = following) do
    User.invalidate_cache(follower)
    User.invalidate_cache(following)
    User.invalidate_following_cache(follower)
    # A conflict-safe duplicate insert may not have changed the stored state.
    # Discovery and local events must not pretend a pending row was accepted.
    state = persisted_state(follower, following)
    maybe_refresh_remote_instance(state, follower, following)

    with {:ok, following} <- User.update_follower_count(following),
         {:ok, follower} <- User.update_following_count(follower) do
      follower_id = follower.id
      following_id = following.id

      Repo.after_commit_stream({:follow_relationship, follower_id, following_id}, fn ->
        stream_current_relationship(follower_id, following_id)
      end)

      {:ok, follower, following}
    end
  end

  defp persisted_state(follower, following) do
    case get(follower, following) do
      %__MODULE__{state: state} -> state
      nil -> :unfollow
    end
  end

  defp stream_current_relationship(follower_id, following_id) do
    # The final transaction may update profiles, change the relationship again,
    # or delete one actor. Reload after cache effects instead of broadcasting a
    # captured intermediate User struct to local or clustered WebSocket clients.
    with %User{} = follower <- User.get_by_id(follower_id),
         %User{} = following <- User.get_by_id(following_id) do
      Pleroma.Web.Streamer.stream("follow_relationship", %{
        state: persisted_state(follower, following),
        following: following,
        follower: follower
      })
    else
      nil -> :ok
    end
  end

  defp maybe_refresh_remote_instance(
         :follow_accept,
         %User{local: false, ap_id: ap_id},
         %User{local: true}
       )
       when is_binary(ap_id) do
    # A remote actor following a local account is useful evidence that its
    # origin is an active peer. Keep NodeInfo discovery off the follow request
    # path; the worker and metadata helper coalesce repeated probes by host.
    _ = Pleroma.Workers.InstanceMetadataWorker.enqueue(ap_id)
    :ok
  end

  defp maybe_refresh_remote_instance(_state, _follower, _following), do: :ok

  def follower_count(%User{id: nil}), do: 0

  def follower_count(%User{} = user) do
    %{followers: user, deactivated: false}
    |> User.Query.build()
    |> Repo.aggregate(:count, :id)
  end

  def followers_query(%User{} = user) do
    __MODULE__
    |> join(:inner, [r], u in User, on: r.follower_id == u.id)
    |> where([r], r.following_id == ^user.id)
    |> where([r], r.state == ^:follow_accept)
    |> without_dormant_remote_user()
  end

  def followers_ap_ids(user, from_ap_ids \\ nil)

  def followers_ap_ids(_, []), do: []

  def followers_ap_ids(%User{} = user, from_ap_ids) do
    query =
      user
      |> followers_query()
      |> select([r, u], u.ap_id)

    query =
      if from_ap_ids do
        where(query, [r, u], u.ap_id in ^from_ap_ids)
      else
        query
      end

    Repo.all(query)
  end

  def following_count(%User{id: nil}), do: 0

  def following_count(%User{} = user) do
    %{friends: user, deactivated: false}
    |> User.Query.build()
    |> Repo.aggregate(:count, :id)
  end

  def get_follow_requests(%User{id: id}, params \\ %{}) do
    follow_requests_query([id])
    |> select([r, f], f)
    |> Pagination.fetch_paginated(params, :keyset, :requesting_user)
  end

  # Share request visibility with batched group-card bookkeeping. Callers
  # choose the projection; inactive and dormant requesters stay excluded.
  def follow_requests_query(group_ids) when is_list(group_ids) do
    __MODULE__
    |> join(:inner, [r], f in assoc(r, :follower), as: :requesting_user)
    |> where([r], r.state == ^:follow_pending)
    |> where([r], r.following_id in ^group_ids)
    |> where([r, f], f.is_active == true)
    |> without_dormant_remote_user()
  end

  def get_outgoing_follow_requests(%User{id: id}, params \\ %{}) do
    __MODULE__
    |> join(:inner, [r], f in assoc(r, :following), as: :requested_user)
    |> where([r], r.state == ^:follow_pending)
    |> where([r], r.follower_id == ^id)
    |> where([r, f], f.is_active == true)
    |> without_dormant_remote_user()
    |> select([r, f], f)
    |> Pagination.fetch_paginated(params, :keyset, :requested_user)
  end

  def following?(%User{id: follower_id}, %User{id: followed_id}) do
    __MODULE__
    |> where(follower_id: ^follower_id, following_id: ^followed_id, state: ^:follow_accept)
    |> Repo.exists?()
  end

  def following_query(%User{} = user) do
    __MODULE__
    |> join(:inner, [r], u in User, on: r.following_id == u.id)
    |> where([r], r.follower_id == ^user.id)
    |> where([r], r.state == ^:follow_accept)
    |> without_dormant_remote_user()
  end

  def outgoing_pending_follow_requests_query(%User{} = follower) do
    __MODULE__
    |> where([r], r.follower_id == ^follower.id)
    |> where([r], r.state == ^:follow_pending)
  end

  def following(%User{} = user) do
    query = following_query(user)

    following =
      query
      |> select([r, u], u.follower_address)
      |> Repo.all()

    if not user.local or user.invisible do
      following
    else
      [user.follower_address | following]
    end
  end

  @doc "Returns addresses with internal actor dependencies for the following cache."
  def following_cache_projection(%User{} = user) do
    # Read dependencies before addresses. A committed deletion between these
    # queries may leave extra dependencies, never an untracked stale address.
    # Include dormant peers: their address can be absent now but a later actor
    # refresh must still invalidate the projection when that origin changes.
    actor_ap_ids =
      __MODULE__
      |> join(:inner, [r], actor in User, on: r.following_id == actor.id)
      |> where([r], r.follower_id == ^user.id and r.state == ^:follow_accept)
      |> select([_r, actor], actor.ap_id)
      |> Repo.all()

    %{
      addresses: following(user),
      actor_ap_ids: Enum.uniq([user.ap_id | actor_ap_ids])
    }
  end

  def move_following(origin, target) do
    __MODULE__
    |> join(:inner, [r], f in assoc(r, :follower))
    |> where(following_id: ^origin.id)
    |> where([r, f], f.allow_following_move == true)
    |> where([r, f], f.local == true)
    |> limit(50)
    |> preload([:follower])
    |> Repo.all()
    |> Enum.map(fn following_relationship ->
      Pleroma.Web.CommonAPI.follow(following_relationship.follower, target)
      Pleroma.Web.CommonAPI.unfollow(following_relationship.follower, origin)
    end)
    |> case do
      [] ->
        User.update_follower_count(origin)
        :ok

      _ ->
        move_following(origin, target)
    end
  end

  def all_between_user_sets(
        source_users,
        target_users
      )
      when is_list(source_users) and is_list(target_users) do
    source_user_ids = User.binary_id(source_users)
    target_user_ids = User.binary_id(target_users)

    __MODULE__
    |> where(
      fragment(
        "(follower_id = ANY(?) AND following_id = ANY(?)) OR \
        (follower_id = ANY(?) AND following_id = ANY(?))",
        ^source_user_ids,
        ^target_user_ids,
        ^target_user_ids,
        ^source_user_ids
      )
    )
    |> Repo.all()
  end

  def find(following_relationships, follower, following) do
    Enum.find(following_relationships, fn
      fr -> fr.follower_id == follower.id and fr.following_id == following.id
    end)
  end

  @doc """
  For a query with joined activity's actor,
  keeps rows where actor is followed by user -or- is NOT domain-blocked by user.
  """
  def keep_following_or_not_domain_blocked(query, user) do
    domain_blocks =
      user.domain_blocks
      |> Enum.map(&Pleroma.Instances.host/1)
      |> Enum.filter(&is_binary/1)

    where(
      query,
      [_, user_actor: user_actor],
      fragment(
        # Materialize the followed-actor exception once. A plain subselect can
        # be costed per actor rescan and make notifications scan the user table.
        """
        NOT (ap_id_host(?) = ANY(?) OR
          COALESCE(split_part(lower(?), '@', 2), '') = ANY(?)) OR
          ? = ANY(ARRAY(SELECT ap_id FROM users AS u INNER JOIN following_relationships AS fr
            ON u.id = fr.following_id WHERE fr.follower_id = ? AND fr.state = ?))
        """,
        user_actor.ap_id,
        ^domain_blocks,
        user_actor.nickname,
        ^domain_blocks,
        user_actor.ap_id,
        ^User.binary_id(user.id),
        ^accept_state_code()
      )
    )
  end

  defp validate_not_self_relationship(%Changeset{} = changeset) do
    changeset
    |> validate_follower_id_following_id_inequality()
    |> validate_following_id_follower_id_inequality()
  end

  defp without_dormant_remote_user(query) do
    dormant_datetime_threshold = Instances.dormant_datetime_threshold()

    # Treat only old unreachable hosts as dormant. Expressing this as an
    # exclusion avoids joining the instances table once for every followed
    # account while retaining local users, unknown hosts, and recent failures.
    query
    |> where(
      [r, u],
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

  defp validate_follower_id_following_id_inequality(%Changeset{} = changeset) do
    validate_change(changeset, :follower_id, fn _, follower_id ->
      if follower_id == get_field(changeset, :following_id) do
        [source_id: "can't be equal to following_id"]
      else
        []
      end
    end)
  end

  defp validate_following_id_follower_id_inequality(%Changeset{} = changeset) do
    validate_change(changeset, :following_id, fn _, following_id ->
      if following_id == get_field(changeset, :follower_id) do
        [target_id: "can't be equal to follower_id"]
      else
        []
      end
    end)
  end

  @spec following_ap_ids(User.t()) :: [String.t()]
  def following_ap_ids(%User{} = user) do
    user
    |> following_query()
    |> select([r, u], u.ap_id)
    |> Repo.all()
  end
end

# End of following_relationship.ex.
