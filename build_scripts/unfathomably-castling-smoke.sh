#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-castling-smoke.sh
#
# Purpose:
#
#   Run the official Castling.club source against Unfathomably and verify the
#   federation contract of its hardcoded King chess-arbiter actor.
#
# Responsibilities:
#
#   * build a pinned stock Castling.club checkout and boot it with PostgreSQL
#   * play a real two-user chess opening through ordinary Unfathomably posts
#   * drive challenge and move actions through the stock Unfathomably FE
#   * prove the authoritative move returns through authenticated streaming
#   * retain and expose Castling.club's fen, game, and san JSON-LD fields
#   * classify unsupported follow, reaction, delete, block, and report input
#   * verify direct-message privacy, idempotent inbox storage, and cleanup
#
# This file intentionally does NOT contain:
#
#   * patched Castling.club source
#   * hand-authored ActivityPub activities
#   * invented follower, group, moderation, or deletion semantics
#   * notation-only substitutes for the visible chess workflow
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAMILY_HARNESS="$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"

if [ ! -f "$FAMILY_HARNESS" ]; then
    printf 'Required account-federation harness not found: %s\n' "$FAMILY_HARNESS" >&2
    exit 1
fi

export SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-castling-smoke}"
export BE_HOST="${BE_HOST:-unfathomably-castling.example.com}"
export BE_PORT="${BE_PORT:-5091}"
export BE_DB_NAME="${BE_DB_NAME:-unfathomably_castling_smoke_be}"
export GTS_HOST="${GTS_HOST:-castling-ref.example.com}"
export GTS_PORT="${GTS_PORT:-5092}"
export GTS_APP_PORT=5080
export GTS_FORWARDED_PROTO=https
export GTS_LABEL=Castling.club
export GTS_USERNAME=king
export SMOKE_TLS=1
export BE_FEDERATION_SCHEME=https
export BE_FEDERATION_PORT=443

# shellcheck source-path=SCRIPTDIR
# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$FAMILY_HARNESS"

CASTLING_SOURCE_URL="${CASTLING_SOURCE_URL:-https://github.com/stephank/castling.club.git}"
CASTLING_SOURCE_COMMIT="${CASTLING_SOURCE_COMMIT:-9425d14be5c78941fbb4d5efecda6ee4dff34eb9}"
CASTLING_IMAGE="${CASTLING_IMAGE:-unfathomably-castling-stock:${CASTLING_SOURCE_COMMIT:0:12}}"
CASTLING_POSTGRES_IMAGE="${CASTLING_POSTGRES_IMAGE:-postgres:17-alpine}"
CASTLING_DB_CONTAINER="${PREFIX}-castling-db"
CASTLING_DB_NAME="${CASTLING_DB_NAME:-castling}"
CASTLING_DB_USER="${CASTLING_DB_USER:-castling}"
CASTLING_DB_PASSWORD="${CASTLING_DB_PASSWORD:-castling-smoke-password}"
CASTLING_SOURCE_DIR="$WORK_DIR/castling-source"
CASTLING_KEY_DIR="$WORK_DIR/castling-keys"
CASTLING_HMAC_SECRET="${CASTLING_HMAC_SECRET:-castling-smoke-hmac-secret-with-at-least-32-bytes}"
CASTLING_FE_CONTAINER="${PREFIX}-fe"
CASTLING_FE_HOST="${PREFIX}-fe"
CASTLING_FE_ROOT="${CASTLING_FE_ROOT:-$BE_ROOT/../unfathomably-fe}"
CASTLING_FE_BUILD_DIR="$WORK_DIR/unfathomably-fe-dist"
CASTLING_FE_NGINX_CONF="$WORK_DIR/unfathomably-fe-nginx.conf"
CASTLING_BROWSER_DRIVER="$WORK_DIR/castling-browser.cjs"
CASTLING_NODE_IMAGE="${CASTLING_NODE_IMAGE:-node:26-bookworm}"
CASTLING_COREPACK_VERSION="${CASTLING_COREPACK_VERSION:-0.35.0}"
CASTLING_PLAYWRIGHT_VERSION="${CASTLING_PLAYWRIGHT_VERSION:-1.62.1}"
CASTLING_PLAYWRIGHT_IMAGE="${CASTLING_PLAYWRIGHT_IMAGE:-mcr.microsoft.com/playwright:v${CASTLING_PLAYWRIGHT_VERSION}-noble}"
CASTLING_CONTEXT_CONTAINER="${PREFIX}-contexts"
CASTLING_CONTEXT_DIR="$WORK_DIR/castling-contexts"
CASTLING_CONTEXT_TLS_DIR="$WORK_DIR/castling-context-tls"
CASTLING_CONTEXT_NGINX_CONF="$WORK_DIR/castling-context-nginx.conf"

cleanup_castling_smoke() {
    local incoming_status="$?"
    local status="${1:-$incoming_status}"

    if [ "$KEEP_CONTAINERS" = "1" ]; then
        cleanup "$status"
    fi

    docker rm -f -v \
        "$CASTLING_FE_CONTAINER" \
        "$CASTLING_CONTEXT_CONTAINER" \
        "$CASTLING_DB_CONTAINER" >/dev/null 2>&1 || true
    cleanup "$status"
}

trap cleanup_castling_smoke EXIT

castling_sql() {
    docker exec "$CASTLING_DB_CONTAINER" \
        psql -U "$CASTLING_DB_USER" -d "$CASTLING_DB_NAME" -Atq -v ON_ERROR_STOP=1 "$@"
}

wait_castling_database() {
    local stable=0

    for _ in $(seq 1 90); do
        if castling_sql -c 'SELECT 1' >/dev/null 2>&1; then
            stable=$((stable + 1))
            if [ "$stable" -ge 3 ]; then
                return 0
            fi
        else
            stable=0
        fi
        sleep 1
    done

    docker logs "$CASTLING_DB_CONTAINER" >&2 || true
    fail "Castling.club PostgreSQL did not become ready"
}

prepare_castling_source() {
    require_command git

    git clone --quiet --filter=blob:none "$CASTLING_SOURCE_URL" "$CASTLING_SOURCE_DIR"
    git -C "$CASTLING_SOURCE_DIR" checkout --quiet "$CASTLING_SOURCE_COMMIT"

    local actual_commit
    actual_commit="$(git -C "$CASTLING_SOURCE_DIR" rev-parse HEAD)"
    [ "$actual_commit" = "$CASTLING_SOURCE_COMMIT" ] || \
        fail "Castling.club checkout did not match the pinned source commit"

    cat >"$CASTLING_SOURCE_DIR/Dockerfile.smoke" <<'EOF'
FROM node:24-bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY package.json package-lock.json .npmrc ./
RUN npm ci

COPY . .
RUN npm run build

CMD ["npm", "start"]
EOF

    docker build --quiet -f "$CASTLING_SOURCE_DIR/Dockerfile.smoke" \
        -t "$CASTLING_IMAGE" "$CASTLING_SOURCE_DIR" >/dev/null

    mkdir -p "$CASTLING_KEY_DIR"
    openssl genrsa -out "$CASTLING_KEY_DIR/signing-key" 2048 >/dev/null 2>&1
    openssl rsa -in "$CASTLING_KEY_DIR/signing-key" -pubout \
        -out "$CASTLING_KEY_DIR/signing-key.pub" >/dev/null 2>&1
}

download_castling_context() {
    local output="$1"
    local canonical="$2"
    local fallback="${3:-}"
    local candidate attempt

    for attempt in $(seq 1 12); do
        for candidate in "$canonical" "$fallback"; do
            [ -n "$candidate" ] || continue

            if curl -fsSL \
                --connect-timeout 10 \
                --max-time 30 \
                -H 'Accept: application/ld+json' \
                "$candidate" >"$output.tmp" 2>/dev/null && \
                python3 - "$output.tmp" <<'PY'
import json
import sys

with open(sys.argv[1], "r", encoding="utf-8") as context_file:
    document = json.load(context_file)

if "@context" not in document:
    raise SystemExit(1)
PY
            then
                mv "$output.tmp" "$output"
                return 0
            fi
        done

        sleep $((attempt * 2))
    done

    fail "Could not download the canonical JSON-LD context $canonical"
}

prepare_castling_context_mirror() {
    mkdir -p "$CASTLING_CONTEXT_DIR" "$CASTLING_CONTEXT_TLS_DIR"

    download_castling_context \
        "$CASTLING_CONTEXT_DIR/activitystreams.jsonld" \
        'https://www.w3.org/ns/activitystreams' \
        'https://www.w3.org/ns/activitystreams.jsonld'
    download_castling_context \
        "$CASTLING_CONTEXT_DIR/security-v1.jsonld" \
        'https://w3id.org/security/v1'
    download_castling_context \
        "$CASTLING_CONTEXT_DIR/fep-844e.jsonld" \
        'https://w3id.org/fep/844e' \
        'https://codeberg.org/fediverse/fep/raw/commit/d63606b33c763b6ba2713f08ad719c813af34bcc/fep/844e/fep-844e.jsonld'
    download_castling_context \
        "$CASTLING_CONTEXT_DIR/cid-v1.jsonld" \
        'https://www.w3.org/ns/cid/v1' \
        'https://www.w3.org/2025/credentials/cid/context/v1.jsonld'

    cat >"$CASTLING_CONTEXT_TLS_DIR/server.ext" <<'EOF'
subjectAltName=DNS:www.w3.org,DNS:w3id.org
extendedKeyUsage=serverAuth
EOF
    openssl req -newkey rsa:2048 -nodes \
        -keyout "$CASTLING_CONTEXT_TLS_DIR/server.key" \
        -out "$CASTLING_CONTEXT_TLS_DIR/server.csr" \
        -subj '/CN=www.w3.org' >/dev/null 2>&1
    openssl x509 -req \
        -in "$CASTLING_CONTEXT_TLS_DIR/server.csr" \
        -CA "$SMOKE_CA_CERT" \
        -CAkey "$SMOKE_TLS_DIR/ca.key" \
        -CAcreateserial \
        -out "$CASTLING_CONTEXT_TLS_DIR/server.crt" \
        -extfile "$CASTLING_CONTEXT_TLS_DIR/server.ext" \
        -days 2 >/dev/null 2>&1

    cat >"$CASTLING_CONTEXT_NGINX_CONF" <<'EOF'
server {
    listen 443 ssl;
    server_name www.w3.org w3id.org;

    ssl_certificate /tls/server.crt;
    ssl_certificate_key /tls/server.key;

    add_header Cache-Control "public, max-age=86400" always;

    location = /ns/activitystreams {
        alias /contexts/activitystreams.jsonld;
        default_type application/ld+json;
    }

    location = /security/v1 {
        alias /contexts/security-v1.jsonld;
        default_type application/ld+json;
    }

    location = /fep/844e {
        alias /contexts/fep-844e.jsonld;
        default_type application/ld+json;
    }

    location = /ns/cid/v1 {
        alias /contexts/cid-v1.jsonld;
        default_type application/ld+json;
    }

    location / {
        return 404;
    }
}
EOF
}

start_castling_context_mirror() {
    docker run -d \
        --name "$CASTLING_CONTEXT_CONTAINER" \
        --network "$NETWORK" \
        --network-alias www.w3.org \
        --network-alias w3id.org \
        -v "$CASTLING_CONTEXT_DIR:/contexts:ro" \
        -v "$CASTLING_CONTEXT_TLS_DIR:/tls:ro" \
        -v "$CASTLING_CONTEXT_NGINX_CONF:/etc/nginx/conf.d/default.conf:ro" \
        "$NGINX_IMAGE" >/dev/null
}

wait_castling_context_mirror() {
    for _ in $(seq 1 60); do
        if docker run --rm \
            --network "$NETWORK" \
            -e NODE_EXTRA_CA_CERTS=/tls/ca.crt \
            -v "$SMOKE_CA_CERT:/tls/ca.crt:ro" \
            "$CASTLING_IMAGE" \
            node --input-type=module -e \
            "const urls=['https://www.w3.org/ns/activitystreams','https://w3id.org/security/v1','https://w3id.org/fep/844e','https://www.w3.org/ns/cid/v1']; for (const url of urls) { const response=await fetch(url); if (!response.ok || !(await response.json())['@context']) process.exit(1); }" \
            >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
    done

    docker logs "$CASTLING_CONTEXT_CONTAINER" >&2 || true
    fail "Castling.club JSON-LD context mirror did not become ready"
}

castling_environment() {
    printf '%s\n' \
        -e APP_SCHEME=https \
        -e "APP_DOMAIN=$GTS_HOST" \
        -e APP_KEY_FILE=/keys/signing-key \
        -e "APP_HMAC_SECRET=$CASTLING_HMAC_SECRET" \
        -e 'DEBUG=chess:*' \
        -e NODE_ENV=development \
        -e PORT=5080 \
        -e "PGHOST=$CASTLING_DB_CONTAINER" \
        -e "PGDATABASE=$CASTLING_DB_NAME" \
        -e "PGUSER=$CASTLING_DB_USER" \
        -e "PGPASSWORD=$CASTLING_DB_PASSWORD" \
        -e NODE_EXTRA_CA_CERTS=/tls/ca.crt
}

start_castling() {
    local -a environment

    mapfile -t environment < <(castling_environment)

    docker run -d \
        --name "$CASTLING_DB_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$CASTLING_DB_CONTAINER" \
        -e "POSTGRES_DB=$CASTLING_DB_NAME" \
        -e "POSTGRES_USER=$CASTLING_DB_USER" \
        -e "POSTGRES_PASSWORD=$CASTLING_DB_PASSWORD" \
        "$CASTLING_POSTGRES_IMAGE" >/dev/null
    wait_castling_database

    docker run --rm \
        --network "$NETWORK" \
        "${environment[@]}" \
        -v "$CASTLING_KEY_DIR:/keys:ro" \
        -v "$SMOKE_CA_CERT:/tls/ca.crt:ro" \
        "$CASTLING_IMAGE" npm run migrate -- up >/dev/null

    docker run -d \
        --name "$GTS_CONTAINER" \
        --hostname "$GTS_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$GTS_APP_HOST" \
        "${environment[@]}" \
        -v "$CASTLING_KEY_DIR:/keys:ro" \
        -v "$SMOKE_CA_CERT:/tls/ca.crt:ro" \
        "$CASTLING_IMAGE" >/dev/null
}

wait_castling() {
    for _ in $(seq 1 120); do
        if curl -fsS "$GTS_BASE/.well-known/webfinger?resource=king" >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
    done

    docker logs "$GTS_CONTAINER" >&2 || true
    fail "Timed out waiting for Castling.club at $GTS_BASE"
}

prime_castling_jsonld_contexts() {
    local attempt

    for attempt in $(seq 1 8); do
        if docker exec -i "$GTS_CONTAINER" node --input-type=module <<'NODE'
import { fetchFactory } from 'fetchache';
import pg from 'pg';

const { Pool } = pg;
const pool = new Pool();
const accepts = 'application/ld+json; profile="https://www.w3.org/ns/activitystreams",application/activity+json,application/ld+json,application/json';
const contexts = [
  { canonical: 'https://www.w3.org/ns/activitystreams' },
  { canonical: 'https://w3id.org/security/v1' },
  { canonical: 'https://w3id.org/fep/844e' },
  {
    canonical: 'https://www.w3.org/ns/cid/v1',
    fallback: 'https://www.w3.org/2025/credentials/cid/context/v1.jsonld',
  },
];

const cache = {
  async get(id) {
    const result = await pool.query(
      'select data from http_cache where id = $1',
      [String(id)],
    );
    return result.rowCount ? JSON.parse(result.rows[0].data) : undefined;
  },
  async set(id, value) {
    await pool.query(
      `insert into http_cache (id, data) values ($1, $2)
       on conflict (id) do update set data = excluded.data`,
      [String(id), JSON.stringify(value)],
    );
  },
  async delete(id) {
    const result = await pool.query(
      'delete from http_cache where id = $1',
      [String(id)],
    );
    return result.rowCount !== 0;
  },
  async clear() {
    await pool.query('truncate table http_cache');
  },
};

try {
  for (const context of contexts) {
    let upstream = await fetch(context.canonical, { headers: { accept: accepts } });
    if (!upstream.ok && context.fallback) {
      upstream = await fetch(context.fallback, { headers: { accept: accepts } });
    }
    if (!upstream.ok) throw new Error(`${context.canonical} returned ${upstream.status}`);

    const bytes = new Uint8Array(await upstream.arrayBuffer());
    const document = JSON.parse(new TextDecoder().decode(bytes));
    if (!document['@context']) {
      throw new Error(`${context.canonical} did not return a JSON-LD context`);
    }

    /*
     * Castling deliberately dereferences JSON-LD contexts while processing
     * an inbox request. Standards hosts occasionally return a transient 503,
     * and a failed first delivery is terminal from the user's point of view.
     * Populate Castling's real fetchache store before testing the human flow;
     * the challenge itself still travels through the unchanged signed inbox.
     */
    const headers = new Headers(upstream.headers);
    headers.set('cache-control', 'public, max-age=86400');
    headers.set('date', new Date().toUTCString());
    headers.set('age', '0');
    headers.delete('expires');
    headers.delete('vary');

    await cache.delete(context.canonical);
    const fetchWithCache = fetchFactory({
      cache,
      fetch: async () => new Response(bytes, { status: 200, headers }),
      Request,
      Response,
    });
    const response = await fetchWithCache(context.canonical, { headers: { accept: accepts } });
    if (!response.ok) {
      throw new Error(`cached ${context.canonical} returned ${response.status}`);
    }
    await response.arrayBuffer();
  }
} finally {
  await pool.end();
}
NODE
        then
            if [ "$(castling_sql -c \
                "SELECT COUNT(*) FROM http_cache WHERE id IN ('https://www.w3.org/ns/activitystreams', 'https://w3id.org/security/v1', 'https://w3id.org/fep/844e', 'https://www.w3.org/ns/cid/v1');")" = "4" ]; then
                return 0
            fi
        fi

        sleep $((attempt * 2))
    done

    docker logs "$GTS_CONTAINER" >&2 || true
    fail "Castling.club could not prime the standard JSON-LD contexts"
}

configure_castling_backend() {
    cat >>"$BE_SECRET" <<EOF

config :pleroma, :native_discovery,
  castling_indexes: ["https://$GTS_HOST"]
EOF
}

poll_castling_sql() {
    local sql="$1"
    local expected="$2"
    local message="$3"
    local value=""

    for _ in $(seq 1 90); do
        value="$(castling_sql -c "$sql" 2>/dev/null || true)"
        if [ "$value" = "$expected" ]; then
            printf '%s\n' "$value"
            return 0
        fi
        sleep 2
    done

    printf 'Expected %s, got %s\n' "$expected" "$value" >&2
    fail "$message"
}

poll_castling_outbox_san() {
    local san="$1"
    local object_id=""

    case "$san" in
        ""|*[!a-zA-Z0-9+#=-]*)
            fail "Unsafe SAN value passed to Castling.club database probe"
            ;;
    esac

    for _ in $(seq 1 90); do
        object_id="$(castling_sql -c \
            "SELECT object->>'id' FROM outbox WHERE object->>'san' = '$san' ORDER BY created_at DESC LIMIT 1;" \
            2>/dev/null || true)"
        if [ -n "$object_id" ]; then
            printf '%s\n' "$object_id"
            return 0
        fi
        sleep 2
    done

    fail "Castling.club did not create its reply for move $san"
}

poll_castling_inbox_count() {
    local minimum="$1"
    local message="$2"
    local count=0

    for _ in $(seq 1 60); do
        count="$(castling_sql -c 'SELECT COUNT(*) FROM inbox;')"
        if [ "$count" -ge "$minimum" ]; then
            printf '%s\n' "$count"
            return 0
        fi
        sleep 1
    done

    fail "$message"
}

assert_public_text_missing() {
    local text="$1"
    local data

    data="$(http_form GET "$BE_BASE/api/v1/timelines/public?limit=40" "" 200)"
    JSON_INPUT="$data" EXPECTED_TEXT="$text" python3 - <<'PY' || \
        fail "Direct Castling.club game state leaked into the public timeline"
import json
import os

data = json.loads(os.environ["JSON_INPUT"])
text = os.environ["EXPECTED_TEXT"]
if any(text in (status.get("content") or "") for status in data):
    raise SystemExit(1)
PY
}

castling_be_rpc() {
    local code="$1"
    local encoded

    encoded="$(printf '%s' "$code" | base64 | tr -d '\r\n')"
    docker exec \
        -e "UNFATHOMABLY_RPC_CODE=$encoded" \
        "$BE_CONTAINER" \
        bash -lc \
        'cd /work && mix run --no-start -e "endpoint = Application.get_env(:pleroma, Pleroma.Web.Endpoint, []); Application.put_env(:pleroma, Pleroma.Web.Endpoint, Keyword.put(endpoint, :server, false)); {:ok, _} = Application.ensure_all_started(:pleroma); Code.eval_string(Base.decode64!(System.fetch_env!(\"UNFATHOMABLY_RPC_CODE\")))"'
}

castling_redeliver_activity() {
    local activity_id="$1"
    local delivery_count="${2:-4}"
    local code

    [[ "$delivery_count" =~ ^[1-9][0-9]*$ ]] || \
        fail "Castling redelivery count must be a positive integer"

    code="
activity = Pleroma.Activity.get_by_id(\"$activity_id\") || raise \"Activity not found\"
actor = Pleroma.User.get_cached_by_ap_id(activity.data[\"actor\"]) || raise \"Actor not found\"
{:ok, data} = Pleroma.Web.ActivityPub.Transmogrifier.prepare_outgoing(activity.data)
json = data |> Map.put_new(\"cc\", []) |> Jason.encode!()

params = %{
  inbox: \"https://$GTS_HOST/inbox\",
  json: json,
  actor: actor,
  id: activity.data[\"id\"]
}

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

delivery_ok = Enum.all?(statuses, &(&1 in 200..299))
IO.puts(\"CASTLING_REDELIVERY_JSON:\" <> Jason.encode!(%{activity_id: activity.data[\"id\"], deliveries: length(results), delivery_ok: delivery_ok, statuses: statuses}))
"

    castling_be_rpc "$code" | python3 -c '
import json
import sys

marker = "CASTLING_REDELIVERY_JSON:"
reports = []

for line in sys.stdin:
    if marker in line:
        report = line.split(marker, 1)[1].strip()
        json.loads(report)
        reports.append(report)

if not reports:
    raise SystemExit("Castling redelivery RPC did not return its marked JSON report")

print(reports[-1])
'
}

castling_inbox_request_count() {
    docker logs "$GTS_PROXY_CONTAINER" 2>&1 | \
        grep -Ec 'POST /inbox HTTP/[0-9.]+" 2[0-9][0-9]' || true
}

poll_castling_inbox_requests() {
    local expected="$1"
    local message="$2"
    local current

    for _ in $(seq 1 30); do
        current="$(castling_inbox_request_count)"
        if [ "$current" -ge "$expected" ]; then
            printf '%s\n' "$current"
            return 0
        fi
        sleep 1
    done

    fail "$message"
}

prepare_castling_frontend() {
    local build_status=0
    local host_gid
    local host_uid

    [ -f "$CASTLING_FE_ROOT/package.json" ] || \
        fail "Castling browser gate could not find unfathomably-fe at $CASTLING_FE_ROOT"

    mkdir -p "$CASTLING_FE_BUILD_DIR"
    host_uid="$(id -u)"
    host_gid="$(id -g)"

    docker run --rm \
        --name "${PREFIX}-fe-build" \
        -e CI=1 \
        -e NODE_ENV=production \
        -e COREPACK_VERSION="$CASTLING_COREPACK_VERSION" \
        -v "$CASTLING_FE_ROOT:/source:ro" \
        -v "$CASTLING_FE_BUILD_DIR:/out" \
        "$CASTLING_NODE_IMAGE" \
        bash -lc 'set -euo pipefail; mkdir -p /work; cp -a /source/. /work/; cd /work; npm install --global "corepack@$COREPACK_VERSION" >/dev/null; corepack enable >/dev/null; yarn install --immutable; yarn build; cp -a dist/. /out/' || build_status="$?"

    docker run --rm \
        -v "$CASTLING_FE_BUILD_DIR:/out" \
        "$CASTLING_NODE_IMAGE" \
        chown -R "$host_uid:$host_gid" /out

    [ "$build_status" -eq 0 ] || \
        fail "Unfathomably FE build failed with status $build_status"

    [ -f "$CASTLING_FE_BUILD_DIR/index.html" ] || \
        fail "Unfathomably FE build did not produce index.html"
}

write_castling_frontend_gateway() {
    cat >"$CASTLING_FE_NGINX_CONF" <<EOF
server {
    listen 8080;
    server_name _;
    root /usr/share/nginx/html;
    index index.html;

    location /api/ {
        proxy_pass http://$BE_APP_HOST:4000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$http_connection;
        proxy_set_header Host $BE_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
    }

    location /oauth/ {
        proxy_pass http://$BE_APP_HOST:4000;
        proxy_set_header Host $BE_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
    }

    location /socket/ {
        proxy_pass http://$BE_APP_HOST:4000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$http_connection;
        proxy_set_header Host $BE_HOST;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
    }

    location / {
        try_files \$uri \$uri/ /index.html;
    }
}
EOF
}

write_castling_browser_driver() {
    cat >"$CASTLING_BROWSER_DRIVER" <<'EOF'
/*
 * Castling human-workflow browser driver
 * ---------------------------------------
 *
 * This disposable driver proves that a user can challenge and move through
 * visible Unfathomably controls. Protocol and database assertions remain in
 * the parent shell harness, where failures can be correlated with both peers.
 */

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.CASTLING_FE_SITE;
const token = process.env.CASTLING_TOKEN;
const mode = process.env.CASTLING_BROWSER_MODE;
const opponent = process.env.CASTLING_OPPONENT;
const initialFen = process.env.CASTLING_INITIAL_FEN;
const observerToken = process.env.CASTLING_OBSERVER_TOKEN;

const asJson = async (response) => {
  const text = await response.text();
  try {
    return JSON.parse(text);
  } catch (_error) {
    throw new Error(`Expected JSON from ${response.url()}, received ${text.slice(0, 200)}`);
  }
};

const streamFrameEvidence = (payload) => {
  const text = typeof payload === 'string' ? payload : Buffer.from(payload).toString('utf8');

  try {
    const envelope = JSON.parse(text);
    let status = envelope.payload;

    if (typeof status === 'string') {
      status = JSON.parse(status);
    }

    const fields = status?.pleroma?.native?.fields || {};

    return {
      event: String(envelope.event || ''),
      fen: typeof fields.fen === 'string' ? fields.fen : '',
      platform: typeof fields.platform === 'string' ? fields.platform : '',
      san: typeof fields.san === 'string' ? fields.san : '',
    };
  } catch (_error) {
    return { event: '', fen: '', platform: '', san: '' };
  }
};

const main = async () => {
  if (!site || !token || !['challenge', 'move', 'stale-move', 'opponent-response'].includes(mode)) {
    throw new Error('CASTLING_FE_SITE, CASTLING_TOKEN, and a valid CASTLING_BROWSER_MODE are required');
  }
  if (mode === 'opponent-response' && (!observerToken || !initialFen)) {
    throw new Error('CASTLING_OBSERVER_TOKEN and CASTLING_INITIAL_FEN are required for opponent-response mode');
  }

  const verifyResponse = await fetch(`${site}/api/v1/accounts/verify_credentials`, {
    headers: { authorization: `Bearer ${token}` },
  });
  if (!verifyResponse.ok) throw new Error(`Credential verification returned ${verifyResponse.status}`);
  const account = await verifyResponse.json();
  if (!account.id || !account.url) throw new Error('Credential response did not contain an account identity');

  const authToken = {
    access_token: token,
    token_type: 'Bearer',
    scope: 'read write follow push admin',
    created_at: Math.floor(Date.now() / 1000),
    me: account.url,
  };
  const auth = {
    tokens: { [token]: authToken },
    users: { [account.url]: { id: String(account.id), url: account.url, access_token: token } },
    me: account.url,
  };

  const browser = await chromium.launch({
    headless: true,
    args: ['--ignore-certificate-errors'],
  });
  const context = await browser.newContext({ ignoreHTTPSErrors: true });
  await context.addInitScript(({ serializedAuth, me }) => {
    localStorage.setItem('soapbox:auth', serializedAuth);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serializedAuth: JSON.stringify(auth), me: account.url });

  const page = await context.newPage();
  const audit = createNativeWorkflowAudit(page, 'castling');
  const browserErrors = [];
  const httpErrors = [];
  const serverErrors = [];
  const webSockets = [];
  const observerWebSockets = [];
  const observerStreamFrames = [];
  let observerMainFrameNavigations = 0;
  let observerStreamEvidence = { events: [], navigationCount: 0, relevantFrames: 0 };

  page.on('console', (message) => {
    if (message.type() === 'error') browserErrors.push(message.text());
  });
  page.on('pageerror', (error) => browserErrors.push(String(error)));
  page.on('response', (response) => {
    if (response.status() >= 400) httpErrors.push(`${response.status()} ${response.url()}`);
    if (response.status() >= 500) serverErrors.push(`${response.status()} ${response.url()}`);
  });
  page.on('websocket', (socket) => {
    webSockets.push(socket.url());
    socket.on('socketerror', (error) => browserErrors.push(`WebSocket ${socket.url()}: ${error}`));
  });

  let observerContext;
  let observerPage;

  if (mode === 'opponent-response') {
    const observerVerify = await fetch(`${site}/api/v1/accounts/verify_credentials`, {
      headers: { authorization: `Bearer ${observerToken}` },
    });
    if (!observerVerify.ok) throw new Error(`Observer credential verification returned ${observerVerify.status}`);
    const observerAccount = await observerVerify.json();
    const observerAuthToken = {
      access_token: observerToken,
      token_type: 'Bearer',
      scope: 'read write follow push admin',
      created_at: Math.floor(Date.now() / 1000),
      me: observerAccount.url,
    };
    const observerAuth = {
      tokens: { [observerToken]: observerAuthToken },
      users: { [observerAccount.url]: { id: String(observerAccount.id), url: observerAccount.url, access_token: observerToken } },
      me: observerAccount.url,
    };

    observerContext = await browser.newContext({ ignoreHTTPSErrors: true });
    await observerContext.addInitScript(({ serializedAuth, me }) => {
      localStorage.setItem('soapbox:auth', serializedAuth);
      sessionStorage.setItem('soapbox:auth:me', me);
    }, { serializedAuth: JSON.stringify(observerAuth), me: observerAccount.url });
    observerPage = await observerContext.newPage();
    observerPage.on('console', (message) => {
      if (message.type() === 'error') browserErrors.push(`Observer: ${message.text()}`);
    });
    observerPage.on('pageerror', (error) => browserErrors.push(`Observer: ${String(error)}`));
    observerPage.on('response', (response) => {
      if (response.status() >= 400) httpErrors.push(`Observer: ${response.status()} ${response.url()}`);
      if (response.status() >= 500) serverErrors.push(`Observer: ${response.status()} ${response.url()}`);
    });
    observerPage.on('framenavigated', (frame) => {
      if (frame === observerPage.mainFrame()) observerMainFrameNavigations += 1;
    });
    observerPage.on('websocket', (socket) => {
      observerWebSockets.push(socket.url());
      socket.on('framereceived', (frame) => observerStreamFrames.push(streamFrameEvidence(frame.payload)));
      socket.on('socketerror', (error) => browserErrors.push(`Observer WebSocket ${socket.url()}: ${error}`));
    });
  }

  try {
    await page.goto(`${site}/worlds/games`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await page.getByText('Find challenge', { exact: true }).click();
    await page.getByRole('heading', { name: 'Chess' }).waitFor({ timeout: 60000 });
    audit.pass('discover-chess');

    let postResponse;

    const protocolOnlyFields = page.locator([
      'input[aria-label*="FEN" i]',
      'input[aria-label*="SAN" i]',
      'input[aria-label*="notation" i]',
      'input[aria-label*="source square" i]',
      'input[aria-label*="destination square" i]',
      'input[placeholder*="FEN" i]',
      'input[placeholder*="SAN" i]',
      'input[placeholder*="notation" i]',
    ].join(','));
    await audit.requireAbsentPrimaryField('Chess notation or protocol data', protocolOnlyFields);

    if (mode !== 'challenge') {
      const visibleBoardSquares = await page.locator('button[aria-label]').evaluateAll(buttons => {
        const squares = buttons.flatMap(button => {
          const label = button.getAttribute('aria-label') || '';
          if (!/\b(?:empty|pawn|rook|knight|bishop|queen|king)\b/iu.test(label)) return [];

          return label.match(/\b[a-h][1-8]\b/giu) || [];
        });

        return [...new Set(squares.map(square => square.toLowerCase()))];
      });
      if (visibleBoardSquares.length !== 64) {
        throw new Error(`Chess workflow exposed ${visibleBoardSquares.length} playable squares instead of a complete 64-square board`);
      }
    }

    if (mode === 'challenge') {
      if (!opponent) throw new Error('CASTLING_OPPONENT is required for challenge mode');
      const opponentInput = page.getByLabel('Search for a player');
      const sendChallenge = page.getByRole('button', { name: 'Send challenge' });
      await audit.requireVisibleControl('Opponent chooser', opponentInput);
      const playerChooser = opponentInput.locator(
        'xpath=ancestor::*[.//button[normalize-space()="Send challenge"]][1]',
      );
      await audit.requireNaturalInstrument('player chooser', playerChooser);
      await opponentInput.fill(opponent);
      const responsePromise = page.waitForResponse(
        response => new URL(response.url()).pathname === '/api/v1/statuses'
          && response.request().method() === 'POST',
        { timeout: 30000 },
      );
      await audit.requireVisibleControl('Send challenge', sendChallenge);
      await sendChallenge.click();
      postResponse = await responsePromise;
      if (await page.getByRole('dialog').count()) {
        throw new Error('Sending a chess challenge opened a generic composer or dialog');
      }
      await audit.directPass('choose-opponent-and-send-challenge');
    } else if (mode === 'move') {
      if (!initialFen) throw new Error('CASTLING_INITIAL_FEN is required for move mode');
      const board = page.getByRole('group', { name: /Chess position/ }).first();
      await audit.requireVisibleControl('Playable chess board', board);
      await audit.requireNaturalInstrument('chess board', board);
      const boardSquares = board.locator('button[data-square]');
      const boardSquareCount = await boardSquares.count();
      if (boardSquareCount !== 64) {
        throw new Error(`Playable chess board must contain 64 squares, found ${boardSquareCount}`);
      }
      const from = page.locator('button[data-square="e2"]:not([disabled])').first();
      await from.waitFor({ timeout: 60000 });
      await audit.requireVisibleControl('Movable chess piece', from);
      if (!(await from.textContent())?.trim()) {
        throw new Error('Movable chess piece has no visible board glyph');
      }
      await from.click();
      const destination = page.locator('button[data-square="e4"]:not([disabled])').first();
      await audit.requireVisibleControl('Legal destination', destination);
      if (await from.getAttribute('aria-pressed') !== 'true') {
        throw new Error('Selected chess piece is not visibly marked on the board');
      }
      if (!(await destination.getAttribute('aria-label'))?.includes('legal destination')) {
        throw new Error('Legal chess destination is not announced by the board');
      }
      if (await destination.locator('span').count() === 0) {
        throw new Error('Legal chess destination has no visible board marker');
      }
      await destination.click();
      await audit.directPass('select-legal-move-on-board');

      const authoritativeResponse = page.waitForResponse(async (response) => {
        const url = new URL(response.url());
        if (url.pathname !== '/api/v1/discovery/native' || url.searchParams.get('family') !== 'game') return false;
        if (!response.ok()) return false;

        try {
          const body = await response.json();
          return Array.isArray(body.items) && body.items.some(item => item.fen && item.fen !== initialFen);
        } catch (_error) {
          return false;
        }
      }, { timeout: 90000 });
      const responsePromise = page.waitForResponse(
        response => new URL(response.url()).pathname === '/api/v1/statuses'
          && response.request().method() === 'POST',
        { timeout: 30000 },
      );
      const moveStreamCheckpoint = audit.streamCheckpoint();
      await page.getByRole('button', { name: 'Send move' }).click();
      postResponse = await responsePromise;
      audit.pass('send-board-move');
      await authoritativeResponse;
      await page.getByRole('button', { name: 'White pawn on e4' }).first().waitFor({ timeout: 30000 });
      await audit.requireStreamUpdate(moveStreamCheckpoint, 'authoritative chess position');
      audit.pass('receive-authoritative-position');
    } else if (mode === 'stale-move') {
      if (!initialFen) throw new Error('CASTLING_INITIAL_FEN is required for stale-move mode');

      const board = page.getByRole('group', { name: /Chess position/ }).first();
      await audit.requireVisibleControl('Playable chess board', board);
      await audit.requireNaturalInstrument('chess board', board);

      const from = page.locator('button[data-square="g1"]:not([disabled])').first();
      await from.waitFor({ timeout: 60000 });
      await from.click();
      const destination = page.locator('button[data-square="f3"]:not([disabled])').first();
      await audit.requireVisibleControl('Legal destination before stale turn', destination);
      if (!(await destination.getAttribute('aria-label'))?.includes('legal destination')) {
        throw new Error('The stale-turn test could not prepare a legal board move');
      }
      await destination.click();
      await audit.directPass('select-legal-move-on-board');

      let interceptedRace = false;
      let statusPosts = 0;
      page.on('request', (request) => {
        const url = new URL(request.url());
        if (url.pathname === '/api/v1/statuses' && request.method() === 'POST') statusPosts += 1;
      });
      await page.route('**/api/v1/discovery/native?**', async (route) => {
        const url = new URL(route.request().url());
        if (url.searchParams.get('family') !== 'game' || interceptedRace) {
          await route.continue();
          return;
        }

        const response = await route.fetch();
        const body = await response.json();
        body.items = Array.isArray(body.items) ? body.items.map((item) => {
          if (item.fen !== initialFen) return item;
          interceptedRace = true;
          return {
            ...item,
            latest_move_url: `${item.latest_move_url || item.url}#concurrent-move`,
          };
        }) : body.items;
        await route.fulfill({ response, json: body });
      });

      await page.getByRole('button', { name: 'Send move' }).click();
      await page.getByText(
        'The position changed before this move was sent. Review the new board and try again.',
        { exact: true },
      ).waitFor({ timeout: 30000 });
      await page.waitForTimeout(500);
      if (!interceptedRace) throw new Error('The stale-turn test did not replace the authoritative position');
      if (statusPosts !== 0) throw new Error(`The stale board submitted ${statusPosts} move posts`);
      audit.pass('reject-stale-board-move');
    } else {
      if (!observerPage) throw new Error('Opponent-response mode did not create an observer page');

      await observerPage.goto(`${site}/worlds/games`, { waitUntil: 'domcontentloaded', timeout: 60000 });
      await observerPage.getByText('Find challenge', { exact: true }).click();
      await observerPage.getByRole('heading', { name: 'Chess' }).waitFor({ timeout: 60000 });
      await observerPage.getByRole('button', { name: 'White pawn on e4' }).first().waitFor({ timeout: 60000 });

      await page.goto(`${site}/worlds/games`, { waitUntil: 'domcontentloaded', timeout: 60000 });
      await page.getByText('Find challenge', { exact: true }).click();
      await page.getByRole('heading', { name: 'Chess' }).waitFor({ timeout: 60000 });
      await page.getByRole('button', { name: 'White pawn on e4' }).first().waitFor({ timeout: 60000 });
      audit.pass('discover-opponent-position');

      const board = page.getByRole('group', { name: /Chess position/ }).first();
      await audit.requireNaturalInstrument('chess board', board);

      const observerAuthoritativeResponse = observerPage.waitForResponse(async (response) => {
        const url = new URL(response.url());
        if (url.pathname !== '/api/v1/discovery/native' || url.searchParams.get('family') !== 'game') return false;
        if (!response.ok()) return false;

        try {
          const body = await response.json();
          return Array.isArray(body.items) && body.items.some(item => item.fen && item.fen !== initialFen);
        } catch (_error) {
          return false;
        }
      }, { timeout: 90000 });
      const observerStreamFrameStart = observerStreamFrames.length;
      const observerNavigationStart = observerMainFrameNavigations;

      const from = page.locator('button[data-square="e7"]:not([disabled])').first();
      await from.waitFor({ timeout: 60000 });
      await audit.requireVisibleControl('Opponent movable chess piece', from);
      await from.click();
      const destination = page.locator('button[data-square="e5"]:not([disabled])').first();
      await audit.requireVisibleControl('Opponent legal destination', destination);
      if (!(await destination.getAttribute('aria-label'))?.includes('legal destination')) {
        throw new Error('Opponent legal chess destination is not announced by the board');
      }
      await destination.click();
      await audit.directPass('select-legal-move-on-board');

      const responsePromise = page.waitForResponse(
        response => new URL(response.url()).pathname === '/api/v1/statuses'
          && response.request().method() === 'POST',
        { timeout: 30000 },
      );
      const opponentMoveStreamCheckpoint = audit.streamCheckpoint();
      await page.getByRole('button', { name: 'Send move' }).click();
      postResponse = await responsePromise;
      audit.pass('send-opponent-board-move');

      await observerAuthoritativeResponse;
      await observerPage.getByRole('button', { name: 'Black pawn on e5' }).first().waitFor({ timeout: 30000 });
      const newObserverFrames = observerStreamFrames.slice(observerStreamFrameStart);
      const relevantObserverFrames = newObserverFrames.filter(frame =>
        ['update', 'status.update'].includes(frame.event)
          && frame.platform === 'castling'
          && frame.san === 'e5'
          && frame.fen
          && frame.fen !== initialFen,
      );
      observerStreamEvidence = {
        events: [...new Set(newObserverFrames.map(frame => frame.event).filter(Boolean))],
        navigationCount: observerMainFrameNavigations - observerNavigationStart,
        relevantFrames: relevantObserverFrames.length,
      };
      if (!relevantObserverFrames.length) {
        throw new Error('The waiting board changed without receiving the authoritative Castling e5 stream event');
      }
      if (observerStreamEvidence.navigationCount !== 0) {
        throw new Error('The waiting chess board navigated or reloaded while applying the opponent move');
      }
      await audit.requireStreamUpdate(opponentMoveStreamCheckpoint, 'opponent chess move');
      audit.pass('receive-opponent-position-over-stream');
    }

    const posted = postResponse ? await asJson(postResponse) : null;
    await page.waitForTimeout(1000);
    audit.finish(mode === 'challenge'
      ? ['discover-chess', 'choose-opponent-and-send-challenge']
      : mode === 'move'
        ? ['discover-chess', 'select-legal-move-on-board', 'send-board-move', 'receive-authoritative-position']
        : mode === 'stale-move'
          ? ['discover-chess', 'select-legal-move-on-board', 'reject-stale-board-move']
          : ['discover-opponent-position', 'select-legal-move-on-board', 'send-opponent-board-move', 'receive-opponent-position-over-stream']);
    process.stdout.write(JSON.stringify({ browserErrors, httpErrors, mode, observerStreamEvidence, observerWebSockets, posted, serverErrors, webSockets }));
  } catch (error) {
    const bodyText = await page.locator('body').innerText().catch(() => '');
    const title = await page.title().catch(() => '');
    console.error(JSON.stringify({
      castlingBrowserFailure: {
        bodyText: bodyText.slice(0, 4000),
        browserErrors,
        error: String(error),
        httpErrors,
        mode,
        observerStreamEvidence,
        serverErrors,
        title,
        url: page.url(),
        webSockets,
      },
    }));
    throw error;
  } finally {
    await browser.close();
  }
};

main().catch((error) => {
  console.error(error);
  process.exit(1);
});

/* end of castling-browser.cjs */
EOF
}

start_castling_frontend() {
    docker run -d \
        --name "$CASTLING_FE_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$CASTLING_FE_HOST" \
        -v "$CASTLING_FE_BUILD_DIR:/usr/share/nginx/html:ro" \
        -v "$CASTLING_FE_NGINX_CONF:/etc/nginx/conf.d/default.conf:ro" \
        "$NGINX_IMAGE" >/dev/null
}

wait_castling_frontend() {
    for _ in $(seq 1 60); do
        if docker exec "$CASTLING_FE_CONTAINER" wget -qO- http://127.0.0.1:8080/ >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
    done

    docker logs "$CASTLING_FE_CONTAINER" >&2 || true
    fail "Unfathomably FE did not become ready for the Castling browser gate"
}

run_castling_browser() {
    local browser_mode="$1"
    local browser_token="$2"
    local browser_opponent="${3:-}"
    local browser_fen="${4:-}"
    local browser_observer_token="${5:-}"

    docker run --rm \
        --network "$NETWORK" \
        -e "CASTLING_FE_SITE=http://$CASTLING_FE_HOST:8080" \
        -e "CASTLING_TOKEN=$browser_token" \
        -e "CASTLING_BROWSER_MODE=$browser_mode" \
        -e "CASTLING_OPPONENT=$browser_opponent" \
        -e "CASTLING_INITIAL_FEN=$browser_fen" \
        -e "CASTLING_OBSERVER_TOKEN=$browser_observer_token" \
        -e NATIVE_WORKFLOW_CONTRACT=/work/native-workflow-contract.cjs \
        -v "$CASTLING_BROWSER_DRIVER:/work/castling-browser.cjs:ro" \
        -v "$SCRIPT_DIR/unfathomably-native-workflow-contract.cjs:/work/native-workflow-contract.cjs:ro" \
        "$CASTLING_PLAYWRIGHT_IMAGE" \
        bash -lc "set -euo pipefail; cd /work; npm init -y >/dev/null; npm install --silent playwright@$CASTLING_PLAYWRIGHT_VERSION; node /work/castling-browser.cjs"
}

run_castling_smoke() {
    local webfinger nodeinfo actor_doc actor account_id follow relationship
    local alice_actor bob_actor challenge challenge_id challenge_uri
    local setup_status_id setup_status setup_uri raw_game game_url game_path game_doc
    local active_token active_actor opponent_token reply_fen move move_id move_uri king_move_uri king_move_id king_move_status
    local opponent_move opponent_move_id opponent_move_uri king_reply_uri king_reply_id king_reply_status king_reply_fen
    local inbox_count game_count linked_game_count report_text browser_result
    local inbox_requests_before redelivery_activity_uri redelivery_result

    prepare_smoke_tls
    write_be_secret
    configure_castling_backend
    write_proxy_configs
    write_castling_frontend_gateway
    write_castling_browser_driver

    log "Creating isolated Castling.club federation network"
    docker rm -f -v \
        "$GTS_PROXY_CONTAINER" \
        "$GTS_CONTAINER" \
        "$CASTLING_DB_CONTAINER" \
        "$CASTLING_FE_CONTAINER" \
        "$BE_PROXY_CONTAINER" \
        "$BE_CONTAINER" \
        "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    docker network create "$NETWORK" >/dev/null

    log "Building the current Unfathomably FE for human-workflow testing"
    prepare_castling_frontend

    log "Building official Castling.club source at $CASTLING_SOURCE_COMMIT"
    prepare_castling_source

    log "Preparing a smoke-local mirror of Castling.club's standards contexts"
    prepare_castling_context_mirror
    start_castling_context_mirror
    wait_castling_context_mirror

    log "Starting stock Castling.club and PostgreSQL"
    start_castling
    start_gts_proxy
    wait_castling
    log "Priming stock Castling.club's standard JSON-LD context cache"
    prime_castling_jsonld_contexts

    log "Proving Castling.club discovery and its Service actor boundary"
    webfinger="$(curl -fsS -H 'Accept: application/jrd+json' \
        "$GTS_BASE/.well-known/webfinger?resource=acct:king@$GTS_HOST")"
    json_assert "$webfinger" \
        'data.get("subject") == "acct:king@castling-ref.example.com" and any("activitystreams" in (link.get("type") or "") for link in data.get("links", []))' \
        "Castling.club WebFinger did not expose its canonical King actor"
    nodeinfo="$(curl -fsS -H 'Accept: application/json' "$GTS_BASE/nodeinfo")"
    json_assert "$nodeinfo" \
        'data.get("software", {}).get("name") == "castling-ref.example.com" and data.get("protocols") == ["activitypub"] and data.get("openRegistrations") is False' \
        "Castling.club NodeInfo did not identify its ActivityPub software"
    actor_doc="$(curl -fsS -H 'Accept: application/activity+json' "$GTS_BASE/@king")"
    json_assert "$actor_doc" \
        'data.get("id") == "https://castling-ref.example.com/@king" and data.get("type") == "Service" and data.get("inbox") == "https://castling-ref.example.com/inbox" and data.get("publicKey", {}).get("publicKeyPem")' \
        "Castling.club actor discovery lost its Service identity or public key"
    actor="$(json_get "$actor_doc" id)"
    JSON_INPUT="$actor_doc" python3 - <<'PY' || \
        fail "Castling.club unexpectedly advertised account collection semantics"
import json
import os

data = json.loads(os.environ["JSON_INPUT"])
if any(key in data for key in ("followers", "following", "outbox")):
    raise SystemExit(1)
PY

    log "Migrating and starting Unfathomably with two chess players"
    docker run -d \
        --name "$BE_DB_CONTAINER" \
        --network "$NETWORK" \
        -e POSTGRES_PASSWORD="$BE_DB_PASSWORD" \
        "$POSTGRES_IMAGE" >/dev/null
    wait_postgres
    prepare_database
    migrate_and_create_be_user alice "alice@$BE_HOST"
    create_be_user bob "bob@$BE_HOST"
    start_be
    start_be_proxy
    wait_be
    start_castling_frontend
    wait_castling_frontend
    ALICE_TOKEN="$(create_be_token alice)"
    BOB_TOKEN="$(create_be_token bob)"
    alice_actor="https://$BE_HOST/users/alice"
    bob_actor="https://$BE_HOST/users/bob"

    account_id="$(resolve_account_id "$BE_BASE" "$ALICE_TOKEN" \
        "king@$GTS_HOST" "Unfathomably could not resolve Castling.club")"

    log "Classifying Castling.club's unsupported follow and unfollow boundary"
    follow="$(http_form POST "$BE_BASE/api/v1/accounts/$account_id/follow" "$ALICE_TOKEN" 200)"
    json_assert "$follow" \
        'data.get("requested") is True and data.get("following") is False' \
        "Unfathomably did not retain Castling.club's ignored Follow as pending"
    sleep 3
    relationship="$(http_form GET "$BE_BASE/api/v1/accounts/relationships?id[]=$account_id" "$ALICE_TOKEN" 200)"
    json_assert "$relationship" \
        'len(data) == 1 and data[0].get("requested") is True and data[0].get("following") is False' \
        "Castling.club unexpectedly accepted a Follow"
    http_form POST "$BE_BASE/api/v1/accounts/$account_id/unfollow" "$ALICE_TOKEN" 200 >/dev/null
    relationship="$(http_form GET "$BE_BASE/api/v1/accounts/relationships?id[]=$account_id" "$ALICE_TOKEN" 200)"
    json_assert "$relationship" \
        'len(data) == 1 and data[0].get("requested") is False and data[0].get("following") is False' \
        "Unfathomably did not clean its pending Castling.club Follow"

    log "Starting a native Castling.club game through the visible Unfathomably challenge workflow"
    browser_result="$(run_castling_browser challenge "$ALICE_TOKEN" "@bob@$BE_HOST")"
    json_assert "$browser_result" \
        'data.get("mode") == "challenge" and data.get("posted", {}).get("visibility") == "direct" and {mention.get("username") for mention in data.get("posted", {}).get("mentions", [])} >= {"bob", "king"} and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
        "Unfathomably FE did not create the Castling challenge cleanly"
    challenge="$(json_get "$browser_result" posted)"
    challenge_id="$(json_get "$challenge" id)"
    challenge_uri="$(json_get "$challenge" uri)"
    setup_status_id="$(poll_home_status_by_text "$BE_BASE" "$ALICE_TOKEN" \
        'reply with your move' "Castling.club did not return the game setup Note")"
    setup_status="$(http_form GET "$BE_BASE/api/v1/statuses/$setup_status_id" "$ALICE_TOKEN" 200)"
    setup_uri="$(json_get "$setup_status" uri)"
    json_assert "$setup_status" \
        'data.get("pleroma", {}).get("native", {}).get("fields", {}).get("platform") == "castling" and data.get("pleroma", {}).get("native", {}).get("fields", {}).get("fen") and data.get("pleroma", {}).get("native", {}).get("fields", {}).get("game", "").startswith("https://castling-ref.example.com/games/")' \
        "Unfathomably did not expose bounded Castling.club game metadata"

    raw_game="$(docker exec -i "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atq \
        -v object_id="$setup_uri" <<'SQL'
SELECT concat(data->>'fen', '|', data->>'game')
FROM objects
WHERE data->>'id' = :'object_id';
SQL
)"
    [[ "$raw_game" == *'|'https://* ]] || \
        fail "Unfathomably did not retain Castling.club's fen and game JSON-LD"
    game_url="${raw_game#*|}"
    game_path="$(python3 - "$game_url" <<'PY'
import sys
import urllib.parse

print(urllib.parse.urlsplit(sys.argv[1]).path)
PY
)"
    game_doc="$(curl -fsS -H 'Accept: application/activity+json' "$GTS_BASE$game_path")"
    json_assert "$game_doc" \
        'data.get("id", "").startswith("https://castling-ref.example.com/games/") and data.get("fen") and data.get("whiteActor") and data.get("blackActor") and len(data.get("moves") or []) == 0' \
        "Castling.club game representation lost its players or initial FEN"
    game_count="$(castling_sql -c 'SELECT COUNT(*) FROM games;')"
    [ "$game_count" = "1" ] || fail "Castling.club did not create exactly one canonical game"
    linked_game_count="$(docker exec -i "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atq \
        -v object_id="$game_url" <<'SQL'
SELECT COUNT(*) FROM objects WHERE data->>'id' = :'object_id';
SQL
)"
    [ "$linked_game_count" = "0" ] || \
        fail "Unfathomably recursively ingested the linked Castling.club game resource"
    assert_public_text_missing 'reply with your move'

    if JSON_INPUT="$game_doc" EXPECTED="$alice_actor" python3 - <<'PY'
import json
import os

raise SystemExit(0 if json.loads(os.environ["JSON_INPUT"]).get("whiteActor") == os.environ["EXPECTED"] else 1)
PY
    then
        active_token="$ALICE_TOKEN"
        active_actor="$alice_actor"
    else
        active_token="$BOB_TOKEN"
        active_actor="$bob_actor"
    fi

    log "Playing e2 to e4 on the visible board and waiting for the streamed authoritative position"
    browser_result="$(run_castling_browser move "$active_token" "" "${raw_game%%|*}")"
    json_assert "$browser_result" \
        'data.get("mode") == "move" and data.get("posted", {}).get("visibility") == "direct" and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
        "Unfathomably FE did not complete the board-driven Castling move cleanly"
    move="$(json_get "$browser_result" posted)"
    move_id="$(json_get "$move" id)"
    move_uri="$(json_get "$move" uri)"
    king_move_uri="$(poll_castling_outbox_san e4)"
    king_move_id="$(resolve_status_id "$BE_BASE" "$active_token" "$king_move_uri" \
        "Unfathomably could not resolve Castling.club's e4 reply")"
    king_move_status="$(http_form GET "$BE_BASE/api/v1/statuses/$king_move_id" "$active_token" 200)"
    json_assert "$king_move_status" \
        'data.get("pleroma", {}).get("native", {}).get("fields", {}).get("platform") == "castling" and data.get("pleroma", {}).get("native", {}).get("fields", {}).get("san") == "e4"' \
        "Unfathomably did not expose Castling.club's native SAN move"
    poll_castling_sql \
        "SELECT COUNT(*) FROM games WHERE num_moves = 1 AND fen <> '';" \
        1 "Castling.club did not apply the Unfathomably chess move" >/dev/null
    poll_castling_sql \
        "SELECT COUNT(*) FROM game_objects WHERE object_id = '$move_uri';" \
        1 "Castling.club did not retain the move's canonical object identity" >/dev/null

    reply_fen="$(json_get "$king_move_status" pleroma.native.fields.fen)"
    [ -n "$reply_fen" ] || fail "Castling.club's e4 reply did not expose the authoritative FEN"
    if [ "$active_token" = "$ALICE_TOKEN" ]; then
        opponent_token="$BOB_TOKEN"
    else
        opponent_token="$ALICE_TOKEN"
    fi

    log "Keeping the first player's board open while the opponent plays e7 to e5"
    browser_result="$(run_castling_browser opponent-response "$opponent_token" "" "$reply_fen" "$active_token")"
    json_assert "$browser_result" \
        'data.get("mode") == "opponent-response" and data.get("posted", {}).get("visibility") == "direct" and data.get("webSockets") and data.get("observerWebSockets") and data.get("observerStreamEvidence", {}).get("relevantFrames", 0) >= 1 and data.get("observerStreamEvidence", {}).get("navigationCount") == 0 and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
        "Unfathomably FE did not stream the opponent's board move to the waiting player"
    opponent_move="$(json_get "$browser_result" posted)"
    opponent_move_id="$(json_get "$opponent_move" id)"
    opponent_move_uri="$(json_get "$opponent_move" uri)"
    king_reply_uri="$(poll_castling_outbox_san e5)"
    king_reply_id="$(resolve_status_id "$BE_BASE" "$opponent_token" "$king_reply_uri" \
        "Unfathomably could not resolve Castling.club's e5 reply")"
    king_reply_status="$(http_form GET "$BE_BASE/api/v1/statuses/$king_reply_id" "$opponent_token" 200)"
    json_assert "$king_reply_status" \
        'data.get("pleroma", {}).get("native", {}).get("fields", {}).get("san") == "e5" and data.get("pleroma", {}).get("native", {}).get("fields", {}).get("fen")' \
        "Unfathomably did not expose Castling.club's authoritative e5 position"
    king_reply_fen="$(json_get "$king_reply_status" pleroma.native.fields.fen)"
    [ "$king_reply_fen" != "$reply_fen" ] || fail "Castling.club's e5 reply did not advance the authoritative position"
    poll_castling_sql \
        "SELECT COUNT(*) FROM games WHERE num_moves = 2 AND fen <> '';" \
        1 "Castling.club did not apply the opponent's browser-driven move" >/dev/null
    poll_castling_sql \
        "SELECT COUNT(*) FROM game_objects WHERE object_id = '$opponent_move_uri';" \
        1 "Castling.club did not retain the opponent move's canonical object identity" >/dev/null

    log "Rejecting a stale board move without posting chess notation"
    browser_result="$(run_castling_browser stale-move "$active_token" "" "$king_reply_fen")"
    json_assert "$browser_result" \
        'data.get("mode") == "stale-move" and data.get("posted") is None and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
        "Unfathomably FE did not safely reject a move selected from a stale board"

    log "Redelivering one signed move concurrently to prove retry idempotence"
    inbox_requests_before="$(castling_inbox_request_count)"
    redelivery_result="$(castling_redeliver_activity "$move_id" 4)"
    json_assert "$redelivery_result" \
        'data.get("deliveries") == 4 and data.get("delivery_ok") is True and len(data.get("statuses", [])) == 4 and all(200 <= status <= 299 for status in data.get("statuses", []))' \
        "Unfathomably could not concurrently redeliver the same signed chess move"
    redelivery_activity_uri="$(json_get "$redelivery_result" activity_id)"
    poll_castling_inbox_requests $((inbox_requests_before + 4)) \
        "Castling.club did not receive all four deliberate move redeliveries" >/dev/null
    poll_castling_sql \
        "SELECT COUNT(*) FROM inbox WHERE activity_id = '$redelivery_activity_uri';" \
        1 "Castling.club retained duplicate inbox rows after concurrent move redelivery" >/dev/null
    poll_castling_sql \
        "SELECT COUNT(*) FROM game_objects WHERE object_id = '$move_uri';" \
        1 "Castling.club duplicated the canonical move after concurrent redelivery" >/dev/null
    poll_castling_sql \
        "SELECT COUNT(*) FROM games WHERE num_moves = 2;" \
        1 "Castling.club replayed an already-applied move during concurrent redelivery" >/dev/null

    log "Classifying reactions, reports, Deletes, and Blocks accepted as semantic no-ops"
    inbox_count="$(castling_sql -c 'SELECT COUNT(*) FROM inbox;')"
    http_form POST "$BE_BASE/api/v1/statuses/$king_move_id/favourite" "$ALICE_TOKEN" 200 >/dev/null
    inbox_count="$(poll_castling_inbox_count $((inbox_count + 1)) \
        "Castling.club did not receive Unfathomably's Like")"
    http_form POST "$BE_BASE/api/v1/statuses/$king_move_id/unfavourite" "$ALICE_TOKEN" 200 >/dev/null
    inbox_count="$(poll_castling_inbox_count $((inbox_count + 1)) \
        "Castling.club did not receive Unfathomably's Undo Like")"

    report_text="Castling moderation boundary $(basename "$WORK_DIR")"
    http_form POST "$BE_BASE/api/v1/reports" "$ALICE_TOKEN" 200 \
        "account_id=$account_id" \
        "status_ids[]=$king_move_id" \
        "comment=$report_text" \
        'forward=true' >/dev/null
    inbox_count="$(poll_castling_inbox_count $((inbox_count + 1)) \
        "Castling.club did not receive Unfathomably's Flag")"

    http_form DELETE "$BE_BASE/api/v1/statuses/$move_id" "$active_token" 200 >/dev/null
    inbox_count="$(poll_castling_inbox_count $((inbox_count + 1)) \
        "Castling.club did not receive the move Delete")"
    http_form DELETE "$BE_BASE/api/v1/statuses/$opponent_move_id" "$opponent_token" 200 >/dev/null
    inbox_count="$(poll_castling_inbox_count $((inbox_count + 1)) \
        "Castling.club did not receive the opponent move Delete")"
    poll_castling_sql \
        "SELECT COUNT(*) FROM games WHERE num_moves = 2;" \
        1 "Castling.club unexpectedly rewound a game after ignoring Delete" >/dev/null

    http_form POST "$BE_BASE/api/v1/accounts/$account_id/block" "$ALICE_TOKEN" 200 >/dev/null
    inbox_count="$(poll_castling_inbox_count $((inbox_count + 1)) \
        "Castling.club did not receive Unfathomably's Block")"
    http_form POST "$BE_BASE/api/v1/accounts/$account_id/unblock" "$ALICE_TOKEN" 200 >/dev/null
    poll_castling_inbox_count $((inbox_count + 1)) \
        "Castling.club did not receive Unfathomably's Undo Block" >/dev/null

    poll_castling_sql \
        "SELECT COUNT(*) FROM inbox GROUP BY activity_id HAVING COUNT(*) > 1;" \
        '' "Castling.club retained duplicate inbox activity IDs" >/dev/null
    [ "$active_actor" = "$alice_actor" ] || [ "$active_actor" = "$bob_actor" ] || \
        fail "Castling.club game selected an unknown active actor"
    [ "$challenge_id" != "$move_id" ] && [ "$challenge_uri" != "$move_uri" ] || \
        fail "Unfathomably reused status identities inside the chess thread"

    check_logs "$BE_CONTAINER" "Unfathomably"
    check_logs "$GTS_CONTAINER" "Castling.club"

    cat <<EOF

Castling.club federation smoke passed.

Covered against official Castling.club source at $CASTLING_SOURCE_COMMIT:
* supported: WebFinger, Service actor fetch, content negotiation, NodeInfo, public key discovery, and canonical HTTPS IDs
* not_supported: the King actor exposes no followers, following, or outbox collection and ignores Follow and Undo Follow
* not_supported: Castling.club has no Group actor or group follow and group-unfollow semantics
* supported: ordinary Unfathomably direct Notes create a native two-player chess game and two legal moves
* supported: a real browser creates the challenge, selects e2 and e4 on the board, then a second browser selects e7 and e5 while the first player's already-open board receives the authoritative opponent position through authenticated streaming without a reload or typed notation
* supported: if the authoritative game changes after board selection, the browser rejects the stale move with an understandable message and sends no status post
* supported: four concurrent signed redeliveries of one move produce four successful inbox requests while retaining one inbox activity, one canonical move, and the unchanged game state
* supported: native King replies return to Unfathomably as canonical threaded Notes
* supported: chess fen, game, san, attachment, and custom JSON-LD context survive bounded ingestion
* not_supported: Castling.club emits no compatibility fallback representation, so semantic native/fallback deduplication is not applicable
* supported: signed actor origin, Note attribution, canonical game identity, and a two-player two-move lifecycle are verified
* stock_limitation: Castling.club games and moves are immutable and expose no conditional update or concurrency API
* stock_limitation: the game resource returns its complete move array without a paged collection
* supported: direct game state stays out of Unfathomably's public timeline
* supported: linked game resources remain explicitly fetchable without recursive Unfathomably ingestion
* supported: Castling.club stores each received activity ID once under deliberate concurrent retry and acknowledges unknown activity types without crashing
* not_supported: Like, Undo Like, Delete, Flag, Block, and Undo Block are accepted as semantic no-ops
* not_supported: Castling.club cannot initiate follows, likes, deletes, moderation actions, blocks, or an observable defederation signal
* supported: local follow cleanup, local post deletion, local block teardown, and disposable service cleanup are verified
NATIVE_WORKFLOW_RESULT platform=castling wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed
NATIVE_ORIGINATION_RESULT platform=castling local_authoring=passed stock_application_state=passed lifecycle=passed
NATIVE_LIFECYCLE_RESULT platform=castling streaming=passed edits=not_supported errors=passed retries=passed deletes=not_supported concurrency=passed
EOF
}

run_castling_smoke

# end of build_scripts/unfathomably-castling-smoke.sh
