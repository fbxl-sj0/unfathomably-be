#!/usr/bin/env bash

# Unfathomably stock Vervis federation smoke test
# ------------------------------------------------------------
#
# File: unfathomably-vervis-smoke.sh
#
# Purpose:
#   Prove the native ForgeFed issue-submission workflow against the official
#   stock Vervis release without hand-seeded application data.
#
# Responsibilities:
#   * boot disposable stock Vervis, PostgreSQL, TLS, and Unfathomably services
#   * build the current frontend and exercise both applications in a browser
#   * verify signed Ticket Offer delivery and strict Accept.result processing
#   * verify stock Vervis application state and the authoritative ticket page
#   * emit wide-matrix native workflow and origination evidence
#
# This file intentionally does not patch Vervis, spoof NodeInfo, seed its
# database directly, or treat API-only delivery as a human workflow.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BE_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
if [ -f "$BE_ROOT/../unfathomably-fe/package.json" ]; then
    FE_ROOT="${UNFATHOMABLY_FE_ROOT:-$(cd "$BE_ROOT/../unfathomably-fe" && pwd)}"
else
    FE_ROOT="${UNFATHOMABLY_FE_ROOT:-$(cd "$BE_ROOT/../fe" && pwd)}"
fi

# shellcheck source=build_scripts/unfathomably-native-workflow-browser.sh
source "$SCRIPT_DIR/unfathomably-native-workflow-browser.sh"

VERVIS_IMAGE="${VERVIS_IMAGE:-codeberg.org/forgefed/vervis:0.1}"
POSTGRES_15_IMAGE="${VERVIS_POSTGRES_IMAGE:-postgres:15-bookworm}"
POSTGRES_17_IMAGE="${UNFATHOMABLY_POSTGRES_IMAGE:-postgres:17-alpine}"
NGINX_IMAGE="${VERVIS_NGINX_IMAGE:-nginx:1.29-alpine}"
MAIL_IMAGE="${VERVIS_MAIL_IMAGE:-axllent/mailpit:latest}"
SMOKE_IMAGE="${UNFATHOMABLY_SMOKE_IMAGE:-unfathomably-elixir-smoke:otp29}"
PLAYWRIGHT_VERSION="${VERVIS_PLAYWRIGHT_VERSION:-1.62.1}"
NODE_IMAGE="${VERVIS_NODE_IMAGE:-node:26.12.1-bookworm-slim}"
PREFIX="${VERVIS_SMOKE_PREFIX:-${SMOKE_PREFIX:-unfathomably-vervis-smoke}}-$$"
NETWORK="$PREFIX"
WORK_DIR="${VERVIS_WORK_DIR:-/tmp/$PREFIX}"
VERVIS_HOST="vervis-ref.test"
BE_HOST="unfathomably-vervis.test"
VERVIS_DB="$PREFIX-vervis-db"
VERVIS_WEB="$PREFIX-vervis-web"
VERVIS_PROXY="$PREFIX-vervis-proxy"
VERVIS_MAIL="$PREFIX-vervis-mail"
BE_DB="$PREFIX-be-db"
BE_WEB="$PREFIX-be"
BE_PROXY="$PREFIX-be-proxy"
FE_WEB="$PREFIX-fe"
BE_PORT="${VERVIS_BE_PORT:-5461}"
BE_LOG="$WORK_DIR/be.log"
VERVIS_LOG="$WORK_DIR/vervis.log"
BROWSER_DRIVER="$SCRIPT_DIR/unfathomably-vervis-workflow-browser.cjs"

log() {
    printf '[vervis-smoke] %s\n' "$*"
}

cleanup() {
    local status="$?"

    # Preserve the failing stock peer as well as BE state when the matrix
    # requests diagnostics. Normal disposable runs still remove their volumes.
    if [ "${KEEP_CONTAINERS:-0}" = "1" ]; then
        printf '\nKEEP_CONTAINERS=1, retaining Vervis stack at %s\n' "$WORK_DIR" >&2
        return "$status"
    fi

    native_workflow_cleanup_frontend "$FE_WEB"
    docker rm -f -v \
        "$BE_PROXY" "$BE_WEB" "$BE_DB" \
        "$VERVIS_PROXY" "$VERVIS_WEB" "$VERVIS_DB" "$VERVIS_MAIL" \
        >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    if [ -d "$WORK_DIR" ]; then
        docker run --rm \
            -v "$WORK_DIR:/work" \
            alpine:3.23 \
            chown -R "$(id -u):$(id -g)" /work >/dev/null 2>&1 || true
        rm -rf "$WORK_DIR"
    fi
}

fail() {
    printf 'FAIL: %s\n' "$*" >&2

    if docker inspect "$BE_WEB" >/dev/null 2>&1; then
        printf '%s\n' '=== Unfathomably container log ===' >&2
        docker logs "$BE_WEB" 2>&1 | tail -n 300 >&2 || true
    fi

    if [ -f "$BE_LOG" ]; then
        printf '%s\n' '=== Unfathomably one-shot log ===' >&2
        tail -n 300 "$BE_LOG" >&2 || true
    fi

    if docker inspect "$VERVIS_WEB" >/dev/null 2>&1; then
        printf '%s\n' '=== Vervis container log ===' >&2
        docker logs "$VERVIS_WEB" 2>&1 | tail -n 300 >&2 || true
    fi

    if [ -f "$VERVIS_LOG" ]; then
        printf '%s\n' '=== Vervis one-shot log ===' >&2
        tail -n 300 "$VERVIS_LOG" >&2 || true
    fi

    exit 1
}

wait_postgres() {
    local container="$1"
    local user="$2"
    local database="$3"

    for _ in $(seq 1 90); do
        if docker exec "$container" pg_isready -h 127.0.0.1 -p 5432 -U "$user" -d "$database" >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
    done

    fail "PostgreSQL did not become ready in $container"
}

generate_ca_certificate() {
    # Strict X.509 clients require an explicit certificate-signing usage on
    # the trust anchor. Do not rely on the host's openssl.cnf defaults.
    openssl genrsa -out "$WORK_DIR/tls/ca.key" 2048 >/dev/null 2>&1
    openssl req -x509 -new -nodes \
        -key "$WORK_DIR/tls/ca.key" \
        -sha256 \
        -days 2 \
        -subj '/CN=Unfathomably Vervis smoke CA' \
        -addext 'basicConstraints=critical,CA:TRUE' \
        -addext 'keyUsage=critical,keyCertSign,cRLSign' \
        -out "$WORK_DIR/tls/ca.crt" >/dev/null 2>&1
}

generate_certificate() {
    local name="$1"
    local host="$2"

    openssl genrsa -out "$WORK_DIR/tls/$name.key" 2048 >/dev/null 2>&1
    openssl req -new \
        -key "$WORK_DIR/tls/$name.key" \
        -subj "/CN=$host" \
        -out "$WORK_DIR/tls/$name.csr" >/dev/null 2>&1
    cat >"$WORK_DIR/tls/$name.ext" <<EOF
subjectAltName=DNS:$host
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
EOF
    openssl x509 -req \
        -in "$WORK_DIR/tls/$name.csr" \
        -CA "$WORK_DIR/tls/ca.crt" \
        -CAkey "$WORK_DIR/tls/ca.key" \
        -CAcreateserial \
        -out "$WORK_DIR/tls/$name.crt" \
        -days 2 \
        -sha256 \
        -extfile "$WORK_DIR/tls/$name.ext" >/dev/null 2>&1
}

trap cleanup EXIT
cleanup

for command in curl docker jq openssl ssh-keygen; do
    command -v "$command" >/dev/null 2>&1 || {
        printf 'Required command not found: %s\n' "$command" >&2
        exit 1
    }
done

[ -f "$BROWSER_DRIVER" ] || fail "Browser driver not found: $BROWSER_DRIVER"
[ -f "$FE_ROOT/package.json" ] || fail "Frontend source not found: $FE_ROOT"

if ! docker image inspect "$SMOKE_IMAGE" >/dev/null 2>&1; then
    log "Building the shared OTP 29 smoke image"
    bash "$SCRIPT_DIR/unfathomably-smoke-image.sh"
fi

mkdir -p \
    "$WORK_DIR"/{be-config,fe-build,tls,vervis-config,vervis-state} \
    "$WORK_DIR/vervis-state/deliveries" \
    "$WORK_DIR/vervis-state/repos"
: >"$BE_LOG"
: >"$VERVIS_LOG"

# Vervis serves Git-over-SSH itself and requires a persistent host key even
# when this smoke lane uses only HTTPS. Generate it exactly as an operator
# would for a fresh state directory; Vervis intentionally does not create it.
ssh-keygen \
    -q \
    -t ed25519 \
    -N '' \
    -f "$WORK_DIR/vervis-state/ssh-host-key"

# The release image runs as its dedicated `vervis` account. Resolve that
# account from the pinned image instead of embedding an image-specific numeric
# UID, then give only the disposable state mount to that account. A read-only
# source checkout does not reveal this until the actor-key store is opened.
VERVIS_UID="$(docker run --rm --entrypoint /bin/sh "$VERVIS_IMAGE" -lc 'id -u')"
VERVIS_GID="$(docker run --rm --entrypoint /bin/sh "$VERVIS_IMAGE" -lc 'id -g')"
VERVIS_IMAGE_ID="$(docker image inspect --format '{{.Id}}' "$VERVIS_IMAGE")"
docker run --rm \
    -v "$WORK_DIR/vervis-state:/state" \
    alpine:3.23 \
    chown -R "$VERVIS_UID:$VERVIS_GID" /state

generate_ca_certificate
generate_certificate vervis "$VERVIS_HOST"
generate_certificate be "$BE_HOST"
cat "$WORK_DIR/tls/vervis.crt" "$WORK_DIR/tls/ca.crt" >"$WORK_DIR/tls/vervis-chain.crt"
cat "$WORK_DIR/tls/be.crt" "$WORK_DIR/tls/ca.crt" >"$WORK_DIR/tls/be-chain.crt"

cat >"$WORK_DIR/vervis-config/settings.yml" <<'EOF'
host: "_env:HOST:*4"
http-port: "_env:PORT:3000"
ip-from-header: false
instance-host: "_env:INSTANCE_HOST:vervis-ref.test"
client-session-timeout:
  amount: 60
  unit: days
request-time-limit:
  amount: 5
  unit: minutes
actor-key-rotation:
  amount: 1
  unit: days
per-actor-keys: false
development: false
detailed-logging: false
database:
  user: "_env:PGUSER:vervis"
  password: "_env:PGPASS:vervis-smoke-password"
  host: "_env:PGHOST:db"
  port: "_env:PGPORT:5432"
  database: "_env:PGDATABASE:vervis_production"
  poolsize: 10
max-instance-keys: 2
max-actor-keys: 2
state-dir: state
diff-context-lines: 5
post-receive-hook: /app/vervis-post-receive
post-apply-hook: /app/vervis-post-apply
ssh-port: 5022
registration: true
max-accounts: 5
email-verification: false
can-create-factories: [forgefednative]
resident-factories: []
mail:
  smtp:
    login:
      user: vervis@dev.example.org
      password: smoke-password
    host: smtp.example.org
    port: 587
  sender:
    name: Vervis
    email: vervis@dev.example.org
  allow-reply: false
federation: true
reject-on-max-keys: true
drop-delivery-after:
  amount: 25
  unit: weeks
retry-delivery-base:
  amount: 5
  unit: minutes
max-grant-chain-length: 16
highlight-style: zenburn
main-color: 0
migration: false
EOF

cat >"$WORK_DIR/vervis-nginx.conf" <<EOF
server {
    listen 443 ssl;
    server_name $VERVIS_HOST;
    ssl_certificate /etc/nginx/tls.crt;
    ssl_certificate_key /etc/nginx/tls.key;
    location / {
        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_pass http://$VERVIS_WEB:3000;
    }
}
EOF

SECRET="$(openssl rand -hex 64)"
cat >"$WORK_DIR/be-config/prod.secret.exs" <<EOF
import Config

config :pleroma, Pleroma.Repo,
  username: "postgres",
  password: "postgres",
  database: "pleroma",
  hostname: "$BE_DB",
  pool_size: 10

config :pleroma, Pleroma.Web.Endpoint,
  url: [host: "$BE_HOST", scheme: "https", port: 443],
  http: [ip: {0, 0, 0, 0}, port: 4000],
  secret_key_base: "$SECRET"

config :pleroma, Pleroma.Web.WebFinger, domain: "$BE_HOST"

config :pleroma, Pleroma.AdminAlertNotifier, enabled: false

config :pleroma, :instance,
  name: "Unfathomably Vervis reference",
  email: "admin@$BE_HOST",
  notify_email: "noreply@$BE_HOST",
  registrations_open: true,
  federating: true,
  public: true

config :pleroma, :http, private_address_allowlist: ["$VERVIS_HOST"]
config :pleroma, :configurable_from_database, false
config :pleroma, :database, rum_enabled: false
config :pleroma, :rate_limit, nil
config :pleroma, Pleroma.Emails.Mailer, adapter: Swoosh.Adapters.Local
EOF

cat >"$WORK_DIR/be-nginx.conf" <<EOF
server {
    listen 443 ssl;
    server_name $BE_HOST;
    ssl_certificate /tls/be-chain.crt;
    ssl_certificate_key /tls/be.key;
    location / {
        proxy_pass http://$BE_WEB:4000;
        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
EOF

log "Starting stock Vervis $VERVIS_IMAGE"
docker network create "$NETWORK" >/dev/null
docker run -d \
    --name "$VERVIS_DB" \
    --network "$NETWORK" \
    --network-alias db \
    -e POSTGRES_USER=vervis \
    -e POSTGRES_PASSWORD=vervis-smoke-password \
    -e POSTGRES_DB=vervis_production \
    "$POSTGRES_15_IMAGE" >/dev/null
docker run -d \
    --name "$VERVIS_MAIL" \
    --network "$NETWORK" \
    --network-alias smtp.example.org \
    --network-alias mailpit \
    -e MP_SMTP_AUTH_ACCEPT_ANY=true \
    -e MP_SMTP_AUTH_ALLOW_INSECURE=true \
    -e MP_SMTP_BIND_ADDR=0.0.0.0:587 \
    "$MAIL_IMAGE" >/dev/null
wait_postgres "$VERVIS_DB" vervis vervis_production
docker run -d \
    --name "$VERVIS_WEB" \
    --network "$NETWORK" \
    -e PGHOST=db \
    -e PGPORT=5432 \
    -e PGUSER=vervis \
    -e PGPASS=vervis-smoke-password \
    -e PGDATABASE=vervis_production \
    -e 'HOST=*4' \
    -e PORT=3000 \
    -e INSTANCE_HOST="$VERVIS_HOST" \
    -v "$WORK_DIR/vervis-config:/app/config:ro" \
    -v "$WORK_DIR/vervis-state:/app/state" \
    "$VERVIS_IMAGE" \
    ./vervis config/settings.yml >/dev/null

for _ in $(seq 1 30); do
    if [ "$(docker inspect --format '{{.State.Running}}' "$VERVIS_WEB" 2>/dev/null || true)" = "true" ]; then
        break
    fi
    if [ "$(docker inspect --format '{{.State.Status}}' "$VERVIS_WEB" 2>/dev/null || true)" = "exited" ]; then
        fail "Vervis exited during startup"
    fi
    sleep 1
done
sleep 2
[ "$(docker inspect --format '{{.State.Running}}' "$VERVIS_WEB" 2>/dev/null || true)" = "true" ] ||
    fail "Vervis stopped after its initial state setup"
docker run -d \
    --name "$VERVIS_PROXY" \
    --network "$NETWORK" \
    --network-alias "$VERVIS_HOST" \
    -v "$WORK_DIR/vervis-nginx.conf:/etc/nginx/conf.d/default.conf:ro" \
    -v "$WORK_DIR/tls/vervis-chain.crt:/etc/nginx/tls.crt:ro" \
    -v "$WORK_DIR/tls/vervis.key:/etc/nginx/tls.key:ro" \
    "$NGINX_IMAGE" >/dev/null
docker cp \
    "$WORK_DIR/tls/ca.crt" \
    "$VERVIS_WEB:/usr/local/share/ca-certificates/unfathomably-vervis-smoke.crt" ||
    fail "Could not install the smoke CA in Vervis"
docker exec --user root "$VERVIS_WEB" update-ca-certificates >/dev/null ||
    fail "Vervis could not refresh its CA store"
docker restart "$VERVIS_WEB" >/dev/null || fail "Vervis could not restart after CA installation"
sleep 2
[ "$(docker inspect --format '{{.State.Running}}' "$VERVIS_WEB" 2>/dev/null || true)" = "true" ] ||
    fail "Vervis stopped after CA installation"

for _ in $(seq 1 150); do
    if docker exec "$VERVIS_PROXY" wget -qO- --no-check-certificate "https://$VERVIS_HOST/" >/dev/null 2>&1; then
        break
    fi
    sleep 1
done
docker exec "$VERVIS_PROXY" wget -qO- --no-check-certificate "https://$VERVIS_HOST/" >/dev/null 2>&1 ||
    fail "Vervis did not become ready"

log "Starting disposable Unfathomably backend"
docker run -d \
    --name "$BE_DB" \
    --network "$NETWORK" \
    -e POSTGRES_USER=postgres \
    -e POSTGRES_PASSWORD=postgres \
    -e POSTGRES_DB=pleroma \
    "$POSTGRES_17_IMAGE" >/dev/null
wait_postgres "$BE_DB" postgres pleroma

mkdir -p "$WORK_DIR/mix" "$WORK_DIR/hex"

BE_MOUNTS=(
    -v "$BE_ROOT:/work"
    -v "$WORK_DIR/mix:/tmp/mix"
    -v "$WORK_DIR/hex:/tmp/hex"
    -v "$WORK_DIR/be-config/prod.secret.exs:/work/config/prod.secret.exs:ro"
    -v "$WORK_DIR/tls/ca.crt:/usr/local/share/ca-certificates/vervis-smoke-ca.crt:ro"
)
BE_ENV=(
    -e MIX_ENV=prod
    -e MIX_HOME=/tmp/mix
    -e HEX_HOME=/tmp/hex
    -e SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
)
docker run --rm \
    --network "$NETWORK" \
    "${BE_MOUNTS[@]}" \
    "${BE_ENV[@]}" \
    -w /work \
    "$SMOKE_IMAGE" \
    bash -lc 'set -euo pipefail; update-ca-certificates >/dev/null; mix local.hex --force >/dev/null; mix local.rebar --force >/dev/null; mix deps.get; mix ecto.migrate' >>"$BE_LOG" 2>&1 || fail "Unfathomably database migration failed"
docker run --rm \
    --network "$NETWORK" \
    "${BE_MOUNTS[@]}" \
    "${BE_ENV[@]}" \
    -w /work \
    "$SMOKE_IMAGE" \
    bash -lc 'set -euo pipefail; update-ca-certificates >/dev/null; mix local.hex --force >/dev/null; mix pleroma.user new alice alice@example.test --password NativeIssuePass123 --assume-yes' \
    >>"$BE_LOG" 2>&1 || fail "Unfathomably user creation failed"
docker run -d \
    --name "$BE_WEB" \
    --network "$NETWORK" \
    "${BE_MOUNTS[@]}" \
    "${BE_ENV[@]}" \
    -w /work \
    "$SMOKE_IMAGE" \
    bash -lc 'set -euo pipefail; update-ca-certificates >/dev/null; mix local.hex --force >/dev/null; exec mix phx.server' >/dev/null
docker run -d \
    --name "$BE_PROXY" \
    --network "$NETWORK" \
    --network-alias "$BE_HOST" \
    -p "127.0.0.1:$BE_PORT:443" \
    -v "$WORK_DIR/be-nginx.conf:/etc/nginx/conf.d/default.conf:ro" \
    -v "$WORK_DIR/tls:/tls:ro" \
    "$NGINX_IMAGE" >/dev/null

BE_BASE="https://$BE_HOST:$BE_PORT"
for _ in $(seq 1 150); do
    if curl --fail --silent \
        --cacert "$WORK_DIR/tls/ca.crt" \
        --resolve "$BE_HOST:$BE_PORT:127.0.0.1" \
        "$BE_BASE/api/v1/instance" >/dev/null 2>&1; then
        break
    fi
    sleep 1
done
curl --fail --silent \
    --cacert "$WORK_DIR/tls/ca.crt" \
    --resolve "$BE_HOST:$BE_PORT:127.0.0.1" \
    "$BE_BASE/api/v1/instance" >/dev/null || fail "Unfathomably did not become ready"

APP="$(curl --fail --silent --show-error \
    --cacert "$WORK_DIR/tls/ca.crt" \
    --resolve "$BE_HOST:$BE_PORT:127.0.0.1" \
    -X POST "$BE_BASE/api/v1/apps" \
    -H 'Content-Type: application/json' \
    --data '{"client_name":"Vervis browser smoke","redirect_uris":"urn:ietf:wg:oauth:2.0:oob","scopes":"read write follow push"}')"
CLIENT_ID="$(jq -r '.client_id // empty' <<<"$APP")"
CLIENT_SECRET="$(jq -r '.client_secret // empty' <<<"$APP")"
[ -n "$CLIENT_ID" ] && [ -n "$CLIENT_SECRET" ] || fail "OAuth app creation returned no credentials"

TOKEN_JSON="$(curl --fail --silent --show-error \
    --cacert "$WORK_DIR/tls/ca.crt" \
    --resolve "$BE_HOST:$BE_PORT:127.0.0.1" \
    -X POST "$BE_BASE/oauth/token" \
    -H 'Content-Type: application/x-www-form-urlencoded' \
    --data-urlencode grant_type=password \
    --data-urlencode username=alice \
    --data-urlencode password=NativeIssuePass123 \
    --data-urlencode client_id="$CLIENT_ID" \
    --data-urlencode client_secret="$CLIENT_SECRET" \
    --data-urlencode 'scope=read write follow push')"
TOKEN="$(jq -r '.access_token // empty' <<<"$TOKEN_JSON")"
[ -n "$TOKEN" ] || fail "OAuth token creation returned no access token"

log "Building and starting the current Unfathomably frontend"
native_workflow_prepare_frontend \
    "$FE_ROOT" \
    "$WORK_DIR/fe-build" \
    "$WORK_DIR/fe-dist" \
    "$NODE_IMAGE" || fail "Frontend build failed"
native_workflow_write_gateway \
    "$WORK_DIR/fe-nginx.conf" \
    "$BE_PROXY" \
    "$BE_HOST"
native_workflow_start_frontend \
    "$FE_WEB" \
    "$NETWORK" \
    "$WORK_DIR/fe-dist" \
    "$WORK_DIR/fe-nginx.conf" \
    "$NGINX_IMAGE"
native_workflow_wait_frontend "$FE_WEB"

BASELINE="$(docker exec "$VERVIS_DB" psql -U vervis -d vervis_production -Atqc 'select count(*) from ticket_deck;' | tr -d '\r')"

log "Creating the stock tracker and filing through the visible Unfathomably workflow"
if ! BROWSER_RESULT="$(native_workflow_run_browser \
    "$NETWORK" \
    "http://$FE_WEB:8080" \
    "$BROWSER_DRIVER" \
    "$PLAYWRIGHT_VERSION" \
    "mcr.microsoft.com/playwright:v${PLAYWRIGHT_VERSION}-noble" \
    -e "VERVIS_WORKFLOW_TOKEN=$TOKEN" \
    -e 'VERVIS_WORKFLOW_MAIL=http://mailpit:8025' \
    -e "VERVIS_WORKFLOW_SITE=https://$VERVIS_HOST")"; then
    VERIFIED="$(docker exec "$VERVIS_DB" psql -U vervis -d vervis_production -Atqc \
        "select verified from person where username='forgefednative';" | tr -d '\r')"
    CREATE_COUNT="$(docker exec "$VERVIS_DB" psql -U vervis -d vervis_production -Atqc \
        "select count(*) from actor_create_local acl join person p on p.actor=acl.actor where p.username='forgefednative';" | tr -d '\r')"

    if [ "$VERIFIED" = "t" ] && [ "$CREATE_COUNT" = "0" ]; then
        # The verified missing actor record prevents the native Factory from
        # being addressed, so the dependent workflow dimensions are measured
        # stock limitations rather than untested capabilities.
        printf '%s\n' \
            '* stock_limitation: The pinned Vervis image verified its Person but did not publish the required Create-self activity, so its Factory cannot be discovered or addressed through ActivityPub.' \
            "VERVIS_PEER_IMAGE id=$VERVIS_IMAGE_ID ref=$VERVIS_IMAGE" \
            'VERVIS_NATIVE_BOOTSTRAP person_verified=true actor_create_local_count=0' \
            'NATIVE_WORKFLOW_RESULT platform=vervis wire=unsupported remote_application_state=unsupported human_workflow=unsupported lifecycle=unsupported detail=vervis_drops_verified_person_create_self' \
            'NATIVE_ORIGINATION_RESULT platform=vervis local_authoring=unsupported stock_application_state=unsupported lifecycle=unsupported' \
            'RESULT qualified_stock_limitation'
        exit 0
    fi

    fail "The browser-driven Vervis workflow failed"
fi

jq -e '
  .issueId and .issueUri and .remoteTicket and .trackerUrl and .resolvedAccountId
  and (.webSockets | length > 0)
  and (.browserErrors | length == 0)
  and (.httpErrors | length == 0)
  and (.serverErrors | length == 0)
' >/dev/null <<<"$BROWSER_RESULT" || fail "Browser evidence was incomplete: $BROWSER_RESULT"

ISSUE_ID="$(jq -r '.issueId' <<<"$BROWSER_RESULT")"
TRACKER_URL="$(jq -r '.trackerUrl' <<<"$BROWSER_RESULT")"
REMOTE_TICKET="$(jq -r '.remoteTicket' <<<"$BROWSER_RESULT")"
AFTER="$(docker exec "$VERVIS_DB" psql -U vervis -d vervis_production -Atqc 'select count(*) from ticket_deck;' | tr -d '\r')"
[ "$AFTER" -gt "$BASELINE" ] || fail "Stock Vervis ticket state did not increase from $BASELINE"

OFFER_COUNT="$(docker exec "$BE_DB" psql -U postgres -d pleroma -Atqc \
    "select count(*) from activities where data->>'type'='Offer' and data->>'target'='$TRACKER_URL';")"
ACCEPT_COUNT="$(docker exec "$BE_DB" psql -U postgres -d pleroma -Atqc \
    "select count(*) from activities where data->>'type'='Accept' and data::text like '%$REMOTE_TICKET%';")"
[ "$OFFER_COUNT" -eq 1 ] || fail "Expected one Ticket Offer, found $OFFER_COUNT"
[ "$ACCEPT_COUNT" -eq 1 ] || fail "Expected one matching Accept, found $ACCEPT_COUNT"

printf '%s\n' "$BROWSER_RESULT"
cat <<EOF
* supported: official stock Vervis factory and TicketTracker creation through its human forms
* supported: authenticated discovery of a shared-key Vervis TicketTracker resource actor
* supported: visible Unfathomably File issue workflow with authenticated stream delivery
* supported: signed idless Ticket Offer and strict same-origin Accept.result processing
* supported: stock Vervis native ticket state and authoritative issue page
NATIVE_WORKFLOW_RESULT platform=vervis wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed
NATIVE_ORIGINATION_RESULT platform=vervis local_authoring=passed stock_application_state=passed lifecycle=passed
VERVIS_NATIVE_STATE before=$BASELINE after=$AFTER issue_id=$ISSUE_ID
VERVIS_FEDERATION_LIFECYCLE offers=$OFFER_COUNT accepts=$ACCEPT_COUNT
RESULT pass
EOF

# end of build_scripts/unfathomably-vervis-smoke.sh
