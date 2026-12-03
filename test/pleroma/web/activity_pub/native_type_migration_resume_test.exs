# Project: Unfathomably BE
# File: native_type_migration_resume_test.exs
# Purpose: Prove typed discovery normalization and concurrent-index resume safety.
# Responsibilities: Classifier parity, scalar preservation and valid-index reuse.
# This file does not access production databases or publish federated objects.

defmodule Pleroma.Web.ActivityPub.NativeTypeMigrationResumeTest do
  use Pleroma.DataCase, async: false

  alias Ecto.Adapters.SQL
  alias Ecto.Adapters.SQL.Sandbox

  alias Pleroma.Repo

  require Logger

  @version 20_261_006_190_000
  @indexes ~w[
    objects_native_typed_recent_index objects_native_typed_family_recent_index
    objects_native_typed_search_index objects_actor_native_typed_family_index
    objects_owned_marketplace_typed_recent_index
  ]

  test "ordinary scalar types preserve the complete JSON document" do
    for type <- ["Note", "Page", "Tombstone", "ValueFlows:Intent", "unknown:type"] do
      data = %{
        "type" => type,
        "content" => String.duplicate("retained ", 1_024),
        "extra" => %{"x" => 3}
      }

      assert [[^data]] =
               SQL.query!(Repo, "SELECT unfathomably_native_typed_data($1::jsonb)", [data]).rows
    end
  end

  test "absent and malformed type values leave the document unchanged" do
    for data <- [
          %{},
          %{"type" => nil},
          %{"type" => 17},
          %{"type" => false},
          %{"type" => %{}},
          %{"type" => []},
          %{"type" => [nil, 1, %{}]}
        ] do
      assert [[^data]] =
               SQL.query!(Repo, "SELECT unfathomably_native_typed_data($1::jsonb)", [data]).rows
    end

    assert [[nil]] =
             SQL.query!(Repo, "SELECT unfathomably_native_typed_data(NULL::jsonb)", []).rows
  end

  test "reapplying the migration preserves classifiers and completed index identities" do
    # Concurrent DDL cannot run inside the DataCase rollback transaction.
    # ExUnit serializes this case after asynchronous tests; unboxed_run gives
    # the migration a real autocommit connection in the test database only.
    Sandbox.unboxed_run(Repo, fn ->
      %{rows: [[database]]} = SQL.query!(Repo, "SELECT current_database()", [])
      assert String.ends_with?(database, "_test") or String.contains?(database, "_qa")

      original = classifiers(fixtures())
      before_probe = scalar_probe()
      before_indexes = indexes()
      assert length(before_indexes) == length(@indexes)
      assert Enum.all?(before_indexes, fn [_name, _oid, valid, ready] -> valid and ready end)

      reapply()
      assert classifiers(fixtures()) == original
      assert indexes() == before_indexes
      after_probe = scalar_probe()

      # A second pass proves resume is idempotent, rather than merely rebuilding
      # the first migration's indexes with equivalent names.
      reapply()
      assert classifiers(fixtures()) == original
      assert indexes() == before_indexes

      # Exercise the missing-index CREATE path, not only IF NOT EXISTS skips.
      # The other four valid indexes must retain their exact identities.
      missing = "objects_native_typed_recent_index"
      SQL.query!(Repo, "DROP INDEX CONCURRENTLY #{missing}", [], timeout: :infinity)
      reapply()
      rebuilt = indexes()
      assert classifiers(fixtures()) == original
      assert Enum.all?(rebuilt, fn [_name, _oid, valid, ready] -> valid and ready end)

      assert Enum.reject(rebuilt, fn [name | _] -> name == missing end) ==
               Enum.reject(before_indexes, fn [name | _] -> name == missing end)

      refute rebuilt == before_indexes

      Logger.info(
        "Typed native migration qualification: " <>
          Jason.encode!(%{
            parity_cases: length(fixtures()),
            valid_indexes_reused: length(before_indexes),
            reapplied: 2,
            scalar_before_us: before_probe,
            scalar_after_us: after_probe
          })
      )
    end)
  end

  defp reapply do
    %{num_rows: 1} =
      SQL.query!(Repo, "DELETE FROM schema_migrations WHERE version = $1", [@version])

    assert [@version] ==
             Ecto.Migrator.run(Repo, "priv/repo/migrations", :up, to: @version, log: false)
  end

  defp indexes do
    SQL.query!(
      Repo,
      """
      SELECT c.relname, c.oid::bigint, i.indisvalid, i.indisready
      FROM pg_class c JOIN pg_index i ON i.indexrelid = c.oid
      WHERE c.relnamespace = 'public'::regnamespace AND c.relname = ANY($1)
      ORDER BY c.relname
      """,
      [@indexes]
    ).rows
  end

  defp classifiers(data) do
    SQL.query!(
      Repo,
      """
      SELECT public.unfathomably_native_typed_data(value),
        public.unfathomably_native_discoverable_v2(value),
        public.unfathomably_native_feed_eligible_v2(value),
        public.unfathomably_native_family_v2(value)
      FROM jsonb_array_elements($1::jsonb) WITH ORDINALITY AS item(value, ordinal)
      ORDER BY ordinal
      """,
      [data]
    ).rows
  end

  defp fixtures do
    types = [
      "",
      nil,
      false,
      17,
      %{},
      [],
      ["Document", nil, 1],
      ["Tombstone", "Audio"],
      ["Audio", "Tombstone"],
      ["Note", "ValueFlows:Intent"],
      ["maid:Offer", "Note"],
      ["https://w3id.org/valueflows#Intent", "Note"],
      ["https://www.w3.org/ns/activitystreams#Review", "Document"]
    ]

    known = ~w[
      Tombstone BoardTopic Comment Photo Quotation Rating Review BookList PhotoAlbum
      Shelf ListItem ShelfItem Series SeriesBook Playlist PlaylistTrack Branch Commit
      Issue MergeRequest Offer Patch Proposal PullRequest Push Ticket TicketDependency
      Author Book Edition Work Model Print Repository Route Audio Event Image Video
      Answer Article ChatMessage Document Emoji Hashtag Link Mention Note Page Place
      Profile PropertyValue Question Relationship Track Collection CollectionPage
      OrderedCollection OrderedCollectionPage
    ]

    encoded =
      for type <- known,
          encoding <- [
            type,
            "as:" <> type,
            "https://www.w3.org/ns/activitystreams#" <> type,
            [type, "Document"],
            ["Document", type],
            [nil, 1, type]
          ] do
        encoding
      end

    for type <- types ++ encoded,
        flags <- [%{}, %{"discoverable" => false}, %{"indexable" => false}] do
      Map.merge(flags, %{
        "type" => type,
        "content" => "A retained native object",
        "name" => "Fixture",
        "attachment" => [%{"type" => "Document", "url" => "https://example.test/media"}],
        "extra" => %{"preserve" => true}
      })
    end
  end

  defp scalar_probe do
    {microseconds, _result} =
      :timer.tc(fn ->
        SQL.query!(
          Repo,
          """
          SELECT sum(octet_length(public.unfathomably_native_typed_data(
            jsonb_build_object('type', 'Note', 'content', repeat('x', 4096), 'id', n::text)
          )::text))
          FROM generate_series(1, 3000) AS sample(n)
          """,
          [],
          timeout: 30_000
        )
      end)

    microseconds
  end
end

# end of native_type_migration_resume_test.exs
