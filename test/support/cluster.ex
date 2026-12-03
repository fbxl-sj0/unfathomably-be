# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably federated test infrastructure
# File: cluster.ex
# Purpose: Own legacy federation peers and prepare only guarded private databases.
# Responsibilities: Serial startup, explicit peer cleanup and bounded RPC calls.
# Does not drop databases, hide warnings or manage production cluster nodes.

defmodule Pleroma.Cluster do
  @moduledoc """
  Facilities for managing a cluster of slave VM's for federated testing.

  ## Spawning the federated cluster

  `spawn_cluster/1` spawns a map of slave nodes that are started
  within the running VM. During startup, the slave node is sent all configuration
  from the parent node, as well as all code. After receiving configuration and
  code, the slave then starts all applications currently running on the parent.
  The configuration passed to `spawn_cluster/1` overrides any parent application
  configuration for the provided OTP app and key. This is useful for customizing
  the Ecto database, Phoenix webserver ports, etc.

  For example, to start a single federated VM named ":federated1", with the
  Pleroma Endpoint running on port 4123, and with a database named
  "pleroma_test1", you would run:

    endpoint_conf = Application.fetch_env!(:pleroma, Pleroma.Web.Endpoint)
    repo_conf = Application.fetch_env!(:pleroma, Pleroma.Repo)

    Pleroma.Cluster.spawn_cluster(%{
      :"federated1@127.0.0.1" => [
        {:pleroma, Pleroma.Repo, Keyword.merge(repo_conf, database: "pleroma_test1")},
        {:pleroma, Pleroma.Web.Endpoint,
        Keyword.merge(endpoint_conf, http: [port: 4011], url: [port: 4011], server: true)}
      ]
    })

  *Note*: application configuration for a given key is not merged,
  so any customization requires first fetching the existing values
  and merging yourself by providing the merged configuration,
  such as above with the endpoint config and repo config.

  ## Executing code within a remote node

  Use the `within/2` macro to execute code within the context of a remote
  federated node. The code block captures all local variable bindings from
  the parent's context and returns the result of the expression after executing
  it on the remote node. For example:

      import Pleroma.Cluster

      parent_value = 123

      result =
        within :"federated1@127.0.0.1" do
          {node(), parent_value}
        end

      assert result == {:"federated1@127.0.0.1, 123}

  *Note*: while local bindings are captured and available within the block,
  other parent contexts like required, aliased, or imported modules are not
  in scope. Those will need to be reimported/aliases/required within the block
  as `within/2` is a remote procedure call.
  """

  @extra_apps Pleroma.Mixfile.application()[:extra_applications]

  @doc """
  Spawns the default Pleroma federated cluster.

  Values before may be customized as needed for the test suite.
  """
  def spawn_default_cluster do
    endpoint_conf = Application.fetch_env!(:pleroma, Pleroma.Web.Endpoint)
    repo_conf = Application.fetch_env!(:pleroma, Pleroma.Repo)

    spawn_cluster(%{
      :"federated1@127.0.0.1" => [
        {:pleroma, Pleroma.Repo, Keyword.merge(repo_conf, database: "pleroma_test_federated1")},
        {:pleroma, Pleroma.Web.Endpoint,
         Keyword.merge(endpoint_conf, http: [port: 4011], url: [port: 4011], server: true)}
      ],
      :"federated2@127.0.0.1" => [
        {:pleroma, Pleroma.Repo, Keyword.merge(repo_conf, database: "pleroma_test_federated2")},
        {:pleroma, Pleroma.Web.Endpoint,
         Keyword.merge(endpoint_conf, http: [port: 4012], url: [port: 4012], server: true)}
      ]
    })
  end

  @doc """
  Spawns a configured map of federated nodes.

  See `Pleroma.Cluster` module documentation for details.
  """
  def spawn_cluster(node_configs) when is_map(node_configs) and map_size(node_configs) in 1..16 do
    Pleroma.QualificationSafety.assert_private!()
    Application.put_env(:kernel, :inet_dist_use_interface, {127, 0, 0, 1})

    unless Node.alive?() do
      {:ok, _} = :net_kernel.start([:"primary@127.0.0.1", :longnames])
    end

    registry = peer_registry()
    original = Agent.get(registry, &Map.keys/1)

    try do
      # Database creation/migration must complete before a later peer starts.
      node_configs |> Enum.sort() |> Enum.map(&start_slave/1)
    catch
      kind, reason ->
        current = Agent.get(registry, &Map.keys/1)
        stop_cluster(current -- original)
        :erlang.raise(kind, reason, __STACKTRACE__)
    end
  end

  @doc "Stops owned test peers; accepts the spawn_cluster/1 result or node names."
  def stop_cluster(nodes) do
    case Process.whereis(__MODULE__.Peers) do
      nil ->
        :ok

      registry ->
        Enum.each(nodes, fn entry ->
          node =
            case entry do
              {:ok, value} -> value
              value -> value
            end

          controller = Agent.get_and_update(registry, fn peers -> Map.pop(peers, node) end)

          if is_pid(controller) and Process.alive?(controller) do
            monitor = Process.monitor(controller)
            :ok = :peer.stop(controller)

            receive do
              {:DOWN, ^monitor, :process, ^controller, _} -> :ok
            after
              5_000 -> raise "legacy federation peer did not stop"
            end
          end
        end)
    end

    :ok
  end

  def stop_all do
    case Process.whereis(__MODULE__.Peers) do
      nil ->
        :ok

      registry ->
        stop_cluster(Agent.get(registry, &Map.keys/1))
        Agent.stop(registry)
    end
  end

  # This registry owns bounded test peer handles, not application cluster state.
  # It is unlinked because ExUnit runs on_exit callbacks in another process.
  defp peer_registry do
    case Process.whereis(__MODULE__.Peers) do
      nil ->
        case Agent.start(fn -> %{} end, name: __MODULE__.Peers) do
          {:ok, registry} -> registry
          {:error, {:already_started, registry}} -> registry
        end

      registry ->
        registry
    end
  end

  @doc """
  Executes block of code again remote node.

  See `Pleroma.Cluster` module documentation for details.
  """
  defmacro within(node, do: block) do
    quote do
      rpc(unquote(node), unquote(__MODULE__), :eval_quoted, [
        unquote(Macro.escape(block)),
        binding()
      ])
    end
  end

  @doc false
  def eval_quoted(block, binding) do
    {result, _binding} = Code.eval_quoted(block, binding, __ENV__)
    result
  end

  defp start_slave({node_host, override_configs}) do
    log(node_host, "booting federated VM")

    {:ok, controller, node} =
      :peer.start(%{
        host: ~c"127.0.0.1",
        name: node_name(node_host),
        longnames: true,
        connection: :standard_io,
        wait_boot: 30_000,
        shutdown: :halt,
        env: [{~c"ERL_FLAGS", ~c""}, {~c"ERL_AFLAGS", ~c""}, {~c"ELIXIR_ERL_OPTIONS", ~c""}],
        args: [
          ~c"+S",
          ~c"1:1",
          ~c"+SDcpu",
          ~c"1",
          ~c"+SDio",
          ~c"1",
          ~c"-setcookie",
          Atom.to_charlist(:erlang.get_cookie()),
          ~c"-kernel",
          ~c"inet_dist_use_interface",
          ~c"{127,0,0,1}"
        ]
      })

    Agent.update(peer_registry(), &Map.put(&1, node, controller))
    :ok = :peer.call(controller, :code, :add_paths, [:code.get_path()], 30_000)
    {:ok, _} = :peer.call(controller, Application, :ensure_all_started, [:elixir], 30_000)
    true = :peer.call(controller, :net_kernel, :connect_node, [Node.self()], 30_000)
    load_apps_and_transfer_configuration(node, override_configs)
    ensure_apps_started(node)
    {:ok, node}
  end

  def rpc(node, module, function, args), do: :rpc.call(node, module, function, args, 30_000)

  defp load_apps_and_transfer_configuration(node, override_configs) do
    Enum.each(Application.loaded_applications(), fn {app_name, _, _} ->
      Enum.each(Application.get_all_env(app_name), fn {key, value} ->
        :ok = rpc(node, Application, :put_env, [app_name, key, value, [persistent: true]])
      end)
    end)

    Enum.each(override_configs, fn {app_name, key, value} ->
      :ok = rpc(node, Application, :put_env, [app_name, key, value, [persistent: true]])
    end)

    repo = rpc(node, Application, :fetch_env!, [:pleroma, Pleroma.Repo])
    # Separate private federation databases do not need a parent Sandbox owner.
    repo = repo |> Keyword.put(:pool, DBConnection.ConnectionPool) |> Keyword.put(:pool_size, 2)
    :ok = rpc(node, Application, :put_env, [:pleroma, Pleroma.Repo, repo])
    :ok = rpc(node, Application, :put_env, [:pleroma, :cachex, [provider: Pleroma.CachexProxy]])
  end

  defp log(node, message), do: IO.puts("[#{node}] #{message}")

  defp ensure_apps_started(node) do
    loaded_names = Enum.map(Application.loaded_applications(), fn {name, _, _} -> name end)
    app_names = @extra_apps ++ (loaded_names -- @extra_apps)
    {:ok, _} = rpc(node, Application, :ensure_all_started, [:mix])
    :test = rpc(node, Mix, :env, [:test])
    {:ok, _} = rpc(node, Application, :ensure_all_started, [:ecto_sql])
    {:ok, _} = rpc(node, Application, :ensure_all_started, [:postgrex])
    :ok = rpc(node, __MODULE__, :prepare_database, [])

    Enum.reduce(app_names, MapSet.new(), fn app, loaded ->
      if MapSet.member?(loaded, app) do
        loaded
      else
        {:ok, started} = rpc(node, Application, :ensure_all_started, [app])
        MapSet.union(loaded, MapSet.new(started))
      end
    end)
  end

  @doc false
  def prepare_database do
    repo_config = Application.fetch_env!(:pleroma, Pleroma.Repo)
    Pleroma.QualificationSafety.assert_private!(repo_config, allow_federated: true)
    adapter = Keyword.get(repo_config, :adapter, Ecto.Adapters.Postgres)

    case adapter.storage_up(repo_config) do
      :ok -> :ok
      {:error, :already_up} -> :ok
      other -> raise "private federation database preparation failed: #{inspect(other)}"
    end

    {:ok, _, _} =
      Ecto.Migrator.with_repo(Pleroma.Repo, fn repo ->
        Ecto.Migrator.run(repo, :up, log: false, all: true)
      end)

    {:ok, _} = Application.ensure_all_started(:ex_machina)
    :ok
  end

  defp node_name(node_host) do
    node_host |> to_string() |> String.split("@") |> hd() |> String.to_atom()
  end
end

# end of cluster.ex
