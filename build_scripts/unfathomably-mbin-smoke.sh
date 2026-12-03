#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-mbin-smoke.sh
#
# Purpose:
#
#   Start a clean Unfathomably smoke instance and a clean MBin
#   instance on the same Docker network, then prove that group-style
#   federation works between them.
#
# Responsibilities:
#
#   * reuse a digest-pinned, unmodified upstream production image
#   * boot MBin with PostgreSQL, Valkey-compatible Redis, RabbitMQ,
#     FrankenPHP/Caddy, and a messenger worker
#   * reuse the existing two-instance Unfathomably smoke bootstrap so
#     the backend is known-good before MBin-specific checks begin
#   * exercise follow, unfollow, post, comment, like, unlike, and delete
#     paths across the Unfathomably/MBin boundary
#   * fail loudly if either server logs obvious 500/crash output
#
# This file intentionally does NOT contain:
#
#   * production deployment logic
#   * production TLS certificate provisioning
#   * frontend/browser automation
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

IMAGE="${UNFATHOMABLY_SMOKE_IMAGE:-${SMOKE_IMAGE:-unfathomably-elixir-smoke:otp29}}"
POSTGRES_IMAGE="${POSTGRES_IMAGE:-postgres:16-alpine}"
REDIS_IMAGE="${REDIS_IMAGE:-redis:7-alpine}"
RABBITMQ_IMAGE="${RABBITMQ_IMAGE:-rabbitmq:3-management-alpine}"
# Official v1.11.1 linux/amd64 manifest exercised by the public HTTPS lane.
MBIN_IMAGE="${MBIN_IMAGE:-ghcr.io/mbinorg/mbin@sha256:ca2df3cdf09b646f724072cca7e52d05383fc42ef7285dd1ae5a12913897b600}"

PREFIX="${SMOKE_PREFIX:-unfathomably-mbin-smoke}"
NETWORK="${SMOKE_NETWORK:-$PREFIX-net}"
BE_PREFIX="$PREFIX-be"

A_HOST="${SMOKE_A_HOST:-smoke-a.test}"
B_HOST="${SMOKE_B_HOST:-smoke-b.test}"
A_PORT="${SMOKE_A_PORT:-4631}"
B_PORT="${SMOKE_B_PORT:-4632}"
MBIN_PORT="${MBIN_PORT:-4634}"
MBIN_PROXY_ALIAS="${MBIN_PROXY_ALIAS:-$PREFIX-mbin-http}"
SMOKE_RUN_ID="${SMOKE_RUN_ID:-$(date -u +%s)}"
MBIN_MAGAZINE_NAME="${SMOKE_MBIN_MAGAZINE_NAME:-mbin_smoke_$SMOKE_RUN_ID}"
BE_GROUP_NAME="${SMOKE_BE_GROUP_NAME:-unf_mbin_smoke_$SMOKE_RUN_ID}"

PASSWORD="${SMOKE_USER_PASSWORD:-SmokeTest_01}"
DB_PASSWORD="${SMOKE_DB_PASSWORD:-postgres}"
VALKEY_PASSWORD="${SMOKE_VALKEY_PASSWORD:-smoke-valkey-pass}"
RABBITMQ_USER="${SMOKE_RABBITMQ_USER:-mbin}"
RABBITMQ_PASS="${SMOKE_RABBITMQ_PASS:-smoke-rabbit-pass}"
RABBITMQ_COOKIE="${SMOKE_RABBITMQ_COOKIE:-mbin-smoke-rabbit-cookie}"
OAUTH_PASSPHRASE="${SMOKE_OAUTH_PASSPHRASE:-mbin-smoke-oauth-pass}"
OAUTH_ENCRYPTION_KEY="${SMOKE_OAUTH_ENCRYPTION_KEY:-0123456789abcdef0123456789abcdef}"
KEEP_SMOKE="${KEEP_SMOKE:-0}"

# Keep advertised HTTPS identity independent of Docker aliases and LAN binds.
# Validation happens before temporary directories, cleanup traps or Docker.
A_FIELDS="$(python3 "$SCRIPT_DIR/unfathomably-smoke-origin.py" --public-https "${SMOKE_A_ORIGIN:?SMOKE_A_ORIGIN is required}")"
B_FIELDS="$(python3 "$SCRIPT_DIR/unfathomably-smoke-origin.py" --public-https "${SMOKE_B_ORIGIN:?SMOKE_B_ORIGIN is required}")"
MBIN_FIELDS="$(python3 "$SCRIPT_DIR/unfathomably-smoke-origin.py" --public-https "${MBIN_ORIGIN:?MBIN_ORIGIN is required}")"
IFS=$'\t' read -r _ A_PUBLIC_HOST _ A_ORIGIN <<<"$A_FIELDS"
IFS=$'\t' read -r _ B_PUBLIC_HOST _ B_ORIGIN <<<"$B_FIELDS"
IFS=$'\t' read -r _ MBIN_HOST _ MBIN_ORIGIN <<<"$MBIN_FIELDS"
if [ "$A_ORIGIN" = "$B_ORIGIN" ] || [ "$A_ORIGIN" = "$MBIN_ORIGIN" ] || [ "$B_ORIGIN" = "$MBIN_ORIGIN" ]; then
    printf "MBin smoke origins must be distinct\n" >&2
    exit 1
fi
for alias in "$A_HOST" "$B_HOST" "$MBIN_PROXY_ALIAS"; do
    if [[ ! "$alias" =~ ^[a-z][a-z0-9.-]*$ ]] || [ "$alias" = "$A_PUBLIC_HOST" ] || [ "$alias" = "$B_PUBLIC_HOST" ] || [ "$alias" = "$MBIN_HOST" ]; then
        printf "Docker aliases must be private names, not advertised origins\n" >&2
        exit 1
    fi
done
if [ "$A_HOST" = "$B_HOST" ] || [ "$A_HOST" = "$MBIN_PROXY_ALIAS" ] || [ "$B_HOST" = "$MBIN_PROXY_ALIAS" ]; then
    printf "MBin smoke Docker aliases must be distinct\n" >&2
    exit 1
fi
SMOKE_BIND_ADDRESS="$(python3 "$SCRIPT_DIR/unfathomably-smoke-origin.py" --bind "${SMOKE_BIND_ADDRESS:?An explicit LAN bind is required}")"
case "$SMOKE_BIND_ADDRESS" in
    127.*) printf "Public HTTPS QA requires an explicit RFC1918 LAN bind\n" >&2; exit 1 ;;
esac
if [[ ! "$MBIN_IMAGE" =~ ^ghcr\.io/mbinorg/mbin@sha256:[0-9a-f]{64}$ ]]; then
    printf "MBIN_IMAGE must pin an unmodified official image digest\n" >&2
    exit 1
fi
if [ "${MBIN_SMOKE_VALIDATE_ORIGINS:-0}" = "1" ]; then
    printf "MBin HTTPS origin syntax validated; no services started\n"
    exit 0
fi

WORK_DIR="${SMOKE_WORK_DIR:-}"
if [ -z "$WORK_DIR" ]; then
    WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/unfathomably-mbin-smoke.XXXXXX")"
elif [ -e "$WORK_DIR" ]; then
    printf "MBin smoke requires a fresh owned work directory: %s\n" "$WORK_DIR" >&2
    exit 1
else
    mkdir -p "$WORK_DIR"
fi

BASE_URL="http://127.0.0.1:$A_PORT"
OBSERVER_URL="http://127.0.0.1:$B_PORT"
MBIN_URL="$MBIN_ORIGIN"
MBIN_CURL_ARGS=()
MBIN_USER="mbinadmin"
MBIN_EMAIL="admin@$MBIN_HOST"
MBIN_ACTOR_AP_ID="$MBIN_ORIGIN/u/$MBIN_USER"
ALICE_AP_ID="$A_ORIGIN/users/alice"

log() {
    printf '\n==> %s\n' "$*"
}

fail() {
    printf 'ERROR: %s\n' "$*" >&2

    for container in \
        "$PREFIX-mbin-php" \
        "$PREFIX-mbin-messenger" \
        "$PREFIX-mbin-rabbitmq" \
        "$PREFIX-mbin-redis" \
        "$PREFIX-mbin-db" \
        "$BE_PREFIX-a" \
        "$BE_PREFIX-b" \
        "$BE_PREFIX-db"; do
        if docker inspect "$container" >/dev/null 2>&1; then
            printf '\n--- docker logs --tail 220 %s ---\n' "$container" >&2
            docker logs --tail 220 "$container" >&2 || true
        fi
    done

    exit 1
}

cleanup() {
    if [ "$KEEP_SMOKE" = "1" ]; then
        cat <<EOF

Smoke containers preserved because KEEP_SMOKE=1.
Unfathomably: $BASE_URL
MBin:          $MBIN_URL
Work dir:      $WORK_DIR
EOF
        return
    fi

    docker rm -f -v \
        "$PREFIX-mbin-php" \
        "$PREFIX-mbin-messenger" \
        "$PREFIX-mbin-rabbitmq" \
        "$PREFIX-mbin-redis" \
        "$PREFIX-mbin-db" \
        "$BE_PREFIX-a" \
        "$BE_PREFIX-b" \
        "$BE_PREFIX-db" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    rm -rf "$WORK_DIR" 2>/dev/null || {
        docker run --rm \
            -v "$WORK_DIR:/work" \
            --entrypoint sh \
            "$POSTGRES_IMAGE" \
            -c 'rm -rf /work/* /work/.[!.]* /work/..?*' >/dev/null 2>&1 || true
        rmdir "$WORK_DIR" >/dev/null 2>&1 || true
    }
}

trap cleanup EXIT

urlencode() {
    python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1"
}

urlpath() {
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

json_body() {
    local text="$1"

    TEXT="$text" python3 - <<'PY'
import json
import os

print(json.dumps({
    "body": os.environ["TEXT"],
    "lang": "en",
    "isAdult": False,
}))
PY
}

json_article() {
    local title="$1"
    local body="$2"

    TITLE="$title" BODY="$body" python3 - <<'PY'
import json
import os

print(json.dumps({
    "title": os.environ["TITLE"],
    "body": os.environ["BODY"],
    "tags": [],
    "isOc": False,
    "lang": "en",
    "isAdult": False,
}))
PY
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
    if [ "${url#"$MBIN_URL"}" != "$url" ]; then
        args+=("${MBIN_CURL_ARGS[@]}")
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

    JSON_PAYLOAD="$body" python3 - <<'PY' || {
import json
import os

json.loads(os.environ["JSON_PAYLOAD"])
PY
        printf 'Invalid JSON body for %s %s:\n%s\n' "$method" "$url" "$body" >&2
        rm -f "$tmp"
        fail "Refusing to send invalid JSON"
    }

    local args=(-sS -X "$method" -H "Content-Type: application/json" -o "$tmp" -w "%{http_code}")
    if [ -n "$token" ]; then
        args+=(-H "Authorization: Bearer $token")
    fi
    if [ "${url#"$MBIN_URL"}" != "$url" ]; then
        args+=("${MBIN_CURL_ARGS[@]}")
    fi
    args+=(--data-binary "$body" "$url")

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
    local token="${3:-}"

    local tmp code
    tmp="$(mktemp)"

    local args=(-sS -X "$method" -o "$tmp" -w "%{http_code}")
    if [ -n "$token" ]; then
        args+=(-H "Authorization: Bearer $token")
    fi
    if [ "${url#"$MBIN_URL"}" != "$url" ]; then
        args+=("${MBIN_CURL_ARGS[@]}")
    fi
    args+=("$url")

    code="$(curl "${args[@]}")" || code="000"
    rm -f "$tmp"
    printf '%s\n' "$code"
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
        if [ "${url#"$MBIN_URL"}" != "$url" ]; then
            args+=("${MBIN_CURL_ARGS[@]}")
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
    local probe_container=""

    case "$url" in
        "$MBIN_URL"*) probe_container="$PREFIX-mbin-php" ;;
        "http://127.0.0.1:$A_PORT"*) probe_container="$BE_PREFIX-a" ;;
        "http://127.0.0.1:$B_PORT"*) probe_container="$BE_PREFIX-b" ;;
    esac

    for _ in $(seq 1 180); do
        local args=(--max-time 5 -fsS)
        if [ "${url#"$MBIN_URL"}" != "$url" ]; then
            args+=("${MBIN_CURL_ARGS[@]}")
        fi
        args+=("$url")

        if curl "${args[@]}" >/dev/null 2>&1; then
            return 0
        fi

        if [ -n "$probe_container" ] &&
            [ "$(docker inspect -f '{{.State.Running}}' "$probe_container" 2>/dev/null || echo false)" != "true" ]; then
            docker logs --tail 160 "$probe_container" >&2 || true
            fail "$name exited before its HTTP endpoint became ready at $url"
        fi

        sleep 2
    done

    fail "Timed out waiting for $name at $url"
}

be_token() {
    local username="$1"
    local base_url="${2:-$BASE_URL}"
    local app token client_id client_secret

    app="$(
        http_form POST "$base_url/api/v1/apps" "" 200 \
            "client_name=mbin-smoke" \
            "redirect_uris=urn:ietf:wg:oauth:2.0:oob" \
            "scopes=read write follow push"
    )"
    client_id="$(json_get "$app" client_id)"
    client_secret="$(json_get "$app" client_secret)"

    token="$(
        http_form POST "$base_url/oauth/token" "" 200 \
            "grant_type=password" \
            "username=$username" \
            "password=$PASSWORD" \
            "client_id=$client_id" \
            "client_secret=$client_secret" \
            "scope=read write follow push"
    )"

    json_get "$token" access_token
}

header_location() {
    local headers="$1"

    awk 'tolower($1) == "location:" { sub(/\r$/, ""); print substr($0, index($0, ":") + 2) }' "$headers" | tail -n 1
}

absolute_mbin_url() {
    local location="$1"

    python3 - "$MBIN_URL" "$location" <<'PY'
import sys
from urllib.parse import urljoin

print(urljoin(sys.argv[1], sys.argv[2]))
PY
}

query_param() {
    local url="$1"
    local key="$2"

    python3 - "$url" "$key" <<'PY'
import sys
from urllib.parse import parse_qs, urlparse

values = parse_qs(urlparse(sys.argv[1]).query).get(sys.argv[2], [])
if values:
    print(values[0])
PY
}

html_hidden_value() {
    local html="$1"
    local name="$2"

    HTML_PAYLOAD="$html" python3 - "$name" <<'PY'
import html as html_module
import os
import re
import sys

text = os.environ["HTML_PAYLOAD"]
name = re.escape(sys.argv[1])
patterns = [
    rf'<input[^>]+name=["\']{name}["\'][^>]+value=["\']([^"\']+)["\']',
    rf'<input[^>]+value=["\']([^"\']+)["\'][^>]+name=["\']{name}["\']',
]

for pattern in patterns:
    match = re.search(pattern, text, flags=re.IGNORECASE)
    if match:
        print(html_module.unescape(match.group(1)))
        raise SystemExit(0)

raise SystemExit(1)
PY
}

mbin_oauth_client_body() {
    local scopes="$1"

    OAUTH_SCOPES="$scopes" python3 - <<'PY'
import json
import os

print(json.dumps({
    "name": "unfathomably-mbin-smoke",
    "contactEmail": "admin@mbin-smoke.test",
    "description": "federation smoke client",
    "public": False,
    "redirectUris": ["https://localhost:3001"],
    "grants": ["authorization_code", "refresh_token"],
    "scopes": os.environ["OAUTH_SCOPES"].split(),
}))
PY
}

mbin_auth_query() {
    local client_id="$1"
    local scopes="$2"

    python3 - "$client_id" "$scopes" <<'PY'
import sys
from urllib.parse import urlencode

print(urlencode({
    "response_type": "code",
    "client_id": sys.argv[1],
    "redirect_uri": "https://localhost:3001",
    "scope": sys.argv[2],
    "state": "oauth2state",
}))
PY
}

mbin_token() {
    local scopes client_json client_id client_secret jar headers body login_page csrf code
    local auth_query auth_url location consent_url consent_page consent_csrf auth_code token_json
    local access_token token_receipt

    scopes="read magazine:subscribe post:create post:delete post:vote post_comment:create post_comment:delete post_comment:vote entry:create entry:delete entry:vote entry_comment:create entry_comment:delete entry_comment:vote"
    client_json="$(
        http_json POST "$MBIN_URL/api/client" 201 "$(mbin_oauth_client_body "$scopes")"
    )"
    client_id="$(json_get "$client_json" identifier)"
    client_secret="$(json_get "$client_json" secret)"
    [ -n "$client_id" ] || fail "MBin OAuth client creation did not return an identifier"
    [ -n "$client_secret" ] || fail "MBin OAuth client creation did not return a secret"

    jar="$(mktemp)"
    headers="$(mktemp)"
    body="$(mktemp)"

    login_page="$(curl -fsS "${MBIN_CURL_ARGS[@]}" -c "$jar" -b "$jar" "$MBIN_URL/login")"
    csrf="$(html_hidden_value "$login_page" "_csrf_token")" || fail "Could not read MBin login CSRF token"

    code="$(
        curl -sS -D "$headers" -o /dev/null -w "%{http_code}" \
            "${MBIN_CURL_ARGS[@]}" \
            -c "$jar" -b "$jar" \
            -X POST "$MBIN_URL/login" \
            --data-urlencode "email=$MBIN_USER" \
            --data-urlencode "password=$PASSWORD" \
            --data-urlencode "_csrf_token=$csrf" \
            --data-urlencode "_remember_me=on"
    )" || {
        rm -f "$jar" "$headers" "$body"
        fail "MBin login request failed"
    }
    case "$code" in
        200|302|303) ;;
        *)
            rm -f "$jar" "$headers" "$body"
            fail "MBin login returned HTTP $code"
            ;;
    esac

    auth_query="$(mbin_auth_query "$client_id" "$scopes")"
    auth_url="$MBIN_URL/authorize?$auth_query"
    code="$(
        curl -sS -D "$headers" -o "$body" -w "%{http_code}" \
            "${MBIN_CURL_ARGS[@]}" \
            -c "$jar" -b "$jar" "$auth_url"
    )" || {
        rm -f "$jar" "$headers" "$body"
        fail "MBin authorization request failed"
    }

    case "$code" in
        200)
            # Current MBin renders the consent form directly at /authorize.
            consent_url="$auth_url"
            consent_page="$(cat "$body")"
            ;;
        302|303|307|308)
            # Redirecting releases use both ordinary and method-preserving
            # status codes when moving authorization to the consent route.
            location="$(header_location "$headers")"
            [ -n "$location" ] || {
                rm -f "$jar" "$headers" "$body"
                fail "MBin authorization redirect did not identify a consent page"
            }
            consent_url="$(absolute_mbin_url "$location")"
            consent_page="$(curl -fsS "${MBIN_CURL_ARGS[@]}" -c "$jar" -b "$jar" "$consent_url")"
            ;;
        *)
            rm -f "$jar" "$headers" "$body"
            fail "MBin authorization returned HTTP $code"
            ;;
    esac

    consent_csrf="$(html_hidden_value "$consent_page" "_csrf_token")" || {
        rm -f "$jar" "$headers" "$body"
        fail "Could not read MBin consent CSRF token"
    }

    code="$(
        curl -sS -D "$headers" -o /dev/null -w "%{http_code}" \
            "${MBIN_CURL_ARGS[@]}" \
            -c "$jar" -b "$jar" \
            -X POST "$consent_url" \
            --data-urlencode "_csrf_token=$consent_csrf" \
            --data-urlencode "consent=yes"
    )" || {
        rm -f "$jar" "$headers" "$body"
        fail "MBin consent request failed"
    }
    case "$code" in
        302|303|307|308) ;;
        *)
            rm -f "$jar" "$headers" "$body"
            fail "MBin consent returned HTTP $code"
            ;;
    esac

    location="$(header_location "$headers")"
    [ -n "$location" ] || {
        rm -f "$jar" "$headers" "$body"
        fail "MBin consent did not redirect back to authorization"
    }

    auth_url="$(absolute_mbin_url "$location")"
    code="$(
        curl -sS -D "$headers" -o /dev/null -w "%{http_code}" \
            "${MBIN_CURL_ARGS[@]}" \
            -c "$jar" -b "$jar" "$auth_url"
    )" || {
        rm -f "$jar" "$headers" "$body"
        fail "MBin authorization-code redirect request failed"
    }
    location="$(header_location "$headers")"
    auth_code="$(query_param "$location" code)"
    [ -n "$auth_code" ] || {
        rm -f "$jar" "$headers" "$body"
        fail "MBin authorization flow did not return a code"
    }

    token_json="$(
        http_form POST "$MBIN_URL/token" "" 200 \
            "grant_type=authorization_code" \
            "client_id=$client_id" \
            "client_secret=$client_secret" \
            "code=$auth_code" \
            "redirect_uri=https://localhost:3001"
    )"

    rm -f "$jar" "$headers" "$body"
    access_token="$(json_get "$token_json" access_token)"
    [ -n "$access_token" ] || fail "MBin token response did not contain an access token"

    # A diagnostic continuation must reuse the issued credential, not attempt
    # to recover a client secret from its stored hash or register clients until
    # the peer's rate limit trips. mktemp keeps the receipt owner-only; rename
    # publishes a complete response without exposing it in the test log.
    token_receipt="$(mktemp "$WORK_DIR/mbin-oauth-token.XXXXXX")"
    printf '%s\n' "$token_json" >"$token_receipt"
    mv -f "$token_receipt" "$WORK_DIR/mbin-oauth-token.json"
    printf '%s\n' "$access_token"
}

mbin_get_auth() {
    local path="$1"

    http_form GET "$MBIN_URL$path" "$MBIN_TOKEN" 200
}

mbin_json() {
    local method="$1"
    local path="$2"
    local expected="$3"
    local body

    if [ "$#" -ge 4 ]; then
        body="$4"
    else
        body="{}"
    fi

    http_json "$method" "$MBIN_URL$path" "$expected" "$body" "$MBIN_TOKEN"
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
            100 \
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

    for _ in $(seq 1 100); do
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

sql_escape() {
    printf '%s' "$1" | sed "s/'/''/g"
}

mbin_sql() {
    docker exec "$PREFIX-mbin-db" psql -U mbin -d mbin -Atc "$1"
}

mbin_content_by_ap_id() {
    local ap_id="$1"
    local ap_sql

    ap_sql="$(sql_escape "$ap_id")"
    mbin_sql "
        select 'post:' || id from post where ap_id = '$ap_sql'
        union all
        select 'entry:' || id from entry where ap_id = '$ap_sql'
        limit 1;
    "
}

poll_mbin_content_by_ap_id() {
    local ap_id="$1"
    local message="$2"
    local result

    for _ in $(seq 1 100); do
        result="$(mbin_content_by_ap_id "$ap_id" || true)"
        if [ -n "$result" ]; then
            printf '%s\n' "$result"
            return 0
        fi

        sleep 2
    done

    fail "$message"
}

mbin_comment_by_ap_id() {
    local ap_id="$1"
    local ap_sql

    ap_sql="$(sql_escape "$ap_id")"
    mbin_sql "
        select 'post_comment:' || id from post_comment where ap_id = '$ap_sql'
        union all
        select 'entry_comment:' || id from entry_comment where ap_id = '$ap_sql'
        limit 1;
    "
}

poll_mbin_comment_by_ap_id() {
    local ap_id="$1"
    local message="$2"
    local result

    for _ in $(seq 1 100); do
        result="$(mbin_comment_by_ap_id "$ap_id" || true)"
        if [ -n "$result" ]; then
            printf '%s\n' "$result"
            return 0
        fi

        sleep 2
    done

    fail "$message"
}

mbin_magazine_by_ap_profile() {
    local ap_profile="$1"
    local ap_sql

    ap_sql="$(sql_escape "$ap_profile")"
    mbin_sql "select id || ':' || name from magazine where ap_profile_id = '$ap_sql' or ap_id = '$ap_sql' limit 1;"
}

poll_mbin_magazine_by_ap_profile() {
    local ap_profile="$1"
    local message="$2"
    local result

    for _ in $(seq 1 80); do
        result="$(mbin_magazine_by_ap_profile "$ap_profile" || true)"
        if [ -n "$result" ]; then
            printf '%s\n' "$result"
            return 0
        fi

        sleep 2
    done

    fail "$message"
}

mbin_magazine_subscription_exists() {
    local magazine_id="$1"
    local user_ap_id="$2"
    local user_sql

    user_sql="$(sql_escape "$user_ap_id")"
    mbin_sql "
        select 1
        from magazine_subscription ms
        join \"user\" u on u.id = ms.user_id
        where ms.magazine_id = $magazine_id
          and (u.ap_profile_id = '$user_sql' or u.ap_id = '$user_sql')
        limit 1;
    "
}

poll_mbin_magazine_subscription() {
    local magazine_id="$1"
    local user_ap_id="$2"
    local message="$3"
    local result

    for _ in $(seq 1 90); do
        result="$(mbin_magazine_subscription_exists "$magazine_id" "$user_ap_id" || true)"
        if [ -n "$result" ]; then
            return 0
        fi

        sleep 2
    done

    fail "$message"
}

mbin_content_magazine_name() {
    local type="$1"
    local id="$2"

    if [ "$type" = "post" ]; then
        mbin_sql "select m.name from post p join magazine m on m.id = p.magazine_id where p.id = $id;"
    else
        mbin_sql "select m.name from entry e join magazine m on m.id = e.magazine_id where e.id = $id;"
    fi
}

mbin_local_magazine_ap_id() {
    local json="$1"
    local ap_id

    ap_id="$(json_get "$json" apProfileId || true)"
    if [ -z "$ap_id" ]; then
        ap_id="$(json_get "$json" apId || true)"
    fi
    if [ -z "$ap_id" ]; then
        ap_id="$MBIN_ORIGIN/m/$(urlpath "$MBIN_MAGAZINE_NAME")"
    fi

    printf '%s\n' "$ap_id"
}

mbin_local_post_ap_id() {
    local post_id="$1"

    printf 'https://%s/m/%s/p/%s/-\n' "$MBIN_HOST" "$(urlpath "$MBIN_MAGAZINE_NAME")" "$post_id"
}

mbin_local_entry_ap_id() {
    local entry_id="$1"

    printf 'https://%s/m/%s/t/%s/-\n' "$MBIN_HOST" "$(urlpath "$MBIN_MAGAZINE_NAME")" "$entry_id"
}

mbin_comment_ap_id() {
    local content_type="$1"
    local content_id="$2"
    local comment_id="$3"
    local magazine_name

    magazine_name="$(mbin_content_magazine_name "$content_type" "$content_id")"
    [ -n "$magazine_name" ] || fail "Could not derive MBin magazine route name for $content_type $content_id"

    if [ "$content_type" = "post" ]; then
        printf 'https://%s/m/%s/p/%s/-/reply/%s\n' "$MBIN_HOST" "$(urlpath "$magazine_name")" "$content_id" "$comment_id"
    else
        printf 'https://%s/m/%s/t/%s/-/comment/%s\n' "$MBIN_HOST" "$(urlpath "$magazine_name")" "$content_id" "$comment_id"
    fi
}

mbin_canonical_object_ap_id() {
    local requested_url="$1"
    local document
    local canonical_id

    case "$requested_url" in
        "$MBIN_URL"/*) ;;
        *) fail "Refusing to probe an MBin object URL outside the configured HTTPS origin" ;;
    esac

    document="$(curl -fsS "${MBIN_CURL_ARGS[@]}" \
        -H 'Accept: application/activity+json' \
        "$requested_url")" || fail "Could not fetch MBin ActivityPub object at $requested_url"
    canonical_id="$(json_get "$document" id || true)"

    case "$canonical_id" in
        "$MBIN_URL"/*) printf '%s\n' "$canonical_id" ;;
        *) fail "MBin object at $requested_url returned a non-canonical or off-origin ID" ;;
    esac
}

mbin_content_get() {
    local content_ref="$1"
    local type="${content_ref%%:*}"
    local id="${content_ref#*:}"

    if [ "$type" = "post" ]; then
        mbin_get_auth "/api/post/$id"
    else
        mbin_get_auth "/api/entry/$id"
    fi
}

mbin_content_vote() {
    local content_ref="$1"
    local choice="$2"
    local type="${content_ref%%:*}"
    local id="${content_ref#*:}"

    if [ "$type" = "post" ]; then
        mbin_json PUT "/api/post/$id/vote/$choice" 200 '{}'
    else
        mbin_json PUT "/api/entry/$id/vote/$choice" 200 '{}'
    fi
}

mbin_comment_vote() {
    local comment_ref="$1"
    local choice="$2"
    local type="${comment_ref%%:*}"
    local id="${comment_ref#*:}"

    if [ "$type" = "post_comment" ]; then
        mbin_json PUT "/api/post-comments/$id/vote/$choice" 200 '{}'
    else
        mbin_json PUT "/api/comments/$id/vote/$choice" 200 '{}'
    fi
}

mbin_content_favourite() {
    local content_ref="$1"
    local type="${content_ref%%:*}"
    local id="${content_ref#*:}"

    if [ "$type" = "post" ]; then
        mbin_json PUT "/api/post/$id/favourite" 200 '{}'
    else
        mbin_json PUT "/api/entry/$id/favourite" 200 '{}'
    fi
}

mbin_content_comment() {
    local content_ref="$1"
    local body="$2"
    local type="${content_ref%%:*}"
    local id="${content_ref#*:}"

    if [ "$type" = "post" ]; then
        mbin_json POST "/api/posts/$id/comments" 201 "$(json_body "$body")"
    else
        mbin_json POST "/api/entry/$id/comments" 201 "$(json_body "$body")"
    fi
}

mbin_delete_comment() {
    local comment_ref="$1"
    local type="${comment_ref%%:*}"
    local id="${comment_ref#*:}"

    if [ "$type" = "post_comment" ]; then
        mbin_json DELETE "/api/post-comments/$id" 204 '{}'
    else
        mbin_json DELETE "/api/comments/$id" 204 '{}'
    fi
}

mbin_delete_content() {
    local content_ref="$1"
    local type="${content_ref%%:*}"
    local id="${content_ref#*:}"

    if [ "$type" = "post" ]; then
        mbin_json DELETE "/api/post/$id" 204 '{}'
    else
        mbin_json DELETE "/api/entry/$id" 204 '{}'
    fi
}

poll_mbin_favourites() {
    local post_id="$1"
    local base="$2"
    local op="$3"
    local message="$4"
    local result

    for _ in $(seq 1 90); do
        result="$(mbin_sql "select favourite_count from post where id = $post_id;" || true)"
        if [ -n "$result" ]; then
            if CURRENT_COUNT="$result" BASE_COUNT="$base" OP="$op" python3 - <<'PY'
import os

current = int(os.environ["CURRENT_COUNT"])
base = int(os.environ["BASE_COUNT"])
op = os.environ["OP"]

if op == "gt" and current > base:
    raise SystemExit(0)
if op == "eq" and current == base:
    raise SystemExit(0)

raise SystemExit(1)
PY
            then
                printf '%s\n' "$result"
                return 0
            fi
        fi

        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

poll_mbin_dislikes() {
    local content_type="$1"
    local content_id="$2"
    local expected="$3"
    local message="$4"
    local table result

    case "$content_type" in
        entry|entry_comment|post|post_comment)
            table="$content_type"
            ;;
        *)
            fail "Unsupported MBin content type for dislike assertion: $content_type"
            ;;
    esac

    for _ in $(seq 1 90); do
        result="$(mbin_sql "select coalesce(ap_dislike_count, down_votes) from $table where id = $content_id;" || true)"
        if [ "$result" = "$expected" ]; then
            return 0
        fi

        sleep 2
    done

    fail "$message: expected $expected dislikes, saw ${result:-no row}"
}

poll_mbin_reply_purged() {
    local kind="$1"
    local reply_id="$2"
    local magazine_id="$3"
    local state

    case "$kind" in entry|post) ;; *) fail "Unknown MBin reply parent type: $kind" ;; esac
    [[ "$reply_id" =~ ^[0-9]+$ && "$magazine_id" =~ ^[0-9]+$ ]] ||
        fail "Invalid MBin reply or magazine ID"

    # A later parent Delete can cascade to a reply even when the original
    # reply Delete failed. Require the row and counts to settle before that.
    for _ in $(seq 1 90); do
        state="$(mbin_sql "
            SELECT NOT EXISTS (SELECT FROM ${kind}_comment WHERE id = $reply_id),
                   m.${kind}_comment_count = COALESCE(SUM(p.comment_count), 0)
            FROM magazine m LEFT JOIN $kind p ON p.magazine_id = m.id
            WHERE m.id = $magazine_id
            GROUP BY m.id;")" || fail "Could not check MBin $kind reply purge"

        if [ "$state" = 't|t' ]; then
            return 0
        fi

        sleep 2
    done

    fail "MBin $kind reply $reply_id was not purged with consistent counts (state: $state)"
}

observer_sql() {
    docker exec -i "$BE_PREFIX-db" psql -X -U postgres -d pleroma_smoke_b \
        -At -v ON_ERROR_STOP=1 "$@"
}

cache_observer_status() {
    local uri="$1"
    local result stored_type

    result="$(http_form GET "$OBSERVER_URL/api/v2/search?resolve=true&type=statuses&q=$(urlencode "$uri")" \
        "$BOB_TOKEN" 200)"
    json_assert "$result" "any(item.get('uri') == '$uri' for item in data.get('statuses', []))" \
        "The independent subscriber could not resolve $uri"

    stored_type="$(observer_sql -v "uri=$uri" <<'SQL'
SELECT data->>'type' FROM objects WHERE data->>'id' = :'uri';
SQL
    )"
    case "$stored_type" in
        ""|Tombstone) fail "The independent subscriber did not cache the live object $uri" ;;
    esac
}

poll_mbin_relayed_delete() {
    local uri="$1"
    local outcome

    # Search above primes the live cache. After Delete, read only the
    # observer's database. A refetch could create a Tombstone without a relay.
    for _ in $(seq 1 90); do
        outcome="$(observer_sql -v "uri=$uri" -v "group=$MBIN_MAGAZINE_AP_ID" <<'SQL'
SELECT j.state, COALESCE(o.data->>'type','absent')
FROM oban_jobs j
LEFT JOIN objects o ON o.data->>'id' = :'uri'
WHERE j.worker = 'Pleroma.Workers.ReceiverWorker'
  AND j.args->'params'->>'type' = 'Announce'
  AND j.args->'params'->>'actor' = :'group'
  AND j.args->'params'->'object'->>'type' = 'Delete'
  AND COALESCE(j.args->'params'->'object'->'object'->>'id',
               j.args->'params'->'object'->>'object') = :'uri'
ORDER BY (j.state = 'completed') DESC, j.id DESC
LIMIT 1;
SQL
        )" || fail "Could not read the independent MBin Delete receipt for $uri"

        if [ "$outcome" = 'completed|Tombstone' ]; then
            printf 'MBIN_OBSERVER_DELETE=PASS %s\n' "$uri"
            return 0
        fi
        sleep 2
    done

    fail "Independent MBin Delete relay for $uri did not complete with a Tombstone (state: ${outcome:-no job})"
}

poll_mbin_visibility_deleted() {
    local table="$1"
    local id="$2"
    local message="$3"
    local result

    for _ in $(seq 1 90); do
        result="$(mbin_sql "select visibility from $table where id = $id;" || true)"
        if [ -z "$result" ] || [ "$result" != "visible" ]; then
            return 0
        fi

        sleep 2
    done

    fail "$message: MBin visibility is still ${result:-missing}"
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

ensure_mbin_image() {
    # Digest addressing selects the official peer unchanged. Preload it once;
    # do not silently rebuild a patched peer or pull layers during the lane.
    MBIN_IMAGE_ID="$(docker image inspect "$MBIN_IMAGE" --format '{{.Id}}')" ||
        fail "Preload the pinned official MBIN_IMAGE before running this lane"
    [[ "$MBIN_IMAGE_ID" =~ ^sha256:[a-f0-9]{64}$ ]] ||
        fail "Invalid MBin image config digest"
}

write_mbin_oauth_keys() {
    mkdir -p \
        "$WORK_DIR/mbin-oauth" \
        "$WORK_DIR/mbin-media" \
        "$WORK_DIR/mbin-logs-php" \
        "$WORK_DIR/mbin-logs-messenger" \
        "$WORK_DIR/mbin-data" \
        "$WORK_DIR/mbin-config" \
        "$WORK_DIR/mbin-rabbitmq"

    chmod 777 "$WORK_DIR/mbin-rabbitmq"

    if [ ! -s "$WORK_DIR/mbin-oauth/private.pem" ]; then
        openssl genrsa -aes256 \
            -passout "pass:$OAUTH_PASSPHRASE" \
            -out "$WORK_DIR/mbin-oauth/private.pem" \
            2048 >/dev/null 2>&1
        openssl rsa \
            -passin "pass:$OAUTH_PASSPHRASE" \
            -in "$WORK_DIR/mbin-oauth/private.pem" \
            -pubout \
            -out "$WORK_DIR/mbin-oauth/public.pem" >/dev/null 2>&1
        chmod 644 "$WORK_DIR/mbin-oauth/private.pem" "$WORK_DIR/mbin-oauth/public.pem"
    fi
}

prepare_mbin_rabbitmq_data() {
    docker run --rm \
        -e "RABBITMQ_ERLANG_COOKIE=$RABBITMQ_COOKIE" \
        -v "$WORK_DIR/mbin-rabbitmq:/work" \
        --entrypoint sh \
        "$RABBITMQ_IMAGE" \
        -c 'find /work -mindepth 1 -maxdepth 1 -exec rm -rf {} + && printf "%s\n" "$RABBITMQ_ERLANG_COOKIE" > /work/.erlang.cookie && chown -R 100:101 /work && chmod 700 /work && chmod 400 /work/.erlang.cookie' >/dev/null
}

mbin_env_args() {
    # Command substitution splits environment values at spaces. Preserve each
    # Docker argument with a NUL delimiter and consume it as a Bash array.
    printf '%s\0' \
        -e "APP_ENV=prod" \
        -e "DEFAULT_URI=https://$MBIN_HOST" \
        -e "TRUSTED_PROXIES=${MBIN_TRUSTED_PROXIES:-}" \
        -e "APP_SECRET=mbin-smoke-app-secret" \
        -e "MBIN_USER=0:0" \
        -e "PHP_LOG_LEVEL=error" \
        -e "SERVER_NAME=:80" \
        -e "KBIN_DOMAIN=$MBIN_HOST" \
        -e "KBIN_TITLE=MBinSmoke" \
        -e "KBIN_DEFAULT_LANG=en" \
        -e "KBIN_FEDERATION_ENABLED=true" \
        -e "KBIN_CONTACT_EMAIL=admin@$MBIN_HOST" \
        -e "KBIN_SENDER_EMAIL=noreply@$MBIN_HOST" \
        -e "KBIN_JS_ENABLED=true" \
        -e "KBIN_REGISTRATIONS_ENABLED=true" \
        -e "KBIN_API_ITEMS_PER_PAGE=25" \
        -e "KBIN_STORAGE_URL=$MBIN_ORIGIN/media" \
        -e "KBIN_META_TITLE=MBinSmoke" \
        -e "KBIN_META_DESCRIPTION=Smoke_test_instance" \
        -e "KBIN_META_KEYWORDS=mbin,smoke" \
        -e "KBIN_ADMIN_ONLY_OAUTH_CLIENTS=false" \
        -e "MBIN_NEW_USERS_NEED_APPROVAL=false" \
        -e "KBIN_CAPTCHA_ENABLED=false" \
        -e "KBIN_FEDERATION_PAGE_ENABLED=true" \
        -e "MBIN_MONITORING_ENABLED=false" \
        -e "CORS_ALLOW_ORIGIN=^https?://($MBIN_HOST|127\\.0\\.0\\.1)(:[0-9]+)?$" \
        -e "VALKEY_PASSWORD=$VALKEY_PASSWORD" \
        -e "REDIS_DNS=redis://$VALKEY_PASSWORD@$PREFIX-mbin-redis:6379" \
        -e "POSTGRES_DB=mbin" \
        -e "POSTGRES_USER=mbin" \
        -e "POSTGRES_PASSWORD=$DB_PASSWORD" \
        -e "POSTGRES_VERSION=16" \
        -e "DATABASE_URL=postgresql://mbin:$DB_PASSWORD@$PREFIX-mbin-db:5432/mbin?serverVersion=16&charset=utf8" \
        -e "RABBITMQ_DEFAULT_USER=$RABBITMQ_USER" \
        -e "RABBITMQ_DEFAULT_PASS=$RABBITMQ_PASS" \
        -e "MESSENGER_TRANSPORT_DSN=amqp://$RABBITMQ_USER:$RABBITMQ_PASS@$PREFIX-mbin-rabbitmq:5672/%2f/messages" \
        -e "MAILER_DSN=null://null" \
        -e "MERCURE_URL=http://127.0.0.1/.well-known/mercure" \
        -e "MERCURE_PUBLIC_URL=$MBIN_ORIGIN/.well-known/mercure" \
        -e "MERCURE_EXTRA_DIRECTIVES=protocol_version_compatibility 8" \
        -e "MERCURE_JWT_SECRET=mbin-smoke-mercure-secret-20261030-7f4b3c9d" \
        -e "MERCURE_PUBLISHER_JWT_KEY=mbin-smoke-mercure-secret-20261030-7f4b3c9d" \
        -e "MERCURE_SUBSCRIBER_JWT_KEY=mbin-smoke-mercure-secret-20261030-7f4b3c9d" \
        -e "OAUTH_PRIVATE_KEY=/app/config/oauth2/private.pem" \
        -e "OAUTH_PUBLIC_KEY=/app/config/oauth2/public.pem" \
        -e "OAUTH_PASSPHRASE=$OAUTH_PASSPHRASE" \
        -e "OAUTH_ENCRYPTION_KEY=$OAUTH_ENCRYPTION_KEY"
}

mbin_volume_args() {
    printf '%s\0' \
        -v "$WORK_DIR/mbin-oauth:/app/config/oauth2:ro" \
        -v "$WORK_DIR/mbin-media:/app/public/media" \
        -v "$WORK_DIR/mbin-data:/data" \
        -v "$WORK_DIR/mbin-config:/config"
}

verify_mbin_peer() {
    local role="$1"
    local container="$PREFIX-mbin-$role"
    local inspection

    inspection="$(docker inspect --type container "$container")" ||
        fail "Could not inspect MBin $role"
    # Docker resolves the configured manifest to a content-addressed image
    # config. Bind mounts can still replace shipped code, so check the exact
    # fixture data paths as well as the running image.
    if ! python3 - "$role" "$MBIN_IMAGE_ID" "$WORK_DIR" 3<<<"$inspection" <<'PY'
import json
import os
import sys

role, image_id, work_dir = sys.argv[1:]
with os.fdopen(3) as stream:
    peer, = json.load(stream)

if peer["Image"] != image_id or peer["State"]["Running"] is not True:
    raise SystemExit("MBin " + role + " is not running the inspected image")

bindings = {
    "/app/config/oauth2": ("mbin-oauth", False),
    "/app/public/media": ("mbin-media", True),
    "/data": ("mbin-data", True),
    "/config": ("mbin-config", True),
    "/app/var/log": ("mbin-logs-" + role, True),
}
seen = set()
for mount in peer["Mounts"]:
    target = mount["Destination"]
    if target in seen:
        raise SystemExit("Duplicate MBin mount: " + target)
    seen.add(target)
    # The published image declares its own anonymous runtime volume.
    if target == "/app/var" and mount["Type"] == "volume":
        continue
    if target not in bindings or mount["Type"] != "bind":
        raise SystemExit("Unexpected MBin mount: " + target)
    source, writable = bindings[target]
    if (os.path.realpath(mount["Source"]) != os.path.realpath(os.path.join(work_dir, source))
            or mount["RW"] is not writable):
        raise SystemExit("Invalid MBin fixture bind: " + target)
if not bindings.keys() <= seen:
    raise SystemExit("MBin " + role + " is missing a fixture data bind")
PY
    then
        fail "MBin $role failed stock runtime verification"
    fi
    printf 'MBIN_STOCK_PEER role=%s image=%s config=%s\n' "$role" "$MBIN_IMAGE" "$MBIN_IMAGE_ID"
}


start_mbin() {
    write_mbin_oauth_keys

    local -a mbin_environment mbin_volumes
    mapfile -d '' -t mbin_environment < <(mbin_env_args)
    mapfile -d '' -t mbin_volumes < <(mbin_volume_args)

    docker rm -f -v \
        "$PREFIX-mbin-php" \
        "$PREFIX-mbin-messenger" \
        "$PREFIX-mbin-rabbitmq" \
        "$PREFIX-mbin-redis" \
        "$PREFIX-mbin-db" >/dev/null 2>&1 || true

    prepare_mbin_rabbitmq_data

    docker run -d \
        --name "$PREFIX-mbin-db" \
        --network "$NETWORK" \
        -e POSTGRES_USER=mbin \
        -e POSTGRES_PASSWORD="$DB_PASSWORD" \
        -e POSTGRES_DB=mbin \
        "$POSTGRES_IMAGE" >/dev/null

    for _ in $(seq 1 90); do
        if docker exec "$PREFIX-mbin-db" pg_isready -U mbin >/dev/null 2>&1; then
            break
        fi
        sleep 1
    done

    docker run -d \
        --name "$PREFIX-mbin-redis" \
        --network "$NETWORK" \
        "$REDIS_IMAGE" \
        redis-server --requirepass "$VALKEY_PASSWORD" >/dev/null

    docker run -d \
        --name "$PREFIX-mbin-rabbitmq" \
        --user 100:101 \
        --network "$NETWORK" \
        --network-alias "$PREFIX-mbin-rabbitmq" \
        --hostname "$PREFIX-mbin-rabbitmq" \
        -v "$WORK_DIR/mbin-rabbitmq:/var/lib/rabbitmq" \
        -e RABBITMQ_DEFAULT_USER="$RABBITMQ_USER" \
        -e RABBITMQ_DEFAULT_PASS="$RABBITMQ_PASS" \
        -e RABBITMQ_ERLANG_COOKIE="$RABBITMQ_COOKIE" \
        "$RABBITMQ_IMAGE" >/dev/null

    local rabbitmq_ready=0
    for _ in $(seq 1 120); do
        if docker exec "$PREFIX-mbin-rabbitmq" rabbitmq-diagnostics -q check_port_connectivity >/dev/null 2>&1; then
            rabbitmq_ready=1
            break
        fi
        if [ "$(docker inspect -f '{{.State.Running}}' "$PREFIX-mbin-rabbitmq" 2>/dev/null || echo false)" != "true" ]; then
            docker logs --tail 160 "$PREFIX-mbin-rabbitmq" >&2 || true
            fail "MBin RabbitMQ exited before it became ready"
        fi
        sleep 1
    done
    [ "$rabbitmq_ready" = "1" ] || fail "Timed out waiting for MBin RabbitMQ"

    local publish_args=(-p "127.0.0.1:$MBIN_PORT:80" -p "$SMOKE_BIND_ADDRESS:$MBIN_PORT:80")
    docker run -d \
        --name "$PREFIX-mbin-php" \
        --network "$NETWORK" \
        --network-alias "$MBIN_PROXY_ALIAS" \
        "${publish_args[@]}" \
        -v "$WORK_DIR/mbin-logs-php:/app/var/log" \
        "${mbin_volumes[@]}" \
        "${mbin_environment[@]}" \
        -e "CADDY_GLOBAL_OPTIONS=auto_https off" \
        "$MBIN_IMAGE" >/dev/null
    verify_mbin_peer php
    wait_http "$MBIN_URL/api/info" "MBin"

    # Native idempotent provisioning must precede signup notifications.
    docker exec "$PREFIX-mbin-php" bin/console mbin:push:keys:update --no-interaction >/dev/null

    docker exec "$PREFIX-mbin-php" bin/console mbin:user:create \
        "$MBIN_USER" "$MBIN_EMAIL" "$PASSWORD" --admin >/dev/null
    docker exec "$PREFIX-mbin-php" bin/console mbin:magazine:create \
        "$MBIN_MAGAZINE_NAME" \
        --owner="$MBIN_USER" \
        --title=MBinSmoke \
        --description=Smoke_test_magazine >/dev/null
    docker exec "$PREFIX-mbin-php" bin/console mbin:ap:keys:update >/dev/null

    docker run -d \
        --name "$PREFIX-mbin-messenger" \
        --network "$NETWORK" \
        --health-cmd 'bin/console messenger:stats async --format=json --no-interaction' \
        --health-interval 30s \
        --health-timeout 15s \
        --health-retries 3 \
        -v "$WORK_DIR/mbin-logs-messenger:/app/var/log" \
        "${mbin_volumes[@]}" \
        "${mbin_environment[@]}" \
        "$MBIN_IMAGE" \
        bin/console messenger:consume scheduler_default old async outbox deliver inbox resolve receive --time-limit=3600 --no-interaction >/dev/null
    verify_mbin_peer messenger
}

drain_mbin_queue() {
    # The long-running messenger container owns queue consumption for this smoke
    # test.  A second one-shot consumer can wait past its idle time limit on some
    # MBin builds, so the smoke lets the normal worker drain between polls.
    :
}

run_mbin_queue_until() {
    local attempts="${1:-6}"

    for _ in $(seq 1 "$attempts"); do
        drain_mbin_queue
        sleep 2
    done
}

mbin_import_object() {
    local uri="$1"

    # The ordinary search resolver understands actors as well as objects.
    # The stock CLI import command dispatches an activity, not actor discovery.
    mbin_get_auth "/api/search/v2?onlyAP=true&q=$(urlencode "$uri")" >/dev/null
    run_mbin_queue_until 4
}

ensure_mbin_image

if [ "${SMOKE_SKIP_BACKEND_BOOTSTRAP:-0}" = "1" ]; then
    log "Reusing the already bootstrapped Unfathomably smoke instance A"
    wait_http "$BASE_URL/api/v1/instance" "Unfathomably smoke instance A"
else
    log "Bootstrapping Unfathomably smoke pair"
    KEEP_SMOKE=1 \
    SMOKE_PREFIX="$BE_PREFIX" \
    SMOKE_NETWORK="$NETWORK" \
    SMOKE_A_HOST="$A_HOST" \
    SMOKE_B_HOST="$B_HOST" \
    SMOKE_A_ORIGIN="$A_ORIGIN" \
    SMOKE_B_ORIGIN="$B_ORIGIN" \
    SMOKE_BIND_ADDRESS="$SMOKE_BIND_ADDRESS" \
    SMOKE_PUBLIC_ORIGINS=1 \
    SMOKE_A_PORT="$A_PORT" \
    SMOKE_B_PORT="$B_PORT" \
    SMOKE_IMAGE="$IMAGE" \
    SMOKE_USER_PASSWORD="$PASSWORD" \
    bash "$SCRIPT_DIR/two-instance-federation-smoke.sh" >"$WORK_DIR/backend-bootstrap.log" 2>&1 || {
        cat "$WORK_DIR/backend-bootstrap.log" >&2 || true
        fail "Unfathomably bootstrap smoke failed"
    }
fi
wait_http "$OBSERVER_URL/api/v1/instance" "Unfathomably smoke instance B"

log "Starting MBin"
start_mbin

log "Creating API credentials"
ALICE_TOKEN="$(be_token alice)"
MBIN_TOKEN="$(mbin_token)"
[ -n "$MBIN_TOKEN" ] || fail "MBin OAuth token was empty"

log "Creating local group and reading MBin magazine"
BE_GROUP="$(
    http_form POST "$BASE_URL/api/v1/groups" "$ALICE_TOKEN" 200 \
        "display_name=Unfathomably MBin Smoke" \
        "name=$BE_GROUP_NAME"
)"
BE_GROUP_ID="$(json_get "$BE_GROUP" id)"
BE_GROUP_AP_ID="$(json_get "$BE_GROUP" ap_id)"

MBIN_MAGAZINE="$(mbin_get_auth "/api/magazine/name/$MBIN_MAGAZINE_NAME")"
MBIN_MAGAZINE_ID="$(json_get "$MBIN_MAGAZINE" magazineId)"
MBIN_MAGAZINE_AP_ID="$(mbin_local_magazine_ap_id "$MBIN_MAGAZINE")"

log "Probing the MBin magazine ActivityPub actor"
case "$MBIN_MAGAZINE_AP_ID" in
    "https://$MBIN_HOST/"*) ;;
    *) fail "MBin magazine exposed an unexpected actor URL: $MBIN_MAGAZINE_AP_ID" ;;
esac

MBIN_ACTOR_DOCUMENT="$(
    curl -fsSL "${MBIN_CURL_ARGS[@]}" \
        -H 'Accept: application/activity+json' \
        "$MBIN_MAGAZINE_AP_ID"
)" || fail "MBin magazine actor URI did not return ActivityPub JSON: $MBIN_MAGAZINE_AP_ID"
MBIN_ACTOR_DOCUMENT_ID="$(json_get "$MBIN_ACTOR_DOCUMENT" id || true)"
MBIN_ACTOR_DOCUMENT_TYPE="$(json_get "$MBIN_ACTOR_DOCUMENT" type || true)"
printf 'MBin actor document: requested=%s id=%s type=%s\n' \
    "$MBIN_MAGAZINE_AP_ID" "$MBIN_ACTOR_DOCUMENT_ID" "$MBIN_ACTOR_DOCUMENT_TYPE"
[ "$MBIN_ACTOR_DOCUMENT_TYPE" = "Group" ] || fail "MBin magazine ActivityPub actor was not a Group"
[ "$MBIN_ACTOR_DOCUMENT_ID" = "$MBIN_MAGAZINE_AP_ID" ] ||
    fail "MBin HTTPS actor response ID did not match its canonical URL"

log "Following groups in both directions"
BE_REMOTE_MBIN_GROUP="$(
    http_form GET "$BASE_URL/api/v1/groups/lookup?uri=$(urlencode "$MBIN_MAGAZINE_AP_ID")" \
        "$ALICE_TOKEN" \
        200
)"
BE_REMOTE_MBIN_GROUP_ID="$(json_get "$BE_REMOTE_MBIN_GROUP" id)"
BE_JOIN_MBIN="$(
    http_form POST "$BASE_URL/api/v1/groups/$BE_REMOTE_MBIN_GROUP_ID/join" \
        "$ALICE_TOKEN" \
        200
)"
json_assert "$BE_JOIN_MBIN" 'data.get("member") is True or data.get("requested") is True' \
    "Unfathomably could not follow the MBin magazine"
run_mbin_queue_until
poll_mbin_magazine_subscription \
    "$MBIN_MAGAZINE_ID" \
    "$ALICE_AP_ID" \
    "MBin did not record Unfathomably's follow of the MBin magazine"

# The second backend follows the magazine. It must not follow the author,
# otherwise a direct delivery could also reach this inbox.
BOB_TOKEN="$(be_token bob "$OBSERVER_URL")"
BOB_ACCOUNT="$(http_form GET "$OBSERVER_URL/api/v1/accounts/verify_credentials" "$BOB_TOKEN" 200)"
BOB_AP_ID="$(json_get "$BOB_ACCOUNT" pleroma.ap_id)"
[ "$BOB_AP_ID" = "$B_ORIGIN/users/bob" ] || fail "Unexpected MBin observer actor"
observer_independent="$(observer_sql -v "bob=$BOB_AP_ID" -v "alice=$ALICE_AP_ID" <<'SQL'
SELECT NOT EXISTS (
    SELECT FROM following_relationships r
    JOIN users follower ON follower.id = r.follower_id
    JOIN users author ON author.id = r.following_id
    WHERE follower.ap_id = :'bob' AND author.ap_id = :'alice'
);
SQL
)"
[ "$observer_independent" = t ] || fail "The MBin observer already follows the author"
BOB_GROUP="$(http_form GET "$OBSERVER_URL/api/v1/groups/lookup?uri=$(urlencode "$MBIN_MAGAZINE_AP_ID")" \
    "$BOB_TOKEN" 200)"
BOB_GROUP_ID="$(json_get "$BOB_GROUP" id)"
BOB_JOIN="$(http_form POST "$OBSERVER_URL/api/v1/groups/$BOB_GROUP_ID/join" "$BOB_TOKEN" 200)"
json_assert "$BOB_JOIN" 'data.get("member") is True or data.get("requested") is True' \
    "The observer could not follow the MBin magazine"
poll_mbin_magazine_subscription "$MBIN_MAGAZINE_ID" "$BOB_AP_ID" \
    "MBin did not retain the observer's magazine subscription"

mbin_import_object "$BE_GROUP_AP_ID"
MBIN_REMOTE_BE_MAGAZINE_INFO="$(
    poll_mbin_magazine_by_ap_profile "$BE_GROUP_AP_ID" "MBin resolves the Unfathomably group"
)"
MBIN_REMOTE_BE_MAGAZINE_ID="${MBIN_REMOTE_BE_MAGAZINE_INFO%%:*}"
MBIN_REMOTE_BE_MAGAZINE_NAME="${MBIN_REMOTE_BE_MAGAZINE_INFO#*:}"
MBIN_FOLLOW_BE="$(
    mbin_json PUT "/api/magazine/$MBIN_REMOTE_BE_MAGAZINE_ID/subscribe" 200 '{}'
)"
json_assert "$MBIN_FOLLOW_BE" 'data.get("isUserSubscribed") is True' \
    "MBin could not follow the Unfathomably group"
run_mbin_queue_until

log "Testing MBin post delivery into Unfathomably"
MBIN_TO_BE_TEXT="MBin to Unfathomably post $(basename "$WORK_DIR")"
MBIN_POST="$(
    mbin_json POST "/api/magazine/$MBIN_MAGAZINE_ID/posts" 201 "$(json_body "$MBIN_TO_BE_TEXT")"
)"
MBIN_POST_ID="$(json_get "$MBIN_POST" postId)"
MBIN_POST_AP_ID="$(json_get "$MBIN_POST" apId || true)"
if [ -z "$MBIN_POST_AP_ID" ]; then
    MBIN_POST_AP_ID="$(mbin_local_post_ap_id "$MBIN_POST_ID")"
fi
MBIN_POST_AP_ID="$(mbin_canonical_object_ap_id "$MBIN_POST_AP_ID")"
MBIN_POST_BASE_FAVOURITES="$(json_get "$MBIN_POST" favourites)"
run_mbin_queue_until
BE_VIEW_OF_MBIN_POST_ID="$(resolve_be_status_id "$MBIN_POST_AP_ID" "$ALICE_TOKEN" "Unfathomably resolves MBin group post")"

BE_LIKE_MBIN="$(
    http_form POST "$BASE_URL/api/v1/statuses/$BE_VIEW_OF_MBIN_POST_ID/favourite" "$ALICE_TOKEN" 200
)"
json_assert "$BE_LIKE_MBIN" 'data.get("favourited") is True' "Unfathomably could not like MBin post"
run_mbin_queue_until
poll_mbin_favourites \
    "$MBIN_POST_ID" \
    "$MBIN_POST_BASE_FAVOURITES" \
    gt \
    "MBin sees Unfathomably like on MBin post" >/dev/null

BE_UNLIKE_MBIN="$(
    http_form POST "$BASE_URL/api/v1/statuses/$BE_VIEW_OF_MBIN_POST_ID/unfavourite" "$ALICE_TOKEN" 200
)"
json_assert "$BE_UNLIKE_MBIN" 'data.get("favourited") is False' "Unfathomably could not unlike MBin post"
run_mbin_queue_until
poll_mbin_favourites \
    "$MBIN_POST_ID" \
    "$MBIN_POST_BASE_FAVOURITES" \
    eq \
    "MBin sees Unfathomably unlike on MBin post" >/dev/null

BE_REPLY_TEXT="Unfathomably reply to MBin $(basename "$WORK_DIR")"
BE_REPLY="$(
    http_form POST "$BASE_URL/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$BE_REPLY_TEXT" \
        "in_reply_to_id=$BE_VIEW_OF_MBIN_POST_ID"
)"
BE_REPLY_ID="$(json_get "$BE_REPLY" id)"
BE_REPLY_AP_ID="$(json_get "$BE_REPLY" uri)"
run_mbin_queue_until
MBIN_VIEW_OF_BE_REPLY="$(
    poll_mbin_comment_by_ap_id "$BE_REPLY_AP_ID" "MBin receives Unfathomably reply under MBin post"
)"
MBIN_VIEW_OF_BE_REPLY_TYPE="${MBIN_VIEW_OF_BE_REPLY%%:*}"
MBIN_VIEW_OF_BE_REPLY_ID="${MBIN_VIEW_OF_BE_REPLY#*:}"

cache_observer_status "$BE_REPLY_AP_ID"
http_form DELETE "$BASE_URL/api/v1/statuses/$BE_REPLY_ID" "$ALICE_TOKEN" 200 >/dev/null
run_mbin_queue_until
[ "$MBIN_VIEW_OF_BE_REPLY_TYPE" = post_comment ] ||
    fail "MBin imported a post reply as $MBIN_VIEW_OF_BE_REPLY_TYPE, not post_comment"
poll_mbin_reply_purged post "$MBIN_VIEW_OF_BE_REPLY_ID" "$MBIN_MAGAZINE_ID"
poll_mbin_relayed_delete "$BE_REPLY_AP_ID"

log "Testing Unfathomably post delivery into MBin"
BE_TO_MBIN_TEXT="Unfathomably to MBin post $(basename "$WORK_DIR")"
BE_TO_MBIN_POST="$(
    http_form POST "$BASE_URL/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$BE_TO_MBIN_TEXT" \
        "group_id=$BE_REMOTE_MBIN_GROUP_ID"
)"
BE_TO_MBIN_POST_ID="$(json_get "$BE_TO_MBIN_POST" id)"
BE_TO_MBIN_POST_AP_ID="$(json_get "$BE_TO_MBIN_POST" uri)"
run_mbin_queue_until
MBIN_VIEW_OF_BE_POST="$(
    poll_mbin_content_by_ap_id "$BE_TO_MBIN_POST_AP_ID" "MBin receives Unfathomably group post"
)"
MBIN_VIEW_OF_BE_POST_TYPE="${MBIN_VIEW_OF_BE_POST%%:*}"
MBIN_VIEW_OF_BE_POST_ID="${MBIN_VIEW_OF_BE_POST#*:}"

MBIN_COMMENT_TEXT="MBin reply to Unfathomably $(basename "$WORK_DIR")"
MBIN_COMMENT="$(
    mbin_content_comment "$MBIN_VIEW_OF_BE_POST" "$MBIN_COMMENT_TEXT"
)"
if [ "$MBIN_VIEW_OF_BE_POST_TYPE" = "post" ]; then
    MBIN_COMMENT_ID="$(json_get "$MBIN_COMMENT" commentId)"
else
    MBIN_COMMENT_ID="$(json_get "$MBIN_COMMENT" commentId)"
fi
MBIN_COMMENT_AP_ID="$(json_get "$MBIN_COMMENT" apId || true)"
if [ -z "$MBIN_COMMENT_AP_ID" ]; then
    MBIN_COMMENT_AP_ID="$(
        mbin_comment_ap_id "$MBIN_VIEW_OF_BE_POST_TYPE" "$MBIN_VIEW_OF_BE_POST_ID" "$MBIN_COMMENT_ID"
    )"
fi
MBIN_COMMENT_AP_ID="$(mbin_canonical_object_ap_id "$MBIN_COMMENT_AP_ID")"
run_mbin_queue_until
BE_VIEW_OF_MBIN_COMMENT_ID="$(
    resolve_be_context_status_id \
        "$BE_TO_MBIN_POST_ID" \
        "$MBIN_COMMENT_AP_ID" \
        "$ALICE_TOKEN" \
        "Unfathomably receives MBin reply under Unfathomably post"
)"
poll_json_assert GET \
    "$BASE_URL/api/v1/statuses/$BE_TO_MBIN_POST_ID/context" \
    "$ALICE_TOKEN" \
    200 \
    "'$MBIN_COMMENT_TEXT' in str(data)" \
    "Unfathomably sees MBin comment under Unfathomably post" \
    90 \
    2 >/dev/null

if [ "$MBIN_VIEW_OF_BE_POST_TYPE" = "post" ]; then
    MBIN_COMMENT_REF="post_comment:$MBIN_COMMENT_ID"
else
    MBIN_COMMENT_REF="entry_comment:$MBIN_COMMENT_ID"
fi
mbin_delete_comment "$MBIN_COMMENT_REF" >/dev/null
run_mbin_queue_until
poll_http_status GET \
    "$BASE_URL/api/v1/statuses/$BE_VIEW_OF_MBIN_COMMENT_ID" \
    "$ALICE_TOKEN" \
    404 \
    "Unfathomably sees MBin deleted reply" \
    90 \
    2

MBIN_LIKE_BE="$(
    mbin_content_favourite "$MBIN_VIEW_OF_BE_POST"
)"
json_assert "$MBIN_LIKE_BE" 'data.get("isFavourited") is True' \
    "MBin could not like Unfathomably post"
run_mbin_queue_until
poll_json_assert GET \
    "$BASE_URL/api/v1/statuses/$BE_TO_MBIN_POST_ID" \
    "$ALICE_TOKEN" \
    200 \
    'int(data.get("favourites_count") or 0) >= 1' \
    "Unfathomably sees MBin like on Unfathomably post" \
    90 \
    2 >/dev/null

MBIN_UNLIKE_BE="$(
    mbin_content_favourite "$MBIN_VIEW_OF_BE_POST"
)"
json_assert "$MBIN_UNLIKE_BE" 'data.get("isFavourited") is False' \
    "MBin could not unlike Unfathomably post"
run_mbin_queue_until
poll_be_object_unliked \
    "$BE_TO_MBIN_POST_AP_ID" \
    "$MBIN_ACTOR_AP_ID" \
    "Unfathomably sees MBin unlike on Unfathomably post"

log "Testing MBin article-comment downvotes in supported directions"
MBIN_DISLIKE_ARTICLE_TITLE="MBin dislike article $(basename "$WORK_DIR")"
MBIN_DISLIKE_ARTICLE_BODY="MBin article for native Dislike coverage $(basename "$WORK_DIR")"
MBIN_DISLIKE_ARTICLE="$(
    mbin_json POST "/api/magazine/$MBIN_MAGAZINE_ID/article" 201 \
        "$(json_article "$MBIN_DISLIKE_ARTICLE_TITLE" "$MBIN_DISLIKE_ARTICLE_BODY")"
)"
MBIN_DISLIKE_ARTICLE_ID="$(json_get "$MBIN_DISLIKE_ARTICLE" entryId)"
MBIN_DISLIKE_ARTICLE_AP_ID="$(json_get "$MBIN_DISLIKE_ARTICLE" apId || true)"
if [ -z "$MBIN_DISLIKE_ARTICLE_AP_ID" ]; then
    MBIN_DISLIKE_ARTICLE_AP_ID="$(mbin_local_entry_ap_id "$MBIN_DISLIKE_ARTICLE_ID")"
fi
MBIN_DISLIKE_ARTICLE_AP_ID="$(mbin_canonical_object_ap_id "$MBIN_DISLIKE_ARTICLE_AP_ID")"
run_mbin_queue_until
BE_VIEW_OF_MBIN_DISLIKE_ARTICLE_ID="$(
    resolve_be_status_id \
        "$MBIN_DISLIKE_ARTICLE_AP_ID" \
        "$ALICE_TOKEN" \
        "Unfathomably resolves MBin article for dislike coverage"
)"

BE_DISLIKE_REPLY_TEXT="Unfathomably article reply for MBin downvote $(basename "$WORK_DIR")"
BE_DISLIKE_REPLY="$(
    http_form POST "$BASE_URL/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$BE_DISLIKE_REPLY_TEXT" \
        "in_reply_to_id=$BE_VIEW_OF_MBIN_DISLIKE_ARTICLE_ID"
)"
BE_DISLIKE_REPLY_ID="$(json_get "$BE_DISLIKE_REPLY" id)"
BE_DISLIKE_REPLY_AP_ID="$(json_get "$BE_DISLIKE_REPLY" uri)"
run_mbin_queue_until
MBIN_VIEW_OF_BE_DISLIKE_REPLY="$(
    poll_mbin_comment_by_ap_id \
        "$BE_DISLIKE_REPLY_AP_ID" \
        "MBin receives Unfathomably reply under MBin article"
)"
if [ "${MBIN_VIEW_OF_BE_DISLIKE_REPLY%%:*}" != "entry_comment" ]; then
    fail "MBin imported an article reply as ${MBIN_VIEW_OF_BE_DISLIKE_REPLY%%:*}, not entry_comment"
fi

MBIN_DISLIKE_BE_REPLY="$(mbin_comment_vote "$MBIN_VIEW_OF_BE_DISLIKE_REPLY" -1)"
json_assert "$MBIN_DISLIKE_BE_REPLY" 'data.get("userVote") == -1 and int(data.get("dv") or 0) >= 1' \
    "MBin could not downvote Unfathomably article reply"
# Stock MBin records this vote but does not enqueue an outbound Dislike.  Its
# vote subscriber only asks FavouriteManager to remove an existing favourite,
# so a fresh downvote has no ActivityPub delivery path to wait for here.
run_mbin_queue_until
BE_VIEW_AFTER_MBIN_DOWNVOTE="$(
    http_form GET \
        "$BASE_URL/api/v1/statuses/$BE_DISLIKE_REPLY_ID" \
        "$ALICE_TOKEN" \
        200
)"
json_assert "$BE_VIEW_AFTER_MBIN_DOWNVOTE" 'int(data.get("dislikes_count") or 0) == 0' \
    "Stock MBin unexpectedly federated its local article-comment downvote"

MBIN_UNDISLIKE_BE_REPLY="$(mbin_comment_vote "$MBIN_VIEW_OF_BE_DISLIKE_REPLY" 0)"
json_assert "$MBIN_UNDISLIKE_BE_REPLY" 'data.get("userVote") == 0 and int(data.get("dv") or 0) == 0' \
    "MBin could not remove downvote from Unfathomably article reply"

MBIN_DISLIKE_COMMENT_TEXT="MBin article comment for Unfathomably dislike $(basename "$WORK_DIR")"
MBIN_DISLIKE_COMMENT="$(
    mbin_content_comment "entry:$MBIN_DISLIKE_ARTICLE_ID" "$MBIN_DISLIKE_COMMENT_TEXT"
)"
MBIN_DISLIKE_COMMENT_ID="$(json_get "$MBIN_DISLIKE_COMMENT" commentId)"
MBIN_DISLIKE_COMMENT_AP_ID="$(json_get "$MBIN_DISLIKE_COMMENT" apId || true)"
if [ -z "$MBIN_DISLIKE_COMMENT_AP_ID" ]; then
    MBIN_DISLIKE_COMMENT_AP_ID="$(
        mbin_comment_ap_id entry "$MBIN_DISLIKE_ARTICLE_ID" "$MBIN_DISLIKE_COMMENT_ID"
    )"
fi
MBIN_DISLIKE_COMMENT_AP_ID="$(mbin_canonical_object_ap_id "$MBIN_DISLIKE_COMMENT_AP_ID")"
run_mbin_queue_until
BE_VIEW_OF_MBIN_DISLIKE_COMMENT_ID="$(
    resolve_be_context_status_id \
        "$BE_VIEW_OF_MBIN_DISLIKE_ARTICLE_ID" \
        "$MBIN_DISLIKE_COMMENT_AP_ID" \
        "$ALICE_TOKEN" \
        "Unfathomably receives MBin article comment for dislike coverage"
)"

BE_DISLIKE_MBIN_COMMENT="$(
    http_form POST \
        "$BASE_URL/api/friendica/statuses/$BE_VIEW_OF_MBIN_DISLIKE_COMMENT_ID/dislike" \
        "$ALICE_TOKEN" \
        200
)"
json_assert "$BE_DISLIKE_MBIN_COMMENT" 'data.get("disliked") is True and int(data.get("dislikes_count") or 0) >= 1' \
    "Unfathomably could not dislike MBin article comment"
run_mbin_queue_until
poll_mbin_dislikes entry_comment "$MBIN_DISLIKE_COMMENT_ID" 1 \
    "MBin sees Unfathomably dislike on MBin article comment"

BE_UNDISLIKE_MBIN_COMMENT="$(
    http_form POST \
        "$BASE_URL/api/friendica/statuses/$BE_VIEW_OF_MBIN_DISLIKE_COMMENT_ID/undislike" \
        "$ALICE_TOKEN" \
        200
)"
json_assert "$BE_UNDISLIKE_MBIN_COMMENT" 'data.get("disliked") is False and int(data.get("dislikes_count") or 0) == 0' \
    "Unfathomably could not remove dislike from MBin article comment"
run_mbin_queue_until
poll_mbin_dislikes entry_comment "$MBIN_DISLIKE_COMMENT_ID" 0 \
    "MBin sees Unfathomably remove dislike from MBin article comment"

mbin_delete_comment "entry_comment:$MBIN_DISLIKE_COMMENT_ID" >/dev/null
cache_observer_status "$BE_DISLIKE_REPLY_AP_ID"
http_form DELETE "$BASE_URL/api/v1/statuses/$BE_DISLIKE_REPLY_ID" "$ALICE_TOKEN" 200 >/dev/null
run_mbin_queue_until
poll_mbin_reply_purged entry "${MBIN_VIEW_OF_BE_DISLIKE_REPLY#*:}" "$MBIN_MAGAZINE_ID"
poll_mbin_relayed_delete "$BE_DISLIKE_REPLY_AP_ID"
mbin_json DELETE "/api/entry/$MBIN_DISLIKE_ARTICLE_ID" 204 '{}' >/dev/null
run_mbin_queue_until

log "Deleting posts and unfollowing groups"
mbin_json DELETE "/api/post/$MBIN_POST_ID" 204 '{}' >/dev/null
run_mbin_queue_until
poll_http_status GET \
    "$BASE_URL/api/v1/statuses/$BE_VIEW_OF_MBIN_POST_ID" \
    "$ALICE_TOKEN" \
    404 \
    "Unfathomably sees deleted MBin post" \
    90 \
    2

cache_observer_status "$BE_TO_MBIN_POST_AP_ID"
http_form DELETE "$BASE_URL/api/v1/statuses/$BE_TO_MBIN_POST_ID" "$ALICE_TOKEN" 200 >/dev/null
run_mbin_queue_until
if [ "$MBIN_VIEW_OF_BE_POST_TYPE" = "post" ]; then
    poll_mbin_visibility_deleted post "$MBIN_VIEW_OF_BE_POST_ID" \
        "MBin sees deleted Unfathomably post"
else
    poll_mbin_visibility_deleted entry "$MBIN_VIEW_OF_BE_POST_ID" \
        "MBin sees deleted Unfathomably post"
fi

poll_mbin_relayed_delete "$BE_TO_MBIN_POST_AP_ID"

BE_LEAVE_MBIN="$(
    http_form POST "$BASE_URL/api/v1/groups/$BE_REMOTE_MBIN_GROUP_ID/leave" "$ALICE_TOKEN" 200
)"
json_assert "$BE_LEAVE_MBIN" 'data.get("member") is False and data.get("requested") is False' \
    "Unfathomably could not unfollow MBin magazine"
run_mbin_queue_until

MBIN_UNFOLLOW_BE="$(
    mbin_json PUT "/api/magazine/$MBIN_REMOTE_BE_MAGAZINE_ID/unsubscribe" 200 '{}'
)"
json_assert "$MBIN_UNFOLLOW_BE" 'data.get("isUserSubscribed") is False' \
    "MBin could not unfollow Unfathomably group"

BOB_LEAVE="$(http_form POST "$OBSERVER_URL/api/v1/groups/$BOB_GROUP_ID/leave" "$BOB_TOKEN" 200)"
json_assert "$BOB_LEAVE" 'data.get("member") is False and data.get("requested") is False' \
    "The observer could not unfollow the MBin magazine"

log "Checking logs for obvious crashes"
for container in "$PREFIX-mbin-php" "$PREFIX-mbin-messenger" "$BE_PREFIX-a" "$BE_PREFIX-b"; do
    if docker logs "$container" 2>&1 |
        grep -E "HTTP 500|status=500|Internal Server Error|Uncaught|Fatal error|CRITICAL|Traceback \\(most recent call last\\)|GenServer terminating|FunctionClauseError|UndefinedFunctionError|Protocol\\.UndefinedError" >/dev/null; then
        docker logs --tail 280 "$container" >&2
        fail "$container logged errors during MBin smoke run"
    fi
done

cat <<EOF

Unfathomably/MBin federation smoke test passed.

Covered:
  * supported: clean MBin Docker boot with PostgreSQL, Redis, RabbitMQ, and messenger
  * supported: Unfathomably follow of an MBin magazine
  * supported: MBin follow of an Unfathomably group
  * supported: MBin-to-Unfathomably group post, like, unlike, reply, reply Delete
  * supported: Unfathomably-to-MBin group post, like, unlike, reply, reply Delete
  * supported: Unfathomably Dislike and Undo Dislike on an MBin article comment
  * not_supported: stock MBin records local article-comment downvotes but does not federate Dislike or Undo Dislike to the remote author
  * supported: post deletion propagation both directions
  * supported: independent magazine subscriber applied MBin relays for article reply, post reply and top-level post Deletes
  * supported: group unfollow both directions
  * supported: basic log scan for 500/crash output

Run with KEEP_SMOKE=1 to leave both servers available for manual browser/API work.
EOF

# end of unfathomably-mbin-smoke.sh
