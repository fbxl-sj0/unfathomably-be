#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-piefed-smoke.sh
#
# Purpose:
#
#   Start a clean Unfathomably smoke instance and a clean PieFed
#   instance on the same Docker network, then prove that group-style
#   federation works between them.
#
# Responsibilities:
#
#   * build or reuse a local PieFed Docker image from the upstream
#     pyfedi source tree
#   * boot PieFed with PostgreSQL, Redis, Celery, and a small internal
#     HTTP reverse proxy
#   * reuse the existing two-instance Unfathomably smoke bootstrap so
#     the backend is known-good before PieFed-specific checks begin
#   * exercise follow, unfollow, post, comment, like, unlike, dislike,
#     undislike, and delete paths across the Unfathomably/PieFed boundary
#   * fail loudly if either server logs obvious 500/crash output
#
# This file intentionally does NOT contain:
#
#   * production deployment logic
#   * TLS certificate provisioning
#   * frontend/browser automation
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

IMAGE="${UNFATHOMABLY_SMOKE_IMAGE:-${SMOKE_IMAGE:-unfathomably-elixir-smoke:otp29}}"
POSTGRES_IMAGE="${POSTGRES_IMAGE:-postgres:16-alpine}"
REDIS_IMAGE="${REDIS_IMAGE:-redis:7-alpine}"
NGINX_IMAGE="${NGINX_IMAGE:-nginx:1.27-alpine}"
PIEFED_IMAGE="${PIEFED_IMAGE:-unfathomably-piefed-smoke:stock-https-v1}"
PIEFED_REBUILD="${PIEFED_REBUILD:-0}"
PIEFED_SOURCE_ARCHIVE="${PIEFED_SOURCE_ARCHIVE:-}"
PIEFED_ARCHIVE_SHA256="${PIEFED_ARCHIVE_SHA256:-}"
PIEFED_SOURCE_REVISION="${PIEFED_SOURCE_REVISION:-}"

PREFIX="${SMOKE_PREFIX:-unfathomably-piefed-smoke}"
NETWORK="${SMOKE_NETWORK:-$PREFIX-net}"
BE_PREFIX="$PREFIX-be"

A_HOST="${SMOKE_A_HOST:-smoke-a.test}"
B_HOST="${SMOKE_B_HOST:-smoke-b.test}"
A_PORT="${SMOKE_A_PORT:-4631}"
B_PORT="${SMOKE_B_PORT:-4632}"
PIEFED_PORT="${PIEFED_PORT:-4634}"
PIEFED_PROXY_ALIAS="${PIEFED_PROXY_ALIAS:-$PREFIX-piefed-internal}"

# Validate before installing cleanup traps or invoking Docker. A malformed
# public-origin setting must not remove an existing fixture with this prefix.
if [ -z "${SMOKE_A_ORIGIN:-}" ] || [ -z "${SMOKE_B_ORIGIN:-}" ] || [ -z "${PIEFED_ORIGIN:-}" ]; then
    printf '%s\n' "Stock PieFed requires explicit SMOKE_A_ORIGIN, SMOKE_B_ORIGIN and PIEFED_ORIGIN HTTPS origins" >&2
    exit 2
fi
IFS=$'\t' read -r A_PUBLIC_SCHEME A_PUBLIC_HOST A_PUBLIC_PORT A_ORIGIN < <(
    python3 "$SCRIPT_DIR/unfathomably-smoke-origin.py" --public-https "$SMOKE_A_ORIGIN"
)
IFS=$'\t' read -r B_PUBLIC_SCHEME B_PUBLIC_HOST B_PUBLIC_PORT B_ORIGIN < <(
    python3 "$SCRIPT_DIR/unfathomably-smoke-origin.py" --public-https "$SMOKE_B_ORIGIN"
)
IFS=$'\t' read -r PIEFED_SCHEME PIEFED_HOST PIEFED_PUBLIC_PORT PIEFED_ORIGIN < <(
    python3 "$SCRIPT_DIR/unfathomably-smoke-origin.py" --public-https "$PIEFED_ORIGIN"
)
if [ "$A_ORIGIN" = "$B_ORIGIN" ] || [ "$A_ORIGIN" = "$PIEFED_ORIGIN" ] || [ "$B_ORIGIN" = "$PIEFED_ORIGIN" ]; then
    printf '%s\n' "Stock PieFed requires three distinct public HTTPS origins" >&2
    exit 2
fi
if [[ ! "$PIEFED_PROXY_ALIAS" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ ]] ||
    [ "${PIEFED_PROXY_ALIAS,,}" = "$PIEFED_HOST" ] ||
    [ "${PIEFED_PROXY_ALIAS,,}" = "$A_PUBLIC_HOST" ] ||
    [ "${PIEFED_PROXY_ALIAS,,}" = "$B_PUBLIC_HOST" ]; then
    printf '%s\n' "PieFed Docker proxy alias must be private and separate from advertised hosts" >&2
    exit 2
fi
SMOKE_BIND_ADDRESS="$(python3 "$SCRIPT_DIR/unfathomably-smoke-origin.py" --bind "${SMOKE_BIND_ADDRESS:-127.0.0.1}")"
if [ "${PIEFED_SMOKE_VALIDATE_ORIGINS:-0}" = "1" ]; then
    printf '%s\n' "Stock PieFed HTTPS origins valid: $A_ORIGIN $B_ORIGIN $PIEFED_ORIGIN; proxy=$PIEFED_PROXY_ALIAS; bind=$SMOKE_BIND_ADDRESS"
    exit 0
fi
if [ -z "$PIEFED_SOURCE_ARCHIVE" ] || [ -z "$PIEFED_SOURCE_REVISION" ] || [ -z "$PIEFED_ARCHIVE_SHA256" ]; then
    printf '%s\n' "Stock PieFed requires a pinned PIEFED_SOURCE_ARCHIVE, PIEFED_SOURCE_REVISION and PIEFED_ARCHIVE_SHA256" >&2
    exit 2
fi
python3 "$SCRIPT_DIR/unfathomably-stock-source-archive.py" \
    "$PIEFED_SOURCE_ARCHIVE" "$PIEFED_ARCHIVE_SHA256" \
    "$PIEFED_SOURCE_REVISION" pyfedi \
    Dockerfile requirements.txt pyfedi.py app/__init__.py \
    entrypoint.sh entrypoint_celery.sh

PASSWORD="${SMOKE_USER_PASSWORD:-SmokeTest_01}"
DB_PASSWORD="${SMOKE_DB_PASSWORD:-postgres}"
KEEP_SMOKE="${KEEP_SMOKE:-0}"
PIEFED_QUEUE_DRAIN_TIMEOUT="${PIEFED_QUEUE_DRAIN_TIMEOUT:-8}"

WORK_DIR="${SMOKE_WORK_DIR:-}"
if [ -z "$WORK_DIR" ]; then
    WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/unfathomably-piefed-smoke.XXXXXX")"
fi

BASE_URL="http://127.0.0.1:$A_PORT"
PIEFED_URL="http://127.0.0.1:$PIEFED_PORT"

log() {
    printf '\n==> %s\n' "$*"
}

fail() {
    printf 'ERROR: %s\n' "$*" >&2

    for container in \
        "$PREFIX-piefed-proxy" \
        "$PREFIX-piefed-web" \
        "$PREFIX-piefed-celery" \
        "$PREFIX-piefed-redis" \
        "$PREFIX-piefed-db" \
        "$BE_PREFIX-a" \
        "$BE_PREFIX-b" \
        "$BE_PREFIX-db"; do
        if docker inspect "$container" >/dev/null 2>&1; then
            printf '\n--- docker logs --tail 180 %s ---\n' "$container" >&2
            docker logs --tail 180 "$container" >&2 || true
        fi
    done

    exit 1
}

cleanup() {
    if [ "$KEEP_SMOKE" = "1" ]; then
        cat <<EOF

Smoke containers preserved because KEEP_SMOKE=1.
Unfathomably: $BASE_URL
PieFed:        $PIEFED_URL
Work dir:      $WORK_DIR
EOF
        return
    fi

    docker rm -f -v \
        "$PREFIX-piefed-proxy" \
        "$PREFIX-piefed-web" \
        "$PREFIX-piefed-celery" \
        "$PREFIX-piefed-redis" \
        "$PREFIX-piefed-db" \
        "$BE_PREFIX-a" \
        "$BE_PREFIX-b" \
        "$BE_PREFIX-db" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    rm -rf "$WORK_DIR"
}

trap cleanup EXIT

urlencode() {
    python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1"
}

json_get() {
    local json="$1"
    local path="$2"

    JSON_PAYLOAD="$json" python3 - "$path" <<'PY'
import json
import os
import sys

path = sys.argv[1].split(".")
data = json.loads(os.environ["JSON_PAYLOAD"])

for part in path:
    if isinstance(data, list):
        data = data[int(part)]
    else:
        data = data[part]

if isinstance(data, (dict, list)):
    print(json.dumps(data))
elif data is None:
    print("")
else:
    print(data)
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

if not eval(expr, {"__builtins__": {}}, {"data": data, **helpers}):
    raise SystemExit(1)
PY
}

json_assert() {
    local json="$1"
    local expr="$2"
    local message="$3"

    json_matches "$json" "$expr" || fail "$message"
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

http_json() {
    local method="$1"
    local url="$2"
    local expected="$3"
    local body="$4"
    local token="${5:-}"

    local tmp code
    tmp="$(mktemp)"

    local args=(-sS -X "$method" -H "Content-Type: application/json" -o "$tmp" -w "%{http_code}")
    if [ -n "$token" ]; then
        args+=(-H "Authorization: Bearer $token")
    fi
    args+=(-d "$body" "$url")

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

poll_http_status() {
    local method="$1"
    local url="$2"
    local token="$3"
    local expected="$4"
    local message="$5"
    local attempts="${6:-90}"
    local delay="${7:-2}"
    local tmp code

    tmp="$(mktemp)"

    for _ in $(seq 1 "$attempts"); do
        local args=(-sS -X "$method" -o "$tmp" -w "%{http_code}")
        if [ -n "$token" ]; then
            args+=(-H "Authorization: Bearer $token")
        fi
        args+=("$url")

        code="$(curl "${args[@]}")" || code="000"

        if [ "$code" = "$expected" ]; then
            rm -f "$tmp"
            return 0
        fi

        sleep "$delay"
    done

    cat "$tmp" >&2 || true
    rm -f "$tmp"
    fail "Polling timed out: $message stayed at HTTP $code instead of $expected"
}

poll_json_assert() {
    local method="$1"
    local url="$2"
    local token="$3"
    local expected="$4"
    local expr="$5"
    local message="$6"
    local attempts="${7:-90}"
    local delay="${8:-2}"
    local body="${9:-}"
    local result

    for _ in $(seq 1 "$attempts"); do
        if [ "$method" = "GET" ]; then
            result="$(http_form GET "$url" "$token" "$expected" || true)"
        elif [ -n "$body" ]; then
            result="$(http_json "$method" "$url" "$expected" "$body" "$token" || true)"
        else
            result="$(http_json "$method" "$url" "$expected" '{}' "$token" || true)"
        fi

        if [ -n "$result" ] && json_matches "$result" "$expr" >/dev/null 2>&1; then
            printf '%s\n' "$result"
            return 0
        fi

        sleep "$delay"
    done

    printf '%s\n' "$result" >&2
    fail "Polling timed out: $message"
}

wait_http() {
    local url="$1"
    local name="$2"
    local container="${3:-}"

    for _ in $(seq 1 150); do
        if [ -n "$container" ] &&
            [ "$(docker inspect --format '{{.State.Running}}' "$container")" != true ]; then
            fail "$name exited during startup"
        fi
        if curl --connect-timeout 3 --max-time 10 -fsS "$url" >/dev/null 2>&1; then
            return 0
        fi
        sleep 2
    done

    fail "Timed out waiting for $name at $url"
}

be_token() {
    local username="$1"
    local app token client_id client_secret

    app="$(
        http_form POST "$BASE_URL/api/v1/apps" "" 200 \
            "client_name=piefed-smoke" \
            "redirect_uris=urn:ietf:wg:oauth:2.0:oob" \
            "scopes=read write follow push"
    )"
    client_id="$(json_get "$app" client_id)"
    client_secret="$(json_get "$app" client_secret)"

    token="$(
        http_form POST "$BASE_URL/oauth/token" "" 200 \
            "grant_type=password" \
            "username=$username" \
            "password=$PASSWORD" \
            "client_id=$client_id" \
            "client_secret=$client_secret" \
            "scope=read write follow push"
    )"

    json_get "$token" access_token
}

piefed_json() {
    local method="$1"
    local path="$2"
    local body="$3"

    http_json "$method" "$PIEFED_URL/api/alpha/$path" 200 "$body" "$PIEFED_JWT"
}

piefed_get_auth() {
    local path="$1"

    http_form GET "$PIEFED_URL/api/alpha/$path" "$PIEFED_JWT" 200
}

resolve_be_status_id() {
    local uri="$1"
    local token="$2"
    local message="$3"
    local result

    result="$(
        poll_json_assert GET \
            "$BASE_URL/api/v2/search?resolve=true&type=statuses&q=$(urlencode "$uri")" \
            "$token" \
            200 \
            'len(data.get("statuses", [])) >= 1' \
            "$message" \
            90 \
            2
    )"

    json_get "$result" statuses.0.id
}

resolve_be_context_status_id() {
    local parent_id="$1"
    local uri="$2"
    local token="$3"
    local message="$4"
    local result
    local id

    for _ in $(seq 1 90); do
        result="$(
            http_form GET \
                "$BASE_URL/api/v1/statuses/$parent_id/context" \
                "$token" \
                200 || true
        )"

        id="$(
            JSON_PAYLOAD="$result" TARGET_URI="$uri" python3 - <<'PY' || true
import json
import os
import sys

try:
    data = json.loads(os.environ["JSON_PAYLOAD"])
except json.JSONDecodeError:
    raise SystemExit(1)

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

resolve_piefed_object() {
    local uri="$1"
    local message="$2"

    poll_json_assert GET \
        "$PIEFED_URL/api/alpha/resolve_object?q=$(urlencode "$uri")" \
        "$PIEFED_JWT" \
        200 \
        '(data.get("post") is not None) or (data.get("comment") is not None) or (data.get("community") is not None)' \
        "$message" \
        100 \
        2
}

sql_escape() {
    printf '%s' "$1" | sed "s/'/''/g"
}

piefed_remote_vote_count() {
    local post_id="$1"

    case "$post_id" in
        ''|*[!0-9]*)
            fail "PieFed post id must be numeric before inspecting its vote rows: $post_id"
            ;;
    esac

    docker exec "$PREFIX-piefed-db" \
        psql -U piefed -d piefed -Atc "
            select count(*)
            from post_vote
            where post_id = $post_id
              and user_id <> author_id;
        "
}

poll_piefed_remote_vote_count() {
    local post_id="$1"
    local expected="$2"
    local message="$3"
    local result=""

    case "$expected" in
        ''|*[!0-9]*)
            fail "Expected PieFed vote-row count must be numeric: $expected"
            ;;
    esac

    for _ in $(seq 1 45); do
        result="$(piefed_remote_vote_count "$post_id")"

        if [ "$result" = "$expected" ]; then
            return 0
        fi

        sleep 2
    done

    fail "$message: expected $expected remote vote rows, found $result"
}

poll_be_object_unliked() {
    local object_ap_id="$1"
    local actor_ap_id="$2"
    local message="$3"
    local object_sql actor_sql result

    object_sql="$(sql_escape "$object_ap_id")"
    actor_sql="$(sql_escape "$actor_ap_id")"

    for _ in $(seq 1 90); do
        result="$(
            docker exec "$BE_PREFIX-db" psql -U postgres -d pleroma_smoke_a -Atc "
                select case
                    when coalesce((data->>'like_count')::int, 0) = 0
                         and not (coalesce(data->'likes', '[]'::jsonb) ? '$actor_sql')
                    then 'ok'
                    else coalesce(data->>'like_count', 'null') || ' ' || coalesce((data->'likes')::text, 'null')
                end
                from objects
                where data->>'id' = '$object_sql';
            "
        )"

        if [ "$result" = "ok" ]; then
            return 0
        fi

        sleep 2
    done

    fail "$message: backend object still shows like state $result"
}

ensure_piefed_image() {
    local labels

    if [ -n "$PIEFED_SOURCE_ARCHIVE" ]; then
        python3 "$SCRIPT_DIR/unfathomably-stock-source-archive.py" \
            "$PIEFED_SOURCE_ARCHIVE" "$PIEFED_ARCHIVE_SHA256" \
            "$PIEFED_SOURCE_REVISION" pyfedi \
            Dockerfile requirements.txt pyfedi.py app/__init__.py \
            entrypoint.sh entrypoint_celery.sh
    fi

    if docker image inspect "$PIEFED_IMAGE" >/dev/null 2>&1; then
        if [ "$PIEFED_REBUILD" != "1" ]; then
            if [ -n "$PIEFED_SOURCE_ARCHIVE" ]; then
                labels="$(docker image inspect --format '{{json .Config.Labels}}' "$PIEFED_IMAGE")"
                if ! LABELS="$labels" python3 - "$PIEFED_SOURCE_REVISION" "$PIEFED_ARCHIVE_SHA256" <<'PY'
import json
import os
import sys

labels = json.loads(os.environ["LABELS"]) or {}
expected = {
    "org.opencontainers.image.revision": sys.argv[1],
    "org.unfathomably.stock.archive-sha256": sys.argv[2],
    "org.unfathomably.stock.profile": "stock-https-v1",
}
raise SystemExit(0 if all(labels.get(key) == value for key, value in expected.items()) else 1)
PY
                then
                    fail "Cached PieFed image provenance differs; use a new tag or PIEFED_REBUILD=1"
                fi
            fi
            return
        fi

        docker image rm -f "$PIEFED_IMAGE" >/dev/null
    fi

    log "Building PieFed image $PIEFED_IMAGE from its upstream Dockerfile"
    [ ! -e "$WORK_DIR/pyfedi-src" ] || fail "PieFed source directory already exists"

    mkdir -m 0700 "$WORK_DIR/pyfedi-src"
    tar --extract --gzip --file "$PIEFED_SOURCE_ARCHIVE" \
        --directory "$WORK_DIR/pyfedi-src" --strip-components=1 \
        --no-same-owner --no-same-permissions

    # Compile the verified upstream tree without changing peer source or its
    # fetch protections. The real gateway provides HTTPS, not a source shim.
    docker build -f "$WORK_DIR/pyfedi-src/Dockerfile" \
        --label "org.opencontainers.image.revision=$PIEFED_SOURCE_REVISION" \
        --label "org.unfathomably.stock.archive-sha256=$PIEFED_ARCHIVE_SHA256" \
        --label "org.unfathomably.stock.profile=stock-https-v1" \
        -t "$PIEFED_IMAGE" "$WORK_DIR/pyfedi-src"
}

write_piefed_proxy_config() {
    cat >"$WORK_DIR/piefed-nginx.conf" <<EOF
events {}
http {
  server {
    listen 80;
    client_max_body_size 20m;

    location / {
      proxy_pass http://$PREFIX-piefed-web:5000;
      proxy_http_version 1.1;
      proxy_set_header Host $PIEFED_HOST;
      proxy_set_header X-Real-IP \$remote_addr;
      proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
      proxy_set_header X-Forwarded-Proto https;
      proxy_set_header Upgrade \$http_upgrade;
      proxy_set_header Connection "upgrade";
    }
  }
}
EOF
}

start_piefed_proxy() {
    local publish=(-p "127.0.0.1:$PIEFED_PORT:80")
    if [ "$SMOKE_BIND_ADDRESS" != "127.0.0.1" ]; then
        publish+=(-p "$SMOKE_BIND_ADDRESS:$PIEFED_PORT:80")
    fi
    docker run -d \
        --name "$PREFIX-piefed-proxy" \
        --network "$NETWORK" \
        --network-alias "$PIEFED_PROXY_ALIAS" \
        "${publish[@]}" \
        -v "$WORK_DIR/piefed-nginx.conf:/etc/nginx/nginx.conf:ro" \
        "$NGINX_IMAGE" >/dev/null
}

piefed_env_args() {
    printf '%s\n' \
        -e "SERVER_NAME=$PIEFED_HOST" \
        -e "HTTP_PROTOCOL=https" \
        -e "SECRET_KEY=piefed-smoke-secret-key" \
        -e "DATABASE_URL=postgresql+psycopg2://piefed:$DB_PASSWORD@$PREFIX-piefed-db:5432/piefed" \
        -e "CACHE_TYPE=RedisCache" \
        -e "CACHE_REDIS_URL=redis://$PREFIX-piefed-redis:6379/1" \
        -e "CELERY_BROKER_URL=redis://$PREFIX-piefed-redis:6379/0" \
        -e "RESULT_BACKEND=redis://$PREFIX-piefed-redis:6379/0" \
        -e "ENABLE_ALPHA_API=true" \
        -e "SKIP_RATE_LIMIT_IPS=127.0.0.1" \
        -e "FULL_AP_CONTEXT=0" \
        -e "LOG_ACTIVITYPUB_TO_DB=1" \
        -e "LOG_ACTIVITYPUB_TO_FILE=0" \
        -e "MAIL_FROM=noreply@$PIEFED_HOST"
}

start_piefed() {
    write_piefed_proxy_config

    docker rm -f -v \
        "$PREFIX-piefed-proxy" \
        "$PREFIX-piefed-web" \
        "$PREFIX-piefed-celery" \
        "$PREFIX-piefed-redis" \
        "$PREFIX-piefed-db" >/dev/null 2>&1 || true

    docker run -d \
        --name "$PREFIX-piefed-db" \
        --network "$NETWORK" \
        -e POSTGRES_USER=piefed \
        -e POSTGRES_PASSWORD="$DB_PASSWORD" \
        -e POSTGRES_DB=piefed \
        "$POSTGRES_IMAGE" >/dev/null

    for _ in $(seq 1 90); do
        if docker exec "$PREFIX-piefed-db" pg_isready -U piefed >/dev/null 2>&1; then
            break
        fi
        sleep 1
    done

    docker run -d \
        --name "$PREFIX-piefed-redis" \
        --network "$NETWORK" \
        "$REDIS_IMAGE" >/dev/null

    docker run -d \
        --name "$PREFIX-piefed-web" \
        --network "$NETWORK" \
        --entrypoint sh \
        -e "PIEFED_SMOKE_INIT_PASSWORD=$PASSWORD" \
        -v "$SCRIPT_DIR/unfathomably-piefed-init.py:/tmp/piefed-smoke-init.py:ro" \
        $(piefed_env_args) \
        "$PIEFED_IMAGE" \
        -c "export FLASK_APP=pyfedi.py; flask db upgrade && python3 /tmp/piefed-smoke-init.py piefedadmin admin@$PIEFED_HOST && flask populate_community_search && gunicorn -w 2 -b 0.0.0.0:5000 'pyfedi:app'" >/dev/null

    docker run -d \
        --name "$PREFIX-piefed-celery" \
        --network "$NETWORK" \
        --entrypoint sh \
        --health-cmd 'celery -A celery_worker_docker.celery inspect ping --destination "celery@$HOSTNAME" --timeout 5' \
        --health-interval 60s \
        --health-timeout 20s \
        --health-start-period 60s \
        $(piefed_env_args) \
        "$PIEFED_IMAGE" \
        -c "sleep 20; celery -A celery_worker_docker.celery worker --loglevel=INFO --concurrency=2 --queues=celery,background,send" >/dev/null

    start_piefed_proxy

    wait_http "$PIEFED_URL/api/alpha/site/version" "PieFed" "$PREFIX-piefed-web"
}

drain_piefed_queue() {
    timeout "${PIEFED_QUEUE_DRAIN_TIMEOUT}s" \
        docker exec "$PREFIX-piefed-web" \
        sh -c 'export FLASK_APP=pyfedi.py; flask send-queue' >/dev/null 2>&1 || true
}

run_piefed_queue_until() {
    local attempts="${1:-1}"

    for _ in $(seq 1 "$attempts"); do
        drain_piefed_queue
        sleep 2
    done
}

docker rm -f -v \
    "$PREFIX-piefed-proxy" \
    "$PREFIX-piefed-web" \
    "$PREFIX-piefed-celery" \
    "$PREFIX-piefed-redis" \
    "$PREFIX-piefed-db" >/dev/null 2>&1 || true

log "Checking unmodified stock PieFed image provenance"
ensure_piefed_image

log "Bootstrapping Unfathomably smoke pair"
KEEP_SMOKE=1 \
SMOKE_PREFIX="$BE_PREFIX" \
SMOKE_NETWORK="$NETWORK" \
SMOKE_A_HOST="$A_HOST" \
SMOKE_B_HOST="$B_HOST" \
SMOKE_A_ORIGIN="$A_ORIGIN" \
SMOKE_B_ORIGIN="$B_ORIGIN" \
SMOKE_A_PORT="$A_PORT" \
SMOKE_B_PORT="$B_PORT" \
SMOKE_IMAGE="$IMAGE" \
SMOKE_USER_PASSWORD="$PASSWORD" \
bash "$SCRIPT_DIR/two-instance-federation-smoke.sh" >/tmp/unfathomably-piefed-bootstrap.log 2>&1 || {
    cat /tmp/unfathomably-piefed-bootstrap.log >&2 || true
    fail "Unfathomably bootstrap smoke failed"
}

log "Starting PieFed"
start_piefed

log "Creating API credentials"
ALICE_TOKEN="$(be_token alice)"

PIEFED_LOGIN="$(
    http_json POST "$PIEFED_URL/api/alpha/user/login" 200 \
        "{\"username\":\"piefedadmin\",\"password\":\"$PASSWORD\"}"
)"
PIEFED_JWT="$(json_get "$PIEFED_LOGIN" jwt)"

log "Creating local group and PieFed community"
BE_GROUP="$(
    http_form POST "$BASE_URL/api/v1/groups" "$ALICE_TOKEN" 200 \
        "display_name=Unfathomably PieFed Smoke" \
        "name=unfathomably_piefed_smoke"
)"
BE_GROUP_ID="$(json_get "$BE_GROUP" id)"
BE_GROUP_AP_ID="$(json_get "$BE_GROUP" ap_id)"

PIEFED_COMMUNITY="$(
    piefed_json POST community \
        '{"name":"piefed_smoke","title":"PieFed Smoke","description":"Smoke test community","nsfw":false,"local_only":false}'
)"
PIEFED_COMMUNITY_ID="$(json_get "$PIEFED_COMMUNITY" community_view.community.id)"
PIEFED_COMMUNITY_AP_ID="$(json_get "$PIEFED_COMMUNITY" community_view.community.actor_id)"

log "Following groups in both directions"
BE_REMOTE_PIEFED_GROUP="$(
    http_form GET "$BASE_URL/api/v1/groups/lookup?uri=$(urlencode "$PIEFED_COMMUNITY_AP_ID")" \
        "$ALICE_TOKEN" \
        200
)"
BE_REMOTE_PIEFED_GROUP_ID="$(json_get "$BE_REMOTE_PIEFED_GROUP" id)"
BE_JOIN_PIEFED="$(
    http_form POST "$BASE_URL/api/v1/groups/$BE_REMOTE_PIEFED_GROUP_ID/join" \
        "$ALICE_TOKEN" \
        200
)"
json_assert "$BE_JOIN_PIEFED" 'data.get("member") is True or data.get("requested") is True' \
    "Unfathomably could not follow the PieFed community"
run_piefed_queue_until

PIEFED_REMOTE_BE_GROUP="$(resolve_piefed_object "$BE_GROUP_AP_ID" "PieFed resolves the Unfathomably group")"
PIEFED_REMOTE_BE_GROUP_ID="$(json_get "$PIEFED_REMOTE_BE_GROUP" community.community.id)"
PIEFED_FOLLOW_BE="$(
    piefed_json POST community/follow \
        "{\"community_id\":$PIEFED_REMOTE_BE_GROUP_ID,\"follow\":true}"
)"
json_assert "$PIEFED_FOLLOW_BE" 'data.get("community_view", {}).get("subscribed") in ["Subscribed", "Pending"]' \
    "PieFed could not follow the Unfathomably group"
run_piefed_queue_until

log "Testing PieFed post delivery into Unfathomably"
PIEFED_TO_BE_TITLE="PieFed to Unfathomably post $(basename "$WORK_DIR")"
PIEFED_TO_BE_COMMENT="PieFed top-level body $(basename "$WORK_DIR")"
PIEFED_POST="$(
    piefed_json POST post \
        "{\"community_id\":$PIEFED_REMOTE_BE_GROUP_ID,\"title\":\"$PIEFED_TO_BE_TITLE\",\"body\":\"$PIEFED_TO_BE_COMMENT\"}"
)"
PIEFED_POST_ID="$(json_get "$PIEFED_POST" post_view.post.id)"
PIEFED_POST_AP_ID="$(json_get "$PIEFED_POST" post_view.post.ap_id)"
run_piefed_queue_until
BE_VIEW_OF_PIEFED_POST_ID="$(resolve_be_status_id "$PIEFED_POST_AP_ID" "$ALICE_TOKEN" "Unfathomably resolves PieFed group post")"

BE_LIKE_PIEFED="$(
    http_form POST "$BASE_URL/api/v1/statuses/$BE_VIEW_OF_PIEFED_POST_ID/favourite" "$ALICE_TOKEN" 200
)"
json_assert "$BE_LIKE_PIEFED" 'data.get("favourited") is True' "Unfathomably could not like PieFed post"
run_piefed_queue_until
poll_json_assert GET \
    "$PIEFED_URL/api/alpha/post?id=$PIEFED_POST_ID" \
    "$PIEFED_JWT" \
    200 \
    'int(data.get("post_view", {}).get("counts", {}).get("score") or 0) >= 2' \
    "PieFed sees Unfathomably like on PieFed post" \
    90 \
    2 >/dev/null

BE_UNLIKE_PIEFED="$(
    http_form POST "$BASE_URL/api/v1/statuses/$BE_VIEW_OF_PIEFED_POST_ID/unfavourite" "$ALICE_TOKEN" 200
)"
json_assert "$BE_UNLIKE_PIEFED" 'data.get("favourited") is False' "Unfathomably could not unlike PieFed post"
run_piefed_queue_until
poll_json_assert GET \
    "$PIEFED_URL/api/alpha/post?id=$PIEFED_POST_ID" \
    "$PIEFED_JWT" \
    200 \
    'int(data.get("post_view", {}).get("counts", {}).get("score") or 0) == 1' \
    "PieFed sees Unfathomably unlike on PieFed post" \
    90 \
    2 >/dev/null

BE_DISLIKE_PIEFED="$(
    http_form POST "$BASE_URL/api/friendica/statuses/$BE_VIEW_OF_PIEFED_POST_ID/dislike" "$ALICE_TOKEN" 200
)"
json_assert "$BE_DISLIKE_PIEFED" 'data.get("disliked") is True and int(data.get("dislikes_count") or 0) >= 1' \
    "Unfathomably could not dislike PieFed post"
run_piefed_queue_until
poll_json_assert GET \
    "$PIEFED_URL/api/alpha/post?id=$PIEFED_POST_ID" \
    "$PIEFED_JWT" \
    200 \
    'int(data.get("post_view", {}).get("counts", {}).get("downvotes") or 0) >= 1' \
    "PieFed sees Unfathomably dislike on PieFed post" \
    90 \
    2 >/dev/null
poll_piefed_remote_vote_count \
    "$PIEFED_POST_ID" \
    1 \
    "PieFed did not persist Unfathomably's downvote voter row"

BE_UNDISLIKE_PIEFED="$(
    http_form POST "$BASE_URL/api/friendica/statuses/$BE_VIEW_OF_PIEFED_POST_ID/undislike" "$ALICE_TOKEN" 200
)"
json_assert "$BE_UNDISLIKE_PIEFED" 'data.get("disliked") is False and int(data.get("dislikes_count") or 0) == 0' \
    "Unfathomably could not remove dislike from PieFed post"
run_piefed_queue_until
poll_piefed_remote_vote_count \
    "$PIEFED_POST_ID" \
    0 \
    "PieFed did not remove Unfathomably's downvote voter row after Undo Dislike"

PIEFED_AFTER_UNDO_DISLIKE="$(piefed_get_auth "post?id=$PIEFED_POST_ID")"
PIEFED_AFTER_UNDO_DISLIKE_COUNT="$(
    json_get "$PIEFED_AFTER_UNDO_DISLIKE" post_view.counts.downvotes
)"

case "$PIEFED_AFTER_UNDO_DISLIKE_COUNT" in
    0)
        PIEFED_UNDO_DISLIKE_RESULT="supported: PieFed removes the remote voter row and corrects its downvote aggregate after Unfathomably Undo Dislike"
        ;;
    1)
        #
        # Current PieFed main stores a newly received downvote with effect 0.
        # Its Undo handler removes that voter row, but effect 0 follows the
        # upvote branch and leaves the down_votes aggregate stale. The direct
        # row assertion above distinguishes that stock bookkeeping defect from
        # a lost or rejected Undo activity.
        #
        PIEFED_UNDO_DISLIKE_RESULT="not_supported: stock PieFed removes the remote voter row after Unfathomably Undo Dislike but leaves its downvote aggregate stale"
        ;;
    *)
        fail "PieFed reported unexpected downvote count after Unfathomably Undo Dislike: $PIEFED_AFTER_UNDO_DISLIKE_COUNT"
        ;;
esac

BE_REPLY_TEXT="Unfathomably reply to PieFed $(basename "$WORK_DIR")"
BE_REPLY="$(
    http_form POST "$BASE_URL/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$BE_REPLY_TEXT" \
        "in_reply_to_id=$BE_VIEW_OF_PIEFED_POST_ID"
)"
BE_REPLY_ID="$(json_get "$BE_REPLY" id)"
BE_REPLY_AP_ID="$(json_get "$BE_REPLY" uri)"
run_piefed_queue_until
PIEFED_VIEW_OF_BE_REPLY="$(resolve_piefed_object "$BE_REPLY_AP_ID" "PieFed resolves Unfathomably reply")"
PIEFED_VIEW_OF_BE_REPLY_ID="$(json_get "$PIEFED_VIEW_OF_BE_REPLY" comment.comment.id)"

http_form DELETE "$BASE_URL/api/v1/statuses/$BE_REPLY_ID" "$ALICE_TOKEN" 200 >/dev/null
run_piefed_queue_until
poll_json_assert GET \
    "$PIEFED_URL/api/alpha/comment?id=$PIEFED_VIEW_OF_BE_REPLY_ID" \
    "$PIEFED_JWT" \
    200 \
    'data.get("comment_view", {}).get("comment", {}).get("deleted") is True' \
    "PieFed sees Unfathomably deleted reply" \
    90 \
    2 >/dev/null

log "Testing Unfathomably post delivery into PieFed"
BE_TO_PIEFED_TEXT="Unfathomably to PieFed post $(basename "$WORK_DIR")"
BE_TO_PIEFED_POST="$(
    http_form POST "$BASE_URL/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$BE_TO_PIEFED_TEXT" \
        "group_id=$BE_REMOTE_PIEFED_GROUP_ID"
)"
BE_TO_PIEFED_POST_ID="$(json_get "$BE_TO_PIEFED_POST" id)"
BE_TO_PIEFED_POST_AP_ID="$(json_get "$BE_TO_PIEFED_POST" uri)"
run_piefed_queue_until
PIEFED_VIEW_OF_BE_POST="$(resolve_piefed_object "$BE_TO_PIEFED_POST_AP_ID" "PieFed resolves Unfathomably group post")"
PIEFED_VIEW_OF_BE_POST_ID="$(json_get "$PIEFED_VIEW_OF_BE_POST" post.post.id)"

PIEFED_COMMENT_TEXT="PieFed reply to Unfathomably $(basename "$WORK_DIR")"
PIEFED_COMMENT="$(
    piefed_json POST comment \
        "{\"post_id\":$PIEFED_VIEW_OF_BE_POST_ID,\"body\":\"$PIEFED_COMMENT_TEXT\"}"
)"
PIEFED_COMMENT_ID="$(json_get "$PIEFED_COMMENT" comment_view.comment.id)"
PIEFED_COMMENT_AP_ID="$(json_get "$PIEFED_COMMENT" comment_view.comment.ap_id)"
run_piefed_queue_until
BE_VIEW_OF_PIEFED_COMMENT_ID="$(
    resolve_be_context_status_id \
        "$BE_TO_PIEFED_POST_ID" \
        "$PIEFED_COMMENT_AP_ID" \
        "$ALICE_TOKEN" \
        "Unfathomably receives PieFed reply under Unfathomably post"
)"
poll_json_assert GET \
    "$BASE_URL/api/v1/statuses/$BE_TO_PIEFED_POST_ID/context" \
    "$ALICE_TOKEN" \
    200 \
    "'$PIEFED_COMMENT_TEXT' in str(data)" \
    "Unfathomably sees PieFed comment under Unfathomably post" \
    90 \
    2 >/dev/null

piefed_json POST comment/delete "{\"comment_id\":$PIEFED_COMMENT_ID,\"deleted\":true}" >/dev/null
run_piefed_queue_until
poll_http_status GET \
    "$BASE_URL/api/v1/statuses/$BE_VIEW_OF_PIEFED_COMMENT_ID" \
    "$ALICE_TOKEN" \
    404 \
    "Unfathomably sees PieFed deleted reply" \
    90 \
    2

PIEFED_LIKE_BE="$(
    piefed_json POST post/like \
        "{\"post_id\":$PIEFED_VIEW_OF_BE_POST_ID,\"score\":1}"
)"
json_assert "$PIEFED_LIKE_BE" 'int(data.get("post_view", {}).get("counts", {}).get("score") or 0) >= 2' \
    "PieFed could not like Unfathomably post"
run_piefed_queue_until
poll_json_assert GET \
    "$BASE_URL/api/v1/statuses/$BE_TO_PIEFED_POST_ID" \
    "$ALICE_TOKEN" \
    200 \
    'int(data.get("favourites_count") or 0) >= 1' \
    "Unfathomably sees PieFed like on Unfathomably post" \
    90 \
    2 >/dev/null

PIEFED_UNLIKE_BE="$(
    piefed_json POST post/like \
        "{\"post_id\":$PIEFED_VIEW_OF_BE_POST_ID,\"score\":0}"
)"
json_assert "$PIEFED_UNLIKE_BE" 'int(data.get("post_view", {}).get("counts", {}).get("score") or 0) == 1' \
    "PieFed could not unlike Unfathomably post"
run_piefed_queue_until
poll_be_object_unliked \
    "$BE_TO_PIEFED_POST_AP_ID" \
    "$PIEFED_ORIGIN/u/piefedadmin" \
    "Unfathomably sees PieFed unlike on Unfathomably post"

PIEFED_DISLIKE_BE="$(
    piefed_json POST post/like \
        "{\"post_id\":$PIEFED_VIEW_OF_BE_POST_ID,\"score\":-1}"
)"
json_assert "$PIEFED_DISLIKE_BE" 'int(data.get("post_view", {}).get("counts", {}).get("downvotes") or 0) >= 1' \
    "PieFed could not dislike Unfathomably post"
run_piefed_queue_until
poll_json_assert GET \
    "$BASE_URL/api/v1/statuses/$BE_TO_PIEFED_POST_ID" \
    "$ALICE_TOKEN" \
    200 \
    'int(data.get("dislikes_count") or 0) >= 1 and data.get("disliked") is False' \
    "Unfathomably sees PieFed dislike on Unfathomably post" \
    90 \
    2 >/dev/null

PIEFED_UNDISLIKE_BE="$(
    piefed_json POST post/like \
        "{\"post_id\":$PIEFED_VIEW_OF_BE_POST_ID,\"score\":0}"
)"
PIEFED_UNDISLIKE_BE_COUNT="$(
    json_get "$PIEFED_UNDISLIKE_BE" post_view.counts.downvotes
)"
run_piefed_queue_until

case "$PIEFED_UNDISLIKE_BE_COUNT" in
    0)
        poll_json_assert GET \
            "$BASE_URL/api/v1/statuses/$BE_TO_PIEFED_POST_ID" \
            "$ALICE_TOKEN" \
            200 \
            'int(data.get("dislikes_count") or 0) == 0' \
            "Unfathomably sees PieFed remove dislike from Unfathomably post" \
            90 \
            2 >/dev/null
        PIEFED_REVERSE_UNDO_DISLIKE_RESULT="supported: PieFed Undo Dislike is reflected correctly by Unfathomably"
        ;;
    1)
        #
        # With the current zero-effect downvote bug, PieFed's score=0 path
        # cannot recognize the vote as reversible. It queues another Dislike
        # instead of an Undo. Unfathomably must keep that retry idempotent and
        # continue to expose exactly one remote dislike.
        #
        poll_json_assert GET \
            "$BASE_URL/api/v1/statuses/$BE_TO_PIEFED_POST_ID" \
            "$ALICE_TOKEN" \
            200 \
            'int(data.get("dislikes_count") or 0) == 1 and data.get("disliked") is False' \
            "Unfathomably did not keep PieFed's repeated Dislike idempotent" \
            90 \
            2 >/dev/null
        PIEFED_REVERSE_UNDO_DISLIKE_RESULT="not_supported: stock PieFed cannot reverse its zero-effect downvote and emits another Dislike instead of Undo; Unfathomably keeps the duplicate idempotent"
        ;;
    *)
        fail "PieFed reported unexpected downvote count after its local score=0 reversal: $PIEFED_UNDISLIKE_BE_COUNT"
        ;;
esac

log "Deleting posts and unfollowing groups"
piefed_json POST post/delete "{\"post_id\":$PIEFED_POST_ID,\"deleted\":true}" >/dev/null
run_piefed_queue_until
poll_http_status GET \
    "$BASE_URL/api/v1/statuses/$BE_VIEW_OF_PIEFED_POST_ID" \
    "$ALICE_TOKEN" \
    404 \
    "Unfathomably sees deleted PieFed post" \
    90 \
    2

http_form DELETE "$BASE_URL/api/v1/statuses/$BE_TO_PIEFED_POST_ID" "$ALICE_TOKEN" 200 >/dev/null
run_piefed_queue_until
poll_json_assert GET \
    "$PIEFED_URL/api/alpha/post?id=$PIEFED_VIEW_OF_BE_POST_ID" \
    "$PIEFED_JWT" \
    200 \
    'data.get("post_view", {}).get("post", {}).get("deleted") is True' \
    "PieFed sees deleted Unfathomably post" \
    90 \
    2 >/dev/null

BE_LEAVE_PIEFED="$(
    http_form POST "$BASE_URL/api/v1/groups/$BE_REMOTE_PIEFED_GROUP_ID/leave" "$ALICE_TOKEN" 200
)"
json_assert "$BE_LEAVE_PIEFED" 'data.get("member") is False and data.get("requested") is False' \
    "Unfathomably could not unfollow PieFed community"
run_piefed_queue_until

PIEFED_UNFOLLOW_BE="$(
    piefed_json POST community/follow \
        "{\"community_id\":$PIEFED_REMOTE_BE_GROUP_ID,\"follow\":false}"
)"
json_assert "$PIEFED_UNFOLLOW_BE" 'data.get("community_view", {}).get("subscribed") in ["NotSubscribed", "NotSubscribedPending"]' \
    "PieFed could not unfollow Unfathomably group"

log "Checking logs for obvious crashes"
for container in "$PREFIX-piefed-web" "$PREFIX-piefed-celery" "$PREFIX-piefed-proxy" "$BE_PREFIX-a"; do
    if docker logs "$container" 2>&1 |
        grep -E "status=500|Internal Server Error|Traceback \\(most recent call last\\)|Exception on /|GenServer terminating|FunctionClauseError|UndefinedFunctionError|Protocol\\.UndefinedError" >/dev/null; then
        docker logs --tail 260 "$container" >&2
        fail "$container logged errors during PieFed smoke run"
    fi
done

cat <<EOF

Unfathomably/PieFed federation smoke test passed.

Covered:
  * supported: clean PieFed Docker boot with PostgreSQL, Redis, Celery, and internal proxy
  * supported: group follows and group unfollows in both directions
  * supported: group posts, replies, and reply Deletes in both directions
  * supported: Like, Undo Like, and Dislike in both directions
  * $PIEFED_UNDO_DISLIKE_RESULT
  * $PIEFED_REVERSE_UNDO_DISLIKE_RESULT
  * supported: top-level post Delete propagation in both directions
  * not_supported: PieFed has no durable signal that a remote server defederated it
  * supported: basic log scan for 500/crash output

Run with KEEP_SMOKE=1 to leave both servers available for manual browser/API work.
EOF

# end of unfathomably-piefed-smoke.sh
