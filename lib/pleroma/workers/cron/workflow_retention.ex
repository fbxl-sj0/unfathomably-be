# Unfathomably BE - workflow_retention.ex
# Keeps cached parents required by durable libraries and scheduled posts.
# Owns bounded reference lookups, not remote deletion or moderation policy.

# Pleroma: A lightweight social networking server
# Copyright (C) 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Workers.Cron.WorkflowRetention do
  @moduledoc """
  Retains cached content required by local workflows that have not published a post.

  A scheduled status stores public API IDs, while activities use UUIDs in PostgreSQL.
  Convert those IDs with the owning Ecto type rather than comparing JSON strings to
  UUID text. Resolve every envelope for the same object, including legacy duplicates.

  These predicates supplement existing interaction and visibility guards. They do
  not prevent an authorized remote Delete. Snapshots are bounded and fail closed;
  callers must recheck before destructive work. That recheck narrows, but does not
  serialize, a concurrent library or schedule insertion against cache eviction.
  """

  import Ecto.Query

  alias Pleroma.Activity
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.ScheduledActivity

  # This is a memory/work bound, not a user quota. Never truncate retained parents
  # silently: an unusually large queue must defer cleanup rather than lose content.
  @max_snapshot_records 10_000

  def protect_objects(query, opts \\ []) do
    parent_ids = scheduled_parent_ids(opts)

    parents =
      from(activity in Activity,
        where: activity.id in ^parent_ids,
        where: fragment("associated_object_id(?) IS NOT NULL", activity.data),
        select: fragment("associated_object_id(?)", activity.data)
      )

    query =
      if has_named_binding?(query, :retained_object) do
        query
      else
        from(object in query, as: :retained_object)
      end

    query
    |> where(
      [retained_object: object],
      fragment(
        "NOT EXISTS (SELECT 1 FROM book_shelf_entries AS shelf WHERE shelf.book_uri = ?->>'id')",
        object.data
      )
    )
    |> where(
      [retained_object: object],
      fragment("?->>'id'", object.data) not in subquery(parents)
    )
  end

  def object_referenced?(%Object{id: id}, opts \\ []) do
    Object
    |> where([object], object.id == ^id)
    |> protect_objects(opts)
    |> Repo.exists?(opts)
    |> Kernel.not()
  end

  def unreferenced_activity_ids(database_ids, opts \\ []) do
    parent_ids = scheduled_parent_ids(opts)

    # Raw janitor queries return UUID strings. Schema loading returns the API ID;
    # do not feed PostgreSQL UUID text through the Base62 API-ID decoder.
    ids =
      Enum.map(database_ids, fn id ->
        {:ok, binary} = Ecto.UUID.dump(id)
        {:ok, public_id} = FlakeId.Ecto.CompatType.load(binary)
        public_id
      end)

    from(activity in Activity,
      where: activity.id in ^ids,
      where: activity.id not in ^parent_ids,
      where:
        fragment(
          """
          NOT EXISTS (
            SELECT 1 FROM book_shelf_entries AS shelf
            WHERE shelf.book_uri = associated_object_id(?)
               OR shelf.book_uri = ?->>'id'
          )
          """,
          activity.data,
          activity.data
        ),
      select: activity.id
    )
    |> Repo.all(opts)
    |> Enum.map(fn id ->
      {:ok, binary} = FlakeId.Ecto.CompatType.dump(id)
      {:ok, database_id} = Ecto.UUID.load(binary)
      database_id
    end)
  end

  def scheduled_parent_database_ids(opts \\ []) do
    opts
    |> scheduled_parent_ids()
    |> Enum.map(fn id ->
      {:ok, binary} = FlakeId.Ecto.CompatType.dump(id)
      binary
    end)
  end

  defp scheduled_parent_ids(opts) do
    rows =
      from(schedule in ScheduledActivity,
        select:
          fragment(
            "ARRAY[?->>'in_reply_to_id', ?->>'in_reply_to_status_id', ?->>'quote_id', ?->>'quoted_status_id']",
            schedule.params,
            schedule.params,
            schedule.params,
            schedule.params
          ),
        limit: @max_snapshot_records + 1
      )
      |> Repo.all(opts)

    if length(rows) > @max_snapshot_records do
      raise "Scheduled-parent retention snapshot exceeds its safety bound; cleanup deferred"
    end

    rows
    |> List.flatten()
    |> Enum.map(&normalize_parent_id/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  # Twenty-two Base62 characters suffice for the stored 128-bit identifier.
  # Malformed JSON values are not executable parent IDs and must not crash a job.
  defp normalize_parent_id(id) when is_binary(id) and byte_size(id) in 1..22 do
    if Regex.match?(~r/\A[A-Za-z0-9]+\z/, id) do
      with {:ok, <<_::128>> = binary} <- FlakeId.Ecto.CompatType.dump(id),
           true <- binary != <<0::128>>,
           {:ok, public_id} <- FlakeId.Ecto.CompatType.load(binary) do
        public_id
      else
        _ -> nil
      end
    end
  rescue
    _error in [ArgumentError, FunctionClauseError, MatchError] -> nil
  end

  defp normalize_parent_id(_), do: nil
end

# end of workflow_retention.ex
