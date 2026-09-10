#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-hollo-smoke.sh
#
# Purpose:
#
#   Run a stock Hollo peer through the established account-federation smoke
#   harness. Hollo exercises the modern Fedify protocol stack while exposing
#   Mastodon-compatible client operations for deterministic automation.
#
# Responsibilities:
#
#   * start the official Hollo image with isolated PostgreSQL and file storage
#   * complete Hollo's supported first-run, account, and OAuth workflows
#   * reuse the bidirectional follow, post, reply, reaction, delete, unfollow,
#     and Group actor checks from the account-federation harness
#
# This file intentionally does NOT contain:
#
#   * a copied account-federation assertion matrix
#   * production Hollo storage or reverse-proxy configuration
#   * changes to Hollo or Fedify source code
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAMILY_HARNESS="$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"

if [ ! -f "$FAMILY_HARNESS" ]; then
    printf 'Required account-federation harness not found: %s\n' "$FAMILY_HARNESS" >&2
    exit 1
fi

export SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-hollo-smoke}"
export BE_HOST="${BE_HOST:-unfathomably-hollo.test}"
export BE_PORT="${BE_PORT:-5121}"
export BE_DB_NAME="${BE_DB_NAME:-unfathomably_hollo_smoke_be}"
export GTS_HOST="${GTS_HOST:-hollo-ref.test}"
export GTS_PORT="${GTS_PORT:-5122}"
export GTS_APP_PORT="${GTS_APP_PORT:-3000}"
export GTS_LABEL="${GTS_LABEL:-Hollo}"
export GTS_USERNAME="${GTS_USERNAME:-hollo}"
export GTS_GROUP_NAME="${GTS_GROUP_NAME:-unfathomably_hollo_smoke}"
export GTS_IMAGE="${HOLLO_IMAGE:-ghcr.io/fedify-dev/hollo:latest}"
export POSTGRES_IMAGE="${POSTGRES_IMAGE:-postgres:17-alpine}"
export GTS_HEALTH_PATH="${GTS_HEALTH_PATH:-/nodeinfo/2.1}"
export GTS_LOOKUP_BE_BY_ACTOR_URL="${GTS_LOOKUP_BE_BY_ACTOR_URL:-1}"

# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$FAMILY_HARNESS"

HOLLO_DB_NAME="${HOLLO_DB_NAME:-hollo_smoke}"
HOLLO_EMAIL="${HOLLO_EMAIL:-hollo-smoke@example.test}"
HOLLO_COOKIE_JAR="$WORK_DIR/hollo-cookies.txt"

start_gotosocial() {
    docker volume create "$GTS_VOLUME" >/dev/null

    # Reuse the isolated PostgreSQL server already owned by this smoke run.
    # A separate database keeps Hollo migrations away from Unfathomably's
    # schema without adding another service container to the matrix.
    docker exec "$BE_DB_CONTAINER" \
        psql -U postgres -v ON_ERROR_STOP=1 \
        -c "CREATE DATABASE $HOLLO_DB_NAME" >/dev/null

    docker run --rm \
        --entrypoint mkdir \
        -v "$GTS_VOLUME:/var/lib/hollo" \
        "$GTS_IMAGE" \
        -p /var/lib/hollo/storage >/dev/null

    docker run -d \
        --name "$GTS_CONTAINER" \
        --hostname "$GTS_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$GTS_APP_HOST" \
        -e DATABASE_URL="postgresql://postgres:$BE_DB_PASSWORD@$BE_DB_CONTAINER:5432/$HOLLO_DB_NAME" \
        -e SECRET_KEY="unfathomably-hollo-smoke-secret-key-0123456789abcdef0123456789abcdef" \
        -e BEHIND_PROXY=true \
        -e ALLOW_PRIVATE_ADDRESS=true \
        -e LOG_LEVEL=info \
        -e BIND=0.0.0.0 \
        -e PORT="$GTS_APP_PORT" \
        -e DRIVE_DISK=fs \
        -e FS_STORAGE_PATH=/var/lib/hollo/storage \
        -e STORAGE_URL_BASE="$GTS_FORWARDED_PROTO://$GTS_HOST/" \
        -e REMOTE_ACTOR_FETCH_POSTS=10 \
        -v "$GTS_VOLUME:/var/lib/hollo" \
        "$GTS_IMAGE" >/dev/null
}

create_gts_user() {
    local username="$1"
    local email="$2"
    local origin="$GTS_FORWARDED_PROTO://$GTS_HOST"
    local status

    status="$(curl -sS -o /dev/null -w '%{http_code}' \
        -c "$HOLLO_COOKIE_JAR" \
        -H "Origin: $origin" \
        --data-urlencode "email=$email" \
        --data-urlencode "password=$PASSWORD" \
        --data-urlencode "password_confirm=$PASSWORD" \
        "$GTS_BASE/setup")"
    case "$status" in
        302|303) ;;
        *) fail "Hollo first-run setup returned HTTP $status" ;;
    esac

    status="$(curl -sS -o /dev/null -w '%{http_code}' \
        -b "$HOLLO_COOKIE_JAR" \
        -c "$HOLLO_COOKIE_JAR" \
        -H "Origin: $origin" \
        --data-urlencode "email=$email" \
        --data-urlencode "password=$PASSWORD" \
        --data-urlencode "next=/accounts" \
        "$GTS_BASE/login")"
    case "$status" in
        302|303) ;;
        *) fail "Hollo login returned HTTP $status" ;;
    esac

    status="$(curl -sS -o /dev/null -w '%{http_code}' \
        -b "$HOLLO_COOKIE_JAR" \
        -H "Origin: $origin" \
        -F "username=$username" \
        -F "name=Hollo Smoke" \
        -F "bio=Disposable stock Hollo federation peer." \
        -F "discoverable=on" \
        -F "language=en" \
        -F "visibility=public" \
        -F "themeColor=red" \
        "$GTS_BASE/accounts")"
    case "$status" in
        200|302|303) ;;
        *) fail "Hollo account creation returned HTTP $status" ;;
    esac
}

create_gts_token() {
    local username="$1"
    local email="$2"

    python3 - "$GTS_BASE" "$GTS_HOST" "$username" "$email" "$PASSWORD" <<'PY'
import html
import json
import re
import sys
import urllib.parse
import urllib.request

base, host, username, email, password = sys.argv[1:]
origin = "http://" + host
redirect_uri = "urn:ietf:wg:oauth:2.0:oob"
scope = "read write follow"
opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor())


def request(url, fields=None, *, accept="text/html,application/json"):
    data = None
    headers = {"Accept": accept}
    if fields is not None:
        data = urllib.parse.urlencode(fields).encode()
        headers["Content-Type"] = "application/x-www-form-urlencoded"
        headers["Origin"] = origin
    return urllib.request.Request(url, data=data, headers=headers)


def open_text(req):
    with opener.open(req, timeout=45) as response:
        return response.read().decode(errors="replace")


def input_value(document, name):
    for tag in re.findall(r"<input\b[^>]*>", document, flags=re.I):
        if re.search(rf'\bname=["\']{re.escape(name)}["\']', tag, flags=re.I):
            match = re.search(r'\bvalue=["\']([^"\']*)["\']', tag, flags=re.I)
            if match:
                return html.unescape(match.group(1))
    raise RuntimeError(f"Hollo OAuth form omitted {name}")


application = json.loads(
    open_text(
        request(
            base + "/api/v1/apps",
            {
                "client_name": "unfathomably-hollo-smoke-" + username,
                "redirect_uris": redirect_uri,
                "scopes": scope,
            },
            accept="application/json",
        )
    )
)

open_text(
    request(
        base + "/login",
        {"email": email, "password": password, "next": "/"},
    )
)

query = urllib.parse.urlencode(
    {
        "response_type": "code",
        "client_id": application["client_id"],
        "redirect_uri": redirect_uri,
        "scope": scope,
    }
)
authorization = open_text(request(base + "/oauth/authorize?" + query))
account_id = input_value(authorization, "account_id")
application_id = input_value(authorization, "application_id")

code_page = open_text(
    request(
        base + "/oauth/authorize",
        {
            "account_id": account_id,
            "application_id": application_id,
            "redirect_uri": redirect_uri,
            "scopes": scope,
            "decision": "allow",
        },
    )
)
code_match = re.search(r"<code\b[^>]*>([^<]+)</code>", code_page, flags=re.I)
if not code_match:
    raise RuntimeError("Hollo OAuth approval did not return an authorization code")
code = html.unescape(code_match.group(1)).strip()

token = json.loads(
    open_text(
        request(
            base + "/oauth/token",
            {
                "grant_type": "authorization_code",
                "redirect_uri": redirect_uri,
                "code": code,
                "client_id": application["client_id"],
                "client_secret": application["client_secret"],
            },
            accept="application/json",
        )
    )
)
print(token["access_token"])
PY
}

run_account_peer_smoke

# end of build_scripts/unfathomably-hollo-smoke.sh
