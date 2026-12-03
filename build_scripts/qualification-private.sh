#!/usr/bin/env bash
# Project: Unfathomably private qualification
# File: qualification-private.sh
# Purpose: Reuse an existing isolated QA installation, never production storage.
# Responsibilities: Namespace/DB guards, bounded output and independent teardown.
# Does not copy dependencies/builds, back up production or publish account content.

set -Eeuo pipefail
[[ ${BASH_VERSINFO[0]} -ge 5 ]]
# Guard failures must identify their boundary without logging commands, paths
# supplied by callers or environment values that could contain credentials.
trap 'status=$?; printf "private qualification failed: line=%s status=%s\n" "$LINENO" "$status" >&2' ERR

# Reports contain fixed phase names and actual exit/timing measurements.
# The parent measures source identity, database state and namespace survivors;
# it never copies expected postconditions into an intentional-refusal receipt.
write_phase_report() {
    local namespace process current phase begin end code comma= unchanged=false owned=0 index=0
    local -a phases=(source-pins database-start compile guarded-tests source-after)
    local -A begins=() ends=() codes=()
    [[ $SCOPE != unit ]] || phases=(source-pins selected-files format-preflight database-start compile guarded-tests source-after)
    [[ -f $RESULTS/network-namespace.txt && -f $RESULTS/phase-timings.tsv ]] || return 1
    IFS= read -r namespace <"$RESULTS/network-namespace.txt" || return 1
    [[ $namespace =~ ^net:\[[0-9]+\]$ && $namespace != "$PARENT_NAMESPACE" ]] || return 1
    while IFS=$'\t' read -r phase begin end code; do
        case $phase in
            schema|phase) continue ;;
            source-pins|selected-files|format-preflight|database-start|compile|guarded-tests|source-after) ;;
            *) return 1 ;;
        esac
        [[ $phase == ${phases[$index]-} ]] || return 1
        [[ $begin =~ ^[0-9]+$ && $end =~ ^[0-9]+$ && $code =~ ^[0-9]+$ ]] || return 1
        [[ $code -le 255 && ${codes[$phase]+present} != present ]] || return 1
        begins[$phase]=$begin; ends[$phase]=$end; codes[$phase]=$code
        index=$((index + 1))
    done <"$RESULTS/phase-timings.tsv"
    if (cd "$SOURCE" && sha256sum -c "$FOUNDATION") >"$RESULTS/final-source-guards.log" 2>&1; then
        unchanged=true
    fi
    for process in /proc/[0-9]*/ns/net; do
        current=$(readlink "$process" 2>/dev/null) || continue
        if [[ $current == "$namespace" ]]; then owned=$((owned + 1)); fi
    done
    {
        printf '{"schema":1,"phases":['
        for phase in "${phases[@]}"; do
            printf '%s{"id":"%s","status":' "$comma" "$phase"
            if [[ ${codes[$phase]+present} == present ]]; then
                if [[ ${codes[$phase]} == 0 ]]; then printf '"passed"'; else printf '"failed"'; fi
                printf ',"code":%s,"startedAt":%s,"finishedAt":%s}' "${codes[$phase]}" "${begins[$phase]}" "${ends[$phase]}"
            else
                printf '"not_run"}'
            fi
            comma=,
        done
        printf '],"postconditions":{"sourceUnchanged":%s,"databaseStopped":true,"ownedProcesses":%s}}\n' "$unchanged" "$owned"
    } >"$RESULTS/phases.json"
}

if [[ $# != 5 ]]; then
    printf 'usage: qualification-private.sh QA_ROOT OWNED_SHA256 SOURCE_DIGEST RUN_ID ha|unit\n' >&2
    exit 2
fi

QA=$(realpath -- "$1")
FOUNDATION=$(realpath -- "$2")
DIGEST=$3
RUN_ID=$4
SCOPE=$5
PG=/usr/lib/postgresql/18/bin
SOURCE=$QA/source
RESULTS=$QA/qualification-$RUN_ID

[[ $(id -u) == 0 && $(hostname) == social-b ]]
[[ -x $PG/pg_ctl ]]
[[ $QA == /var/tmp/unfathomably-native-qa-* && $FOUNDATION == "$QA/"* ]]
[[ $DIGEST =~ ^[a-f0-9]{64}$ && $RUN_ID =~ ^[a-z0-9-]{1,64}$ ]]
[[ $SCOPE == ha || $SCOPE == unit ]]
[[ $(realpath -- "$SOURCE") == "$SOURCE" && -d $SOURCE/deps && -d $SOURCE/_build ]]
[[ $(df -Pk "$QA" | awk 'NR == 2 { print $4 }') -gt 5242880 ]]

if [[ ${UNFATHOMABLY_PRIVATE_INSIDE:-0} != 1 ]]; then
    # One source/dependency/build/database installation is shared by all runs.
    # Refuse concurrent launchers rather than racing a compile or QA teardown.
    [[ ! -L $QA/qualification.lock ]]
    exec 9>"$QA/qualification.lock"
    flock -n 9 || { printf 'private qualification is already active\n' >&2; exit 16; }
    [[ ! -e $RESULTS ]]
    if runuser -u postgres -- "$PG/pg_ctl" -D "$QA/pg/data" status >&2; then
        exit 12
    else
        postgres_status=$?
        [[ $postgres_status == 3 ]] || exit "$postgres_status"
    fi
    mkdir -m 0750 -- "$RESULTS"
    chown pleroma:pleroma "$RESULTS"
    PARENT_NAMESPACE=$(readlink /proc/self/ns/net)
    export PARENT_NAMESPACE
    set +e
    timeout --kill-after=10 900 unshare --net -- env UNFATHOMABLY_PRIVATE_INSIDE=1 bash "$0" "$@" >&2
    status=$?
    set -e
    printf '%s\n' "$status" >"$RESULTS/exit-status"
    if runuser -u postgres -- "$PG/pg_ctl" -D "$QA/pg/data" status >"$RESULTS/postgres-independent.log" 2>&1; then
        printf 'private PostgreSQL survived qualification teardown\n' >&2
        runuser -u postgres -- "$PG/pg_ctl" -D "$QA/pg/data" -m fast -w stop >&2
        exit 13
    else
        postgres_status=$?
        [[ $postgres_status == 3 ]] || exit "$postgres_status"
    fi
    printf 'stopped\n' >"$RESULTS/postgres-stopped.txt"
    write_phase_report || { printf 'private phase evidence could not be measured\n' >&2; exit 17; }
    if [[ -f $RESULTS/tests.json ]]; then cat -- "$RESULTS/tests.json"; fi
    exit "$status"
fi

[[ $(readlink /proc/self/ns/net) != "$PARENT_NAMESPACE" ]]
readlink /proc/self/ns/net >"$RESULTS/network-namespace.txt"
ip link set lo up
cd "$SOURCE"
TOOL_PATH=/var/lib/pleroma/.asdf/shims:/var/lib/pleroma/.asdf/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
private_cmd() {
    runuser -u pleroma -- env -u ERL_AFLAGS -u ELIXIR_ERL_OPTIONS \
        HOME=/var/lib/pleroma MIX_ENV=test DB_HOST=127.0.0.1 DB_PORT=55432 \
        ERL_FLAGS='+S 2:2 +SDcpu 1 +SDio 1' \
        ERL_EPMD_PORT=45391 ERL_EPMD_ADDRESS=127.0.0.1 \
        UNFATHOMABLY_QUALIFICATION_ROOT="$QA" \
        UNFATHOMABLY_QUALIFICATION_MARKER="$RESULTS/marker.json" \
        UNFATHOMABLY_QUALIFICATION_REPORT="$RESULTS/tests.json" \
        UNFATHOMABLY_QUALIFICATION_SCOPE="$SCOPE" \
        UNFATHOMABLY_QUALIFICATION_SOURCE_DIGEST="$DIGEST" \
        PARENT_NAMESPACE="$PARENT_NAMESPACE" \
        PATH="$TOOL_PATH" \
        "$@"
}

mix_cmd() { private_cmd /var/lib/pleroma/.asdf/shims/mix "$@"; }
dependency_cmd() { private_cmd bash "$SOURCE/build_scripts/qualification-dependency-witness.sh" "$1" "$SOURCE" "${@:2}"; }

# Initialize the guard from the actual loaded private configuration, without
# starting Pleroma or invoking Mix's database-reset/test aliases.
# Bash 5 provides microsecond wall-clock samples without spawning timer helpers.
# Timings diagnose startup work; case inventories and source receipts prove tests.
printf 'schema\t1\nphase\tstarted_us\tfinished_us\texit_status\n' >"$RESULTS/phase-timings.tsv"
record_cmd() {
    local phase=$1 status begin end
    shift
    begin=${EPOCHREALTIME/./}
    if "$@"; then status=0; else status=$?; fi
    end=${EPOCHREALTIME/./}
    printf '%s\t%s\t%s\t%s\n' "$phase" "$begin" "$end" "$status" >>"$RESULTS/phase-timings.tsv"
    return "$status"
}

phase_cmd() {
    local phase=$1 status begin end
    shift
    begin=${EPOCHREALTIME/./}
    if mix_cmd "$@" 2>&1 | tail -c 2097152 >&2; then
        status=0
    else
        status=$?
    fi
    end=${EPOCHREALTIME/./}
    printf '%s\t%s\t%s\t%s\n' "$phase" "$begin" "$end" "$status" >>"$RESULTS/phase-timings.tsv"
    return "$status"
}

started=0
epmd_started=0
finish() {
    status=$?
    trap - EXIT
    if [[ $started == 1 ]]; then
        runuser -u postgres -- "$PG/pg_ctl" -D "$QA/pg/data" -m fast -w stop >"$RESULTS/postgres-stop.log" 2>&1 || status=14
    fi
    if [[ $epmd_started == 1 ]]; then
        runuser -u pleroma -- env ERL_EPMD_PORT=45391 PATH="$TOOL_PATH" epmd -kill >"$RESULTS/epmd-stop.log" 2>&1 || status=15
    fi
    if [[ $started == 1 ]]; then
        tail -c 65536 "$QA/pg/qualification.log" >"$RESULTS/postgres-tail.log" 2>/dev/null || true
    else
        printf 'not-started\n' >"$RESULTS/postgres-not-started.txt"
    fi
    exit "$status"
}
trap finish EXIT
record_cmd source-pins sha256sum -c "$FOUNDATION" >"$RESULTS/source-guards.log"
# Reject malformed selected tests before starting PostgreSQL or EPMD. The
# built-in JSON selector emits owned literal paths, not shell code or globbing.
if [[ $SCOPE == unit ]]; then
    record_cmd selected-files private_cmd /var/lib/pleroma/.asdf/shims/elixir \
        -r "$SOURCE/build_scripts/qualification-files.ex" \
        -e 'Pleroma.Qualification.Files.emit(System.argv())' \
        -- "$SOURCE" "$FOUNDATION" >"$RESULTS/selected-files.nul"
    mapfile -d '' -t SELECTED_FILES <"$RESULTS/selected-files.nul"
    [[ ${#SELECTED_FILES[@]} -gt 0 ]]
    if phase_cmd format-preflight format --check-formatted --dry-run --force --no-compile "${SELECTED_FILES[@]}"; then
        preflight_status=0
    else
        preflight_status=$?
    fi
    sha256sum -c "$FOUNDATION" >"$RESULTS/preflight-source-guards-after.log"
    [[ $preflight_status == 0 ]] || exit "$preflight_status"
fi

# Keep one bounded private server log, not another production backup.
: >"$QA/pg/qualification.log"
chown postgres:postgres "$QA/pg/qualification.log"
chmod 0600 "$QA/pg/qualification.log"
started=1
record_cmd database-start runuser -u postgres -- "$PG/pg_ctl" -D "$QA/pg/data" -l "$QA/pg/qualification.log" -o '-h 127.0.0.1 -p 55432' -w start >&2
# A separate EPMD discovery port is confined to this network namespace.
runuser -u pleroma -- env ERL_EPMD_PORT=45391 ERL_EPMD_ADDRESS=127.0.0.1 PATH="$TOOL_PATH" epmd -daemon
epmd_started=1


# The witness covers dependency sources, built artifacts, selected toolchain and
# compiler environment. It is not a test receipt or a substitute for release
# dependency/security qualification. Release gates must force a fresh full check.
[[ ${UNFATHOMABLY_QUALIFICATION_FORCE_DEPS:-0} =~ ^[01]$ ]]
DEPENDENCY_OPTIONS=()
DEPENDENCY_KEY=
if [[ ${UNFATHOMABLY_QUALIFICATION_FORCE_DEPS:-0} == 1 ]]; then
    printf 'full\tforced\n' >"$RESULTS/dependency-reuse.tsv"
elif DEPENDENCY_KEY=$(dependency_cmd check 2>"$RESULTS/dependency-check.log"); then
    [[ $DEPENDENCY_KEY =~ ^[a-f0-9]{64}$ ]]
    DEPENDENCY_OPTIONS=(--no-deps-check)
    printf 'reuse\tverified\n' >"$RESULTS/dependency-reuse.tsv"
else
    dependency_status=$?
    [[ $dependency_status == 10 ]] || exit "$dependency_status"
    printf 'full\tmissing-stale-or-changed\n' >"$RESULTS/dependency-reuse.tsv"
fi
# Invalidate before either compile. A crash or failed rebuild cannot leave a
# previous witness usable; the warm path also compares its identity afterward.
dependency_cmd invalidate
phase_cmd compile compile --warnings-as-errors --no-all-warnings "${DEPENDENCY_OPTIONS[@]}"
dependency_cmd seal "$DEPENDENCY_KEY" >"$RESULTS/dependency-sealed.sha256"
# Require the marker in the test VM before ExUnit can start the application.
# Strict compilation already succeeded, so do not compile or boot Mix again.
phase_cmd guarded-tests run --no-start --no-compile --no-deps-check --require "$SOURCE/build_scripts/qualification-marker.exs" "$SOURCE/build_scripts/qualification-exunit.exs"
record_cmd source-after sha256sum -c "$FOUNDATION" >"$RESULTS/source-guards-after.log"

# end of qualification-private.sh
