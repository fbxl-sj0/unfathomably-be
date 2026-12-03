# Project: Unfathomably private settings qualification
# File: qualification_settings_writer.ex
# Purpose: Hold a native settings patch inside its owning SQL transaction.
# Responsibilities: Bounded commit/rollback barrier and real blocker identity.
# Does not implement settings policy or operate on production accounts.

defmodule Pleroma.QualificationSettingsWriter do
  use GenServer

  alias Pleroma.QualificationSafety
  alias Pleroma.Repo
  alias Pleroma.User.ApplicationSettings

  @timeout 8_000

  def start(user, app, patch), do: GenServer.start(__MODULE__, {user, app, patch})
  def await(writer), do: GenServer.call(writer, :await, @timeout)

  def release(writer, decision) when decision in [:commit, :rollback],
    do: GenServer.call(writer, {:release, decision}, @timeout)

  @impl true
  def init({user, app, patch}) do
    QualificationSafety.assert_private!()
    owner = self()

    {worker, monitor} =
      spawn_monitor(fn ->
        result =
          Repo.transaction(fn ->
            {:ok, settings} = ApplicationSettings.update(user, app, patch)
            %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
            send(owner, {:parked, backend})

            receive do
              {:release, :commit} -> settings
              {:release, :rollback} -> Repo.rollback(:qualification_rollback)
            after
              # Failed assertions must not leave a row lock in the private DB.
              5_000 -> Repo.rollback(:qualification_barrier_timeout)
            end
          end)

        send(owner, {:finished, result})
      end)

    {:ok,
     %{
       worker: worker,
       monitor: monitor,
       backend: nil,
       waiter: nil,
       release_waiter: nil,
       result: nil
     }}
  end

  @impl true
  def handle_call(:await, _from, %{backend: backend} = state) when is_integer(backend),
    do: {:reply, backend, state}

  def handle_call(:await, from, state), do: {:noreply, %{state | waiter: from}}

  def handle_call({:release, _decision}, _from, %{result: result} = state)
      when not is_nil(result),
      do: {:reply, result, state}

  def handle_call({:release, decision}, from, state) do
    send(state.worker, {:release, decision})
    {:noreply, %{state | release_waiter: from}}
  end

  @impl true
  def handle_info({:parked, backend}, state) do
    if state.waiter, do: GenServer.reply(state.waiter, backend)
    {:noreply, %{state | backend: backend, waiter: nil}}
  end

  def handle_info({:finished, result}, state) do
    Process.demonitor(state.monitor, [:flush])
    if state.release_waiter, do: GenServer.reply(state.release_waiter, result)
    {:noreply, %{state | worker: nil, result: result, release_waiter: nil}}
  end

  def handle_info({:DOWN, monitor, :process, _worker, reason}, %{monitor: monitor} = state) do
    result = {:error, {:qualification_writer_down, reason}}
    if state.waiter, do: GenServer.reply(state.waiter, result)
    if state.release_waiter, do: GenServer.reply(state.release_waiter, result)

    {:noreply, %{state | worker: nil, waiter: nil, release_waiter: nil, result: result}}
  end

  @impl true
  def terminate(_reason, %{worker: worker}) do
    if is_pid(worker) and Process.alive?(worker), do: Process.exit(worker, :kill)
    :ok
  end
end

# end of qualification_settings_writer.ex
