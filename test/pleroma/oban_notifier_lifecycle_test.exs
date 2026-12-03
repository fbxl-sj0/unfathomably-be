# Project: Unfathomably queue lifecycle
# File: test/pleroma/oban_notifier_lifecycle_test.exs
# Purpose: Prove native subscription completion and shutdown resource ownership.
# Responsibilities: Callback barriers, bounded diagnostics and private SQL cleanup.
# Does not publish activities, change production services or add a foreign queue.

defmodule Pleroma.ObanNotifierLifecycleTest do
  use Pleroma.DataCase, async: false

  import ExUnit.CaptureLog

  alias Oban.Notifiers.Postgres, as: Upstream
  alias Pleroma.Config.Oban, as: ObanConfig
  alias Pleroma.Oban.Notifiers.Postgres, as: Notifier

  test "loaded notifier dependency matches the canonical lock" do
    {:hex, :oban, version, _checksum, _managers, _dependencies, _repository, _outer} =
      Mix.Dep.Lock.read()[:oban]

    assert to_string(Application.spec(:oban, :vsn)) == version
  end

  defmodule DrainProducer do
    use GenServer

    def start_link(parent), do: GenServer.start_link(__MODULE__, parent)
    def init(parent), do: {:ok, parent}

    def handle_call(:shutdown, {caller, _tag}, parent) do
      send(parent, {:drain_started, caller})
      {:reply, :ok, parent}
    end
  end

  test "default PostgreSQL notifier is instrumented without changing queue options" do
    options = [repo: Repo, queues: [background: 1], plugins: [], peer: false]
    configured = ObanConfig.with_notifier_diagnostics(options)

    assert configured[:notifier] == {Notifier, []}
    assert Keyword.delete(configured, :notifier) == options
  end

  test "explicit notifier options and alternate notifier choices are preserved" do
    options = [repo: Repo, queues: [], plugins: [], peer: false]

    assert ObanConfig.with_notifier_diagnostics(options ++ [notifier: {Upstream, marker: true}])[
             :notifier
           ] == {Notifier, marker: true}

    for notifier <- [Oban.Notifiers.PG, {Oban.Notifiers.PG, namespace: :qualification}, Notifier] do
      configured = options ++ [notifier: notifier]
      assert ObanConfig.with_notifier_diagnostics(configured) == configured
    end
  end

  test "connected LISTEN and UNLISTEN reply only after their SQL result" do
    first = reply_to()
    state = %Upstream{conf: %Oban.Config{name: __MODULE__, prefix: "public"}, connected?: true}
    :ok = Oban.Notifier.Registry.register(state.conf, :qualification_cleanup)

    assert {:query, "LISTEN \"public.oban_qualification_cleanup\";", listening} =
             Notifier.handle_call({:listen, [:qualification_cleanup]}, first, state)

    refute_receive {_, :ok}, 0
    assert {:noreply, listening} = Notifier.handle_result([], listening)
    assert_reply(first)

    :ok = Oban.Notifier.Registry.unregister(listening.conf, :qualification_cleanup)
    last = reply_to()

    assert {:query, "UNLISTEN \"public.oban_qualification_cleanup\";", stopping} =
             Notifier.handle_call({:unlisten, [:qualification_cleanup]}, last, listening)

    refute_receive {_, :ok}, 0
    assert {:noreply, stopped} = Notifier.handle_result([], stopping)
    assert_reply(last)
    assert MapSet.size(stopped.channels) == 0
    assert Oban.Notifier.Registry.channels(stopped.conf) == []
  end

  test "offline removal cannot subscribe later on reconnect" do
    state = %Upstream{conf: %Oban.Config{name: __MODULE__, prefix: "public"}, connected?: false}
    :ok = Oban.Notifier.Registry.register(state.conf, :qualification_cleanup)
    first = reply_to()

    assert {:noreply, listening} =
             Notifier.handle_call({:listen, [:qualification_cleanup]}, first, state)

    assert_reply(first)
    :ok = Oban.Notifier.Registry.unregister(listening.conf, :qualification_cleanup)
    last = reply_to()

    assert {:noreply, stopped} =
             Notifier.handle_call({:unlisten, [:qualification_cleanup]}, last, listening)

    assert_reply(last)
    assert {:noreply, reconnected} = Notifier.handle_connect(stopped)
    assert MapSet.size(reconnected.channels) == 0
    assert Oban.Notifier.Registry.channels(reconnected.conf) == []
  end

  test "SQL errors remain observable without leaking query details or changing the reply contract" do
    from = reply_to()
    state = %Upstream{from: from}
    event = [:pleroma, :oban, :notifier, :query, :exception]
    handler = {__MODULE__, make_ref()}
    :ok = :telemetry.attach(handler, event, &__MODULE__.observe_error/4, self())

    try do
      error = %Postgrex.Error{message: "private-query-body", postgres: %{pg_code: "57014"}}

      log =
        capture_log(fn ->
          assert {:noreply, %{from: nil}} = Notifier.handle_result(error, state)
          assert_reply(from)
        end)

      assert log =~ "SQLSTATE 57014"
      refute log =~ "private-query-body"

      assert_receive {:notifier_error, %{count: 1}, %{sqlstate: "57014", pending_call: true}}
    after
      :telemetry.detach(handler)
    end
  end

  test "malformed SQLSTATE cannot inject unbounded diagnostic data" do
    error = %Postgrex.Error{postgres: %{pg_code: "57014\nprivate-query-body"}}
    log = capture_log(fn -> assert {:noreply, _} = Notifier.handle_result(error, %Upstream{}) end)

    assert log =~ "SQLSTATE unknown"
    refute log =~ "private-query-body"
  end

  test "successful restoration does not emit a failure diagnostic" do
    log = capture_log(fn -> assert {:noreply, _} = Notifier.handle_result([], %Upstream{}) end)
    refute log =~ "subscription command failed"
  end

  test "application and queue topology keep SQL and notifier resources alive through draining" do
    source = Path.expand("../../lib/pleroma/application.ex", __DIR__) |> File.read!()
    ast = Code.string_to_quoted!(source)

    {_ast, [body]} =
      Macro.prewalk(ast, [], fn
        {:def, _, [{:start, _, _}, [do: body]]} = node, acc -> {node, [body | acc]}
        node, acc -> {node, acc}
      end)

    {_body, [children]} =
      Macro.prewalk(body, [], fn
        {:=, _, [{:children, _, _}, value]} = node, acc -> {node, [value | acc]}
        node, acc -> {node, acc}
      end)

    ids = literal_children(children)
    assert index!(ids, Pleroma.PromEx) < index!(ids, Repo)
    assert index!(ids, Repo) < index!(ids, Oban)

    running = Enum.map(Supervisor.which_children(Pleroma.Supervisor), &elem(&1, 0))
    assert Repo in running and Oban in running

    conf = Oban.Config.new(repo: Repo, name: __MODULE__, queues: [], plugins: [], peer: false)
    assert {:ok, {_flags, specs}} = Oban.init(conf)
    ids = Enum.map(specs, fn %{start: {module, _function, _arguments}} -> module end)
    assert index!(ids, elem(conf.notifier, 0)) < index!(ids, Oban.Nursery)

    assert {:ok, {_flags, specs}} =
             Oban.Queues.Supervisor.init(conf: conf, queue: "qualification")

    assert elem(List.last(specs).start, 0) == Oban.Queues.Watchman
    assert List.last(specs).shutdown > conf.shutdown_grace_period
  end

  test "watchman waits for active work before allowing later children to stop" do
    producer = start_supervised!({DrainProducer, self()})

    state = %Oban.Queues.Watchman{
      producer: producer,
      conf: %Oban.Config{name: __MODULE__},
      queue: "qualification",
      shutdown: 5_000
    }

    task = Task.async(fn -> Oban.Queues.Watchman.terminate(:shutdown, state) end)

    try do
      assert_receive {:drain_started, caller}
      assert Task.yield(task, 0) == nil
      assert Process.alive?(producer)
      send(caller, {:drained, "qualification"})
      assert :ok = Task.await(task, 2_000)
    after
      Task.shutdown(task, :brutal_kill)
    end
  end

  test "real PostgreSQL subscription connection closes before the application Repo" do
    conf = Oban.Config.new(repo: Repo, name: __MODULE__, queues: [], plugins: [], peer: false)
    child = {__MODULE__, :sql_notifier}

    pid =
      start_supervised!(%{
        id: child,
        start:
          {Notifier, :start_link,
           [[name: Oban.Registry.via(conf.name, Oban.Notifier), conf: conf]]},
        restart: :temporary
      })

    assert :ok = Oban.Notifier.listen(conf, [:qualification_cleanup])
    backend = await_backend("LISTEN \"public.oban_qualification_cleanup\";")
    assert :ok = Oban.Notifier.unlisten(conf, [:qualification_cleanup])

    Repo.query!("SELECT pg_stat_clear_snapshot()")

    assert %{rows: [["UNLISTEN \"public.oban_qualification_cleanup\";"]]} =
             Repo.query!("SELECT query FROM pg_stat_activity WHERE pid = $1", [backend])

    monitor = Process.monitor(pid)
    assert :ok = stop_supervised(child)
    assert_receive {:DOWN, ^monitor, :process, ^pid, _reason}
    assert await_backend_absent(backend)
    assert %{rows: [[1]]} = Repo.query!("SELECT 1")
  end

  def observe_error(_event, measurements, metadata, target) do
    send(target, {:notifier_error, measurements, metadata})
  end

  defp reply_to, do: {self(), {self(), make_ref()}}

  defp assert_reply({_caller, {_pid, reference}}) do
    assert_receive {^reference, :ok}
  end

  defp literal_children({:++, _, [left, right]}),
    do: literal_children(left) ++ literal_children(right)

  defp literal_children(children) when is_list(children) do
    Enum.flat_map(children, fn
      {:__aliases__, _, parts} ->
        [Module.concat(parts)]

      {{:__aliases__, _, parts}, _options} ->
        [Module.concat(parts)]

      {{:., _, [{:__aliases__, _, [:Supervisor]}, :child_spec]}, _,
       [{{:__aliases__, _, parts}, _options}, _overrides]} ->
        [Module.concat(parts)]

      _dynamic_child ->
        []
    end)
  end

  defp literal_children(_dynamic_children), do: []

  defp index!(ids, id) do
    Enum.find_index(ids, &(&1 == id)) || flunk("missing supervised child #{inspect(id)}")
  end

  defp await_backend(query, attempts \\ 250)
  defp await_backend(_query, 0), do: flunk("private notifier never established LISTEN")

  defp await_backend(query, attempts) do
    Repo.query!("SELECT pg_stat_clear_snapshot()")

    case Repo.query!(
           "SELECT pid FROM pg_stat_activity WHERE datname = current_database() " <>
             "AND query = $1 AND pid <> pg_backend_pid()",
           [query]
         ).rows do
      [[pid]] ->
        pid

      [] ->
        Process.sleep(20)
        await_backend(query, attempts - 1)

      _multiple ->
        flunk("ambiguous private notifier connection")
    end
  end

  defp await_backend_absent(pid, attempts \\ 250)
  defp await_backend_absent(_pid, 0), do: false

  defp await_backend_absent(pid, attempts) do
    Repo.query!("SELECT pg_stat_clear_snapshot()")

    case Repo.query!("SELECT count(*) FROM pg_stat_activity WHERE pid = $1", [pid]).rows do
      [[0]] ->
        true

      _present ->
        Process.sleep(20)
        await_backend_absent(pid, attempts - 1)
    end
  end
end

# end of test/pleroma/oban_notifier_lifecycle_test.exs
