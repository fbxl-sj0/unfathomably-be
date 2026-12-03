# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
#
# File: 20190510135645_add_fts_index_to_objects_two.exs
# Installs optional RUM indexing and initializes the stored search vector.
# Regular PostgreSQL search migrations live in the main migration directory.

defmodule Pleroma.Repo.Migrations.AddFtsIndexToObjectsTwo do
  use Ecto.Migration

  def up do
    execute("create extension if not exists rum")

    drop_if_exists(
      index(:objects, ["(to_tsvector('english', data->>'content'))"],
        using: :gin,
        name: :objects_fts
      )
    )

    alter table(:objects) do
      add(:fts_content, :tsvector)
    end

    execute("CREATE FUNCTION objects_fts_update() RETURNS trigger AS $$
    begin
    new.fts_content := to_tsvector(new.data->>'content');
    return new;
    end
    $$ LANGUAGE plpgsql")

    execute(
      "create index if not exists objects_fts on objects using RUM (fts_content rum_tsvector_addon_ops, inserted_at) with (attach = 'inserted_at', to = 'fts_content');"
    )

    execute("CREATE TRIGGER tsvectorupdate BEFORE INSERT OR UPDATE OF data, fts_content ON objects
    FOR EACH ROW EXECUTE PROCEDURE objects_fts_update()")

    # The explicit vector target invokes the trigger for the initial backfill.
    execute("UPDATE objects SET updated_at = NOW(), fts_content = fts_content")
  end

  def down do
    execute("drop index if exists objects_fts")
    execute("drop trigger if exists tsvectorupdate on objects")
    execute("drop function if exists objects_fts_update()")

    alter table(:objects) do
      remove(:fts_content, :tsvector)
    end

    create_if_not_exists(
      index(:objects, ["(to_tsvector('english', data->>'content'))"],
        using: :gin,
        name: :objects_fts
      )
    )
  end
end

# end of 20190510135645_add_fts_index_to_objects_two.exs
