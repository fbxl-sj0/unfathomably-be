# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably backend
# File: application.ex
# Purpose: Start the backend's supervised services and runtime helpers.
# Responsibilities: Service ordering, supervision and application identity.
# Does not perform timezone-data downloads or manage deployment artifacts.

defmodule Pleroma.Application do
  @moduledoc """
  Starts and supervises the backend's configured runtime services.

  Cache processes precede their recovery barrier; request handlers and workers
  start only after the infrastructure they depend on has been initialized.
  """
  use Application

  import Cachex.Spec

  alias Pleroma.Config

  require Logger

  @name Mix.Project.config()[:name]
  @compat_name Mix.Project.config()[:compat_name]
  @version Mix.Project.config()[:version]
  @homepage Mix.Project.config()[:homepage_url]
  @repository Mix.Project.config()[:source_url]

  def name, do: @name
  def compat_name, do: @compat_name
  def version, do: @version
  def named_version, do: @name <> " " <> @version
  def compat_version, do: @compat_name <> " " <> @version
  def homepage, do: @homepage
  def repository, do: @repository

  def user_agent do
    if Process.whereis(Pleroma.Web.Endpoint) do
      case Config.get([:http, :user_agent], :default) do
        :default ->
          info = "#{Pleroma.Web.Endpoint.url()} <#{Config.get([:instance, :email], "")}>"
          compat_version() <> "; " <> info

        custom ->
          custom
      end
    else
      # fallback, if endpoint is not started yet
      "unfathomably-be Data Loader"
    end
  end

  defp application_config(key, default) do
    Application.get_env(:pleroma, __MODULE__, [])
    |> Keyword.get(key, default)
  end

  # See http://elixir-lang.org/docs/stable/elixir/Application.html
  # for more information on OTP Applications
  def start(_type, _args) do
    # Scrubbers are compiled at runtime and therefore will cause a conflict
    # every time the application is restarted, so we disable module
    # conflicts at runtime
    Code.compiler_options(ignore_module_conflict: true)
    Pleroma.Telemetry.Logger.attach()
    Config.Holder.save_default()
    Pleroma.HTML.compile_scrubbers()
    Config.DeprecationWarnings.warn()

    if Config.get([Pleroma.Web.Plugs.HTTPSecurityPlug, :enable], true) do
      Pleroma.Web.Plugs.HTTPSecurityPlug.warn_if_disabled()
    end

    Pleroma.ApplicationRequirements.verify!()
    load_custom_modules()
    Pleroma.Docs.JSON.compile()
    limiters_setup()

    adapter = Application.get_env(:tesla, :adapter)

    if adapter == Tesla.Adapter.Finch or match?({Tesla.Adapter.Finch, _}, adapter) do
      Logger.info("Starting Finch")
      Finch.start_link(name: MyFinch)
    end

    if adapter == Tesla.Adapter.Gun do
      if version = Pleroma.OTPVersion.version() do
        [major, minor] =
          version
          |> String.split(".")
          |> Enum.map(&String.to_integer/1)
          |> Enum.take(2)

        if (major == 22 and minor < 2) or major < 22 do
          raise "
            !!!OTP VERSION WARNING!!!
            You are using gun adapter with OTP version #{version}, which doesn't support correct handling of unordered certificates chains. Please update your Erlang/OTP to at least 22.2.
            "
        end
      else
        raise "
          !!!OTP VERSION WARNING!!!
          To support correct handling of unordered certificates chains - OTP version must be > 22.2.
          "
      end
    end

    # Define workers and child supervisors to be supervised
    # A peer can request recovery as soon as this process registers. Start
    # its caches first so boot-time repair cannot clear nonexistent caches.
    children =
      [
        Pleroma.PromEx,
        Pleroma.Repo,
        Pleroma.HTTP.Adapter.FinchPools,
        Config.TransferTask,
        Pleroma.Emoji,
        Pleroma.Web.Plugs.RateLimiter.Supervisor,
        {Task.Supervisor, name: Pleroma.TaskSupervisor},
        # Load the boundary index before workers or HTTP requests can query it.
        # The supported backend reads TZW1 directly, without a DETS cache or a
        # shared lookup mailbox; its synchronous load finishes before returning.
        TzWorld.Backend.SpatialIndex
      ] ++
        cachex_children() ++
        [Pleroma.CacheRecovery] ++
        http_children(adapter) ++
        streamer_runtime_children() ++
        [
          Pleroma.SystemMemoryMonitor,
          Pleroma.Stats,
          Pleroma.Instances.Cache,
          Pleroma.JobQueueMonitor,
          {Majic.Pool, [name: Pleroma.MajicPool, pool_size: Config.get([:majic_pool, :size], 2)]},
          # Resolve queue options after ConfigDB transfer, including required
          # maintenance and limits absent from older persisted configuration.
          Supervisor.child_spec({Oban, []}, start: {Pleroma.Config.Oban, :start_link, []}),
          Pleroma.AdminAlertNotifier,
          Pleroma.ClusterHealthMonitor,
          Pleroma.DatabaseAuthorityMonitor,
          Pleroma.Nostr.Supervisor,
          Pleroma.AutomatedSourcePacer,
          Pleroma.Web.ActivityPub.FediBuzzConnector,
          Pleroma.Web.Endpoint
        ] ++
        shout_child(Config.get([:shout, :enabled])) ++
        task_children() ++
        background_migrators() ++
        [Pleroma.Gopher.Server] ++
        search_healthcheck()

    # See http://elixir-lang.org/docs/stable/elixir/Supervisor.html
    # for other strategies and supported options
    # If we have a lot of caches, default max_restarts can cause test
    # resets to fail.
    # Go for the default 3 unless we're in test
    max_restarts = application_config(:max_restarts, 3)

    opts = [strategy: :one_for_one, name: Pleroma.Supervisor, max_restarts: max_restarts]
    Supervisor.start_link(children, opts)
  end

  def load_custom_modules do
    dir = Config.get([:modules, :runtime_dir])

    if application_config(:load_custom_modules, true) && dir && File.exists?(dir) do
      dir
      |> Pleroma.Utils.compile_dir()
      |> case do
        {:error, _errors, _warnings} ->
          raise "Invalid custom modules"

        {:ok, modules, _warnings} ->
          Enum.each(modules, fn mod ->
            Logger.info("Custom module loaded: #{inspect(mod)}")
          end)

          :ok
      end
    end
  end

  defp cachex_children do
    [
      build_cachex("used_captcha", ttl_interval: seconds_valid_interval()),
      build_cachex("user", default_ttl: 25_000, ttl_interval: 1000, limit: 2500),
      build_cachex("following", limit: 2500),
      build_cachex("object", default_ttl: 25_000, ttl_interval: 1000, limit: 2500),
      build_cachex("rich_media", default_ttl: :timer.minutes(120), limit: 5000),
      build_cachex("scrubber", limit: 2500),
      build_cachex("scrubber_management", limit: 2500),
      build_cachex("idempotency", expiration: idempotency_expiration(), limit: 2500),
      build_cachex("web_resp", limit: 2500),
      build_cachex("emoji_packs", expiration: emoji_packs_expiration(), limit: 10),
      build_cachex("failed_proxy_url", limit: 2500),
      build_cachex("failed_media_helper", default_ttl: :timer.minutes(15), limit: 2_500),
      build_cachex("failed_featured_collection",
        expiration: expiration(default: :timer.minutes(15)),
        hooks: [hook(module: Cachex.Limit.Evented, args: {2_500, []})]
      ),
      build_cachex("actor_dns_failure", limit: 2_500),
      build_cachex("dns_negative", limit: 2_500),
      build_cachex("media_preview", default_ttl: :timer.hours(24), limit: 500),
      build_cachex("banned_urls", default_ttl: :timer.hours(24 * 30), limit: 5_000),
      build_cachex("chat_message_id_idempotency_key",
        expiration: chat_message_id_idempotency_key_expiration(),
        limit: 500_000
      ),
      build_cachex("anti_duplication_mrf", limit: 5_000),
      build_cachex("translations", default_ttl: :timer.hours(24), limit: 5_000),
      build_cachex("rel_me", default_ttl: :timer.minutes(30), limit: 2_500),
      build_cachex("remote_group_backfill", default_ttl: :timer.minutes(5), limit: 5_000),
      build_cachex("remote_group_preview", default_ttl: :timer.minutes(5), limit: 5_000),
      build_cachex("native_catalog", default_ttl: :timer.minutes(5), limit: 2_500),
      build_cachex("nostr_ingest_dedup", default_ttl: :timer.minutes(10), limit: 25_000),
      build_cachex("nostr_subscriptions", default_ttl: :timer.minutes(1), limit: 10),
      build_cachex("nostr_relay_info", default_ttl: :timer.hours(6), limit: 128),
      build_cachex("nostr_search", default_ttl: :timer.minutes(5), limit: 500),
      build_cachex("http_signature_format", default_ttl: :timer.hours(24), limit: 5_000),
      build_cachex("block_synchronization_hint",
        expiration: expiration(default: :timer.seconds(60), interval: 5_000)
      ),
      build_cachex("block_synchronization_intake",
        expiration: expiration(default: :timer.minutes(10), interval: :timer.seconds(60))
      ),
      build_cachex("shared_signature_key", default_ttl: :timer.seconds(30), limit: 5_000),
      build_cachex("host_meta", default_ttl: :timer.minutes(120), limit: 5000)
    ]
  end

  defp emoji_packs_expiration,
    do: expiration(default: :timer.seconds(5 * 60), interval: :timer.seconds(60))

  defp idempotency_expiration,
    do: expiration(default: :timer.seconds(6 * 60 * 60), interval: :timer.seconds(60))

  defp chat_message_id_idempotency_key_expiration,
    do: expiration(default: :timer.minutes(2), interval: :timer.seconds(60))

  defp seconds_valid_interval,
    do: :timer.seconds(Config.get!([Pleroma.Captcha, :seconds_valid]))

  @spec build_cachex(String.t(), keyword()) :: map()
  def build_cachex(type, opts),
    do: %{
      id: String.to_atom("cachex_" <> type),
      start: {Cachex, :start_link, [String.to_atom(type <> "_cache"), opts]},
      type: :worker
    }

  defp streamer_registry do
    if application_config(:streamer_registry, true) do
      [
        {Registry,
         [
           name: Pleroma.Web.Streamer.registry(),
           keys: :duplicate,
           partitions: System.schedulers_online()
         ]}
      ]
    else
      []
    end
  end

  defp streamer_runtime_children do
    base_children = [
      {Phoenix.PubSub, name: Pleroma.PubSub},
      Pleroma.ClusterConnector
    ]

    if application_config(:streamer_registry, true) do
      base_children ++ streamer_registry() ++ [Pleroma.Web.Streamer.ClusterSubscriber]
    else
      base_children
    end
  end

  defp background_migrators do
    if application_config(:background_migrators, true) do
      [
        Pleroma.Migrators.HashtagsTableMigrator,
        Pleroma.Migrators.ContextObjectsDeletionMigrator
      ]
    else
      []
    end
  end

  defp search_healthcheck do
    if application_config(:search_healthcheck, true) do
      [Pleroma.Search.Healthcheck]
    else
      []
    end
  end

  defp task_children do
    children =
      [
        %{
          id: :web_push_init,
          start: {Task, :start_link, [&Pleroma.Web.Push.init/0]},
          restart: :temporary
        }
      ] ++ marketplace_service_actor_children()

    if application_config(:internal_fetch, true) do
      children ++
        [
          %{
            id: :internal_fetch_init,
            start: {Task, :start_link, [&Pleroma.Web.ActivityPub.InternalFetchActor.init/0]},
            restart: :temporary
          }
        ]
    else
      children
    end
  end

  defp marketplace_service_actor_children do
    if Pleroma.Config.get(:env) == :test do
      []
    else
      [
        %{
          id: :marketplace_service_actor_init,
          start: {Task, :start_link, [&Pleroma.Web.ActivityPub.Marketplace.init/0]},
          restart: :temporary
        }
      ]
    end
  end

  defp shout_child(true) do
    [Pleroma.Web.ShoutChannel.ShoutChannelState]
  end

  defp shout_child(_), do: []

  defp http_children(adapter) do
    if application_config(:test_http_pools, false) do
      http_children_hackney() ++ http_children_gun()
    else
      cond do
        adapter == Tesla.Adapter.Hackney -> http_children_hackney()
        adapter == Tesla.Adapter.Gun -> http_children_gun()
        true -> []
      end
    end
  end

  defp http_children_hackney do
    pools = [:federation, :media]

    pools =
      if Config.get([Pleroma.Upload, :proxy_remote]) do
        [:upload | pools]
      else
        pools
      end

    for pool <- pools do
      options = Config.get([:hackney_pools, pool])
      :hackney_pool.child_spec(pool, options)
    end
  end

  defp http_children_gun do
    Pleroma.Gun.ConnectionPool.children() ++
      [{Task, &Pleroma.HTTP.AdapterHelper.Gun.limiter_setup/0}]
  end

  @spec limiters_setup() :: :ok
  def limiters_setup do
    config = Config.get(ConcurrentLimiter, [])

    [
      Pleroma.Helpers.MediaHelper,
      Pleroma.Search,
      Pleroma.Webhook.Notify
    ]
    |> Enum.each(fn module ->
      mod_config = Keyword.get(config, module, [])

      max_running = Keyword.get(mod_config, :max_running, 5)
      max_waiting = Keyword.get(mod_config, :max_waiting, 5)

      ConcurrentLimiter.new(module, max_running, max_waiting)
    end)
  end
end

# end of application.ex
