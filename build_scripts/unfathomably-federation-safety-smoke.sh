#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-federation-safety-smoke.sh
#
# Purpose:
#
#   Run the shared federation-safety contract before the expensive per-platform
#   local peer matrix.
#
# Responsibilities:
#
#   * prove local defederation policy is visible through the API
#   * prove account and source follows stop with a clear policy reason
#   * prove local group bans expose blocked relationship state
#   * prove the frontend renders disabled blocked/federation controls
#
# This file intentionally does NOT contain:
#
#   * Docker peer setup
#   * production deployment logic
#   * broad backend or frontend unit-test coverage
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BE_ROOT="${BE_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
BE_IMAGE="${FEDERATION_SAFETY_BE_IMAGE:-}"
NODE_IMAGE="${FEDERATION_SAFETY_NODE_IMAGE:-node:26.12.1-bookworm-slim}"

if [ -n "${FE_ROOT:-}" ]; then
    RESOLVED_FE_ROOT="$FE_ROOT"
elif [ -d "$BE_ROOT/../unfathomably-fe" ]; then
    RESOLVED_FE_ROOT="$(cd "$BE_ROOT/../unfathomably-fe" && pwd)"
elif [ -d "$BE_ROOT/../../unfathomably-fe" ]; then
    RESOLVED_FE_ROOT="$(cd "$BE_ROOT/../../unfathomably-fe" && pwd)"
else
    RESOLVED_FE_ROOT=""
fi

SKIP_FE="${FEDERATION_SAFETY_SKIP_FE:-0}"
SKIP_BE="${FEDERATION_SAFETY_SKIP_BE:-0}"
SAFETY_DB_IMAGE="${FEDERATION_SAFETY_POSTGRES_IMAGE:-postgres:15-alpine}"
SAFETY_CACHE_ROOT="${FEDERATION_SAFETY_CACHE_ROOT:-}"
SAFETY_DB_CONTAINER=""
SAFETY_DB_PORT=""

cleanup_safety_database() {
    if [ -n "$SAFETY_DB_CONTAINER" ]; then
        docker rm -f -v "$SAFETY_DB_CONTAINER" >/dev/null 2>&1 || true
        SAFETY_DB_CONTAINER=""
    fi
}

trap cleanup_safety_database EXIT INT TERM

log() {
    printf '\n==> %s\n' "$*"
}

start_safety_database() {
    SAFETY_DB_CONTAINER="unfathomably-federation-safety-db-$$"

    docker run -d --rm \
        --name "$SAFETY_DB_CONTAINER" \
        --publish 127.0.0.1::5432 \
        -e POSTGRES_PASSWORD=postgres \
        "$SAFETY_DB_IMAGE" >/dev/null

    SAFETY_DB_PORT="$(docker port "$SAFETY_DB_CONTAINER" 5432/tcp | awk -F: 'NR == 1 { print $NF }')"

    if [[ ! "$SAFETY_DB_PORT" =~ ^[0-9]+$ ]]; then
        printf 'Could not determine the isolated safety database port.\n' >&2
        exit 1
    fi

    # PostgreSQL initialization is bounded to one minute before failing cleanly.
    for _ in $(seq 1 60); do
        if docker exec "$SAFETY_DB_CONTAINER" pg_isready -U postgres -d postgres >/dev/null 2>&1; then
            return 0
        fi

        sleep 1
    done

    docker logs "$SAFETY_DB_CONTAINER" >&2 || true
    printf 'The isolated federation safety database did not become ready.\n' >&2
    exit 1
}

run_backend_contract() {
    if [ "$SKIP_BE" = "1" ]; then
        log "skipping backend federation safety contract"
        return
    fi

    log "backend federation safety contract"

    if [ -n "$BE_IMAGE" ]; then
        if ! command -v docker >/dev/null 2>&1; then
            printf 'Docker is required for FEDERATION_SAFETY_BE_IMAGE=%s.\n' "$BE_IMAGE" >&2
            exit 1
        fi

        if ! docker image inspect "$BE_IMAGE" >/dev/null 2>&1; then
            printf 'Federation safety backend image is unavailable: %s\n' "$BE_IMAGE" >&2
            exit 1
        fi

        local safety_build_path=/tmp/unfathomably-federation-safety-build
        local safety_deps_path=/tmp/unfathomably-federation-safety-deps
        local safety_mix_home=/tmp/mix
        local safety_hex_home=/tmp/hex
        local -a safety_cache_mount=()

        if [ -n "$SAFETY_CACHE_ROOT" ]; then
            case "$SAFETY_CACHE_ROOT" in
                /*) ;;
                *)
                    printf 'FEDERATION_SAFETY_CACHE_ROOT must be an absolute path.\n' >&2
                    exit 1
                    ;;
            esac

            mkdir -p "$SAFETY_CACHE_ROOT"
            SAFETY_CACHE_ROOT="$(cd "$SAFETY_CACHE_ROOT" && pwd -P)"

            if [ "$SAFETY_CACHE_ROOT" = "/" ]; then
                printf 'FEDERATION_SAFETY_CACHE_ROOT cannot be the filesystem root.\n' >&2
                exit 1
            fi

            case "$SAFETY_CACHE_ROOT/" in
                "$BE_ROOT/"*)
                    printf 'Federation safety cache must be outside the backend source tree.\n' >&2
                    exit 1
                    ;;
            esac

            mkdir -p \
                "$SAFETY_CACHE_ROOT/build" \
                "$SAFETY_CACHE_ROOT/deps" \
                "$SAFETY_CACHE_ROOT/mix" \
                "$SAFETY_CACHE_ROOT/hex"

            safety_build_path=/cache/build
            safety_deps_path=/cache/deps
            safety_mix_home=/cache/mix
            safety_hex_home=/cache/hex
            safety_cache_mount=(-v "$SAFETY_CACHE_ROOT:/cache:rw")
            log "using caller-scoped federation safety cache at $SAFETY_CACHE_ROOT"
        fi

        start_safety_database

        docker run --rm \
            --network host \
            --user "$(id -u):$(id -g)" \
            -e HOME=/tmp \
            -e MIX_ENV=test \
            -e "MIX_BUILD_PATH=$safety_build_path" \
            -e "MIX_DEPS_PATH=$safety_deps_path" \
            -e "MIX_HOME=$safety_mix_home" \
            -e "HEX_HOME=$safety_hex_home" \
            -e DB_HOST=127.0.0.1 \
            -e "DB_PORT=$SAFETY_DB_PORT" \
            "${safety_cache_mount[@]}" \
            -v "$BE_ROOT:/source:ro" \
            "$BE_IMAGE" \
            bash -lc '
                set -euo pipefail

                #
                # Peer adapters may compile the mounted checkout as root.  A
                # Private build and dependency paths prevent this non-root
                # safety lane from sharing normal mutable artifacts. Path
                # dependencies under vendor still write generated ebin files
                # beside their source, so compile a writable copy rather than
                # granting the test container write access to the checkout.
                #
                source_root=/tmp/unfathomably-federation-safety-source
                mkdir -p "$source_root"
                tar \
                    --exclude=./.git \
                    --exclude=./_build \
                    --exclude=./deps \
                    -C /source \
                    -cf - . | tar -C "$source_root" -xf -
                cd "$source_root"

                mix local.hex --force >/dev/null
                mix local.rebar --force >/dev/null
                mix deps.get
                mix test \
                    test/pleroma/federation_status_test.exs \
                    test/pleroma/web/mastodon_api/controllers/federation_status_controller_test.exs \
                    test/pleroma/web/mastodon_api/controllers/account_controller_test.exs \
                    test/pleroma/web/mastodon_api/controllers/source_controller_test.exs \
                    test/pleroma/web/mastodon_api/controllers/federated_group_controller_test.exs \
                    test/pleroma/web/mastodon_api/controllers/federated_target_controller_test.exs \
                    test/pleroma/web/mastodon_api/views/account_view_test.exs \
                    test/pleroma/web/mastodon_api/controllers/native_object_delete_resolver_test.exs
            '
        return
    fi

    (
        cd "$BE_ROOT"
        MIX_ENV=test mix test \
            test/pleroma/federation_status_test.exs \
            test/pleroma/web/mastodon_api/controllers/federation_status_controller_test.exs \
            test/pleroma/web/mastodon_api/controllers/account_controller_test.exs \
            test/pleroma/web/mastodon_api/controllers/source_controller_test.exs \
            test/pleroma/web/mastodon_api/controllers/federated_group_controller_test.exs \
            test/pleroma/web/mastodon_api/controllers/federated_target_controller_test.exs \
            test/pleroma/web/mastodon_api/views/account_view_test.exs \
            test/pleroma/web/mastodon_api/controllers/native_object_delete_resolver_test.exs
    )
}

run_frontend_contract() {
    local work_root status=0
    local corepack_version="${UNFATHOMABLY_SMOKE_COREPACK_VERSION:-0.35.0}"

    if [ "$SKIP_FE" = "1" ]; then
        log "skipping frontend federation safety contract"
        return
    fi

    if [ -z "$RESOLVED_FE_ROOT" ]; then
        printf 'Could not find the Unfathomably frontend checkout. Set FE_ROOT or FEDERATION_SAFETY_SKIP_FE=1.\n' >&2
        exit 1
    fi

    if [[ ! "$corepack_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        printf 'Federation safety Corepack version must be a pinned semantic version.\n' >&2
        exit 1
    fi

    log "frontend federation safety contract"

    if command -v docker >/dev/null 2>&1; then
        docker run --rm \
            --user "$(id -u):$(id -g)" \
            -e HOME=/tmp \
            -e "COREPACK_VERSION=$corepack_version" \
            -v "$RESOLVED_FE_ROOT:/source:ro" \
            "$NODE_IMAGE" \
            bash -lc '
                set -euo pipefail
                npm install --global "corepack@$COREPACK_VERSION" >/dev/null
                corepack enable >/dev/null
                work_root=/tmp/unfathomably-federation-safety-fe
                mkdir -p "$work_root"
                tar \
                    --exclude=./node_modules \
                    --exclude=./dist \
                    --exclude=./coverage \
                    --exclude=./.yarn/cache \
                    --exclude=./.yarn/berry \
                    --exclude=./.yarn/install-state.gz \
                    -C /source \
                    -cf - . | tar -C "$work_root" -xf -
                cd "$work_root"
                corepack yarn install --immutable
                corepack yarn exec vitest run \
                    src/features/group/components/group-action-button.test.tsx \
                    src/features/sources/index.test.tsx
            '
        return
    fi

    work_root="$(mktemp -d)"
    tar \
        --exclude=./node_modules \
        --exclude=./dist \
        --exclude=./coverage \
        --exclude=./.yarn/cache \
        --exclude=./.yarn/berry \
        --exclude=./.yarn/install-state.gz \
        -C "$RESOLVED_FE_ROOT" \
        -cf - . | tar -C "$work_root" -xf -

    (
        cd "$work_root"
        corepack yarn install --immutable
        corepack yarn exec vitest run \
            src/features/group/components/group-action-button.test.tsx \
            src/features/sources/index.test.tsx
    ) || status=$?

    rm -rf -- "$work_root"
    return "$status"
}

run_backend_contract
run_frontend_contract

cat <<'EOF'

federation safety smoke passed

Covered:
  * supported: known local defederation policy is visible through the federation status API
  * supported: blocked account and source follows return a concrete federation-policy reason
  * supported: local group bans expose blocked_by, can_follow, can_post, and a moderation message
  * supported: local group bans federate an ActivityPub Block to the affected remote actor
  * supported: frontend group and feed controls render blocked and defederated relationships as disabled with an explanation
EOF

# end of build_scripts/unfathomably-federation-safety-smoke.sh
