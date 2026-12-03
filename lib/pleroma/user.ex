# Project: Unfathomably account state
# File: user.ex
# Purpose: Maintain actors, account records and their local relationships.
# Responsibilities: Account validation, identity state, cached records and counters.
# HTTP controllers and protocol transport do not belong in this module.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# credo:disable-for-this-file Credo.Check.Readability.PredicateFunctionNames

defmodule Pleroma.User do
  use Ecto.Schema

  # User structs can appear in error reports. Keep inspection useful for
  # identifying an account without exposing credentials or private settings.
  @derive {Inspect, only: [:id, :nickname, :ap_id, :local, :is_active]}

  import Ecto.Changeset
  import Ecto.Query
  import Ecto, only: [assoc: 2]
  import Pleroma.Web.Utils.Guards, only: [not_empty_string: 1]

  alias Ecto.Multi
  alias Pleroma.Activity
  alias Pleroma.ATProto.BridgyCompat
  alias Pleroma.CacheLock
  alias Pleroma.CacheReplication
  alias Pleroma.Config
  alias Pleroma.Conversation.Participation
  alias Pleroma.Delivery
  alias Pleroma.EctoType.ActivityPub.ObjectValidators
  alias Pleroma.Emails.Mailer
  alias Pleroma.Emoji
  alias Pleroma.Federation
  alias Pleroma.FollowingRelationship
  alias Pleroma.Formatter
  alias Pleroma.Hashtag
  alias Pleroma.HTML
  alias Pleroma.Instances
  alias Pleroma.Keys
  alias Pleroma.MFA
  alias Pleroma.Nostr.MostrCompat
  alias Pleroma.Notification
  alias Pleroma.Object
  alias Pleroma.Registration
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.User.HashtagFollow
  alias Pleroma.UserRelationship
  alias Pleroma.Web.ActivityPub.ActivityPub
  alias Pleroma.Web.ActivityPub.ActorExtensions
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.IdentityProof
  alias Pleroma.Web.ActivityPub.IndexedId
  alias Pleroma.Web.ActivityPub.JSONSafety
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.CommonAPI
  alias Pleroma.Web.CommonAPI.Utils, as: CommonUtils
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.OAuth
  alias Pleroma.Web.RelMe
  alias Pleroma.Webhook.Notify
  alias Pleroma.Workers.BackgroundWorker
  alias Pleroma.Workers.DeleteWorker

  require Logger
  require Pleroma.Constants

  @type t :: %__MODULE__{}
  @type account_status ::
          :active
          | :deactivated
          | :password_reset_pending
          | :confirmation_pending
          | :approval_pending
  @primary_key {:id, FlakeId.Ecto.CompatType, autogenerate: true}

  # credo:disable-for-next-line Credo.Check.Readability.MaxLineLength
  @email_regex ~r/^[a-zA-Z0-9.!#$&'*+\/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$/

  @strict_local_nickname_regex ~r/^[a-zA-Z\d]+$/
  @extended_local_nickname_regex ~r/^[a-zA-Z\d_-]+$/

  # AP ID user relationships (blocks, mutes etc.)
  # Format: [rel_type: [outgoing_rel: :outgoing_rel_target, incoming_rel: :incoming_rel_source]]
  @user_relationships_config [
    block: [
      blocker_blocks: :blocked_users,
      blockee_blocks: :blocker_users
    ],
    mute: [
      muter_mutes: :muted_users,
      mutee_mutes: :muter_users
    ],
    reblog_mute: [
      reblog_muter_mutes: :reblog_muted_users,
      reblog_mutee_mutes: :reblog_muter_users
    ],
    notification_mute: [
      notification_muter_mutes: :notification_muted_users,
      notification_mutee_mutes: :notification_muter_users
    ],
    # Note: `inverse_subscription` relationship is inverse: subscriber acts as relationship target
    inverse_subscription: [
      subscribee_subscriptions: :subscriber_users,
      subscriber_subscriptions: :subscribee_users
    ],
    endorsement: [
      endorser_endorsements: :endorsed_users,
      endorsee_endorsements: :endorser_users
    ]
  ]

  @default_following_cache_ttl :timer.minutes(15)

  schema "users" do
    field(:bio, :string, default: "")
    field(:raw_bio, :string)
    field(:email, :string)
    field(:name, :string)
    field(:nickname, :string)
    field(:password_hash, :string, redact: true)
    field(:password, :string, virtual: true)
    field(:password_confirmation, :string, virtual: true)
    field(:keys, :string, redact: true)
    field(:public_key, :string)
    field(:public_key_history, {:array, :string}, default: [])
    field(:ap_id, :string)
    field(:avatar, :map, default: %{})
    field(:local, :boolean, default: true)
    field(:follower_address, :string)
    field(:following_address, :string)
    field(:featured_address, :string)
    field(:search_rank, :float, virtual: true)
    field(:search_type, :integer, virtual: true)
    field(:tags, {:array, :string}, default: [])
    field(:last_refreshed_at, :naive_datetime_usec)
    field(:last_actor_refresh_failure_at, :naive_datetime_usec)
    field(:last_digest_emailed_at, :naive_datetime)
    field(:banner, :map, default: %{})
    field(:background, :map, default: %{})
    field(:note_count, :integer, default: 0)
    field(:follower_count, :integer, default: 0)
    field(:following_count, :integer, default: 0)
    field(:moderator_count, :integer, default: 0)
    field(:is_locked, :boolean, default: false)
    field(:is_confirmed, :boolean, default: true)
    field(:password_reset_pending, :boolean, default: false)
    field(:is_approved, :boolean, default: true)
    field(:registration_reason, :string, default: nil)
    field(:confirmation_token, :string, default: nil)
    field(:default_scope, :string, default: "public")
    field(:domain_blocks, {:array, :string}, default: [])
    field(:is_active, :boolean, default: true)
    field(:no_rich_text, :boolean, default: false)
    field(:is_moderator, :boolean, default: false)
    field(:is_admin, :boolean, default: false)
    field(:show_role, :boolean, default: true)
    field(:uri, ObjectValidators.Uri, default: nil)
    field(:hide_followers_count, :boolean, default: false)
    field(:hide_follows_count, :boolean, default: false)
    field(:hide_followers, :boolean, default: false)
    field(:hide_follows, :boolean, default: false)
    field(:hide_favorites, :boolean, default: true)
    field(:email_notifications, :map, default: %{"digest" => false})
    field(:mascot, :map, default: nil)
    field(:emoji, :map, default: %{})
    field(:pleroma_settings_store, :map, default: %{})
    field(:fields, {:array, :map}, default: [])
    field(:raw_fields, {:array, :map}, default: [])
    field(:identity_proofs, {:array, :map}, default: [])
    field(:is_discoverable, :boolean, default: false)
    field(:invisible, :boolean, default: false)
    field(:allow_following_move, :boolean, default: true)
    field(:skip_thread_containment, :boolean, default: false)
    field(:actor_type, :string, default: "Person")
    field(:actor_types, {:array, :string}, default: [])
    field(:actor_extensions, :map, default: %{})
    field(:also_known_as, {:array, ObjectValidators.ObjectID}, default: [])
    field(:inbox, :string)
    field(:shared_inbox, :string)
    field(:outbox_address, :string)
    field(:attributed_to_address, :string)
    field(:is_indexable, :boolean, default: nil)
    field(:posting_restricted_to_mods, :boolean, default: false)
    field(:accepts_chat_messages, :boolean, default: nil)
    field(:last_active_at, :naive_datetime)
    field(:disclose_client, :boolean, default: true)
    field(:accepts_email_list, :boolean, default: false)
    field(:pinned_objects, :map, default: %{})
    field(:is_suggested, :boolean, default: false)
    field(:last_status_at, :naive_datetime)
    field(:birthday, :date)
    field(:show_birthday, :boolean, default: false)
    field(:location, :string)
    field(:language, :string)
    field(:last_move_at, :naive_datetime)

    embeds_one(
      :notification_settings,
      Pleroma.User.NotificationSetting,
      on_replace: :update
    )

    has_many(:notifications, Notification)
    has_many(:registrations, Registration)
    has_many(:deliveries, Delivery)

    has_many(:outgoing_relationships, UserRelationship, foreign_key: :source_id)
    has_many(:incoming_relationships, UserRelationship, foreign_key: :target_id)

    for {relationship_type,
         [
           {outgoing_relation, outgoing_relation_target},
           {incoming_relation, incoming_relation_source}
         ]} <- @user_relationships_config do
      # Definitions of `has_many` relations: :blocker_blocks, :muter_mutes, :reblog_muter_mutes,
      #   :notification_muter_mutes, :subscribee_subscriptions, :endorser_endorsements
      has_many(outgoing_relation, UserRelationship,
        foreign_key: :source_id,
        where: [relationship_type: relationship_type]
      )

      # Definitions of `has_many` relations: :blockee_blocks, :mutee_mutes, :reblog_mutee_mutes,
      #   :notification_mutee_mutes, :subscriber_subscriptions, :endorsee_endorsements
      has_many(incoming_relation, UserRelationship,
        foreign_key: :target_id,
        where: [relationship_type: relationship_type]
      )

      # Definitions of `has_many` relations: :blocked_users, :muted_users, :reblog_muted_users,
      #   :notification_muted_users, :subscriber_users, :endorsed_users
      has_many(outgoing_relation_target, through: [outgoing_relation, :target])

      # Definitions of `has_many` relations: :blocker_users, :muter_users, :reblog_muter_users,
      #   :notification_muter_users, :subscribee_users, :endorser_users
      has_many(incoming_relation_source, through: [incoming_relation, :source])
    end

    many_to_many(:followed_hashtags, Hashtag,
      on_replace: :delete,
      on_delete: :delete_all,
      join_through: HashtagFollow
    )

    # `:blocks` is deprecated (replaced with `blocked_users` relation)
    field(:blocks, {:array, :string}, default: [])
    # `:mutes` is deprecated (replaced with `muted_users` relation)
    field(:mutes, {:array, :string}, default: [])
    # `:muted_reblogs` is deprecated (replaced with `reblog_muted_users` relation)
    field(:muted_reblogs, {:array, :string}, default: [])
    # `:muted_notifications` is deprecated (replaced with `notification_muted_users` relation)
    field(:muted_notifications, {:array, :string}, default: [])
    # `:subscribers` is deprecated (replaced with `subscriber_users` relation)
    field(:subscribers, {:array, :string}, default: [])

    embeds_one(
      :multi_factor_authentication_settings,
      MFA.Settings,
      on_replace: :delete
    )

    timestamps()
  end

  for {relationship_type, [{_outgoing_relation, outgoing_relation_target}, _]} <-
        @user_relationships_config do
    # `def blocked_users_relation/2`, `def muted_users_relation/2`,
    #   `def reblog_muted_users_relation/2`, `def notification_muted_users/2`,
    #   `def subscriber_users/2`, `def endorsed_users_relation/2`
    def unquote(:"#{outgoing_relation_target}_relation")(user, restrict_deactivated? \\ false) do
      target_users_query =
        UserRelationship.active_target_users_query(user, unquote(relationship_type))

      if restrict_deactivated? do
        target_users_query
        |> User.Query.build(%{deactivated: false})
      else
        target_users_query
      end
    end

    # `def blocked_users/2`, `def muted_users/2`, `def reblog_muted_users/2`,
    #   `def notification_muted_users/2`, `def subscriber_users/2`, `def endorsed_users/2`
    def unquote(outgoing_relation_target)(user, restrict_deactivated? \\ false) do
      __MODULE__
      |> apply(unquote(:"#{outgoing_relation_target}_relation"), [
        user,
        restrict_deactivated?
      ])
      |> Repo.all()
    end

    # `def blocked_users_ap_ids/2`, `def muted_users_ap_ids/2`, `def reblog_muted_users_ap_ids/2`,
    #   `def notification_muted_users_ap_ids/2`, `def subscriber_users_ap_ids/2`,
    #   `def endorsed_users_ap_ids/2`
    def unquote(:"#{outgoing_relation_target}_ap_ids")(user, restrict_deactivated? \\ false) do
      __MODULE__
      |> apply(unquote(:"#{outgoing_relation_target}_relation"), [
        user,
        restrict_deactivated?
      ])
      |> select([u], u.ap_id)
      |> Repo.all()
    end
  end

  def cached_blocked_users_ap_ids(user) do
    cached_relationship_projection(user, :user_cache, "blocked_users_ap_ids:#{user.ap_id}", fn ->
      {blocked_users_ap_ids(user), []}
    end)
  end

  def cached_muted_users_ap_ids(user) do
    cached_relationship_projection(user, :user_cache, "muted_users_ap_ids:#{user.ap_id}", fn ->
      muted_cache_projection(user)
    end)
  end

  defp muted_cache_projection(user) do
    now = DateTime.utc_now()

    relationships =
      user
      |> UserRelationship.active_target_ap_ids_with_expirations(:mute)
      |> Enum.filter(fn
        {_ap_id, nil} -> true
        {_ap_id, %DateTime{} = expires_at} -> DateTime.compare(expires_at, now) == :gt
      end)

    ap_ids = Enum.map(relationships, &elem(&1, 0))

    case Enum.flat_map(relationships, fn
           {_ap_id, %DateTime{} = expires_at} -> [expires_at]
           _relationship -> []
         end) do
      [] ->
        {ap_ids, []}

      expirations ->
        cache_lifetime =
          expirations
          |> Enum.map(&DateTime.diff(&1, DateTime.utc_now(), :millisecond))
          |> Enum.min()
          |> max(1)

        {ap_ids, expire: cache_lifetime}
    end
  end

  defp cached_relationship_projection(user, cache, key, loader) do
    if Repo.in_transaction?() do
      # A Cachex fetch courier owns a different process/connection. Apart from
      # publishing dirty projections, calling it here can wait on our own SQL
      # transaction. Transaction-local policy reads must use the caller's Repo.
      {targets, _projection, _options} = load_relationship_projection(cache, loader)
      targets
    else
      case read_relationship_projection(cache, key) do
        {:hit, targets} ->
          targets

        {:error, _reason} ->
          {targets, _projection, _options} = load_relationship_projection(cache, loader)
          targets

        :miss ->
          with_relationship_projection_lock(user, cache, key, fn ->
            # Another reader may have filled it while we waited. Both the final
            # query and put stay inside the same exclusion as invalidation.
            case read_relationship_projection(cache, key) do
              {:hit, targets} ->
                targets

              _ ->
                {targets, projection, options} = load_relationship_projection(cache, loader)

                case cache_provider().put(cache, key, projection, options) do
                  {:error, reason} -> log_user_cache_failure(:write, key, reason)
                  _ -> :ok
                end

                targets
            end
          end)
      end
    end
  end

  # The loaded runtime selects the adapter. A compile-time test mock cannot
  # be inherited by independent QA nodes that deliberately use real SQL/cache.
  defp cache_provider, do: Pleroma.Config.get([:cachex, :provider], Cachex)

  defp read_relationship_projection(cache, key) do
    case cache_provider().get(cache, key) do
      {:ok, projection} ->
        case relationship_projection_targets(cache, projection) do
          {:ok, targets} ->
            {:hit, targets}

          :miss ->
            # Address-only following entries belong to the preceding cache
            # format. Rebuild them without treating a normal upgrade as damage.
            legacy_following = cache == :following_cache and is_list(projection)

            if not is_nil(projection) and not legacy_following,
              do: log_user_cache_failure(:read, key, :invalid_entry)

            :miss
        end

      {:error, reason} = error ->
        log_user_cache_failure(:read, key, reason)
        error
    end
  end

  defp load_relationship_projection(cache, loader) do
    {projection, options} = loader.()
    {:ok, targets} = relationship_projection_targets(cache, projection)
    {targets, projection, options}
  end

  defp relationship_projection_targets(
         :following_cache,
         %{addresses: addresses, actor_ap_ids: actor_ap_ids}
       )
       when is_list(addresses) and is_list(actor_ap_ids),
       do: {:ok, addresses}

  defp relationship_projection_targets(cache, targets)
       when cache != :following_cache and is_list(targets),
       do: {:ok, targets}

  defp relationship_projection_targets(_cache, _projection), do: :miss

  defp with_relationship_projection_lock(user, cache, key, callback) do
    owner_lock = fn -> CacheLock.with_key({:user_cache, user.id}, callback) end

    if cache == :following_cache or
         (cache == :user_cache and relationship_policy_cache_key?(key)) do
      # Lock order is target-membership barrier, then account ID. A cascade
      # cleanup must also wait for refills whose keys were not warm when its
      # bounded cache scan began. Warm reads do not take this barrier.
      CacheLock.with_key({:relationship_target_cache, :membership}, owner_lock)
    else
      owner_lock.()
    end
  end

  @doc "Evicts a source's cached policy after a successful relationship mutation."
  def invalidate_relationship_cache(%User{} = source, type) when type in [:block, :mute] do
    id = source.id
    key = "#{if type == :block, do: "blocked", else: "muted"}_users_ap_ids:#{source.ap_id}"

    Repo.after_commit_cache({:relationship_policy_cache, id, type}, fn ->
      result =
        CacheLock.with_key({:user_cache, id}, fn -> delete_user_cache(:user_cache, key) end)

      replicate_user_cache(user_cache_identity(source), result)
    end)
  end

  def invalidate_relationship_cache(_source, _type), do: :ok

  @relationship_policy_cache_query Cachex.Query.build(
                                     output: {:key, :value},
                                     where: {:is_list, :value}
                                   )

  @following_projection_cache_query Cachex.Query.build(output: {:key, :value})

  @doc "Evicts warm relationship projections depending on an actor's AP URI."
  def invalidate_relationship_target_cache(actor_id) when is_binary(actor_id) do
    result =
      Repo.after_commit_cache({:relationship_target_cache, actor_id}, fn ->
        local_result = invalidate_relationship_target_cache_locally(actor_id)
        peer_result = CacheReplication.evict_relationship_target(actor_id)
        if match?({:error, _}, local_result), do: local_result, else: peer_result
      end)

    if result == {:ok, :deferred}, do: :ok, else: result
  end

  @doc false
  def invalidate_relationship_target_cache_locally(actor_id) when is_binary(actor_id) do
    CacheLock.with_key({:relationship_target_cache, :membership}, fn ->
      invalidate_relationship_target_cache_now(actor_id)
    end)
  end

  defp invalidate_relationship_target_cache_now(actor_id) do
    # FK cascades bypass block/mute API callbacks. Stream only warm projections
    # in bounded pages rather than loading every affected account or clearing
    # unrelated profile caches. Soft purges never call this physical-delete path.
    with :ok <-
           invalidate_warm_relationship_projections(
             :user_cache,
             @relationship_policy_cache_query,
             actor_id
           ),
         :ok <-
           invalidate_warm_relationship_projections(
             :following_cache,
             @following_projection_cache_query,
             actor_id
           ) do
      :ok
    end
  end

  defp invalidate_warm_relationship_projections(cache, query, actor_id) do
    # Fifty keys per cache page keeps a large warm-cache sweep bounded in memory.
    case cache_provider().stream(cache, query, buffer: 50) do
      {:ok, entries} ->
        Enum.reduce_while(entries, :ok, fn entry, :ok ->
          if cache == :following_cache,
            do: invalidate_following_target_entry(entry, actor_id),
            else: invalidate_relationship_target_entry(entry, actor_id)
        end)

      {:error, :no_cache} ->
        :ok

      error ->
        error
    end
  end

  defp invalidate_relationship_target_entry({key, targets}, actor_id) do
    if relationship_policy_cache_key?(key) and actor_id in targets do
      [_prefix, source_ap_id] = String.split(key, ":", parts: 2)

      deletion =
        delete_relationship_projection(:user_cache, key, source_ap_id)

      case deletion do
        {:ok, _deleted} -> {:cont, :ok}
        {:error, _reason} = error -> {:halt, error}
      end
    else
      {:cont, :ok}
    end
  end

  defp invalidate_following_target_entry(
         {"following_addresses:" <> source_ap_id = key, projection},
         actor_id
       ) do
    if following_projection_depends_on?(projection, actor_id) do
      case delete_relationship_projection(:following_cache, key, source_ap_id) do
        {:ok, _deleted} -> {:cont, :ok}
        {:error, _reason} = error -> {:halt, error}
      end
    else
      {:cont, :ok}
    end
  end

  defp invalidate_following_target_entry(_entry, _actor_id), do: {:cont, :ok}

  defp following_projection_depends_on?(
         %{addresses: addresses, actor_ap_ids: actor_ap_ids},
         actor_id
       )
       when is_list(addresses) and is_list(actor_ap_ids),
       do: actor_id in actor_ap_ids

  # Legacy address lists and damaged entries cannot prove their dependencies.
  # Retire them conservatively during a target sweep; normal reads migrate them.
  defp following_projection_depends_on?(_projection, _actor_id), do: true

  defp delete_relationship_projection(cache, key, source_ap_id) do
    case get_by_ap_id(source_ap_id) do
      %User{id: id} ->
        CacheLock.with_key({:user_cache, id}, fn -> delete_user_cache(cache, key) end)

      nil ->
        delete_user_cache(cache, key)
    end
  end

  defp relationship_policy_cache_key?("blocked_users_ap_ids:" <> _actor), do: true
  defp relationship_policy_cache_key?("muted_users_ap_ids:" <> _actor), do: true
  defp relationship_policy_cache_key?("friends_ap_ids:" <> _actor), do: true
  defp relationship_policy_cache_key?(_key), do: false

  defdelegate following_count(user), to: FollowingRelationship

  @doc """
  Returns followed actor collection addresses with a short-lived cache.

  Follow changes invalidate this cache after their owning SQL commit. The bounded lifetime
  also lets instance reachability changes remove dormant remote actors without
  rebuilding the same large address set for every timeline and notification
  request.
  """
  def following(user) do
    cached_relationship_projection(user, :following_cache, following_cache_key(user), fn ->
      projection =
        case get_by_id(user.id) do
          %User{} = current ->
            if Repo.in_transaction?() do
              # Private SQL reads are never published, so they do not need the
              # additional dependency query used to protect a shared cache fill.
              %{addresses: FollowingRelationship.following(current), actor_ap_ids: []}
            else
              FollowingRelationship.following_cache_projection(current)
            end

          nil ->
            %{addresses: [], actor_ap_ids: []}
        end

      {projection, expire: following_cache_ttl()}
    end)
  end

  def invalidate_following_cache(%__MODULE__{} = user) do
    id = user.id
    key = following_cache_key(user)

    Repo.after_commit_cache({:following_cache, id, key}, fn ->
      result =
        CacheLock.with_key({:user_cache, id}, fn -> delete_user_cache(:following_cache, key) end)

      replicate_user_cache(user_cache_identity(user), result)
    end)
  end

  defp following_cache_key(user), do: "following_addresses:#{user.ap_id}"

  defp following_cache_ttl do
    case Config.get([:instance, :following_cache_ttl], @default_following_cache_ttl) do
      ttl when is_integer(ttl) and ttl > 0 -> ttl
      _ -> @default_following_cache_ttl
    end
  end

  defdelegate following?(follower, followed), to: FollowingRelationship
  defdelegate following_ap_ids(user), to: FollowingRelationship
  defdelegate get_follow_requests(user, params \\ %{}), to: FollowingRelationship
  defdelegate get_outgoing_follow_requests(user, params \\ %{}), to: FollowingRelationship
  defdelegate search(query, opts \\ []), to: User.Search

  @doc """
  Dumps Flake Id to SQL-compatible format (16-byte UUID).
  E.g. "9pQtDGXuq4p3VlcJEm" -> <<0, 0, 1, 110, 179, 218, 42, 92, 213, 41, 44, 227, 95, 213, 0, 0>>
  """
  def binary_id(source_id) when is_binary(source_id) do
    {:ok, dumped_id} = FlakeId.Ecto.CompatType.dump(source_id)
    dumped_id
  end

  def binary_id(source_ids) when is_list(source_ids) do
    Enum.map(source_ids, &binary_id/1)
  end

  def binary_id(%User{} = user), do: binary_id(user.id)

  @doc "Returns status account"
  @spec account_status(User.t()) :: account_status()
  def account_status(%User{is_active: false}), do: :deactivated
  def account_status(%User{password_reset_pending: true}), do: :password_reset_pending
  def account_status(%User{local: true, is_approved: false}), do: :approval_pending
  def account_status(%User{local: true, is_confirmed: false}), do: :confirmation_pending
  def account_status(%User{}), do: :active

  @spec visible_for(User.t(), User.t() | nil) ::
          :visible
          | :invisible
          | :restricted_unauthenticated
          | :deactivated
          | :confirmation_pending
  def visible_for(user, for_user \\ nil)

  def visible_for(%User{invisible: true}, _), do: :invisible

  def visible_for(%User{id: user_id}, %User{id: user_id}), do: :visible

  def visible_for(%User{} = user, nil) do
    if restrict_unauthenticated?(user) do
      :restrict_unauthenticated
    else
      visible_account_status(user)
    end
  end

  def visible_for(%User{} = user, for_user) do
    if privileged?(for_user, :users_manage_activation_state) do
      :visible
    else
      visible_account_status(user)
    end
  end

  def visible_for(_, _), do: :invisible

  defp restrict_unauthenticated?(%User{local: true}) do
    Config.restrict_unauthenticated_access?(:profiles, :local)
  end

  defp restrict_unauthenticated?(%User{local: _}) do
    Config.restrict_unauthenticated_access?(:profiles, :remote)
  end

  defp visible_account_status(user) do
    status = account_status(user)

    if status in [:active, :password_reset_pending] do
      :visible
    else
      status
    end
  end

  @doc """
  Check a publication author's stored activation state, not profile preferences.

  Unknown actors retain their cached content while identity hydration catches
  up. This lookup never fetches an actor over the network. An account owner or
  a native activation-state moderator can still inspect a disabled author's
  publications; foreign role claims do not grant that privilege.
  """
  @spec publication_author_visible?(String.t(), User.t() | nil) :: boolean()
  def publication_author_visible?(ap_id, for_user \\ nil) do
    publication_author_visible?(ap_id, for_user, %{})
  end

  @doc "Apply the author policy with exact actor results already loaded for the page."
  def publication_author_visible?(ap_id, for_user, authors)
      when is_binary(ap_id) and ap_id != "" do
    if JSONSafety.text?(ap_id) do
      case Map.get_lazy(authors, ap_id, fn -> get_cached_by_ap_id(ap_id) end) do
        %User{ap_id: ^ap_id, is_active: false} = author ->
          publication_owner?(author, for_user) or
            privileged?(for_user, :users_manage_activation_state)

        %User{ap_id: ^ap_id} ->
          true

        nil ->
          true

        _ ->
          false
      end
    else
      false
    end
  end

  def publication_author_visible?(_ap_id, _for_user, _authors), do: false

  defp publication_owner?(%User{id: id}, %User{id: id}) when not is_nil(id), do: true
  defp publication_owner?(_author, _for_user), do: false

  @spec privileged?(User.t(), atom()) :: boolean()
  def privileged?(%User{is_admin: false, is_moderator: false}, _), do: false

  def privileged?(
        %User{local: true, is_admin: is_admin, is_moderator: is_moderator},
        privilege_tag
      ),
      do:
        privileged_for?(privilege_tag, is_admin, :admin_privileges) or
          privileged_for?(privilege_tag, is_moderator, :moderator_privileges)

  def privileged?(_, _), do: false

  defp privileged_for?(privilege_tag, true, config_role_key),
    do: privilege_tag in Config.get([:instance, config_role_key])

  defp privileged_for?(_, _, _), do: false

  @spec privileges(User.t()) :: [atom()]
  def privileges(%User{local: false}) do
    []
  end

  def privileges(%User{is_moderator: false, is_admin: false}) do
    []
  end

  def privileges(%User{local: true, is_moderator: true, is_admin: true}) do
    (Config.get([:instance, :moderator_privileges]) ++ Config.get([:instance, :admin_privileges]))
    |> Enum.uniq()
  end

  def privileges(%User{local: true, is_moderator: true, is_admin: false}) do
    Config.get([:instance, :moderator_privileges])
  end

  def privileges(%User{local: true, is_moderator: false, is_admin: true}) do
    Config.get([:instance, :admin_privileges])
  end

  @spec invisible?(User.t()) :: boolean()
  def invisible?(%User{invisible: true}), do: true
  def invisible?(_), do: false

  def avatar_url(user, options \\ []) do
    case user.avatar do
      %{"url" => [%{"href" => href} | _]} ->
        href

      _ ->
        unless options[:no_default] do
          Config.get([:assets, :default_user_avatar], "#{Endpoint.url()}/images/avi.png")
        end
    end
  end

  def banner_url(user, options \\ []) do
    case user.banner do
      %{"url" => [%{"href" => href} | _]} -> href
      _ -> !options[:no_default] && "#{Endpoint.url()}/images/banner.png"
    end
  end

  def image_description(image, default \\ "")

  def image_description(%{"name" => name}, _default), do: name
  def image_description(_, default), do: default

  # Should probably be renamed or removed
  @spec ap_id(User.t()) :: String.t()
  def ap_id(%User{nickname: nickname}), do: "#{Endpoint.url()}/users/#{nickname}"

  @spec ap_followers(User.t()) :: String.t()
  def ap_followers(%User{follower_address: fa}) when is_binary(fa), do: fa
  def ap_followers(%User{} = user), do: "#{ap_id(user)}/followers"

  @spec ap_following(User.t()) :: String.t()
  def ap_following(%User{following_address: fa}) when is_binary(fa), do: fa
  def ap_following(%User{} = user), do: "#{ap_id(user)}/following"

  @spec ap_featured_collection(User.t()) :: String.t()
  def ap_featured_collection(%User{featured_address: fa}) when is_binary(fa), do: fa

  def ap_featured_collection(%User{} = user), do: "#{ap_id(user)}/collections/featured"

  defp truncate_fields_param(params) do
    if Map.has_key?(params, :fields) do
      Map.put(params, :fields, Enum.map(params[:fields], &truncate_field/1))
    else
      params
    end
  end

  defp truncate_if_exists(params, key, max_length) do
    if Map.has_key?(params, key) and is_binary(params[key]) do
      value = Pleroma.TextBoundary.truncate_utf8(params[key], max_length, max_length * 4)
      Map.put(params, key, value)
    else
      params
    end
  end

  # A peer may advertise followers without advertising a following collection.
  # Preserve its supplied URI so casting and column-limit validation see it.
  defp fix_follower_address(%{follower_address: _} = params), do: params

  defp fix_follower_address(%{nickname: nickname} = params),
    do: Map.put(params, :follower_address, ap_followers(%User{nickname: nickname}))

  defp fix_follower_address(params), do: params

  # Identity byte budgets and SQL column character limits are independent.
  # Preserve the four legacy varchar(255) limits without silently changing
  # an actor URI. Unindexed text endpoints retain a generous request-line cap.
  @remote_column_fields [:ap_id, :follower_address, :following_address, :featured_address]
  @remote_column_max_characters 255
  @remote_endpoint_fields [:inbox, :shared_inbox, :outbox_address, :attributed_to_address, :uri]
  @remote_endpoint_max_bytes 8_192

  def remote_user_changeset(struct \\ %User{local: false}, params) do
    original_text = Map.take(params, [:name, :bio])

    params =
      case Map.get(params, :bio) do
        bio when is_binary(bio) -> Map.put(params, :bio, Pleroma.HTML.filter_tags(bio))
        _ -> params
      end

    bio_limit = Config.get([:instance, :user_bio_length], 5000)
    name_limit = Config.get([:instance, :user_name_length], 100)
    location_limit = Config.get([:instance, :user_location_length], 50)
    fields_limit = Config.get([:instance, :max_remote_account_fields], 0) || 0

    name =
      case params[:name] do
        name when is_binary(name) and byte_size(name) > 0 -> name
        _ -> params[:nickname]
      end

    params =
      params
      |> Map.put(:name, name)
      |> Map.put_new(:last_refreshed_at, NaiveDateTime.utc_now())
      |> truncate_if_exists(:name, name_limit)
      |> truncate_if_exists(:bio, bio_limit)
      |> maybe_update_remote_fields(fields_limit)
      |> truncate_fields_param()
      |> fix_follower_address()

    avatar_description = image_description_param(params, :avatar_description)
    header_description = image_description_param(params, :header_description)

    struct
    |> cast(
      params,
      [
        :bio,
        :raw_bio,
        :emoji,
        :ap_id,
        :inbox,
        :shared_inbox,
        :outbox_address,
        :attributed_to_address,
        :nickname,
        :public_key,
        :public_key_history,
        :avatar,
        :banner,
        :is_locked,
        :last_refreshed_at,
        :uri,
        :follower_address,
        :following_address,
        :featured_address,
        :hide_followers,
        :hide_follows,
        :hide_followers_count,
        :hide_follows_count,
        :follower_count,
        :fields,
        :identity_proofs,
        :following_count,
        :moderator_count,
        :is_discoverable,
        :is_indexable,
        :posting_restricted_to_mods,
        :invisible,
        :actor_type,
        :actor_types,
        :actor_extensions,
        :also_known_as,
        :accepts_chat_messages,
        :pinned_objects,
        :birthday,
        :show_birthday,
        :location,
        :language
      ]
    )
    |> cast(params, [:name], empty_values: [])
    |> validate_required([:ap_id])
    |> validate_required([:name], trim: false)
    # PostgreSQL counts code points, not graphemes, in varchar limits.
    # Combining characters must not pass validation only to fail at insertion.
    # Keep index-byte validation separate, especially for citext nicknames.
    |> validate_change(:ap_id, &IndexedId.validate_field/2)
    |> validate_change(:nickname, &IndexedId.validate_field/2)
    |> validate_change(:follower_address, &IndexedId.validate_field/2)
    |> validate_change(:following_address, &IndexedId.validate_field/2)
    |> validate_change(:featured_address, &IndexedId.validate_field/2)
    |> validate_remote_column_lengths()
    |> validate_remote_endpoint_lengths()
    |> unique_constraint(:ap_id, name: :users_ap_id_index)
    |> unique_constraint(:nickname)
    |> validate_format(:nickname, @email_regex)
    |> validate_length(:bio, max: bio_limit)
    |> validate_length(:name, max: name_limit)
    |> validate_length(:location, max: location_limit)
    |> validate_length(:actor_types, max: 32)
    |> validate_length(:identity_proofs, max: 8)
    |> validate_change(:actor_types, &validate_actor_type_values/2)
    |> validate_change(:identity_proofs, &validate_identity_proof_values/2)
    |> validate_change(:actor_extensions, &validate_actor_extension_values/2)
    |> validate_fields(true)
    |> maybe_update_image_description(:avatar, avatar_description)
    |> maybe_update_image_description(:banner, header_description)
    |> maybe_preserve_previous_public_key(struct)
    |> validate_remote_storage(original_text)
    |> validate_non_local()
  end

  defp validate_remote_column_lengths(changeset) do
    Enum.reduce(@remote_column_fields, changeset, fn field, changeset ->
      validate_length(changeset, field, max: @remote_column_max_characters, count: :codepoints)
    end)
  end

  defp validate_remote_endpoint_lengths(changeset) do
    Enum.reduce(@remote_endpoint_fields, changeset, fn field, changeset ->
      validate_length(changeset, field, max: @remote_endpoint_max_bytes, count: :bytes)
    end)
  end

  defp validate_remote_storage(changeset, original_text) do
    # Name/bio truncation is display policy, not a way to accept malformed
    # input. Check their original text as well as the final persisted changes.
    changeset =
      Enum.reduce(original_text, changeset, fn {field, value}, changeset ->
        if JSONSafety.storable?(value),
          do: changeset,
          else: add_error(changeset, field, "contains invalid PostgreSQL text")
      end)

    Enum.reduce(Map.keys(changeset.changes), changeset, fn field, changeset ->
      if Keyword.has_key?(changeset.errors, field),
        do: changeset,
        else: validate_change(changeset, field, &JSONSafety.validate_field/2)
    end)
  end

  defp validate_actor_type_values(:actor_types, actor_types) do
    if Enum.all?(actor_types, &(is_binary(&1) and byte_size(&1) <= 512)) do
      []
    else
      [actor_types: "must contain strings no longer than 512 bytes"]
    end
  end

  defp validate_actor_extension_values(:actor_extensions, actor_extensions) do
    if ActorExtensions.valid?(actor_extensions) do
      []
    else
      [actor_extensions: "must be a bounded JSON object"]
    end
  end

  defp validate_identity_proof_values(:identity_proofs, identity_proofs)
       when is_list(identity_proofs) do
    if Enum.all?(identity_proofs, &IdentityProof.storable?/1) do
      []
    else
      [identity_proofs: "must contain bounded, verified identity statements"]
    end
  end

  defp validate_identity_proof_values(:identity_proofs, _identity_proofs),
    do: [identity_proofs: "must be a list of verified identity statements"]

  defp maybe_update_remote_fields(params, fields_limit) do
    Map.update(params, :fields, [], &Enum.take(&1, fields_limit))
  end

  defp maybe_preserve_previous_public_key(changeset, %User{public_key: old_public_key} = user)
       when is_binary(old_public_key) do
    new_public_key = get_field(changeset, :public_key)

    next_user = %{
      user
      | public_key: new_public_key,
        actor_extensions: get_field(changeset, :actor_extensions)
    }

    old_entry = Pleroma.Keys.public_key_history_entry(user)
    new_entry = Pleroma.Keys.public_key_history_entry(next_user)

    # Key names can rotate without changing the PEM. Preserve the former
    # binding in either case, but never turn invalid old material into history.
    if is_binary(new_public_key) and is_binary(old_entry) and old_entry != new_entry do
      put_change(
        changeset,
        :public_key_history,
        add_public_key_history_entry(get_field(changeset, :public_key_history) || [], old_entry)
      )
    else
      changeset
    end
  end

  defp maybe_preserve_previous_public_key(changeset, _user), do: changeset

  defp add_public_key_history_entry(history, entry) do
    history
    |> List.wrap()
    |> Enum.reject(&(&1 == entry))
    |> then(&[entry | &1])
    |> Enum.take(5)
  end

  defp validate_non_local(cng) do
    local? = get_field(cng, :local)

    if local? do
      cng
      |> add_error(:local, "User is local, can't update with this changeset.")
    else
      cng
    end
  end

  def update_changeset(struct, params \\ %{}) do
    bio_limit = Config.get([:instance, :user_bio_length], 5000)
    name_limit = Config.get([:instance, :user_name_length], 100)
    location_limit = Config.get([:instance, :user_location_length], 50)
    avatar_description = image_description_param(params, :avatar_description)
    header_description = image_description_param(params, :header_description)

    struct
    |> cast(
      params,
      [
        :bio,
        :raw_bio,
        :name,
        :emoji,
        :avatar,
        :public_key,
        :inbox,
        :shared_inbox,
        :is_locked,
        :no_rich_text,
        :default_scope,
        :banner,
        :hide_follows,
        :hide_followers,
        :hide_followers_count,
        :hide_follows_count,
        :hide_favorites,
        :allow_following_move,
        :also_known_as,
        :background,
        :show_role,
        :skip_thread_containment,
        :fields,
        :raw_fields,
        :pleroma_settings_store,
        :is_discoverable,
        :is_indexable,
        :actor_type,
        :accepts_chat_messages,
        :disclose_client,
        :accepts_email_list,
        :birthday,
        :show_birthday,
        :location,
        :language
      ]
    )
    |> validate_min_age()
    |> unique_constraint(:nickname)
    |> validate_format(:nickname, local_nickname_regex())
    |> validate_length(:bio, max: bio_limit)
    |> validate_length(:location, max: location_limit)
    |> validate_length(:name, min: 1, max: name_limit)
    |> validate_inclusion(:actor_type, ["Person", "Service"])
    |> put_fields()
    |> put_emoji()
    |> put_change_if_present(:bio, &{:ok, parse_bio(&1)})
    |> put_change_if_present(
      :avatar,
      &put_upload(&1, :avatar, image_description_value(avatar_description))
    )
    |> put_change_if_present(
      :banner,
      &put_upload(&1, :banner, image_description_value(header_description))
    )
    |> put_change_if_present(:background, &put_upload(&1, :background))
    |> put_change_if_present(
      :pleroma_settings_store,
      &{:ok, Map.merge(struct.pleroma_settings_store || %{}, &1)}
    )
    |> maybe_update_image_description(:avatar, avatar_description)
    |> maybe_update_image_description(:banner, header_description)
    |> validate_fields(false)
  end

  defp put_fields(changeset) do
    if raw_fields = get_change(changeset, :raw_fields) do
      old_fields = changeset.data.raw_fields

      raw_fields =
        raw_fields
        |> Enum.filter(fn %{"name" => name} -> name != "" end)
        |> Enum.map(&preserve_field_verification(&1, old_fields))

      fields = Enum.map(raw_fields, fn field -> Map.update!(field, "value", &parse_fields/1) end)

      changeset
      |> put_change(:raw_fields, raw_fields)
      |> put_change(:fields, fields)
    else
      changeset
    end
  end

  defp preserve_field_verification(field, old_fields) do
    previous = Enum.find(old_fields, fn %{"value" => value} -> field["value"] == value end)

    if previous && Map.has_key?(previous, "verified_at") do
      Map.put(field, "verified_at", previous["verified_at"])
    else
      field
    end
  end

  defp parse_fields(value) do
    value
    |> Formatter.linkify(mentions_format: :full)
    |> elem(0)
  end

  defp put_emoji(changeset) do
    emojified_fields = [:bio, :name, :raw_fields]

    if Enum.any?(changeset.changes, fn {k, _} -> k in emojified_fields end) do
      bio = Emoji.Formatter.get_emoji_map(get_field(changeset, :bio))
      name = Emoji.Formatter.get_emoji_map(get_field(changeset, :name))

      emoji = Map.merge(bio, name)

      emoji =
        changeset
        |> get_field(:raw_fields)
        |> Enum.reduce(emoji, fn x, acc ->
          Map.merge(acc, Emoji.Formatter.get_emoji_map(x["name"] <> x["value"]))
        end)

      put_change(changeset, :emoji, emoji)
    else
      changeset
    end
  end

  defp put_change_if_present(changeset, map_field, value_function) do
    with {:ok, value} <- fetch_change(changeset, map_field),
         {:ok, new_value} <- value_function.(value) do
      put_change(changeset, map_field, new_value)
    else
      {:error, :file_too_large} ->
        Ecto.Changeset.validate_change(changeset, map_field, fn map_field, _value ->
          [{map_field, "file is too large"}]
        end)

      {:error, :invalid_image_type} ->
        Ecto.Changeset.add_error(changeset, map_field, "file is not an image")

      _ ->
        changeset
    end
  end

  @image_description_not_set :__image_description_not_set

  defp image_description_param(params, key) do
    case Map.fetch(params, key) do
      {:ok, value} ->
        value

      :error ->
        Map.get(params, Atom.to_string(key), @image_description_not_set)
    end
  end

  defp image_description_value(@image_description_not_set), do: nil
  defp image_description_value(value), do: value

  defp put_upload(value, type, description \\ nil) do
    with %Plug.Upload{} <- value,
         {:ok, object} <- ActivityPub.upload(value, type: type, description: description) do
      {:ok, object.data}
    end
  end

  defp maybe_update_image_description(changeset, _image_field, @image_description_not_set) do
    changeset
  end

  defp maybe_update_image_description(changeset, image_field, description) do
    with {:image_missing, true} <- {:image_missing, not changed?(changeset, image_field)},
         {:existing_image, %{"id" => id}} <-
           {:existing_image, Map.get(changeset.data, image_field)},
         {:object, %Object{} = object} <- {:object, Object.get_by_ap_id(id)},
         {:ok, object} <- Object.update_data(object, %{"name" => description}) do
      put_change(changeset, image_field, object.data)
    else
      _ -> changeset
    end
  end

  def update_as_admin_changeset(struct, params) do
    struct
    |> update_changeset(params)
    |> cast(params, [:email])
    |> delete_change(:also_known_as)
    |> unique_constraint(:email)
    |> validate_format(:email, @email_regex)
    |> validate_inclusion(:actor_type, ["Person", "Service"])
  end

  @spec update_as_admin(User.t(), map()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def update_as_admin(user, params) do
    params = Map.put(params, "password_confirmation", params["password"])
    changeset = update_as_admin_changeset(user, params)

    if params["password"] do
      reset_password(user, changeset, params)
    else
      User.update_and_set_cache(changeset)
    end
  end

  def password_update_changeset(struct, params) do
    struct
    |> cast(params, [:password, :password_confirmation])
    |> validate_required([:password, :password_confirmation])
    |> validate_confirmation(:password)
    |> put_password_hash()
    |> put_change(:password_reset_pending, false)
  end

  @spec reset_password(User.t(), map()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def reset_password(%User{} = user, params) do
    reset_password(user, user, params)
  end

  def reset_password(%User{id: user_id} = user, struct, params) do
    oauth_tokens = Repo.all(OAuth.Token.Query.get_by_user(user_id))

    multi =
      Multi.new()
      |> Multi.update(:user, password_update_changeset(struct, params))
      |> Multi.delete_all(:tokens, OAuth.Token.Query.get_by_user(user_id))
      |> Multi.delete_all(:auth, OAuth.Authorization.delete_by_user_query(user))

    case Repo.transaction(multi) do
      {:ok, %{user: user} = _} ->
        Enum.each(oauth_tokens, &Pleroma.Web.Streamer.close_streams_by_oauth_token/1)
        set_cache(user)

      {:error, _, changeset, _} ->
        {:error, changeset}
    end
  end

  def update_password_reset_pending(user, value) do
    user
    |> change()
    |> put_change(:password_reset_pending, value)
    |> update_and_set_cache()
  end

  def force_password_reset_async(user) do
    BackgroundWorker.enqueue("force_password_reset", %{"user_id" => user.id})
  end

  @spec force_password_reset(User.t()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def force_password_reset(user), do: update_password_reset_pending(user, true)

  # Used to auto-register LDAP accounts which won't have a password hash stored locally
  def register_changeset_ldap(struct, params = %{password: password})
      when is_nil(password) do
    params = Map.put_new(params, :accepts_chat_messages, true)

    params =
      if Map.has_key?(params, :email) do
        Map.put_new(params, :email, params[:email])
      else
        params
      end

    struct
    |> cast(params, [
      :name,
      :nickname,
      :email,
      :accepts_chat_messages,
      :accepts_email_list
    ])
    |> validate_required([:name, :nickname])
    |> unique_constraint(:nickname)
    # LDAP must handle the same database identity constraints as password
    # signup, including case variants and collisions committed after casting.
    |> unique_constraint(:email)
    |> validate_not_restricted_nickname(:nickname)
    |> validate_format(:nickname, local_nickname_regex())
    |> put_ap_id()
    |> unique_constraint(:ap_id)
    |> put_following_and_follower_and_featured_address()
    |> put_private_key()
  end

  def register_changeset(struct, params \\ %{}, opts \\ []) do
    bio_limit = Config.get([:instance, :user_bio_length], 5000)
    name_limit = Config.get([:instance, :user_name_length], 100)
    reason_limit = Config.get([:instance, :registration_reason_length], 500)
    params = Map.put_new(params, :accepts_chat_messages, true)

    confirmed? =
      if is_nil(opts[:confirmed]) do
        !Config.get([:instance, :account_activation_required])
      else
        opts[:confirmed]
      end

    approved? =
      if is_nil(opts[:approved]) do
        !Config.get([:instance, :account_approval_required])
      else
        opts[:approved]
      end

    struct
    |> confirmation_changeset(set_confirmation: confirmed?)
    |> approval_changeset(set_approval: approved?)
    |> cast(params, [
      :bio,
      :raw_bio,
      :email,
      :name,
      :nickname,
      :password,
      :password_confirmation,
      :emoji,
      :accepts_chat_messages,
      :registration_reason,
      :accepts_email_list,
      :birthday,
      :language
    ])
    |> validate_required([:name, :nickname, :password, :password_confirmation])
    |> validate_confirmation(:password)
    |> unique_constraint(:email)
    |> validate_format(:email, @email_regex)
    |> validate_email_not_in_blacklisted_domain(:email)
    |> unique_constraint(:nickname)
    |> validate_not_restricted_nickname(:nickname)
    |> validate_format(:nickname, local_nickname_regex())
    |> validate_length(:bio, max: bio_limit)
    |> validate_length(:name, min: 1, max: name_limit)
    |> update_change(:registration_reason, &strip_registration_reason/1)
    |> validate_length(:registration_reason, max: reason_limit)
    |> maybe_validate_required_email(opts[:external])
    |> maybe_validate_required_birthday
    |> validate_min_age()
    |> put_password_hash
    |> put_ap_id()
    |> unique_constraint(:ap_id)
    |> put_following_and_follower_and_featured_address()
    |> put_private_key()
  end

  defp strip_registration_reason(reason) when is_binary(reason) do
    reason
    |> HTML.strip_tags()
    |> HtmlEntities.decode()
  end

  defp strip_registration_reason(reason), do: reason

  def validate_not_restricted_nickname(changeset, field) do
    validate_change(changeset, field, fn _, value ->
      valid? =
        [User, :restricted_nicknames]
        |> Config.get()
        |> Enum.all?(fn restricted_nickname ->
          String.downcase(value) != String.downcase(restricted_nickname)
        end)

      if valid?, do: [], else: [nickname: "Invalid nickname"]
    end)
  end

  def validate_email_not_in_blacklisted_domain(changeset, field) do
    validate_change(changeset, field, fn _, value ->
      valid? =
        [User, :email_blacklist]
        |> Config.get()
        |> Enum.all?(fn blacklisted_domain ->
          blacklisted_domain_downcase = String.downcase(blacklisted_domain)

          !String.ends_with?(String.downcase(value), [
            "@" <> blacklisted_domain_downcase,
            "." <> blacklisted_domain_downcase
          ])
        end)

      if valid?, do: [], else: [email: "Invalid email"]
    end)
  end

  def maybe_validate_required_email(changeset, true), do: changeset

  def maybe_validate_required_email(changeset, _) do
    if Config.get([:instance, :account_activation_required]) do
      validate_required(changeset, [:email])
    else
      changeset
    end
  end

  defp maybe_validate_required_birthday(changeset) do
    if Config.get([:instance, :birthday_required]) do
      validate_required(changeset, [:birthday])
    else
      changeset
    end
  end

  defp validate_min_age(changeset) do
    changeset
    |> validate_change(:birthday, fn :birthday, birthday ->
      valid? =
        Date.utc_today()
        |> Date.diff(birthday) >=
          Config.get([:instance, :birthday_min_age])

      if valid?, do: [], else: [birthday: "Invalid age"]
    end)
  end

  defp put_ap_id(changeset) do
    ap_id = ap_id(%User{nickname: get_field(changeset, :nickname)})
    put_change(changeset, :ap_id, ap_id)
  end

  defp put_following_and_follower_and_featured_address(changeset) do
    user = %User{nickname: get_field(changeset, :nickname)}
    followers = ap_followers(user)
    following = ap_following(user)
    featured = ap_featured_collection(user)

    changeset
    |> put_change(:follower_address, followers)
    |> put_change(:following_address, following)
    |> put_change(:featured_address, featured)
  end

  defp put_private_key(changeset) do
    {:ok, pem} = Keys.generate_rsa_pem()

    changeset
    |> put_change(:keys, pem)
    |> put_change(:public_key, public_key_pem_from_private_key(pem))
  end

  defp public_key_pem_from_private_key(pem) do
    {:ok, _, public_key} = Keys.keys_from_pem(pem)
    entry = :public_key.pem_entry_encode(:SubjectPublicKeyInfo, public_key)

    entry
    |> List.wrap()
    |> :public_key.pem_encode()
    |> String.trim_trailing()
    |> Kernel.<>("\n")
  end

  defp autofollow_users(user) do
    candidates = Config.get([:instance, :autofollowed_nicknames])

    autofollowed_users =
      %{nickname: candidates, local: true, is_active: true}
      |> User.Query.build()
      |> Repo.all()

    follow_all(user, autofollowed_users)
  end

  defp autofollowing_users(user) do
    candidates = Config.get([:instance, :autofollowing_nicknames])

    %{nickname: candidates, local: true, deactivated: false}
    |> User.Query.build()
    |> Repo.all()
    |> Enum.each(&follow(&1, user, :follow_accept))

    {:ok, :success}
  end

  @doc "Inserts provided changeset, performs post-registration actions (confirmation email sending etc.)"
  def register(%Ecto.Changeset{} = changeset) do
    with {:ok, user} <- Repo.insert(changeset) do
      Notify.trigger_webhooks(user, :"account.created")
      post_register_action(user)
    end
  end

  def post_register_action(%User{is_confirmed: false} = user) do
    with {:ok, _} <- maybe_send_confirmation_email(user) do
      {:ok, user}
    end
  end

  def post_register_action(%User{is_approved: false} = user) do
    with {:ok, _} <- send_user_approval_email(user),
         {:ok, _} <- send_admin_approval_emails(user) do
      {:ok, user}
    end
  end

  def post_register_action(%User{is_approved: true, is_confirmed: true} = user) do
    with {:ok, user} <- autofollow_users(user),
         {:ok, _} <- autofollowing_users(user),
         {:ok, user} <- set_cache(user),
         {:ok, _} <- maybe_send_registration_email(user),
         {:ok, _} <- maybe_send_welcome_email(user),
         {:ok, _} <- maybe_send_welcome_message(user),
         {:ok, _} <- maybe_send_welcome_chat_message(user) do
      {:ok, user}
    end
  end

  defp send_user_approval_email(%User{email: email} = user) when is_binary(email) do
    user
    |> Pleroma.Emails.UserEmail.approval_pending_email()
    |> Mailer.deliver_async()

    {:ok, :enqueued}
  end

  defp send_user_approval_email(_user) do
    {:ok, :skipped}
  end

  defp send_admin_approval_emails(user) do
    all_superusers()
    |> Enum.filter(fn user -> not is_nil(user.email) end)
    |> Enum.each(fn superuser ->
      superuser
      |> Pleroma.Emails.AdminEmail.new_unapproved_registration(user)
      |> Mailer.deliver_async()
    end)

    {:ok, :enqueued}
  end

  defp maybe_send_welcome_message(user) do
    if User.WelcomeMessage.enabled?() do
      User.WelcomeMessage.post_message(user)
      {:ok, :enqueued}
    else
      {:ok, :noop}
    end
  end

  defp maybe_send_welcome_chat_message(user) do
    if User.WelcomeChatMessage.enabled?() do
      User.WelcomeChatMessage.post_message(user)
      {:ok, :enqueued}
    else
      {:ok, :noop}
    end
  end

  defp maybe_send_welcome_email(%User{email: email} = user) when is_binary(email) do
    if User.WelcomeEmail.enabled?() do
      User.WelcomeEmail.send_email(user)
      {:ok, :enqueued}
    else
      {:ok, :noop}
    end
  end

  defp maybe_send_welcome_email(_), do: {:ok, :noop}

  @spec maybe_send_confirmation_email(User.t()) :: {:ok, :enqueued | :noop}
  def maybe_send_confirmation_email(%User{is_confirmed: false, email: email} = user)
      when is_binary(email) do
    if Config.get([:instance, :account_activation_required]) do
      send_confirmation_email(user)
      {:ok, :enqueued}
    else
      {:ok, :noop}
    end
  end

  def maybe_send_confirmation_email(_), do: {:ok, :noop}

  @spec send_confirmation_email(User.t()) :: User.t()
  def send_confirmation_email(%User{} = user) do
    user
    |> Pleroma.Emails.UserEmail.account_confirmation_email()
    |> Mailer.deliver_async()

    user
  end

  @spec maybe_send_registration_email(User.t()) :: {:ok, :enqueued | :noop}
  defp maybe_send_registration_email(%User{email: email} = user) when is_binary(email) do
    with false <- User.WelcomeEmail.enabled?(),
         false <- Config.get([:instance, :account_activation_required], false),
         false <- Config.get([:instance, :account_approval_required], false) do
      user
      |> Pleroma.Emails.UserEmail.successful_registration_email()
      |> Mailer.deliver_async()

      {:ok, :enqueued}
    else
      _ ->
        {:ok, :noop}
    end
  end

  defp maybe_send_registration_email(_), do: {:ok, :noop}

  def needs_update?(%User{local: true}), do: false

  def needs_update?(%User{local: false, last_refreshed_at: nil}), do: true

  def needs_update?(%User{local: false} = user) do
    NaiveDateTime.diff(NaiveDateTime.utc_now(), user.last_refreshed_at) >= 86_400
  end

  def needs_update?(_), do: true

  # Remember a failed background refresh on the actor because Oban prunes
  # terminal jobs before the cooldown ends. Automatic refresh can probe again
  # after six hours, shorter than the usual day between successful refreshes.
  @actor_refresh_failure_cooldown_seconds 6 * 60 * 60

  @doc false
  def automatic_actor_refresh_deferred?(%User{
        local: false,
        last_actor_refresh_failure_at: %NaiveDateTime{} = failed_at,
        last_refreshed_at: refreshed_at
      }) do
    (is_nil(refreshed_at) or NaiveDateTime.compare(refreshed_at, failed_at) == :lt) and
      NaiveDateTime.diff(NaiveDateTime.utc_now(), failed_at) <
        @actor_refresh_failure_cooldown_seconds
  end

  def automatic_actor_refresh_deferred?(_), do: false

  @doc false
  def record_actor_refresh_failure(%User{local: false} = user, %DateTime{} = cycle_started_at) do
    started_at = DateTime.to_naive(cycle_started_at)
    failed_at = NaiveDateTime.utc_now()

    # A successful refresh or another terminal job may have changed the row
    # since this job started. Compare both timestamps in the write so an older
    # worker cannot overwrite a newer result or keep moving its deadline.
    query =
      from(u in User,
        where: u.id == ^user.id and u.ap_id == ^user.ap_id and not u.local,
        where: is_nil(u.last_refreshed_at) or u.last_refreshed_at < ^started_at,
        where:
          is_nil(u.last_actor_refresh_failure_at) or u.last_actor_refresh_failure_at < ^started_at
      )

    case Repo.update_all(query, set: [last_actor_refresh_failure_at: failed_at]) do
      {1, _} -> invalidate_cache(user)
      {0, _} -> :ok
    end
  end

  @spec maybe_direct_follow(User.t(), User.t()) :: {:ok, User.t()} | {:error, String.t()}

  # "Locked" (self-locked) users demand explicit authorization of follow requests
  def maybe_direct_follow(%User{} = follower, %User{local: true, is_locked: true} = followed) do
    follow(follower, followed, :follow_pending)
  end

  def maybe_direct_follow(%User{} = follower, %User{local: true} = followed) do
    follow(follower, followed)
  end

  def maybe_direct_follow(%User{} = follower, %User{} = followed) do
    {:ok, follower, followed}
  end

  @doc "A mass follow for local users. Respects blocks in both directions but does not create activities."
  @spec follow_all(User.t(), list(User.t())) :: {atom(), User.t()}
  def follow_all(follower, followeds) do
    followeds
    |> Enum.reject(fn followed -> blocks?(follower, followed) || blocks?(followed, follower) end)
    |> Enum.each(&follow(follower, &1, :follow_accept))

    set_cache(follower)
  end

  def follow(%User{} = follower, %User{} = followed, state \\ :follow_accept) do
    deny_follow_blocked = Config.get([:user, :deny_follow_blocked])

    cond do
      not followed.is_active ->
        {:error, "Could not follow user: #{followed.nickname} is deactivated."}

      deny_follow_blocked and blocks?(followed, follower) ->
        {:error, "Could not follow user: #{followed.nickname} blocked you."}

      true ->
        FollowingRelationship.follow(follower, followed, state)
    end
  end

  def unfollow(%User{ap_id: ap_id}, %User{ap_id: ap_id}) do
    {:error, "Not subscribed!"}
  end

  @spec unfollow(User.t(), User.t()) :: {:ok, User.t(), Activity.t()} | {:error, String.t()}
  def unfollow(%User{} = follower, %User{} = followed) do
    case do_unfollow(follower, followed) do
      {:ok, follower, followed} ->
        {:ok, follower, Utils.fetch_latest_follow(follower, followed)}

      error ->
        error
    end
  end

  @spec do_unfollow(User.t(), User.t()) :: {:ok, User.t(), User.t()} | {:error, String.t()}
  defp do_unfollow(%User{} = follower, %User{} = followed) do
    case get_follow_state(follower, followed) do
      state when state in [:follow_pending, :follow_accept] ->
        FollowingRelationship.unfollow(follower, followed)

      nil ->
        {:error, "Not subscribed!"}
    end
  end

  @doc "Returns follow state as Pleroma.FollowingRelationship.State value"
  def get_follow_state(%User{} = follower, %User{} = following) do
    following_relationship = FollowingRelationship.get(follower, following)
    get_follow_state(follower, following, following_relationship)
  end

  def get_follow_state(
        %User{} = follower,
        %User{} = following,
        following_relationship
      ) do
    case {following_relationship, following.local} do
      {nil, false} ->
        case Utils.fetch_latest_follow(follower, following) do
          %Activity{data: %{"state" => state}} when state in ["pending", "accept"] ->
            FollowingRelationship.state_to_enum(state)

          _ ->
            nil
        end

      {%{state: state}, _} ->
        state

      {nil, _} ->
        nil
    end
  end

  def locked?(%User{} = user) do
    user.is_locked || false
  end

  def get_by_id(id) do
    Repo.get_by(User, id: id)
  end

  def get_by_ap_id(ap_id) do
    if JSONSafety.text?(ap_id), do: Repo.get_by(User, ap_id: ap_id)
  end

  def get_by_uri(uri) do
    if JSONSafety.text?(uri), do: Repo.get_by(User, uri: uri)
  end

  def get_all_by_ap_id(ap_ids) when is_list(ap_ids) do
    ap_ids = Enum.filter(ap_ids, &JSONSafety.text?/1)

    Repo.all(
      from(u in __MODULE__,
        where: u.ap_id in ^ap_ids
      )
    )
  end

  def get_all_by_ap_id(_ap_ids), do: []

  def get_all_by_ids(ids) do
    Repo.all(from(u in __MODULE__, where: u.id in ^ids))
  end

  # This is mostly an SPC migration fix. This guesses the user nickname by taking the last part
  # of the ap_id and the domain and tries to get that user
  def get_by_guessed_nickname(ap_id) when is_binary(ap_id) do
    domain = Instances.host(ap_id)
    name = List.last(String.split(ap_id, "/"))

    if is_binary(domain) and is_binary(name) and name != "" do
      get_cached_by_nickname("#{name}@#{domain}")
    end
  end

  def get_by_guessed_nickname(_), do: nil

  def set_cache({:ok, user}), do: set_cache(user)
  def set_cache({:error, err}), do: {:error, err}

  def set_cache(%User{} = user) do
    identity = user_cache_identity(user)

    # A successful inner save is not an outer commit. Capture only identity
    # fields, then reload the persisted row under the same lock as cold readers.
    # Older callers cannot publish their snapshot over a later update or delete.
    Repo.after_commit_cache({:user_cache, user.id}, fn ->
      result =
        CacheLock.with_key({:user_cache, identity.id}, fn ->
          eviction = invalidate_user_cache_now(identity)

          case get_by_id(identity.id) do
            %User{} = current ->
              current_eviction = invalidate_user_cache_now(current)
              publication = publish_user_cache(current)
              cache_effect_result([eviction, current_eviction, publication])

            nil ->
              eviction
          end
        end)

      replicate_user_cache(identity, result)
    end)

    {:ok, user}
  end

  defp user_cache_identity(user) do
    %{id: user.id, ap_id: user.ap_id, nickname: user.nickname}
  end

  defp publish_user_cache(user) do
    entries = [
      {"ap_id:#{user.ap_id}", user},
      {"nickname:#{user.nickname}", user},
      {"id:#{user.id}", user.ap_id}
    ]

    # Relationship projections are lazy. Publishing friends here while holding
    # only the account lock would bypass the physical-target deletion barrier,
    # and it also adds an unrelated query to every ordinary profile refresh.

    Enum.reduce(entries, {:ok, true}, fn {key, value}, result ->
      write_result = put_user_cache(key, value)
      if match?({:error, _}, result), do: result, else: write_result
    end)
  end

  def update_and_set_cache(struct, params) do
    struct
    |> update_changeset(params)
    |> update_and_set_cache()
  end

  def update_and_set_cache(changeset) do
    # A caller can hold an older actor while another update changes its profile
    # or counters. RETURNING fills untouched persisted fields from the row, not
    # the caller's snapshot. Shared cache publication still waits for the outer
    # commit; a returning row alone does not authorize an early cache effect.
    with {:ok, user} <- Repo.update(changeset, stale_error_field: :id, returning: true),
         %User{} = user <- cache_update_user(user, changeset) do
      if get_change(changeset, :raw_fields) do
        BackgroundWorker.enqueue("verify_fields_links", %{"user_id" => user.id})
      end

      if changeset.data.ap_id != user.ap_id or changeset.data.nickname != user.nickname do
        invalidate_cache(changeset.data)
      end

      if Enum.any?([:ap_id, :follower_address], &Map.has_key?(changeset.changes, &1)) do
        # Other accounts cache this actor's collection address. Own-profile
        # eviction is insufficient, including when its canonical URI changes.
        [changeset.data.ap_id, user.ap_id]
        |> Enum.filter(&(is_binary(&1) and byte_size(&1) > 0))
        |> Enum.uniq()
        |> Enum.each(&invalidate_relationship_target_cache/1)
      end

      set_cache(user)
    else
      nil ->
        invalidate_cache(changeset.data)

        {:error,
         changeset
         |> add_error(:id, "is stale", stale: true)
         |> Map.put(:action, :update)}

      {:error, _reason} = error ->
        error
    end
  end

  # Ecto skips SQL for an unchanged changeset, so RETURNING alone cannot supply
  # a fresh row. Reload that case instead of forcing a redundant database write.
  defp cache_update_user(user, %{changes: changes}) when map_size(changes) == 0 do
    Repo.reload(user)
  end

  defp cache_update_user(user, _changeset), do: user

  def get_user_friends_ap_ids(user) do
    Repo.all(from(u in User.get_friends_query(user), select: u.ap_id))
  end

  @spec get_cached_user_friends_ap_ids(User.t()) :: [String.t()]
  def get_cached_user_friends_ap_ids(user) do
    cached_relationship_projection(user, :user_cache, "friends_ap_ids:#{user.ap_id}", fn ->
      {get_user_friends_ap_ids(user), []}
    end)
  end

  def invalidate_cache(user) do
    identity = user_cache_identity(user)

    # Keep eviction identities separate from the refresh key. A rename may need
    # to evict the old nickname even when a later save coalesces its refresh.
    Repo.after_commit_cache({:user_cache_invalidate, identity}, fn ->
      result = invalidate_cache_locally(identity)
      replicate_user_cache(identity, result)
    end)
  end

  @doc false
  def invalidate_cache_locally(%{id: id} = identity) do
    CacheLock.with_key({:user_cache, id}, fn -> invalidate_user_cache_now(identity) end)
  end

  # Never wait for another node while retaining a local cache lock. Simultaneous
  # updates on both nodes would otherwise wait on each other's locked receiver.
  defp replicate_user_cache(identity, local_result) do
    peer_result = CacheReplication.evict_user(identity)
    if match?({:error, _}, peer_result), do: peer_result, else: local_result
  end

  defp invalidate_user_cache_now(user) do
    previous =
      case cache_provider().get(:user_cache, "ap_id:#{user.ap_id}") do
        {:ok, %User{} = cached} -> [cached]
        _ -> []
      end

    identities = [user | previous]

    user_eviction =
      identities
      |> Enum.flat_map(&user_cache_keys/1)
      |> Enum.uniq()
      |> Enum.reduce({:ok, false}, fn key, result ->
        deletion = delete_user_cache(:user_cache, key)
        if match?({:error, _}, result), do: result, else: deletion
      end)

    following_evictions =
      identities
      |> Enum.map(&following_cache_key/1)
      |> Enum.uniq()
      |> Enum.map(&delete_user_cache(:following_cache, &1))

    cache_effect_result([user_eviction | following_evictions])
  end

  defp cache_effect_result(results) do
    Enum.find(results, &match?({:error, _}, &1)) || List.last(results)
  end

  defp delete_user_cache(cache, key) do
    case cache_provider().del(cache, key) do
      {:error, reason} = error ->
        log_user_cache_failure(:delete, key, reason)
        error

      result ->
        result
    end
  end

  defp user_cache_keys(user) do
    [
      "ap_id:#{user.ap_id}",
      "nickname:#{user.nickname}",
      "id:#{user.id}",
      "friends_ap_ids:#{user.ap_id}",
      "following_addresses:#{user.ap_id}",
      "blocked_users_ap_ids:#{user.ap_id}",
      "muted_users_ap_ids:#{user.ap_id}",
      "visible_follower_count:#{user.id}",
      "visible_following_count:#{user.id}"
    ]
  end

  @spec get_cached_by_ap_id(String.t()) :: User.t() | nil
  def get_cached_by_ap_id(ap_id) when is_binary(ap_id) do
    if JSONSafety.text?(ap_id), do: get_cached_storable_actor(ap_id)
  end

  def get_cached_by_ap_id(_), do: nil

  defp get_cached_storable_actor(ap_id) do
    key = "ap_id:#{ap_id}"

    if Repo.in_transaction?() do
      get_by_ap_id(ap_id)
    else
      case cache_provider().get(:user_cache, key) do
        {:ok, %User{ap_id: ^ap_id} = user} ->
          user

        {:ok, nil} ->
          load_cached_actor(ap_id, key)

        {:ok, _invalid} ->
          log_user_cache_failure(:read, key, :invalid_entry)
          cache_provider().del(:user_cache, key)
          load_cached_actor(ap_id, key)

        {:error, reason} ->
          log_user_cache_failure(:read, key, reason)
          get_by_ap_id(ap_id)
      end
    end
  end

  defp load_cached_actor(ap_id, key) do
    case get_by_ap_id(ap_id) do
      %User{} = loaded ->
        CacheLock.with_key({:user_cache, loaded.id}, fn ->
          case get_by_ap_id(ap_id) do
            %User{id: id} = current when id == loaded.id ->
              cache_loaded_actor(current, key)

            other ->
              other
          end
        end)

      nil ->
        nil
    end
  end

  defp cache_loaded_actor(user, key) do
    put_user_cache(key, user)
    user
  end

  defp put_user_cache(key, value) do
    case cache_provider().put(:user_cache, key, value) do
      {:error, reason} = error ->
        log_user_cache_failure(:write, key, reason)
        error

      result ->
        result
    end
  end

  defp log_user_cache_failure(_operation, _key, :no_cache), do: :ok

  defp log_user_cache_failure(operation, key, reason) do
    # Cache entries can contain private profile fields. Log the failed operation,
    # not the malformed value or an unbounded exception representation.
    Logger.warning(
      "User cache #{operation} failed for " <>
        inspect(key, printable_limit: 200) <>
        ": " <> inspect(reason, limit: 4, printable_limit: 200) <> "; using database result"
    )
  end

  def get_cached_by_id(nil), do: nil

  def get_cached_by_id(id) do
    key = "id:#{id}"

    if Repo.in_transaction?() do
      get_by_id(id)
    else
      case cache_provider().get(:user_cache, key) do
        {:ok, ap_id} when is_binary(ap_id) ->
          case get_cached_by_ap_id(ap_id) do
            %User{id: ^id} = user -> user
            _ -> load_cached_actor_id(id, key)
          end

        {:ok, _missing_or_invalid} ->
          load_cached_actor_id(id, key)

        {:error, reason} ->
          log_user_cache_failure(:read, key, reason)
          get_by_id(id)
      end
    end
  end

  defp load_cached_actor_id(id, key) do
    CacheLock.with_key({:user_cache, id}, fn ->
      case get_by_id(id) do
        %User{} = user ->
          cache_loaded_actor(user, "ap_id:#{user.ap_id}")
          put_user_cache(key, user.ap_id)
          user

        nil ->
          cache_provider().del(:user_cache, key)
          nil
      end
    end)
  end

  def get_cached_by_nickname(nickname) when is_binary(nickname) do
    nickname = String.replace_prefix(nickname, "@", "")
    key = "nickname:#{nickname}"

    if Repo.in_transaction?() do
      nickname_cache_result(get_or_fetch_by_nickname(nickname))
    else
      case cache_provider().get(:user_cache, key) do
        {:ok, %User{nickname: ^nickname} = cached} ->
          case get_cached_by_ap_id(cached.ap_id) do
            %User{nickname: ^nickname} = current -> current
            _ -> load_cached_nickname(nickname)
          end

        {:ok, _missing_or_alias} ->
          load_cached_nickname(nickname)

        {:error, reason} ->
          log_user_cache_failure(:read, key, reason)
          nickname_cache_result(get_or_fetch_by_nickname(nickname))
      end
    end
  end

  def get_cached_by_nickname(_nickname), do: nil

  defp load_cached_nickname(nickname) do
    # WebFinger/remote actor discovery stays outside the cache lock. Cachex's
    # asynchronous fetch courier would commit its snapshot after this lock was
    # released, reopening the invalidation race. Store the canonical key here.
    case get_or_fetch_by_nickname(nickname) do
      {:ok, %User{} = loaded} ->
        CacheLock.with_key({:user_cache, loaded.id}, fn ->
          current =
            get_by_nickname(nickname) ||
              if loaded.nickname != nickname, do: get_by_id(loaded.id)

          case current do
            %User{id: id} = user when id == loaded.id ->
              cache_loaded_actor(user, "ap_id:#{user.ap_id}")
              cache_loaded_actor(user, "nickname:#{user.nickname}")

            other ->
              other
          end
        end)

      _error ->
        nil
    end
  end

  defp nickname_cache_result({:ok, %User{} = user}), do: user
  defp nickname_cache_result(_result), do: nil

  def get_cached_by_nickname_or_id(nickname_or_id, opts \\ []) do
    restrict_to_local = Config.get([:instance, :limit_to_local_content])

    cond do
      is_integer(nickname_or_id) or FlakeId.flake_id?(nickname_or_id) ->
        get_cached_by_id(nickname_or_id) || get_cached_by_nickname(nickname_or_id)

      restrict_to_local == false or not String.contains?(nickname_or_id, "@") ->
        get_cached_by_nickname(nickname_or_id)

      restrict_to_local == :unauthenticated and match?(%User{}, opts[:for]) ->
        get_cached_by_nickname(nickname_or_id)

      true ->
        nil
    end
  end

  @spec get_by_nickname(String.t()) :: User.t() | nil
  def get_by_nickname(nickname) when is_binary(nickname) do
    nickname = String.replace_prefix(nickname, "@", "")

    Repo.get_by(User, nickname: nickname) ||
      case String.split(nickname, "@", parts: 2) do
        [local, host] ->
          # Compare the entire literal host. A suffix or regex metacharacter in
          # a remote handle must never turn its lookup into a local identity.
          if String.downcase(host) == String.downcase(Pleroma.Web.Endpoint.host()) do
            Repo.get_by(User, nickname: local, local: true)
          end

        _ ->
          nil
      end
  end

  def get_by_nickname(_nickname), do: nil

  def get_by_email(email), do: Repo.get_by(User, email: email)

  def get_by_nickname_or_email(nickname_or_email) do
    get_by_nickname(nickname_or_email) || get_by_email(nickname_or_email)
  end

  def fetch_by_nickname(nickname) do
    case resolve_legacy_native_actor(nickname) do
      :not_applicable ->
        if Federation.enabled?() do
          ActivityPub.make_user_from_nickname(nickname)
        else
          {:error, :federation_disabled}
        end

      result ->
        result
    end
  end

  def get_or_fetch_by_nickname(nickname) do
    case get_by_nickname(nickname) do
      %User{} = user ->
        {:ok, user}

      nil ->
        case resolve_legacy_native_actor(nickname) do
          :not_applicable -> get_or_fetch_activitypub_by_nickname(nickname)
          result -> result
        end
    end
  end

  defp get_or_fetch_activitypub_by_nickname(nickname) do
    case String.split(nickname, "@", parts: 2) do
      [nick, domain] when nick != "" and domain != "" ->
        get_known_or_fetch_remote_nickname(nickname)

      _ ->
        activitypub_nickname_result(get_by_nickname(nickname), nickname)
    end
  end

  defp get_known_or_fetch_remote_nickname(nickname) do
    case get_by_nickname(nickname) || Pleroma.User.ActorAlias.get_fresh_user(nickname) do
      %User{} = user -> {:ok, user}
      _ -> fetch_activitypub_nickname(nickname)
    end
  end

  defp fetch_activitypub_nickname(nickname) do
    if Federation.enabled?() do
      nickname
      |> ActivityPub.make_user_from_nickname()
      |> activitypub_nickname_result(nickname)
    else
      {:error, :federation_disabled}
    end
  end

  defp activitypub_nickname_result(%User{} = user, _nickname), do: {:ok, user}
  defp activitypub_nickname_result({:ok, %User{} = user}, _nickname), do: {:ok, user}
  defp activitypub_nickname_result(_result, nickname), do: {:error, "not found " <> nickname}

  @spec get_followers_query(User.t(), pos_integer() | nil) :: Ecto.Query.t()
  def get_followers_query(%User{} = user, nil) do
    User.Query.build(%{followers: user, is_active: true})
  end

  def get_followers_query(%User{} = user, page) do
    user
    |> get_followers_query(nil)
    |> User.Query.paginate(page, 20)
  end

  @spec get_followers_query(User.t()) :: Ecto.Query.t()
  def get_followers_query(%User{} = user), do: get_followers_query(user, nil)

  @spec get_followers(User.t(), pos_integer() | nil) :: {:ok, list(User.t())}
  def get_followers(%User{} = user, page \\ nil) do
    user
    |> get_followers_query(page)
    |> Repo.all()
  end

  @spec get_external_followers(User.t(), pos_integer() | nil) :: {:ok, list(User.t())}
  def get_external_followers(%User{} = user, page \\ nil) do
    user
    |> get_followers_query(page)
    |> User.Query.build(%{external: true})
    |> Repo.all()
  end

  def get_followers_ids(%User{} = user, page \\ nil) do
    user
    |> get_followers_query(page)
    |> select([u], u.id)
    |> Repo.all()
  end

  @spec get_friends_query(User.t(), pos_integer() | nil) :: Ecto.Query.t()
  def get_friends_query(%User{} = user, nil) do
    User.Query.build(%{friends: user, deactivated: false})
  end

  def get_friends_query(%User{} = user, page) do
    user
    |> get_friends_query(nil)
    |> User.Query.paginate(page, 20)
  end

  @spec get_friends_query(User.t()) :: Ecto.Query.t()
  def get_friends_query(%User{} = user), do: get_friends_query(user, nil)

  def get_friends(%User{} = user, page \\ nil) do
    user
    |> get_friends_query(page)
    |> Repo.all()
  end

  def get_friends_ap_ids(%User{} = user) do
    user
    |> get_friends_query(nil)
    |> select([u], u.ap_id)
    |> Repo.all()
  end

  def get_friends_ids(%User{} = user, page \\ nil) do
    user
    |> get_friends_query(page)
    |> select([u], u.id)
    |> Repo.all()
  end

  @spec get_familiar_followers_query(User.t(), User.t(), pos_integer() | nil) :: Ecto.Query.t()
  def get_familiar_followers_query(%User{} = user, %User{} = current_user, nil) do
    friends =
      current_user
      |> get_friends_query()
      |> where([u], not u.hide_follows)
      |> select([u], u.id)

    %{is_active: true}
    |> User.Query.build()
    |> where([u], u.id not in ^[user.id, current_user.id])
    |> join(:inner, [u], r in FollowingRelationship,
      as: :followers_relationships,
      on: r.following_id == ^user.id and r.follower_id == u.id
    )
    |> where([followers_relationships: r], r.state == ^:follow_accept)
    |> where([followers_relationships: r], r.follower_id in subquery(friends))
  end

  def get_familiar_followers_query(%User{} = user, %User{} = current_user, page) do
    user
    |> get_familiar_followers_query(current_user, nil)
    |> User.Query.paginate(page, 20)
  end

  @spec get_familiar_followers_query(User.t(), User.t()) :: Ecto.Query.t()
  def get_familiar_followers_query(%User{} = user, %User{} = current_user),
    do: get_familiar_followers_query(user, current_user, nil)

  @spec get_familiar_followers(User.t(), User.t(), pos_integer() | nil) :: {:ok, list(User.t())}
  def get_familiar_followers(%User{} = user, %User{} = current_user, page \\ nil) do
    user
    |> get_familiar_followers_query(current_user, page)
    |> Repo.all()
  end

  def increase_note_count(%User{} = user) do
    User
    |> where(id: ^user.id)
    |> update([u], inc: [note_count: 1])
    |> select([u], u)
    |> Repo.update_all([])
    |> case do
      {1, [user]} -> set_cache(user)
      _ -> {:error, user}
    end
  end

  def decrease_note_count(%User{} = user) do
    User
    |> where(id: ^user.id)
    |> update([u],
      set: [
        note_count: fragment("greatest(0, note_count - 1)")
      ]
    )
    |> select([u], u)
    |> Repo.update_all([])
    |> case do
      {1, [user]} -> set_cache(user)
      _ -> {:error, user}
    end
  end

  def update_note_count(user, note_count \\ nil)

  def update_note_count(%User{id: nil}, _note_count), do: {:error, :not_found}

  def update_note_count(%User{} = user, note_count) do
    # Atomic Create/Delete counter updates take this same row lock. Lock before
    # counting so a concurrent increment cannot be overwritten by a recount.
    Repo.transaction(fn ->
      current =
        User
        |> where([u], u.id == ^user.id)
        |> lock("FOR UPDATE")
        |> Repo.one()

      case current do
        %User{} ->
          persist_note_count(current, note_count)

        nil ->
          Repo.rollback(:not_found)
      end
    end)
  end

  defp persist_note_count(user, note_count) do
    changeset =
      cast(user, %{note_count: note_count || count_public_statuses(user)}, [:note_count])

    case update_and_set_cache(changeset) do
      {:ok, updated} -> updated
      {:error, reason} -> Repo.rollback(reason)
    end
  end

  defp count_public_statuses(user) do
    types = Pleroma.Constants.status_object_types()
    public = Pleroma.Constants.as_public()

    # The normal counter counts public statuses, not private notes, catalogue
    # records or boosts. Postgrex encodes the native URI as JSONB; pre-encoding
    # it would compare against a quoted URI. Containment accepts scalars too.
    query =
      from(o in Object,
        where: fragment("?->>'actor' = ?", o.data, ^user.ap_id),
        where: fragment("?->>'type' = ANY(?::text[])", o.data, ^types),
        where:
          fragment("(?->'to') @> ?::jsonb", o.data, ^public) or
            fragment("(?->'cc') @> ?::jsonb", o.data, ^public),
        select: count(o.id)
      )

    Repo.one(query)
  end

  @spec maybe_fetch_follow_information(User.t()) :: User.t()
  def maybe_fetch_follow_information(user) do
    case Pleroma.Workers.RemoteFollowInformationWorker.schedule(user.ap_id) do
      {:ok, _job} ->
        user

      {:error, reason} ->
        ActivityPub.log_follow_information_refresh_error(user.ap_id, {:schedule, reason})
        user
    end
  end

  def fetch_follow_information(user) do
    with {:ok, info} <- ActivityPub.fetch_follow_information_for_user(user) do
      user
      |> follow_information_changeset(info)
      |> update_and_set_cache()
    end
  end

  defp follow_information_changeset(user, params) do
    user
    |> cast(params, [
      :hide_followers,
      :hide_follows,
      :follower_count,
      :following_count,
      :hide_followers_count,
      :hide_follows_count
    ])
  end

  @spec update_follower_count(User.t()) :: {:ok, User.t()}
  def update_follower_count(%User{} = user) do
    if user.local or !Config.get([:instance, :external_user_synchronization]) do
      follower_count = FollowingRelationship.follower_count(user)

      update_follow_counter(user, :follower_count, follower_count)
    else
      {:ok, maybe_fetch_follow_information(user)}
    end
  end

  @spec update_following_count(User.t()) :: {:ok, User.t()}
  def update_following_count(%User{local: false} = user) do
    if Config.get([:instance, :external_user_synchronization]) do
      {:ok, maybe_fetch_follow_information(user)}
    else
      {:ok, user}
    end
  end

  def update_following_count(%User{local: true} = user) do
    following_count = FollowingRelationship.following_count(user)

    update_follow_counter(user, :following_count, following_count)
  end

  defp update_follow_counter(user, field, count) do
    # A caller can reuse its profile after several relationship mutations.
    # Compare against SQL, not that snapshot, while leaving already-correct
    # rows and their timestamps untouched. RETURNING supplies the current
    # profile when a write is necessary; the no-write path reloads it as well.
    changeset = follow_information_changeset(user, %{field => count})

    query =
      from(current in User,
        where: current.id == ^user.id,
        where: is_nil(field(current, ^field)) or field(current, ^field) != ^count,
        select: current
      )

    updated_at = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    current =
      case Repo.update_all(query, set: [{field, count}, {:updated_at, updated_at}]) do
        {1, [%User{} = current]} -> current
        {0, []} -> get_by_id(user.id)
      end

    case current do
      %User{} = current ->
        if user.ap_id != current.ap_id or user.nickname != current.nickname do
          invalidate_cache(user)
        end

        set_cache(current)

      nil ->
        invalidate_cache(user)

        {:error,
         changeset
         |> add_error(:id, "is stale", stale: true)
         |> Map.put(:action, :update)}
    end
  end

  @spec get_users_from_set([String.t()], keyword()) :: [User.t()]
  def get_users_from_set(ap_ids, opts \\ []) do
    local_only = Keyword.get(opts, :local_only, true)
    criteria = %{ap_id: ap_ids, is_active: true}
    criteria = if local_only, do: Map.put(criteria, :local, true), else: criteria

    criteria
    |> User.Query.build()
    |> Repo.all()
  end

  @spec get_recipients_from_activity(Activity.t()) :: [User.t()]
  def get_recipients_from_activity(%Activity{recipients: to, actor: actor}) do
    to = [actor | to]

    query = User.Query.build(%{recipients_from_activity: to, local: true, is_active: true})

    query
    |> Repo.all()
  end

  @spec mute(User.t(), User.t(), map()) ::
          {:ok, list(UserRelationship.t())} | {:error, String.t()}
  def mute(%User{} = muter, %User{} = mutee, params \\ %{}) do
    notifications? = Map.get(params, :notifications, true)
    duration = Map.get(params, :duration, 0)

    with {:ok, expires_at} <- Pleroma.Workers.MuteExpireWorker.expiration_at(duration) do
      UserRelationship.mute_transaction(muter, mutee, fn ->
        with {:ok, user_mute} <- UserRelationship.create_mute(muter, mutee, expires_at),
             {:ok, user_notification_mute} <-
               put_notification_mute(muter, mutee, notifications?, expires_at),
             {:ok, _job} <-
               Pleroma.Workers.MuteExpireWorker.schedule_user(muter.id, mutee.id, expires_at) do
          Enum.filter([user_mute, user_notification_mute], & &1)
        else
          {:error, reason} -> Repo.rollback(reason)
        end
      end)
    else
      {:error, :invalid_duration} -> {:error, "Invalid mute duration"}
    end
  end

  defp put_notification_mute(muter, mutee, notifications?, expires_at) do
    if notifications? do
      UserRelationship.create_notification_mute(muter, mutee, expires_at)
    else
      case UserRelationship.delete_notification_mute(muter, mutee) do
        {:ok, _previous} -> {:ok, nil}
        error -> error
      end
    end
  end

  def unmute(%User{} = muter, %User{} = mutee) do
    UserRelationship.mute_transaction(muter, mutee, fn ->
      with {:ok, user_mute} <- UserRelationship.delete_mute(muter, mutee),
           {:ok, user_notification_mute} <-
             UserRelationship.delete_notification_mute(muter, mutee) do
        [user_mute, user_notification_mute]
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  def unmute(muter_id, mutee_id) do
    with {:muter, %User{} = muter} <- {:muter, User.get_by_id(muter_id)},
         {:mutee, %User{} = mutee} <- {:mutee, User.get_by_id(mutee_id)} do
      unmute(muter, mutee)
    else
      {who, result} = error ->
        Logger.warning(
          "User.unmute/2 failed. #{who}: #{result}, muter_id: #{muter_id}, mutee_id: #{mutee_id}"
        )

        {:error, error}
    end
  end

  def subscribe(%User{} = subscriber, %User{} = target) do
    deny_follow_blocked = Config.get([:user, :deny_follow_blocked])

    if blocks?(target, subscriber) and deny_follow_blocked do
      {:error, "Could not subscribe: #{target.nickname} is blocking you"}
    else
      # Note: the relationship is inverse: subscriber acts as relationship target
      UserRelationship.create_inverse_subscription(target, subscriber)
    end
  end

  def subscribe(%User{} = subscriber, %{ap_id: ap_id}) do
    with %User{} = subscribee <- get_cached_by_ap_id(ap_id) do
      subscribe(subscriber, subscribee)
    end
  end

  def unsubscribe(%User{} = unsubscriber, %User{} = target) do
    # Note: the relationship is inverse: subscriber acts as relationship target
    UserRelationship.delete_inverse_subscription(target, unsubscriber)
  end

  def unsubscribe(%User{} = unsubscriber, %{ap_id: ap_id}) do
    with %User{} = user <- get_cached_by_ap_id(ap_id) do
      unsubscribe(unsubscriber, user)
    end
  end

  def block(%User{} = blocker, %User{} = blocked) do
    # Follow cleanup and block storage form one moderation decision. A failed
    # final insert must not leave a successful-looking, partially applied block.
    # The enclosing ActivityPub transaction may also own this transaction.
    try do
      UserRelationship.block_transaction(blocker, blocked, fn ->
        block_relationships(blocker, blocked)
      end)
    after
      # Refresh both identities after the owning commit. Nested rollback drops
      # these cache effects along with the counter and relationship changes.
      invalidate_cache(blocker)
      invalidate_cache(blocked)
    end
  end

  # helper to handle the block given only an actor's AP id
  def block(%User{} = blocker, %{ap_id: ap_id}) do
    case get_cached_by_ap_id(ap_id) do
      %User{} = blocked -> block(blocker, blocked)
      nil -> {:error, :block_user_not_found}
    end
  end

  defp unfollow_on_block(follower, followed, reject_accepted?) do
    if reject_accepted? and following?(follower, followed) do
      with {:ok, follower, _} <- unfollow(follower, followed), do: {:ok, follower}
    else
      {:ok, follower}
    end
  end

  defp block_relationships(blocker, blocked) do
    unfollowing_blocked = Config.get([:activitypub, :unfollow_blocked], true)

    with {:ok, blocker} <- unfollow_on_block(blocker, blocked, true),
         {:ok, blocked} <- reject_follow_on_block(blocked, blocker, unfollowing_blocked),
         {:ok, blocker} <- reject_follow_on_block(blocker, blocked, true),
         {:ok, _} <- unsubscribe(blocked, blocker),
         {:ok, _} <- unfollow_on_block(blocked, blocker, unfollowing_blocked),
         {:ok, blocker} <- update_follower_count(blocker),
         {:ok, blocker, _} <- Participation.mark_all_as_read(blocker, blocked),
         {:ok, relationship} <- add_to_block(blocker, blocked) do
      relationship
    else
      {:error, reason} -> Repo.rollback(reason)
    end
  end

  defp reject_follow_on_block(follower, followed, reject_accepted?) do
    # Outgoing Follow envelopes must be cleared even after their relationship
    # row was removed. Accepted reverse follows obey the configured policy;
    # pending requests are always rejected in both directions.
    state = get_follow_state(follower, followed)

    if state == :follow_pending or (reject_accepted? and state == :follow_accept) do
      case CommonAPI.reject_follow_request(follower, followed) do
        {:ok, %User{} = updated} -> {:ok, updated}
        nil -> {:ok, follower}
        {:error, _} = error -> error
      end
    else
      {:ok, follower}
    end
  end

  def unblock(%User{} = blocker, %User{} = blocked) do
    remove_from_block(blocker, blocked)
  end

  # helper to handle the block given only an actor's AP id
  def unblock(%User{} = blocker, %{ap_id: ap_id}) do
    case get_cached_by_ap_id(ap_id) do
      %User{} = blocked -> unblock(blocker, blocked)
      nil -> {:error, :block_user_not_found}
    end
  end

  def endorse(%User{} = endorser, %User{} = target) do
    with max_endorsed_users <- Pleroma.Config.get([:instance, :max_endorsed_users], 0),
         endorsed_users <-
           endorser
           |> User.endorsed_users_relation()
           |> Repo.aggregate(:count, :id) do
      cond do
        endorsed_users >= max_endorsed_users ->
          {:error, "You have already pinned the maximum number of users"}

        not following?(endorser, target) ->
          {:error, "Could not endorse: You are not following #{target.nickname}"}

        true ->
          UserRelationship.create_endorsement(endorser, target)
      end
    end
  end

  def endorse(%User{} = endorser, %{ap_id: ap_id}) do
    with %User{} = endorsed <- get_cached_by_ap_id(ap_id) do
      endorse(endorser, endorsed)
    end
  end

  def unendorse(%User{} = unendorser, %User{} = target) do
    UserRelationship.delete_endorsement(unendorser, target)
  end

  def unendorse(%User{} = unendorser, %{ap_id: ap_id}) do
    with %User{} = user <- get_cached_by_ap_id(ap_id) do
      unendorse(unendorser, user)
    end
  end

  def mutes?(nil, _), do: false
  def mutes?(%User{} = user, %User{} = target), do: mutes_user?(user, target)

  def mutes_user?(%User{} = user, %User{} = target) do
    UserRelationship.mute_exists?(user, target)
  end

  @spec muted_notifications?(User.t() | nil, User.t() | map()) :: boolean()
  def muted_notifications?(nil, _), do: false

  def muted_notifications?(%User{} = user, %User{} = target),
    do: UserRelationship.notification_mute_exists?(user, target)

  def blocks?(nil, _), do: false

  def blocks?(%User{} = user, %User{} = target) do
    blocks_user?(user, target) ||
      (blocks_domain?(user, target) and not User.following?(user, target))
  end

  def blocks_user?(%User{} = user, %User{} = target) do
    UserRelationship.block_exists?(user, target)
  end

  def blocks_user?(_, _), do: false

  def blocks_domain?(%User{domain_blocks: []}, _target), do: false

  def blocks_domain?(%User{} = user, %User{} = target) do
    domain_blocks = Pleroma.Web.ActivityPub.MRF.subdomains_regex(List.wrap(user.domain_blocks))
    actor_host = is_binary(target.ap_id) && Instances.host(target.ap_id)

    # The stored handle has already passed actor identity validation. Blocking
    # its domain must also work when the actor is hosted on a different service.
    handle_host =
      case String.split(target.nickname || "", "@", parts: 2) do
        [_name, host] ->
          host
          |> String.split(~r{[/?#]}, parts: 2)
          |> hd()
          |> Instances.host()

        _ ->
          nil
      end

    Enum.any?([actor_host, handle_host], fn host ->
      is_binary(host) and Pleroma.Web.ActivityPub.MRF.subdomain_match?(domain_blocks, host)
    end)
  end

  def blocks_domain?(%User{} = user, actor) when is_binary(actor) do
    # Stream filtering must not fetch a remote profile on the delivery path.
    target = get_cached_by_ap_id(actor) || %User{ap_id: actor}
    blocks_domain?(user, target)
  end

  def blocks_domain?(_, _), do: false

  def subscribed_to?(%User{} = user, %User{} = target) do
    # Note: the relationship is inverse: subscriber acts as relationship target
    UserRelationship.inverse_subscription_exists?(target, user)
  end

  def subscribed_to?(%User{} = user, %{ap_id: ap_id}) do
    with %User{} = target <- get_cached_by_ap_id(ap_id) do
      subscribed_to?(user, target)
    end
  end

  def endorses?(%User{} = user, %User{} = target) do
    UserRelationship.endorsement_exists?(user, target)
  end

  @doc """
  Returns map of outgoing (blocked, muted etc.) relationships' user AP IDs by relation type.
  E.g. `outgoing_relationships_ap_ids(user, [:block])` -> `%{block: ["https://some.site/users/userapid"]}`
  """
  @spec outgoing_relationships_ap_ids(User.t(), list(atom())) :: %{atom() => list(String.t())}
  def outgoing_relationships_ap_ids(_user, []), do: %{}

  def outgoing_relationships_ap_ids(nil, _relationship_types), do: %{}

  def outgoing_relationships_ap_ids(%User{} = user, relationship_types)
      when is_list(relationship_types) do
    db_result =
      user
      |> assoc(:outgoing_relationships)
      |> join(:inner, [user_rel], u in assoc(user_rel, :target))
      |> where([user_rel, u], user_rel.relationship_type in ^relationship_types)
      |> select([user_rel, u], [user_rel.relationship_type, fragment("array_agg(?)", u.ap_id)])
      |> group_by([user_rel, u], user_rel.relationship_type)
      |> Repo.all()
      |> Enum.into(%{}, fn [k, v] -> {k, v} end)

    Enum.into(
      relationship_types,
      %{},
      fn rel_type -> {rel_type, db_result[rel_type] || []} end
    )
  end

  def incoming_relationships_ungrouped_ap_ids(user, relationship_types, ap_ids \\ nil)

  def incoming_relationships_ungrouped_ap_ids(_user, [], _ap_ids), do: []

  def incoming_relationships_ungrouped_ap_ids(nil, _relationship_types, _ap_ids), do: []

  def incoming_relationships_ungrouped_ap_ids(%User{} = user, relationship_types, ap_ids)
      when is_list(relationship_types) do
    user
    |> assoc(:incoming_relationships)
    |> join(:inner, [user_rel], u in assoc(user_rel, :source))
    |> where([user_rel, u], user_rel.relationship_type in ^relationship_types)
    |> maybe_filter_on_ap_id(ap_ids)
    |> select([user_rel, u], u.ap_id)
    |> distinct(true)
    |> Repo.all()
  end

  defp maybe_filter_on_ap_id(query, ap_ids) when is_list(ap_ids) do
    where(query, [user_rel, u], u.ap_id in ^ap_ids)
  end

  defp maybe_filter_on_ap_id(query, _ap_ids), do: query

  def set_activation_async(user, status \\ true) do
    BackgroundWorker.enqueue("user_activation", %{"user_id" => user.id, "status" => status})
  end

  @spec set_activation([User.t()], boolean()) :: {:ok, [User.t()]} | {:error, Ecto.Changeset.t()}
  def set_activation(users, status) when is_list(users) do
    Repo.transaction(fn ->
      for user <- users do
        {:ok, user} = set_activation(user, status)
        user
      end
    end)
  end

  @spec set_activation(User.t(), boolean()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def set_activation(%User{} = user, status) do
    with {:ok, user} <- set_activation_status(user, status) do
      if not status do
        Pleroma.Web.Streamer.close_streams_by_user(user)
        # Closing streams alone leaves bearer and refresh credentials usable.
        global_sign_out(user)
      end

      user
      |> get_followers()
      |> Enum.filter(& &1.local)
      |> Enum.each(&set_cache(update_following_count(&1)))

      # Only update local user counts, remote will be update during the next pull.
      user
      |> get_friends()
      |> Enum.filter(& &1.local)
      |> Enum.each(&do_unfollow(user, &1))

      {:ok, user}
    end
  end

  @spec set_remote_deactivated(User.t()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def set_remote_deactivated(%User{local: false, is_active: true} = user) do
    user
    |> change(%{is_active: false})
    |> update_and_set_cache()
  end

  def set_remote_deactivated(%User{} = user), do: {:ok, user}

  def approve(users) when is_list(users) do
    Repo.transaction(fn -> Enum.map(users, &bulk_user_result(approve(&1))) end)
  end

  def approve(%User{is_approved: false} = user) do
    with chg <- change(user, is_approved: true),
         {:ok, user} <- update_and_set_cache(chg) do
      post_register_action(user)
      {:ok, user}
    end
  end

  def approve(%User{} = user), do: {:ok, user}

  def reject(%User{is_approved: false} = user) do
    delete(user)
  end

  def reject(%User{} = _user), do: {:error, "User is approved"}

  def confirm(users) when is_list(users) do
    Repo.transaction(fn -> Enum.map(users, &bulk_user_result(confirm(&1))) end)
  end

  def confirm(%User{is_confirmed: false} = user) do
    with chg <- confirmation_changeset(user, set_confirmation: true),
         {:ok, user} <- update_and_set_cache(chg) do
      post_register_action(user)
      {:ok, user}
    end
  end

  def confirm(%User{} = user), do: {:ok, user}

  def set_suggestion(users, is_suggested) when is_list(users) do
    Repo.transaction(fn ->
      Enum.map(users, &bulk_user_result(set_suggestion(&1, is_suggested)))
    end)
  end

  def set_suggestion(%User{is_suggested: is_suggested} = user, is_suggested), do: {:ok, user}

  def set_suggestion(%User{} = user, is_suggested) when is_boolean(is_suggested) do
    user
    |> change(is_suggested: is_suggested)
    |> update_and_set_cache()
  end

  # Preserve the existing bulk API's per-user success and error result shapes.
  defp bulk_user_result({:ok, user}), do: user
  defp bulk_user_result(result), do: result

  def update_notification_settings(%User{} = user, settings) do
    user
    |> cast(%{notification_settings: settings}, [])
    |> cast_embed(:notification_settings)
    |> validate_required([:notification_settings])
    |> update_and_set_cache()
  end

  @spec purge_user_changeset(User.t()) :: Ecto.Changeset.t()
  def purge_user_changeset(user) do
    # "Right to be forgotten"
    # https://gdpr.eu/right-to-be-forgotten/
    change(user, %{
      bio: "",
      raw_bio: nil,
      email: nil,
      name: nil,
      password_hash: nil,
      avatar: %{},
      tags: [],
      last_refreshed_at: nil,
      last_digest_emailed_at: nil,
      banner: %{},
      background: %{},
      birthday: nil,
      show_birthday: false,
      location: nil,
      identity_proofs: [],
      actor_extensions: %{},
      note_count: 0,
      follower_count: 0,
      following_count: 0,
      moderator_count: 0,
      is_locked: false,
      password_reset_pending: false,
      registration_reason: nil,
      confirmation_token: nil,
      domain_blocks: [],
      is_active: false,
      is_moderator: false,
      is_admin: false,
      mascot: nil,
      emoji: %{},
      pleroma_settings_store: %{},
      fields: [],
      raw_fields: [],
      is_discoverable: false,
      is_indexable: nil,
      posting_restricted_to_mods: false,
      attributed_to_address: nil,
      outbox_address: nil,
      public_key_history: [],
      also_known_as: [],
      accepts_email_list: false
      # id: preserved
      # ap_id: preserved
      # nickname: preserved
    })
  end

  # Purge doesn't delete the user from the database.
  # It just nulls all its fields and deactivates it.
  # See `User.purge_user_changeset/1` above.
  defp purge(%User{} = user) do
    user
    |> purge_user_changeset()
    |> update_and_set_cache()
  end

  def delete(users) when is_list(users) do
    for user <- users, do: delete(user)
  end

  def delete(%User{} = user) do
    # A failed immediate purge must not become a successful deletion job enqueue.
    with {:ok, _purged_user} <- purge(user) do
      # Revoke credentials and close their streams before slow cleanup is queued.
      global_sign_out(user)
      DeleteWorker.enqueue("delete_user", %{"user_id" => user.id, "actor_id" => user.ap_id})
    end
  end

  # *Actually* delete the user from the DB
  defp delete_from_db(%User{} = user) do
    with {:ok, deleted_user} <- Repo.delete(user) do
      invalidate_cache(user)

      with :ok <- invalidate_relationship_target_cache(user.ap_id) do
        {:ok, deleted_user}
      end
    end
  end

  # If the user never finalized their account, it's safe to delete them.
  defp maybe_delete_from_db(%User{local: true, is_confirmed: false} = user),
    do: delete_from_db(user)

  defp maybe_delete_from_db(%User{local: true, is_approved: false} = user),
    do: delete_from_db(user)

  defp maybe_delete_from_db(user), do: {:ok, user}

  def perform(:force_password_reset, user), do: force_password_reset(user)

  @spec perform(atom(), User.t()) :: {:ok, User.t()} | {:error, term()}
  def perform(:delete, %User{} = user) do
    # Purge the user again, in case perform/2 is called directly
    with {:ok, purged_user} <- purge(user) do
      # Workers can run without delete/1 first. Revoke local sessions before slow
      # cleanup, including when cleanup fails and Oban must retry the job.
      if user.local, do: global_sign_out(user)

      with :ok <- User.RelationshipCleanup.run(purged_user),
           :ok <- delete_user_activities(user) do
        delete_notifications_from_user_activities(user)
        delete_outgoing_pending_follow_requests(user)

        maybe_delete_from_db(user)
      end
    end
  end

  def perform(:verify_fields_links, user) do
    profile_urls =
      [
        user.ap_id,
        user.uri,
        "#{Endpoint.url()}/@#{user.nickname}",
        "#{Endpoint.url()}/#{user.nickname}"
      ]
      |> Enum.filter(&(is_binary(&1) and &1 != ""))
      |> Enum.uniq()

    fields =
      user.raw_fields
      |> Enum.map(&verify_field_link(&1, profile_urls))

    changeset =
      user
      |> update_changeset(%{raw_fields: fields})

    with {:ok, user} <- Repo.update(changeset, stale_error_field: :id) do
      set_cache(user)
    end
  end

  def perform(:set_activation_async, user, status), do: set_activation(user, status)

  defp verify_field_link(field, profile_urls) do
    verified_at =
      with %{"value" => value} <- field,
           {:verified_at, nil} <- {:verified_at, Map.get(field, "verified_at")},
           %{scheme: scheme, userinfo: nil, host: host}
           when not_empty_string(host) and scheme in ["http", "https"] <-
             URI.parse(value),
           {:not_idn, true} <-
             {:not_idn, match?(^host, to_string(:idna.encode(to_charlist(host))))},
           attr <- Pleroma.Web.RelMe.maybe_put_rel_me(value, profile_urls) do
        if attr == "me" do
          CommonUtils.to_masto_date(NaiveDateTime.utc_now())
        end
      else
        {:verified_at, value} when not_empty_string(value) ->
          value

        _ ->
          nil
      end

    Map.put(field, "verified_at", verified_at)
  end

  @spec external_users_query() :: Ecto.Query.t()
  def external_users_query do
    User.Query.build(%{
      external: true,
      active: true,
      order_by: :id
    })
  end

  @spec external_users(keyword()) :: [User.t()]
  def external_users(opts \\ []) do
    query =
      external_users_query()
      |> select([u], struct(u, [:id, :ap_id]))

    query =
      if opts[:max_id],
        do: where(query, [u], u.id > ^opts[:max_id]),
        else: query

    query =
      if opts[:limit],
        do: limit(query, ^opts[:limit]),
        else: query

    Repo.all(query)
  end

  def delete_notifications_from_user_activities(%User{ap_id: ap_id}) do
    Notification
    |> join(:inner, [n], activity in assoc(n, :activity))
    |> where([n, a], fragment("? = ?", a.actor, ^ap_id))
    |> Repo.delete_all()
  end

  def delete_user_activities(%User{ap_id: ap_id} = user) do
    ap_id
    |> Activity.Queries.by_actor()
    |> Repo.chunk_stream(50, :batches)
    |> Enum.reduce_while(:ok, fn activities, :ok ->
      case delete_activity_batch(activities, user) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp delete_activity_batch(activities, user) do
    # Keep the existing bounded batches, but let Oban retry incomplete cleanup.
    # A refused remote Delete must not be bypassed or hidden by returning success
    # while its object remains visible.
    Enum.reduce_while(activities, :ok, fn activity, :ok ->
      case delete_activity(activity, user) do
        :ok -> {:cont, :ok}
        {:ok, _activity, _meta} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, {:user_activity_delete, activity.id, reason}}}
        other -> {:halt, {:error, {:user_activity_delete, activity.id, other}}}
      end
    end)
  end

  defp delete_activity(%{data: %{"type" => "Create", "object" => object}} = activity, user) do
    with {_, %Object{}} <- {:find_object, Object.get_by_ap_id(object)},
         {:ok, delete_data, _} <- Builder.delete(user, object) do
      Pipeline.common_pipeline(delete_data, local: user.local)
    else
      {:find_object, nil} ->
        # We have the create activity, but not the object, it was probably pruned.
        # Insert a tombstone and try again
        with {:ok, tombstone_data, _} <- Builder.tombstone(user.ap_id, object),
             {:ok, _tombstone} <- Object.create(tombstone_data) do
          delete_activity(activity, user)
        end

      e ->
        Logger.error("Could not delete #{object} created by #{activity.data["ap_id"]}")
        Logger.error("Error: #{inspect(e)}")

        {:error, e}
    end
  end

  defp delete_activity(%{data: %{"type" => type}} = activity, user)
       when type in ["Like", "Announce"] do
    with {:ok, undo, _} <- Builder.undo(user, activity) do
      Pipeline.common_pipeline(undo, local: user.local)
    end
  end

  defp delete_activity(_activity, _user), do: :ok

  defp delete_outgoing_pending_follow_requests(user) do
    user
    |> FollowingRelationship.outgoing_pending_follow_requests_query()
    |> Repo.delete_all()
  end

  def html_filter_policy(%User{no_rich_text: true}) do
    Pleroma.HTML.Scrubber.TwitterText
  end

  def html_filter_policy(_), do: Config.get([:markup, :scrub_policy])

  def fetch_by_ap_id(ap_id) do
    case resolve_legacy_native_actor(ap_id) do
      :not_applicable ->
        if Federation.enabled?() do
          ActivityPub.make_user_from_ap_id(ap_id)
        else
          {:error, :federation_disabled}
        end

      result ->
        result
    end
  end

  def get_or_fetch_by_ap_id(ap_id) when is_binary(ap_id) do
    case resolve_legacy_native_actor(ap_id) do
      :not_applicable -> get_or_fetch_activitypub_by_ap_id(ap_id)
      result -> result
    end
  end

  def get_or_fetch_by_ap_id(_), do: {:error, :not_found}

  defp resolve_legacy_native_actor(reference) do
    case MostrCompat.resolve_native_actor(reference) do
      :not_applicable -> BridgyCompat.resolve_native_actor(reference)
      result -> result
    end
  end

  defp get_or_fetch_activitypub_by_ap_id(ap_id) do
    cached_user = get_cached_by_ap_id(ap_id)

    maybe_fetched_user =
      case cached_user do
        nil ->
          if Federation.enabled?() do
            ActivityPub.make_user_from_ap_id(ap_id)
          else
            {:error, :federation_disabled}
          end

        %User{} = user ->
          if Federation.enabled?() and needs_update?(user) and
               not automatic_actor_refresh_deferred?(user) do
            Pleroma.Workers.UserRefreshWorker.enqueue("refresh", %{"ap_id" => ap_id})
          end

          nil
      end

    case {cached_user, maybe_fetched_user} do
      {_, {:ok, %User{} = user}} ->
        {:ok, user}

      {%User{} = user, _} ->
        {:ok, user}

      {nil, {:error, _} = error} ->
        # A cache miss is not evidence that a remote actor does not exist.
        # Preserve DNS, authentication and destination errors for the caller's
        # retry/refusal policy rather than converting every failure to a 404.
        error

      _ ->
        {:error, :not_found}
    end
  end

  @doc """
  Creates an internal service actor by URI if missing.
  Optionally takes nickname for addressing.
  """
  @spec get_or_create_service_actor_by_ap_id(String.t(), String.t()) :: User.t() | nil
  def get_or_create_service_actor_by_ap_id(uri, nickname) do
    {_, user} =
      if valid_service_actor_uri?(uri) do
        get_or_create_service_actor(uri, nickname)
      else
        Logger.debug("Cannot create service actor: #{uri}/.\ninvalid service actor URI")
        {:error, nil}
      end

    user
  end

  defp get_or_create_service_actor(uri, nickname) do
    case get_cached_by_ap_id(uri) do
      nil ->
        create_or_repair_service_actor(uri, nickname)

      %User{invisible: invisible, actor_type: actor_type} = user
      when invisible != true or actor_type != "Application" ->
        set_service_actor_attributes(user)

      user ->
        {:ok, user}
    end
  end

  defp create_or_repair_service_actor(uri, nickname) do
    case create_service_actor(uri, nickname) do
      {:ok, user} ->
        {:ok, user}

      {:error, :identity_conflict} ->
        Logger.error(
          "Cannot create service actor: URI already belongs to another account: #{uri}"
        )

        {:error, nil}

      {:error, %{errors: errors}} ->
        repair_service_actor_result(uri, nickname, errors)
    end
  end

  defp repair_service_actor_result(uri, nickname, errors) do
    case repair_service_actor_by_nickname(uri, nickname) do
      {:ok, user} ->
        {:ok, user}

      _ ->
        Logger.error("Cannot create service actor: #{uri}/.\n#{inspect(errors)}")
        {:error, nil}
    end
  end

  defp valid_service_actor_uri?(uri) when is_binary(uri) do
    case URI.parse(uri) do
      %URI{scheme: scheme, host: host} when scheme in ["http", "https"] and is_binary(host) ->
        true

      _ ->
        false
    end
  end

  defp valid_service_actor_uri?(_), do: false

  @spec repair_service_actor_by_nickname(String.t(), String.t()) ::
          {:ok, User.t()} | {:error, any()}
  defp repair_service_actor_by_nickname(uri, nickname) do
    case Repo.get_by(User, nickname: nickname) do
      # Nickname recovery is for our hidden internal actors, not a claim on
      # a visible account or a remotely owned identity with the same handle.
      %User{local: true, invisible: true} = user ->
        user
        |> change(%{
          invisible: true,
          local: true,
          actor_type: "Application",
          ap_id: uri,
          follower_address: uri <> "/followers"
        })
        |> update_and_set_cache()

      _ ->
        {:error, :not_found}
    end
  end

  @spec set_service_actor_attributes(User.t()) :: {:ok, User.t()}
  defp set_service_actor_attributes(user) do
    user
    |> change(%{invisible: true, actor_type: "Application"})
    |> update_and_set_cache()
  end

  @spec create_service_actor(String.t(), String.t()) ::
          {:ok, User.t()} | {:error, Ecto.Changeset.t() | :identity_conflict}
  defp create_service_actor(uri, nickname) do
    # Uniqueness races are normal here: several signing workers can observe
    # the same cache miss. DO NOTHING avoids a database error, while a fresh
    # lookup returns the actual winner rather than the unpersisted candidate.
    # Keep savepoint protection for other constraints inside caller transactions.
    options = [on_conflict: :nothing]

    options =
      if Repo.in_transaction?(), do: Keyword.put(options, :mode, :savepoint), else: options

    changeset =
      %User{
        invisible: true,
        local: true,
        actor_type: "Application",
        ap_id: uri,
        nickname: nickname,
        follower_address: uri <> "/followers"
      }
      |> change
      |> put_private_key()
      |> unique_constraint(:ap_id, name: :users_ap_id_index)
      |> unique_constraint(:nickname)

    case Repo.insert(changeset, options) do
      {:ok, _candidate} -> reload_inserted_service_actor(uri, changeset)
      error -> error
    end
  end

  defp reload_inserted_service_actor(uri, changeset) do
    case Repo.get_by(User, ap_id: uri) do
      %User{local: true, invisible: true, actor_type: "Application"} = user ->
        set_cache(user)

      %User{local: true, invisible: true} = user ->
        set_service_actor_attributes(user)

      nil ->
        # A stale hidden nickname may still belong to our internal actor.
        # Let the existing local-only repair retain its identity and keys.
        {:error, add_error(changeset, :nickname, "has already been taken")}

      _other_identity ->
        {:error, :identity_conflict}
    end
  end

  def public_key(user) do
    case public_keys(user) do
      [public_key | _] -> {:ok, public_key}
      [] -> {:error, "key not found"}
    end
  end

  def public_keys(%{public_key: public_key_pem}) when is_binary(public_key_pem),
    do: Pleroma.Keys.public_keys_from_pem(public_key_pem)

  def public_keys(_), do: []

  def historical_public_keys(%{public_key_history: public_key_history} = user)
      when is_list(public_key_history) do
    public_key_history
    |> Enum.take(5)
    |> Enum.flat_map(&Pleroma.Keys.public_key_history_keys(&1, Map.get(user, :ap_id)))
  end

  def historical_public_keys(_), do: []

  def get_or_fetch_public_key_for_ap_id(ap_id) do
    with {:ok, %User{} = user} <- get_or_fetch_by_ap_id(ap_id),
         {:ok, public_key} <- public_key(user) do
      {:ok, public_key}
    else
      _ -> :error
    end
  end

  def get_or_fetch_public_keys_for_ap_id(ap_id) do
    with {:ok, %User{} = user} <- get_or_fetch_by_ap_id(ap_id),
         [_ | _] = public_keys <- public_keys(user) do
      {:ok, public_keys}
    else
      _ -> :error
    end
  end

  def get_public_key_for_ap_id(ap_id) do
    with %User{} = user <- get_cached_by_ap_id(ap_id),
         {:ok, public_key} <- public_key(user) do
      {:ok, public_key}
    else
      _ -> :error
    end
  end

  def get_historical_public_keys_for_ap_id(ap_id) do
    with %User{} = user <- get_cached_by_ap_id(ap_id),
         public_keys when public_keys != [] <- historical_public_keys(user) do
      {:ok, public_keys}
    else
      _ -> :error
    end
  end

  @doc "Gets or fetch a user by uri or nickname."
  @spec get_or_fetch(String.t()) :: {:ok, User.t()} | {:error, String.t()}
  def get_or_fetch("http://" <> _host = uri), do: get_or_fetch_by_ap_id(uri)
  def get_or_fetch("https://" <> _host = uri), do: get_or_fetch_by_ap_id(uri)
  def get_or_fetch(nickname), do: get_or_fetch_by_nickname(nickname)

  # wait a period of time and return newest version of the User structs
  # this is because we have synchronous follow APIs and need to simulate them
  # with an async handshake
  def wait_and_refresh(_, %User{local: true} = a, %User{local: true} = b) do
    with %User{} = a <- get_cached_by_id(a.id),
         %User{} = b <- get_cached_by_id(b.id) do
      {:ok, a, b}
    else
      nil -> :error
    end
  end

  def wait_and_refresh(timeout, %User{} = a, %User{} = b) do
    with :ok <- :timer.sleep(timeout),
         %User{} = a <- get_cached_by_id(a.id),
         %User{} = b <- get_cached_by_id(b.id) do
      {:ok, a, b}
    else
      nil -> :error
    end
  end

  def parse_bio(bio) when is_binary(bio) and bio != "" do
    bio
    |> CommonUtils.format_input("text/plain", mentions_format: :full)
    |> elem(0)
  end

  def parse_bio(_), do: ""

  def parse_bio(bio, user) when is_binary(bio) and bio != "" do
    profile_urls =
      [user.ap_id, user.uri, "#{Endpoint.url()}/@#{user.nickname}"]
      |> Enum.filter(&is_binary/1)

    bio
    |> CommonUtils.format_input("text/plain",
      mentions_format: :full,
      rel: &RelMe.maybe_put_rel_me(&1, profile_urls)
    )
    |> elem(0)
  end

  def parse_bio(_, _), do: ""

  defp maybe_load_followed_hashtags(%User{followed_hashtags: follows} = user)
       when is_list(follows),
       do: user

  defp maybe_load_followed_hashtags(%User{} = user) do
    followed_hashtags = HashtagFollow.get_by_user(user)
    %{user | followed_hashtags: followed_hashtags}
  end

  def followed_hashtags(%User{followed_hashtags: follows})
      when is_list(follows),
      do: follows

  def followed_hashtags(%User{} = user) do
    {:ok, user} =
      user
      |> maybe_load_followed_hashtags()
      |> set_cache()

    user.followed_hashtags
  end

  def follow_hashtag(%User{} = user, %Hashtag{} = hashtag) do
    Logger.debug("Follow hashtag #{hashtag.name} for user #{user.nickname}")
    user = maybe_load_followed_hashtags(user)

    with {:ok, _} <- HashtagFollow.new(user, hashtag),
         follows <- HashtagFollow.get_by_user(user),
         %User{} = user <- Map.put(user, :followed_hashtags, follows) do
      set_cache(user)
    end
  end

  def unfollow_hashtag(%User{} = user, %Hashtag{} = hashtag) do
    Logger.debug("Unfollow hashtag #{hashtag.name} for user #{user.nickname}")
    user = maybe_load_followed_hashtags(user)

    with {:ok, _} <- HashtagFollow.delete(user, hashtag),
         follows <- HashtagFollow.get_by_user(user),
         %User{} = user <- Map.put(user, :followed_hashtags, follows) do
      set_cache(user)
    end
  end

  def following_hashtag?(%User{} = user, %Hashtag{} = hashtag) do
    not is_nil(HashtagFollow.get(user, hashtag))
  end

  def tag(user_identifiers, tags) when is_list(user_identifiers) do
    Repo.transaction(fn ->
      for user_identifier <- user_identifiers, do: tag(user_identifier, tags)
    end)
  end

  def tag(nickname, tags) when is_binary(nickname),
    do: tag(get_by_nickname(nickname), tags)

  def tag(%User{} = user, tags),
    do: update_tags(user, Enum.uniq((user.tags || []) ++ normalize_tags(tags)))

  def untag(user_identifiers, tags) when is_list(user_identifiers) do
    Repo.transaction(fn ->
      for user_identifier <- user_identifiers, do: untag(user_identifier, tags)
    end)
  end

  def untag(nickname, tags) when is_binary(nickname),
    do: untag(get_by_nickname(nickname), tags)

  def untag(%User{} = user, tags),
    do: update_tags(user, (user.tags || []) -- normalize_tags(tags))

  defp update_tags(%User{} = user, new_tags) do
    {:ok, updated_user} =
      user
      |> change(%{tags: new_tags})
      |> update_and_set_cache()

    updated_user
  end

  defp normalize_tags(tags) do
    [tags]
    |> List.flatten()
    |> Enum.map(&String.downcase/1)
  end

  defp local_nickname_regex do
    if Config.get([:instance, :extended_nickname_format]) do
      @extended_local_nickname_regex
    else
      @strict_local_nickname_regex
    end
  end

  def local_nickname(nickname_or_mention) do
    nickname_or_mention
    |> full_nickname()
    |> String.split("@")
    |> hd()
  end

  def full_nickname(%User{} = user) do
    if String.contains?(user.nickname, "@") do
      user.nickname
    else
      host = Pleroma.Web.WebFinger.domain()
      user.nickname <> "@" <> host
    end
  end

  def full_nickname(nickname_or_mention),
    do: String.trim_leading(nickname_or_mention, "@")

  def error_user(ap_id) do
    %User{
      name: ap_id,
      ap_id: ap_id,
      nickname: "erroruser@example.com",
      inserted_at: NaiveDateTime.utc_now()
    }
  end

  @spec all_superusers() :: [User.t()]
  def all_superusers do
    %{super_users: true, local: true, is_active: true}
    |> User.Query.build()
    |> Repo.all()
  end

  @spec all_users_with_privilege(atom()) :: [User.t()]
  def all_users_with_privilege(privilege) do
    Repo.all(User.Query.build(%{is_privileged: privilege}))
  end

  def muting_reblogs?(%User{} = user, %User{} = target) do
    UserRelationship.reblog_mute_exists?(user, target)
  end

  def showing_reblogs?(%User{} = user, %User{} = target) do
    not muting_reblogs?(user, target)
  end

  @doc """
  The function returns a query to get users with no activity for given interval of days.
  Inactive users are those who didn't read any notification, or had any activity where
  the user is the activity's actor, during `inactivity_threshold` days.
  Deactivated users will not appear in this list.

  ## Examples

      iex> Pleroma.User.list_inactive_users()
      %Ecto.Query{}
  """
  @spec list_inactive_users_query(integer()) :: Ecto.Query.t()
  def list_inactive_users_query(inactivity_threshold \\ 7) do
    negative_inactivity_threshold = -inactivity_threshold
    now = NaiveDateTime.truncate(NaiveDateTime.utc_now(), :second)
    # Subqueries are not supported in `where` clauses, join gets too complicated.
    has_read_notifications =
      Repo.all(
        from(n in Pleroma.Notification,
          where: n.seen == true,
          group_by: n.id,
          having: max(n.updated_at) > datetime_add(^now, ^negative_inactivity_threshold, "day"),
          select: n.user_id
        )
      )

    from(u in Pleroma.User,
      left_join: a in Pleroma.Activity,
      on: u.ap_id == a.actor,
      where: not is_nil(u.nickname),
      where: u.is_active == ^true,
      where: u.id not in ^has_read_notifications,
      group_by: u.id,
      having:
        max(a.inserted_at) < datetime_add(^now, ^negative_inactivity_threshold, "day") or
          is_nil(max(a.inserted_at))
    )
  end

  @doc """
  Enable or disable email notifications for user

  ## Examples

      iex> Pleroma.User.switch_email_notifications(Pleroma.User{email_notifications: %{"digest" => false}}, "digest", true)
      Pleroma.User{email_notifications: %{"digest" => true}}

      iex> Pleroma.User.switch_email_notifications(Pleroma.User{email_notifications: %{"digest" => true}}, "digest", false)
      Pleroma.User{email_notifications: %{"digest" => false}}
  """
  @spec switch_email_notifications(t(), String.t(), boolean()) ::
          {:ok, t()} | {:error, Ecto.Changeset.t()}
  def switch_email_notifications(user, type, status) do
    User.update_email_notifications(user, %{type => status})
  end

  @doc """
  Set `last_digest_emailed_at` value for the user to current time
  """
  @spec touch_last_digest_emailed_at(t()) :: t()
  def touch_last_digest_emailed_at(user) do
    now = NaiveDateTime.truncate(NaiveDateTime.utc_now(), :second)

    {:ok, updated_user} =
      user
      |> change(%{last_digest_emailed_at: now})
      |> update_and_set_cache()

    updated_user
  end

  @spec set_confirmation(User.t(), boolean()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def set_confirmation(%User{} = user, bool) do
    user
    |> confirmation_changeset(set_confirmation: bool)
    |> update_and_set_cache()
  end

  def get_mascot(%{mascot: %{} = mascot}) when not is_nil(mascot) do
    mascot
  end

  def get_mascot(%{mascot: mascot}) when is_nil(mascot) do
    # use instance-default
    config = Config.get([:assets, :mascots])
    default_mascot = Config.get([:assets, :default_mascot])
    mascot = Keyword.get(config, default_mascot)

    %{
      "id" => "default-mascot",
      "url" => mascot[:url],
      "preview_url" => mascot[:url],
      "pleroma" => %{
        "mime_type" => mascot[:mime_type]
      }
    }
  end

  def get_ap_ids_by_nicknames(nicknames) do
    Repo.all(
      from(u in User,
        where: u.nickname in ^nicknames,
        order_by: fragment("array_position(?, ?)", ^nicknames, u.nickname),
        select: u.ap_id
      )
    )
  end

  defp put_password_hash(
         %Ecto.Changeset{valid?: true, changes: %{password: password}} = changeset
       ) do
    change(changeset, password_hash: Pleroma.Password.Pbkdf2.hash_pwd_salt(password))
  end

  defp put_password_hash(changeset), do: changeset

  def is_internal_user?(%User{nickname: nil}), do: true
  def is_internal_user?(%User{local: true, nickname: "internal." <> _}), do: true
  def is_internal_user?(_), do: false

  # User delete activities use a sentinel object id. Delivery rows are never
  # written for that sentinel, so there are no delivered users to return.
  def get_delivered_users_by_object_id("pleroma:fake_object_id"), do: []

  def get_delivered_users_by_object_id(object_id) do
    Repo.all(
      from(u in User,
        inner_join: delivery in assoc(u, :deliveries),
        where: delivery.object_id == ^object_id
      )
    )
  end

  @doc """
  Returns active remote actors known to have interacted with an object.

  Public objects can be discovered without a prior delivery from this server.
  When such an actor replies, quotes, boosts, or reacts, it still needs the
  eventual Delete so its server can remove the cached object.
  """
  def get_remote_interactors_by_object_ap_id(object_ap_id) when is_binary(object_ap_id) do
    direct_interactors =
      Repo.all(
        from(activity in Activity,
          inner_join: user in User,
          on: user.ap_id == activity.actor,
          where: user.local == false and user.is_active == true,
          where:
            fragment("?->>'type'", activity.data) in [
              "Announce",
              "Dislike",
              "EmojiReact",
              "Like"
            ],
          where: fragment("associated_object_id(?)", activity.data) == ^object_ap_id,
          distinct: true,
          select: user
        )
      )

    # Keep the object-reference predicates aligned with the live indexes. The
    # quote indexes store JSONB values, while inReplyTo has a text-expression
    # index and the Misskey compatibility field uses the general path-ops GIN
    # index. Combining the old text comparisons with the direct-activity branch
    # forced PostgreSQL to scan the complete object table for some Deletes.
    referenced_object_ids =
      from(object in Object,
        where:
          fragment("?->>'inReplyTo'", object.data) == ^object_ap_id or
            fragment("?->'quoteUrl' = to_jsonb(?::text)", object.data, ^object_ap_id) or
            fragment("?->'quoteUri' = to_jsonb(?::text)", object.data, ^object_ap_id) or
            fragment(
              "? @> jsonb_build_object('_misskey_quote', ?::text)",
              object.data,
              ^object_ap_id
            ),
        select: fragment("?->>'id'", object.data)
      )

    create_interactors =
      Repo.all(
        from(activity in Activity,
          inner_join: user in User,
          on: user.ap_id == activity.actor,
          where: user.local == false and user.is_active == true,
          where: fragment("?->>'type'", activity.data) == "Create",
          where:
            fragment("associated_object_id(?)", activity.data) in subquery(referenced_object_ids),
          distinct: true,
          select: user
        )
      )

    Enum.uniq_by(direct_interactors ++ create_interactors, & &1.id)
  end

  def get_remote_interactors_by_object_ap_id(_object_ap_id), do: []

  @doc """
  Returns local actors whose posts quote the supplied ActivityPub object.
  """
  def get_local_quoters_by_object_ap_id(object_ap_id) when is_binary(object_ap_id) do
    Repo.all(
      from(activity in Activity,
        inner_join: user in User,
        on: user.ap_id == activity.actor,
        inner_join: object in Object,
        on: fragment("(?)->>'id' = associated_object_id(?)", object.data, activity.data),
        where: user.local == true and user.is_active == true,
        where: fragment("?->>'type'", activity.data) == "Create",
        where:
          fragment("?->>'quoteUrl'", object.data) == ^object_ap_id or
            fragment("?->>'quoteUri'", object.data) == ^object_ap_id or
            fragment("?->>'_misskey_quote'", object.data) == ^object_ap_id,
        distinct: true,
        select: user
      )
    )
  end

  def get_local_quoters_by_object_ap_id(_object_ap_id), do: []

  def change_email(user, email) do
    user
    |> cast(%{email: email}, [:email])
    |> maybe_validate_required_email(false)
    |> unique_constraint(:email)
    |> validate_format(:email, @email_regex)
    |> update_and_set_cache()
  end

  def alias_users(user) do
    user.also_known_as
    |> Enum.map(&User.get_cached_by_ap_id/1)
    |> Enum.filter(fn user -> user != nil end)
  end

  def add_alias(user, new_alias_user) do
    current_aliases = user.also_known_as || []
    new_alias_ap_id = new_alias_user.ap_id

    if new_alias_ap_id in current_aliases do
      {:ok, user}
    else
      user
      |> cast(%{also_known_as: current_aliases ++ [new_alias_ap_id]}, [:also_known_as])
      |> update_and_set_cache()
    end
  end

  def delete_alias(user, alias_user) do
    current_aliases = user.also_known_as || []
    alias_ap_id = alias_user.ap_id

    if alias_ap_id in current_aliases do
      user
      |> cast(%{also_known_as: current_aliases -- [alias_ap_id]}, [:also_known_as])
      |> update_and_set_cache()
    else
      {:error, :no_such_alias}
    end
  end

  # Internal function; public one is `set_activation/2`
  defp set_activation_status(user, status) do
    user
    |> cast(%{is_active: status}, [:is_active])
    |> update_and_set_cache()
  end

  def update_banner(user, banner) do
    user
    |> cast(%{banner: banner}, [:banner])
    |> update_and_set_cache()
  end

  def update_background(user, background) do
    user
    |> cast(%{background: background}, [:background])
    |> update_and_set_cache()
  end

  def validate_fields(changeset, remote? \\ false) do
    limit_name = if remote?, do: :max_remote_account_fields, else: :max_account_fields
    limit = Config.get([:instance, limit_name], 0)

    changeset
    |> validate_length(:fields, max: limit)
    |> validate_change(:fields, fn :fields, fields ->
      if Enum.all?(fields, &valid_field?/1) do
        []
      else
        [fields: "invalid"]
      end
    end)
  end

  defp valid_field?(%{"name" => name, "value" => value}) do
    name_limit = Config.get([:instance, :account_field_name_length], 255)
    value_limit = Config.get([:instance, :account_field_value_length], 255)

    is_binary(name) && is_binary(value) && String.length(name) <= name_limit &&
      String.length(value) <= value_limit
  end

  defp valid_field?(_), do: false

  defp truncate_field(%{"name" => name, "value" => value}) do
    {name, _chopped} =
      String.split_at(name, Config.get([:instance, :account_field_name_length], 255))

    {value, _chopped} =
      String.split_at(value, Config.get([:instance, :account_field_value_length], 255))

    %{"name" => name, "value" => value}
  end

  def admin_api_update(user, params) do
    user
    |> cast(params, [
      :is_moderator,
      :is_admin,
      :show_role
    ])
    |> update_and_set_cache()
  end

  @doc "Signs user out of all applications"
  def global_sign_out(user) do
    Repo.transaction(fn ->
      # OAuth linking commits under this same owner lock. Retain linked provider
      # credentials for legitimate remote cleanup, but revoke both unclaimed
      # browser callbacks and private completion tickets from in-flight exchanges.
      Repo.one(
        from(owner in User, where: owner.id == ^user.id, select: owner.id, lock: "FOR UPDATE")
      )

      Pleroma.ATProto.OAuthRequest
      |> where(user_id: ^user.id)
      |> Repo.delete_all()

      OAuth.Authorization.delete_user_authorizations(user)
      OAuth.Token.delete_user_tokens(user)
    end)
    |> case do
      {:ok, result} -> result
      {:error, reason} -> {:error, reason}
    end
  end

  def mascot_update(user, url) do
    user
    |> cast(%{mascot: url}, [:mascot])
    |> validate_required([:mascot])
    |> update_and_set_cache()
  end

  @spec confirmation_changeset(User.t(), keyword()) :: Ecto.Changeset.t()
  def confirmation_changeset(user, set_confirmation: confirmed?) do
    params =
      if confirmed? do
        %{
          is_confirmed: true,
          confirmation_token: nil
        }
      else
        %{
          is_confirmed: false,
          confirmation_token: Pleroma.Crypto.Random.urlsafe(:high)
        }
      end

    cast(user, params, [:is_confirmed, :confirmation_token])
  end

  @spec approval_changeset(User.t(), keyword()) :: Ecto.Changeset.t()
  def approval_changeset(user, set_approval: approved?) do
    cast(user, %{is_approved: approved?}, [:is_approved])
  end

  @spec add_pinned_object_id(User.t(), String.t()) :: {:ok, User.t()} | {:error, term()}
  def add_pinned_object_id(%User{} = user, object_id) do
    update_pinned_objects(user, fn current_user ->
      if current_user.pinned_objects[object_id] do
        change(current_user)
      else
        pinned_object_changeset(current_user, object_id)
      end
    end)
  end

  defp pinned_object_changeset(current_user, object_id) do
    pinned_at = NaiveDateTime.utc_now() |> NaiveDateTime.to_iso8601()
    params = %{pinned_objects: Map.put(current_user.pinned_objects, object_id, pinned_at)}

    current_user
    |> cast(params, [:pinned_objects])
    |> validate_change(:pinned_objects, &validate_pinned_object_limit/2)
  end

  defp validate_pinned_object_limit(:pinned_objects, pinned_objects) do
    max_pinned_statuses = Config.get([:instance, :max_pinned_statuses], 0)

    if Enum.count(pinned_objects) <= max_pinned_statuses do
      []
    else
      [pinned_objects: "You have already pinned the maximum number of statuses"]
    end
  end

  @spec remove_pinned_object_id(User.t(), String.t()) :: {:ok, t()} | {:error, term()}
  def remove_pinned_object_id(%User{} = user, object_id) do
    update_pinned_objects(user, fn current_user ->
      current_user
      |> cast(
        %{pinned_objects: Map.delete(current_user.pinned_objects, object_id)},
        [:pinned_objects]
      )
    end)
  end

  defp update_pinned_objects(%User{id: user_id}, changeset_fun) do
    result =
      Repo.transaction(fn -> update_pinned_objects_in_transaction(user_id, changeset_fun) end)

    case result do
      {:ok, updated_user} -> set_cache(updated_user)
      {:error, reason} -> {:error, reason}
    end
  end

  defp update_pinned_objects_in_transaction(user_id, changeset_fun) do
    current_user =
      User
      |> where([user], user.id == ^user_id)
      |> lock("FOR UPDATE")
      |> Repo.one()

    case current_user do
      %User{} = current_user -> persist_pinned_object_changeset(changeset_fun.(current_user))
      nil -> Repo.rollback(:user_not_found)
    end
  end

  defp persist_pinned_object_changeset(changeset) do
    case Repo.update(changeset, stale_error_field: :id) do
      {:ok, updated_user} -> updated_user
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  def update_email_notifications(user, settings) do
    email_notifications =
      user.email_notifications
      |> Map.merge(settings)
      |> Map.take(["digest"])

    params = %{email_notifications: email_notifications}
    fields = [:email_notifications]

    user
    |> cast(params, fields)
    |> validate_required(fields)
    |> update_and_set_cache()
  end

  defp set_domain_blocks(user, domain_blocks) do
    params = %{domain_blocks: domain_blocks}

    user
    |> cast(params, [:domain_blocks])
    |> validate_required([:domain_blocks])
    |> update_and_set_cache()
  end

  def block_domain(user, domain_blocked) do
    if local_domain_block?(domain_blocked) do
      {:error, :local_domain}
    else
      set_domain_blocks(user, Enum.uniq([domain_blocked | user.domain_blocks]))
    end
  end

  # Compare the configured public host even when a client spells it with
  # different case or a DNS root dot. Keep old entries removable verbatim.
  defp local_domain_block?(domain) when is_binary(domain) do
    candidate = domain |> String.trim() |> String.trim_trailing(".") |> String.downcase()
    local_host = Endpoint.host() |> String.trim_trailing(".") |> String.downcase()

    case candidate do
      "*." <> parent ->
        local_host == parent or String.ends_with?(local_host, "." <> parent)

      _ ->
        candidate == local_host
    end
  end

  defp local_domain_block?(_domain), do: false

  def unblock_domain(user, domain_blocked) do
    set_domain_blocks(user, List.delete(user.domain_blocks, domain_blocked))
  end

  @spec add_to_block(User.t(), User.t()) ::
          {:ok, UserRelationship.t()} | {:error, Ecto.Changeset.t()}
  defp add_to_block(%User{} = user, %User{} = blocked) do
    with {:ok, relationship} <- UserRelationship.create_block(user, blocked) do
      {:ok, relationship}
    end
  end

  @spec remove_from_block(User.t(), User.t()) ::
          {:ok, UserRelationship.t()} | {:ok, nil} | {:error, Ecto.Changeset.t()}
  defp remove_from_block(%User{} = user, %User{} = blocked) do
    with {:ok, relationship} <- UserRelationship.delete_block(user, blocked) do
      {:ok, relationship}
    end
  end

  def set_invisible(user, invisible) do
    params = %{invisible: invisible}

    user
    |> cast(params, [:invisible])
    |> validate_required([:invisible])
    |> update_and_set_cache()
  end

  def sanitize_html(%User{} = user) do
    sanitize_html(user, nil)
  end

  # User data that mastodon isn't filtering (treated as plaintext):
  # - field name
  # - display name
  def sanitize_html(%User{} = user, filter) do
    fields =
      Enum.map(user.fields, fn %{"name" => name, "value" => value} = field ->
        %{
          "name" => name,
          "value" => HTML.filter_tags(value, Pleroma.HTML.Scrubber.LinksOnly),
          "verified_at" => Map.get(field, "verified_at")
        }
      end)

    user
    |> Map.put(:bio, HTML.filter_tags(user.bio, filter))
    |> Map.put(:fields, fields)
  end

  def get_host(%User{ap_id: ap_id} = _user) do
    Instances.host(ap_id)
  end

  def update_last_active_at(%__MODULE__{local: true} = user) do
    user
    |> cast(%{last_active_at: NaiveDateTime.utc_now()}, [:last_active_at])
    |> update_and_set_cache()
  end

  def active_user_count(days \\ 30) do
    active_after = Timex.shift(NaiveDateTime.utc_now(), days: -days)

    %{account_local: true}
    |> User.Query.build()
    |> where([u], u.last_active_at >= ^active_after)
    |> Repo.aggregate(:count)
  end

  def update_last_status_at(user) do
    User
    |> where(id: ^user.id)
    |> update([u], set: [last_status_at: fragment("NOW()")])
    |> select([u], u)
    |> Repo.update_all([])
    |> case do
      {1, [user]} -> set_cache(user)
      _ -> {:error, user}
    end
  end

  def get_friends_birthdays_query(%User{} = user, day, month) do
    User.Query.build(%{
      friends: user,
      deactivated: false,
      birthday_day: day,
      birthday_month: month
    })
  end

  def update_last_move_at(%__MODULE__{local: true} = user) do
    user
    |> cast(%{last_move_at: NaiveDateTime.utc_now()}, [:last_move_at])
    |> update_and_set_cache()
  end
end

# end of user.ex
