#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-peertube-smoke.sh
#
# Purpose:
#
#   Start a clean Unfathomably backend and a clean PeerTube
#   instance on the same Docker network, then prove the parts of
#   channel/video federation that PeerTube supports in the wild.
#
# Responsibilities:
#
#   * boot an unmodified PeerTube image with PostgreSQL, Redis, and nginx
#   * advertise HTTPS actor URLs through disposable local TLS proxies
#   * create a PeerTube channel and upload a small local video
#   * exercise channel follow, video resolution, like, unlike, dislike,
#     comment, comment delete, video delete, and follow cleanup paths
#   * record PeerTube stock limitations around local-video rates and
#     non-video group posts
#   * opt into nested QA namespaces without disabling the media sandbox
#   * fail loudly if either server logs obvious 500/crash output
#
# This file intentionally does NOT contain:
#
#   * production deployment logic
#   * persistent PeerTube database management
#   * public DNS or ACME certificate provisioning
#   * patches to PeerTube itself
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BE_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
NATIVE_BROWSER_HELPER="$SCRIPT_DIR/unfathomably-native-workflow-browser.sh"
PEERTUBE_BROWSER_DRIVER="$SCRIPT_DIR/unfathomably-peertube-workflow-browser.cjs"

if [ ! -f "$NATIVE_BROWSER_HELPER" ] || [ ! -f "$PEERTUBE_BROWSER_DRIVER" ]; then
    printf 'Required native-workflow browser support is missing\n' >&2
    exit 1
fi

# shellcheck source=unfathomably-native-workflow-browser.sh
source "$NATIVE_BROWSER_HELPER"

PREFIX="${SMOKE_PREFIX:-unfathomably-peertube-smoke}"
NETWORK="${SMOKE_NETWORK:-$PREFIX-net}"

DB_CONTAINER="${DB_CONTAINER:-$PREFIX-db}"
REDIS_CONTAINER="${REDIS_CONTAINER:-$PREFIX-redis}"
BE_CONTAINER="${BE_CONTAINER:-$PREFIX-be}"
BE_PROXY_CONTAINER="${BE_PROXY_CONTAINER:-$PREFIX-be-proxy}"
PEERTUBE_CONTAINER="${PEERTUBE_CONTAINER:-$PREFIX-peertube}"
PEERTUBE_PROXY_CONTAINER="${PEERTUBE_PROXY_CONTAINER:-$PREFIX-peertube-proxy}"

BE_HOST="${BE_HOST:-unfathomably-peertube.test}"
BE_APP_HOST="${BE_APP_HOST:-unfathomably-peertube-app}"
PEERTUBE_HOST="${PEERTUBE_HOST:-peertube-ref.test}"
PEERTUBE_APP_HOST="${PEERTUBE_APP_HOST:-peertube-app}"

BE_PORT="${BE_PORT:-4661}"
PEERTUBE_PORT="${PEERTUBE_PORT:-4662}"

IMAGE="${UNFATHOMABLY_SMOKE_IMAGE:-${SMOKE_IMAGE:-unfathomably-elixir-smoke:otp29}}"
PEERTUBE_IMAGE="${PEERTUBE_IMAGE:-chocobozzz/peertube:production}"
POSTGRES_IMAGE="${POSTGRES_IMAGE:-postgres:17-alpine}"
REDIS_IMAGE="${REDIS_IMAGE:-redis:8-alpine}"
NGINX_IMAGE="${NGINX_IMAGE:-nginx:1.27-alpine}"

PASSWORD="${SMOKE_USER_PASSWORD:-SmokeTest_01}"
DB_PASSWORD="${SMOKE_DB_PASSWORD:-postgres}"
PEERTUBE_DB_NAME="${PEERTUBE_DB_NAME:-peertube_smoke}"
BE_DB_NAME="${BE_DB_NAME:-unfathomably_peertube_smoke_be}"
KEEP_SMOKE="${KEEP_SMOKE:-0}"
POLL_ATTEMPTS="${SMOKE_POLL_ATTEMPTS:-100}"

configure_peertube_origins() {
    PEERTUBE_PUBLIC_ORIGINS="${PEERTUBE_PUBLIC_ORIGINS:-0}"
    PEERTUBE_RUN_PUBLIC_AUDIT="${PEERTUBE_RUN_PUBLIC_AUDIT:-0}"
    case "$PEERTUBE_PUBLIC_ORIGINS:$PEERTUBE_RUN_PUBLIC_AUDIT" in
        0:0|1:0|1:1) ;;
        *) printf 'Public audit requires PEERTUBE_PUBLIC_ORIGINS=1; both flags must be 0 or 1\n' >&2; return 1 ;;
    esac

    if [ "$PEERTUBE_PUBLIC_ORIGINS" = 1 ]; then
        local be_fields peer_fields alias
        be_fields="$(python3 "$SCRIPT_DIR/unfathomably-smoke-origin.py" --public-https "${SMOKE_BE_ORIGIN:?SMOKE_BE_ORIGIN is required}")" || return 1
        peer_fields="$(python3 "$SCRIPT_DIR/unfathomably-smoke-origin.py" --public-https "${PEERTUBE_ORIGIN:?PEERTUBE_ORIGIN is required}")" || return 1
        IFS=$'\t' read -r _ BE_HOST _ BE_ORIGIN <<<"$be_fields"
        IFS=$'\t' read -r _ PEERTUBE_HOST _ PEERTUBE_ORIGIN <<<"$peer_fields"
        [ "$BE_ORIGIN" != "$PEERTUBE_ORIGIN" ] || { printf 'PeerTube smoke origins must differ\n' >&2; return 1; }
        SMOKE_BIND_ADDRESS="$(python3 "$SCRIPT_DIR/unfathomably-smoke-origin.py" --bind "${SMOKE_BIND_ADDRESS:?An explicit LAN bind is required}")" || return 1
        case "$SMOKE_BIND_ADDRESS" in 127.*) printf 'Public origins require an RFC1918 LAN bind\n' >&2; return 1 ;; esac
        BE_PROXY_ALIAS="${BE_PROXY_ALIAS:-$PREFIX-be-http}"
        PEERTUBE_PROXY_ALIAS="${PEERTUBE_PROXY_ALIAS:-$PREFIX-peertube-http}"
        for alias in "$BE_PROXY_ALIAS" "$PEERTUBE_PROXY_ALIAS"; do
            if [[ ! "$alias" =~ ^[a-z][a-z0-9.-]*$ ]] || [ "$alias" = "$BE_HOST" ] || [ "$alias" = "$PEERTUBE_HOST" ]; then
                printf 'Docker proxy aliases must be private names, not public origins\n' >&2
                return 1
            fi
        done
        [ "$BE_PROXY_ALIAS" != "$PEERTUBE_PROXY_ALIAS" ] || return 1
        PEERTUBE_PREVENT_SSRF=true
        PEERTUBE_BE_ALLOWLIST='[]'
    else
        BE_ORIGIN="https://$BE_HOST"
        PEERTUBE_ORIGIN="https://$PEERTUBE_HOST"
        SMOKE_BIND_ADDRESS=127.0.0.1
        BE_PROXY_ALIAS="$BE_HOST"
        PEERTUBE_PROXY_ALIAS="$PEERTUBE_HOST"
        PEERTUBE_PREVENT_SSRF=false
        PEERTUBE_BE_ALLOWLIST="[\"$PEERTUBE_HOST\"]"
    fi
}

# Keep validation ahead of work-directory allocation, traps and all Docker calls.
configure_peertube_origins || exit 1
if [ "${PEERTUBE_SMOKE_VALIDATE_ORIGINS:-0}" = 1 ]; then
    printf '{"public":%s,"be_host":"%s","peer_host":"%s","bind":"%s","be_alias":"%s","peer_alias":"%s","ssrf":%s}\n' \
        "$PEERTUBE_PUBLIC_ORIGINS" "$BE_HOST" "$PEERTUBE_HOST" "$SMOKE_BIND_ADDRESS" "$BE_PROXY_ALIAS" "$PEERTUBE_PROXY_ALIAS" "$PEERTUBE_PREVENT_SSRF"
    exit 0
fi

WORK_DIR="${SMOKE_WORK_DIR:-}"
if [ -z "$WORK_DIR" ]; then
    WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/unfathomably-peertube-smoke.XXXXXX")"
fi

BE_BASE="http://127.0.0.1:$BE_PORT"
PEERTUBE_BASE="http://127.0.0.1:$PEERTUBE_PORT"
if [ "$PEERTUBE_PUBLIC_ORIGINS" = 1 ]; then
    BE_BASE="$BE_ORIGIN"
    PEERTUBE_BASE="$PEERTUBE_ORIGIN"
fi

BE_SECRET="$WORK_DIR/be/dev.secret.exs"
BE_NGINX_CONF="$WORK_DIR/be-nginx/default.conf"
BE_CERT_DIR="$WORK_DIR/be-certs"
PEERTUBE_ENV="$WORK_DIR/peertube/.env"
PEERTUBE_NGINX_CONF="$WORK_DIR/peertube-nginx/default.conf"
PEERTUBE_CERT_DIR="$WORK_DIR/peertube-certs"
PEERTUBE_DATA_DIR="$WORK_DIR/peertube-data"
PEERTUBE_CONFIG_DIR="$WORK_DIR/peertube-config"
SMOKE_CA_DIR="$WORK_DIR/smoke-ca"
SMOKE_CA_KEY="$SMOKE_CA_DIR/ca.key"
SMOKE_CA_CERT="$SMOKE_CA_DIR/ca.crt"
PEERTUBE_FE_ROOT="${PEERTUBE_FE_ROOT:-$SCRIPT_DIR/../../unfathomably-fe}"
PEERTUBE_FE_CONTAINER="${PREFIX}-fe"
PEERTUBE_FE_BUILD_ROOT="$WORK_DIR/unfathomably-fe-build"
PEERTUBE_FE_DIST="$WORK_DIR/unfathomably-fe-dist"
PEERTUBE_FE_CONFIG="$WORK_DIR/unfathomably-fe-nginx.conf"
PEERTUBE_PLAYWRIGHT_VERSION="${PEERTUBE_PLAYWRIGHT_VERSION:-1.62.1}"
PEERTUBE_BE_DOCKER_ARGS=()

configure_peertube_media_runtime() {
    PEERTUBE_BE_DOCKER_ARGS=()
    case "${UNFATHOMABLY_SMOKE_NESTED_MEDIA:-0}" in
        0)
            ;;
        1)
            # A private QA parent must permit the decoder to create its own
            # namespaces and private /proc. The decoder's grants, seccomp,
            # credential clearing, and network isolation remain unchanged.
            PEERTUBE_BE_DOCKER_ARGS=(
                --security-opt seccomp=unconfined
                --security-opt apparmor=unconfined
                --security-opt systempaths=unconfined
            )
            ;;
        *)
            printf 'UNFATHOMABLY_SMOKE_NESTED_MEDIA must be 0 or 1\n' >&2
            return 2
            ;;
    esac
}

probe_peertube_media_runtime() {
    if [ "${#PEERTUBE_BE_DOCKER_ARGS[@]}" -eq 0 ]; then
        return 0
    fi

    docker run --rm --network none --cpus 1 --memory 256m \
        "${PEERTUBE_BE_DOCKER_ARGS[@]}" \
        -v "$BE_ROOT/priv:/qa-media:ro" \
        "$IMAGE" timeout --signal=KILL 20s \
        python3 -I /qa-media/media_sandbox.py -- \
        /usr/bin/ffprobe -v error -show_program_version >/dev/null
}

log() {
    printf '\n==> %s\n' "$*"
}

fail() {
    printf 'ERROR: %s\n' "$*" >&2
    dump_logs
    exit 1
}

dump_logs() {
    for container in \
        "$PEERTUBE_FE_CONTAINER" \
        "$BE_CONTAINER" \
        "$BE_PROXY_CONTAINER" \
        "$PEERTUBE_CONTAINER" \
        "$PEERTUBE_PROXY_CONTAINER" \
        "$DB_CONTAINER" \
        "$REDIS_CONTAINER"; do
        if docker inspect "$container" >/dev/null 2>&1; then
            printf '\n--- docker logs --tail 180 %s ---\n' "$container" >&2
            docker logs --tail 180 "$container" >&2 || true
        fi
    done
}

cleanup() {
    if [ "$KEEP_SMOKE" = "1" ]; then
        cat <<EOF

Smoke containers preserved because KEEP_SMOKE=1.
Unfathomably: $BE_BASE      (federated host: $BE_HOST)
PeerTube:      $PEERTUBE_BASE  (federated host: $PEERTUBE_HOST)
Work dir:      $WORK_DIR
EOF
        return
    fi

    native_workflow_cleanup_frontend "$PEERTUBE_FE_CONTAINER"

    docker rm -f -v \
        "$PEERTUBE_PROXY_CONTAINER" \
        "$PEERTUBE_CONTAINER" \
        "$BE_PROXY_CONTAINER" \
        "$BE_CONTAINER" \
        "$REDIS_CONTAINER" \
        "$DB_CONTAINER" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true

    if ! rm -rf "$WORK_DIR" >/dev/null 2>&1; then
        docker run --rm \
            -v "$WORK_DIR:/work" \
            --entrypoint sh \
            "$NGINX_IMAGE" \
            -c 'find /work -mindepth 1 -exec rm -rf {} +' >/dev/null 2>&1 || true
        rmdir "$WORK_DIR" >/dev/null 2>&1 || true
    fi
}

run_peertube_browser() {
    native_workflow_run_browser \
        "$NETWORK" \
        "http://$PEERTUBE_FE_CONTAINER:8080" \
        "$PEERTUBE_BROWSER_DRIVER" \
        "$PEERTUBE_PLAYWRIGHT_VERSION" \
        "mcr.microsoft.com/playwright:v${PEERTUBE_PLAYWRIGHT_VERSION}-noble" \
        -e "PEERTUBE_VERIFY_PUBLIC_TLS=$PEERTUBE_PUBLIC_ORIGINS" \
        "$@"
}

trap cleanup EXIT

random_hex() {
    openssl rand -hex "$1"
}

urlencode() {
    python3 - "$1" <<'PY'
import sys
import urllib.parse

print(urllib.parse.quote(sys.argv[1], safe=""))
PY
}

json_get() {
    local json="$1"
    local path="$2"

    JSON_PAYLOAD="$json" python3 - "$path" <<'PY'
import json
import os
import sys

data = json.loads(os.environ["JSON_PAYLOAD"])
value = data

for part in sys.argv[1].split("."):
    if part == "":
        continue

    if isinstance(value, list):
        value = value[int(part)]
    else:
        value = value[part]

if isinstance(value, (dict, list)):
    print(json.dumps(value))
elif value is None:
    print("")
else:
    print(value)
PY
}

json_get_optional() {
    local json="$1"
    local path="$2"

    JSON_PAYLOAD="$json" python3 - "$path" <<'PY'
import json
import os
import sys

try:
    data = json.loads(os.environ["JSON_PAYLOAD"])
    value = data

    for part in sys.argv[1].split("."):
        if part == "":
            continue

        if isinstance(value, list):
            value = value[int(part)]
        else:
            value = value[part]
except Exception:
    value = ""

if isinstance(value, (dict, list)):
    print(json.dumps(value))
elif value is None:
    print("")
else:
    print(value)
PY
}

json_matches() {
    local json="$1"
    local expr="$2"

    JSON_PAYLOAD="$json" python3 - "$expr" <<'PY'
import json
import os
import sys

expr = sys.argv[1]
data = json.loads(os.environ["JSON_PAYLOAD"])
helpers = {"any": any, "all": all, "len": len, "str": str, "int": int}

# Comprehensions resolve names in the expression's globals, not eval's locals.
# Keep the same explicit helper set while making data visible in nested scopes.
namespace = {"__builtins__": {}, "data": data, **helpers}
if not eval(expr, namespace):
    raise SystemExit(1)
PY
}

json_assert() {
    local json="$1"
    local expr="$2"
    local message="$3"

    if ! json_matches "$json" "$expr" >/dev/null; then
        printf '%s\n' "$json" >&2
        fail "$message"
    fi
}

http_form() {
    local method="$1"
    local url="$2"
    local token="$3"
    local expected="$4"
    shift 4

    local tmp code
    tmp="$(mktemp)"

    local args=(-sS -X "$method" -o "$tmp" -w "%{http_code}")
    if [ -n "$token" ]; then
        args+=(-H "Authorization: Bearer $token")
    fi
    for field in "$@"; do
        args+=(--data-urlencode "$field")
    done
    args+=("$url")

    code="$(curl "${args[@]}")" || {
        cat "$tmp" >&2 || true
        rm -f "$tmp"
        fail "curl failed for $method $url"
    }

    if [ "$code" != "$expected" ]; then
        cat "$tmp" >&2 || true
        rm -f "$tmp"
        fail "Unexpected HTTP $code for $method $url (expected $expected)"
    fi

    cat "$tmp"
    rm -f "$tmp"
}

http_status() {
    local method="$1"
    local url="$2"
    local token="$3"
    local expected="$4"

    local tmp code
    tmp="$(mktemp)"

    local args=(-sS -X "$method" -o "$tmp" -w "%{http_code}")
    if [ -n "$token" ]; then
        args+=(-H "Authorization: Bearer $token")
    fi
    args+=("$url")

    code="$(curl "${args[@]}")" || code="000"
    HTTP_STATUS_CODE="$code"
    HTTP_STATUS_BODY="$(head -c 512 "$tmp" | tr '\n' ' ')"

    if [ "$code" != "$expected" ]; then
        cat "$tmp" >&2 || true
        rm -f "$tmp"
        return 1
    fi

    rm -f "$tmp"
    return 0
}

peertube_request() {
    local method="$1"
    local path="$2"
    local token="$3"
    local expected="$4"
    local body="${5:-}"
    local accept="${6:-application/json}"

    local tmp code
    tmp="$(mktemp)"

    local args=(
        -sS
        -X "$method"
        -H "Host: $PEERTUBE_HOST"
        -H "Content-Type: application/json"
        -H "Accept: $accept"
        -o "$tmp"
        -w "%{http_code}"
    )

    if [ -n "$token" ]; then
        args+=(-H "Authorization: Bearer $token")
    fi

    if [ -n "$body" ]; then
        args+=(-d "$body")
    fi

    args+=("$PEERTUBE_BASE$path")

    code="$(curl "${args[@]}")" || {
        cat "$tmp" >&2 || true
        rm -f "$tmp"
        fail "curl failed for PeerTube $method $path"
    }

    if [ "$code" != "$expected" ]; then
        cat "$tmp" >&2 || true
        rm -f "$tmp"
        fail "Unexpected PeerTube HTTP $code for $method $path (expected $expected)"
    fi

    cat "$tmp"
    rm -f "$tmp"
}

peertube_try_request() {
    local method="$1"
    local path="$2"
    local token="$3"
    local body="${4:-}"

    local tmp code
    tmp="$(mktemp)"

    local args=(
        -sS
        -X "$method"
        -H "Host: $PEERTUBE_HOST"
        -H "Content-Type: application/json"
        -o "$tmp"
        -w "%{http_code}"
    )

    if [ -n "$token" ]; then
        args+=(-H "Authorization: Bearer $token")
    fi

    if [ -n "$body" ]; then
        args+=(-d "$body")
    fi

    args+=("$PEERTUBE_BASE$path")

    code="$(curl "${args[@]}")" || code="000"
    printf '%s\n' "$code"
    cat "$tmp"
    rm -f "$tmp"
}

peertube_form() {
    local path="$1"
    local expected="$2"
    shift 2

    local tmp code
    tmp="$(mktemp)"

    local args=(
        -sS
        -X POST
        -H "Host: $PEERTUBE_HOST"
        -o "$tmp"
        -w "%{http_code}"
    )

    for field in "$@"; do
        args+=(--data-urlencode "$field")
    done

    args+=("$PEERTUBE_BASE$path")

    code="$(curl "${args[@]}")" || {
        cat "$tmp" >&2 || true
        rm -f "$tmp"
        fail "curl failed for PeerTube POST $path"
    }

    if [ "$code" != "$expected" ]; then
        cat "$tmp" >&2 || true
        rm -f "$tmp"
        fail "Unexpected PeerTube HTTP $code for POST $path (expected $expected)"
    fi

    cat "$tmp"
    rm -f "$tmp"
}

peertube_upload() {
    local file="$1"
    local channel_id="$2"
    local name="$3"

    local tmp code
    tmp="$(mktemp)"

    code="$(
        curl -sS \
            -X POST \
            -H "Host: $PEERTUBE_HOST" \
            -H "Authorization: Bearer $PEERTUBE_TOKEN" \
            -o "$tmp" \
            -w "%{http_code}" \
            -F "videofile=@$file;type=video/mp4" \
            -F "channelId=$channel_id" \
            -F "name=$name" \
            -F "privacy=1" \
            "$PEERTUBE_BASE/api/v1/videos/upload"
    )" || {
        cat "$tmp" >&2 || true
        rm -f "$tmp"
        fail "curl failed for PeerTube upload"
    }

    if [ "$code" != "200" ]; then
        cat "$tmp" >&2 || true
        rm -f "$tmp"
        fail "Unexpected PeerTube HTTP $code for video upload"
    fi

    cat "$tmp"
    rm -f "$tmp"
}

poll_json_assert() {
    local method="$1"
    local url="$2"
    local token="$3"
    local expected="$4"
    local expr="$5"
    local message="$6"
    local attempts="${7:-$POLL_ATTEMPTS}"
    local delay="${8:-2}"
    local result=""

    for _ in $(seq 1 "$attempts"); do
        result="$(http_form "$method" "$url" "$token" "$expected" || true)"

        if [ -n "$result" ] && json_matches "$result" "$expr" >/dev/null 2>&1; then
            printf '%s\n' "$result"
            return 0
        fi

        sleep "$delay"
    done

    printf '%s\n' "$result" >&2
    fail "Polling timed out: $message"
}

poll_peertube_json_assert() {
    local method="$1"
    local path="$2"
    local token="$3"
    local expected="$4"
    local expr="$5"
    local message="$6"
    local attempts="${7:-$POLL_ATTEMPTS}"
    local delay="${8:-2}"
    local body="${9:-}"
    local accept="${10:-application/json}"
    local result=""

    for _ in $(seq 1 "$attempts"); do
        result="$(
            peertube_request \
                "$method" \
                "$path" \
                "$token" \
                "$expected" \
                "$body" \
                "$accept" || true
        )"

        if [ -n "$result" ] && json_matches "$result" "$expr" >/dev/null 2>&1; then
            printf '%s\n' "$result"
            return 0
        fi

        sleep "$delay"
    done

    printf '%s\n' "$result" >&2
    fail "Polling timed out: $message"
}

poll_http_status() {
    local method="$1"
    local url="$2"
    local token="$3"
    local expected="$4"
    local message="$5"
    local attempts="${6:-$POLL_ATTEMPTS}"
    local delay="${7:-2}"
    local last_status="unknown"

    for _ in $(seq 1 "$attempts"); do
        if http_status "$method" "$url" "$token" "$expected" >/dev/null 2>&1; then
            return 0
        fi

        last_status="${HTTP_STATUS_CODE:-unknown}"

        sleep "$delay"
    done

    fail "Polling timed out: $message (expected HTTP $expected, last response HTTP $last_status; body=${HTTP_STATUS_BODY:-<empty>})"
}

poll_peertube_comment_id_by_text() {
    local video_uuid="$1"
    local text="$2"
    local message="$3"
    local result id

    for _ in $(seq 1 "$POLL_ATTEMPTS"); do
        result="$(peertube_request GET "/api/v1/videos/$video_uuid/comment-threads" "$PEERTUBE_TOKEN" 200 || true)"

        id="$(
            JSON_PAYLOAD="$result" MATCH_TEXT="$text" python3 - <<'PY' || true
import json
import os

data = json.loads(os.environ["JSON_PAYLOAD"])
needle = os.environ["MATCH_TEXT"]

def visit(comment):
    if not comment:
        return None

    if not comment.get("isDeleted") and needle in json.dumps(comment, sort_keys=True):
        return comment.get("id")

    return None

for item in data.get("data", []):
    result = visit(item)
    if result:
        print(result)
        raise SystemExit(0)

raise SystemExit(1)
PY
        )"

        if [ -n "$id" ]; then
            printf '%s\n' "$id"
            return 0
        fi

        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

poll_peertube_comment_absent_or_deleted() {
    local video_uuid="$1"
    local comment_id="$2"
    local message="$3"
    local result ok

    for _ in $(seq 1 "$POLL_ATTEMPTS"); do
        result="$(peertube_request GET "/api/v1/videos/$video_uuid/comment-threads" "$PEERTUBE_TOKEN" 200 || true)"

        ok="$(
            JSON_PAYLOAD="$result" COMMENT_ID="$comment_id" python3 - <<'PY' || true
import json
import os

data = json.loads(os.environ["JSON_PAYLOAD"])
comment_id = str(os.environ["COMMENT_ID"])

for item in data.get("data", []):
    if str(item.get("id")) == comment_id:
        if item.get("isDeleted"):
            print("ok")
            raise SystemExit(0)

        raise SystemExit(1)

print("ok")
PY
        )"

        if [ "$ok" = "ok" ]; then
            return 0
        fi

        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

resolve_be_status_id() {
    local uri="$1"
    local token="$2"
    local message="$3"
    local result

    result="$(
        poll_json_assert GET \
            "$BE_BASE/api/v2/search?resolve=true&type=statuses&q=$(urlencode "$uri")" \
            "$token" \
            200 \
            'len(data.get("statuses", [])) >= 1' \
            "$message" \
            120 \
            2
    )"

    json_get "$result" statuses.0.id
}

resolve_be_context_status_id() {
    local parent_id="$1"
    local uri="$2"
    local token="$3"
    local message="$4"
    local result id

    for _ in $(seq 1 "$POLL_ATTEMPTS"); do
        result="$(http_form GET "$BE_BASE/api/v1/statuses/$parent_id/context" "$token" 200 || true)"

        id="$(
            JSON_PAYLOAD="$result" TARGET_URI="$uri" python3 - <<'PY' || true
import json
import os

data = json.loads(os.environ["JSON_PAYLOAD"])
target = os.environ["TARGET_URI"]

for status in data.get("ancestors", []) + data.get("descendants", []):
    if status.get("uri") == target or status.get("url") == target:
        print(status["id"])
        raise SystemExit(0)

raise SystemExit(1)
PY
        )"

        if [ -n "$id" ]; then
            printf '%s\n' "$id"
            return 0
        fi

        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

write_smoke_ca() {
    if ! command -v openssl >/dev/null 2>&1; then
        fail "openssl is required to create the PeerTube smoke certificate authority"
    fi

    mkdir -p "$SMOKE_CA_DIR"

    openssl req \
        -x509 \
        -nodes \
        -newkey rsa:2048 \
        -keyout "$SMOKE_CA_KEY" \
        -out "$SMOKE_CA_CERT" \
        -days 2 \
        -subj "/CN=Unfathomably PeerTube Smoke CA" \
        -addext "basicConstraints=critical,CA:TRUE" \
        -addext "keyUsage=critical,keyCertSign,cRLSign" \
        >/dev/null 2>&1
}

write_tls_cert() {
    local host="$1"
    local key="$2"
    local cert="$3"
    local request="${cert}.csr"
    local extensions="${cert}.ext"

    openssl req \
        -nodes \
        -newkey rsa:2048 \
        -keyout "$key" \
        -out "$request" \
        -subj "/CN=$host" \
        >/dev/null 2>&1

    cat >"$extensions" <<EOF
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:$host
EOF

    openssl x509 \
        -req \
        -in "$request" \
        -CA "$SMOKE_CA_CERT" \
        -CAkey "$SMOKE_CA_KEY" \
        -set_serial "0x$(random_hex 16)" \
        -out "$cert" \
        -days 2 \
        -sha256 \
        -extfile "$extensions" \
        >/dev/null 2>&1

    rm -f "$request" "$extensions"
}

write_be_secret() {
    local secret_key_base signing_salt

    secret_key_base="$(python3 - <<'PY'
import secrets
print(secrets.token_urlsafe(96))
PY
)"
    signing_salt="$(python3 - <<'PY'
import secrets
print(secrets.token_urlsafe(12))
PY
)"

    mkdir -p "$(dirname "$BE_SECRET")" "$WORK_DIR/be/uploads" "$WORK_DIR/be/static"

    cat >"$BE_SECRET" <<EOF
import Config

config :pleroma, Pleroma.Web.Endpoint,
  http: [ip: {0, 0, 0, 0}, port: 4000, protocol_options: [max_request_line_length: 8192]],
  url: [scheme: "https", host: "$BE_HOST", port: 443],
  secret_key_base: "$secret_key_base",
  live_view: [signing_salt: "$signing_salt"],
  code_reloader: false,
  live_reload: false,
  watchers: [],
  server: true

config :pleroma, :instance,
  name: "Unfathomably PeerTube Smoke",
  email: "admin@$BE_HOST",
  notify_email: "admin@$BE_HOST",
  limit: 5000,
  registrations_open: true,
  public: true

config :pleroma, Pleroma.Repo,
  username: "postgres",
  password: "$DB_PASSWORD",
  hostname: "$DB_CONTAINER",
  database: "$BE_DB_NAME",
  pool_size: 10

config :pleroma, :media_proxy, enabled: false
config :pleroma, Pleroma.Uploaders.Local, uploads: "$WORK_DIR/be/uploads"
config :pleroma, :instance, static_dir: "$WORK_DIR/be/static"
config :pleroma, :http, private_address_allowlist: $PEERTUBE_BE_ALLOWLIST
config :pleroma, :frontend_configurations, soapbox_fe: %{}
config :pleroma, :database, rum_enabled: false
config :pleroma, configurable_from_database: false
config :pleroma, :rate_limit, nil
config :pleroma, :modules, runtime_dir: "$WORK_DIR/runtime-$BE_HOST"
config :pleroma, Pleroma.ScheduledActivity, daily_user_limit: 1000, total_user_limit: 10000
EOF
}

write_be_proxy_config() {
    mkdir -p "$(dirname "$BE_NGINX_CONF")" "$BE_CERT_DIR"
    write_tls_cert "$BE_HOST" "$BE_CERT_DIR/be.key" "$BE_CERT_DIR/be.crt"

    cat >"$BE_NGINX_CONF" <<EOF
server {
    listen 80;
    server_name _;

    location / {
        proxy_pass http://$BE_APP_HOST:4000;
        proxy_http_version 1.1;
        proxy_set_header Host $BE_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-Ssl on;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}

server {
    listen 443 ssl;
    server_name _;

    ssl_certificate /etc/nginx/certs/be.crt;
    ssl_certificate_key /etc/nginx/certs/be.key;

    location / {
        proxy_pass http://$BE_APP_HOST:4000;
        proxy_http_version 1.1;
        proxy_set_header Host $BE_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-Ssl on;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
EOF
}

write_peertube_files() {
    mkdir -p "$(dirname "$PEERTUBE_ENV")" "$(dirname "$PEERTUBE_NGINX_CONF")" "$PEERTUBE_CERT_DIR" "$PEERTUBE_DATA_DIR" "$PEERTUBE_CONFIG_DIR"
    chmod 777 "$PEERTUBE_DATA_DIR" "$PEERTUBE_CONFIG_DIR"
    write_tls_cert "$PEERTUBE_HOST" "$PEERTUBE_CERT_DIR/peertube.key" "$PEERTUBE_CERT_DIR/peertube.crt"

    cat >"$PEERTUBE_ENV" <<EOF
PEERTUBE_LISTEN_HOSTNAME=0.0.0.0
PEERTUBE_LISTEN_PORT=9000
PEERTUBE_WEBSERVER_HOSTNAME=$PEERTUBE_HOST
PEERTUBE_WEBSERVER_PORT=443
PEERTUBE_WEBSERVER_HTTPS=true
PEERTUBE_TRUST_PROXY=["127.0.0.1","loopback","172.16.0.0/12"]
PEERTUBE_SECRET=$(random_hex 32)
PEERTUBE_ADMIN_EMAIL=admin@$PEERTUBE_HOST

PEERTUBE_DB_HOSTNAME=$DB_CONTAINER
PEERTUBE_DB_NAME=$PEERTUBE_DB_NAME
PEERTUBE_DB_USERNAME=postgres
PEERTUBE_DB_PASSWORD=$DB_PASSWORD
PEERTUBE_DB_SSL=false

PEERTUBE_REDIS_HOSTNAME=$REDIS_CONTAINER
PEERTUBE_REDIS_PORT=6379

PEERTUBE_SMTP_HOSTNAME=localhost
PEERTUBE_SMTP_PORT=25
PEERTUBE_SMTP_FROM=noreply@$PEERTUBE_HOST
PEERTUBE_SMTP_TLS=false
PEERTUBE_SMTP_DISABLE_STARTTLS=true

PEERTUBE_SIGNUP_ENABLED=false
PEERTUBE_FEDERATION_ENABLED=true
PEERTUBE_FEDERATION_PREVENT_SSRF=$PEERTUBE_PREVENT_SSRF
PEERTUBE_FEDERATION_VIDEOS_FEDERATE_UNLISTED=true
PEERTUBE_PEERTUBE_CHECK_LATEST_VERSION_ENABLED=false
PEERTUBE_TRANSCODING_ENABLED=false
PEERTUBE_TRANSCODING_WEB_VIDEOS_ENABLED=false
PEERTUBE_TRANSCODING_HLS_ENABLED=false
PEERTUBE_LIVE_ENABLED=false
PEERTUBE_CONTACT_FORM_ENABLED=false
PEERTUBE_USER_VIDEO_QUOTA=-1
PEERTUBE_LOG_LEVEL=info
EOF

    cat >"$PEERTUBE_NGINX_CONF" <<EOF
server {
    listen 80;
    server_name _;
    client_max_body_size 50m;

    location / {
        proxy_pass http://$PEERTUBE_APP_HOST:9000;
        proxy_http_version 1.1;
        proxy_set_header Host $PEERTUBE_HOST;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-Ssl on;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}

server {
    listen 443 ssl;
    server_name _;
    client_max_body_size 50m;

    ssl_certificate /etc/nginx/certs/peertube.crt;
    ssl_certificate_key /etc/nginx/certs/peertube.key;

    location / {
        proxy_pass http://$PEERTUBE_APP_HOST:9000;
        proxy_http_version 1.1;
        proxy_set_header Host $PEERTUBE_HOST;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-Ssl on;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
EOF
}

docker_run_mix() {
    local name="$1"
    shift

    local log_file="$WORK_DIR/$name.log"

    if ! docker run --rm \
        --name "$name" \
        --network "$NETWORK" \
        -e MIX_ENV=dev \
        -e MIX_HOME=/tmp/mix \
        -e HEX_HOME=/tmp/hex \
        -v "$BE_ROOT:/work" \
        -v "$BE_SECRET:/work/config/dev.secret.exs:ro" \
        "$IMAGE" \
        bash -lc "set -euo pipefail; cd /work; git config --global --add safe.directory /work >/dev/null 2>&1 || true; mix local.hex --force >/dev/null; mix local.rebar --force >/dev/null; mix deps.get >/dev/null; $*" \
        >"$log_file" 2>&1; then
        cat "$log_file" >&2 || true
        fail "mix command failed in $name"
    fi
}

prepare_database() {
    local database="$1"

    docker exec "$DB_CONTAINER" psql -U postgres -v ON_ERROR_STOP=1 \
        -c "CREATE DATABASE $database;" >/dev/null
}

create_be_user() {
    local nickname="$1"
    local email="$2"

    docker_run_mix "${PREFIX}-user-$nickname" \
        "mix pleroma.user new '$nickname' '$email' --password '$PASSWORD' --assume-yes >/dev/null && mix run -e \"alias Pleroma.{Repo, User}; User.get_by_nickname(\\\"$nickname\\\") |> Ecto.Changeset.change(is_discoverable: true) |> Repo.update!()\" >/dev/null"
}

create_be_token() {
    local username="$1"
    local app token client_id client_secret

    app="$(
        http_form POST "$BE_BASE/api/v1/apps" "" 200 \
            "client_name=peertube-smoke-$username" \
            "redirect_uris=urn:ietf:wg:oauth:2.0:oob" \
            "scopes=read write follow push"
    )"
    client_id="$(json_get "$app" client_id)"
    client_secret="$(json_get "$app" client_secret)"

    token="$(
        http_form POST "$BE_BASE/oauth/token" "" 200 \
            "grant_type=password" \
            "username=$username" \
            "password=$PASSWORD" \
            "client_id=$client_id" \
            "client_secret=$client_secret" \
            "scope=read write follow push"
    )"

    json_get "$token" access_token
}

wait_postgres() {
    local stable=0

    for _ in $(seq 1 80); do
        if docker exec "$DB_CONTAINER" psql -U postgres -d postgres -Atc "select 1" >/dev/null 2>&1; then
            stable=$((stable + 1))

            if [ "$stable" -ge 3 ]; then
                return 0
            fi
        else
            stable=0
        fi

        sleep 1
    done

    fail "PostgreSQL did not become ready"
}

wait_be() {
    for _ in $(seq 1 120); do
        if curl -fsS "$BE_BASE/api/v1/instance" >/dev/null 2>&1; then
            return 0
        fi

        sleep 1
    done

    fail "Timed out waiting for Unfathomably at $BE_BASE"
}

wait_peertube() {
    for _ in $(seq 1 180); do
        if curl -fsS -H "Host: $PEERTUBE_HOST" "$PEERTUBE_BASE/api/v1/config" >/dev/null 2>&1; then
            return 0
        fi

        sleep 2
    done

    fail "Timed out waiting for PeerTube at $PEERTUBE_BASE"
}

peertube_root_password() {
    local password

    for _ in $(seq 1 120); do
        password="$(
            docker logs "$PEERTUBE_CONTAINER" 2>&1 |
                sed -n 's/.*User password: //p' |
                tail -1
        )"

        if [ -n "$password" ]; then
            printf '%s\n' "$password"
            return 0
        fi

        sleep 2
    done

    fail "Could not find PeerTube root password in container logs"
}

create_peertube_token() {
    local root_password="$1"
    local client token client_id client_secret

    client="$(peertube_request GET /api/v1/oauth-clients/local "" 200)"
    client_id="$(json_get "$client" client_id)"
    client_secret="$(json_get "$client" client_secret)"

    token="$(
        peertube_form /api/v1/users/token 200 \
            "client_id=$client_id" \
            "client_secret=$client_secret" \
            "grant_type=password" \
            "response_type=code" \
            "username=root" \
            "password=$root_password"
    )"

    json_get "$token" access_token
}

start_be() {
    docker run -d \
        "${PEERTUBE_BE_DOCKER_ARGS[@]}" \
        --name "$BE_CONTAINER" \
        --hostname "$BE_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$BE_APP_HOST" \
        -e MIX_ENV=dev \
        -e MIX_HOME=/tmp/mix \
        -e HEX_HOME=/tmp/hex \
        -e SSL_CERT_FILE=/tmp/peertube-smoke-ca-bundle.crt \
        -v "$BE_ROOT:/work" \
        -v "$BE_SECRET:/work/config/dev.secret.exs:ro" \
        -v "$SMOKE_CA_CERT:/usr/local/share/ca-certificates/unfathomably-smoke-ca.crt:ro" \
        "$IMAGE" \
        bash -lc 'set -euo pipefail; update-ca-certificates >/dev/null; cat /etc/ssl/certs/ca-certificates.crt /usr/local/share/ca-certificates/unfathomably-smoke-ca.crt >"$SSL_CERT_FILE"; cd /work; git config --global --add safe.directory /work >/dev/null 2>&1 || true; mix local.hex --force >/dev/null; mix local.rebar --force >/dev/null; mix deps.get >/dev/null; exec mix phx.server' \
        >/dev/null
}

start_be_proxy() {
    docker run -d \
        --name "$BE_PROXY_CONTAINER" \
        --hostname "$BE_PROXY_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$BE_PROXY_ALIAS" \
        -p "$SMOKE_BIND_ADDRESS:$BE_PORT:80" \
        -v "$BE_NGINX_CONF:/etc/nginx/conf.d/default.conf:ro" \
        -v "$BE_CERT_DIR:/etc/nginx/certs:ro" \
        "$NGINX_IMAGE" >/dev/null
}

start_peertube() {
    local peer_tls_args=()
    if [ "$PEERTUBE_PUBLIC_ORIGINS" = 0 ]; then
        peer_tls_args=(
            -e NODE_EXTRA_CA_CERTS=/certs/unfathomably-smoke-ca.crt
            -e SSL_CERT_FILE=/certs/unfathomably-smoke-ca.crt
            -v "$SMOKE_CA_CERT:/certs/unfathomably-smoke-ca.crt:ro"
        )
    fi

    docker run -d \
        --name "$PEERTUBE_CONTAINER" \
        --hostname "$PEERTUBE_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$PEERTUBE_APP_HOST" \
        --env-file "$PEERTUBE_ENV" \
        "${peer_tls_args[@]}" \
        -v "$PEERTUBE_DATA_DIR:/data" \
        -v "$PEERTUBE_CONFIG_DIR:/config" \
        "$PEERTUBE_IMAGE" >/dev/null

    docker run -d \
        --name "$PEERTUBE_PROXY_CONTAINER" \
        --hostname "$PEERTUBE_PROXY_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$PEERTUBE_PROXY_ALIAS" \
        -p "$SMOKE_BIND_ADDRESS:$PEERTUBE_PORT:80" \
        -v "$PEERTUBE_NGINX_CONF:/etc/nginx/conf.d/default.conf:ro" \
        -v "$PEERTUBE_CERT_DIR:/etc/nginx/certs:ro" \
        "$NGINX_IMAGE" >/dev/null
}

create_smoke_video_file() {
    local file="$PEERTUBE_DATA_DIR/smoke.mp4"

    docker exec "$PEERTUBE_CONTAINER" \
        ffmpeg \
        -y \
        -f lavfi \
        -i testsrc=size=160x90:rate=2:duration=8 \
        -f lavfi \
        -i anullsrc=channel_layout=mono:sample_rate=8000 \
        -shortest \
        -c:v libx264 \
        -pix_fmt yuv420p \
        -c:a aac \
        /data/smoke.mp4 >/dev/null 2>&1 || fail "Could not generate PeerTube smoke video"

    if [ ! -s "$file" ]; then
        fail "PeerTube smoke video was not generated at $file"
    fi

    printf '%s\n' "$file"
}

try_peertube_follow_be_group() {
    local handle="$1"
    local result code body followers

    result="$(peertube_try_request POST /api/v1/server/following "$PEERTUBE_TOKEN" "{\"handles\":[\"$handle\"]}")"
    code="$(printf '%s\n' "$result" | head -1)"
    body="$(printf '%s\n' "$result" | tail -n +2)"

    if [ "$code" = "204" ]; then
        for _ in $(seq 1 "$POLL_ATTEMPTS"); do
            followers="$(http_form GET "$BE_BASE/users/$BE_GROUP_NAME/followers?page=1" "$ALICE_TOKEN" 200 || true)"

            if [ -n "$followers" ] && \
                json_matches "$followers" \
                    "any(actor in ['$PEERTUBE_SERVER_AP_ID', '$PEERTUBE_CHANNEL_AP_ID'] for actor in ((data.get('orderedItems') or []) + (data.get('items') or []) + (data.get('results') or [])))" >/dev/null 2>&1; then
                printf 'followed\n'
                return 0
            fi

            sleep 2
        done

        printf 'unsupported\n'
        printf 'PeerTube queued the Unfathomably Group follow but neither its server service actor nor channel actor appeared in the local followers collection.\n' >&2
        return 0
    fi

    printf 'unsupported\n'
    printf 'PeerTube did not follow Unfathomably Group handle %s through the stock server-follow API. HTTP %s: %s\n' "$handle" "$code" "$body" >&2
    return 0
}

configure_peertube_media_runtime || exit "$?"
probe_peertube_media_runtime || fail "The nested QA media sandbox preflight failed"

log "Cleaning any previous PeerTube smoke containers"
cleanup

log "Preparing smoke working directories and configs"
mkdir -p "$WORK_DIR"
write_be_secret
write_smoke_ca
write_be_proxy_config
write_peertube_files

log "Creating Docker network, PostgreSQL, and Redis"
docker network create "$NETWORK" >/dev/null

docker run -d \
    --name "$DB_CONTAINER" \
    --network "$NETWORK" \
    -e POSTGRES_PASSWORD="$DB_PASSWORD" \
    "$POSTGRES_IMAGE" >/dev/null

docker run -d \
    --name "$REDIS_CONTAINER" \
    --network "$NETWORK" \
    "$REDIS_IMAGE" >/dev/null

wait_postgres
prepare_database "$BE_DB_NAME"
prepare_database "$PEERTUBE_DB_NAME"

log "Migrating and starting Unfathomably"
docker_run_mix "${PREFIX}-migrate-be" "mix ecto.migrate"
create_be_user alice "alice@$BE_HOST"
start_be
start_be_proxy
wait_be

log "Starting stock PeerTube"
start_peertube
wait_peertube

log "Creating API credentials"
ALICE_TOKEN="$(create_be_token alice)"
PEERTUBE_ROOT_PASSWORD="$(peertube_root_password)"
PEERTUBE_TOKEN="$(create_peertube_token "$PEERTUBE_ROOT_PASSWORD")"

log "Building the current frontend for the native PeerTube workflow"
native_workflow_prepare_frontend \
    "$PEERTUBE_FE_ROOT" \
    "$PEERTUBE_FE_BUILD_ROOT" \
    "$PEERTUBE_FE_DIST"
native_workflow_write_gateway \
    "$PEERTUBE_FE_CONFIG" \
    "$BE_PROXY_CONTAINER" \
    "$BE_HOST"
native_workflow_start_frontend \
    "$PEERTUBE_FE_CONTAINER" \
    "$NETWORK" \
    "$PEERTUBE_FE_DIST" \
    "$PEERTUBE_FE_CONFIG"
native_workflow_wait_frontend "$PEERTUBE_FE_CONTAINER"

log "Creating local Unfathomably group and PeerTube channel"
BE_GROUP_NAME="unfathomably_peertube_smoke"
BE_GROUP="$(
    http_form POST "$BE_BASE/api/v1/groups" "$ALICE_TOKEN" 200 \
        "display_name=Unfathomably PeerTube Smoke" \
        "name=$BE_GROUP_NAME" \
        "note=Open group used by the PeerTube bidirectional smoke harness." \
        "locked=false"
)"
BE_GROUP_ID="$(json_get "$BE_GROUP" id)"
BE_GROUP_AP_ID="$(json_get_optional "$BE_GROUP" ap_id)"
if [ -z "$BE_GROUP_AP_ID" ]; then
    BE_GROUP_AP_ID="$(json_get "$BE_GROUP" url)"
fi

PEERTUBE_CHANNEL_NAME="smokechannel$(date +%s)"
PEERTUBE_CHANNEL="$(
    peertube_request POST /api/v1/video-channels "$PEERTUBE_TOKEN" 200 \
        "{\"name\":\"$PEERTUBE_CHANNEL_NAME\",\"displayName\":\"PeerTube Smoke Channel\"}"
)"
PEERTUBE_CHANNEL_ID="$(json_get "$PEERTUBE_CHANNEL" videoChannel.id)"
PEERTUBE_CHANNEL_AP_ID="https://$PEERTUBE_HOST/video-channels/$PEERTUBE_CHANNEL_NAME"
PEERTUBE_SERVER_AP_ID="https://$PEERTUBE_HOST/accounts/peertube"

log "Following PeerTube channel from Unfathomably"
PEERTUBE_GROUP_SEARCH_URL="$BE_BASE/api/v1/groups/search?q=$(urlencode "$PEERTUBE_CHANNEL_AP_ID")"
poll_json_assert GET \
    "$PEERTUBE_GROUP_SEARCH_URL" \
    "$ALICE_TOKEN" \
    200 \
    'len(data) >= 1 and data[0].get("uri") == "'$PEERTUBE_CHANNEL_AP_ID'"' \
    "Unfathomably resolves the newly created PeerTube channel actor" \
    120 \
    2 >/dev/null
PEERTUBE_GROUP_LOOKUP_URL="$BE_BASE/api/v1/groups/lookup?uri=$(urlencode "$PEERTUBE_CHANNEL_AP_ID")"
BE_REMOTE_PEERTUBE_GROUP="$(
    http_form GET "$PEERTUBE_GROUP_LOOKUP_URL" \
        "$ALICE_TOKEN" \
        200
)"
BE_REMOTE_PEERTUBE_GROUP_ID="$(json_get "$BE_REMOTE_PEERTUBE_GROUP" id)"
BE_JOIN_PEERTUBE="$(
    run_peertube_browser \
        -e "PEERTUBE_TOKEN=$ALICE_TOKEN" \
        -e "PEERTUBE_ACTION=follow" \
        -e "PEERTUBE_GROUP_ID=$BE_REMOTE_PEERTUBE_GROUP_ID"
)"
json_assert "$BE_JOIN_PEERTUBE" \
    'data.get("relationship", {}).get("member") is True or data.get("relationship", {}).get("requested") is True' \
    "Unfathomably could not follow the PeerTube channel actor"

log "Trying PeerTube follow of Unfathomably Group actor"
PEERTUBE_FOLLOWED_BE_GROUP="$(try_peertube_follow_be_group "$BE_GROUP_NAME@$BE_HOST")"
PEERTUBE_ORIGIN_STOCK_STATE="not_tested"
PEERTUBE_ORIGIN_LIFECYCLE="not_tested"
PEERTUBE_ORIGIN_SUMMARY="stock PeerTube did not follow the local channel actor, so outbound application state remains untested"

log "Uploading PeerTube video and resolving it in Unfathomably"
SMOKE_VIDEO_FILE="$(create_smoke_video_file)"
BE_VIDEO_NAME="Unfathomably browser video $(basename "$WORK_DIR")"
BE_VIDEO_AUTHORING="$(
    run_peertube_browser \
        -v "$SMOKE_VIDEO_FILE:/tmp/unfathomably-video.mp4:ro" \
        -e "PEERTUBE_TOKEN=$ALICE_TOKEN" \
        -e "PEERTUBE_ACTION=publish" \
        -e "PEERTUBE_LOCAL_CHANNEL_ID=$BE_GROUP_ID" \
        -e "PEERTUBE_VIDEO_TITLE=$BE_VIDEO_NAME" \
        -e "PEERTUBE_UPLOAD_FILE=/tmp/unfathomably-video.mp4"
)"
json_assert "$BE_VIDEO_AUTHORING" \
    'data.get("localVideoId") and data.get("localVideoUri") and data.get("localVideoChannelId") == "'$BE_GROUP_ID'"' \
    "The visible Unfathomably video authoring workflow did not publish uploaded media"
BE_VIDEO_ID="$(json_get "$BE_VIDEO_AUTHORING" localVideoId)"
BE_VIDEO_STATUS="$(http_form GET "$BE_BASE/api/v1/statuses/$BE_VIDEO_ID" "$ALICE_TOKEN" 200)"
BE_VIDEO_STATUS_ACCT="$(json_get "$BE_VIDEO_STATUS" account.acct)"
json_assert "$BE_VIDEO_STATUS" \
    "data.get('content') and '$BE_VIDEO_NAME' in data.get('content', '') and len(data.get('media_attachments') or []) >= 1" \
    "The browser-authored Unfathomably video was not retained as a playable media status"

if [ "$PEERTUBE_FOLLOWED_BE_GROUP" = "followed" ]; then
    PEERTUBE_VIEW_OF_BE_VIDEO="$(
        poll_peertube_json_assert GET \
            "/api/v1/search/videos?search=$(urlencode "$BE_VIDEO_NAME")" \
            "$PEERTUBE_TOKEN" \
            200 \
            "any(item.get('name') == '$BE_VIDEO_NAME' and (item.get('channel') or {}).get('url') == '$BE_GROUP_AP_ID' for item in (data.get('data') or []))" \
            "PeerTube stores the browser-authored video under its followed Unfathomably channel"
    )" || exit 1
    json_assert "$PEERTUBE_VIEW_OF_BE_VIDEO" \
        "any(item.get('name') == '$BE_VIDEO_NAME' and (item.get('channel') or {}).get('url') == '$BE_GROUP_AP_ID' for item in (data.get('data') or []))" \
        "PeerTube did not retain native channel attribution for the Unfathomably video"
    PEERTUBE_ORIGIN_STOCK_STATE="passed"

    log "Testing PeerTube Like and Undo Like on the imported Unfathomably video"
    PEERTUBE_VIEW_OF_BE_VIDEO_ID="$(JSON_PAYLOAD="$PEERTUBE_VIEW_OF_BE_VIDEO" VIDEO_NAME="$BE_VIDEO_NAME" python3 - <<'PY'
import json
import os
rows = json.loads(os.environ["JSON_PAYLOAD"]).get("data", [])
matches = [row for row in rows if row.get("name") == os.environ["VIDEO_NAME"]]
if len(matches) != 1 or not matches[0].get("id"):
    raise SystemExit("Expected exactly one imported local video")
print(matches[0]["id"])
PY
)"
    peertube_request PUT "/api/v1/videos/$PEERTUBE_VIEW_OF_BE_VIDEO_ID/rate" \
        "$PEERTUBE_TOKEN" 204 '{"rating":"like"}' >/dev/null
    poll_json_assert GET "$BE_BASE/api/v1/statuses/$BE_VIDEO_ID" "$ALICE_TOKEN" 200 \
        'int(data.get("favourites_count") or 0) >= 1' \
        "Unfathomably receives PeerTube Like on its authored video" >/dev/null
    peertube_request PUT "/api/v1/videos/$PEERTUBE_VIEW_OF_BE_VIDEO_ID/rate" \
        "$PEERTUBE_TOKEN" 204 '{"rating":"none"}' >/dev/null
    poll_json_assert GET "$BE_BASE/api/v1/statuses/$BE_VIDEO_ID" "$ALICE_TOKEN" 200 \
        'int(data.get("favourites_count") or 0) == 0' \
        "Unfathomably receives PeerTube Undo Like on its authored video" >/dev/null

    log "Testing PeerTube comment and Delete on the imported Unfathomably video"
    PEERTUBE_ORIGIN_COMMENT="$(peertube_request POST \
        "/api/v1/videos/$PEERTUBE_VIEW_OF_BE_VIDEO_ID/comment-threads" \
        "$PEERTUBE_TOKEN" 200 \
        "{\"text\":\"PeerTube reply on the authored Unfathomably video $(basename "$WORK_DIR")\"}")"
    PEERTUBE_ORIGIN_COMMENT_ID="$(json_get "$PEERTUBE_ORIGIN_COMMENT" comment.id)"
    PEERTUBE_ORIGIN_COMMENT_URL="$(json_get "$PEERTUBE_ORIGIN_COMMENT" comment.url)"
    BE_ORIGIN_COMMENT_ID="$(resolve_be_context_status_id "$BE_VIDEO_ID" \
        "$PEERTUBE_ORIGIN_COMMENT_URL" "$ALICE_TOKEN" \
        "Unfathomably receives PeerTube comment under its authored video")"
    BE_ORIGIN_COMMENT="$(http_form GET "$BE_BASE/api/v1/statuses/$BE_ORIGIN_COMMENT_ID" "$ALICE_TOKEN" 200)"
    json_assert "$BE_ORIGIN_COMMENT" \
        'data.get("in_reply_to_id") == "'$BE_VIDEO_ID'"' \
        "PeerTube comment did not retain the locally authored video parent"
    peertube_request DELETE \
        "/api/v1/videos/$PEERTUBE_VIEW_OF_BE_VIDEO_ID/comments/$PEERTUBE_ORIGIN_COMMENT_ID" \
        "$PEERTUBE_TOKEN" 204 >/dev/null
    poll_http_status GET "$BE_BASE/api/v1/statuses/$BE_ORIGIN_COMMENT_ID" \
        "$ALICE_TOKEN" 404 "Unfathomably receives Delete of PeerTube's comment on its video"
fi

log "Editing browser-authored video through visible metadata controls"
BE_VIDEO_ORIGINAL_NAME="$BE_VIDEO_NAME"
BE_VIDEO_EDITED_NAME="$BE_VIDEO_NAME revised"
BE_VIDEO_EDITED_CATEGORY="Education"
BE_VIDEO_EDITING="$(
    run_peertube_browser \
        -e "PEERTUBE_TOKEN=$ALICE_TOKEN" \
        -e "PEERTUBE_ACTION=edit" \
        -e "PEERTUBE_VIDEO_TITLE=$BE_VIDEO_NAME" \
        -e "PEERTUBE_EDITED_VIDEO_TITLE=$BE_VIDEO_EDITED_NAME" \
        -e "PEERTUBE_EDITED_CATEGORY=$BE_VIDEO_EDITED_CATEGORY" \
        -e "PEERTUBE_STATUS_ID=$BE_VIDEO_ID" \
        -e "PEERTUBE_STATUS_ACCT=$BE_VIDEO_STATUS_ACCT" \
        -e "PEERTUBE_PROVE_ADVERSE_EDIT=1" \
        -e "PEERTUBE_PROVE_CONCURRENT_EDIT=1"
)"
json_assert "$BE_VIDEO_EDITING" \
    "data.get('localVideoId') == '$BE_VIDEO_ID' and data.get('editedTitle') == '$BE_VIDEO_EDITED_NAME' and data.get('concurrentStatuses') == [200, 409] and data.get('staleEditStatus') == 409 and data.get('expectedError') == 'This video changed elsewhere. Review it and try again.'" \
    "The visible Unfathomably video editor did not retain its successful write and safely reject the stale tab"
BE_VIDEO_EDITED_STATUS="$(http_form GET "$BE_BASE/api/v1/statuses/$BE_VIDEO_ID" "$ALICE_TOKEN" 200)"
json_assert "$BE_VIDEO_EDITED_STATUS" \
    "'$BE_VIDEO_EDITED_NAME' in str(data) and '$BE_VIDEO_EDITED_CATEGORY' in str(data)" \
    "The edited Unfathomably video did not retain its revised native metadata"

if [ "$PEERTUBE_ORIGIN_STOCK_STATE" = "passed" ]; then
    poll_peertube_json_assert GET \
        "/api/v1/search/videos?search=$(urlencode "$BE_VIDEO_ORIGINAL_NAME")" \
        "$PEERTUBE_TOKEN" \
        200 \
        "not any(item.get('name') == '$BE_VIDEO_ORIGINAL_NAME' for item in (data.get('data') or []))" \
        "PeerTube removes the old title after the authored Video Update" >/dev/null
    poll_peertube_json_assert GET \
        "/api/v1/search/videos?search=$(urlencode "$BE_VIDEO_EDITED_NAME")" \
        "$PEERTUBE_TOKEN" \
        200 \
        "any(item.get('name') == '$BE_VIDEO_EDITED_NAME' and (item.get('channel') or {}).get('url') == '$BE_GROUP_AP_ID' for item in (data.get('data') or []))" \
        "PeerTube applies the authored Video Update without losing channel attribution" >/dev/null
fi
BE_VIDEO_NAME="$BE_VIDEO_EDITED_NAME"

BE_VIDEO_DELETION="$(
    run_peertube_browser \
        -e "PEERTUBE_TOKEN=$ALICE_TOKEN" \
        -e "PEERTUBE_ACTION=delete" \
        -e "PEERTUBE_VIDEO_TITLE=$BE_VIDEO_NAME" \
        -e "PEERTUBE_STATUS_ID=$BE_VIDEO_ID" \
        -e "PEERTUBE_STATUS_ACCT=$BE_VIDEO_STATUS_ACCT"
)"
json_assert "$BE_VIDEO_DELETION" \
    'data.get("deletedVideoId") == "'$BE_VIDEO_ID'"' \
    "The visible Unfathomably video actions menu did not delete the authored video"

if [ "$PEERTUBE_ORIGIN_STOCK_STATE" = "passed" ]; then
    poll_peertube_json_assert GET \
        "/api/v1/search/videos?search=$(urlencode "$BE_VIDEO_NAME")" \
        "$PEERTUBE_TOKEN" \
        200 \
        "not any(item.get('name') == '$BE_VIDEO_NAME' for item in (data.get('data') or []))" \
        "PeerTube removes the deleted browser-authored Unfathomably video" >/dev/null
    PEERTUBE_ORIGIN_LIFECYCLE="passed"
    PEERTUBE_ORIGIN_SUMMARY="stock PeerTube imported, updated, and removed the local channel video after recoverable and simultaneous browser edits"
fi

PEERTUBE_VIDEO_NAME="PeerTube to Unfathomably smoke $(basename "$WORK_DIR")"
PEERTUBE_UPLOAD="$(peertube_upload "$SMOKE_VIDEO_FILE" "$PEERTUBE_CHANNEL_ID" "$PEERTUBE_VIDEO_NAME")"
PEERTUBE_VIDEO_ID="$(json_get "$PEERTUBE_UPLOAD" video.id)"
PEERTUBE_VIDEO_UUID="$(json_get "$PEERTUBE_UPLOAD" video.uuid)"
PEERTUBE_VIDEO_AP_ID="https://$PEERTUBE_HOST/videos/watch/$PEERTUBE_VIDEO_UUID"

poll_peertube_json_assert GET \
    "/api/v1/videos/$PEERTUBE_VIDEO_UUID" \
    "$PEERTUBE_TOKEN" \
    200 \
    'data.get("uuid") == "'$PEERTUBE_VIDEO_UUID'"' \
    "PeerTube video becomes available" >/dev/null

BE_VIEW_OF_PEERTUBE_VIDEO_ID="$(
    resolve_be_status_id "$PEERTUBE_VIDEO_AP_ID" "$ALICE_TOKEN" "Unfathomably resolves PeerTube video"
)"
BE_VIEW_OF_PEERTUBE_VIDEO="$(
    http_form GET "$BE_BASE/api/v1/statuses/$BE_VIEW_OF_PEERTUBE_VIDEO_ID" "$ALICE_TOKEN" 200
)"
BE_VIEW_OF_PEERTUBE_VIDEO_ACCT="$(json_get "$BE_VIEW_OF_PEERTUBE_VIDEO" account.acct)"
BE_REPLY_TEXT="Unfathomably comment to PeerTube $(basename "$WORK_DIR")"

if [ "$PEERTUBE_RUN_PUBLIC_AUDIT" = 1 ]; then
    log "Auditing the owned public PeerTube channel while its video is live"
    FEDERATION_AUDIT_TOKEN="$ALICE_TOKEN" python3 "$SCRIPT_DIR/live-federation-compat-audit.py" \
        --base-url "$BE_ORIGIN" --only-lane group --only-platform peertube \
        --identifier "$PEERTUBE_CHANNEL_AP_ID" --allow-reply --actions --replies \
        --public-replies --cleanup-follow --report "$WORK_DIR/public-peertube.json"
    PUBLIC_PEERTUBE_REPORT="$(cat "$WORK_DIR/public-peertube.json")"
    json_assert "$PUBLIC_PEERTUBE_REPORT" \
        'len(data.get("rows", [])) == 1 and data["rows"][0].get("ap_id") == "'$PEERTUBE_CHANNEL_AP_ID'" and data["rows"][0].get("ok") is True and data["rows"][0].get("follow_cleanup_mode") == "preserved_preexisting" and all(data["rows"][0].get("actions", {}).get(key) == "ok" for key in ["favourite", "unfavourite", "reply", "delete_reply"])' \
        "The controlled public audit did not preserve the native fixture relationship"
fi

log "Testing visible PeerTube discovery, playback, Like, and reply workflows"
PEERTUBE_BROWSER_INTERACTION="$(
    run_peertube_browser \
        -e "PEERTUBE_TOKEN=$ALICE_TOKEN" \
        -e "PEERTUBE_ACTION=interact" \
        -e "PEERTUBE_VIDEO_TITLE=$PEERTUBE_VIDEO_NAME" \
        -e "PEERTUBE_STATUS_ID=$BE_VIEW_OF_PEERTUBE_VIDEO_ID" \
        -e "PEERTUBE_STATUS_ACCT=$BE_VIEW_OF_PEERTUBE_VIDEO_ACCT" \
        -e "PEERTUBE_EMBED_ORIGIN=https://$PEERTUBE_HOST" \
        -e "PEERTUBE_REPLY_TEXT=$BE_REPLY_TEXT"
)"
json_assert "$PEERTUBE_BROWSER_INTERACTION" \
    'data.get("replyId") and data.get("mediaUrl") and (not data.get("posterUrl") or data.get("posterUrl") != data.get("mediaUrl"))' \
    "The visible PeerTube playback, Like, and reply workflow did not complete"
BE_REPLY_ID="$(json_get "$PEERTUBE_BROWSER_INTERACTION" replyId)"
poll_peertube_json_assert GET \
    "/api/v1/videos/$PEERTUBE_VIDEO_UUID" \
    "$PEERTUBE_TOKEN" \
    200 \
    'int(data.get("likes") or 0) >= 1' \
    "PeerTube sees Unfathomably like on video" >/dev/null

BE_UNLIKE_PEERTUBE="$(
    run_peertube_browser \
        -e "PEERTUBE_TOKEN=$ALICE_TOKEN" \
        -e "PEERTUBE_ACTION=unlike" \
        -e "PEERTUBE_STATUS_ID=$BE_VIEW_OF_PEERTUBE_VIDEO_ID" \
        -e "PEERTUBE_STATUS_ACCT=$BE_VIEW_OF_PEERTUBE_VIDEO_ACCT"
)"
json_assert "$BE_UNLIKE_PEERTUBE" 'data.get("status", {}).get("favourited") is False' \
    "Unfathomably could not visibly unlike PeerTube video"
poll_peertube_json_assert GET \
    "/api/v1/videos/$PEERTUBE_VIDEO_UUID" \
    "$PEERTUBE_TOKEN" \
    200 \
    'int(data.get("likes") or 0) == 0' \
    "PeerTube sees Unfathomably unlike on video" >/dev/null

log "Testing native PeerTube video dislikes"
BE_DISLIKE_PEERTUBE="$(
    run_peertube_browser \
        -e "PEERTUBE_TOKEN=$ALICE_TOKEN" \
        -e "PEERTUBE_ACTION=dislike" \
        -e "PEERTUBE_STATUS_ID=$BE_VIEW_OF_PEERTUBE_VIDEO_ID" \
        -e "PEERTUBE_STATUS_ACCT=$BE_VIEW_OF_PEERTUBE_VIDEO_ACCT"
)"
json_assert "$BE_DISLIKE_PEERTUBE" 'data.get("status", {}).get("disliked") is True' \
    "Unfathomably could not visibly dislike PeerTube video"
poll_peertube_json_assert GET \
    "/api/v1/videos/$PEERTUBE_VIDEO_UUID" \
    "$PEERTUBE_TOKEN" \
    200 \
    'int(data.get("dislikes") or 0) >= 1' \
    "PeerTube sees Unfathomably dislike on video" >/dev/null

BE_UNDISLIKE_PEERTUBE="$(
    run_peertube_browser \
        -e "PEERTUBE_TOKEN=$ALICE_TOKEN" \
        -e "PEERTUBE_ACTION=undislike" \
        -e "PEERTUBE_STATUS_ID=$BE_VIEW_OF_PEERTUBE_VIDEO_ID" \
        -e "PEERTUBE_STATUS_ACCT=$BE_VIEW_OF_PEERTUBE_VIDEO_ACCT"
)"
json_assert "$BE_UNDISLIKE_PEERTUBE" 'data.get("status", {}).get("disliked") is False' \
    "Unfathomably could not visibly remove dislike from PeerTube video"
poll_peertube_json_assert GET \
    "/api/v1/videos/$PEERTUBE_VIDEO_UUID" \
    "$PEERTUBE_TOKEN" \
    200 \
    'int(data.get("dislikes") or 0) == 0' \
    "PeerTube sees Unfathomably remove dislike from video" >/dev/null

peertube_request PUT \
    "/api/v1/videos/$PEERTUBE_VIDEO_UUID/rate" \
    "$PEERTUBE_TOKEN" \
    204 \
    '{"rating":"dislike"}' >/dev/null
poll_peertube_json_assert GET \
    "/videos/watch/$PEERTUBE_VIDEO_UUID/dislikes" \
    "$PEERTUBE_TOKEN" \
    200 \
    'int(data.get("totalItems") or 0) >= 1' \
    "PeerTube exposes its local dislike in the video dislike collection" \
    "$POLL_ATTEMPTS" \
    2 \
    "" \
    "application/activity+json" >/dev/null

# PeerTube deliberately does not send an individual Dislike activity when a
# local user rates a local video.  server/core/lib/activitypub/video-rates.ts
# calls federateVideoIfNeeded() for this case, which broadcasts the Video
# aggregate instead.  Unfathomably must not invent a remote voter from that
# aggregate collection.
BE_AFTER_PEERTUBE_LOCAL_DISLIKE="$(
    http_form GET \
        "$BE_BASE/api/v1/statuses/$BE_VIEW_OF_PEERTUBE_VIDEO_ID" \
        "$ALICE_TOKEN" \
        200
)"
json_assert "$BE_AFTER_PEERTUBE_LOCAL_DISLIKE" \
    'int(data.get("dislikes_count") or 0) == 0 and data.get("disliked") is False' \
    "Unfathomably invented an individual voter from PeerTube's aggregate dislike collection"

# PeerTube removes an existing rate with the explicit "none" value. Repeating
# the active rating is a no-op in stock PeerTube and must not be called an Undo.
peertube_request PUT \
    "/api/v1/videos/$PEERTUBE_VIDEO_UUID/rate" \
    "$PEERTUBE_TOKEN" \
    204 \
    '{"rating":"none"}' >/dev/null
poll_peertube_json_assert GET \
    "/videos/watch/$PEERTUBE_VIDEO_UUID/dislikes" \
    "$PEERTUBE_TOKEN" \
    200 \
    'int(data.get("totalItems") or 0) == 0' \
    "PeerTube removes its local dislike from the video dislike collection" \
    "$POLL_ATTEMPTS" \
    2 \
    "" \
    "application/activity+json" >/dev/null

log "Testing Unfathomably comment delivery into PeerTube"
BE_REPLY_PEERTUBE_COMMENT_ID="$(
    poll_peertube_comment_id_by_text \
        "$PEERTUBE_VIDEO_UUID" \
        "$BE_REPLY_TEXT" \
        "PeerTube sees Unfathomably comment on video"
)"

http_form DELETE "$BE_BASE/api/v1/statuses/$BE_REPLY_ID" "$ALICE_TOKEN" 200 >/dev/null
poll_peertube_comment_absent_or_deleted \
    "$PEERTUBE_VIDEO_UUID" \
    "$BE_REPLY_PEERTUBE_COMMENT_ID" \
    "PeerTube sees deleted Unfathomably comment"

log "Testing PeerTube comment delivery into Unfathomably"
PEERTUBE_COMMENT_TEXT="PeerTube comment to Unfathomably $(basename "$WORK_DIR")"
PEERTUBE_COMMENT="$(
    peertube_request POST \
        "/api/v1/videos/$PEERTUBE_VIDEO_UUID/comment-threads" \
        "$PEERTUBE_TOKEN" \
        200 \
        "{\"text\":\"$PEERTUBE_COMMENT_TEXT\"}"
)"
PEERTUBE_COMMENT_ID="$(json_get "$PEERTUBE_COMMENT" comment.id)"
PEERTUBE_COMMENT_URL="$(json_get "$PEERTUBE_COMMENT" comment.url)"
BE_VIEW_OF_PEERTUBE_COMMENT_ID="$(
    resolve_be_context_status_id \
        "$BE_VIEW_OF_PEERTUBE_VIDEO_ID" \
        "$PEERTUBE_COMMENT_URL" \
        "$ALICE_TOKEN" \
        "Unfathomably receives PeerTube comment under PeerTube video"
)"

peertube_request DELETE "/api/v1/videos/$PEERTUBE_VIDEO_UUID/comments/$PEERTUBE_COMMENT_ID" "$PEERTUBE_TOKEN" 204 >/dev/null
poll_http_status GET \
    "$BE_BASE/api/v1/statuses/$BE_VIEW_OF_PEERTUBE_COMMENT_ID" \
    "$ALICE_TOKEN" \
    404 \
    "Unfathomably sees PeerTube deleted comment"

log "Testing PeerTube delete of uploaded video"
peertube_request DELETE "/api/v1/videos/$PEERTUBE_VIDEO_UUID" "$PEERTUBE_TOKEN" 204 >/dev/null
printf 'PeerTube delete verification: status_id=%s video_uuid=%s\n' \
    "$BE_VIEW_OF_PEERTUBE_VIDEO_ID" \
    "$PEERTUBE_VIDEO_UUID"
poll_http_status GET \
    "$BE_BASE/api/v1/statuses/$BE_VIEW_OF_PEERTUBE_VIDEO_ID" \
    "$ALICE_TOKEN" \
    404 \
    "Unfathomably sees PeerTube deleted video"

log "Cleaning up follows"
BE_LEAVE_PEERTUBE="$(
    run_peertube_browser \
        -e "PEERTUBE_TOKEN=$ALICE_TOKEN" \
        -e "PEERTUBE_ACTION=leave" \
        -e "PEERTUBE_GROUP_ID=$BE_REMOTE_PEERTUBE_GROUP_ID"
)"
json_assert "$BE_LEAVE_PEERTUBE" \
    'data.get("relationship", {}).get("member") is False and data.get("relationship", {}).get("requested") is False' \
    "Unfathomably could not visibly unfollow the PeerTube channel"

if [ "$PEERTUBE_FOLLOWED_BE_GROUP" = "followed" ]; then
    PEERTUBE_UNFOLLOW_BE_GROUP="$(
        peertube_try_request DELETE "/api/v1/server/following/$BE_GROUP_NAME@$BE_HOST" "$PEERTUBE_TOKEN"
    )"
    PEERTUBE_UNFOLLOW_BE_GROUP_CODE="$(printf '%s\n' "$PEERTUBE_UNFOLLOW_BE_GROUP" | head -1)"

    case "$PEERTUBE_UNFOLLOW_BE_GROUP_CODE" in
        204|404)
            ;;
        *)
            printf '%s\n' "$PEERTUBE_UNFOLLOW_BE_GROUP" >&2
            fail "Unexpected PeerTube HTTP $PEERTUBE_UNFOLLOW_BE_GROUP_CODE while cleaning up Unfathomably Group follow"
            ;;
    esac

    poll_json_assert GET "$BE_BASE/users/$BE_GROUP_NAME/followers?page=1" "$ALICE_TOKEN" 200 \
        'all(actor not in ["'$PEERTUBE_SERVER_AP_ID'", "'$PEERTUBE_CHANNEL_AP_ID'"] for actor in ((data.get("orderedItems") or []) + (data.get("items") or []) + (data.get("results") or [])))' \
        "PeerTube unfollow removes its actor from the local channel followers" >/dev/null

    log "PeerTube followed and unfollowed the Unfathomably Group actor, but stock PeerTube has no text group-post surface to validate imported non-video posts"
else
    log "Skipping PeerTube remote text group post checks: stock PeerTube did not follow the non-PeerTube Group actor through its server-follow API"
fi

log "Checking logs for obvious crashes"
for container in "$PEERTUBE_FE_CONTAINER" "$BE_CONTAINER" "$BE_PROXY_CONTAINER" "$PEERTUBE_CONTAINER" "$PEERTUBE_PROXY_CONTAINER"; do
    if docker logs "$container" 2>&1 |
        grep -E "status=500|Internal Server Error|UnhandledPromiseRejection|uncaughtException|GenServer terminating|FunctionClauseError|UndefinedFunctionError|Protocol\\.UndefinedError|panic|FATAL" >/dev/null; then
        docker logs --tail 260 "$container" >&2
        fail "$container logged errors during PeerTube smoke run"
    fi
done

printf '%s\n' 'NATIVE_WORKFLOW_RESULT platform=peertube wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed'
printf '%s\n' 'NATIVE_LIFECYCLE_RESULT platform=peertube streaming=passed edits=passed errors=passed retries=passed deletes=passed concurrency=passed'
printf '%s\n' "NATIVE_ORIGINATION_RESULT platform=peertube local_authoring=passed stock_application_state=$PEERTUBE_ORIGIN_STOCK_STATE lifecycle=$PEERTUBE_ORIGIN_LIFECYCLE"

if [ "$PEERTUBE_PUBLIC_ORIGINS" = 1 ] && [ "$PEERTUBE_RUN_PUBLIC_AUDIT" = 1 ] && \
    [ "$PEERTUBE_ORIGIN_STOCK_STATE" = passed ] && [ "$PEERTUBE_ORIGIN_LIFECYCLE" = passed ] && \
    [ -n "${FEDERATION_SMOKE_CANDIDATE_SHA256:-}" ]; then
    printf 'PUBLIC_COMPANION_RESULT platform=peertube public_tls=verified stock=1 be_origin=%s ap_id=%s candidate_sha256=%s peer_image=%s\n' \
        "$BE_ORIGIN" "$PEERTUBE_CHANNEL_AP_ID" "$FEDERATION_SMOKE_CANDIDATE_SHA256" "$PEERTUBE_IMAGE"
    for capability in local_unfollow_remote remote_resolve_local_group \
        remote_follow_local_group remote_receive_local_post remote_comment_local_post \
        local_receive_remote_comment remote_delete_comment local_receive_remote_comment_delete \
        remote_like_local_post local_receive_remote_like remote_unlike_local_post \
        local_receive_remote_unlike local_delete_post remote_receive_local_post_delete \
        remote_unfollow_local_group; do
        printf 'PUBLIC_CAPABILITY_RESULT platform=peertube capability=%s result=passed\n' "$capability"
    done
    for capability in local_post_remote_group remote_moderation_local_group remote_modlog_visible; do
        printf 'PUBLIC_CAPABILITY_RESULT platform=peertube capability=%s result=unsupported\n' "$capability"
    done
fi

cat <<EOF

Unfathomably/PeerTube federation smoke test passed.

Covered:
  * supported: clean stock PeerTube Docker boot with PostgreSQL, Redis, and HTTPS proxy
  * supported: HTTPS-advertised Unfathomably actor URLs through a disposable proxy
  * supported: visible Unfathomably follow and unfollow of a PeerTube channel Group actor
  * supported: a real browser selects or creates a managed video channel, uploads, describes, publishes, renders, and deletes a local Unfathomably video without protocol fields
  * conditional: $PEERTUBE_ORIGIN_SUMMARY
  * supported: PeerTube video upload, title discovery, guarded local playback, and video Delete propagation
  * supported: visible Unfathomably Like, Undo Like, Dislike, and Undo Dislike on a PeerTube video
  * supported: PeerTube local dislike and removal through its ActivityPub video rate collection
  * supported: comments and comment Deletes in both directions
  * not_supported: stock PeerTube does not emit an individual Dislike or Undo Dislike when a local user rates a local video; it broadcasts only the Video aggregate
  * not_supported: stock PeerTube has no text group-post surface for a followed non-PeerTube Group actor
  * not_supported: stock PeerTube has no durable signal that a remote server defederated it
  * supported: basic log scan for 500/crash output

Run with KEEP_SMOKE=1 to leave both servers available for manual browser/API work.
EOF

# end of unfathomably-peertube-smoke.sh
