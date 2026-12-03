#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-microblogpub-smoke.sh
#
# Purpose:
#
#   Run the stock microblog.pub single-user server against Unfathomably over
#   the verified-HTTPS federation layout used by the peer matrix.
#
# Responsibilities:
#
#   * build the final upstream microblog.pub revision without source patches
#   * initialize its documented SQLite data layout and authenticated admin UI
#   * exercise posts, replies, media, reactions, boosts, edits, deletes, polls,
#     Person follows, Group follows, and their supported Undo operations
#   * report stock limitations separately from Unfathomably defects
#
# This file intentionally does NOT contain:
#
#   * production microblog.pub configuration
#   * direct writes to either peer's database
#   * claims that the dormant peer implements newer Mastodon client APIs
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAMILY_HARNESS="$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"

if [ ! -f "$FAMILY_HARNESS" ]; then
    printf 'Required account-federation harness not found: %s\n' "$FAMILY_HARNESS" >&2
    exit 1
fi

export SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-microblogpub-smoke}"
export BE_HOST="${BE_HOST:-unfathomably-microblogpub.test}"
export BE_PORT="${BE_PORT:-5031}"
export BE_DB_NAME="${BE_DB_NAME:-unfathomably_microblogpub_smoke_be}"
export GTS_HOST="${GTS_HOST:-microblog-ref.test}"
export GTS_PORT="${GTS_PORT:-5032}"
export GTS_APP_PORT="${GTS_APP_PORT:-8000}"
export GTS_LABEL=microblog.pub
export GTS_USERNAME="${MICROBLOGPUB_USERNAME:-micro}"
export GTS_IMAGE="${MICROBLOGPUB_IMAGE:-unfathomably-peer/microblogpub:source-9c8693e}"
export SMOKE_TLS=1
export BE_FEDERATION_SCHEME=https
export BE_FEDERATION_PORT=443
export GTS_FORWARDED_PROTO=https

# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$FAMILY_HARNESS"

MICROBLOGPUB_GIT_URL="${MICROBLOGPUB_GIT_URL:-https://git.sr.ht/~tsileo/microblog.pub}"
MICROBLOGPUB_GIT_REF="${MICROBLOGPUB_GIT_REF:-9c8693ea555d6363c8e56798df640489fa6b4f44}"
MICROBLOGPUB_DATA="$WORK_DIR/microblogpub-data"
MICROBLOGPUB_SOURCE="$WORK_DIR/microblogpub-source"
MICROBLOGPUB_COOKIE_JAR="$WORK_DIR/microblogpub.cookies"
MICROBLOGPUB_DATABASE="$MICROBLOGPUB_DATA/microblogpub.db"
MICROBLOGPUB_PASSWORD="${MICROBLOGPUB_PASSWORD:-toto}"
MICROBLOGPUB_PASSWORD_HASH='$2b$12$OwCyZM33uXQUVrChgER.h.qgFJ4fBp6tdFwArR3Lm1LV8NgMvIxVa'
MICROBLOGPUB_ACTOR="https://$GTS_HOST"

require_command git
require_command openssl
require_command python3

ensure_microblogpub_image() {
    local dockerfile

    if [ ! -d "$MICROBLOGPUB_SOURCE/.git" ]; then
        git clone "$MICROBLOGPUB_GIT_URL" "$MICROBLOGPUB_SOURCE"
        git -C "$MICROBLOGPUB_SOURCE" checkout --detach "$MICROBLOGPUB_GIT_REF"
    fi

    if docker image inspect "$GTS_IMAGE" >/dev/null 2>&1; then
        return 0
    fi

    log "Building stock microblog.pub revision $MICROBLOGPUB_GIT_REF"
    dockerfile="$MICROBLOGPUB_SOURCE/Dockerfile.smoke"

    # Poetry 2 installs the current package by default.  The 2023 Dockerfile
    # installs dependencies before copying app/, so a current builder cannot
    # find the package at that layer.  --no-root preserves the committed lock
    # and all peer source while restoring the Dockerfile's original intent.
    sed 's/poetry install --only main/poetry install --only main --no-root/' \
        "$MICROBLOGPUB_SOURCE/Dockerfile" >"$dockerfile"

    if cmp -s "$dockerfile" "$MICROBLOGPUB_SOURCE/Dockerfile"; then
        fail "microblog.pub Dockerfile no longer contains the expected Poetry install command"
    fi

    docker build -t "$GTS_IMAGE" -f "$dockerfile" "$MICROBLOGPUB_SOURCE"
}

write_microblogpub_data() {
    ensure_microblogpub_image
    mkdir -p \
        "$MICROBLOGPUB_DATA/custom_emoji" \
        "$MICROBLOGPUB_DATA/uploads"

    cp "$MICROBLOGPUB_SOURCE/data/_theme.scss" \
        "$MICROBLOGPUB_DATA/_theme.scss"

    # Requests and pyld both honor these bundle variables.  Append the smoke
    # CA to the peer image's normal public roots instead of replacing them:
    # Linked Data signature generation legitimately dereferences standard
    # contexts such as w3id.org before delivering an activity.
    docker run --rm "$GTS_IMAGE" \
        cat /etc/ssl/certs/ca-certificates.crt \
        >"$MICROBLOGPUB_DATA/ca-bundle.crt"
    cat "$SMOKE_CA_CERT" >>"$MICROBLOGPUB_DATA/ca-bundle.crt"

    openssl genrsa -out "$MICROBLOGPUB_DATA/key.pem" 2048 >/dev/null 2>&1

    cat >"$MICROBLOGPUB_DATA/profile.toml" <<EOF
domain = "$GTS_HOST"
username = "$GTS_USERNAME"
admin_password = "$MICROBLOGPUB_PASSWORD_HASH"
name = "Stock microblog.pub peer"
summary = "Disposable microblog.pub federation compatibility peer"
https = true
id = "$MICROBLOGPUB_ACTOR"
icon_url = "$MICROBLOGPUB_ACTOR/static/nopic.png"
secret = "unfathomably-microblogpub-smoke-secret"
trusted_hosts = ["*"]
debug = true
EOF

    # The upstream config wizard performs these migrations and stylesheet
    # steps.  The smoke harness supplies a deterministic noninteractive
    # profile, then invokes the same project task before Supervisor starts.
    docker run --rm \
        -v "$MICROBLOGPUB_DATA:/app/data" \
        "$GTS_IMAGE" \
        inv update --no-update-deps
}

start_microblogpub() {
    write_microblogpub_data

    docker run -d \
        --name "$GTS_CONTAINER" \
        --hostname "$GTS_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$GTS_APP_HOST" \
        -e REQUESTS_CA_BUNDLE=/app/data/ca-bundle.crt \
        -e SSL_CERT_FILE=/app/data/ca-bundle.crt \
        -v "$MICROBLOGPUB_DATA:/app/data" \
        "$GTS_IMAGE" >/dev/null
}

wait_microblogpub() {
    for _ in $(seq 1 90); do
        if curl -fsS \
            -H 'Accept: application/activity+json' \
            "$GTS_BASE/" >/dev/null 2>&1; then
            return 0
        fi

        sleep 2
    done

    docker logs "$GTS_CONTAINER" >&2 || true
    tail -100 "$MICROBLOGPUB_DATA/uvicorn.log" >&2 || true
    fail "Timed out waiting for microblog.pub at $GTS_BASE"
}

html_hidden_value() {
    local html="$1"
    local name="$2"

    HTML_INPUT="$html" FIELD_NAME="$name" python3 - <<'PY'
from html.parser import HTMLParser
import os


class HiddenInputParser(HTMLParser):
    def __init__(self, field_name):
        super().__init__()
        self.field_name = field_name
        self.value = None

    def handle_starttag(self, tag, attrs):
        if tag != "input" or self.value is not None:
            return
        values = dict(attrs)
        if values.get("name") == self.field_name:
            self.value = values.get("value", "")


parser = HiddenInputParser(os.environ["FIELD_NAME"])
parser.feed(os.environ["HTML_INPUT"])
print(parser.value or "")
PY
}

microblogpub_login() {
    local page csrf response status

    rm -f "$MICROBLOGPUB_COOKIE_JAR"
    page="$(curl -fsS -c "$MICROBLOGPUB_COOKIE_JAR" "$GTS_BASE/admin/login")"
    csrf="$(html_hidden_value "$page" csrf_token)"

    if [ -z "$csrf" ]; then
        fail "microblog.pub login page did not expose a CSRF token"
    fi

    response="$(curl -sS -X POST \
        -b "$MICROBLOGPUB_COOKIE_JAR" \
        -c "$MICROBLOGPUB_COOKIE_JAR" \
        --data-urlencode "csrf_token=$csrf" \
        --data-urlencode "password=$MICROBLOGPUB_PASSWORD" \
        --data-urlencode 'redirect=' \
        -w '\n%{http_code}' \
        "$GTS_BASE/admin/login")"
    status="${response##*$'\n'}"

    if [ "$status" != "302" ]; then
        printf '%s\n' "${response%$'\n'*}" >&2
        fail "microblog.pub administrator login failed with HTTP $status"
    fi
}

microblogpub_csrf() {
    local page="${1:-/admin/stream}"
    local html csrf

    html="$(curl -fsS -b "$MICROBLOGPUB_COOKIE_JAR" "$GTS_BASE$page")"
    csrf="$(html_hidden_value "$html" csrf_token)"

    if [ -z "$csrf" ]; then
        fail "microblog.pub page $page did not expose a CSRF token"
    fi

    printf '%s\n' "$csrf"
}

microblogpub_form() {
    local path="$1"
    local expected="$2"
    shift 2

    local args=(-sS -X POST -b "$MICROBLOGPUB_COOKIE_JAR" -w '\n%{http_code}')
    local field response status body

    for field in "$@"; do
        args+=(--data-urlencode "$field")
    done

    response="$(curl "${args[@]}" "$GTS_BASE$path")" || return 1
    status="${response##*$'\n'}"
    body="${response%$'\n'*}"

    if [ "$status" != "$expected" ]; then
        printf 'Unexpected microblog.pub HTTP status for POST %s: expected %s got %s\n' \
            "$path" "$expected" "$status" >&2
        printf '%s\n' "$body" >&2
        return 1
    fi

    printf '%s\n' "$body"
}

microblogpub_action() {
    local action="$1"
    local object_id="$2"
    local csrf

    csrf="$(microblogpub_csrf /admin/stream)"
    microblogpub_form "/admin/actions/$action" 302 \
        "csrf_token=$csrf" \
        "redirect_url=$GTS_BASE/admin/stream" \
        "ap_object_id=$object_id" >/dev/null
}

microblogpub_follow() {
    local actor_id="$1"
    local lookup_headers lookup_body lookup_status location profile_url lookup_page csrf

    # Lookup drives the same actor resolution path a human uses before the
    # follow action.  Stock microblog.pub redirects to its canonical host after
    # resolution.  Replay that validated local path through the test proxy so
    # the proxy-addressed administrator session cookie remains available.
    lookup_headers="$WORK_DIR/microblogpub-lookup.headers"
    lookup_body="$WORK_DIR/microblogpub-lookup.html"
    lookup_status="$(curl -sS -D "$lookup_headers" -o "$lookup_body" -w '%{http_code}' \
        -b "$MICROBLOGPUB_COOKIE_JAR" \
        --get --data-urlencode "query=$actor_id" \
        "$GTS_BASE/admin/lookup")"

    if [ "$lookup_status" = "200" ]; then
        # Newly resolved Group actors are rendered inline by this stock
        # revision, while cached Person actors use the profile redirect below.
        lookup_page="$(cat "$lookup_body")"
    elif [ "$lookup_status" = "302" ]; then
        location="$(sed -n 's/^location: //Ip' "$lookup_headers" | tr -d '\r' | tail -1)"

        if [[ "$location" != "$MICROBLOGPUB_ACTOR/admin/profile?actor_id="* ]]; then
            fail "microblog.pub actor lookup returned an unexpected location: $location"
        fi

        profile_url="$GTS_BASE${location#"$MICROBLOGPUB_ACTOR"}"
        lookup_page="$(curl -fsS -b "$MICROBLOGPUB_COOKIE_JAR" "$profile_url")"
    else
        fail "microblog.pub actor lookup returned HTTP $lookup_status"
    fi
    csrf="$(html_hidden_value "$lookup_page" csrf_token)"

    if [ -z "$csrf" ]; then
        fail "microblog.pub lookup did not expose the resolved actor's follow action"
    fi

    microblogpub_form /admin/actions/follow 302 \
        "csrf_token=$csrf" \
        "redirect_url=$GTS_BASE/admin/lookup" \
        "ap_actor_id=$actor_id" >/dev/null
}

microblogpub_new() {
    local content="$1"
    local in_reply_to="${2:-}"
    local attachment="${3:-}"
    local page csrf headers status location
    local args=()

    page="$(curl -fsS -b "$MICROBLOGPUB_COOKIE_JAR" "$GTS_BASE/admin/new")"
    csrf="$(html_hidden_value "$page" csrf_token)"

    if [ -z "$csrf" ]; then
        fail "microblog.pub composer did not expose a CSRF token"
    fi

    headers="$WORK_DIR/microblogpub-new.headers"
    args=(
        -sS -D "$headers" -o /dev/null -w '%{http_code}'
        -b "$MICROBLOGPUB_COOKIE_JAR"
        --form-string "csrf_token=$csrf"
        --form-string "redirect_url=$GTS_BASE/admin/new"
        --form-string 'visibility=PUBLIC'
        --form-string "content=$content"
        --form-string 'content_warning='
        --form-string "in_reply_to=$in_reply_to"
    )

    if [ -n "$attachment" ]; then
        args+=(-F "files=@$attachment;type=image/png")
    fi

    status="$(curl "${args[@]}" "$GTS_BASE/admin/actions/new")"

    if [ "$status" != "302" ]; then
        fail "microblog.pub composer returned HTTP $status"
    fi

    location="$(sed -n 's/^location: //Ip' "$headers" | tr -d '\r' | tail -1)"

    if [[ "$location" != "$MICROBLOGPUB_ACTOR/o/"* ]]; then
        printf 'Unexpected microblog.pub object location: %s\n' "$location" >&2
        fail "microblog.pub composer did not return a canonical object URL"
    fi

    printf '%s\n' "$location"
}

microblogpub_db_scalar() {
    local sql="$1"
    shift

    python3 - "$MICROBLOGPUB_DATABASE" "$sql" "$@" <<'PY'
import sqlite3
import sys

database, sql, *parameters = sys.argv[1:]
connection = sqlite3.connect(f"file:{database}?mode=ro", uri=True, timeout=10)
row = connection.execute(sql, parameters).fetchone()
connection.close()

if row is not None and row[0] is not None:
    print(row[0])
PY
}

poll_microblogpub_scalar() {
    local expected="$1"
    local message="$2"
    local sql="$3"
    shift 3
    local value=""

    for _ in $(seq 1 90); do
        value="$(microblogpub_db_scalar "$sql" "$@" || true)"

        if [ "$value" = "$expected" ]; then
            return 0
        fi

        sleep 2
    done

    fail "$message; last value was ${value:-empty}"
}

microblogpub_outbox_action_id() {
    local action_type="$1"
    local target="$2"

    microblogpub_db_scalar \
        'select ap_id from outbox where ap_type = ? and activity_object_ap_id = ? and is_deleted = 0 order by id desc limit 1' \
        "$action_type" "$target"
}

poll_microblogpub_outbox_action_id() {
    local action_type="$1"
    local target="$2"
    local message="$3"
    local action_id=""

    for _ in $(seq 1 90); do
        action_id="$(microblogpub_outbox_action_id "$action_type" "$target" || true)"

        if [ -n "$action_id" ]; then
            printf '%s\n' "$action_id"
            return 0
        fi

        sleep 2
    done

    fail "$message"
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

write_smoke_png() {
    python3 - "$WORK_DIR/microblogpub-smoke.png" <<'PY'
import base64
import pathlib
import sys

# A deterministic opaque 1x1 PNG keeps the lane independent of image tools.
png = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUB"
    "AScY42YAAAAASUVORK5CYII="
)
pathlib.Path(sys.argv[1]).write_bytes(png)
PY
}

prepare_smoke_tls
write_be_secret
write_proxy_configs
write_smoke_png

log "Creating Docker network"
docker rm -f -v \
    "$GTS_PROXY_CONTAINER" \
    "$GTS_CONTAINER" \
    "$BE_PROXY_CONTAINER" \
    "$BE_CONTAINER" \
    "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
docker network rm "$NETWORK" >/dev/null 2>&1 || true
docker network create "$NETWORK" >/dev/null

log "Starting database and stock microblog.pub"
docker run -d \
    --name "$BE_DB_CONTAINER" \
    --network "$NETWORK" \
    -e POSTGRES_PASSWORD="$BE_DB_PASSWORD" \
    "$POSTGRES_IMAGE" >/dev/null

wait_postgres
prepare_database
start_microblogpub
start_gts_proxy
wait_microblogpub
microblogpub_login

log "Migrating and starting Unfathomably"
migrate_and_create_be_user alice "alice@$BE_HOST"
start_be
start_be_proxy
wait_be
ALICE_TOKEN="$(create_be_token alice)"

log "Creating the Unfathomably Group actor"
BE_GROUP="$(http_form POST "$BE_BASE/api/v1/groups" "$ALICE_TOKEN" 200 \
    'display_name=Unfathomably microblog.pub Smoke' \
    'name=unfathomably_microblogpub_smoke' \
    'note=Open group used by the microblog.pub federation smoke.' \
    'locked=false')"
BE_GROUP_ID="$(json_get "$BE_GROUP" id)"
BE_GROUP_ACTOR="https://$BE_HOST/users/unfathomably_microblogpub_smoke"

log "Following microblog.pub from Unfathomably"
MICROBLOGPUB_ACCOUNT_ID="$(resolve_account_id \
    "$BE_BASE" "$ALICE_TOKEN" "$GTS_USERNAME@$GTS_HOST" \
    "Unfathomably could not resolve the microblog.pub actor")"
BE_FOLLOW="$(http_form POST \
    "$BE_BASE/api/v1/accounts/$MICROBLOGPUB_ACCOUNT_ID/follow" \
    "$ALICE_TOKEN" 200)"
json_assert "$BE_FOLLOW" \
    'data.get("following") is True or data.get("requested") is True' \
    "Unfathomably could not follow microblog.pub"
poll_microblogpub_scalar 1 \
    "microblog.pub did not register the Unfathomably follower" \
    'select count(*) from follower where ap_actor_id = ?' \
    "https://$BE_HOST/users/alice"

log "Following the Unfathomably Person from microblog.pub"
microblogpub_follow "https://$BE_HOST/users/alice"
poll_microblogpub_scalar 1 \
    "microblog.pub did not retain its Unfathomably Person follow" \
    'select count(*) from following where ap_actor_id = ?' \
    "https://$BE_HOST/users/alice"
poll_be_followed_by "$MICROBLOGPUB_ACCOUNT_ID" True \
    "Unfathomably did not register the microblog.pub Person follow"

log "Testing posts and threaded replies in both directions"
MICROBLOGPUB_POST_TEXT="microblog.pub to Unfathomably $(basename "$WORK_DIR")"
MICROBLOGPUB_POST_URI="$(microblogpub_new "$MICROBLOGPUB_POST_TEXT")"
BE_REMOTE_POST_ID="$(poll_home_status_by_text \
    "$BE_BASE" "$ALICE_TOKEN" "$MICROBLOGPUB_POST_TEXT" \
    "Unfathomably did not receive the microblog.pub post")"

BE_REPLY_TEXT="Unfathomably reply to microblog.pub $(basename "$WORK_DIR")"
BE_REPLY="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
    "status=$BE_REPLY_TEXT" \
    "in_reply_to_id=$BE_REMOTE_POST_ID")"
BE_REPLY_ID="$(json_get "$BE_REPLY" id)"
BE_REPLY_URI="$(json_get "$BE_REPLY" uri)"
poll_microblogpub_scalar 1 \
    "microblog.pub did not retain the threaded Unfathomably reply" \
    'select count(*) from inbox where activity_object_ap_id = ? and cast(ap_object as text) like ? and is_deleted = 0' \
    "$BE_REPLY_URI" "%$BE_REPLY_TEXT%"

BE_POST_TEXT="Unfathomably to microblog.pub $(basename "$WORK_DIR")"
BE_POST="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
    "status=$BE_POST_TEXT")"
BE_POST_ID="$(json_get "$BE_POST" id)"
BE_POST_URI="$(json_get "$BE_POST" uri)"
poll_microblogpub_scalar 1 \
    "microblog.pub did not receive the Unfathomably post" \
    'select count(*) from inbox where activity_object_ap_id = ? and cast(ap_object as text) like ? and is_deleted = 0' \
    "$BE_POST_URI" "%$BE_POST_TEXT%"

MICROBLOGPUB_REPLY_TEXT="microblog.pub reply to Unfathomably $(basename "$WORK_DIR")"
MICROBLOGPUB_REPLY_URI="$(microblogpub_new "$MICROBLOGPUB_REPLY_TEXT" "$BE_POST_URI")"
poll_json_assert \
    "http_form GET '$BE_BASE/api/v1/statuses/$BE_POST_ID/context' '$ALICE_TOKEN' 200" \
    "any(item.get('uri') == '$MICROBLOGPUB_REPLY_URI' and item.get('in_reply_to_id') == '$BE_POST_ID' for item in data.get('descendants', []))" \
    "Unfathomably did not retain the microblog.pub reply relationship" >/dev/null

log "Testing reactions and boosts with their Undo operations"
microblogpub_action like "$BE_POST_URI"
poll_json_assert \
    "http_form GET '$BE_BASE/api/v1/statuses/$BE_POST_ID' '$ALICE_TOKEN' 200" \
    'data.get("favourites_count") == 1' \
    "Unfathomably did not apply the microblog.pub Like" >/dev/null
MICROBLOGPUB_LIKE_ID="$(poll_microblogpub_outbox_action_id Like "$BE_POST_URI" \
    "microblog.pub did not retain its Like activity")"
microblogpub_action undo "$MICROBLOGPUB_LIKE_ID"
poll_json_assert \
    "http_form GET '$BE_BASE/api/v1/statuses/$BE_POST_ID' '$ALICE_TOKEN' 200" \
    'data.get("favourites_count") == 0' \
    "Unfathomably did not apply the microblog.pub Undo Like" >/dev/null

microblogpub_action announce "$BE_POST_URI"
poll_json_assert \
    "http_form GET '$BE_BASE/api/v1/statuses/$BE_POST_ID' '$ALICE_TOKEN' 200" \
    'data.get("reblogs_count") == 1' \
    "Unfathomably did not apply the microblog.pub Announce" >/dev/null
MICROBLOGPUB_ANNOUNCE_ID="$(poll_microblogpub_outbox_action_id Announce "$BE_POST_URI" \
    "microblog.pub did not retain its Announce activity")"
microblogpub_action undo "$MICROBLOGPUB_ANNOUNCE_ID"
poll_json_assert \
    "http_form GET '$BE_BASE/api/v1/statuses/$BE_POST_ID' '$ALICE_TOKEN' 200" \
    'data.get("reblogs_count") == 0' \
    "Unfathomably did not apply the microblog.pub Undo Announce" >/dev/null

http_form POST "$BE_BASE/api/v1/statuses/$BE_REMOTE_POST_ID/favourite" \
    "$ALICE_TOKEN" 200 >/dev/null
poll_microblogpub_scalar 1 \
    "microblog.pub did not apply the Unfathomably Like" \
    'select likes_count from outbox where ap_id = ?' \
    "$MICROBLOGPUB_POST_URI"
http_form POST "$BE_BASE/api/v1/statuses/$BE_REMOTE_POST_ID/unfavourite" \
    "$ALICE_TOKEN" 200 >/dev/null
poll_microblogpub_scalar 1 \
    "microblog.pub did not mark the Unfathomably Like as undone" \
    "select count(*) from inbox where ap_type = 'Like' and activity_object_ap_id = ? and is_deleted = 1" \
    "$MICROBLOGPUB_POST_URI"
MICROBLOGPUB_LIKE_COUNT="$(microblogpub_db_scalar \
    'select likes_count from outbox where ap_id = ?' \
    "$MICROBLOGPUB_POST_URI")"

# This pinned stock revision marks the Like deleted before asking its derived
# counter helper for the active count, then subtracts one a second time.  The
# semantic Undo succeeds, but the peer renders -1 until its own counter bug is
# repaired.  Keep that limitation visible and reject any unrelated outcome.
if [ "$MICROBLOGPUB_LIKE_COUNT" = "-1" ]; then
    log "Stock limitation: microblog.pub double-decrements its Like count after Undo"
elif [ "$MICROBLOGPUB_LIKE_COUNT" != "0" ]; then
    fail "microblog.pub left an unexpected Like count after Undo: $MICROBLOGPUB_LIKE_COUNT"
fi

BE_REBLOG="$(http_form POST "$BE_BASE/api/v1/statuses/$BE_REMOTE_POST_ID/reblog" \
    "$ALICE_TOKEN" 200)"
BE_REBLOG_ID="$(json_get "$BE_REBLOG" id)"
poll_microblogpub_scalar 1 \
    "microblog.pub did not apply the Unfathomably Announce" \
    'select announces_count from outbox where ap_id = ?' \
    "$MICROBLOGPUB_POST_URI"
http_form POST "$BE_BASE/api/v1/statuses/$BE_REMOTE_POST_ID/unreblog" \
    "$ALICE_TOKEN" 200 >/dev/null
poll_microblogpub_scalar 0 \
    "microblog.pub did not apply the Unfathomably Undo Announce" \
    'select announces_count from outbox where ap_id = ?' \
    "$MICROBLOGPUB_POST_URI"

log "Testing media delivery in both directions"
MICROBLOGPUB_MEDIA_TEXT="microblog.pub media $(basename "$WORK_DIR")"
MICROBLOGPUB_MEDIA_URI="$(microblogpub_new \
    "$MICROBLOGPUB_MEDIA_TEXT" "" "$WORK_DIR/microblogpub-smoke.png")"
BE_MEDIA_STATUS_ID="$(poll_home_status_by_text \
    "$BE_BASE" "$ALICE_TOKEN" "$MICROBLOGPUB_MEDIA_TEXT" \
    "Unfathomably did not receive the microblog.pub media post")"
poll_json_assert \
    "http_form GET '$BE_BASE/api/v1/statuses/$BE_MEDIA_STATUS_ID' '$ALICE_TOKEN' 200" \
    'len(data.get("media_attachments", [])) == 1' \
    "Unfathomably did not render the microblog.pub attachment" >/dev/null

BE_MEDIA="$(curl -fsS \
    -H "Authorization: Bearer $ALICE_TOKEN" \
    -F "file=@$WORK_DIR/microblogpub-smoke.png;type=image/png" \
    "$BE_BASE/api/v1/media")"
BE_MEDIA_ID="$(json_get "$BE_MEDIA" id)"
BE_MEDIA_TEXT="Unfathomably media to microblog.pub $(basename "$WORK_DIR")"
BE_MEDIA_POST="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
    "status=$BE_MEDIA_TEXT" \
    "media_ids[]=$BE_MEDIA_ID")"
BE_MEDIA_URI="$(json_get "$BE_MEDIA_POST" uri)"
poll_microblogpub_scalar 1 \
    "microblog.pub did not retain the Unfathomably attachment" \
    'select count(*) from inbox where activity_object_ap_id = ? and cast(ap_object as text) like ?' \
    "$BE_MEDIA_URI" '%attachment%'

log "Testing an Unfathomably edit and poll at the stock peer"
BE_EDITED_TEXT="Unfathomably edited for microblog.pub $(basename "$WORK_DIR")"
http_form PUT "$BE_BASE/api/v1/statuses/$BE_POST_ID" "$ALICE_TOKEN" 200 \
    "status=$BE_EDITED_TEXT" >/dev/null
poll_microblogpub_scalar 1 \
    "microblog.pub did not apply the Unfathomably Update" \
    'select count(*) from inbox where activity_object_ap_id = ? and cast(ap_object as text) like ? and is_deleted = 0' \
    "$BE_POST_URI" "%$BE_EDITED_TEXT%"

BE_POLL_TEXT="Unfathomably poll for microblog.pub $(basename "$WORK_DIR")"
BE_POLL="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
    "status=$BE_POLL_TEXT" \
    'poll[options][]=red' \
    'poll[options][]=blue' \
    'poll[expires_in]=600' \
    'poll[multiple]=false')"
BE_POLL_URI="$(json_get "$BE_POLL" uri)"
poll_microblogpub_scalar 1 \
    "microblog.pub did not retain the Unfathomably Question" \
    'select count(*) from inbox where activity_object_ap_id = ? and cast(ap_object as text) like ? and is_deleted = 0' \
    "$BE_POLL_URI" '%Question%'

log "Testing the microblog.pub Group workflow"
microblogpub_follow "$BE_GROUP_ACTOR"
poll_microblogpub_scalar 1 \
    "microblog.pub did not retain its Unfathomably Group follow" \
    'select count(*) from following where ap_actor_id = ?' \
    "$BE_GROUP_ACTOR"
MICROBLOGPUB_GROUP_TEXT="microblog.pub Group post $(basename "$WORK_DIR")"
MICROBLOGPUB_GROUP_URI="$(microblogpub_new \
    "@unfathomably_microblogpub_smoke@$BE_HOST $MICROBLOGPUB_GROUP_TEXT")"
poll_json_assert \
    "http_form GET '$BE_BASE/api/v1/timelines/group/$BE_GROUP_ID?limit=40' '$ALICE_TOKEN' 200" \
    "any(item.get('uri') == '$MICROBLOGPUB_GROUP_URI' for item in data)" \
    "Unfathomably did not place the microblog.pub mention post in the Group timeline" >/dev/null
poll_microblogpub_scalar 1 \
    "microblog.pub did not receive the Group Announce for its post" \
    "select count(*) from incoming_activity where cast(ap_object as text) like '%\"type\": \"Announce\"%' and cast(ap_object as text) like ? and (is_processed = 1 or error is not null)" \
    "%$MICROBLOGPUB_GROUP_URI%"
MICROBLOGPUB_GROUP_ANNOUNCE_ERROR="$(microblogpub_db_scalar \
    "select count(*) from incoming_activity where cast(ap_object as text) like '%\"type\": \"Announce\"%' and cast(ap_object as text) like ? and error like '%local actor should not be fetched%'" \
    "%$MICROBLOGPUB_GROUP_URI%")"

if [ "$MICROBLOGPUB_GROUP_ANNOUNCE_ERROR" = "1" ]; then
    log "Stock limitation: microblog.pub retries a Group Announce containing its own local post"
fi

log "Testing deletes and unfollows in both directions"
microblogpub_action delete "$MICROBLOGPUB_POST_URI"
poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$BE_REMOTE_POST_ID" \
    "Unfathomably retained the deleted microblog.pub post"

http_form DELETE "$BE_BASE/api/v1/statuses/$BE_POST_ID" "$ALICE_TOKEN" 200 >/dev/null
poll_microblogpub_scalar 1 \
    "microblog.pub retained the deleted Unfathomably post as active" \
    'select is_deleted from inbox where ap_id = ? and ap_type in ("Note", "Article", "Page", "Question") order by id desc limit 1' \
    "$BE_POST_URI"

MICROBLOGPUB_PERSON_FOLLOW_ID="$(poll_microblogpub_outbox_action_id Follow \
    "https://$BE_HOST/users/alice" \
    "microblog.pub did not expose its Person Follow activity")"
microblogpub_action undo "$MICROBLOGPUB_PERSON_FOLLOW_ID"
poll_microblogpub_scalar 0 \
    "microblog.pub retained its Unfathomably Person follow after Undo" \
    'select count(*) from following where ap_actor_id = ?' \
    "https://$BE_HOST/users/alice"
poll_be_followed_by "$MICROBLOGPUB_ACCOUNT_ID" False \
    "Unfathomably retained the microblog.pub follower after Undo Follow"

MICROBLOGPUB_GROUP_FOLLOW_ID="$(poll_microblogpub_outbox_action_id Follow \
    "$BE_GROUP_ACTOR" \
    "microblog.pub did not expose its Group Follow activity")"
microblogpub_action undo "$MICROBLOGPUB_GROUP_FOLLOW_ID"
poll_microblogpub_scalar 0 \
    "microblog.pub retained its Group follow after Undo" \
    'select count(*) from following where ap_actor_id = ?' \
    "$BE_GROUP_ACTOR"

http_form POST "$BE_BASE/api/v1/accounts/$MICROBLOGPUB_ACCOUNT_ID/unfollow" \
    "$ALICE_TOKEN" 200 >/dev/null
poll_microblogpub_scalar 0 \
    "microblog.pub retained the Unfathomably follower after Undo Follow" \
    'select count(*) from follower where ap_actor_id = ?' \
    "https://$BE_HOST/users/alice"

check_logs "$BE_CONTAINER" "Unfathomably"
check_logs "$GTS_CONTAINER" "microblog.pub"

cat <<EOF

microblog.pub federation smoke passed.

Covered against stock microblog.pub revision $MICROBLOGPUB_GIT_REF:
* supported: bidirectional Person follows and unfollows
* supported: microblog.pub follows and posts to an Unfathomably Group
* supported: posts and threaded replies in both directions
* supported: likes, announces, and their Undo operations in both directions
* supported: image attachments and deletes in both directions
* supported: Unfathomably edits and polls received by microblog.pub
* not_supported: stock microblog.pub exposes no remote client API
* not_supported: stock microblog.pub's composer has no poll-authoring controls
* build_note: current Poetry requires --no-root at the dependency-only layer
EOF

# end of build_scripts/unfathomably-microblogpub-smoke.sh
