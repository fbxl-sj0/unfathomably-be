#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-loops-smoke.sh
#
# Purpose:
#
#   Run current stock Loops against a disposable Unfathomably instance and
#   prove the video-oriented ActivityPub workflows Loops actually implements.
#
# Responsibilities:
#
#   * build a pinned official Loops source revision when no audited image exists
#   * boot Loops with its MySQL, Redis, MinIO, Horizon, and HTTPS topology
#   * preserve Loops' normal SSRF checks on an isolated public-looking subnet
#   * exercise video, comment, nested reply, like, repost, delete, and follow
#     behavior in every direction the stock peer supports
#   * verify asynchronous results against both applications and databases
#   * report stock Loops limitations without hiding unclassified failures
#
# This file intentionally does NOT contain:
#
#   * production deployment logic
#   * patched Loops source or private-network SSRF bypasses
#   * synthetic success for Loops routes whose controller methods are absent
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-loops-smoke}"
BE_HOST="${BE_HOST:-unfathomably-loops.test}"
BE_PORT="${BE_PORT:-4991}"
GTS_HOST="${LOOPS_HOST:-loops-ref.test}"
GTS_PORT="${LOOPS_PORT:-4992}"
GTS_APP_PORT=8080
GTS_LABEL=Loops
GTS_USERNAME=loopssmoke
SMOKE_TLS=1
BE_FEDERATION_SCHEME=https
BE_FEDERATION_PORT=443

# Reuse the established Unfathomably database, TLS, HTTP, and Mastodon API
# helpers. This script replaces the peer topology and test workflow below.
# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"

# The sourced GoToSocial helpers already provide this base implementation.
# Renaming its wrapper under the same base name would make it recurse forever.

LOOPS_REPOSITORY="${LOOPS_REPOSITORY:-https://github.com/joinloops/loops-server.git}"
LOOPS_REF="${LOOPS_REF:-b01ed9d9b8b49571c7cc50e4dce985dcb1869cb3}"
LOOPS_IMAGE="${LOOPS_IMAGE:-unfathomably-peer/loops-server:source-${LOOPS_REF:0:7}}"
LOOPS_BASE="https://127.0.0.1:$GTS_PORT"
LOOPS_SOURCE_DIR="$WORK_DIR/loops-server"
LOOPS_ENV="$WORK_DIR/loops.env"
LOOPS_VIDEO="$WORK_DIR/loops-smoke.mp4"
LOOPS_CA_BUNDLE="$WORK_DIR/loops-ca-bundle.crt"

LOOPS_DB_CONTAINER="${PREFIX}-loops-db"
LOOPS_REDIS_CONTAINER="${PREFIX}-loops-redis"
LOOPS_MINIO_CONTAINER="${PREFIX}-loops-minio"
LOOPS_HORIZON_CONTAINER="${PREFIX}-loops-horizon"
LOOPS_APP_CONTAINER="$GTS_CONTAINER"
LOOPS_PROXY_CONTAINER="$GTS_PROXY_CONTAINER"

LOOPS_DB_VOLUME="${PREFIX}-loops-db-data"
LOOPS_REDIS_VOLUME="${PREFIX}-loops-redis-data"
LOOPS_MINIO_VOLUME="${PREFIX}-loops-minio-data"

NETWORK_SUBNET="${LOOPS_NETWORK_SUBNET:-44.31.100.0/24}"
LOOPS_DB_IP="${LOOPS_DB_IP:-44.31.100.2}"
LOOPS_REDIS_IP="${LOOPS_REDIS_IP:-44.31.100.3}"
LOOPS_MINIO_IP="${LOOPS_MINIO_IP:-44.31.100.4}"
LOOPS_APP_IP="${LOOPS_APP_IP:-44.31.100.5}"
LOOPS_HORIZON_IP="${LOOPS_HORIZON_IP:-44.31.100.6}"
LOOPS_PROXY_IP="${LOOPS_PROXY_IP:-44.31.100.10}"
BE_PROXY_IP="${BE_PROXY_IP:-44.31.100.20}"
BE_APP_IP="${BE_APP_IP:-44.31.100.21}"
BE_DB_IP="${BE_DB_IP:-44.31.100.22}"

LOOPS_DB_PASSWORD="${LOOPS_DB_PASSWORD:-loops-smoke-db}"
LOOPS_DB_ROOT_PASSWORD="${LOOPS_DB_ROOT_PASSWORD:-loops-smoke-root}"
LOOPS_REDIS_PASSWORD="${LOOPS_REDIS_PASSWORD:-loops-smoke-redis}"
LOOPS_MINIO_USER="${LOOPS_MINIO_USER:-loops-smoke}"
LOOPS_MINIO_PASSWORD="${LOOPS_MINIO_PASSWORD:-loops-smoke-secret}"
LOOPS_USERNAME="${LOOPS_USERNAME:-loopssmoke}"

MYSQL_IMAGE="${MYSQL_IMAGE:-mysql:9}"
REDIS_IMAGE="${REDIS_IMAGE:-redis:8-trixie}"
S3_IMAGE="${S3_IMAGE:-${MINIO_IMAGE:-rustfs/rustfs:1.0.0}}"
AWS_CLI_IMAGE="${AWS_CLI_IMAGE:-${MINIO_MC_IMAGE:-public.ecr.aws/aws-cli/aws-cli:latest}}"

LOOPS_BE_SECURITY_ARGS=()
case "${UNFATHOMABLY_SMOKE_NESTED_MEDIA:-0}" in
    0) ;;
    1)
        # Only the disposable parent needs these namespace permissions. Media
        # still runs through the application's confined decoder subprocess.
        LOOPS_BE_SECURITY_ARGS=(
            --security-opt seccomp=unconfined
            --security-opt apparmor=unconfined
            --security-opt systempaths=unconfined
        )
        ;;
    *) fail "UNFATHOMABLY_SMOKE_NESTED_MEDIA must be 0 or 1" ;;
esac

loops_aws_cli() {
    local aws_config="$WORK_DIR/aws-cli-config"

    if [ ! -f "$aws_config" ]; then
        (
            umask 077
            printf '[default]\nregion = us-east-1\ns3 =\n    addressing_style = path\n' \
                >"$aws_config"
        )
    fi

    docker run --rm \
        --network "$NETWORK" \
        -e "AWS_ACCESS_KEY_ID=$LOOPS_MINIO_USER" \
        -e "AWS_SECRET_ACCESS_KEY=$LOOPS_MINIO_PASSWORD" \
        -e AWS_DEFAULT_REGION=us-east-1 \
        -e AWS_EC2_METADATA_DISABLED=true \
        -v "$aws_config:/root/.aws/config:ro" \
        "$AWS_CLI_IMAGE" \
        --endpoint-url "http://$LOOPS_MINIO_CONTAINER:9000" \
        "$@"
}

cleanup() {
    local status="$?"

    trap - EXIT

    if [ "$KEEP_CONTAINERS" = "1" ]; then
        printf '\nKEEP_CONTAINERS=1, leaving containers and work directory in place.\n' >&2
        exit "$status"
    fi

    docker rm -f -v \
        "$LOOPS_PROXY_CONTAINER" \
        "$LOOPS_HORIZON_CONTAINER" \
        "$LOOPS_APP_CONTAINER" \
        "$LOOPS_MINIO_CONTAINER" \
        "$LOOPS_REDIS_CONTAINER" \
        "$LOOPS_DB_CONTAINER" \
        "$BE_PROXY_CONTAINER" \
        "$BE_CONTAINER" \
        "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    docker volume rm \
        "$LOOPS_DB_VOLUME" \
        "$LOOPS_REDIS_VOLUME" \
        "$LOOPS_MINIO_VOLUME" >/dev/null 2>&1 || true
    rm -rf "$WORK_DIR"
    exit "$status"
}

trap cleanup EXIT

write_proxy_configs() {
    base_write_proxy_configs

    cat >"$GTS_NGINX_CONF" <<EOF
server {
    listen 80;
    server_name $GTS_HOST;
    return 308 https://\$host\$request_uri;
}

server {
    listen 443 ssl;
    server_name $GTS_HOST;
    ssl_certificate /etc/nginx/tls/server.crt;
    ssl_certificate_key /etc/nginx/tls/server.key;
    client_max_body_size 120m;

    location /media/ {
        proxy_pass http://$LOOPS_MINIO_CONTAINER:9000/loops/;
        proxy_set_header Host $LOOPS_MINIO_CONTAINER:9000;
    }

    location / {
        proxy_pass http://$LOOPS_APP_CONTAINER:8080;
        proxy_http_version 1.1;
        proxy_set_header Host $GTS_HOST;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$http_connection;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Host $GTS_HOST;
        proxy_set_header X-Forwarded-Proto https;
    }
}
EOF
}

start_be() {
    # Keep the fixed Loops network address while retaining the shared source
    # mounts and dependency/build cache used by the base smoke helpers.
    prepare_be_run_root

    docker run -d \
        --name "$BE_CONTAINER" \
        --hostname "$BE_APP_HOST" \
        --network "$NETWORK" \
        --ip "$BE_APP_IP" \
        --network-alias "$BE_APP_HOST" \
        "${LOOPS_BE_SECURITY_ARGS[@]}" \
        -e MIX_ENV=dev \
        -e MIX_HOME="$SMOKE_MIX_HOME" \
        -e HEX_HOME="$SMOKE_HEX_HOME" \
        -e SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt \
        -v "$SMOKE_CA_CERT:/usr/local/share/ca-certificates/unfathomably-smoke.crt:ro" \
        -v "$BE_RUN_ROOT:/work" \
        "${BE_SOURCE_MOUNTS[@]}" \
        -v "$BE_DEPS_CACHE:/work/deps" \
        -v "$BE_BUILD_CACHE:/work/_build" \
        -v "$BE_SECRET:/work/config/dev.secret.exs:ro" \
        "$IMAGE" \
        bash -lc "set -euo pipefail; update-ca-certificates >/dev/null; cd /work; ${MIX_DEPENDENCY_SETUP}exec mix phx.server" \
        >/dev/null
}

start_be_proxy() {
    docker run -d \
        --name "$BE_PROXY_CONTAINER" \
        --hostname "$BE_PROXY_CONTAINER" \
        --network "$NETWORK" \
        --ip "$BE_PROXY_IP" \
        --network-alias "$BE_HOST" \
        -p "127.0.0.1:$BE_PORT:80" \
        -v "$SMOKE_TLS_DIR:/etc/nginx/tls:ro" \
        -v "$BE_NGINX_CONF:/etc/nginx/conf.d/default.conf:ro" \
        "$NGINX_IMAGE" >/dev/null
}

remove_old_stack() {
    docker rm -f -v \
        "$LOOPS_PROXY_CONTAINER" \
        "$LOOPS_HORIZON_CONTAINER" \
        "$LOOPS_APP_CONTAINER" \
        "$LOOPS_MINIO_CONTAINER" \
        "$LOOPS_REDIS_CONTAINER" \
        "$LOOPS_DB_CONTAINER" \
        "$BE_PROXY_CONTAINER" \
        "$BE_CONTAINER" \
        "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    docker volume rm \
        "$LOOPS_DB_VOLUME" \
        "$LOOPS_REDIS_VOLUME" \
        "$LOOPS_MINIO_VOLUME" >/dev/null 2>&1 || true
}

prepare_loops_image() {
    if docker image inspect "$LOOPS_IMAGE" >/dev/null 2>&1; then
        return 0
    fi

    log "Building stock Loops source $LOOPS_REF"
    require_command git

    mkdir -p "$LOOPS_SOURCE_DIR"
    git -C "$LOOPS_SOURCE_DIR" init -q
    git -C "$LOOPS_SOURCE_DIR" remote add origin "$LOOPS_REPOSITORY"
    git -C "$LOOPS_SOURCE_DIR" fetch -q --depth 1 origin "$LOOPS_REF"
    git -C "$LOOPS_SOURCE_DIR" checkout -q --detach FETCH_HEAD

    [ "$(git -C "$LOOPS_SOURCE_DIR" rev-parse HEAD)" = "$LOOPS_REF" ] ||
        fail "Loops source checkout did not resolve to $LOOPS_REF"

    docker build -t "$LOOPS_IMAGE" "$LOOPS_SOURCE_DIR"
}

prepare_loops_ca_bundle() {
    # Loops uses Laravel's verified HTTPS client for WebFinger and actor
    # discovery. Extend the image's ordinary system roots with only this
    # run's short-lived smoke CA instead of disabling certificate checks.
    docker run --rm --entrypoint cat "$LOOPS_IMAGE" \
        /etc/ssl/certs/ca-certificates.crt >"$LOOPS_CA_BUNDLE"
    cat "$SMOKE_CA_CERT" >>"$LOOPS_CA_BUNDLE"
}

write_loops_environment() {
    cat >"$LOOPS_ENV" <<EOF
APP_NAME=Loops Smoke
APP_ENV=production
APP_KEY=base64:k5Xgx2f7wucvnFF594a0j2996YX0ToP6SUAskHWOwgM=
APP_DEBUG=false
APP_URL=https://$GTS_HOST
APP_TIMEZONE=UTC
APP_LOCALE=en
APP_FALLBACK_LOCALE=en
APP_FAKER_LOCALE=en_US
DB_CONNECTION=mysql
DB_HOST=$LOOPS_DB_CONTAINER
DB_PORT=3306
DB_DATABASE=loops
DB_USERNAME=loops
DB_PASSWORD=$LOOPS_DB_PASSWORD
DB_ROOT_PASSWORD=$LOOPS_DB_ROOT_PASSWORD
REDIS_CLIENT=phpredis
REDIS_HOST=$LOOPS_REDIS_CONTAINER
REDIS_PASSWORD=$LOOPS_REDIS_PASSWORD
REDIS_PORT=6379
CACHE_STORE=redis
CACHE_PREFIX=loops_smoke_
HORIZON_PREFIX=loops_smoke_horizon_
SESSION_DRIVER=database
SESSION_LIFETIME=120
SESSION_ENCRYPT=false
SESSION_PATH=/
SESSION_DOMAIN=$GTS_HOST
SESSION_SECURE_COOKIE=true
QUEUE_CONNECTION=redis
LOG_CHANNEL=stderr
LOG_LEVEL=debug
MAIL_MAILER=log
MAIL_FROM_ADDRESS=smoke@$GTS_HOST
MAIL_FROM_NAME=Loops Smoke
FILESYSTEM_DISK=local
AWS_ACCESS_KEY_ID=$LOOPS_MINIO_USER
AWS_SECRET_ACCESS_KEY=$LOOPS_MINIO_PASSWORD
AWS_DEFAULT_REGION=us-east-1
AWS_BUCKET=loops
AWS_ENDPOINT=http://$LOOPS_MINIO_CONTAINER:9000
AWS_USE_PATH_STYLE_ENDPOINT=true
AWS_URL=https://$GTS_HOST/media
AWS_REQUEST_CHECKSUM_CALCULATION=WHEN_REQUIRED
AWS_RESPONSE_CHECKSUM_VALIDATION=WHEN_REQUIRED
FFMPEG_BINARIES=/usr/bin/ffmpeg
FFPROBE_BINARIES=/usr/bin/ffprobe
BROADCAST_CONNECTION=log
PHP_CLI_SERVER_WORKERS=4
PHP_MEMORY_LIMIT=512M
PHP_POST_MAX_SIZE=120M
PHP_UPLOAD_MAX_FILE_SIZE=120M
BCRYPT_ROUNDS=8
SSL_MODE=off
SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
CURL_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt
AUTORUN_ENABLED=true
AUTORUN_LARAVEL_MIGRATION=true
AUTORUN_LARAVEL_MIGRATION_ISOLATION=true
AUTORUN_LARAVEL_STORAGE_LINK=true
AUTORUN_LARAVEL_CONFIG_CACHE=true
AUTORUN_LARAVEL_EVENT_CACHE=true
AUTORUN_LARAVEL_ROUTE_CACHE=true
AUTORUN_LARAVEL_VIEW_CACHE=true
EOF
}

wait_loops_mysql() {
    for _ in $(seq 1 120); do
        if docker exec "$LOOPS_DB_CONTAINER" mysqladmin ping \
            -uroot -p"$LOOPS_DB_ROOT_PASSWORD" --silent >/dev/null 2>&1; then
            return 0
        fi

        sleep 1
    done

    docker logs "$LOOPS_DB_CONTAINER" >&2 || true
    fail "Loops MySQL did not become ready"
}

start_loops_dependencies() {
    docker volume create "$LOOPS_DB_VOLUME" >/dev/null
    docker volume create "$LOOPS_REDIS_VOLUME" >/dev/null
    docker volume create "$LOOPS_MINIO_VOLUME" >/dev/null

    docker run -d \
        --name "$LOOPS_DB_CONTAINER" \
        --network "$NETWORK" \
        --ip "$LOOPS_DB_IP" \
        --network-alias "$LOOPS_DB_CONTAINER" \
        -e MYSQL_DATABASE=loops \
        -e MYSQL_USER=loops \
        -e MYSQL_PASSWORD="$LOOPS_DB_PASSWORD" \
        -e MYSQL_ROOT_PASSWORD="$LOOPS_DB_ROOT_PASSWORD" \
        -v "$LOOPS_DB_VOLUME:/var/lib/mysql" \
        "$MYSQL_IMAGE" >/dev/null

    docker run -d \
        --name "$LOOPS_REDIS_CONTAINER" \
        --network "$NETWORK" \
        --ip "$LOOPS_REDIS_IP" \
        --network-alias "$LOOPS_REDIS_CONTAINER" \
        -v "$LOOPS_REDIS_VOLUME:/data" \
        "$REDIS_IMAGE" redis-server --requirepass "$LOOPS_REDIS_PASSWORD" >/dev/null

    docker run -d \
        --name "$LOOPS_MINIO_CONTAINER" \
        --network "$NETWORK" \
        --ip "$LOOPS_MINIO_IP" \
        --network-alias "$LOOPS_MINIO_CONTAINER" \
        -e "RUSTFS_ACCESS_KEY=$LOOPS_MINIO_USER" \
        -e "RUSTFS_SECRET_KEY=$LOOPS_MINIO_PASSWORD" \
        -e RUSTFS_ADDRESS=:9000 \
        -e RUSTFS_CONSOLE_ADDRESS=:9001 \
        -e RUSTFS_CONSOLE_ENABLE=true \
        -e RUSTFS_OBS_LOGGER_LEVEL=error \
        -v "$LOOPS_MINIO_VOLUME:/data" \
        "$S3_IMAGE" /data >/dev/null

    wait_loops_mysql

    local s3_ready=0

    for _ in $(seq 1 90); do
        if loops_aws_cli s3api list-buckets >/dev/null 2>&1; then
            s3_ready=1
            break
        fi

        sleep 1
    done

    if [ "$s3_ready" -ne 1 ]; then
        docker logs "$LOOPS_MINIO_CONTAINER" >&2 || true
        fail "RustFS did not become ready within 90 seconds"
    fi

    loops_aws_cli s3api create-bucket --bucket loops >/dev/null
    loops_aws_cli s3api put-bucket-policy \
        --bucket loops \
        --policy '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":"*","Action":"s3:GetObject","Resource":"arn:aws:s3:::loops/*"}]}' \
        >/dev/null
}

start_loops_application() {
    docker run -d \
        --name "$LOOPS_APP_CONTAINER" \
        --hostname "$LOOPS_APP_CONTAINER" \
        --network "$NETWORK" \
        --ip "$LOOPS_APP_IP" \
        --network-alias "$LOOPS_APP_CONTAINER" \
        --env-file "$LOOPS_ENV" \
        -v "$LOOPS_CA_BUNDLE:/etc/ssl/certs/ca-certificates.crt:ro" \
        "$LOOPS_IMAGE" >/dev/null

    docker run -d \
        --name "$LOOPS_PROXY_CONTAINER" \
        --hostname "$LOOPS_PROXY_CONTAINER" \
        --network "$NETWORK" \
        --ip "$LOOPS_PROXY_IP" \
        --network-alias "$GTS_HOST" \
        -p "127.0.0.1:$GTS_PORT:443" \
        -v "$SMOKE_TLS_DIR:/etc/nginx/tls:ro" \
        -v "$GTS_NGINX_CONF:/etc/nginx/conf.d/default.conf:ro" \
        "$NGINX_IMAGE" >/dev/null
}

wait_loops() {
    for _ in $(seq 1 180); do
        if curl -kfsS "$LOOPS_BASE/ping" >/dev/null 2>&1; then
            return 0
        fi

        sleep 1
    done

    docker logs "$LOOPS_APP_CONTAINER" >&2 || true
    fail "Timed out waiting for Loops at $LOOPS_BASE"
}

loops_mysql() {
    docker exec "$LOOPS_DB_CONTAINER" mysql \
        -uloops -p"$LOOPS_DB_PASSWORD" loops -NBe "$1" 2>/dev/null
}

poll_mysql_value() {
    local query="$1"
    local message="$2"
    local value=""

    for _ in $(seq 1 120); do
        value="$(loops_mysql "$query" || true)"

        if [ -n "$value" ]; then
            printf '%s\n' "$value"
            return 0
        fi

        sleep 2
    done

    fail "$message"
}

poll_mysql_count() {
    local query="$1"
    local expected="$2"
    local message="$3"
    local value=""

    for _ in $(seq 1 120); do
        value="$(loops_mysql "$query" || true)"

        if [ "$value" = "$expected" ]; then
            return 0
        fi

        sleep 2
    done

    fail "$message; final count was ${value:-unavailable}"
}

loops_request() {
    local method="$1"
    local path="$2"
    local expected="$3"
    shift 3

    local response status body
    response="$(curl -ksS -X "$method" \
        -H 'Accept: application/json' \
        -H "Authorization: Bearer $LOOPS_TOKEN" \
        -w '\n%{http_code}' \
        "$@" "$LOOPS_BASE$path")"
    status="${response##*$'\n'}"
    body="${response%$'\n'*}"

    case ",$expected," in
        *",$status,"*)
            printf '%s\n' "$body"
            ;;
        *)
            printf '%s\n' "$body" >&2
            fail "Loops $method $path returned HTTP $status, expected $expected"
            ;;
    esac
}

be_upload_media() {
    local file="$1"
    local description="$2"
    local response status body

    response="$(curl -sS -X POST \
        -H 'Accept: application/json' \
        -H "Authorization: Bearer $ALICE_TOKEN" \
        -F "file=@$file;type=video/mp4" \
        -F "description=$description" \
        -w '\n%{http_code}' \
        "$BE_BASE/api/v1/media")"
    status="${response##*$'\n'}"
    body="${response%$'\n'*}"

    if [ "$status" != "200" ] && [ "$status" != "202" ]; then
        printf '%s\n' "$body" >&2
        fail "Unfathomably media upload returned HTTP $status"
    fi

    printf '%s\n' "$body"
}

find_context_status_id() {
    local parent_id="$1"
    local text="$2"
    local message="$3"
    local result=""
    local id=""

    for _ in $(seq 1 120); do
        result="$(http_form GET "$BE_BASE/api/v1/statuses/$parent_id/context" "$ALICE_TOKEN" 200 || true)"
        id="$(JSON_INPUT="$result" EXPECTED_TEXT="$text" python3 - <<'PY'
import json
import os

data = json.loads(os.environ["JSON_INPUT"])
text = os.environ["EXPECTED_TEXT"]
for status in data.get("descendants", []):
    content = status.get("content") or status.get("text") or ""
    if text in content:
        print(status["id"])
        raise SystemExit(0)
raise SystemExit(1)
PY
)" && {
            printf '%s\n' "$id"
            return 0
        }

        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

create_video_fixture() {
    local ffmpeg_image
    local fixture_dir
    local fixture_name

    if command -v ffmpeg >/dev/null 2>&1; then
        ffmpeg -hide_banner -loglevel error -y \
            -f lavfi -i 'testsrc2=size=640x360:rate=30' \
            -f lavfi -i 'sine=frequency=880:sample_rate=44100' \
            -t 6 -c:v libx264 -preset veryfast -b:v 900k -pix_fmt yuv420p \
            -c:a aac -b:a 96k -movflags +faststart "$LOOPS_VIDEO"
    else
        ffmpeg_image="${UNFATHOMABLY_SMOKE_IMAGE:-${SMOKE_IMAGE:-unfathomably-elixir-smoke:otp29}}"
        fixture_dir="$(dirname "$LOOPS_VIDEO")"
        fixture_name="$(basename "$LOOPS_VIDEO")"

        docker image inspect "$ffmpeg_image" >/dev/null 2>&1 ||
            fail "Host ffmpeg is unavailable and smoke image $ffmpeg_image is not built"

        docker run --rm --entrypoint ffmpeg \
            -v "$fixture_dir:/fixture" \
            "$ffmpeg_image" \
            -hide_banner -loglevel error -y \
            -f lavfi -i 'testsrc2=size=640x360:rate=30' \
            -f lavfi -i 'sine=frequency=880:sample_rate=44100' \
            -t 6 -c:v libx264 -preset veryfast -b:v 900k -pix_fmt yuv420p \
            -c:a aac -b:a 96k -movflags +faststart "/fixture/$fixture_name"
    fi

    [ "$(wc -c <"$LOOPS_VIDEO")" -gt 250000 ] ||
        fail "Generated Loops fixture is too small to exercise normal video processing"
}

bootstrap_loops() {
    log "Bootstrapping Loops through its supported administration commands"
    docker exec "$LOOPS_APP_CONTAINER" php artisan db:seed \
        --class=AdminSettingsSeeder --force >/dev/null
    docker exec "$LOOPS_APP_CONTAINER" php artisan passport:keys --force >/dev/null
    docker exec "$LOOPS_APP_CONTAINER" php artisan passport:client \
        --personal --name='Unfathomably Loops smoke' --no-interaction >/dev/null
    docker exec "$LOOPS_APP_CONTAINER" php artisan create-admin-account \
        --name='Loops Smoke' \
        --username="$LOOPS_USERNAME" \
        --email="loops@$GTS_HOST" \
        --password="$PASSWORD" \
        --force >/dev/null

    docker exec "$LOOPS_APP_CONTAINER" php artisan tinker --execute="
        \\App\\Models\\AdminSetting::set('federation.enableFederation', true, 'boolean', true, 'Enable ActivityPub federation');
        \$user = \\App\\Models\\User::where('email', 'loops@$GTS_HOST')->firstOrFail();
        \$user->forceFill([
            'can_upload' => true,
            'can_follow' => true,
            'can_comment' => true,
            'can_like' => true,
            'can_share' => true,
        ])->save();
        file_put_contents('/tmp/unfathomably-loops-token', \$user->createToken('Unfathomably Loops smoke')->accessToken);
    " >/dev/null
    docker exec "$LOOPS_APP_CONTAINER" php artisan cache:clear >/dev/null

    LOOPS_TOKEN="$(docker exec "$LOOPS_APP_CONTAINER" cat /tmp/unfathomably-loops-token)"
    [ -n "$LOOPS_TOKEN" ] || fail "Loops did not create a personal access token"

    LOOPS_PROFILE_ID="$(poll_mysql_value \
        "SELECT profile_id FROM users WHERE email='loops@$GTS_HOST' LIMIT 1" \
        'Loops did not create its local profile')"

    docker run -d \
        --name "$LOOPS_HORIZON_CONTAINER" \
        --hostname "$LOOPS_HORIZON_CONTAINER" \
        --network "$NETWORK" \
        --ip "$LOOPS_HORIZON_IP" \
        --network-alias "$LOOPS_HORIZON_CONTAINER" \
        --env-file "$LOOPS_ENV" \
        -v "$LOOPS_CA_BUNDLE:/etc/ssl/certs/ca-certificates.crt:ro" \
        "$LOOPS_IMAGE" php artisan horizon >/dev/null
}

enable_be_video_import() {
    docker exec "$LOOPS_APP_CONTAINER" php artisan tinker --execute="
        \\App\\Models\\Instance::updateOrCreate(['domain' => '$BE_HOST'], [
            'allow_video_posts' => true,
            'allow_videos_in_fyf' => true,
        ]);
    " >/dev/null

    poll_mysql_count \
        "SELECT COUNT(*) FROM instances WHERE domain='$BE_HOST' AND allow_video_posts=1 AND allow_videos_in_fyf=1" \
        1 'Loops did not retain the remote video-import permission'
}

check_loops_jobs_and_logs() {
    local failed_jobs app_logs horizon_logs unexpected

    failed_jobs="$(loops_mysql 'SELECT COUNT(*) FROM failed_jobs' || true)"
    [ "${failed_jobs:-0}" = "0" ] || fail "Loops retained $failed_jobs failed queue jobs"

    app_logs="$(docker logs "$LOOPS_APP_CONTAINER" 2>&1)"
    horizon_logs="$(docker logs "$LOOPS_HORIZON_CONTAINER" 2>&1)"

    unexpected="$(printf '%s\n%s\n' "$app_logs" "$horizon_logs" |
        grep -Ei 'production\.ERROR|panic:|segmentation fault|fatal error|uncaught|traceback' |
        grep -Fv 'Method App\Http\Controllers\Api\VideoController::repost does not exist.' || true)"

    if [ -n "$unexpected" ]; then
        printf '%s\n' "$unexpected" >&2
        fail "Loops emitted an unclassified error-class log line"
    fi

    check_logs "$BE_CONTAINER" Unfathomably
}

require_command sed

RUN_ID="$(date +%s)"
BE_VIDEO_TEXT="unfathomably loops video $RUN_ID"
LOOPS_VIDEO_TEXT="loops native video $RUN_ID"
LOOPS_COMMENT_BE_TEXT="loops comment on unfathomably $RUN_ID"
BE_REPLY_LOOPS_COMMENT_TEXT="unfathomably reply to loops comment $RUN_ID"
BE_COMMENT_LOOPS_TEXT="unfathomably comment on loops video $RUN_ID"
LOOPS_NESTED_REPLY_TEXT="loops nested reply $RUN_ID"

prepare_smoke_tls
write_be_secret
write_proxy_configs
prepare_loops_image
prepare_loops_ca_bundle
write_loops_environment
create_video_fixture

log "Creating isolated public-looking Docker network"
remove_old_stack
docker network create --subnet "$NETWORK_SUBNET" "$NETWORK" >/dev/null

log "Starting PostgreSQL and Loops dependencies"
docker run -d \
    --name "$BE_DB_CONTAINER" \
    --network "$NETWORK" \
    --ip "$BE_DB_IP" \
    -e POSTGRES_PASSWORD="$BE_DB_PASSWORD" \
    "$POSTGRES_IMAGE" >/dev/null
start_loops_dependencies

wait_postgres
prepare_database
migrate_and_create_be_user alice "alice@$BE_HOST"

log "Starting Unfathomably and stock Loops"
start_be
start_be_proxy
start_loops_application
wait_be
wait_loops
bootstrap_loops

ALICE_TOKEN="$(create_be_token alice)"

log "Resolving peer identities and completing bidirectional follows"
loops_request POST /api/v1/search/users 200 \
    --data-urlencode "q=alice@$BE_HOST" >/dev/null
LOOPS_ALICE_PROFILE_ID="$(poll_mysql_value \
    "SELECT id FROM profiles WHERE username='alice@$BE_HOST' AND local=0 LIMIT 1" \
    'Loops did not resolve the Unfathomably actor')"

LOOPS_BE_ACCOUNT_ID="$(resolve_account_id \
    "$BE_BASE" "$ALICE_TOKEN" "$LOOPS_USERNAME@$GTS_HOST" \
    'Unfathomably did not resolve the Loops actor')"

http_form POST "$BE_BASE/api/v1/accounts/$LOOPS_BE_ACCOUNT_ID/follow" \
    "$ALICE_TOKEN" 200 >/dev/null
loops_request POST "/api/v1/account/follow/$LOOPS_ALICE_PROFILE_ID" 200 >/dev/null

poll_relationship_following "$BE_BASE" "$ALICE_TOKEN" "$LOOPS_BE_ACCOUNT_ID" \
    'Unfathomably did not complete its Loops follow'
poll_mysql_count \
    "SELECT COUNT(*) FROM followers WHERE profile_id=$LOOPS_PROFILE_ID AND following_id=$LOOPS_ALICE_PROFILE_ID" \
    1 'Loops did not complete its Unfathomably follow'
poll_mysql_count \
    "SELECT COUNT(*) FROM followers WHERE profile_id=$LOOPS_ALICE_PROFILE_ID AND following_id=$LOOPS_PROFILE_ID" \
    1 'Loops did not receive the Unfathomably follow'
enable_be_video_import

log "Publishing native videos in both directions"
BE_MEDIA="$(be_upload_media "$LOOPS_VIDEO" 'Unfathomably to Loops smoke video')"
BE_MEDIA_ID="$(json_get "$BE_MEDIA" id)"
BE_VIDEO="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
    "status=$BE_VIDEO_TEXT" \
    'visibility=public' \
    "media_ids[]=$BE_MEDIA_ID")"
BE_VIDEO_ID="$(json_get "$BE_VIDEO" id)"
BE_VIDEO_URI="$(json_get "$BE_VIDEO" uri)"

LOOPS_VIEW_OF_BE_VIDEO_ID="$(poll_mysql_value \
    "SELECT id FROM videos WHERE ap_id='$BE_VIDEO_URI' AND status=2 LIMIT 1" \
    'Loops did not import the Unfathomably video')"
LOOPS_IMPORTED_URI="$(loops_mysql \
    "SELECT uri FROM videos WHERE id=$LOOPS_VIEW_OF_BE_VIDEO_ID LIMIT 1")"
[ "$LOOPS_IMPORTED_URI" = "$BE_VIDEO_URI" ] ||
    fail "Loops imported the Unfathomably video without a targetable canonical URL"

loops_request POST /api/v1/studio/upload 200,201 \
    -F "video=@$LOOPS_VIDEO;type=video/mp4" \
    -F "description=$LOOPS_VIDEO_TEXT" \
    -F 'comment_state=4' \
    -F 'can_download=1' >/dev/null
LOOPS_VIDEO_ID="$(poll_mysql_value \
    "SELECT id FROM videos WHERE profile_id=$LOOPS_PROFILE_ID AND caption='$LOOPS_VIDEO_TEXT' AND status=2 LIMIT 1" \
    'Loops did not finish processing its native video')"
BE_VIEW_OF_LOOPS_VIDEO_ID="$(poll_home_status_by_text \
    "$BE_BASE" "$ALICE_TOKEN" "$LOOPS_VIDEO_TEXT" \
    'Unfathomably did not receive the native Loops video')"

log "Exercising comments and nested replies"
loops_request POST "/api/v1/video/comments/$LOOPS_VIEW_OF_BE_VIDEO_ID" 200 \
    --data-urlencode "comment=$LOOPS_COMMENT_BE_TEXT" >/dev/null
BE_LOOPS_COMMENT_ID="$(find_context_status_id \
    "$BE_VIDEO_ID" "$LOOPS_COMMENT_BE_TEXT" \
    'Unfathomably did not receive the Loops comment on its video')"

http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
    "status=$BE_REPLY_LOOPS_COMMENT_TEXT" \
    "in_reply_to_id=$BE_LOOPS_COMMENT_ID" >/dev/null
poll_mysql_count \
    "SELECT COUNT(*) FROM comments WHERE video_id=$LOOPS_VIEW_OF_BE_VIDEO_ID AND caption='$BE_REPLY_LOOPS_COMMENT_TEXT'" \
    1 'Loops lost the Unfathomably nested reply on an imported root'
poll_mysql_count \
    "SELECT COUNT(*) FROM comment_replies WHERE video_id=$LOOPS_VIEW_OF_BE_VIDEO_ID AND caption='$BE_REPLY_LOOPS_COMMENT_TEXT'" \
    0 'Loops unexpectedly changed its imported-root reply representation'

http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
    "status=$BE_COMMENT_LOOPS_TEXT" \
    "in_reply_to_id=$BE_VIEW_OF_LOOPS_VIDEO_ID" >/dev/null
LOOPS_VIEW_OF_BE_COMMENT_ID="$(poll_mysql_value \
    "SELECT id FROM comments WHERE video_id=$LOOPS_VIDEO_ID AND caption='$BE_COMMENT_LOOPS_TEXT' LIMIT 1" \
    'Loops did not receive the Unfathomably comment on its video')"

loops_request POST "/api/v1/video/comments/$LOOPS_VIDEO_ID" 200 \
    --data-urlencode "comment=$LOOPS_NESTED_REPLY_TEXT" \
    --data-urlencode "parent_id=$LOOPS_VIEW_OF_BE_COMMENT_ID" >/dev/null
poll_context_status_by_text \
    "$BE_BASE" "$ALICE_TOKEN" "$BE_VIEW_OF_LOOPS_VIDEO_ID" \
    "$LOOPS_NESTED_REPLY_TEXT" \
    'Unfathomably did not retain the Loops nested-reply ancestry'

log "Exercising likes, unlikes, and remote repost delivery"
loops_request POST "/api/v1/video/like/$LOOPS_VIEW_OF_BE_VIDEO_ID" 200 >/dev/null
poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$BE_VIDEO_ID" \
    'int(data.get("favourites_count") or 0) >= 1' \
    'Unfathomably did not receive the Loops like'
loops_request POST "/api/v1/video/unlike/$LOOPS_VIEW_OF_BE_VIDEO_ID" 200 >/dev/null
poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$BE_VIDEO_ID" \
    'int(data.get("favourites_count") or 0) == 0' \
    'Unfathomably did not receive the Loops unlike'

http_form POST "$BE_BASE/api/v1/statuses/$BE_VIEW_OF_LOOPS_VIDEO_ID/favourite" \
    "$ALICE_TOKEN" 200 >/dev/null
poll_mysql_count \
    "SELECT COUNT(*) FROM video_likes WHERE video_id=$LOOPS_VIDEO_ID AND profile_id=$LOOPS_ALICE_PROFILE_ID" \
    1 'Loops did not receive the Unfathomably like'
http_form POST "$BE_BASE/api/v1/statuses/$BE_VIEW_OF_LOOPS_VIDEO_ID/unfavourite" \
    "$ALICE_TOKEN" 200 >/dev/null
poll_mysql_count \
    "SELECT COUNT(*) FROM video_likes WHERE video_id=$LOOPS_VIDEO_ID AND profile_id=$LOOPS_ALICE_PROFILE_ID" \
    0 'Loops did not receive the Unfathomably unlike'

http_form POST "$BE_BASE/api/v1/statuses/$BE_VIEW_OF_LOOPS_VIDEO_ID/reblog" \
    "$ALICE_TOKEN" 200 >/dev/null
poll_mysql_count \
    "SELECT COUNT(*) FROM video_reposts WHERE video_id=$LOOPS_VIDEO_ID AND profile_id=$LOOPS_ALICE_PROFILE_ID" \
    1 'Loops did not receive the Unfathomably repost'
http_form POST "$BE_BASE/api/v1/statuses/$BE_VIEW_OF_LOOPS_VIDEO_ID/unreblog" \
    "$ALICE_TOKEN" 200 >/dev/null
poll_mysql_count \
    "SELECT COUNT(*) FROM video_reposts WHERE video_id=$LOOPS_VIDEO_ID AND profile_id=$LOOPS_ALICE_PROFILE_ID" \
    0 'Loops did not receive the Unfathomably repost Undo'

log "Probing the advertised stock Loops native repost route"
LOOPS_REPOST_PROBE="$(loops_request POST "/api/v1/video/repost/$LOOPS_VIDEO_ID" 200,500)"
if printf '%s' "$LOOPS_REPOST_PROBE" | grep -Fq 'Server Error'; then
    printf 'not_supported: stock Loops routes native reposts to missing VideoController::repost and VideoController::unrepost methods\n'
else
    printf 'supported: this Loops revision implements native reposts\n'
    loops_request POST "/api/v1/video/unrepost/$LOOPS_VIDEO_ID" 200 >/dev/null
fi

log "Exercising origin deletes"
http_form DELETE "$BE_BASE/api/v1/statuses/$BE_VIDEO_ID" "$ALICE_TOKEN" 200 >/dev/null
poll_mysql_count \
    "SELECT COUNT(*) FROM videos WHERE id=$LOOPS_VIEW_OF_BE_VIDEO_ID" \
    0 'Loops did not apply the Unfathomably video Delete'

loops_request POST "/api/v1/video/delete/$LOOPS_VIDEO_ID" 200 >/dev/null
poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$BE_VIEW_OF_LOOPS_VIDEO_ID" \
    'Unfathomably did not apply the Loops video Delete'

log "Cleaning up reciprocal follows"
http_form POST "$BE_BASE/api/v1/accounts/$LOOPS_BE_ACCOUNT_ID/unfollow" \
    "$ALICE_TOKEN" 200 >/dev/null
loops_request POST "/api/v1/account/unfollow/$LOOPS_ALICE_PROFILE_ID" 200 >/dev/null
poll_mysql_count \
    "SELECT COUNT(*) FROM followers WHERE (profile_id=$LOOPS_PROFILE_ID AND following_id=$LOOPS_ALICE_PROFILE_ID) OR (profile_id=$LOOPS_ALICE_PROFILE_ID AND following_id=$LOOPS_PROFILE_ID)" \
    0 'Loops retained a reciprocal follow after both Undo activities'

# Queue work is asynchronous. Give the final Undo and Delete deliveries a
# bounded drain window before checking failed jobs and crash-class logs.
sleep 5
check_loops_jobs_and_logs

    printf '* supported: bidirectional Person discovery, follows, unfollows, video posts, comments, nested replies, likes, unlikes, deletes, and Unfathomably-origin reposts\n'
    printf '* supported: Loops processed real MP4 media and Unfathomably preserved Loops video attachments and reply ancestry\n'
    printf '* not_supported: stock Loops flattens a remote nested reply on an imported remote video into its top-level comments table\n'
printf 'tested: Loops source revision %s completed the stock compatibility lane\n' "$LOOPS_REF"
printf '\nLoops federation smoke passed.\n'

# end of unfathomably-loops-smoke.sh
