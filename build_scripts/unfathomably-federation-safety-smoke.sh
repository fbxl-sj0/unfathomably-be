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
NODE_IMAGE="${FEDERATION_SAFETY_NODE_IMAGE:-node:24-bookworm-slim}"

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

log() {
    printf '\n==> %s\n' "$*"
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

        docker run --rm \
            --network host \
            --user "$(id -u):$(id -g)" \
            -e HOME=/tmp \
            -e MIX_ENV=test \
            -e MIX_BUILD_PATH=/tmp/unfathomably-federation-safety-build \
            -e MIX_DEPS_PATH=/tmp/unfathomably-federation-safety-deps \
            -e MIX_HOME=/tmp/mix \
            -e HEX_HOME=/tmp/hex \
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
                mix deps.get >/dev/null
                mix test \
                    test/pleroma/federation_status_test.exs \
                    test/pleroma/web/mastodon_api/controllers/federation_status_controller_test.exs \
                    test/pleroma/web/mastodon_api/controllers/account_controller_test.exs \
                    test/pleroma/web/mastodon_api/controllers/source_controller_test.exs \
                    test/pleroma/web/mastodon_api/controllers/federated_group_controller_test.exs \
                    test/pleroma/web/mastodon_api/controllers/federated_target_controller_test.exs \
                    test/pleroma/web/mastodon_api/views/account_view_test.exs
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
            test/pleroma/web/mastodon_api/views/account_view_test.exs
    )
}

run_frontend_contract() {
    local work_root status=0

    if [ "$SKIP_FE" = "1" ]; then
        log "skipping frontend federation safety contract"
        return
    fi

    if [ -z "$RESOLVED_FE_ROOT" ]; then
        printf 'Could not find the Unfathomably frontend checkout. Set FE_ROOT or FEDERATION_SAFETY_SKIP_FE=1.\n' >&2
        exit 1
    fi

    log "frontend federation safety contract"

    if command -v docker >/dev/null 2>&1; then
        docker run --rm \
            --user "$(id -u):$(id -g)" \
            -e HOME=/tmp \
            -v "$RESOLVED_FE_ROOT:/source:ro" \
            "$NODE_IMAGE" \
            bash -lc '
                set -euo pipefail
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
                corepack yarn test:run \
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
        corepack yarn test:run \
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
