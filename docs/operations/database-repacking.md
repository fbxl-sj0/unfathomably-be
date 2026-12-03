# Database repacking

Routine autovacuum and Unfathomably's bounded janitors are not table repacking.
Do not install an unattended `pg_repack -a` cron entry: it rewrites every
eligible table across databases, duplicates writes while copying, and can
compete with live federation for disk bandwidth and database connections.

## Before an explicitly scheduled repack

- Measure the specific table and index bloat; database size alone is not proof.
- Confirm a recoverable backup and sufficient free space on every tablespace.
  Upstream recommends approximately twice the target table-plus-index size.
- Check for existing pg_repack clients, sessions, and leftover repack triggers.
  Do not start a second operation or automatically remove another client's work.
- Schedule one explicit target. Preserve stdout, stderr, exit status and timing
  in an operator-visible log rather than relying only on local cron mail.
- Keep live database timeout defaults. A maintenance process may need its own
  idle-in-transaction timeout override while a second connection builds indexes.

For an operator-approved target on a standard local PostgreSQL installation:

```sh
# Preview only. Replace public.example with the already-approved table.
sudo -u postgres pg_repack --dbname=pleroma --table=public.example --dry-run

# Run only after the backup, space, ownership and workload checks above.
# PGOPTIONS applies to these maintenance connections, not the live application.
sudo -u postgres env \
  PGAPPNAME=pg_repack \
  PGOPTIONS='-c idle_in_transaction_session_timeout=0' \
  pg_repack --dbname=pleroma --table=public.example \
    --jobs=1 --wait-timeout=5 --no-kill-backend
```

The `--no-kill-backend` option prevents the maintenance utility from cancelling
or terminating conflicting application sessions. It does not make a large
rewrite cheap or eliminate its short exclusive-lock requirements.
See the [upstream manual](https://reorg.github.io/pg_repack/).

## Janitor coordination and failed operations

Database-heavy cleanup checks for pg_repack sessions in its database and enabled
triggers owned by the repack trigger function. It yields through the existing
bounded continuation path until those markers are gone. It also yields if the
catalog check fails. This is advisory coordination, not a replacement for an
operator's maintenance window: an external client can start after the check.

A trigger with no remaining repack client may be abandoned. Every subsequent
application write can still enter the repack work log, accumulating disk usage.
The janitor reports this condition but never kills sessions or drops triggers,
tables, extensions, or user data on its own.

Investigate both operating-system processes and database sessions, disable the
failed schedule, preserve its logs and exact artifact definitions, and coordinate
with anyone performing maintenance before removing verified abandoned artifacts.
Use a short lock timeout for any approved DDL. Do not use a blanket
`DROP EXTENSION ... CASCADE` as an automatic janitor repair.

# End of database-repacking.md
