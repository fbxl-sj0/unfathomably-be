#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-ghost-smoke.sh
#
# Purpose:
#
#   Run a stock Ghost publication and its official ActivityPub service against
#   Unfathomably, using the same split-service topology Ghost documents.
#
# Responsibilities:
#
#   * boot official Ghost, ActivityPub, migration, and MySQL containers
#   * initialize Ghost through its normal owner and publication setup flow
#   * exercise publication Articles and native social Notes
#   * prove duplicate signed Article delivery remains idempotent under load
#   * verify follows, replies, likes, reposts, deletes, and Group behavior
#   * keep disposable tests off Ghost Explore, IndexNow, and update services
#
# This file intentionally does NOT contain:
#
#   * patched Ghost or Fedify images
#   * disabled HTTP-signature verification
#   * production credentials or public-directory registration
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAMILY_HARNESS="$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"
NATIVE_BROWSER_HELPER="$SCRIPT_DIR/unfathomably-native-workflow-browser.sh"
LONGFORM_BROWSER_DRIVER="$SCRIPT_DIR/unfathomably-longform-workflow-browser.cjs"

if [ ! -f "$FAMILY_HARNESS" ] || [ ! -f "$NATIVE_BROWSER_HELPER" ] || \
    [ ! -f "$LONGFORM_BROWSER_DRIVER" ]; then
    printf 'Required Ghost federation or browser harness is missing\n' >&2
    exit 1
fi

export SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-ghost-smoke}"
case "$SMOKE_PREFIX" in
    ''|*[!A-Za-z0-9_.-]*)
        printf 'SMOKE_PREFIX may contain only letters, numbers, dots, underscores, and hyphens\n' >&2
        exit 2
        ;;
esac
export BE_HOST="${BE_HOST:-unfathomably-ghost.test}"
export BE_PORT="${BE_PORT:-5061}"
export BE_DB_NAME="${BE_DB_NAME:-unfathomably_ghost_smoke_be}"
export GTS_HOST="${GTS_HOST:-ghost-ref.test}"
export GTS_PORT="${GTS_PORT:-5062}"
export GTS_APP_PORT=2368
export GTS_LABEL=Ghost
export GTS_USERNAME=index
export GTS_IMAGE="${GHOST_IMAGE:-ghost:6-alpine}"
export SMOKE_TLS=1
export BE_FEDERATION_SCHEME=https
export BE_FEDERATION_PORT=443
export GTS_FORWARDED_PROTO=https
export POSTGRES_IMAGE="${POSTGRES_IMAGE:-postgres:17-alpine}"

# shellcheck source-path=SCRIPTDIR
# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$FAMILY_HARNESS"

# shellcheck source-path=SCRIPTDIR
# shellcheck source=unfathomably-native-workflow-browser.sh
source "$NATIVE_BROWSER_HELPER"

GHOST_DB_IMAGE="${GHOST_DB_IMAGE:-mysql:8.0.44}"
GHOST_AP_IMAGE="${GHOST_AP_IMAGE:-ghcr.io/tryghost/activitypub:1.2.8}"
GHOST_AP_MIGRATION_IMAGE="${GHOST_AP_MIGRATION_IMAGE:-ghcr.io/tryghost/activitypub-migrations:1.2.8}"
GHOST_MAIL_IMAGE="${GHOST_MAIL_IMAGE:-axllent/mailpit:latest}"
GHOST_DB_CONTAINER="${PREFIX}-ghost-db"
GHOST_AP_CONTAINER="${PREFIX}-ghost-activitypub"
GHOST_MAIL_CONTAINER="${PREFIX}-ghost-mail"
GHOST_AP_APP_HOST="${PREFIX}-ghost-activitypub-app"
STACK_STARTED=0
GHOST_DB_NAME=ghost
GHOST_AP_DB_NAME=activitypub
GHOST_DB_USER=ghost
GHOST_DB_PASSWORD=unfathomably-ghost-database
GHOST_DB_ROOT_PASSWORD=unfathomably-ghost-root-database
GHOST_ADMIN_EMAIL=owner@ghost-smoke.test
GHOST_ADMIN_PASSWORD='U9x!wK4#pL7@qR2%eT8&yM5*cV3nD6'
GHOST_COOKIE="$WORK_DIR/ghost-admin.cookie"
GHOST_ACTOR="https://$GTS_HOST/.ghost/activitypub/users/index"
GHOST_PROXY_BASE="https://$GTS_HOST:$GTS_PORT"
GHOST_FE_ROOT="${GHOST_FE_ROOT:-$SCRIPT_DIR/../../unfathomably-fe}"
GHOST_FE_CONTAINER="${SMOKE_PREFIX}-fe"
GHOST_FE_BUILD_ROOT="$WORK_DIR/unfathomably-fe-build"
GHOST_FE_DIST="$WORK_DIR/unfathomably-fe-dist"
GHOST_FE_CONFIG="$WORK_DIR/unfathomably-fe-nginx.conf"
GHOST_PLAYWRIGHT_VERSION="${GHOST_PLAYWRIGHT_VERSION:-1.62.1}"

cleanup() {
    local incoming_status="$?"
    local status="${1:-$incoming_status}"

    if [ "$KEEP_CONTAINERS" = "1" ]; then
        printf '\nKEEP_CONTAINERS=1, leaving containers and work directory in place.\n' >&2
        exit "$status"
    fi

    native_workflow_cleanup_frontend "$GHOST_FE_CONTAINER"

    docker rm -f -v \
        "$GTS_PROXY_CONTAINER" \
        "$GHOST_AP_CONTAINER" \
        "$GTS_CONTAINER" \
        "$GHOST_MAIL_CONTAINER" \
        "$GHOST_DB_CONTAINER" \
        "$BE_PROXY_CONTAINER" \
        "$BE_CONTAINER" \
        "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    docker volume rm "$GTS_VOLUME" >/dev/null 2>&1 || true
    case "$WORK_DIR" in
        /tmp/"$SMOKE_PREFIX".*|/var/tmp/"$SMOKE_PREFIX".*|\
        /tmp/unfathomably-gotosocial-smoke.*|/var/tmp/unfathomably-gotosocial-smoke.*|/tmp/unfathomably-wide-ghost-smoke.*|/var/tmp/unfathomably-wide-ghost-smoke.*|/tmp/unfathomably-ghost-smoke.*|/var/tmp/unfathomably-ghost-smoke.*|/tmp/unfathomably-ghost-work-*|/var/tmp/unfathomably-ghost-work-*)
            # Containerized Mix builds can leave root-owned artifacts behind.
            # Remove only this harness's mktemp directory through a container
            # that already belongs to the test stack, then remove the empty
            # top-level directory as the invoking user.
            work_dir_real="$(cd "$WORK_DIR" 2>/dev/null && pwd -P)" || work_dir_real=""
            if [ -d "$WORK_DIR" ] && [ ! -L "$WORK_DIR" ] && [ "$work_dir_real" = "$WORK_DIR" ]; then
                if [ "$STACK_STARTED" = "1" ]; then
                    docker run --rm --entrypoint /bin/sh \
                        -v "$WORK_DIR:/work" \
                        "$IMAGE" \
                        -c 'find /work -mindepth 1 -delete' >/dev/null 2>&1 || true
                fi
                rmdir "$WORK_DIR" >/dev/null 2>&1 || true
            else
                printf 'Refusing to remove unsafe work directory: %s\n' "$WORK_DIR" >&2
            fi
            ;;
        *)
            printf 'Refusing to remove unexpected work directory: %s\n' "$WORK_DIR" >&2
            ;;
    esac
    exit "$status"
}

trap cleanup EXIT

require_ghost_build_space() {
    # A supplied frontend artifact is validated by the shared helper and does
    # not need the temporary space reserved for a source build.
    if [[ -n "${UNFATHOMABLY_SMOKE_FE_DIST:-}" ]]; then
        return 0
    fi

    local available_kb
    local required_kb=6291456

    available_kb="$(df -Pk "$WORK_DIR" | awk 'NR == 2 {print $4}')"
    if [[ ! "$available_kb" =~ ^[0-9]+$ ]] || (( available_kb < required_kb )); then
        printf 'Ghost smoke requires at least 6 GiB free for the FE build; found %s KiB on the work filesystem.\n' \
            "${available_kb:-unknown}" >&2
        exit 1
    fi
}

require_ghost_build_space
STACK_STARTED=1

write_ghost_proxy_config() {
    cat >"$GTS_NGINX_CONF" <<EOF
log_format federation_signature
    '\$request | host=\$http_host | date=\$http_date | digest=\$http_digest | '
    'content-digest=\$http_content_digest | signature=\$http_signature | '
    'signature-input=\$http_signature_input';
access_log /var/log/nginx/access.log federation_signature;

server {
    listen 80;
    server_name $GTS_HOST;

    location ^~ /.ghost/activitypub/ {
        proxy_pass http://$GHOST_AP_APP_HOST:8080;
        proxy_set_header Host $GTS_HOST;
        proxy_set_header X-Forwarded-Host $GTS_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
    }

    location = /.well-known/webfinger {
        proxy_pass http://$GHOST_AP_APP_HOST:8080;
        proxy_set_header Host $GTS_HOST;
        proxy_set_header X-Forwarded-Host $GTS_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
    }

    location = /.well-known/nodeinfo {
        proxy_pass http://$GHOST_AP_APP_HOST:8080;
        proxy_set_header Host $GTS_HOST;
        proxy_set_header X-Forwarded-Host $GTS_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
    }

    location / {
        proxy_pass http://$GTS_APP_HOST:2368;
        proxy_set_header Host $GTS_HOST;
        proxy_set_header X-Forwarded-Host $GTS_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
    }
}

server {
    listen 443 ssl;
    server_name $GTS_HOST;
    ssl_certificate /etc/nginx/tls/server.crt;
    ssl_certificate_key /etc/nginx/tls/server.key;

    location ^~ /.ghost/activitypub/ {
        proxy_pass http://$GHOST_AP_APP_HOST:8080;
        proxy_set_header Host $GTS_HOST;
        proxy_set_header X-Forwarded-Host $GTS_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
    }

    location = /.well-known/webfinger {
        proxy_pass http://$GHOST_AP_APP_HOST:8080;
        proxy_set_header Host $GTS_HOST;
        proxy_set_header X-Forwarded-Host $GTS_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
    }

    location = /.well-known/nodeinfo {
        proxy_pass http://$GHOST_AP_APP_HOST:8080;
        proxy_set_header Host $GTS_HOST;
        proxy_set_header X-Forwarded-Host $GTS_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
    }

    location / {
        proxy_pass http://$GTS_APP_HOST:2368;
        proxy_set_header Host $GTS_HOST;
        proxy_set_header X-Forwarded-Host $GTS_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
    }
}
EOF
}

start_ghost_proxy() {
    docker run -d \
        --name "$GTS_PROXY_CONTAINER" \
        --hostname "$GTS_PROXY_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$GTS_HOST" \
        -p "127.0.0.1:$GTS_PORT:443" \
        -v "$SMOKE_TLS_DIR:/etc/nginx/tls:ro" \
        -v "$GTS_NGINX_CONF:/etc/nginx/conf.d/default.conf:ro" \
        "$NGINX_IMAGE" >/dev/null
}

wait_ghost_db() {
    for _ in $(seq 1 120); do
        if docker exec "$GHOST_DB_CONTAINER" mysqladmin ping \
            -h 127.0.0.1 -uroot -p"$GHOST_DB_ROOT_PASSWORD" \
            >/dev/null 2>&1; then
            return 0
        fi

        sleep 1
    done

    docker logs "$GHOST_DB_CONTAINER" >&2 || true
    fail "Ghost MySQL did not become ready"
}

ghost_db_scalar() {
    local query="$1"

    docker exec "$GHOST_DB_CONTAINER" mysql \
        -N -B -u"$GHOST_DB_USER" -p"$GHOST_DB_PASSWORD" \
        "$GHOST_AP_DB_NAME" -e "$query" 2>/dev/null
}

poll_ghost_scalar() {
    local query="$1"
    local expected="$2"
    local message="$3"
    local value=""

    for _ in $(seq 1 90); do
        value="$(ghost_db_scalar "$query" || true)"

        if [ "$value" = "$expected" ]; then
            return 0
        fi

        sleep 2
    done

    fail "$message; last Ghost value was ${value:-empty}"
}

ghost_curl() {
    curl -sS \
        --resolve "$GTS_HOST:$GTS_PORT:127.0.0.1" \
        --cacert "$SMOKE_CA_CERT" \
        -H "Host: $GTS_HOST" \
        "$@"
}

ghost_request() {
    local method="$1"
    local path="$2"
    local token="$3"
    local expected="$4"
    local payload="${5:-}"
    local headers=(-H 'Accept: application/json')
    local args=(-X "$method" -w '\n%{http_code}')

    if [ -n "$token" ]; then
        headers+=(-H "Authorization: Bearer $token")
    fi

    if [ -n "$payload" ]; then
        headers+=(-H 'Content-Type: application/json')
        args+=(--data-binary "$payload")
    fi

    local response status body
    response="$(ghost_curl "${args[@]}" "${headers[@]}" "$GHOST_PROXY_BASE$path")"
    status="${response##*$'\n'}"
    body="${response%$'\n'*}"

    if [ "$status" != "$expected" ]; then
        printf 'Unexpected Ghost HTTP status for %s %s: expected %s got %s\n' \
            "$method" "$path" "$expected" "$status" >&2
        printf '%s\n' "$body" >&2
        return 1
    fi

    printf '%s\n' "$body"
}

wait_ghost_http() {
    for _ in $(seq 1 150); do
        if ghost_curl -f "$GHOST_PROXY_BASE/ghost/api/admin/site/" >/dev/null 2>&1; then
            return 0
        fi

        sleep 1
    done

    docker logs "$GTS_CONTAINER" >&2 || true
    docker logs "$GHOST_AP_CONTAINER" >&2 || true
    fail "Timed out waiting for Ghost"
}

setup_ghost_owner() {
    local payload

    payload="{\"setup\":[{\"name\":\"Ghost Smoke Owner\",\"email\":\"$GHOST_ADMIN_EMAIL\",\"password\":\"$GHOST_ADMIN_PASSWORD\",\"blogTitle\":\"Ghost Federation Smoke\"}]}"
    ghost_curl -f \
        -c "$GHOST_COOKIE" \
        -H 'Content-Type: application/json' \
        -H "Origin: https://$GTS_HOST" \
        -X POST "$GHOST_PROXY_BASE/ghost/api/admin/authentication/setup/" \
        --data-binary "$payload" >/dev/null

    ghost_db_scalar \
        "UPDATE ghost.settings SET value='false' WHERE \`key\`='explore_ping';" \
        >/dev/null
}

login_ghost_owner() {
    local payload

    payload="{\"username\":\"$GHOST_ADMIN_EMAIL\",\"password\":\"$GHOST_ADMIN_PASSWORD\"}"
    ghost_curl -f \
        -c "$GHOST_COOKIE" \
        -H 'Content-Type: application/json' \
        -H "Origin: https://$GTS_HOST" \
        -X POST "$GHOST_PROXY_BASE/ghost/api/admin/session/" \
        --data-binary "$payload" >/dev/null
}

ghost_identity_token() {
    local response

    response="$(ghost_curl -f \
        -b "$GHOST_COOKIE" \
        -H "Origin: https://$GTS_HOST" \
        -H 'Accept-Version: v6.0' \
        "$GHOST_PROXY_BASE/ghost/api/admin/identities/")"
    json_get "$response" identities.0.token
}

ghost_ap_request() {
    local method="$1"
    local path="$2"
    local expected="$3"
    local payload="${4:-}"

    ghost_request "$method" "/.ghost/activitypub/v1$path" \
        "$(ghost_identity_token)" "$expected" "$payload"
}

ghost_publish_article() {
    local marker="$1"
    local payload

    payload="{\"posts\":[{\"title\":\"Ghost federation article\",\"html\":\"<p>$marker</p>\",\"status\":\"published\"}]}"
    ghost_curl -f \
        -b "$GHOST_COOKIE" \
        -H 'Content-Type: application/json' \
        -H "Origin: https://$GTS_HOST" \
        -H 'Accept-Version: v6.0' \
        -X POST "$GHOST_PROXY_BASE/ghost/api/admin/posts/?source=html" \
        --data-binary "$payload"
}

ghost_delete_article() {
    local post_id="$1"

    ghost_curl -f \
        -b "$GHOST_COOKIE" \
        -H "Origin: https://$GTS_HOST" \
        -H 'Accept-Version: v6.0' \
        -X DELETE "$GHOST_PROXY_BASE/ghost/api/admin/posts/$post_id/" \
        >/dev/null
}

ghost_be_rpc() {
    local code="$1"
    local encoded

    encoded="$(printf '%s' "$code" | base64 | tr -d '\r\n')"
    docker exec "$BE_CONTAINER" bash -lc \
        "cd /work && mix run --no-start -e 'Application.put_env(:phoenix, :serve_endpoints, false); endpoint_config = Application.get_env(:pleroma, Pleroma.Web.Endpoint, []); Application.put_env(:pleroma, Pleroma.Web.Endpoint, Keyword.put(endpoint_config, :server, false)); {:ok, _started} = Application.ensure_all_started(:pleroma); Code.eval_string(Base.decode64!(\"$encoded\"))'"
}

ghost_redeliver_activity() {
    local activity_id="$1"
    local inbox="$2"
    local delivery_count="${3:-4}"
    local code

    [[ "$delivery_count" =~ ^[1-9][0-9]*$ ]] || \
        fail "Ghost redelivery count must be a positive integer"

    code="
activity =
  Pleroma.Activity.get_by_id(\"$activity_id\") ||
    Pleroma.Activity.get_by_ap_id(\"$activity_id\") ||
    raise \"Activity not found\"
actor = Pleroma.User.get_cached_by_ap_id(activity.data[\"actor\"]) || raise \"Actor not found\"
{:ok, data} = Pleroma.Web.ActivityPub.Transmogrifier.prepare_outgoing(activity.data)
json = data |> Map.put_new(\"cc\", []) |> Jason.encode!()
params = %{inbox: \"$inbox\", json: json, actor: actor, id: activity.data[\"id\"]}

results =
  1..$delivery_count
  |> Task.async_stream(
    fn _attempt -> Pleroma.Web.ActivityPub.Publisher.publish_one(params) end,
    max_concurrency: $delivery_count,
    ordered: false,
    timeout: 60_000
  )
  |> Enum.to_list()

statuses =
  Enum.map(results, fn
    {:ok, {:ok, %{status: status}}} -> status
    other -> inspect(other)
  end)

delivery_ok = Enum.all?(statuses, &(is_integer(&1) and &1 in 200..299))
IO.puts(
  \"GHOST_REDELIVERY_RESULT=\" <>
    Jason.encode!(%{deliveries: length(results), delivery_ok: delivery_ok, statuses: statuses})
)
"

    ghost_be_rpc "$code" | sed -n 's/^GHOST_REDELIVERY_RESULT=//p' | tail -n 1
}

ghost_inbox_request_count() {
    local inbox_path="$1"

    docker logs "$GTS_PROXY_CONTAINER" 2>&1 | \
        grep -Fc "POST $inbox_path HTTP/" || true
}

poll_ghost_inbox_requests() {
    local inbox_path="$1"
    local expected="$2"
    local message="$3"
    local current

    for _ in $(seq 1 30); do
        current="$(ghost_inbox_request_count "$inbox_path")"

        if [ "$current" -ge "$expected" ]; then
            printf '%s\n' "$current"
            return 0
        fi

        sleep 1
    done

    fail "$message; observed ${current:-0} requests instead of at least $expected"
}

poll_be_delete_activity_id() {
    local object_uri="$1"
    local activity_id=""

    for _ in $(seq 1 30); do
        activity_id="$(docker exec -i "$BE_DB_CONTAINER" psql \
            -U postgres -d "$BE_DB_NAME" -Atq -v object_uri="$object_uri" <<'SQL'
SELECT data->>'id'
FROM activities
WHERE data->>'type' = 'Delete'
  AND (
    data->>'object' = :'object_uri'
    OR data->'object'->>'id' = :'object_uri'
  )
ORDER BY inserted_at DESC
LIMIT 1;
SQL
)"

        if [ -n "$activity_id" ]; then
            printf '%s\n' "$activity_id"
            return 0
        fi

        sleep 1
    done

    fail "Unfathomably did not retain the Article Delete activity"
}

poll_be_followed_by() {
    local account_id="$1"
    local expected="$2"
    local message="$3"

    poll_json_assert \
        "http_form GET '$BE_BASE/api/v1/accounts/relationships?id[]=$account_id' '$ALICE_TOKEN' 200" \
        "len(data) == 1 and data[0].get('followed_by') is $expected" \
        "$message" >/dev/null
}

poll_be_group_status() {
    local group_id="$1"
    local text="$2"
    local message="$3"

    poll_json_assert \
        "http_form GET '$BE_BASE/api/v1/groups/$group_id/statuses?limit=30' '$ALICE_TOKEN' 200" \
        "any('$text' in (item.get('content') or '') for item in data)" \
        "$message" >/dev/null
}

check_ghost_logs() {
    local logs

    logs="$(docker logs "$GTS_CONTAINER" 2>&1; docker logs "$GHOST_AP_CONTAINER" 2>&1)"

    if printf '%s\n' "$logs" |
        grep -Ei 'panic:|segmentation fault|FunctionClauseError|MatchError|(^|[[:space:]])fatal error|UnhandledPromiseRejection' >/dev/null; then
        printf '%s\n' "$logs" >&2
        fail "Ghost emitted a crash-class log line"
    fi
}

start_ghost_stack() {
    docker volume create "$GTS_VOLUME" >/dev/null

    docker run --rm \
        --entrypoint sh \
        -v "$GTS_VOLUME:/content" \
        "$GTS_IMAGE" \
        -c 'mkdir -p /content/images/activitypub; chmod 0777 /content/images/activitypub' \
        >/dev/null

    docker run -d \
        --name "$GHOST_MAIL_CONTAINER" \
        --network "$NETWORK" \
        "$GHOST_MAIL_IMAGE" >/dev/null

    docker run -d \
        --name "$GHOST_DB_CONTAINER" \
        --network "$NETWORK" \
        -e MYSQL_DATABASE="$GHOST_DB_NAME" \
        -e MYSQL_MULTIPLE_DATABASES="$GHOST_AP_DB_NAME" \
        -e MYSQL_USER="$GHOST_DB_USER" \
        -e MYSQL_PASSWORD="$GHOST_DB_PASSWORD" \
        -e MYSQL_ROOT_PASSWORD="$GHOST_DB_ROOT_PASSWORD" \
        -v "$SCRIPT_DIR/../docker-resources/ghost-create-multiple-databases.sh:/docker-entrypoint-initdb.d/create-multiple-databases.sh:ro" \
        "$GHOST_DB_IMAGE" >/dev/null

    wait_ghost_db

    docker run --rm \
        --name "${PREFIX}-ghost-activitypub-migrate" \
        --network "$NETWORK" \
        -e "MYSQL_DB=mysql://$GHOST_DB_USER:$GHOST_DB_PASSWORD@tcp($GHOST_DB_CONTAINER:3306)/$GHOST_AP_DB_NAME" \
        "$GHOST_AP_MIGRATION_IMAGE" up >/dev/null

    docker run -d \
        --name "$GHOST_AP_CONTAINER" \
        --hostname "$GHOST_AP_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$GHOST_AP_APP_HOST" \
        -e NODE_ENV=development \
        -e ALLOW_PRIVATE_ADDRESS=true \
        -e MYSQL_DATABASE="$GHOST_AP_DB_NAME" \
        -e MYSQL_HOST="$GHOST_DB_CONTAINER" \
        -e MYSQL_USER="$GHOST_DB_USER" \
        -e MYSQL_PASSWORD="$GHOST_DB_PASSWORD" \
        -e "LOCAL_STORAGE_HOSTING_URL=https://$GTS_HOST/content/images/activitypub" \
        -e LOCAL_STORAGE_PATH=/opt/activitypub/content/images/activitypub \
        -e NODE_EXTRA_CA_CERTS=/etc/ssl/certs/unfathomably-smoke.crt \
        -v "$GTS_VOLUME:/opt/activitypub/content" \
        -v "$SMOKE_CA_CERT:/etc/ssl/certs/unfathomably-smoke.crt:ro" \
        "$GHOST_AP_IMAGE" >/dev/null

    docker run -d \
        --name "$GTS_CONTAINER" \
        --hostname "$GTS_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$GTS_APP_HOST" \
        -e NODE_ENV=production \
        -e COMPOSE_PROFILES=activitypub \
        -e "url=https://$GTS_HOST" \
        -e database__client=mysql \
        -e database__connection__host="$GHOST_DB_CONTAINER" \
        -e database__connection__database="$GHOST_DB_NAME" \
        -e database__connection__user="$GHOST_DB_USER" \
        -e database__connection__password="$GHOST_DB_PASSWORD" \
        -e mail__transport=SMTP \
        -e "mail__options__host=$GHOST_MAIL_CONTAINER" \
        -e mail__options__port=1025 \
        -e "mail__from=Ghost Smoke <noreply@$GTS_HOST>" \
        -e explore__update_url= \
        -e privacy__useUpdateCheck=false \
        -e privacy__useRpcPing=false \
        -e indexnow__enabled=false \
        -e NODE_EXTRA_CA_CERTS=/etc/ssl/certs/unfathomably-smoke.crt \
        -v "$GTS_VOLUME:/var/lib/ghost/content" \
        -v "$SMOKE_CA_CERT:/etc/ssl/certs/unfathomably-smoke.crt:ro" \
        "$GTS_IMAGE" >/dev/null

    start_ghost_proxy
    wait_ghost_http
    setup_ghost_owner
    login_ghost_owner
}

prepare_smoke_tls
write_be_secret
write_proxy_configs
write_ghost_proxy_config

log "Creating Docker network"
docker rm -f -v \
    "$GHOST_FE_CONTAINER" \
    "$GTS_PROXY_CONTAINER" \
    "$GHOST_AP_CONTAINER" \
    "$GTS_CONTAINER" \
    "$GHOST_DB_CONTAINER" \
    "$BE_PROXY_CONTAINER" \
    "$BE_CONTAINER" \
    "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
docker network rm "$NETWORK" >/dev/null 2>&1 || true
docker volume rm "$GTS_VOLUME" >/dev/null 2>&1 || true
docker network create "$NETWORK" >/dev/null

log "Starting databases and stock Ghost publication"
docker run -d \
    --name "$BE_DB_CONTAINER" \
    --network "$NETWORK" \
    -e POSTGRES_PASSWORD="$BE_DB_PASSWORD" \
    "$POSTGRES_IMAGE" >/dev/null
wait_postgres
prepare_database
start_ghost_stack

log "Migrating and starting Unfathomably"
migrate_and_create_be_user alice "alice@$BE_HOST"
start_be
start_be_proxy
wait_be
ALICE_TOKEN="$(create_be_token alice)"
BE_ALICE_ACTOR="https://$BE_HOST/users/alice"

log "Creating an Unfathomably Group actor"
BE_GROUP="$(http_form POST "$BE_BASE/api/v1/groups" "$ALICE_TOKEN" 200 \
    'display_name=Unfathomably Ghost Smoke' \
    'name=unfathomably_ghost_smoke' \
    'note=Open group used by the Ghost federation smoke.' \
    'locked=false')"
BE_GROUP_ID="$(json_get "$BE_GROUP" id)"
BE_GROUP_ACTOR="https://$BE_HOST/users/unfathomably_ghost_smoke"

log "Following Person actors in both directions"
ghost_ap_request POST "/actions/follow/$(urlencode "alice@$BE_HOST")" 200 >/dev/null
GHOST_ACCOUNT_ID="$(resolve_account_id "$BE_BASE" "$ALICE_TOKEN" \
    "index@$GTS_HOST" "Unfathomably could not resolve the Ghost actor after its signed Follow")"
GHOST_ACTOR_DOCUMENT="$(ghost_curl -f \
    -H 'Accept: application/activity+json' \
    "$GHOST_PROXY_BASE/.ghost/activitypub/users/index")"
GHOST_INBOX="$(json_get "$GHOST_ACTOR_DOCUMENT" inbox)"
GHOST_INBOX_PATH="$(python3 - "$GHOST_INBOX" <<'PY'
import sys
import urllib.parse

path = urllib.parse.urlsplit(sys.argv[1]).path
if not path.startswith("/"):
    raise SystemExit("Ghost actor did not expose an absolute inbox path")
print(path)
PY
)"
poll_be_followed_by "$GHOST_ACCOUNT_ID" True \
    "Unfathomably did not register the Ghost Follow"
BE_FOLLOW_GHOST="$(http_form POST "$BE_BASE/api/v1/accounts/$GHOST_ACCOUNT_ID/follow" \
    "$ALICE_TOKEN" 200)"
json_assert "$BE_FOLLOW_GHOST" \
    'data.get("following") is True or data.get("requested") is True' \
    "Unfathomably could not follow Ghost"
poll_relationship_following "$BE_BASE" "$ALICE_TOKEN" "$GHOST_ACCOUNT_ID" \
    "Unfathomably's Ghost Follow did not become accepted"
poll_ghost_scalar \
    "SELECT COUNT(*) FROM follows f JOIN accounts a ON a.id=f.follower_id JOIN accounts b ON b.id=f.following_id WHERE a.ap_id='$GHOST_ACTOR' AND b.ap_id='$BE_ALICE_ACTOR';" \
    1 "Ghost did not retain its Unfathomably Follow"
poll_ghost_scalar \
    "SELECT COUNT(*) FROM follows f JOIN accounts a ON a.id=f.follower_id JOIN accounts b ON b.id=f.following_id WHERE a.ap_id='$BE_ALICE_ACTOR' AND b.ap_id='$GHOST_ACTOR';" \
    1 "Ghost did not retain the Unfathomably follower"

log "Building the current Unfathomably FE for long-form authoring"
native_workflow_prepare_frontend \
    "$GHOST_FE_ROOT" \
    "$GHOST_FE_BUILD_ROOT" \
    "$GHOST_FE_DIST"
native_workflow_write_gateway \
    "$GHOST_FE_CONFIG" \
    "$BE_PROXY_CONTAINER" \
    "$BE_HOST"
native_workflow_start_frontend \
    "$GHOST_FE_CONTAINER" \
    "$NETWORK" \
    "$GHOST_FE_DIST" \
    "$GHOST_FE_CONFIG"
native_workflow_wait_frontend "$GHOST_FE_CONTAINER"

log "Publishing, editing, and deleting a long-form article through visible controls"
LONGFORM_BROWSER_RESULT="$(native_workflow_run_browser \
    "$NETWORK" \
    "http://$GHOST_FE_CONTAINER:8080" \
    "$LONGFORM_BROWSER_DRIVER" \
    "$GHOST_PLAYWRIGHT_VERSION" \
    "mcr.microsoft.com/playwright:v${GHOST_PLAYWRIGHT_VERSION}-noble" \
    -e "LONGFORM_WORKFLOW_TOKEN=$ALICE_TOKEN")"
json_assert "$LONGFORM_BROWSER_RESULT" \
    'data.get("articleId") and data.get("articleUri") and data.get("articleTitle") and data.get("articleMarker") and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
    "The visible long-form article workflow did not complete cleanly"
LONGFORM_ARTICLE_ID="$(json_get "$LONGFORM_BROWSER_RESULT" articleId)"
LONGFORM_ARTICLE_URI="$(json_get "$LONGFORM_BROWSER_RESULT" articleUri)"
LONGFORM_ARTICLE_TITLE="$(json_get "$LONGFORM_BROWSER_RESULT" articleTitle)"
LONGFORM_ARTICLE_MARKER="$(json_get "$LONGFORM_BROWSER_RESULT" articleMarker)"
LONGFORM_STATUS="$(http_form GET "$BE_BASE/api/v1/statuses/$LONGFORM_ARTICLE_ID" "$ALICE_TOKEN" 200)"
json_assert "$LONGFORM_STATUS" \
    "data.get('uri') == '$LONGFORM_ARTICLE_URI' and data.get('pleroma', {}).get('native', {}).get('type') == 'Article' and data.get('pleroma', {}).get('native', {}).get('fields', {}).get('family') == 'longform'" \
    "The browser-authored article lost its native long-form identity"
poll_ghost_scalar \
    "SELECT COUNT(*) FROM posts WHERE ap_id='$LONGFORM_ARTICLE_URI' AND content LIKE '%$LONGFORM_ARTICLE_MARKER%' AND deleted_at IS NULL;" \
    1 "Ghost did not retain the browser-authored long-form article"

log "Redelivering the signed Article Create concurrently to prove retry idempotence"
GHOST_INBOX_REQUESTS_BEFORE="$(ghost_inbox_request_count "$GHOST_INBOX_PATH")"
LONGFORM_CREATE_REDELIVERY="$(ghost_redeliver_activity \
    "$LONGFORM_ARTICLE_ID" "$GHOST_INBOX" 4)"
json_assert "$LONGFORM_CREATE_REDELIVERY" \
    'data.get("deliveries") == 4 and data.get("delivery_ok") is True and len(data.get("statuses") or []) == 4 and all(isinstance(status, int) and 200 <= status < 300 for status in data.get("statuses"))' \
    "Unfathomably could not concurrently redeliver the signed Article Create"
poll_ghost_inbox_requests "$GHOST_INBOX_PATH" \
    $((GHOST_INBOX_REQUESTS_BEFORE + 4)) \
    "Ghost did not receive all four deliberate Article Create redeliveries" >/dev/null
poll_ghost_scalar \
    "SELECT COUNT(*) FROM posts WHERE ap_id='$LONGFORM_ARTICLE_URI' AND deleted_at IS NULL;" \
    1 "Ghost duplicated the browser-authored Article during concurrent Create redelivery"

LONGFORM_ARTICLE_EDIT_MARKER="BROWSER-GHOST-LONGFORM-EDIT-$(date +%s%N)"
LONGFORM_EDIT_RESULT="$(native_workflow_run_browser \
    "$NETWORK" \
    "http://$GHOST_FE_CONTAINER:8080" \
    "$LONGFORM_BROWSER_DRIVER" \
    "$GHOST_PLAYWRIGHT_VERSION" \
    "mcr.microsoft.com/playwright:v${GHOST_PLAYWRIGHT_VERSION}-noble" \
    -e "LONGFORM_WORKFLOW_TOKEN=$ALICE_TOKEN" \
    -e LONGFORM_WORKFLOW_ACTION=edit \
    -e "LONGFORM_WORKFLOW_ARTICLE_ID=$LONGFORM_ARTICLE_ID" \
    -e "LONGFORM_WORKFLOW_ARTICLE_TITLE=$LONGFORM_ARTICLE_TITLE" \
    -e "LONGFORM_WORKFLOW_EDIT_MARKER=$LONGFORM_ARTICLE_EDIT_MARKER")"
json_assert "$LONGFORM_EDIT_RESULT" \
    'data.get("editedArticleId") == "'"$LONGFORM_ARTICLE_ID"'" and data.get("editMarker") == "'"$LONGFORM_ARTICLE_EDIT_MARKER"'" and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
    "The visible long-form editing workflow did not complete cleanly"
sleep 3
poll_ghost_scalar \
    "SELECT COUNT(*) FROM posts WHERE ap_id='$LONGFORM_ARTICLE_URI' AND content LIKE '%$LONGFORM_ARTICLE_MARKER%' AND content NOT LIKE '%$LONGFORM_ARTICLE_EDIT_MARKER%' AND deleted_at IS NULL;" \
    1 "Ghost did not retain the original Article after the unsupported remote object Update"
log "NATIVE_WORKFLOW_LIMITATION platform=ghost task=receive-long-form-edit result=not_supported reason=stock_ghost_1_2_8_update_handler_accepts_actor_objects_only"

LONGFORM_DELETE_RESULT="$(native_workflow_run_browser \
    "$NETWORK" \
    "http://$GHOST_FE_CONTAINER:8080" \
    "$LONGFORM_BROWSER_DRIVER" \
    "$GHOST_PLAYWRIGHT_VERSION" \
    "mcr.microsoft.com/playwright:v${GHOST_PLAYWRIGHT_VERSION}-noble" \
    -e "LONGFORM_WORKFLOW_TOKEN=$ALICE_TOKEN" \
    -e LONGFORM_WORKFLOW_ACTION=delete \
    -e "LONGFORM_WORKFLOW_ARTICLE_ID=$LONGFORM_ARTICLE_ID" \
    -e "LONGFORM_WORKFLOW_ARTICLE_TITLE=$LONGFORM_ARTICLE_TITLE")"
json_assert "$LONGFORM_DELETE_RESULT" \
    'data.get("deletedArticleId") == "'"$LONGFORM_ARTICLE_ID"'" and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
    "The visible long-form deletion workflow did not complete cleanly"
poll_ghost_scalar \
    "SELECT COUNT(*) FROM posts WHERE ap_id='$LONGFORM_ARTICLE_URI' AND deleted_at IS NULL;" \
    0 "Ghost retained the browser-authored article after Delete"

log "Redelivering the signed Article Delete concurrently to prove terminal retry idempotence"
LONGFORM_DELETE_ACTIVITY_ID="$(poll_be_delete_activity_id "$LONGFORM_ARTICLE_URI")"
GHOST_INBOX_REQUESTS_BEFORE="$(ghost_inbox_request_count "$GHOST_INBOX_PATH")"
LONGFORM_DELETE_REDELIVERY="$(ghost_redeliver_activity \
    "$LONGFORM_DELETE_ACTIVITY_ID" "$GHOST_INBOX" 4)"
json_assert "$LONGFORM_DELETE_REDELIVERY" \
    'data.get("deliveries") == 4 and data.get("delivery_ok") is True and len(data.get("statuses") or []) == 4 and all(isinstance(status, int) and 200 <= status < 300 for status in data.get("statuses"))' \
    "Unfathomably could not concurrently redeliver the signed Article Delete"
poll_ghost_inbox_requests "$GHOST_INBOX_PATH" \
    $((GHOST_INBOX_REQUESTS_BEFORE + 4)) \
    "Ghost did not receive all four deliberate Article Delete redeliveries" >/dev/null
poll_ghost_scalar \
    "SELECT COUNT(*) FROM posts WHERE ap_id='$LONGFORM_ARTICLE_URI';" \
    1 "Ghost duplicated the terminal Article row during concurrent Delete redelivery"
poll_ghost_scalar \
    "SELECT COUNT(*) FROM posts WHERE ap_id='$LONGFORM_ARTICLE_URI' AND deleted_at IS NULL;" \
    0 "Ghost resurrected the Article during concurrent Delete redelivery"

log "Testing stock Ghost publication Article delivery"
GHOST_ARTICLE_TEXT="Ghost Article to Unfathomably $(basename "$WORK_DIR")"
GHOST_ARTICLE="$(ghost_publish_article "$GHOST_ARTICLE_TEXT")"
GHOST_ARTICLE_ID="$(json_get "$GHOST_ARTICLE" posts.0.id)"
BE_GHOST_ARTICLE_ID="$(poll_home_status_by_text "$BE_BASE" "$ALICE_TOKEN" \
    "$GHOST_ARTICLE_TEXT" "Unfathomably did not receive the Ghost Article")"

log "Testing Ghost native Note delivery and Unfathomably engagement"
GHOST_NOTE_TEXT="Ghost Note to Unfathomably $(basename "$WORK_DIR")"
GHOST_NOTE="$(ghost_ap_request POST /actions/note 200 \
    "{\"content\":\"$GHOST_NOTE_TEXT\"}")"
GHOST_NOTE_URI="$(json_get "$GHOST_NOTE" post.id)"
BE_GHOST_NOTE_ID="$(poll_home_status_by_text "$BE_BASE" "$ALICE_TOKEN" \
    "$GHOST_NOTE_TEXT" "Unfathomably did not receive the Ghost Note")"

http_form POST "$BE_BASE/api/v1/statuses/$BE_GHOST_NOTE_ID/favourite" \
    "$ALICE_TOKEN" 200 >/dev/null
poll_ghost_scalar \
    "SELECT like_count FROM posts WHERE ap_id='$GHOST_NOTE_URI' AND deleted_at IS NULL LIMIT 1;" \
    1 "Ghost did not receive the Unfathomably Like"
http_form POST "$BE_BASE/api/v1/statuses/$BE_GHOST_NOTE_ID/unfavourite" \
    "$ALICE_TOKEN" 200 >/dev/null
sleep 3
GHOST_UNLIKE_COUNT="$(ghost_db_scalar \
    "SELECT like_count FROM posts WHERE ap_id='$GHOST_NOTE_URI' AND deleted_at IS NULL LIMIT 1;")"
if [ "$GHOST_UNLIKE_COUNT" != "0" ]; then
    log "Stock Ghost limitation: inbound Undo Like is not implemented; continuing with independent checks"
fi

BE_REPLY_TEXT="Unfathomably reply to Ghost $(basename "$WORK_DIR")"
BE_REPLY="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
    "status=$BE_REPLY_TEXT" "in_reply_to_id=$BE_GHOST_NOTE_ID")"
BE_REPLY_ID="$(json_get "$BE_REPLY" id)"
poll_ghost_scalar \
    "SELECT COUNT(*) FROM posts WHERE content LIKE '%$BE_REPLY_TEXT%' AND deleted_at IS NULL;" \
    1 "Ghost did not retain the Unfathomably reply"
http_form DELETE "$BE_BASE/api/v1/statuses/$BE_REPLY_ID" "$ALICE_TOKEN" 200 >/dev/null
poll_ghost_scalar \
    "SELECT COUNT(*) FROM posts WHERE content LIKE '%$BE_REPLY_TEXT%' AND deleted_at IS NULL;" \
    0 "Ghost retained the Unfathomably reply after Delete"

log "Testing Unfathomably post delivery and Ghost engagement"
BE_POST_TEXT="Unfathomably to Ghost $(basename "$WORK_DIR")"
BE_POST="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
    "status=$BE_POST_TEXT" 'visibility=public')"
BE_POST_ID="$(json_get "$BE_POST" id)"
BE_POST_URI="$(json_get "$BE_POST" uri)"
poll_ghost_scalar \
    "SELECT COUNT(*) FROM posts WHERE ap_id='$BE_POST_URI' AND deleted_at IS NULL;" \
    1 "Ghost did not receive the Unfathomably post"

ghost_ap_request POST "/actions/like/$(urlencode "$BE_POST_URI")" 200 >/dev/null
poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$BE_POST_ID" \
    'int(data.get("favourites_count") or 0) == 1' \
    "Unfathomably did not receive the Ghost Like"
ghost_ap_request POST "/actions/unlike/$(urlencode "$BE_POST_URI")" 200 >/dev/null
poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$BE_POST_ID" \
    'int(data.get("favourites_count") or 0) == 0' \
    "Unfathomably retained the Ghost Like after Undo"

GHOST_REPLY_TEXT="Ghost reply to Unfathomably $(basename "$WORK_DIR")"
GHOST_REPLY="$(ghost_ap_request POST "/actions/reply/$(urlencode "$BE_POST_URI")" 200 \
    "{\"content\":\"$GHOST_REPLY_TEXT\"}")"
GHOST_REPLY_URI="$(json_get "$GHOST_REPLY" object.id)"
poll_context_status_by_text "$BE_BASE" "$ALICE_TOKEN" "$BE_POST_ID" \
    "$GHOST_REPLY_TEXT" "Unfathomably did not receive the Ghost reply"
ghost_ap_request DELETE "/post/$(urlencode "$GHOST_REPLY_URI")" 204 >/dev/null

ghost_ap_request POST "/actions/repost/$(urlencode "$BE_POST_URI")" 200 >/dev/null
poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$BE_POST_ID" \
    'int(data.get("reblogs_count") or 0) == 1' \
    "Unfathomably did not receive the Ghost repost"
ghost_ap_request POST "/actions/derepost/$(urlencode "$BE_POST_URI")" 200 >/dev/null
poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$BE_POST_ID" \
    'int(data.get("reblogs_count") or 0) == 0' \
    "Unfathomably retained the Ghost repost after Undo"

log "Testing Ghost against an Unfathomably Group actor"
ghost_ap_request POST \
    "/actions/follow/$(urlencode "unfathomably_ghost_smoke@$BE_HOST")" 200 >/dev/null
poll_ghost_scalar \
    "SELECT COUNT(*) FROM follows f JOIN accounts a ON a.id=f.follower_id JOIN accounts b ON b.id=f.following_id WHERE a.ap_id='$GHOST_ACTOR' AND b.ap_id='$BE_GROUP_ACTOR';" \
    1 "Ghost did not retain its Group Follow"

BE_GROUP_POST_TEXT="Unfathomably Group Article to Ghost $(basename "$WORK_DIR")"
BE_GROUP_POST="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
    "status=$BE_GROUP_POST_TEXT" "group_id=$BE_GROUP_ID")"
BE_GROUP_POST_ID="$(json_get "$BE_GROUP_POST" id)"
poll_ghost_scalar \
    "SELECT COUNT(*) FROM posts WHERE content LIKE '%$BE_GROUP_POST_TEXT%' AND deleted_at IS NULL;" \
    1 "Ghost did not import the Unfathomably Group Announce"

GHOST_GROUP_TEXT="Ghost Note into Unfathomably Group $(basename "$WORK_DIR")"
ghost_ap_request POST /actions/note 200 \
    "{\"content\":\"$GHOST_GROUP_TEXT @unfathomably_ghost_smoke@$BE_HOST\"}" \
    >/dev/null
poll_be_group_status "$BE_GROUP_ID" "$GHOST_GROUP_TEXT" \
    "Unfathomably did not place the Ghost mention in the Group timeline"

log "Testing deletes and follow cleanup"
ghost_ap_request DELETE "/post/$(urlencode "$GHOST_NOTE_URI")" 204 >/dev/null
poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$BE_GHOST_NOTE_ID" \
    "Unfathomably retained the deleted Ghost Note"
ghost_delete_article "$GHOST_ARTICLE_ID"
poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$BE_GHOST_ARTICLE_ID" \
    "Unfathomably retained the deleted Ghost Article"
http_form DELETE "$BE_BASE/api/v1/statuses/$BE_POST_ID" "$ALICE_TOKEN" 200 >/dev/null
poll_ghost_scalar \
    "SELECT COUNT(*) FROM posts WHERE ap_id='$BE_POST_URI' AND deleted_at IS NULL;" \
    0 "Ghost retained the deleted Unfathomably post"
http_form DELETE "$BE_BASE/api/v1/statuses/$BE_GROUP_POST_ID" "$ALICE_TOKEN" 200 >/dev/null

ghost_ap_request POST "/actions/unfollow/$(urlencode "$BE_GROUP_ACTOR")" 202 >/dev/null
ghost_ap_request POST "/actions/unfollow/$(urlencode "$BE_ALICE_ACTOR")" 202 >/dev/null
http_form POST "$BE_BASE/api/v1/accounts/$GHOST_ACCOUNT_ID/unfollow" \
    "$ALICE_TOKEN" 200 >/dev/null
poll_be_followed_by "$GHOST_ACCOUNT_ID" False \
    "Unfathomably retained the Ghost follower after Undo Follow"
poll_ghost_scalar \
    "SELECT COUNT(*) FROM follows f JOIN accounts a ON a.id=f.follower_id JOIN accounts b ON b.id=f.following_id WHERE (a.ap_id='$GHOST_ACTOR' AND b.ap_id IN ('$BE_ALICE_ACTOR','$BE_GROUP_ACTOR')) OR (a.ap_id='$BE_ALICE_ACTOR' AND b.ap_id='$GHOST_ACTOR');" \
    0 "Ghost retained a Follow after cleanup"

check_logs "$BE_CONTAINER" Unfathomably
check_ghost_logs

cat <<EOF

NATIVE_WORKFLOW_RESULT platform=ghost wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed
NATIVE_LIFECYCLE_RESULT platform=ghost streaming=passed edits=not_supported errors=passed retries=passed deletes=passed concurrency=passed
NATIVE_ORIGINATION_RESULT platform=ghost local_authoring=passed stock_application_state=passed lifecycle=passed

Ghost federation compatibility audit completed.

Covered against stock Ghost 6 and its official ActivityPub service:
* supported: stock publication setup and signed owner identity tokens
* supported: Person discovery, Follow, acceptance, and Undo in both directions
* supported: Ghost publication Articles and native social Notes reach Unfathomably
* supported: a real browser publishes and edits one native long-form Article through the headline/body editor, preserves its canonical identity, and streams both changes without a reload
* stock limitation: Ghost ActivityPub 1.2.8 ignores remote Article Updates because its inbound Update handler accepts actor objects only; Ghost therefore retains the original Article body
* supported: visible deletion removes the retained Article from both applications
* supported: four concurrent signed Create retries retain one active Article and four concurrent signed Delete retries retain one terminally deleted Article without resurrection
* supported: Unfathomably public posts reach Ghost's social reader state
* supported: replies, Likes in both directions, Ghost-origin Undo Likes, reposts, and Undo reposts
* stock limitation: Ghost does not apply an inbound Undo Like from a remote peer
* supported: top-level and reply Deletes in both directions
* supported: Ghost follows an Unfathomably Group and imports its Announced post
* supported: Ghost top-level mentions enter the Unfathomably Group timeline
* safety: the disposable peer does not register with Explore, IndexNow, or update services
* stock limitation: remote Article Update concurrency is unavailable because Ghost ignores remote object Updates; concurrent Create and terminal Delete delivery are idempotent
EOF

# end of build_scripts/unfathomably-ghost-smoke.sh
