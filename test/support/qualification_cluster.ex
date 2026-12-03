# Project: Unfathomably test infrastructure
# File: qualification_cluster.ex
# Purpose: Exercise real BEAM nodes, independent SQL pools and commit boundaries.
# Responsibilities: Bounded peer ownership, private fixtures and deterministic gates.
# Does not emulate HA with Sandbox sharing or run production protocol connectors.

defmodule Pleroma.QualificationCluster do
  @moduledoc """
  A block-scoped, two-node component fixture for the private qualification DB.

  Both VMs reuse compiled code and share PostgreSQL, but have independent pools,
  caches and Phoenix PubSub processes. Standard-IO peer control is separate from
  Erlang distribution, so a broken distribution link cannot strand teardown.
  This proves component behavior, not a full application/failover deployment.
  """

  import Ecto.Query

  alias Pleroma.QualificationSafety
  alias Pleroma.Repo

  @peer_timeout 30_000
  @gate_timeout 5_000

  def with_cluster(callback, options \\ []) when is_function(callback, 1) do
    unless Keyword.keys(options) -- [:streamer, :jobs] == [] and
             Enum.all?([:streamer, :jobs], &(options[&1] in [nil, true, false])),
           do: raise(ArgumentError, "unknown qualification component profile")

    QualificationSafety.assert_private!()
    suffix = :crypto.strong_rand_bytes(12) |> Base.encode16(case: :lower)
    schema = "ufqa_" <> suffix

    {:ok, owner} =
      Agent.start(fn ->
        %{peers: %{}, users: [], objects: [], activities: [], apps: [], job_pubkeys: []}
      end)

    configuration = %{
      schema: schema,
      streamer: options[:streamer] == true,
      jobs: options[:jobs] == true,
      cookie: String.to_atom("ufqa_" <> suffix),
      suffix: suffix,
      paths: :code.get_path(),
      env:
        Enum.map(Application.loaded_applications(), fn {app, _, _} ->
          {app, Application.get_all_env(app)}
        end),
      repo:
        Repo.config()
        |> Keyword.put(:pool, DBConnection.ConnectionPool)
        |> Keyword.put(:pool_size, 2)
    }

    cluster = %{owner: owner, configuration: configuration, schema: schema}

    try do
      prepare_schema(schema)
      start_peer(cluster, :a)
      start_peer(cluster, :b)
      connect(cluster)
      callback.(cluster)
    after
      try do
        if Process.alive?(owner) do
          peers = Agent.get(owner, &Map.values(&1.peers))
          failures = Enum.flat_map(peers, &stop_owned_peer/1)

          unless failures == [],
            do: raise("qualification peer cleanup failed: #{inspect(failures)}")
        end
      after
        try do
          if Process.alive?(owner), do: cleanup_fixtures(Agent.get(owner, & &1))
        after
          if Process.alive?(owner), do: Agent.stop(owner)
          drop_schema(schema)
        end
      end
    end
  end

  def peer(cluster, side), do: Agent.get(cluster.owner, &Map.fetch!(&1.peers, side))

  @doc "Runs committed fixture work with either the unit or real HA parent pool."
  def committed(callback) when is_function(callback, 0) do
    QualificationSafety.assert_private!()
    unboxed(callback)
  end

  @doc "Creates small committed, ID-owned accounts in the private database only."
  def users(cluster, roles) do
    QualificationSafety.assert_private!()

    unless is_list(roles) and length(roles) in 1..8 and Enum.uniq(roles) == roles and
             Enum.all?(
               roles,
               &(is_atom(&1) and Regex.match?(~r/\A[a-z_]{1,24}\z/, Atom.to_string(&1)))
             ),
           do: raise(ArgumentError, "invalid qualification account roles")

    unboxed(fn ->
      {:ok, users} =
        Repo.transact(fn ->
          users =
            Enum.map(roles, fn role ->
              nickname = "#{cluster.schema}_#{role}"
              ap_id = "https://qualification.invalid/users/" <> nickname

              user =
                Repo.insert!(%Pleroma.User{
                  nickname: nickname,
                  name: nickname,
                  ap_id: ap_id,
                  follower_address: ap_id <> "/followers",
                  following_address: ap_id <> "/following",
                  local: true
                })

              # Register before commit. A registration failure rolls back its row;
              # teardown never relies on a broad prefix scan or a database reset.
              Agent.update(cluster.owner, &%{&1 | users: [user.id | &1.users]})
              {role, user}
            end)

          {:ok, Map.new(users)}
        end)

      users
    end)
  end

  @doc "Registers exact fixture IDs before their owning transaction commits."
  def own_user(cluster, %Pleroma.User{id: id}) when is_binary(id) do
    QualificationSafety.assert_private!()
    Agent.update(cluster.owner, &%{&1 | users: Enum.uniq([id | &1.users])})
  end

  @doc "Reserves an exact private profile key before either peer can enqueue work."
  def own_nostr_jobs(cluster, pubkey) when is_binary(pubkey) do
    QualificationSafety.assert_private!()
    unless Regex.match?(~r/\A[0-9a-f]{64}\z/, pubkey), do: raise("invalid fixture key")

    committed(fn ->
      query =
        from(job in Oban.Job,
          where:
            job.worker == ^inspect(Pleroma.Workers.NostrProfileBackfillWorker) and
              fragment("?->>'pubkey'", job.args) == ^pubkey
        )

      if Repo.exists?(query), do: raise("fixture key already owns jobs")
    end)

    Agent.update(cluster.owner, &%{&1 | job_pubkeys: [pubkey | &1.job_pubkeys]})
  end

  @doc "Registers exact fixture IDs before their owning transaction commits."
  def own_event(cluster, %Pleroma.Activity{id: activity_id}, %Pleroma.Object{id: object_id})
      when is_binary(activity_id) and is_integer(object_id) and object_id > 0 do
    QualificationSafety.assert_private!()

    Agent.update(cluster.owner, fn state ->
      %{
        state
        | activities: Enum.uniq([activity_id | state.activities]),
          objects: Enum.uniq([object_id | state.objects])
      }
    end)
  end

  defp cleanup_fixtures(state) do
    unboxed(fn ->
      # Peers have stopped before this lookup, so no in-flight enqueue can race
      # cleanup. Resolve only predeclared exact keys, then delete exact row IDs.
      job_ids =
        Repo.all(
          from(job in Oban.Job,
            where:
              job.worker == ^inspect(Pleroma.Workers.NostrProfileBackfillWorker) and
                fragment("?->>'pubkey'", job.args) in ^state.job_pubkeys,
            select: job.id
          )
        )

      Repo.delete_all(from(job in Oban.Job, where: job.id in ^job_ids))
      Repo.delete_all(from(activity in Pleroma.Activity, where: activity.id in ^state.activities))
      Repo.delete_all(from(object in Pleroma.Object, where: object.id in ^state.objects))
    end)

    cleanup_users(state.users)

    unboxed(fn ->
      Repo.delete_all(from(app in Pleroma.Web.OAuth.App, where: app.id in ^state.apps))
    end)
  end

  def own_report(cluster, %Pleroma.Activity{id: id}) do
    QualificationSafety.assert_private!()
    Agent.update(cluster.owner, &%{&1 | activities: [id | &1.activities]})
  end

  def own_app(cluster, %Pleroma.Web.OAuth.App{id: id}) do
    QualificationSafety.assert_private!()
    Agent.update(cluster.owner, &%{&1 | apps: [id | &1.apps]})
  end

  defp cleanup_users([]), do: :ok

  defp cleanup_users(ids) do
    unboxed(fn ->
      Repo.delete_all(from(user in Pleroma.User, where: user.id in ^ids))
    end)
  end

  def call(cluster, side, module, function, arguments, timeout \\ @peer_timeout) do
    :peer.call(peer(cluster, side).controller, module, function, arguments, timeout)
  end

  def query(cluster, side, sql, parameters \\ []) do
    call(cluster, side, __MODULE__, :query_rows, [sql, parameters])
  end

  def query_rows(sql, parameters) do
    Ecto.Adapters.SQL.query!(Repo, sql, parameters).rows
  end

  def state_sql(cluster), do: qualified_table(cluster.schema)

  def connect(cluster) do
    other = peer(cluster, :b).node

    unless call(cluster, :a, Node, :connect, [other]) == true,
      do: raise("qualification peers did not establish distribution")

    unless peer(cluster, :a).node in call(cluster, :b, Node, :list, []),
      do: raise("qualification peer connection was not reciprocal")

    :ok
  end

  def crash(cluster, side) do
    controller = peer(cluster, side).controller
    :ok = :peer.cast(controller, :erlang, :halt, [72])
    deadline = System.monotonic_time(:millisecond) + @gate_timeout
    await_down(controller, deadline)
  end

  def enable_cache_recovery(cluster) do
    QualificationSafety.assert_private!()
    {:ok, _} = call(cluster, :a, __MODULE__, :start_cache_connector, [peer(cluster, :b).node])
    {:ok, _} = call(cluster, :b, __MODULE__, :start_cache_connector, [peer(cluster, :a).node])
    :ok
  end

  @doc false
  def start_cache_connector(other) do
    QualificationSafety.assert_private!()

    Application.put_env(:pleroma, Pleroma.ClusterConnector,
      nodes: [other],
      reconnect_interval: 1_000
    )

    {:ok, pid} = Pleroma.ClusterConnector.start_link()
    Process.unlink(pid)
    {:ok, pid}
  end

  @doc "Isolates the two owned distribution peers while retaining standard-IO control."
  def with_partition(cluster, callback) when is_function(callback, 0) do
    QualificationSafety.assert_private!()
    a = peer(cluster, :a).node
    b = peer(cluster, :b).node
    a_cookie = call(cluster, :a, :erlang, :get_cookie, [b])
    b_cookie = call(cluster, :b, :erlang, :get_cookie, [a])

    # Different per-peer cookies prevent PubSub or an RPC from silently healing
    # the link while the test owns the partition. These are disposable private
    # VMs, not production distribution settings. Standard-IO control is intact.
    try do
      true = call(cluster, :a, :erlang, :set_cookie, [b, :ufqa_partition_a])
      true = call(cluster, :b, :erlang, :set_cookie, [a, :ufqa_partition_b])
      call(cluster, :a, Node, :disconnect, [b])
      await_partition(cluster, a, b, 100)
      callback.()
    after
      true = call(cluster, :a, :erlang, :set_cookie, [b, a_cookie])
      true = call(cluster, :b, :erlang, :set_cookie, [a, b_cookie])
      connect(cluster)
    end
  end

  defp await_partition(cluster, a, b, remaining) do
    if b not in call(cluster, :a, Node, :list, []) and
         a not in call(cluster, :b, Node, :list, []) do
      :ok
    else
      if remaining == 0, do: raise("qualification partition did not isolate both peers")
      Process.sleep(10)
      await_partition(cluster, a, b, remaining - 1)
    end
  end

  def restart(cluster, side) do
    stop_peer(peer(cluster, side))
    Agent.update(cluster.owner, &%{&1 | peers: Map.delete(&1.peers, side)})
    start_peer(cluster, side)
    connect(cluster)
    peer(cluster, side)
  end

  defp start_peer(cluster, side) do
    config = cluster.configuration

    {:ok, controller, node} =
      :peer.start(%{
        name: String.to_atom("ufqa_#{config.suffix}_#{side}"),
        host: ~c"127.0.0.1",
        longnames: true,
        connection: :standard_io,
        peer_down: :continue,
        shutdown: :halt,
        wait_boot: @peer_timeout,
        env: [{~c"ERL_FLAGS", ~c""}, {~c"ERL_AFLAGS", ~c""}, {~c"ELIXIR_ERL_OPTIONS", ~c""}],
        args: [
          ~c"+S",
          ~c"1:1",
          ~c"+SDcpu",
          ~c"1",
          ~c"+SDio",
          ~c"1",
          ~c"-setcookie",
          Atom.to_charlist(config.cookie),
          ~c"-kernel",
          ~c"inet_dist_use_interface",
          ~c"{127,0,0,1}"
        ]
      })

    # Record the handle before bootstrap; any partial failure still owns cleanup.
    reference = %{controller: controller, node: node}
    Agent.update(cluster.owner, &%{&1 | peers: Map.put(&1.peers, side, reference)})
    :ok = :peer.call(controller, :code, :add_paths, [config.paths], @peer_timeout)
    {:ok, _} = :peer.call(controller, Application, :ensure_all_started, [:elixir], @peer_timeout)

    :ok =
      :peer.call(
        controller,
        __MODULE__,
        :bootstrap,
        [config.env, config.repo, config.streamer, config.jobs],
        @peer_timeout
      )

    reference
  end

  @doc false
  def bootstrap(configuration, repo, streamer \\ false, jobs \\ false) do
    {:ok, _} = Application.ensure_all_started(:mix)
    Mix.env(:test)

    Enum.each(configuration, fn {app, values} ->
      Application.load(app)

      Enum.each(values, fn {key, value} ->
        Application.put_env(app, key, value, persistent: true)
      end)
    end)

    Application.put_env(:pleroma, Repo, repo)
    Application.put_env(:pleroma, :cachex, provider: Pleroma.CachexProxy)
    QualificationSafety.assert_private!(repo)
    {:ok, _} = Application.ensure_all_started(:ecto_sql)
    {:ok, _} = Application.ensure_all_started(:postgrex)
    # Native Ecto inserts allocate Flake IDs, including conflict-safe seeds.
    # Each writing peer needs the real allocator, not a fixture ID substitute.
    {:ok, _} = Application.ensure_all_started(:flake_id)
    {:ok, _} = Application.ensure_all_started(:cachex)
    {:ok, _} = Application.ensure_all_started(:phoenix_pubsub)

    if jobs do
      # Job timestamps use the configured timezone database. Copying its
      # application settings does not start the release-reader ETS tables.
      {:ok, _} = Application.ensure_all_started(:tzdata)
      {:ok, _} = Application.ensure_all_started(:oban)
    end

    children = [
      Repo,
      Supervisor.child_spec({Cachex, name: :user_cache}, id: :user_cache),
      Supervisor.child_spec({Cachex, name: :object_cache}, id: :object_cache),
      Supervisor.child_spec({Cachex, name: :web_resp_cache}, id: :web_resp_cache),
      Supervisor.child_spec({Cachex, name: :following_cache}, id: :following_cache),
      Pleroma.CacheRecovery,
      {Phoenix.PubSub, name: Pleroma.PubSub}
    ]

    children = if streamer, do: children ++ streamer_children(), else: children
    # Real insertion/uniqueness runs against the private SQL pool; nothing may
    # execute jobs or schedule cron work in this component fixture.
    children =
      if jobs,
        do: children ++ [{Oban, [repo: Repo, queues: false, plugins: false, testing: :manual]}],
        else: children

    {:ok, supervisor} = Supervisor.start_link(children, strategy: :one_for_one)
    if streamer, do: Pleroma.HTML.compile_scrubbers()
    # A peer RPC worker is transient; it must not own the component supervisor.
    Process.unlink(supervisor)
    [[database]] = query_rows("SELECT current_database()", [])
    unless database == repo[:database], do: raise("peer connected to an unexpected database")
    :ok
  end

  defp streamer_children do
    # Real status/calendar projections use FastSanitize through Pleroma.HTML.
    # Loading renderer modules is not sufficient: their parser pool must live
    # in each independent VM, including a peer started after a crash.
    {:ok, _} = Application.ensure_all_started(:fast_html)
    {:ok, _} = Application.ensure_all_started(:phoenix)
    endpoint = Application.get_env(:pleroma, Pleroma.Web.Endpoint, [])
    Application.put_env(:pleroma, Pleroma.Web.Endpoint, Keyword.put(endpoint, :server, false))
    Application.put_env(:pleroma, :streamer_test_observer, Pleroma.QualificationStreamObserver)

    [
      Supervisor.child_spec({Cachex, name: :scrubber_cache}, id: :scrubber_cache),
      Supervisor.child_spec({Cachex, name: :scrubber_management_cache},
        id: :scrubber_management_cache
      ),
      {Registry, keys: :duplicate, name: Pleroma.Web.Streamer.registry()},
      Pleroma.QualificationStreamObserver,
      Pleroma.Web.Streamer.ClusterSubscriber,
      Pleroma.Web.Endpoint
    ]
  end

  defp stop_owned_peer(peer) do
    stop_peer(peer)
    []
  rescue
    exception -> [Exception.message(exception)]
  catch
    kind, reason -> [{kind, reason}]
  end

  defp stop_peer(%{controller: controller}) do
    if Process.alive?(controller) do
      monitor = Process.monitor(controller)
      :ok = :peer.stop(controller)

      receive do
        {:DOWN, ^monitor, :process, ^controller, _} -> :ok
      after
        @gate_timeout -> raise "qualification peer controller did not stop"
      end
    end
  end

  defp await_down(controller, deadline) do
    case :peer.get_state(controller) do
      {:down, _} ->
        :ok

      _ ->
        if System.monotonic_time(:millisecond) >= deadline,
          do: raise("qualification peer did not terminate")

        # Poll actual peer lifecycle, not an assumed SQL/message completion time.
        Process.sleep(10)
        await_down(controller, deadline)
    end
  end

  defp qualified_table(schema) do
    unless Regex.match?(~r/\Aufqa_[a-f0-9]{24}\z/, schema),
      do: raise(ArgumentError, "invalid owned schema")

    ~s("#{schema}".state)
  end

  defp unboxed(callback) do
    if Repo.config()[:pool] == Ecto.Adapters.SQL.Sandbox,
      do: Ecto.Adapters.SQL.Sandbox.unboxed_run(Repo, callback),
      else: callback.()
  end

  defp prepare_schema(schema) do
    table = qualified_table(schema)

    unboxed(fn ->
      Ecto.Adapters.SQL.query!(Repo, ~s(CREATE SCHEMA "#{schema}"), [])

      Ecto.Adapters.SQL.query!(
        Repo,
        "CREATE TABLE #{table} (key text PRIMARY KEY, value text NOT NULL)",
        []
      )
    end)
  end

  defp drop_schema(schema) do
    qualified_table(schema)

    unboxed(fn ->
      Ecto.Adapters.SQL.query!(Repo, ~s(DROP SCHEMA IF EXISTS "#{schema}" CASCADE), [])
    end)
  end
end

defmodule Pleroma.QualificationCluster.Gate do
  @moduledoc false
  use GenServer

  alias Pleroma.Repo

  @timeout 5_000

  def start(table, key, value, phase), do: GenServer.start(__MODULE__, {table, key, value, phase})
  def await(gate, event), do: GenServer.call(gate, {:await, event}, @timeout)
  def release(gate, decision), do: GenServer.call(gate, {:release, decision}, @timeout)

  @impl true
  def init(arguments) do
    gate = self()

    {worker, monitor} =
      spawn_monitor(fn -> send(gate, {:finished, transaction(gate, arguments)}) end)

    {:ok, %{worker: worker, monitor: monitor, barrier: nil, result: nil, waiters: []}}
  end

  defp transaction(gate, {table, key, value, phase}) do
    Repo.transact(fn ->
      Ecto.Adapters.SQL.query!(
        Repo,
        "INSERT INTO #{table} (key, value) VALUES ($1, $2) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value",
        [key, value]
      )

      if phase == :before_commit and GenServer.call(gate, :barrier, @timeout) == :rollback,
        do: Repo.rollback(:controlled_rollback)

      Repo.after_commit_cache({table, key}, fn ->
        if phase == :after_commit, do: GenServer.call(gate, :barrier, @timeout)
        Cachex.put(:following_cache, {table, key}, value)
      end)

      {:ok, :committed}
    end)
  end

  @impl true
  def handle_call(:barrier, from, state) do
    state = %{state | barrier: from}
    {:noreply, notify(state, :parked, :parked)}
  end

  def handle_call({:await, :parked}, _from, %{barrier: from} = state) when not is_nil(from),
    do: {:reply, :parked, state}

  def handle_call({:await, :finished}, _from, %{result: result} = state) when not is_nil(result),
    do: {:reply, result, state}

  def handle_call({:await, event}, from, state) when event in [:parked, :finished],
    do: {:noreply, %{state | waiters: [{event, from} | state.waiters]}}

  def handle_call({:release, decision}, _from, %{barrier: from} = state)
      when not is_nil(from) and decision in [:commit, :rollback] do
    GenServer.reply(from, decision)
    {:reply, :ok, %{state | barrier: nil}}
  end

  @impl true
  def handle_info({:finished, result}, state),
    do: {:noreply, notify(%{state | result: result}, :finished, result)}

  def handle_info({:DOWN, monitor, :process, _worker, reason}, %{monitor: monitor} = state) do
    result = state.result || {:error, {:worker_down, reason}}
    {:noreply, notify(%{state | worker: nil, result: result}, :finished, result)}
  end

  defp notify(state, event, result) do
    {ready, waiting} = Enum.split_with(state.waiters, fn {wanted, _} -> wanted == event end)
    Enum.each(ready, fn {_, from} -> GenServer.reply(from, result) end)
    %{state | waiters: waiting}
  end

  @impl true
  def terminate(_reason, %{worker: worker}) do
    if is_pid(worker) and Process.alive?(worker), do: Process.exit(worker, :kill)
    :ok
  end
end

defmodule Pleroma.QualificationCluster.Probe do
  @moduledoc false
  use GenServer

  def start(topic), do: GenServer.start(__MODULE__, topic)
  def await(probe, token), do: GenServer.call(probe, {:await, token}, 5_000)

  @impl true
  def init(topic) do
    :ok = Phoenix.PubSub.subscribe(Pleroma.PubSub, topic)
    {:ok, %{messages: %{}, waiters: %{}}}
  end

  @impl true
  def handle_call({:await, token}, from, state) do
    case Map.pop(state.messages, token) do
      {nil, _} -> {:noreply, %{state | waiters: Map.put(state.waiters, token, from)}}
      {message, remaining} -> {:reply, message, %{state | messages: remaining}}
    end
  end

  @impl true
  def handle_info({:qualification, token, _} = message, state) do
    case Map.pop(state.waiters, token) do
      {nil, _} when map_size(state.messages) >= 128 ->
        {:stop, :qualification_probe_overflow, state}

      {nil, _} ->
        {:noreply, %{state | messages: Map.put(state.messages, token, message)}}

      {from, remaining} ->
        GenServer.reply(from, message)
        {:noreply, %{state | waiters: remaining}}
    end
  end
end

# end of qualification_cluster.ex
