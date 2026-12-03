# Project: Unfathomably private relationship qualification
# File: qualification_relationship_writer.ex
# Purpose: Hold a native relationship mutation while another VM attempts removal.
# Responsibilities: Bounded commit barrier and actual PostgreSQL blocker identity.
# Does not contact peers, mutate production or implement follow policy.

defmodule Pleroma.QualificationRelationshipWriter do
  use GenServer

  alias Pleroma.Diaspora.Identities, as: DiasporaIdentities
  alias Pleroma.FollowingRelationship
  alias Pleroma.Nostr.Identity, as: NostrIdentity
  alias Pleroma.QualificationSafety
  alias Pleroma.Repo
  alias Pleroma.Web.ActivityPub.Utils

  @interaction_functions [
    :add_like_to_object,
    :add_announce_to_object,
    :add_emoji_reaction_to_object,
    :add_participation_to_object
  ]

  def start(follower, following), do: GenServer.start(__MODULE__, {follower, following})

  def start_interaction(function, activity, object) when function in @interaction_functions,
    do: GenServer.start(__MODULE__, {:interaction, function, activity, object})

  def await(writer), do: GenServer.call(writer, :await, 8_000)
  def parked_result(writer), do: GenServer.call(writer, :parked_result, 8_000)
  def release(writer), do: GenServer.call(writer, :release, 8_000)

  def start_diaspora(profile), do: GenServer.start(__MODULE__, {:diaspora, profile, :mapping})
  def start_nostr(request), do: GenServer.start(__MODULE__, {:nostr, request, :mapping})

  def start_diaspora_profile_marker(user, entity),
    do: GenServer.start(__MODULE__, {:diaspora_profile_marker, user, entity})

  def nostr_job_ids(pubkey) when is_binary(pubkey) do
    QualificationSafety.assert_private!()

    Repo.query!(
      "SELECT id FROM oban_jobs WHERE worker = $1 AND args->>'pubkey' = $2 ORDER BY id",
      [inspect(Pleroma.Workers.NostrProfileBackfillWorker), pubkey]
    ).rows
    |> Enum.map(&hd/1)
  end

  @impl true
  def init({follower, following}) do
    start_writer(fn ->
      {:ok, _, _} = FollowingRelationship.unfollow(follower, following)
    end)
  end

  def init({:interaction, function, activity, object}) do
    start_writer(fn ->
      {:ok, _} = apply(Utils, function, [activity, object])
    end)
  end

  def init({:diaspora, profile, :mapping}) do
    start_writer(fn ->
      {:ok, _} = DiasporaIdentities.upsert(profile)
    end)
  end

  def init({:nostr, request, :mapping}) do
    start_writer(fn ->
      {:ok, user} = NostrIdentity.resolve(request)
      {:ok, user, nostr_job_ids(request.pubkey)}
    end)
  end

  def init({:diaspora_profile_marker, user, entity}) do
    start_writer(fn ->
      {:ok, user} =
        user
        |> Ecto.Changeset.change(
          actor_extensions:
            Map.put(user.actor_extensions || %{}, "concurrent_fixture", "retained")
        )
        |> Repo.update()

      {:ok, _} =
        entity
        |> Ecto.Changeset.change(
          metadata: Map.put(entity.metadata || %{}, "concurrent_fixture", "retained")
        )
        |> Repo.update()

      {:ok, user}
    end)
  end

  defp start_writer(operation) do
    QualificationSafety.assert_private!(Application.fetch_env!(:pleroma, Repo))
    owner = self()

    task =
      Task.async(fn ->
        Repo.transaction(fn ->
          result = operation.()
          %{rows: [[backend]]} = Repo.query!("SELECT pg_backend_pid()")
          send(owner, {:parked, backend, result})

          receive do
            :release -> result
          after
            5_000 -> Repo.rollback(:qualification_barrier_timeout)
          end
        end)
      end)

    {:ok, %{task: task, backend: nil, waiter: nil, release_waiter: nil, parked_result: nil}}
  end

  @impl true
  def handle_call(:await, _from, %{backend: backend} = state) when is_integer(backend),
    do: {:reply, backend, state}

  def handle_call(:await, from, state), do: {:noreply, %{state | waiter: from}}

  def handle_call(:parked_result, _from, state), do: {:reply, state.parked_result, state}

  def handle_call(:release, from, state) do
    send(state.task.pid, :release)
    {:noreply, %{state | release_waiter: from}}
  end

  @impl true
  def handle_info({:parked, backend, result}, state) do
    if state.waiter, do: GenServer.reply(state.waiter, backend)
    {:noreply, %{state | backend: backend, waiter: nil, parked_result: result}}
  end

  def handle_info({ref, result}, %{task: %{ref: ref}} = state) do
    Process.demonitor(ref, [:flush])
    if state.release_waiter, do: GenServer.reply(state.release_waiter, result)
    {:noreply, %{state | release_waiter: nil}}
  end

  @impl true
  def terminate(_reason, state) do
    if Process.alive?(state.task.pid), do: Task.shutdown(state.task, :brutal_kill)
    :ok
  end
end

# end of qualification_relationship_writer.ex
