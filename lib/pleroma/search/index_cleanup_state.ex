# Unfathomably search maintenance
# File: index_cleanup_state.ex
# Purpose: Persist bounded Meilisearch cleanup and repair checkpoints across HA nodes.
# Responsibilities: Validate cursors, pending tasks and recovery document keys.
# Does not store post text, search credentials or application configuration.
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Search.IndexCleanupState do
  use Ecto.Schema

  import Ecto.Changeset

  alias Pleroma.Repo

  @primary_key {:name, :string, autogenerate: false}
  @checkpoint_names ~w[objects objects_repair]
  # Keep each checkpoint bounded even when a configured batch is too large.
  @max_batch_size 500
  # PostgreSQL bigint is signed; reject overflow before sending typed parameters.
  @max_integer 9_223_372_036_854_775_807
  @document_key ~r/\A[A-Za-z0-9_-]{1,128}\z/

  schema "search_index_cleanup_states" do
    field(:offset, :integer, default: 0)
    field(:pending_task_id, :integer)
    field(:pending_document_ids, {:array, :string}, default: [])

    timestamps()
  end

  def max_batch_size, do: @max_batch_size
  def max_integer, do: @max_integer

  def document_key?(key) when is_binary(key), do: Regex.match?(@document_key, key)
  def document_key?(_key), do: false

  def load(name \\ "objects")

  def load(name) when name in @checkpoint_names do
    with {:ok, _state} <-
           Repo.insert(%__MODULE__{name: name},
             on_conflict: :nothing,
             conflict_target: [:name]
           ) do
      validate_loaded(Repo.get!(__MODULE__, name))
    end
  end

  def load(_name), do: {:error, :invalid_search_checkpoint_name}

  def update(state, attributes) do
    state
    |> changeset(attributes)
    |> Repo.update()
  end

  # Restored or manually edited rows did not necessarily pass this changeset.
  # Validate them before any task ID or document key reaches an external API.
  defp validate_loaded(state) do
    changeset = changeset(state, %{})
    if changeset.valid?, do: {:ok, state}, else: {:error, changeset}
  end

  def changeset(state, attributes) do
    state
    |> cast(attributes, [:offset, :pending_task_id, :pending_document_ids], empty_values: [])
    |> validate_required([:name, :offset])
    |> validate_inclusion(:name, @checkpoint_names)
    |> validate_number(:offset, greater_than_or_equal_to: 0, less_than_or_equal_to: @max_integer)
    |> validate_number(:pending_task_id,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: @max_integer
    )
    |> validate_length(:pending_document_ids, max: @max_batch_size)
    |> validate_pending_state()
  end

  defp validate_pending_state(changeset) do
    task = get_field(changeset, :pending_task_id)
    ids = get_field(changeset, :pending_document_ids)

    if pending_state?(task, ids) do
      changeset
    else
      add_error(changeset, :pending_document_ids, "must match a bounded pending search task")
    end
  end

  defp pending_state?(nil, []), do: true

  defp pending_state?(task, [_ | _] = ids) when is_integer(task) and task >= 0 do
    Enum.all?(ids, &document_key?/1) and length(ids) == length(Enum.uniq(ids))
  end

  defp pending_state?(_task, _ids), do: false
end

# end of index_cleanup_state.ex
