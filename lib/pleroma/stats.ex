# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: stats.ex
# Purpose: Cache instance counters and coalesce compatibility projections.
# Owns refresh lifecycle and fallbacks, not protocol publication or paged SQL.

defmodule Pleroma.Stats do
  use GenServer

  import Ecto.Query
  require Logger

  alias Pleroma.CounterCache
  alias Pleroma.Repo
  alias Pleroma.Stats.NativeProjection
  alias Pleroma.User

  @default_interval :timer.hours(1)
  # PostgreSQL does not expose a general-purpose index skip scan. Walking to
  # the next greater host lets a federation-heavy instance visit each distinct
  # host once instead of scanning every remote user whenever stats refresh.
  @peer_hosts_query """
  WITH RECURSIVE peer_hosts(host) AS (
    (
      SELECT lower(split_part(nickname::text, '@', 2)) AS host
      FROM users
      WHERE local = false
        AND nickname IS NOT NULL
        AND lower(split_part(nickname::text, '@', 2)) <> ''
      ORDER BY lower(split_part(nickname::text, '@', 2))
      LIMIT 1
    )

    UNION ALL

    SELECT next_host.host
    FROM peer_hosts AS current_host
    CROSS JOIN LATERAL (
      SELECT lower(split_part(nickname::text, '@', 2)) AS host
      FROM users
      WHERE local = false
        AND nickname IS NOT NULL
        AND lower(split_part(nickname::text, '@', 2)) <> ''
        AND lower(split_part(nickname::text, '@', 2)) > current_host.host
      ORDER BY lower(split_part(nickname::text, '@', 2))
      LIMIT 1
    ) AS next_host
  )
  SELECT host
  FROM peer_hosts
  ORDER BY host
  """
  @weekly_activity_cache_key {__MODULE__, :weekly_activity}
  @compatibility_site_stats_cache_key {__MODULE__, :compatibility_site_stats}
  @compatibility_site_stats_cache_ttl :timer.hours(1)
  @compatibility_site_stats_failure_ttl :timer.minutes(1)
  @compatibility_site_stats_refresh_lock {__MODULE__, :compatibility_site_stats_refresh}
  @compatibility_site_stats_owner {__MODULE__, :compatibility_site_stats_owner}
  @state_key {__MODULE__, :state}
  @empty_state %{
    peers: [],
    stats: %{
      domain_count: 0,
      status_count: 0,
      user_count: 0
    }
  }

  def start_link(_) do
    GenServer.start_link(
      __MODULE__,
      nil,
      name: __MODULE__
    )
  end

  @impl true
  def init(_args) do
    if Pleroma.Config.get(:env) != :test do
      {:ok, nil, {:continue, :calculate_stats}}
    else
      stats = calculate_stat_data()
      cache_state(stats)
      {:ok, stats}
    end
  end

  @doc "Performs update stats"
  def force_update do
    GenServer.call(__MODULE__, :force_update)
  end

  @doc "Returns stats data"
  @spec get_stats() :: %{
          domain_count: non_neg_integer(),
          status_count: non_neg_integer(),
          user_count: non_neg_integer()
        }
  def get_stats do
    %{stats: stats} = cached_state()

    stats
  end

  @doc "Returns list peers"
  @spec get_peers() :: list(String.t())
  def get_peers do
    %{peers: peers} = cached_state()

    peers
  end

  @doc "Returns the twelve-week activity shape used by Mastodon-compatible clients."
  @spec get_weekly_activity() :: list(map())
  def get_weekly_activity do
    now = System.monotonic_time(:millisecond)

    case :persistent_term.get(@weekly_activity_cache_key, nil) do
      {expires_at, activity} when expires_at > now ->
        activity

      previous ->
        request_compatibility_site_stats_refresh()

        case previous do
          {_expires_at, activity} when is_list(activity) -> activity
          _missing -> []
        end
    end
  end

  @doc "Returns bounded local counts for read-only compatibility discovery."
  @spec get_compatibility_site_stats() :: map()
  def get_compatibility_site_stats do
    now = System.monotonic_time(:millisecond)

    case :persistent_term.get(@compatibility_site_stats_cache_key, nil) do
      {expires_at, site_stats} when expires_at > now ->
        site_stats

      _expired_or_missing ->
        request_compatibility_site_stats_refresh()
        compatibility_site_stats_fallback()
    end
  end

  @doc false
  def refresh_compatibility_site_stats, do: refresh_compatibility_site_stats_once()

  defp request_compatibility_site_stats_refresh do
    owner = :persistent_term.get(@compatibility_site_stats_owner, nil)

    unless is_pid(owner) and Process.alive?(owner) do
      # The task owns the lock and publishes its PID only after acquiring it.
      # Concurrent cold requests can start short-lived contenders, but cannot
      # start another SQL scan. A dead owner never strands future refreshes.
      Task.start(fn -> refresh_compatibility_site_stats() end)
    end

    :ok
  end

  defp refresh_compatibility_site_stats_once do
    # A detached warm-up may already own the aggregate. Do not make API callers
    # wait behind that query or acquire another database connection for it.
    lock = {@compatibility_site_stats_refresh_lock, self()}

    if :global.set_lock(lock, [node()], 0) do
      :persistent_term.put(@compatibility_site_stats_owner, self())

      try do
        now = System.monotonic_time(:millisecond)

        case :persistent_term.get(@compatibility_site_stats_cache_key, nil) do
          {expires_at, site_stats} when expires_at > now -> site_stats
          _expired_or_missing -> refresh_compatibility_site_stats(now)
        end
      after
        if :persistent_term.get(@compatibility_site_stats_owner, nil) == self(),
          do: :persistent_term.erase(@compatibility_site_stats_owner)

        :global.del_lock(lock, [node()])
      end
    else
      compatibility_site_stats_fallback()
    end
  end

  defp refresh_compatibility_site_stats(_now) do
    case NativeProjection.calculate() do
      {:ok, projection} ->
        {weekly, site_stats} = Map.pop(projection, :weekly_activity)
        expires_at = System.monotonic_time(:millisecond) + @compatibility_site_stats_cache_ttl

        if is_list(weekly),
          do: :persistent_term.put(@weekly_activity_cache_key, {expires_at, weekly})

        :persistent_term.put(
          @compatibility_site_stats_cache_key,
          {expires_at, site_stats}
        )

        site_stats

      {:error, error} ->
        Logger.warning("Could not calculate compatibility site stats: #{inspect(error)}")
        site_stats = compatibility_site_stats_fallback()

        :persistent_term.put(
          @compatibility_site_stats_cache_key,
          {System.monotonic_time(:millisecond) + @compatibility_site_stats_failure_ttl,
           site_stats}
        )

        site_stats
    end
  end

  @spec calculate_stat_data() :: %{
          peers: list(),
          stats: %{
            domain_count: non_neg_integer(),
            status_count: non_neg_integer(),
            user_count: non_neg_integer()
          }
        }
  def calculate_stat_data do
    peers = remote_peer_hosts()

    domain_count = Enum.count(peers)

    # Protocol mirrors can be hosted locally without being local accounts.
    # Use the same origin policy as the directory and local user counter.
    status_count = Repo.aggregate(User.Query.build(%{account_local: true}), :sum, :note_count)

    users_query =
      %{account_local: true}
      |> User.Query.build()
      |> where([u], u.is_active == true)
      |> where([u], not is_nil(u.nickname))
      |> where([u], not u.invisible)

    user_count = Repo.aggregate(users_query, :count, :id)

    %{
      peers: peers,
      stats: %{
        domain_count: domain_count,
        status_count: status_count || 0,
        user_count: user_count
      }
    }
  end

  @spec get_status_visibility_count(String.t() | nil) :: map()
  def get_status_visibility_count(instance \\ nil) do
    if is_nil(instance) do
      CounterCache.get_sum()
    else
      CounterCache.get_by_instance(instance)
    end
  end

  @impl true
  def handle_continue(:calculate_stats, _) do
    stats = calculate_stat_data()
    cache_state(stats)
    warm_compatibility_caches()

    unless Pleroma.Config.get(:env) == :test do
      Process.send_after(self(), :run_update, refresh_interval())
    end

    {:noreply, stats}
  end

  @impl true
  def handle_call(:force_update, _from, _state) do
    new_stats = calculate_stat_data()
    cache_state(new_stats)
    {:reply, new_stats, new_stats}
  end

  @impl true
  def handle_call(:get_state, _from, state) do
    {:reply, state, state}
  end

  @impl true
  def handle_info(:run_update, _) do
    new_stats = calculate_stat_data()
    cache_state(new_stats)
    Process.send_after(self(), :run_update, refresh_interval())
    {:noreply, new_stats}
  end

  defp cache_state(state) do
    :persistent_term.put(@state_key, state)
  end

  defp cached_state do
    :persistent_term.get(@state_key, @empty_state)
  end

  defp compatibility_site_stats_fallback do
    case :persistent_term.get(@compatibility_site_stats_cache_key, nil) do
      {_expires_at, site_stats} when is_map(site_stats) -> site_stats
      _expired_or_missing -> compatibility_site_stats_initial_fallback()
    end
  end

  defp compatibility_site_stats_initial_fallback do
    %{status_count: status_count} = get_stats()

    %{
      posts: status_count,
      comments: 0,
      communities: 0,
      users_active_day: 0,
      users_active_week: 0,
      users_active_month: 0,
      users_active_half_year: 0,
      published_at: nil
    }
  end

  # The endpoint process should never pay the first aggregate cost after a
  # normal boot. Cache warming remains detached so stats startup and request
  # serving do not wait on compatibility-only projections.
  defp warm_compatibility_caches do
    Task.start(fn ->
      refresh_compatibility_site_stats()
    end)

    :ok
  end

  defp remote_peer_hosts do
    # The first stats refresh can run before Phoenix stores endpoint runtime state.
    local_host =
      (Pleroma.Config.get([Pleroma.Web.Endpoint, :url, :host]) || "localhost")
      |> Pleroma.Instances.host()

    case Repo.query(@peer_hosts_query) do
      {:ok, %{rows: rows}} ->
        # Local protocol mirrors can have remote account records on this host.
        # Do not list this server as one of its own peers.
        rows
        |> List.flatten()
        |> Enum.reject(&(&1 == local_host))

      {:error, error} ->
        Logger.warning("Could not refresh remote peer host stats: #{inspect(error)}")
        []
    end
  end

  defp refresh_interval do
    [:instance, :stats_refresh_interval]
    |> Pleroma.Config.get(@default_interval)
    |> normalize_refresh_interval()
  end

  defp normalize_refresh_interval(interval) when is_integer(interval) and interval > 0,
    do: interval

  defp normalize_refresh_interval(_), do: @default_interval
end

# end of stats.ex
