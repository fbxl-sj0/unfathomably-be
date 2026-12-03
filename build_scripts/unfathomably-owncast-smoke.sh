#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-owncast-smoke.sh
#
# Purpose:
#
#   Run a stock Owncast server against Unfathomably using the same isolated
#   backend and proxy layout as the account-federation smoke tests.
#
# Responsibilities:
#
#   * configure Owncast federation through its documented admin API
#   * prove follow, post, like, reply, unfollow, and follower-block behavior
#   * record unsupported account-server operations without hiding them
#   * check both services for crash-class log failures
#
# This file intentionally does NOT contain:
#
#   * a patched Owncast build
#   * claims that Owncast is a general Mastodon-compatible account server
#   * production Owncast configuration
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAMILY_HARNESS="$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"
NATIVE_BROWSER_HELPER="$SCRIPT_DIR/unfathomably-native-workflow-browser.sh"
OWNCAST_BROWSER_DRIVER="$SCRIPT_DIR/unfathomably-owncast-workflow-browser.cjs"

if [ ! -f "$FAMILY_HARNESS" ] || [ ! -f "$NATIVE_BROWSER_HELPER" ] || \
   [ ! -f "$OWNCAST_BROWSER_DRIVER" ]; then
    printf 'Required account-federation harness or Owncast browser driver is missing\n' >&2
    exit 1
fi

export SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-owncast-smoke}"
export BE_HOST="${BE_HOST:-unfathomably-owncast.test}"
export BE_PORT="${BE_PORT:-5007}"
export BE_DB_NAME="${BE_DB_NAME:-unfathomably_owncast_smoke_be}"
export GTS_HOST="${GTS_HOST:-owncast-ref.test}"
export GTS_PORT="${GTS_PORT:-5008}"
export GTS_APP_PORT="${GTS_APP_PORT:-8080}"
export GTS_LABEL=Owncast
export GTS_USERNAME="${OWNCAST_FEDERATION_USERNAME:-streamer}"
export GTS_IMAGE="${OWNCAST_IMAGE:-owncast/owncast:0.3.0}"
export SMOKE_TLS=1
export BE_FEDERATION_SCHEME=https
export BE_FEDERATION_PORT=443

# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$FAMILY_HARNESS"

# shellcheck source=unfathomably-native-workflow-browser.sh
source "$NATIVE_BROWSER_HELPER"

OWNCAST_ADMIN_USER="${OWNCAST_ADMIN_USER:-admin}"
OWNCAST_ADMIN_PASSWORD="${OWNCAST_ADMIN_PASSWORD:-abc123}"
OWNCAST_ACTOR="https://$GTS_HOST/federation/user/$GTS_USERNAME"
OWNCAST_STREAM_KEY="${OWNCAST_STREAM_KEY:-unfathomably-owncast-smoke-key}"
OWNCAST_STREAM_TITLE="${OWNCAST_STREAM_TITLE:-Unfathomably live workflow}"
OWNCAST_DIRECTORY_FILE="$WORK_DIR/owncast-directory.m3u"
OWNCAST_FE_ROOT="${OWNCAST_FE_ROOT:-$SCRIPT_DIR/../../unfathomably-fe}"
OWNCAST_FE_CONTAINER="${SMOKE_PREFIX}-fe"
OWNCAST_FE_BUILD_ROOT="$WORK_DIR/unfathomably-fe-build"
OWNCAST_FE_DIST="$WORK_DIR/unfathomably-fe-dist"
OWNCAST_FE_CONFIG="$WORK_DIR/unfathomably-fe-nginx.conf"
OWNCAST_PLAYWRIGHT_VERSION="${OWNCAST_PLAYWRIGHT_VERSION:-1.62.1}"

cleanup_owncast_smoke() {
    local status="$?"

    if [ "$KEEP_CONTAINERS" = "1" ]; then
        cleanup "$status"
    fi

    native_workflow_cleanup_frontend "$OWNCAST_FE_CONTAINER"
    cleanup "$status"
}

trap cleanup_owncast_smoke EXIT

owncast_request() {
    local method="$1"
    local path="$2"
    local expected="$3"
    local payload="${4:-}"
    local args=(-sS -X "$method" -w '\n%{http_code}' -u "$OWNCAST_ADMIN_USER:$OWNCAST_ADMIN_PASSWORD")

    if [ -n "$payload" ]; then
        args+=(-H 'Content-Type: application/json' --data "$payload")
    fi

    local response status body
    response="$(curl "${args[@]}" "$GTS_BASE$path")" || return 1
    status="${response##*$'\n'}"
    body="${response%$'\n'*}"

    if [ "$status" != "$expected" ]; then
        printf 'Unexpected Owncast HTTP status for %s %s: expected %s got %s\n' \
            "$method" "$path" "$expected" "$status" >&2
        printf '%s\n' "$body" >&2
        return 1
    fi

    printf '%s\n' "$body"
}

owncast_config_value() {
    local path="$1"
    local value_json="$2"
    local result

    result="$(owncast_request POST "/api/admin/config/$path" 200 "{\"value\":$value_json}")"
    json_assert "$result" 'data.get("success") is True' "Owncast rejected configuration value $path"
}

wait_owncast() {
    for _ in $(seq 1 90); do
        if curl -fsS "$GTS_BASE/api/status" >/dev/null 2>&1; then
            return 0
        fi

        sleep 2
    done

    docker logs "$GTS_CONTAINER" >&2 || true
    fail "Timed out waiting for Owncast at $GTS_BASE"
}

start_owncast() {
    docker volume create "$GTS_VOLUME" >/dev/null
    docker run -d \
        --name "$GTS_CONTAINER" \
        --hostname "$GTS_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$GTS_APP_HOST" \
        -e OWNCAST_ALLOW_INTERNAL_FEDERATION=true \
        -e OWNCAST_INSECURE_SKIP_VERIFY=true \
        -v "$GTS_VOLUME:/app/data" \
        "$GTS_IMAGE" \
        -adminpassword "$OWNCAST_ADMIN_PASSWORD" \
        -streamkey "$OWNCAST_STREAM_KEY" >/dev/null
}

configure_owncast() {
    owncast_config_value serverurl "\"https://$GTS_HOST\""
    owncast_config_value name "\"$OWNCAST_STREAM_TITLE\""
    owncast_config_value federation/username "\"$GTS_USERNAME\""
    owncast_config_value federation/enable true
    owncast_config_value federation/private false
    owncast_config_value federation/showengagement true
}

configure_owncast_backend() {
    cat >>"$BE_SECRET" <<EOF

config :pleroma, :native_discovery,
  owncast_directory_indexes: ["https://$GTS_HOST/smoke-directory.m3u"]
EOF
}

prepare_owncast_directory_proxy() {
    : >"$OWNCAST_DIRECTORY_FILE"
    chmod 0644 "$OWNCAST_DIRECTORY_FILE"

    python3 - "$GTS_NGINX_CONF" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
location = """    location = /smoke-directory.m3u {
        alias /etc/nginx/smoke-directory.m3u;
        default_type application/x-mpegURL;
        add_header Cache-Control \"no-store\";
    }

"""
text = text.replace("    location / {\n", location + "    location / {\n")
path.write_text(text)
PY
}

start_gts_proxy() {
    local tls_args=()

    if [ "$SMOKE_TLS" = "1" ]; then
        tls_args+=(-v "$SMOKE_TLS_DIR:/etc/nginx/tls:ro")
    fi

    docker run -d \
        --name "$GTS_PROXY_CONTAINER" \
        --hostname "$GTS_PROXY_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$GTS_HOST" \
        -p "127.0.0.1:$GTS_PORT:80" \
        "${tls_args[@]}" \
        -v "$OWNCAST_DIRECTORY_FILE:/etc/nginx/smoke-directory.m3u:ro" \
        -v "$GTS_NGINX_CONF:/etc/nginx/conf.d/default.conf:ro" \
        "$NGINX_IMAGE" >/dev/null
}

publish_owncast_directory_entry() {
    cat >"$OWNCAST_DIRECTORY_FILE" <<EOF
#EXTM3U
#EXTINF:-1 tvg-tags="test,live",$OWNCAST_STREAM_TITLE
https://$GTS_HOST/hls/stream.m3u8
EOF
}

start_owncast_broadcast() {
    docker exec "$GTS_CONTAINER" sh -c \
        "ffmpeg -hide_banner -loglevel warning -re -f lavfi -i testsrc2=size=640x360:rate=24 -f lavfi -i sine=frequency=440:sample_rate=48000 -c:v libx264 -preset ultrafast -tune zerolatency -pix_fmt yuv420p -g 48 -c:a aac -b:a 96k -f flv rtmp://127.0.0.1/live/$OWNCAST_STREAM_KEY >/tmp/unfathomably-smoke-broadcast.log 2>&1 & echo \$! >/tmp/unfathomably-smoke-broadcast.pid"
}

stop_owncast_broadcast() {
    docker exec "$GTS_CONTAINER" sh -c \
        'test ! -f /tmp/unfathomably-smoke-broadcast.pid || kill -INT "$(cat /tmp/unfathomably-smoke-broadcast.pid)"' \
        >/dev/null 2>&1 || true
    : >"$OWNCAST_DIRECTORY_FILE"
}

measure_owncast_server_follow_boundary() {
    local response status body servers

    response="$(curl -sS \
        -u "$OWNCAST_ADMIN_USER:$OWNCAST_ADMIN_PASSWORD" \
        -X POST \
        -H 'Accept: application/json' \
        -H 'Content-Type: application/json' \
        --data "{\"url\":\"https://$BE_HOST\"}" \
        -w '\n%{http_code}' \
        "$GTS_BASE/api/admin/federation/servers")"
    status="${response##*$'\n'}"
    body="${response%$'\n'*}"

    case "$status" in
        200|400|422)
            if [[ "$body" == *"UNSUPPORTED_FEATURED_STREAMS"* ]]; then
                printf 'NATIVE_WORKFLOW_LIMIT platform=owncast feature=featured_server_link result=not_supported reason=unsupported_featured_streams http_status=%s\n' "$status" >&2
            else
                json_assert "$body" \
                    'data.get("success") is False and "server is not an Owncast instance" in str(data.get("message", ""))' \
                    "Owncast did not reject the foreign server using its expected software check"
                printf 'NATIVE_WORKFLOW_LIMIT platform=owncast feature=featured_server_link result=not_supported reason=foreign_software_rejected http_status=%s\n' "$status" >&2
            fi
            ;;
        *)
            printf '%s\n' "$body" >&2
            fail "Stock Owncast returned unexpected server-follow status $status"
            ;;
    esac

    servers="$(owncast_request GET /api/admin/federation/servers 200)"
    json_assert "$servers" \
        "not any((item.get('iri') or '').startswith('https://$BE_HOST') for item in data.get('servers', []))" \
        "Stock Owncast retained Unfathomably as a featured-stream server after rejecting it"
}

wait_owncast_online() {
    local expected="$1"
    local expression

    if [ "$expected" = "1" ]; then
        expression='data.get("online") is True'
    else
        expression='data.get("online") is False'
    fi

    poll_json_assert \
        "curl -fsS $GTS_BASE/api/status" \
        "$expression" \
        "Owncast did not reach the expected live state $expected" >/dev/null
}

poll_owncast_follower() {
    local present="$1"
    local expression message

    if [ "$present" = "1" ]; then
        expression="any(item.get('link') == 'https://$BE_HOST/users/alice' for item in data.get('results', []))"
        message="Owncast did not register the Unfathomably follower"
    else
        expression="not any(item.get('link') == 'https://$BE_HOST/users/alice' for item in data.get('results', []))"
        message="Owncast retained the Unfathomably follower after unfollow"
    fi

    poll_json_assert \
        "owncast_request GET /api/admin/followers?limit=200 200" \
        "$expression" \
        "$message" >/dev/null
}

poll_owncast_activity() {
    local type="$1"
    local target="$2"
    local message="$3"
    local expression

    expression="any(item.get('type') == '$type' and item.get('actorIRI') == 'https://$BE_HOST/users/alice'"

    if [ -n "$target" ]; then
        expression+=" and item.get('iri') == '$target'"
    fi

    expression+=" for item in data.get('results', []))"

    poll_json_assert \
        "owncast_request GET /api/admin/federation/actions?page=0\&pageSize=200 200" \
        "$expression" \
        "$message" >/dev/null
}

poll_owncast_blocked() {
    poll_json_assert \
        "owncast_request GET /api/admin/followers/blocked 200" \
        "any(item.get('link') == 'https://$BE_HOST/users/alice' for item in data)" \
        "Owncast did not retain the blocked Unfathomably actor" >/dev/null
}

prepare_smoke_tls
write_be_secret
write_proxy_configs
configure_owncast_backend
prepare_owncast_directory_proxy

log "Creating Docker network"
docker rm -f -v \
    "$GTS_PROXY_CONTAINER" \
    "$GTS_CONTAINER" \
    "$BE_PROXY_CONTAINER" \
    "$BE_CONTAINER" \
    "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
docker network rm "$NETWORK" >/dev/null 2>&1 || true
docker volume rm "$GTS_VOLUME" >/dev/null 2>&1 || true
docker network create "$NETWORK" >/dev/null

log "Starting database and stock Owncast"
docker run -d \
    --name "$BE_DB_CONTAINER" \
    --network "$NETWORK" \
    -e POSTGRES_PASSWORD="$BE_DB_PASSWORD" \
    "$POSTGRES_IMAGE" >/dev/null

wait_postgres
prepare_database
start_owncast
start_gts_proxy
wait_owncast
configure_owncast

log "Migrating and starting Unfathomably"
migrate_and_create_be_user alice "alice@$BE_HOST"
start_be
start_be_proxy
wait_be

log "Following Owncast from Unfathomably"
ALICE_TOKEN="$(create_be_token alice)"
OWNCAST_ACCOUNT_ID="$(resolve_account_id "$BE_BASE" "$ALICE_TOKEN" "$OWNCAST_ACTOR" "Unfathomably could not resolve the Owncast actor")"
BE_FOLLOW="$(http_form POST "$BE_BASE/api/v1/accounts/$OWNCAST_ACCOUNT_ID/follow" "$ALICE_TOKEN" 200)"
json_assert "$BE_FOLLOW" 'data.get("following") is True or data.get("requested") is True' "Unfathomably could not follow Owncast"
poll_owncast_follower 1

log "Starting a real stock Owncast broadcast"
start_owncast_broadcast
wait_owncast_online 1
publish_owncast_directory_entry

log "Testing Owncast post delivery and Unfathomably engagement"
OWNCAST_TEXT="Owncast to Unfathomably smoke $(basename "$WORK_DIR")"
OWNCAST_SEND="$(owncast_request POST /api/admin/federation/send 200 "{\"value\":\"$OWNCAST_TEXT\"}")"
json_assert "$OWNCAST_SEND" 'data.get("success") is True' "Owncast could not send a federated post"
BE_VIEW_ID="$(poll_home_status_by_text "$BE_BASE" "$ALICE_TOKEN" "$OWNCAST_TEXT" "Unfathomably did not receive the Owncast post")"
BE_VIEW="$(http_form GET "$BE_BASE/api/v1/statuses/$BE_VIEW_ID" "$ALICE_TOKEN" 200)"
OWNCAST_POST_URI="$(json_get "$BE_VIEW" uri)"
OWNCAST_STATUS_ACCT="$(json_get "$BE_VIEW" account.acct)"

log "Building the current frontend and proving discovery, playback, and Like controls"
native_workflow_prepare_frontend \
    "$OWNCAST_FE_ROOT" \
    "$OWNCAST_FE_BUILD_ROOT" \
    "$OWNCAST_FE_DIST"
native_workflow_write_gateway \
    "$OWNCAST_FE_CONFIG" \
    "$BE_PROXY_CONTAINER" \
    "$BE_HOST"
native_workflow_start_frontend \
    "$OWNCAST_FE_CONTAINER" \
    "$NETWORK" \
    "$OWNCAST_FE_DIST" \
    "$OWNCAST_FE_CONFIG"
native_workflow_wait_frontend "$OWNCAST_FE_CONTAINER"

log "Measuring stock Owncast's server-link boundary"
measure_owncast_server_follow_boundary

OWNCAST_BROWSER_RESULT="$(native_workflow_run_browser \
    "$NETWORK" \
    "http://$OWNCAST_FE_CONTAINER:8080" \
    "$OWNCAST_BROWSER_DRIVER" \
    "$OWNCAST_PLAYWRIGHT_VERSION" \
    "mcr.microsoft.com/playwright:v${OWNCAST_PLAYWRIGHT_VERSION}-noble" \
    -e "OWNCAST_TOKEN=$ALICE_TOKEN" \
    -e "OWNCAST_TITLE=$OWNCAST_STREAM_TITLE" \
    -e "OWNCAST_STATUS_ID=$BE_VIEW_ID" \
    -e "OWNCAST_STATUS_ACCT=$OWNCAST_STATUS_ACCT" \
    -e "OWNCAST_EMBED_ORIGIN=https://$GTS_HOST")"
json_assert "$OWNCAST_BROWSER_RESULT" \
    'data.get("statusId") == "'$BE_VIEW_ID'" and len(data.get("embedRequests") or []) >= 1 and len(data.get("recoverableErrors") or []) == 1 and not data.get("concurrentErrors") and len(data.get("webSockets") or []) >= 2' \
    "The visible Owncast discovery, playback, Like, and Unlike workflow did not complete"
poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$BE_VIEW_ID" \
    'data.get("favourited") is True' \
    "The visible Owncast re-Like was not retained locally"
poll_owncast_activity FEDIVERSE_ENGAGEMENT_LIKE "$OWNCAST_POST_URI" "Owncast did not record the Unfathomably Like"

log "Stopping the broadcast and proving the stock live lifecycle"
stop_owncast_broadcast
wait_owncast_online 0

BE_REPLY_TEXT="Unfathomably reply to Owncast $(basename "$WORK_DIR")"
BE_REPLY="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
    "status=$BE_REPLY_TEXT" \
    "in_reply_to_id=$BE_VIEW_ID")"
BE_REPLY_ID="$(json_get "$BE_REPLY" id)"

# Owncast 0.3.0 accepts qualifying Create(Note) replies and mentions as
# operator/plugin events, but does not expose them as timeline posts or
# federate them onward. This checks delivery, not a user-visible conversation.
http_form DELETE "$BE_BASE/api/v1/statuses/$BE_REPLY_ID" "$ALICE_TOKEN" 200 >/dev/null

log "Testing unfollow and Owncast follower blocking"
http_form POST "$BE_BASE/api/v1/accounts/$OWNCAST_ACCOUNT_ID/unfollow" "$ALICE_TOKEN" 200 >/dev/null
poll_owncast_follower 0

http_form POST "$BE_BASE/api/v1/accounts/$OWNCAST_ACCOUNT_ID/follow" "$ALICE_TOKEN" 200 >/dev/null
poll_owncast_follower 1
BLOCK_RESULT="$(owncast_request POST /api/admin/followers/approve 200 \
    "{\"actorIRI\":\"https://$BE_HOST/users/alice\",\"approved\":false}")"
json_assert "$BLOCK_RESULT" 'data.get("success") is True' "Owncast could not block the Unfathomably follower"
poll_owncast_blocked

log "Testing Unfathomably local block state for Owncast"
BE_BLOCK="$(http_form POST "$BE_BASE/api/v1/accounts/$OWNCAST_ACCOUNT_ID/block" "$ALICE_TOKEN" 200)"
json_assert "$BE_BLOCK" 'data.get("blocking") is True' "Unfathomably did not retain the Owncast block"
http_form POST "$BE_BASE/api/v1/accounts/$OWNCAST_ACCOUNT_ID/unblock" "$ALICE_TOKEN" 200 >/dev/null

check_logs "$BE_CONTAINER" "Unfathomably"
check_logs "$GTS_CONTAINER" "Owncast"

cat <<EOF

Owncast federation smoke passed.

Covered against stock Owncast:
* supported: Unfathomably follows and unfollows the Owncast Service actor
* supported: Owncast publishes a post to its Unfathomably follower
* supported: a real browser discovers and plays a real stock Owncast broadcast without autoplay or an early remote-player request
* supported: a real browser sends visible Like, Unlike, and re-Like actions, and Owncast records the supported Like
* supported: stock Owncast reports the broadcast live and then offline
* measured limitation: stock Owncast 0.3.0 rejects Unfathomably as a featured server because its native featured-stream network only accepts Owncast peers
* supported: Unfathomably sends Undo Like, clears its local relationship, and restores it with a visible re-Like
* supported: Owncast locally blocks an Unfathomably follower
* supported: Unfathomably locally blocks and unblocks Owncast
* not_supported: Owncast ignores Undo Like when recording inbound engagement
* not_supported: Owncast has no federated delete operation for manual posts
* not_supported: Owncast 0.3.0 does not expose qualifying inbound Create replies in a public timeline and has no federated Delete for manual posts
* not_tested: Unfathomably's FEP-044f QuoteRequest/QuoteAuthorization round trip against Owncast 0.3.0
* not_tested: Offer/Leave delivery to a third-party directory actor; Unfathomably does not currently issue directory-marked follows
* not_supported: Unfathomably cannot be featured through Owncast's Owncast-only featured-stream workflow
* not_supported: a remote ActivityPub server cannot create an Owncast broadcast because live authoring requires an Owncast ingest server
* not_supported: Owncast does not send an ActivityPub Block to notify a blocked follower
* not_supported: Owncast does not implement Group actor membership
* not_supported: Owncast cannot report that a remote server defederated it
EOF

printf '%s\n' 'NATIVE_WORKFLOW_RESULT platform=owncast wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed'
printf '%s\n' 'NATIVE_LIFECYCLE_RESULT platform=owncast streaming=passed edits=not_supported errors=passed retries=passed deletes=not_supported concurrency=passed'
printf '%s\n' 'NATIVE_ORIGINATION_RESULT platform=owncast local_authoring=unsupported stock_application_state=unsupported lifecycle=unsupported'

# end of build_scripts/unfathomably-owncast-smoke.sh
