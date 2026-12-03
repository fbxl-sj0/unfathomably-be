#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-activityrelay-smoke.sh
#
# Purpose:
#
#   Prove Unfathomably's relay lifecycle against a pinned stock ActivityRelay
#   service rather than treating relay unit tests as interoperability proof.
#
# Responsibilities:
#
#   * boot isolated Unfathomably, PostgreSQL, ActivityRelay, TLS, and capture
#     services
#   * subscribe Unfathomably to the stock relay through the supported CLI
#   * prove public Create fanout and duplicate suppression
#   * prove public Update and Delete forwarding without Announce wrapping
#   * prove non-public exclusion and Undo-based subscription cleanup
#   * reject crash-class logs from either implementation
#
# This file intentionally does NOT contain:
#
#   * production relay configuration
#   * synthetic success in place of stock ActivityRelay behavior
#   * tests for general account federation already owned by other lanes
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAMILY_HARNESS="$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"

if [ ! -f "$FAMILY_HARNESS" ]; then
    printf 'Required federation harness is missing: %s\n' "$FAMILY_HARNESS" >&2
    exit 1
fi

export SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-activityrelay-smoke}"
export BE_HOST="${BE_HOST:-unfathomably-activityrelay.example.com}"
export BE_PORT="${BE_PORT:-5191}"
export BE_DB_NAME="${BE_DB_NAME:-unfathomably_activityrelay_smoke_be}"
export GTS_HOST="${GTS_HOST:-activityrelay-ref.test}"
export GTS_PORT="${GTS_PORT:-5192}"
export GTS_APP_PORT=8080
export GTS_LABEL=ActivityRelay
export GTS_USERNAME=relay
export SMOKE_TLS=1
export BE_FEDERATION_SCHEME=https
export BE_FEDERATION_PORT=443

# shellcheck source-path=SCRIPTDIR
# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$FAMILY_HARNESS"

ACTIVITYRELAY_SOURCE_URL="${ACTIVITYRELAY_SOURCE_URL:-https://git.pleroma.social/pleroma/relay.git}"
ACTIVITYRELAY_SOURCE_COMMIT="${ACTIVITYRELAY_SOURCE_COMMIT:-f11d57580f2c18517d646407e6e30990ad419c8f}"
ACTIVITYRELAY_IMAGE="${ACTIVITYRELAY_IMAGE:-unfathomably-activityrelay-reference:${ACTIVITYRELAY_SOURCE_COMMIT:0:12}}"
ACTIVITYRELAY_SOURCE_DIR="$WORK_DIR/activityrelay-source"
ACTIVITYRELAY_CONFIG="$WORK_DIR/activityrelay.yaml"
CAPTURE_CONTAINER="${PREFIX}-capture"
CAPTURE_DIR="$WORK_DIR/capture"
CAPTURE_SCRIPT="$WORK_DIR/capture.py"

cleanup_activityrelay_smoke() {
    local incoming_status="$?"
    local status="${1:-$incoming_status}"

    docker rm -f -v "$CAPTURE_CONTAINER" >/dev/null 2>&1 || true
    cleanup "$status"
}

trap cleanup_activityrelay_smoke EXIT

checkout_activityrelay() {
    local actual_commit

    git clone --quiet --filter=blob:none --no-checkout \
        "$ACTIVITYRELAY_SOURCE_URL" "$ACTIVITYRELAY_SOURCE_DIR"
    git -C "$ACTIVITYRELAY_SOURCE_DIR" fetch --quiet --depth=1 \
        origin "$ACTIVITYRELAY_SOURCE_COMMIT"
    git -C "$ACTIVITYRELAY_SOURCE_DIR" checkout --quiet --detach \
        "$ACTIVITYRELAY_SOURCE_COMMIT"

    actual_commit="$(git -C "$ACTIVITYRELAY_SOURCE_DIR" rev-parse HEAD)"
    [ "$actual_commit" = "$ACTIVITYRELAY_SOURCE_COMMIT" ] || \
        fail "ActivityRelay checkout resolved to $actual_commit"
}

build_activityrelay() {
    docker build --quiet -t "$ACTIVITYRELAY_IMAGE" \
        "$ACTIVITYRELAY_SOURCE_DIR" >/dev/null
}

write_activityrelay_config() {
    cat >"$ACTIVITYRELAY_CONFIG" <<EOF
domain: $GTS_HOST
listen: 0.0.0.0
port: 8080
workers: 2
database_type: sqlite
cache_type: database
sqlite_path: /data/relay.sqlite3
EOF
}

initialize_activityrelay() {
    docker volume create "$GTS_VOLUME" >/dev/null
    docker run --rm \
        -v "$GTS_VOLUME:/data" \
        -v "$ACTIVITYRELAY_CONFIG:/seed/relay.yaml:ro" \
        alpine:3.20 cp /seed/relay.yaml /data/relay.yaml
    printf '\n\n\n' | docker run --rm -i \
        -v "$GTS_VOLUME:/data" \
        "$ACTIVITYRELAY_IMAGE" \
        python3 -m relay setup >/dev/null
}

start_activityrelay() {
    docker run -d \
        --name "$GTS_CONTAINER" \
        --hostname "$GTS_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$GTS_APP_HOST" \
        -v "$GTS_VOLUME:/data" \
        -v "$SMOKE_CA_CERT:/smoke-ca.crt:ro" \
        "$ACTIVITYRELAY_IMAGE" \
        sh -c 'cp /smoke-ca.crt /usr/local/share/ca-certificates/unfathomably-smoke.crt && update-ca-certificates >/dev/null && exec python3 -m relay run' \
        >/dev/null
}

wait_activityrelay() {
    for _ in $(seq 1 80); do
        if curl -fsS -H 'Accept: application/activity+json' \
            "$GTS_BASE/actor" >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
    done

    docker logs "$GTS_CONTAINER" >&2 || true
    fail "Timed out waiting for stock ActivityRelay"
}

write_capture_service() {
    mkdir -p "$CAPTURE_DIR"
    : >"$CAPTURE_DIR/messages.jsonl"

    cat >"$CAPTURE_SCRIPT" <<'PY'
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class CaptureHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/actor":
            self.send_error(404)
            return

        body = json.dumps({
            "@context": "https://www.w3.org/ns/activitystreams",
            "id": "http://activityrelay-capture:8081/actor",
            "type": "Application",
            "inbox": "http://activityrelay-capture:8081/inbox",
            "preferredUsername": "capture",
        }).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/activity+json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        if self.path != "/inbox":
            self.send_error(404)
            return

        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length)
        try:
            message = json.loads(raw)
        except json.JSONDecodeError:
            self.send_error(400)
            return

        with open("/data/messages.jsonl", "a", encoding="utf-8") as output:
            output.write(json.dumps(message, separators=(",", ":")) + "\n")

        self.send_response(202)
        self.end_headers()

    def log_message(self, _format, *_args):
        return


ThreadingHTTPServer(("0.0.0.0", 8081), CaptureHandler).serve_forever()
PY
}

start_capture_service() {
    docker run -d \
        --name "$CAPTURE_CONTAINER" \
        --network "$NETWORK" \
        --network-alias activityrelay-capture \
        -v "$CAPTURE_DIR:/data" \
        -v "$CAPTURE_SCRIPT:/app/capture.py:ro" \
        python:3.12-alpine python3 /app/capture.py >/dev/null
}

add_capture_subscriber() {
    docker exec "$GTS_CONTAINER" python3 -m relay inbox add \
        http://activityrelay-capture:8081/inbox \
        --actor http://activityrelay-capture:8081/actor \
        --followid http://activityrelay-capture:8081/follows/relay \
        --software unfathomably-smoke-capture >/dev/null
}

capture_count() {
    local needle="$1"

    NEEDLE="$needle" python3 - "$CAPTURE_DIR/messages.jsonl" <<'PY'
import os
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
needle = os.environ["NEEDLE"]
print(sum(needle in line for line in path.read_text(encoding="utf-8").splitlines()))
PY
}

wait_capture() {
    local activity_type="$1"
    local needle="$2"
    local message="$3"

    for _ in $(seq 1 60); do
        if ACTIVITY_TYPE="$activity_type" NEEDLE="$needle" \
            python3 - "$CAPTURE_DIR/messages.jsonl" <<'PY'
import json
import os
import pathlib
import sys

for line in pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
    message = json.loads(line)
    if message.get("type") == os.environ["ACTIVITY_TYPE"] and os.environ["NEEDLE"] in line:
        raise SystemExit(0)

raise SystemExit(1)
PY
        then
            return 0
        fi
        sleep 1
    done

    printf '%s\n' "--- captured ActivityRelay deliveries ---" >&2
    cat "$CAPTURE_DIR/messages.jsonl" >&2 || true
    fail "$message"
}

relay_cli() {
    local operation="$1"
    docker_run_mix "activityrelay-$operation" \
        "mix pleroma.relay $operation https://$GTS_HOST/actor"
}

wait_relay_subscription() {
    local expected="$1"

    for _ in $(seq 1 60); do
        local listing
        listing="$(docker exec "$GTS_CONTAINER" python3 -m relay inbox list 2>/dev/null || true)"

        if [ "$expected" = present ] && printf '%s' "$listing" | grep -Fq "$BE_HOST"; then
            return 0
        fi
        if [ "$expected" = absent ] && ! printf '%s' "$listing" | grep -Fq "$BE_HOST"; then
            return 0
        fi
        sleep 1
    done

    fail "ActivityRelay subscription did not become $expected"
}

assert_capture_absent() {
    local needle="$1"
    local message="$2"
    sleep 5
    [ "$(capture_count "$needle")" = 0 ] || fail "$message"
}

run_activityrelay_smoke() {
    prepare_smoke_tls
    write_be_secret
    write_proxy_configs
    write_capture_service
    write_activityrelay_config

    log "Checking out pinned stock ActivityRelay"
    checkout_activityrelay
    build_activityrelay

    log "Creating isolated federation network"
    docker rm -f -v \
        "$CAPTURE_CONTAINER" "$GTS_PROXY_CONTAINER" "$GTS_CONTAINER" \
        "$BE_PROXY_CONTAINER" "$BE_CONTAINER" "$BE_DB_CONTAINER" \
        >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    docker volume rm "$GTS_VOLUME" >/dev/null 2>&1 || true
    docker network create "$NETWORK" >/dev/null

    docker run -d \
        --name "$BE_DB_CONTAINER" \
        --network "$NETWORK" \
        -e POSTGRES_PASSWORD="$BE_DB_PASSWORD" \
        "$POSTGRES_IMAGE" >/dev/null
    wait_postgres
    prepare_database

    log "Starting stock ActivityRelay and capture subscriber"
    initialize_activityrelay
    start_activityrelay
    start_gts_proxy
    wait_activityrelay
    start_capture_service
    add_capture_subscriber

    log "Migrating and starting Unfathomably"
    migrate_and_create_be_user alice "alice@$BE_HOST"
    start_be
    start_be_proxy
    wait_be
    ALICE_TOKEN="$(create_be_token alice)"

    log "Subscribing Unfathomably to ActivityRelay"
    relay_cli follow
    wait_relay_subscription present

    log "Testing public Create fanout and duplicate suppression"
    create_text="ActivityRelay create $(basename "$WORK_DIR")"
    created="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$create_text" "visibility=public")"
    status_id="$(json_get "$created" id)"
    status_uri="$(json_get "$created" uri)"
    wait_capture Announce "$status_uri" \
        "ActivityRelay did not fan out the public Create"
    sleep 3
    [ "$(capture_count "$status_uri")" = 1 ] || \
        fail "ActivityRelay received or emitted the public Create more than once"

    log "Testing verbatim public Update forwarding"
    update_text="ActivityRelay update $(basename "$WORK_DIR")"
    http_form PUT "$BE_BASE/api/v1/statuses/$status_id" "$ALICE_TOKEN" 200 \
        "status=$update_text" >/dev/null
    wait_capture Update "$update_text" \
        "ActivityRelay did not receive and forward the public Update"

    log "Testing verbatim public Delete forwarding"
    http_form DELETE "$BE_BASE/api/v1/statuses/$status_id" "$ALICE_TOKEN" 200 >/dev/null
    wait_capture Delete "$status_uri" \
        "ActivityRelay did not receive and forward the public Delete"

    log "Testing non-public exclusion"
    private_text="ActivityRelay private exclusion $(basename "$WORK_DIR")"
    http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$private_text" "visibility=private" >/dev/null
    assert_capture_absent "$private_text" \
        "A followers-only post leaked into ActivityRelay"

    log "Testing Undo-based relay cleanup"
    relay_cli unfollow
    wait_relay_subscription absent
    after_unfollow_text="ActivityRelay after unfollow $(basename "$WORK_DIR")"
    http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$after_unfollow_text" "visibility=public" >/dev/null
    assert_capture_absent "$after_unfollow_text" \
        "Unfathomably continued publishing after relay unfollow"

    check_logs "$BE_CONTAINER" Unfathomably
    check_logs "$GTS_CONTAINER" ActivityRelay

    cat <<EOF

ActivityRelay federation smoke passed.

Covered against stock ActivityRelay at $ACTIVITYRELAY_SOURCE_COMMIT:
* supported: Follow, Accept, relay follow-back, and subscriber registration
* supported: one-time public Create fanout through the relay Announce path
* supported: verbatim public Update forwarding
* supported: verbatim public Delete forwarding
* supported: exclusion of followers-only posts
* supported: Undo-based relay subscription and publisher cleanup
EOF
}

run_activityrelay_smoke

# end of build_scripts/unfathomably-activityrelay-smoke.sh
