# Project: Unfathomably private qualification
# File: qualification_fixtures.ex
# Purpose: Give isolated unit cohorts a reproducible empty fixture baseline.
# Responsibilities: Namespace, endpoint, server identity and bounded SQL guards.
# Does not run in production, drop databases, reset HA data or truncate extensions.

defmodule Pleroma.QualificationFixtures do
  @moduledoc false

  alias Pleroma.QualificationSafety

  # The private launcher reserves this non-production loopback port. One reset
  # connection and at most 512 tables bound resource use; no CASCADE is allowed.
  @private_port 55_432
  @max_tables 512
  @protected_tables ~w(schema_migrations spatial_ref_sys)

  def reset! do
    repo = Application.fetch_env!(:pleroma, Pleroma.Repo)
    marker = QualificationSafety.assert_private!(repo)
    assert_endpoint!(repo)

    options =
      repo
      |> Keyword.take([:database, :username, :password, :hostname, :port, :ssl, :ssl_opts])
      |> Keyword.merge(pool_size: 1, timeout: 60_000, connect_timeout: 10_000)

    # This reset runs before the Pleroma application starts. Starting a bare
    # Postgrex connection still requires its DBConnection supervision tree.
    {:ok, _applications} = Application.ensure_all_started(:postgrex)
    {:ok, connection} = Postgrex.start_link(options)

    try do
      identity =
        Postgrex.query!(
          connection,
          """
          SELECT current_database(), host(inet_server_addr()), inet_server_port(),
                 current_setting('data_directory'), pg_is_in_recovery()
          """,
          []
        ).rows

      assert_server!(identity, marker)

      {:ok, :ok} =
        Postgrex.transaction(
          connection,
          fn transaction ->
            Postgrex.query!(transaction, "SET LOCAL lock_timeout = '5s'", [])
            Postgrex.query!(transaction, "SET LOCAL statement_timeout = '60s'", [])

            # Extension members and migration history are not application fixtures.
            # If an excluded table has a foreign-key dependency, ordinary TRUNCATE
            # refuses the reset instead of silently reaching it with CASCADE.
            tables =
              Postgrex.query!(
                transaction,
                """
                SELECT n.nspname, c.relname
                  FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                 WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p')
                   AND c.relname NOT IN ('schema_migrations', 'spatial_ref_sys')
                   AND NOT EXISTS (
                     SELECT 1 FROM pg_depend d
                      WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid
                        AND d.deptype = 'e'
                   )
                 ORDER BY c.relname
                """,
                []
              ).rows

            Postgrex.query!(transaction, statement!(tables), [], timeout: 60_000)
            :ok
          end,
          timeout: 60_000
        )

      :ok
    after
      if Process.alive?(connection), do: GenServer.stop(connection, :normal, 5_000)
    end
  end

  def assert_endpoint!(repo) do
    unless Keyword.fetch!(repo, :hostname) in ["127.0.0.1", "localhost", "::1"] and
             Keyword.fetch!(repo, :port) == @private_port and
             Enum.all?([:url, :socket, :socket_dir, :after_connect], &is_nil(repo[&1])) do
      raise ArgumentError, "fixture reset requires the direct private endpoint"
    end

    :ok
  end

  def assert_server!([[database, host, port, directory, false]], marker) do
    expected = Path.join(marker["root"], "pg/data") |> Path.expand()

    unless database == "pleroma_test" and database == marker["database"] and
             host in ["127.0.0.1", "::1"] and port == @private_port and
             Path.expand(directory) == expected do
      raise ArgumentError, "fixture reset server identity does not match its private marker"
    end

    :ok
  end

  def assert_server!(_, _),
    do: raise(ArgumentError, "fixture reset server is not private writable SQL")

  def statement!(tables) when is_list(tables) and length(tables) <= @max_tables do
    names =
      Enum.map(tables, fn
        ["public", name] when is_binary(name) and name != "" ->
          if name in @protected_tables, do: raise(ArgumentError, "protected fixture table")
          name

        _ ->
          raise ArgumentError, "fixture table is outside the application schema"
      end)

    unless Enum.all?(~w(users objects activities), &(&1 in names)),
      do: raise(ArgumentError, "fixture schema lacks its application roots")

    identifiers =
      Enum.map_join(names, ", ", &("\"public\".\"" <> String.replace(&1, "\"", "\"\"") <> "\""))

    "TRUNCATE " <> identifiers <> " RESTART IDENTITY"
  end

  def statement!(_), do: raise(ArgumentError, "fixture table inventory exceeds its bound")
end

# end of qualification_fixtures.ex
