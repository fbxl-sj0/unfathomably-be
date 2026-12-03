#!/usr/bin/env bash

#
# Project: Unfathomably database maintenance
# -------------------------------------------
#
# File: unfathomably-database-repack.sh
#
# Purpose:
#   Reclaim severe PostgreSQL table and index bloat without taking the active
#   social service offline.
#
# Responsibilities:
#   - run only on the writable primary
#   - require a healthy, caught-up streaming standby by default
#   - reject long transactions, concurrent repacks, and low free space
#   - measure bloat with pgstattuple before changing a table
#   - repack no more than one approved high-churn table per invocation
#
# This file intentionally does NOT delete application records, promote a
# standby, install packages, or repack arbitrary operator-supplied relations.

set -euo pipefail

DATABASE="${DATABASE:-pleroma}"
REPACK_TABLES="${REPACK_TABLES:-public.activities public.objects public.users}"
MIN_TABLE_BYTES="${MIN_TABLE_BYTES:-1073741824}"
MIN_FREE_PERCENT="${MIN_FREE_PERCENT:-40}"
MAX_TRANSACTION_AGE_SECONDS="${MAX_TRANSACTION_AGE_SECONDS:-300}"
MAX_REPLICA_LAG_BYTES="${MAX_REPLICA_LAG_BYTES:-67108864}"
REQUIRE_STREAMING_STANDBY="${REQUIRE_STREAMING_STANDBY:-1}"
REPACK_JOBS="${REPACK_JOBS:-2}"
REPACK_WAIT_TIMEOUT="${REPACK_WAIT_TIMEOUT:-60}"
LOCK_FILE="${LOCK_FILE:-/run/lock/unfathomably-database-repack.lock}"
PGDATA_PATH="${PGDATA_PATH:-/var/lib/postgresql}"

log() {
    printf 'unfathomably-database-repack: %s\n' "$*"
}

fail() {
    log "refusing maintenance: $*"
    exit 1
}

skip() {
    log "skipping maintenance: $*"
    exit 0
}

if [ "$(id -u)" -ne 0 ]; then
    fail "run this command as root so PostgreSQL peer authentication is preserved"
fi

command -v pg_repack >/dev/null 2>&1 || fail "pg_repack is not installed"
command -v psql >/dev/null 2>&1 || fail "psql is not installed"
command -v flock >/dev/null 2>&1 || fail "flock is not installed"

exec 9>"$LOCK_FILE"
flock -n 9 || fail "another repack invocation is active"

psql_value() {
    sudo -u postgres psql --dbname "$DATABASE" --no-psqlrc --tuples-only \
        --no-align --set ON_ERROR_STOP=1 --command "$1"
}

if [ "$(psql_value 'select pg_is_in_recovery();')" != "f" ]; then
    skip "this node is not the writable PostgreSQL primary"
fi

sudo -u postgres psql --dbname "$DATABASE" --no-psqlrc --set ON_ERROR_STOP=1 \
    --command 'create extension if not exists pg_repack;' \
    --command 'create extension if not exists pgstattuple;' >/dev/null

oldest_transaction="$({
    psql_value \
        "select coalesce(max(extract(epoch from now() - xact_start))::bigint, 0)
         from pg_stat_activity
         where xact_start is not null and pid <> pg_backend_pid();"
} | tr -d '[:space:]')"

if [ "$oldest_transaction" -gt "$MAX_TRANSACTION_AGE_SECONDS" ]; then
    skip "oldest transaction is ${oldest_transaction}s old"
fi

active_repacks="$({
    psql_value \
        "select count(*)
         from pg_stat_activity
         where pid <> pg_backend_pid()
           and (application_name ilike '%repack%' or query ilike '%repack%');"
} | tr -d '[:space:]')"

if [ "$active_repacks" -ne 0 ]; then
    skip "another pg_repack database session is active"
fi

replica_status="$({
    psql_value \
        "select count(*) || '|' ||
                coalesce(max(pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn))::bigint, 0)
         from pg_stat_replication
         where state = 'streaming';"
} | tr -d '[:space:]')"
replica_count="${replica_status%%|*}"
replica_lag_bytes="${replica_status##*|}"

if [ "$REQUIRE_STREAMING_STANDBY" = "1" ] && [ "$replica_count" -lt 1 ]; then
    skip "no streaming standby is connected"
fi

if [ "$replica_lag_bytes" -gt "$MAX_REPLICA_LAG_BYTES" ]; then
    skip "streaming standby lag is ${replica_lag_bytes} bytes"
fi

for table in $REPACK_TABLES; do
    case "$table" in
        public.activities|public.objects|public.users)
            ;;
        *)
            fail "relation $table is not in the approved maintenance allowlist"
            ;;
    esac

    table_status="$({
        psql_value \
            "select pg_total_relation_size('$table'::regclass) || '|' ||
                    round(approx_free_percent::numeric, 2)
             from pgstattuple_approx('$table'::regclass);"
    } | tr -d '[:space:]')"
    table_bytes="${table_status%%|*}"
    free_percent="${table_status##*|}"
    free_percent_integer="${free_percent%%.*}"

    if [ "$table_bytes" -lt "$MIN_TABLE_BYTES" ]; then
        log "skip $table: ${table_bytes} bytes is below the size threshold"
        continue
    fi

    if [ "$free_percent_integer" -lt "$MIN_FREE_PERCENT" ]; then
        log "skip $table: ${free_percent}% free space is below the bloat threshold"
        continue
    fi

    filesystem_free_bytes="$(df --block-size=1 --output=avail "$PGDATA_PATH" | tail -n 1 | tr -d '[:space:]')"

    if [ "$filesystem_free_bytes" -lt "$table_bytes" ]; then
        skip "$table needs ${table_bytes} free bytes but only ${filesystem_free_bytes} are available"
    fi

    log "repacking $table (${table_bytes} bytes, ${free_percent}% reclaimable)"

    # pg_repack keeps a control transaction open while worker connections build
    # indexes. Isolate that expected maintenance behavior from the live site's
    # idle transaction timeout, and never let maintenance kill an application
    # backend while waiting for the final table swap.
    sudo -u postgres env \
        PGAPPNAME=pg_repack \
        PGOPTIONS='-c idle_in_transaction_session_timeout=0' \
        pg_repack \
        --dbname "$DATABASE" \
        --table "$table" \
        --no-order \
        --jobs "$REPACK_JOBS" \
        --wait-timeout "$REPACK_WAIT_TIMEOUT" \
        --no-kill-backend

    log "completed $table; later tables are deferred to a future run"
    exit 0
done

log "no approved relation currently needs repacking"

# end of unfathomably-database-repack.sh
