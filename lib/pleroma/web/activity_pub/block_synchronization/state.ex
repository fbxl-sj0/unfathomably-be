# Project: Unfathomably block synchronization
# File: state.ex
# Purpose: Keep concurrent Undo operations visible after a block row is deleted.
# Responsibilities: Transactional remote-to-local revision markers and retention.
# This file does not fetch peers, disclose block lists or create notifications.
defmodule Pleroma.Web.ActivityPub.BlockSynchronization.State do
  use Ecto.Schema

  alias Pleroma.Repo
  alias Pleroma.User

  import Ecto.Query

  @primary_key false
  schema "block_synchronization_states" do
    belongs_to(:source, User, type: FlakeId.Ecto.CompatType, primary_key: true)
    belongs_to(:target, User, type: FlakeId.Ecto.CompatType, primary_key: true)
    field(:revision, Ecto.UUID)
    field(:changed_at, :naive_datetime_usec)
  end

  # The relationship owner holds the same pair lock for ordinary activity
  # processing and reconciliation. An absent-row Undo still records a change.
  # Random revisions avoid ABA if retention removes an old marker and a later
  # mutation recreates it; a resettable integer generation would not suffice.
  def record(%User{local: false} = source, %User{local: true} = target) do
    unless Repo.in_transaction?(),
      do: raise(ArgumentError, "block revision requires its owning transaction")

    {1, _} =
      Repo.insert_all(
        __MODULE__,
        [
          %{
            source_id: source.id,
            target_id: target.id,
            revision: Ecto.UUID.generate(),
            changed_at: NaiveDateTime.utc_now()
          }
        ],
        on_conflict: {:replace, [:revision, :changed_at]},
        conflict_target: [:source_id, :target_id]
      )

    :ok
  end

  def record(_source, _target), do: :ok

  def marker(%User{} = source, %User{} = target) do
    case current(source, target) do
      %{revision: revision} -> revision
      nil -> nil
    end
  end

  def current(%User{} = source, %User{} = target),
    do: Repo.get_by(__MODULE__, source_id: source.id, target_id: target.id)

  # Call while holding UserRelationship.block_transaction/3. The network
  # phase must have captured expected before fetching the remote snapshot.
  def unchanged?(source, target, expected), do: marker(source, target) == expected

  def prune(%NaiveDateTime{} = cutoff, batch_size)
      when is_integer(batch_size) and batch_size in 1..5_000 do
    candidates =
      from(state in __MODULE__,
        where: state.changed_at < ^cutoff,
        order_by: [asc: state.changed_at, asc: state.source_id, asc: state.target_id],
        limit: ^batch_size,
        select: %{source_id: state.source_id, target_id: state.target_id}
      )

    # Repeat the age predicate on the delete itself so an intervening refresh
    # cannot be erased merely because its pair appeared in the candidate set.
    {deleted, _} =
      from(state in __MODULE__,
        join: candidate in subquery(candidates),
        on: candidate.source_id == state.source_id and candidate.target_id == state.target_id,
        where: state.changed_at < ^cutoff
      )
      |> Repo.delete_all(timeout: 15_000)

    {:ok, deleted}
  end
end

# end of state.ex
