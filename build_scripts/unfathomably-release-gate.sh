#!/usr/bin/env bash

#
# Project: Unfathomably release tooling
# ------------------------------------------------------------
#
# File: unfathomably-release-gate.sh
#
# Purpose:
#
#   Run the full pre-release gate for Unfathomably BE and FE without
#   interactive prompts.
#
# Responsibilities:
#
#   * reject missing, duplicate, or contradictory native workflow results
#   * validate selections before building smoke images
#   * run every configured federation smoke test first
#   * distinguish custom subsets from complete required-lane coverage
#   * stop immediately and report a federation failure if a smoke test fails
#   * run backend and frontend unit tests only after federation is green
#   * reject mismatched backend and frontend release versions
#   * enforce compile, type, lint, and build warning gates
#   * check backend Hex and frontend Yarn package freshness
#   * print "ready to release" only after every gate succeeds
#
# This file intentionally does NOT contain:
#
#   * production deployment logic
#   * automatic dependency upgrades
#   * interactive recovery prompts
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/unfathomably-federation-selection.sh"
BE_ROOT="${BE_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"

if [ -n "${FE_ROOT:-}" ]; then
    RESOLVED_FE_ROOT="$FE_ROOT"
elif [ -d "$BE_ROOT/../unfathomably-fe" ]; then
    RESOLVED_FE_ROOT="$(cd "$BE_ROOT/../unfathomably-fe" && pwd)"
elif [ -d "$BE_ROOT/../../unfathomably-fe" ]; then
    RESOLVED_FE_ROOT="$(cd "$BE_ROOT/../../unfathomably-fe" && pwd)"
else
    RESOLVED_FE_ROOT=""
fi

FE_ROOT="$RESOLVED_FE_ROOT"

RELEASE_GATE_LOG_DIR="${RELEASE_GATE_LOG_DIR:-$BE_ROOT/release-gate-logs}"
RELEASE_GATE_SKIP_FEDERATION="${RELEASE_GATE_SKIP_FEDERATION:-0}"
RELEASE_GATE_SKIP_FE="${RELEASE_GATE_SKIP_FE:-0}"
RELEASE_GATE_SKIP_PACKAGE_FRESHNESS="${RELEASE_GATE_SKIP_PACKAGE_FRESHNESS:-0}"

FEDERATION_SCRIPTS_DEFAULT=(
    "build_scripts/two-instance-federation-smoke.sh"
    "build_scripts/be-fe-pleroma-smoke.sh"
    "build_scripts/unfathomably-federation-safety-smoke.sh"
    "build_scripts/unfathomably-activitypods-smoke.sh"
    "build_scripts/unfathomably-bookwyrm-smoke.sh"
    "build_scripts/unfathomably-castling-smoke.sh"
    "build_scripts/unfathomably-bonfire-valueflows-smoke.sh"
    "build_scripts/unfathomably-flohmarkt-smoke.sh"
    "build_scripts/unfathomably-forgefed-smoke.sh"
    "build_scripts/unfathomably-gancio-smoke.sh"
    "build_scripts/unfathomably-ghost-smoke.sh"
    "build_scripts/unfathomably-manyfold-smoke.sh"
    "build_scripts/unfathomably-mobilizon-smoke.sh"
    "build_scripts/unfathomably-mutual-aid-smoke.sh"
    "build_scripts/unfathomably-neodb-smoke.sh"
    "build_scripts/unfathomably-owncast-smoke.sh"
    "build_scripts/unfathomably-wanderer-smoke.sh"
    "build_scripts/unfathomably-protocol-bridges-smoke.sh"
    "build_scripts/unfathomably-lemmy-smoke.sh"
    "build_scripts/unfathomably-mbin-smoke.sh"
    "build_scripts/unfathomably-piefed-smoke.sh"
    "build_scripts/unfathomably-mastodon-smoke.sh"
    "build_scripts/unfathomably-gotosocial-smoke.sh"
    "build_scripts/unfathomably-misskey-smoke.sh"
    "build_scripts/unfathomably-iceshrimp-smoke.sh"
    "build_scripts/unfathomably-pixelfed-smoke.sh"
    "build_scripts/unfathomably-funkwhale-smoke.sh"
    "build_scripts/unfathomably-peertube-smoke.sh"
    "build_scripts/unfathomably-nodebb-smoke.sh"
    "build_scripts/unfathomably-discourse-smoke.sh"
    "build_scripts/unfathomably-hubzilla-smoke.sh"
    "build_scripts/unfathomably-friendica-smoke.sh"
    "build_scripts/unfathomably-vervis-smoke.sh"
    "build_scripts/unfathomably-wide-federation-smoke.sh"
)

log() {
    printf '\n==> %s\n' "$*"
}

run_logged() {
    local name="$1"
    shift

    local logfile="$RELEASE_GATE_LOG_DIR/$name.log"

    log "$name"
    {
        printf 'Command:'
        printf ' %q' "$@"
        printf '\n\n'
        "$@"
    } 2>&1 | tee "$logfile"
}

fail_federation() {
    local script="$1"
    local status="$2"

    printf '\nFEDERATION FAILURE: %s exited with status %s\n' "$script" "$status" >&2
    printf 'See logs in %s\n' "$RELEASE_GATE_LOG_DIR" >&2
    exit "$status"
}

require_frontend_root() {
    if [ -z "$FE_ROOT" ]; then
        printf '\nFrontend checkout was not found. Set FE_ROOT or RELEASE_GATE_SKIP_FE=1.\n' >&2
        exit 1
    fi
}

run_version_alignment_gate() {
    local backend_version frontend_version

    backend_version="$(
        awk -F'"' '/version: version\("[0-9]/{ print $2; exit }' "$BE_ROOT/mix.exs"
    )"

    if [ -z "$backend_version" ]; then
        printf '\nCould not determine the backend version from %s/mix.exs.\n' "$BE_ROOT" >&2
        exit 1
    fi

    if [ "$RELEASE_GATE_SKIP_FE" = "1" ]; then
        log "backend release version: $backend_version (frontend skipped)"
        return
    fi

    require_frontend_root

    if ! command -v node >/dev/null 2>&1; then
        printf '\nNode.js is required to read the frontend release version.\n' >&2
        exit 1
    fi

    frontend_version="$(
        node -e 'process.stdout.write(require(process.argv[1]).version || "")' \
            "$FE_ROOT/package.json"
    )"

    if [ -z "$frontend_version" ]; then
        printf '\nCould not determine the frontend version from %s/package.json.\n' "$FE_ROOT" >&2
        exit 1
    fi

    if [ "$backend_version" != "$frontend_version" ]; then
        printf '\nRelease version mismatch: BE=%s FE=%s\n' \
            "$backend_version" "$frontend_version" >&2
        exit 1
    fi

    log "aligned BE and FE release version: $backend_version"
}

parse_federation_scripts() {
    local line
    local entries=()
    FEDERATION_SCRIPTS=()

    if [ -n "${RELEASE_GATE_FEDERATION_SCRIPTS:-}" ]; then
        # Read words without pathname expansion, preserving multiline lists.
        # A glob must not silently turn a scoped request into another matrix.
        while IFS= read -r line; do
            read -r -a entries <<< "$line"
            FEDERATION_SCRIPTS+=("${entries[@]}")
        done <<< "$RELEASE_GATE_FEDERATION_SCRIPTS"
    else
        FEDERATION_SCRIPTS=("${FEDERATION_SCRIPTS_DEFAULT[@]}")
    fi
}

validate_federation_selection() {
    local setting script earlier required found
    local selected_paths=()
    FEDERATION_SELECTION_COMPLETE=0

    for setting in RELEASE_GATE_SKIP_FEDERATION RELEASE_GATE_SKIP_FE RELEASE_GATE_SKIP_PACKAGE_FRESHNESS; do
        case "${!setting}" in
            0|1) ;;
            *)
                printf '%s must be 0 or 1.\n' "$setting" >&2
                exit 64
                ;;
        esac
    done

    if [ "$RELEASE_GATE_SKIP_FEDERATION" = "1" ]; then
        return
    fi

    parse_federation_scripts

    # Bound declarations before any image build. This is ample for the
    # established lanes and future peer harnesses, not a concurrency limit.
    if [ "${#FEDERATION_SCRIPTS[@]}" -eq 0 ] || [ "${#FEDERATION_SCRIPTS[@]}" -gt 128 ]; then
        printf 'Federation selection must contain 1 to 128 scripts.\n' >&2
        exit 64
    fi

    for script in "${FEDERATION_SCRIPTS[@]}"; do
        case "$script" in
            /*|..|../*|*/../*|*/..|*\*)
                printf 'Federation scripts must stay within the backend checkout: %s\n' "$script" >&2
                exit 64
                ;;
        esac

        if [ ! -f "$BE_ROOT/$script" ]; then
            printf 'FEDERATION FAILURE: missing federation script %s\n' "$BE_ROOT/$script" >&2
            exit 64
        fi

        for earlier in "${selected_paths[@]}"; do
            # -ef compares the actual file, so ./ aliases cannot repeat work.
            if [ "$BE_ROOT/$script" -ef "$earlier" ]; then
                printf 'Federation selection repeats script %s.\n' "$script" >&2
                exit 64
            fi
        done
        selected_paths+=("$BE_ROOT/$script")
    done

    FEDERATION_SELECTION_COMPLETE=1
    for required in "${FEDERATION_SCRIPTS_DEFAULT[@]}"; do
        found=0
        for script in "${selected_paths[@]}"; do
            if [ "$script" -ef "$BE_ROOT/$required" ]; then
                found=1
                break
            fi
        done
        if [ "$found" = "0" ]; then
            FEDERATION_SELECTION_COMPLETE=0
        fi
    done
}

run_federation_gate() {
    if [ "$RELEASE_GATE_SKIP_FEDERATION" = "1" ]; then
        log "skipping federation gate"
        return
    fi

    run_logged \
        "native-workflow-contract-audit" \
        bash "$BE_ROOT/build_scripts/unfathomably-native-workflow-contract-audit.sh"

    run_logged \
        "federation-smoke-image" \
        bash "$BE_ROOT/build_scripts/unfathomably-smoke-image.sh"

    for script in "${FEDERATION_SCRIPTS[@]}"; do
        local script_path="$BE_ROOT/$script"
        local script_name logfile

        script_name="$(basename "$script" .sh)"

        if [ ! -f "$script_path" ]; then
            printf '\nFEDERATION FAILURE: missing federation script %s\n' "$script_path" >&2
            exit 1
        fi

        set +e
        run_logged "federation-$script_name" bash "$script_path"
        local status=$?
        set -e

        if [ "$status" -ne 0 ]; then
            fail_federation "$script" "$status"
        fi

        # Resolve the selected file by identity, as for complete selections.
        # Paths with a leading ./ still select the release-required Bonfire lane.
        if [ "$script_path" -ef "$BE_ROOT/build_scripts/unfathomably-bonfire-valueflows-smoke.sh" ]; then
            logfile="$RELEASE_GATE_LOG_DIR/federation-$script_name.log"
            if ! unfathomably_bonfire_stock_provenance "$logfile"; then
                fail_federation "$script" 1
            fi
        fi
    done
}

run_backend_unit_gate() {
    log "backend unit tests"

    (
        cd "$BE_ROOT"
        MIX_ENV=test mix test
    )
}

run_frontend_unit_gate() {
    if [ "$RELEASE_GATE_SKIP_FE" = "1" ]; then
        log "skipping frontend unit tests"
        return
    fi

    log "frontend unit tests"

    (
        require_frontend_root
        cd "$FE_ROOT"
        corepack yarn test:run
    )
}

run_compile_warning_gate() {
    log "backend compile warnings"

    (
        cd "$BE_ROOT"
        MIX_ENV=test WARNINGS_AS_ERRORS=1 mix compile --force
    )

    if [ "$RELEASE_GATE_SKIP_FE" = "1" ]; then
        log "skipping frontend compile warning gate"
        return
    fi

    log "frontend lint/type/build warnings"

    (
        require_frontend_root
        cd "$FE_ROOT"
        corepack yarn lint
        corepack yarn check
        corepack yarn build
    )
}

run_package_freshness_gate() {
    if [ "$RELEASE_GATE_SKIP_PACKAGE_FRESHNESS" = "1" ]; then
        log "skipping package freshness gate"
        return
    fi

    log "backend package freshness"

    (
        cd "$BE_ROOT"
        mix hex.outdated --all --within-requirements
    )

    if [ "$RELEASE_GATE_SKIP_FE" = "1" ]; then
        log "skipping frontend package freshness"
        return
    fi

    log "frontend package freshness"

    (
        require_frontend_root
        cd "$FE_ROOT"
        corepack yarn npm outdated --recursive
    )
}

main() {
    validate_federation_selection
    mkdir -p "$RELEASE_GATE_LOG_DIR"

    log "release gate logs: $RELEASE_GATE_LOG_DIR"

    run_version_alignment_gate
    run_federation_gate
    run_backend_unit_gate
    run_frontend_unit_gate
    run_compile_warning_gate
    run_package_freshness_gate

    if [ "$FEDERATION_SELECTION_COMPLETE" != "1" ] ||
       [ "$RELEASE_GATE_SKIP_FEDERATION" != "0" ] ||
       [ "$RELEASE_GATE_SKIP_FE" != "0" ] ||
       [ "$RELEASE_GATE_SKIP_PACKAGE_FRESHNESS" != "0" ]; then
        printf '\nScoped checks passed; release qualification is incomplete.\n' >&2
        exit 2
    fi

    printf '\nready to release\n'
}

main "$@"

# end of unfathomably-release-gate.sh
