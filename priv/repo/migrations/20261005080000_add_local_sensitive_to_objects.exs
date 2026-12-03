# Unfathomably persistence: 20261005080000_add_local_sensitive_to_objects.exs
# Store local warning authority separately from remotely editable object data.
# Recovers exact-status latest warning decisions, not profile-wide moderation.
# Does not rewrite all objects, infer policy from actors or alter visibility.
defmodule Pleroma.Repo.Migrations.AddLocalSensitiveToObjects do
  use Ecto.Migration

  # Release the short column-addition lock before the targeted data repair.
  # The nullable column needs no table rewrite or per-object default backfill.
  @disable_ddl_transaction true

  # Bound readable-ID conversion without loading objects or the activity table.
  @id_batch_size 1_000

  def up do
    alter table(:objects) do
      add_if_not_exists(:local_sensitive, :boolean)
    end

    flush()
    {:ok, _result} = backfill(repo())
  end

  def down do
    alter table(:objects) do
      remove(:local_sensitive)
    end
  end

  @doc false
  def backfill(repo) do
    repo.transaction(fn ->
      repo.query!("""
      CREATE TEMP TABLE unfathomably_local_sensitive_ids (
        subject_id text PRIMARY KEY, activity_id uuid
      ) ON COMMIT DROP
      """)

      # A 128-bit Flake identifier fits in 22 base-62 characters. Keep malformed
      # historical log values out of the temporary primary key and ID decoder.
      repo.query!("""
      INSERT INTO unfathomably_local_sensitive_ids (subject_id)
      SELECT DISTINCT data->'subject'->>'id'
      FROM moderation_log
      WHERE data->>'action' = 'status_update'
        AND data->'subject'->>'type' = 'status'
        AND data->>'sensitive' IN ('true', 'false')
        AND length(data->'subject'->>'id') BETWEEN 1 AND 22
        AND data->'subject'->>'id' ~ '^[0-9A-Za-z]+$'
      """)

      populate_id_map(repo, nil)
      result = repo.query!(backfill_sql())
      # A caller may own an outer transaction, including the SQL sandbox.
      # Do not retain our temporary mapping until that caller eventually commits.
      repo.query!("DROP TABLE pg_temp.unfathomably_local_sensitive_ids")
      result
    end)
  end

  defp populate_id_map(repo, cursor) do
    %{rows: rows} =
      repo.query!(
        """
        SELECT subject_id FROM pg_temp.unfathomably_local_sensitive_ids
        WHERE ($1::text IS NULL OR subject_id > $1)
        ORDER BY subject_id LIMIT $2
        """,
        [cursor, @id_batch_size]
      )

    if rows != [] do
      mapping = Enum.flat_map(rows, fn [id] -> readable_id_mapping(id) end)

      if mapping != [] do
        repo.query!(
          """
          UPDATE pg_temp.unfathomably_local_sensitive_ids AS target
          SET activity_id = source.activity_id
          FROM jsonb_to_recordset($1::jsonb) AS source(subject_id text, activity_id uuid)
          WHERE target.subject_id = source.subject_id
          """,
          # Postgrex encodes this value as jsonb; a pre-encoded string would
          # become a JSON string instead of the recordset array.
          [mapping]
        )
      end

      [next_cursor] = List.last(rows)
      populate_id_map(repo, next_cursor)
    end
  end

  defp readable_id_mapping(id) do
    # Activity IDs use the stable Flake compatibility type over PostgreSQL UUID.
    # Round-trip validation rejects overflow/noncanonical strings before a UUID
    # join, while preserving historical small decimal identifiers.
    with {:ok, <<_::128>> = binary} <- FlakeId.Ecto.CompatType.dump(id),
         {:ok, ^id} <- FlakeId.Ecto.CompatType.load(binary),
         {:ok, uuid} <- Ecto.UUID.load(binary) do
      [%{subject_id: id, activity_id: uuid}]
    else
      _ -> []
    end
  end

  @doc false
  def backfill_sql do
    # Resolve Create aliases to their canonical object before choosing the
    # latest decision. A later clear through another envelope must win; a
    # visibility-only edit or a user-shaped subject is not a warning decision.
    """
    WITH scoped AS (
      SELECT associated_object_id(activity.data) AS object_id,
             log.data->>'sensitive' AS sensitive, log.inserted_at, log.id
      FROM moderation_log AS log
      JOIN pg_temp.unfathomably_local_sensitive_ids AS ids
        ON ids.subject_id = log.data->'subject'->>'id'
      JOIN activities AS activity ON activity.id = ids.activity_id
      WHERE log.data->>'action' = 'status_update'
        AND log.data->'subject'->>'type' = 'status'
        AND log.data->>'sensitive' IN ('true', 'false')
        AND activity.data->>'type' = 'Create'
    ), latest AS (
      SELECT DISTINCT ON (object_id) object_id, sensitive
      FROM scoped
      WHERE object_id IS NOT NULL
      ORDER BY object_id, inserted_at DESC, id DESC
    )
    UPDATE objects AS object
    SET local_sensitive = true,
        data = jsonb_set(object.data, '{sensitive}', 'true'::jsonb, true)
    FROM latest
    WHERE latest.sensitive = 'true'
      AND object.data->>'id' = latest.object_id
      AND object.data->>'type' IS DISTINCT FROM 'Tombstone'
      AND object.local_sensitive IS NULL
    """
  end
end

# end of 20261005080000_add_local_sensitive_to_objects.exs
