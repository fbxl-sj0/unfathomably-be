# Unfathomably moderation storage: report_note.ex
# Store staff report notes and delete only within the requested report context.
# Owns note persistence and ID bounds, not staff authorization or audit logging.
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.ReportNote do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Repo
  alias Pleroma.ReportNote
  alias Pleroma.User

  @type t :: %__MODULE__{}
  @type note_id :: pos_integer() | String.t()

  # PostgreSQL bigint IDs must fit before reaching the adapter, including
  # decimal route strings that Ecto would otherwise accept without this bound.
  @max_note_id 9_223_372_036_854_775_807

  schema "report_notes" do
    field(:content, :string)
    belongs_to(:user, User, type: FlakeId.Ecto.CompatType)
    belongs_to(:activity, Activity, type: FlakeId.Ecto.CompatType)

    timestamps()
  end

  @spec create(Ecto.UUID.t(), Ecto.UUID.t(), String.t()) ::
          {:ok, ReportNote.t()} | {:error, Ecto.Changeset.t()}
  def create(user_id, activity_id, content) do
    attrs = %{
      user_id: user_id,
      activity_id: activity_id,
      content: content
    }

    %ReportNote{}
    |> cast(attrs, [:user_id, :activity_id, :content])
    |> validate_required([:user_id, :activity_id, :content])
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:activity_id)
    |> Repo.insert()
  end

  @spec destroy(note_id()) ::
          {:ok, ReportNote.t()} | {:error, :not_found | Ecto.Changeset.t()}
  def destroy(id) do
    delete_note(ReportNote, id)
  end

  @spec destroy(note_id(), String.t()) ::
          {:ok, ReportNote.t()} | {:error, :not_found | Ecto.Changeset.t()}
  def destroy(id, activity_id) when is_binary(activity_id) and activity_id != "" do
    from(note in ReportNote, where: note.activity_id == ^activity_id)
    |> delete_note(id)
  end

  def destroy(_id, _activity_id), do: {:error, :not_found}

  defp delete_note(query, id) do
    with {:ok, id} <- normalize_note_id(id) do
      case query |> where([note], note.id == ^id) |> Repo.one() do
        %ReportNote{} = note ->
          # A second staff request may remove the note after the lookup.
          # Return a changeset error instead of raising a stale-entry exception.
          Repo.delete(note, stale_error_field: :id)

        nil ->
          {:error, :not_found}
      end
    end
  end

  defp normalize_note_id(id) when is_integer(id) and id > 0 and id <= @max_note_id,
    do: {:ok, id}

  defp normalize_note_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {id, ""} -> normalize_note_id(id)
      _ -> {:error, :not_found}
    end
  end

  defp normalize_note_id(_id), do: {:error, :not_found}
end

# end of report_note.ex
