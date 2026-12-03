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
#   * verify pinned FE artifacts or build the sibling source in disposable storage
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
    local node_image="${4:-node:26.13.0-bookworm-slim}"
    local corepack_version="${UNFATHOMABLY_SMOKE_COREPACK_VERSION:-0.35.0}"
    local source_dir="$build_root/source"
    local build_status=0
    local cleanup_status=0
    local ownership_status=0
    local host_owner

    host_owner="$(id -u):$(id -g)"

    if [ ! -f "$fe_root/package.json" ] || [ ! -f "$fe_root/yarn.lock" ]; then
        printf 'Native workflow browser could not find unfathomably-fe at %s\n' "$fe_root" >&2
        return 1
    fi

    if [[ ! "$corepack_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        printf 'Native workflow Corepack version must be a pinned semantic version\n' >&2
        return 1
    fi

    # Resolve existing parent symlinks before copying. An output inside the
    # checkout can recursively copy its own growing tree and fill the disk.
    fe_root="$(realpath -- "$fe_root")" || return 1
    build_root="$(realpath -m -- "$build_root")" || return 1
    dist_dir="$(realpath -m -- "$dist_dir")" || return 1
    source_dir="$build_root/source"

    case "$build_root" in
        "$fe_root"|"$fe_root"/*)
            printf 'Native workflow build directory is inside its source checkout\n' >&2
            return 1
            ;;
    esac

    case "$dist_dir" in
        "$fe_root"|"$fe_root"/*|"$source_dir"|"$source_dir"/*)
            printf 'Native workflow dist directory overlaps its source\n' >&2
            return 1
            ;;
    esac

    case "$source_dir" in
        "$dist_dir"|"$dist_dir"/*)
            printf 'Native workflow source directory overlaps its dist output\n' >&2
            return 1
            ;;
    esac

    if [ -e "$source_dir" ] || [ -e "$dist_dir" ]; then
        printf 'Native workflow frontend output already exists under %s\n' "$build_root" >&2
        return 1
    fi

    # Reuse a qualified artifact or an explicitly opted-in candidate across
    # lanes. Verify source pins and the complete asset inventory before linking.
    if [ -n "${UNFATHOMABLY_SMOKE_FE_DIST:-}" ]; then
        python3 - "$fe_root" "$dist_dir" "$UNFATHOMABLY_SMOKE_FE_DIST" \
            "${UNFATHOMABLY_SMOKE_FE_MANIFEST:-}" \
            "${UNFATHOMABLY_SMOKE_FE_MANIFEST_SHA256:-}" <<'PY'
import hashlib
import json
import os
from pathlib import Path
import re
import sys

source, output, artifact, manifest, expected = sys.argv[1:]
source = Path(source).resolve(strict=True)
artifact = Path(artifact).resolve(strict=True)
output = Path(output)
if not re.fullmatch(r"[a-f0-9]{64}", expected):
    raise ValueError("A pinned frontend manifest hash is required")
raw = Path(manifest).read_bytes()
if len(raw) > 4 * 1024 * 1024 or hashlib.sha256(raw).hexdigest() != expected:
    raise ValueError("Frontend manifest identity changed")
frontend = json.loads(raw)["Frontend"]
qualified = frontend.get("Qualified") is True
candidate = frontend.get("Candidate") is True and not qualified
candidate_allowed = os.environ.get("UNFATHOMABLY_SMOKE_ALLOW_FE_CANDIDATE") == "1"
if (not qualified and not (candidate and candidate_allowed)) or not frontend.get("SourceGuards") or not frontend.get("Files"):
    raise ValueError("Frontend qualification or inventory is missing")

def target(root, name):
    relative = Path(name)
    if relative.is_absolute() or ".." in relative.parts:
        raise ValueError("Unsafe frontend inventory path")
    file = root / relative
    if file.is_symlink() or not file.is_file() or not file.resolve().is_relative_to(root):
        raise ValueError("Frontend inventory is not a regular owned file")
    return file

def digest(file):
    with file.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()

for name, value in frontend["SourceGuards"].items():
    if digest(target(source, name)) != value:
        raise ValueError("Qualified frontend source changed: " + name)
names = set()
for row in frontend["Files"]:
    file = target(artifact, row["Path"])
    if row["Path"] in names or file.stat().st_size != row["Bytes"] or digest(file) != row["SHA256"]:
        raise ValueError("Qualified frontend asset changed: " + row["Path"])
    names.add(row["Path"])
import shutil
output.parent.mkdir(parents=True, exist_ok=True)
same_filesystem = os.stat(output.parent).st_dev == os.stat(artifact).st_dev
output.mkdir()
for row in frontend["Files"]:
    destination = output / row["Path"]
    destination.parent.mkdir(parents=True, exist_ok=True)
    source_file = target(artifact, row["Path"])
    if same_filesystem:
        os.link(source_file, destination)
    else:
        shutil.copyfile(source_file, destination)
print(json.dumps({"FrontendReused": True, "VerifiedAssets": len(names),
                  "FrontendQualified": qualified, "FrontendCandidate": candidate,
                  "SourceCopied": False,
                  "AssetCopyBytes": 0 if same_filesystem else sum(row["Bytes"] for row in frontend["Files"])}))
PY
        return "$?"
    fi

    if [ "${UNFATHOMABLY_SMOKE_ALLOW_FE_BUILD:-0}" != 1 ]; then
        printf 'Supply a pinned qualified frontend artifact; per-lane builds require explicit UNFATHOMABLY_SMOKE_ALLOW_FE_BUILD=1\n' >&2
        return 1
    fi

    mkdir -p "$source_dir" "$dist_dir" || return 1

    # A developer checkout may already contain a complete node_modules tree and
    # multi-gigabyte Yarn caches. The isolated build installs from yarn.lock,
    # so copying generated dependencies wastes tmpfs and can prevent later
    # browser gates from running. Keep checked-in Yarn releases and plugins,
    # but exclude reproducible local output.
    if ! (
        set -o pipefail
        tar \
            --exclude='./.git' \
            --exclude='./node_modules' \
            --exclude='./dist' \
            --exclude='./coverage' \
            --exclude='./.yarn/cache' \
            --exclude='./.yarn/berry' \
            --exclude='./.yarn/install-state.gz' \
            -C "$fe_root" \
            -cf - . | tar -C "$source_dir" -xf -
    ); then
        printf 'Native workflow frontend source copy failed\n' >&2
        return 1
    fi

    docker run --rm \
        -v "$source_dir:/workspace" \
        -v "$dist_dir:/output" \
        -w /workspace \
        -e "COREPACK_VERSION=$corepack_version" \
        "$node_image" \
        bash -lc 'set -euo pipefail; npm install --global "corepack@$COREPACK_VERSION" >/dev/null; corepack enable >/dev/null; corepack yarn install --immutable; corepack yarn build; cp -a dist/. /output/' || build_status=$?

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
        /source/.yarn/install-state.gz || cleanup_status=$?

    # Rootful Docker writes dependency caches and build output as root. Restore
    # ownership even after a failed build so the adapter's host-side trap can
    # remove its exact disposable work directory without hiding the real error
    # behind thousands of cleanup diagnostics.
    docker run --rm \
        -v "$source_dir:/source" \
        -v "$dist_dir:/dist" \
        alpine:3.23 \
        chown -R "$host_owner" /source /dist || ownership_status=$?

    # Preserve a failed build's original status, but do not report success
    # while dependency cleanup or ownership restoration remains broken.
    if [ "$build_status" -ne 0 ]; then
        return "$build_status"
    fi

    if [ "$cleanup_status" -ne 0 ]; then
        return "$cleanup_status"
    fi

    return "$ownership_status"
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
    local runtime="${UNFATHOMABLY_SMOKE_PLAYWRIGHT_NODE_MODULES:-}"
    local browser_command
    local -a runtime_mounts=()
    shift 5

    if [[ ! "$playwright_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        printf 'Native workflow Playwright version must be pinned\n' >&2
        return 1
    fi

    if [ ! -f "$contract" ]; then
        printf 'Native workflow browser contract not found: %s\n' "$contract" >&2
        return 1
    fi

    # An internal Docker network has no route to npm. The caller must supply
    # the same package pair used by the pinned browser image in this lane.
    if [ "${SMOKE_INTERNAL_NETWORK:-0}" = "1" ] && [ -z "$runtime" ]; then
        printf 'Internal network requires UNFATHOMABLY_SMOKE_PLAYWRIGHT_NODE_MODULES for browser workflows\n' >&2
        return 1
    fi

    browser_command="set -euo pipefail; cd /tmp; npm init -y >/dev/null; npm install --silent playwright@$playwright_version; NODE_PATH=/tmp/node_modules node /work/native-workflow-browser.cjs"
    if [ -n "$runtime" ]; then
        runtime="$(realpath -- "$runtime")" || return 1
        # Browser tasks share a prepared JS package, not a writable npm home.
        # Check both coupled packages before mounting them read-only. A stale
        # cache must fail explicitly rather than silently reinstall or execute
        # a different version than the browser image's requested release.
        python3 - "$runtime" "$playwright_version" <<'PY' || return 1
import json
from pathlib import Path
import sys

root, expected = Path(sys.argv[1]), sys.argv[2]
for name in ("playwright", "playwright-core"):
    manifest = root / name / "package.json"
    if not manifest.is_file() or json.loads(manifest.read_text())["version"] != expected:
        raise SystemExit("Native workflow browser runtime does not match " + expected + ": " + name)
PY
        runtime_mounts=(-v "$runtime:/opt/unfathomably-playwright/node_modules:ro")
        browser_command='set -euo pipefail; NODE_PATH=/opt/unfathomably-playwright/node_modules node /work/native-workflow-browser.cjs'
    fi

    docker run --rm \
        --network "$network" \
        -e "NATIVE_WORKFLOW_SITE=$site" \
        -e NATIVE_WORKFLOW_CONTRACT=/work/native-workflow-contract.cjs \
        "$@" \
        "${runtime_mounts[@]}" \
        -v "$driver:/work/native-workflow-browser.cjs:ro" \
        -v "$contract:/work/native-workflow-contract.cjs:ro" \
        "$playwright_image" \
        bash -lc "$browser_command"
}

native_workflow_cleanup_frontend() {
    local container="$1"
    docker rm -f "$container" >/dev/null 2>&1 || true
}

# end of build_scripts/unfathomably-native-workflow-browser.sh
