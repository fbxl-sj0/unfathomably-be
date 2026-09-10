#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-native-workflow-browser.sh
#
# Purpose:
#
#   Provide reusable frontend build, gateway, and Playwright helpers for stock
#   peer adapters that prove a specialized workflow through the real UI.
#
# Responsibilities:
#
#   * build the current sibling unfathomably-fe source in disposable storage
#   * serve that build on the adapter's isolated Docker network
#   * proxy API and WebSocket traffic to the disposable Unfathomably backend
#   * run a peer-specific browser driver in the pinned Playwright image
#   * expose the shared ordinary-user workflow contract to browser drivers
#
# This file intentionally does NOT contain:
#
#   * platform-specific assertions
#   * production deployment logic
#   * public network credentials
#   * substitutes for authoritative state checks in the stock peer
#

native_workflow_prepare_frontend() {
    local fe_root="$1"
    local build_root="$2"
    local dist_dir="$3"
    local node_image="${4:-node:24-bookworm-slim}"
    local source_dir="$build_root/source"
    local build_status=0
    local host_owner

    host_owner="$(id -u):$(id -g)"

    if [ ! -f "$fe_root/package.json" ] || [ ! -f "$fe_root/yarn.lock" ]; then
        printf 'Native workflow browser could not find unfathomably-fe at %s\n' "$fe_root" >&2
        return 1
    fi

    if [ -e "$source_dir" ] || [ -e "$dist_dir" ]; then
        printf 'Native workflow frontend output already exists under %s\n' "$build_root" >&2
        return 1
    fi

    mkdir -p "$source_dir" "$dist_dir"

    # A developer checkout may already contain a complete node_modules tree and
    # multi-gigabyte Yarn caches. The isolated build installs from yarn.lock,
    # so copying generated dependencies wastes tmpfs and can prevent later
    # browser gates from running. Keep checked-in Yarn releases and plugins,
    # but exclude reproducible local output.
    tar \
        --exclude='./node_modules' \
        --exclude='./dist' \
        --exclude='./coverage' \
        --exclude='./.yarn/cache' \
        --exclude='./.yarn/berry' \
        --exclude='./.yarn/install-state.gz' \
        -C "$fe_root" \
        -cf - . | tar -C "$source_dir" -xf -

    docker run --rm \
        -v "$source_dir:/workspace" \
        -v "$dist_dir:/output" \
        -w /workspace \
        "$node_image" \
        bash -lc 'set -euo pipefail; corepack yarn install --immutable; corepack yarn build; cp -a dist/. /output/' || build_status=$?

    # The copied source is disposable and the browser uses only dist. Remove
    # reproducible package state inside a root container before restoring host
    # ownership. This keeps a failed matrix lane from pinning several gigabytes
    # of node_modules and Yarn cache on the bounded /tmp filesystem.
    docker run --rm \
        -v "$source_dir:/source" \
        alpine:3.23 \
        rm -rf \
        /source/node_modules \
        /source/.yarn/cache \
        /source/.yarn/berry \
        /source/.yarn/install-state.gz

    # Rootful Docker writes dependency caches and build output as root. Restore
    # ownership even after a failed build so the adapter's host-side trap can
    # remove its exact disposable work directory without hiding the real error
    # behind thousands of cleanup diagnostics.
    docker run --rm \
        -v "$source_dir:/source" \
        -v "$dist_dir:/dist" \
        alpine:3.23 \
        chown -R "$host_owner" /source /dist

    return "$build_status"
}

native_workflow_write_gateway() {
    local config_path="$1"
    local backend_proxy_container="$2"
    local backend_host="$3"
    local backend_scheme="${4:-https}"

    cat >"$config_path" <<EOF
server {
    listen 8080;
    server_name _;
    root /usr/share/nginx/html;

    location /api/ {
        proxy_pass $backend_scheme://$backend_proxy_container;
        proxy_http_version 1.1;
        proxy_ssl_name $backend_host;
        proxy_ssl_server_name on;
        proxy_ssl_verify off;
        proxy_set_header Host $backend_host;
        proxy_set_header X-Forwarded-Host $backend_host;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }

    location /oauth/ {
        proxy_pass $backend_scheme://$backend_proxy_container;
        proxy_ssl_name $backend_host;
        proxy_ssl_server_name on;
        proxy_ssl_verify off;
        proxy_set_header Host $backend_host;
        proxy_set_header X-Forwarded-Host $backend_host;
        proxy_set_header X-Forwarded-Proto https;
    }

    location /socket {
        proxy_pass $backend_scheme://$backend_proxy_container;
        proxy_http_version 1.1;
        proxy_ssl_name $backend_host;
        proxy_ssl_server_name on;
        proxy_ssl_verify off;
        proxy_set_header Host $backend_host;
        proxy_set_header X-Forwarded-Host $backend_host;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }

    location = /favicon.png {
        proxy_pass $backend_scheme://$backend_proxy_container;
        proxy_ssl_name $backend_host;
        proxy_ssl_server_name on;
        proxy_ssl_verify off;
        proxy_set_header Host $backend_host;
        proxy_set_header X-Forwarded-Host $backend_host;
        proxy_set_header X-Forwarded-Proto https;
    }

    location / {
        try_files \$uri \$uri/ /index.html;
    }
}
EOF
}

native_workflow_start_frontend() {
    local container="$1"
    local network="$2"
    local dist_dir="$3"
    local config_path="$4"
    local nginx_image="${5:-nginx:1.29-alpine}"

    docker rm -f "$container" >/dev/null 2>&1 || true
    docker run -d \
        --name "$container" \
        --hostname "$container" \
        --network "$network" \
        --network-alias "$container" \
        -v "$dist_dir:/usr/share/nginx/html:ro" \
        -v "$config_path:/etc/nginx/conf.d/default.conf:ro" \
        "$nginx_image" >/dev/null
}

native_workflow_wait_frontend() {
    local container="$1"

    for _ in $(seq 1 90); do
        if docker exec "$container" wget -qO- http://127.0.0.1:8080/ >/dev/null 2>&1; then
            return 0
        fi

        sleep 1
    done

    docker logs "$container" >&2 || true
    printf 'Native workflow frontend %s did not become ready\n' "$container" >&2
    return 1
}

native_workflow_run_browser() {
    local network="$1"
    local site="$2"
    local driver="$3"
    local playwright_version="${4:-1.62.1}"
    local playwright_image="${5:-mcr.microsoft.com/playwright:v${playwright_version}-noble}"
    local contract="$SCRIPT_DIR/unfathomably-native-workflow-contract.cjs"
    shift 5

    if [ ! -f "$contract" ]; then
        printf 'Native workflow browser contract not found: %s\n' "$contract" >&2
        return 1
    fi

    docker run --rm \
        --network "$network" \
        -e "NATIVE_WORKFLOW_SITE=$site" \
        -e NATIVE_WORKFLOW_CONTRACT=/work/native-workflow-contract.cjs \
        "$@" \
        -v "$driver:/work/native-workflow-browser.cjs:ro" \
        -v "$contract:/work/native-workflow-contract.cjs:ro" \
        "$playwright_image" \
        bash -lc "set -euo pipefail; cd /tmp; npm init -y >/dev/null; npm install --silent playwright@$playwright_version; NODE_PATH=/tmp/node_modules node /work/native-workflow-browser.cjs"
}

native_workflow_cleanup_frontend() {
    local container="$1"
    docker rm -f "$container" >/dev/null 2>&1 || true
}

# end of build_scripts/unfathomably-native-workflow-browser.sh
