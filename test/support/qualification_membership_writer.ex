# Project: Unfathomably private membership qualification
# File: qualification_membership_writer.ex
# Purpose: Hold an owned membership write at its transaction boundary.
# Responsibilities: Bounded commit barrier and actual PostgreSQL blocker identity.
# Does not contact peers, mutate production data or implement membership policy.

defmodule Pleroma.QualificationMembershipWriter do
  use GenServer

  alias Pleroma.GroupMembership
  alias Pleroma.QualificationSafety
  alias Pleroma.Repo

  def start(group, account, attrs), do: GenServer.start(__MODULE__, {group, account, attrs})

  def start_update(group, account, attrs),
    do: start(group, account, Map.put(attrs, :qualification_update, true))

  def await(writer), do: GenServer.call(writer, :await, 8_000)
  def release(writer), do: GenServer.call(writer, :release, 8_000)

  @impl true
  def init({group, account, attrs}) do
    QualificationSafety.assert_private!(Application.fetch_env!(:pleroma, Repo))
    owner = self()
    {update?, attrs} = Map.pop(attrs, :qualification_update, false)

    task =
      Task.async(fn ->
        Repo.transaction(fn ->
          if update? do
            group
            |> GroupMembership.get(account)
            |> GroupMembership.changeset(attrs)
            |> Repo.update!()
          else
            %GroupMembership{}
            |> GroupMembership.changeset(
              Map.merge(attrs, %{group_id: group.id, account_id: account.id})
            )
            |> Repo.insert!()
          end

          %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
          send(owner, {:parked, backend})

          receive do
            :release -> :ok
          after
            # The private writer must release SQL locks even if its test fails.
            5_000 -> Repo.rollback(:qualification_barrier_timeout)
          end
        end)
      end)

    {:ok, %{task: task, backend: nil, waiter: nil, release_waiter: nil, result: nil}}
  end

  @impl true
  def handle_call(:await, _from, %{backend: backend} = state) when is_integer(backend),
    do: {:reply, backend, state}

  def handle_call(:await, from, state), do: {:noreply, %{state | waiter: from}}

  def handle_call(:release, from, state) do
    send(state.task.pid, :release)
    {:noreply, %{state | release_waiter: from}}
  end

  @impl true
  def handle_info({:parked, backend}, state) do
    if state.waiter, do: GenServer.reply(state.waiter, backend)
    {:noreply, %{state | backend: backend, waiter: nil}}
  end

  def handle_info({ref, result}, %{task: %{ref: ref}} = state) do
    Process.demonitor(ref, [:flush])
    if state.release_waiter, do: GenServer.reply(state.release_waiter, result)
    {:noreply, %{state | result: result, release_waiter: nil}}
  end

  @impl true
  def terminate(_reason, state) do
    if Process.alive?(state.task.pid), do: Task.shutdown(state.task, :brutal_kill)
    :ok
  end
end

# end of qualification_membership_writer.ex
