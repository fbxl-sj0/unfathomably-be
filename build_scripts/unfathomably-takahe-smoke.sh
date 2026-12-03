#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-takahe-smoke.sh
#
# Purpose:
#
#   Run the final stock Takahe source revision against a disposable
#   Unfathomably instance and prove its account-style ActivityPub workflows.
#
# Responsibilities:
#
#   * build a pinned official Takahe source revision when necessary
#   * boot Takahe with PostgreSQL, stator, verified TLS, and shared media
#   * exercise Person and Group follows, posts, replies, media, reactions,
#     boosts, edits, polls, votes, deletes, and unfollows in both directions
#   * distinguish Takahe's asynchronous Mastodon API snapshots from failures
#   * report stock collection-content limitations explicitly
#
# This file intentionally does NOT contain:
#
#   * production deployment logic
#   * patched Takahe source
#   * disabled TLS verification or synthetic ActivityPub success
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-takahe-smoke}"
BE_HOST="${BE_HOST:-unfathomably-takahe.test}"
BE_PORT="${BE_PORT:-4993}"
GTS_HOST="${TAKAHE_HOST:-takahe-ref.test}"
GTS_PORT="${TAKAHE_PORT:-4994}"
GTS_APP_PORT=8000
GTS_LABEL=Takahe
GTS_USERNAME="${TAKAHE_USERNAME:-takahe}"
GTS_GROUP_NAME="${TAKAHE_GROUP_NAME:-unfathomably_takahe_smoke}"
GTS_FORWARDED_PROTO=https
SMOKE_TLS=1
BE_FEDERATION_SCHEME=https
BE_FEDERATION_PORT=443
# This nested QA container cannot create the user namespace Bubblewrap needs.
# Media federation remains covered; only the separate upload transforms are skipped.
GTS_BE_SECRET_MODE=skip_upload_filters_for_nested_matrix

# Reuse the established Unfathomably database, TLS, HTTP, and Mastodon API
# helpers. The peer topology and extended capability checks are defined here.
# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"

TAKAHE_REPOSITORY="${TAKAHE_REPOSITORY:-https://github.com/jointakahe/takahe.git}"
TAKAHE_REF="${TAKAHE_REF:-d45f22c9c2f5e4feec9f9692c36b8385d51ec981}"
TAKAHE_IMAGE="${TAKAHE_IMAGE:-unfathomably-peer/takahe:source-${TAKAHE_REF:0:7}}"
# Keep the pinned Python version while avoiding upstream's retired Bullseye base.
TAKAHE_BASE_IMAGE_LABEL="${TAKAHE_BASE_IMAGE_LABEL:-3.11-slim-trixie}"
TAKAHE_SOURCE_DIR="$WORK_DIR/takahe"
TAKAHE_CA_BUNDLE="$WORK_DIR/takahe-ca-bundle.crt"
TAKAHE_IMAGE_FIXTURE="$WORK_DIR/takahe-smoke.png"

TAKAHE_DB_CONTAINER="${PREFIX}-takahe-db"
TAKAHE_STATOR_CONTAINER="${PREFIX}-takahe-stator"
TAKAHE_MEDIA_VOLUME="${PREFIX}-takahe-media"
TAKAHE_DB_PASSWORD="${TAKAHE_DB_PASSWORD:-takahe-smoke}"
TAKAHE_TOKEN="${TAKAHE_TOKEN:-takahe-smoke-token}"

cleanup() {
    local status="$?"

    if [ "$KEEP_CONTAINERS" != "1" ]; then
        docker rm -f -v "$TAKAHE_STATOR_CONTAINER" "$TAKAHE_DB_CONTAINER" >/dev/null 2>&1 || true
        docker volume rm "$TAKAHE_MEDIA_VOLUME" >/dev/null 2>&1 || true
    fi

    base_cleanup "$status"
}

prepare_takahe_image() {
    if docker image inspect "$TAKAHE_IMAGE" >/dev/null 2>&1; then
        return 0
    fi

    require_command git
    log "Building stock Takahe source revision $TAKAHE_REF"
    git clone --filter=blob:none --no-checkout "$TAKAHE_REPOSITORY" "$TAKAHE_SOURCE_DIR" >/dev/null
    git -C "$TAKAHE_SOURCE_DIR" fetch --depth 1 origin "$TAKAHE_REF" >/dev/null
    git -C "$TAKAHE_SOURCE_DIR" checkout --detach FETCH_HEAD >/dev/null
    # Debian's netcat virtual package has no concrete candidate in the pinned image.
    sed -i -E 's/(^|[[:space:]])netcat([[:space:]]|$)/\1netcat-openbsd\2/g' \
        "$TAKAHE_SOURCE_DIR/docker/Dockerfile"
    docker build --pull \
        --build-arg "IMAGE_LABEL=$TAKAHE_BASE_IMAGE_LABEL" \
        -t "$TAKAHE_IMAGE" \
        -f "$TAKAHE_SOURCE_DIR/docker/Dockerfile" \
        "$TAKAHE_SOURCE_DIR"
}

write_proxy_configs() {
    local certifi_path

    base_write_proxy_configs
    certifi_path="$(docker run --rm "$TAKAHE_IMAGE" python3 -c 'import certifi; print(certifi.where())')"
    docker run --rm "$TAKAHE_IMAGE" cat "$certifi_path" >"$TAKAHE_CA_BUNDLE"
    cat "$SMOKE_CA_CERT" >>"$TAKAHE_CA_BUNDLE"
}

create_image_fixture() {
    printf '%s' \
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=' |
        base64 -d >"$TAKAHE_IMAGE_FIXTURE"
}

takahe_env() {
    printf '%s\n' \
        '-e' "TAKAHE_DATABASE_SERVER=postgres://postgres:$TAKAHE_DB_PASSWORD@takahe-db/takahe" \
        '-e' 'TAKAHE_DEBUG=true' \
        '-e' 'TAKAHE_SECRET_KEY=takahe-smoke-secret-key' \
        '-e' "TAKAHE_MAIN_DOMAIN=$GTS_HOST" \
        '-e' "TAKAHE_CSRF_HOSTS=[\"https://$GTS_HOST\"]" \
        '-e' 'TAKAHE_USE_PROXY_HEADERS=true' \
        '-e' 'TAKAHE_EMAIL_BACKEND=console://console' \
        '-e' 'TAKAHE_STATOR_TOKEN=takahe-smoke-stator-token' \
        '-e' "TAKAHE_MEDIA_URL=https://$GTS_HOST/media/" \
        '-e' 'SSL_CERT_FILE=/etc/ssl/certs/unfathomably-smoke-ca-bundle.crt'
}

start_gotosocial() {
    local -a env_args

    docker rm -f -v "$TAKAHE_STATOR_CONTAINER" "$GTS_CONTAINER" "$TAKAHE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker volume rm "$TAKAHE_MEDIA_VOLUME" >/dev/null 2>&1 || true
    docker volume create "$TAKAHE_MEDIA_VOLUME" >/dev/null

    docker run -d \
        --name "$TAKAHE_DB_CONTAINER" \
        --network "$NETWORK" \
        --network-alias takahe-db \
        -e POSTGRES_USER=postgres \
        -e POSTGRES_PASSWORD="$TAKAHE_DB_PASSWORD" \
        -e POSTGRES_DB=takahe \
        "$POSTGRES_IMAGE" >/dev/null

    for i in $(seq 1 60); do
        if docker exec "$TAKAHE_DB_CONTAINER" pg_isready -U postgres -d takahe >/dev/null 2>&1; then
            break
        fi

        sleep 1
        [ "$i" -lt 60 ] || {
            docker logs "$TAKAHE_DB_CONTAINER"
            fail 'Takahe PostgreSQL did not become ready'
        }
    done

    mapfile -t env_args < <(takahe_env)

    docker run --rm \
        --network "$NETWORK" \
        "${env_args[@]}" \
        -v "$TAKAHE_CA_BUNDLE:/etc/ssl/certs/unfathomably-smoke-ca-bundle.crt:ro" \
        -v "$TAKAHE_MEDIA_VOLUME:/takahe/media" \
        "$TAKAHE_IMAGE" \
        python3 manage.py migrate --noinput >/dev/null

    docker run -d \
        --name "$GTS_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$GTS_APP_HOST" \
        "${env_args[@]}" \
        -v "$TAKAHE_CA_BUNDLE:/etc/ssl/certs/unfathomably-smoke-ca-bundle.crt:ro" \
        -v "$TAKAHE_MEDIA_VOLUME:/takahe/media" \
        "$TAKAHE_IMAGE" >/dev/null

    docker run -d \
        --name "$TAKAHE_STATOR_CONTAINER" \
        --network "$NETWORK" \
        "${env_args[@]}" \
        -v "$TAKAHE_CA_BUNDLE:/etc/ssl/certs/unfathomably-smoke-ca-bundle.crt:ro" \
        -v "$TAKAHE_MEDIA_VOLUME:/takahe/media" \
        "$TAKAHE_IMAGE" \
        python3 manage.py runstator >/dev/null
}

create_gts_user() {
    local bootstrap

    bootstrap=$(cat <<PY
from users.models import Domain, Identity, User
from users.services.identity import IdentityService

user, _ = User.objects.get_or_create(
    email="$GTS_USERNAME@$GTS_HOST",
    defaults={"admin": True},
)
domain, _ = Domain.objects.get_or_create(
    domain="$GTS_HOST",
    defaults={
        "local": True,
        "public": True,
        "default": True,
        "state": "updated",
    },
)
identity = Identity.objects.filter(
    username="$GTS_USERNAME",
    domain=domain,
    local=True,
).first()
if identity is None:
    identity = IdentityService.create(
        user=user,
        username="$GTS_USERNAME",
        domain=domain,
        name="Takahe Smoke",
    )
identity.users.add(user)
identity.manually_approves_followers = False
identity.ensure_uris()
identity.state = "updated"
identity.save()
PY
)

    docker exec "$GTS_CONTAINER" python3 manage.py shell -c "$bootstrap"
}

create_gts_token() {
    local bootstrap

    bootstrap=$(cat <<PY
from api.models import Application, Token
from users.models import Identity

identity = Identity.objects.get(
    username="$GTS_USERNAME",
    domain_id="$GTS_HOST",
    local=True,
)
user = identity.users.first()
application = Application.create(
    "Unfathomably smoke",
    "urn:ietf:wg:oauth:2.0:oob",
    None,
    "read write follow push",
)
Token.objects.update_or_create(
    token="$TAKAHE_TOKEN",
    defaults={
        "application": application,
        "user": user,
        "identity": identity,
        "scopes": ["read", "write", "follow", "push"],
    },
)
PY
)

    docker exec "$GTS_CONTAINER" python3 manage.py shell -c "$bootstrap" >/dev/null
    printf '%s' "$TAKAHE_TOKEN"
}

check_logs() {
    base_check_logs "$1" "$2"

    if [ "$1" = "$GTS_CONTAINER" ]; then
        base_check_logs "$TAKAHE_STATOR_CONTAINER" 'Takahe stator'
    fi
}

run_account_peer_smoke() {
    # The base runner removes its standard containers before removing the
    # network. Remove Takahe's extra processes first so a preserved failed run
    # cannot keep that network attached on the next invocation.
    docker rm -f -v "$TAKAHE_STATOR_CONTAINER" "$TAKAHE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker volume rm "$TAKAHE_MEDIA_VOLUME" >/dev/null 2>&1 || true
    base_run_account_peer_smoke
}

poll_status_content() {
    local base="$1"
    local token="$2"
    local status_id="$3"
    local expected="$4"
    local message="$5"
    local result=""

    for _ in $(seq 1 90); do
        result="$(http_form GET "$base/api/v1/statuses/$status_id" "$token" 200 || true)"

        if [ -n "$result" ] && JSON_INPUT="$result" EXPECTED="$expected" python3 - <<'PY'
import json
import os

data = json.loads(os.environ["JSON_INPUT"])
raise SystemExit(0 if os.environ["EXPECTED"] in (data.get("content") or "") else 1)
PY
        then
            return 0
        fi

        sleep 2
    done

    fail "$message"
}

poll_poll_votes() {
    local base="$1"
    local token="$2"
    local status_id="$3"
    local message="$4"
    local result=""

    for _ in $(seq 1 90); do
        result="$(http_form GET "$base/api/v1/statuses/$status_id" "$token" 200 || true)"

        if [ -n "$result" ] && JSON_INPUT="$result" python3 - <<'PY'
import json
import os

data = json.loads(os.environ["JSON_INPUT"])
poll = data.get("poll") or {}
raise SystemExit(0 if int(poll.get("votes_count") or 0) >= 1 else 1)
PY
        then
            return 0
        fi

        sleep 2
    done

    fail "$message"
}

upload_takahe_media() {
    local response_file="$WORK_DIR/takahe-media.json"
    local status

    status="$(curl -sS -o "$response_file" -w '%{http_code}' \
        -X POST "$GTS_BASE/api/v2/media" \
        -H "Authorization: Bearer $GTS_TOKEN" \
        -F "file=@$TAKAHE_IMAGE_FIXTURE;type=image/png")"

    if [ "$status" != "200" ]; then
        cat "$response_file" >&2
        fail "Takahe media upload returned HTTP $status"
    fi

    cat "$response_file"
}

upload_be_media() {
    local response_file="$WORK_DIR/be-media.json"
    local status

    status="$(curl -sS -o "$response_file" -w '%{http_code}' \
        -X POST "$BE_BASE/api/v1/media" \
        -H "Authorization: Bearer $ALICE_TOKEN" \
        -F "file=@$TAKAHE_IMAGE_FIXTURE;type=image/png" \
        -F 'description=Unfathomably Takahe media smoke')"

    if [ "$status" != "200" ]; then
        cat "$response_file" >&2
        fail "Unfathomably media upload returned HTTP $status"
    fi

    cat "$response_file"
}

probe_takahe_collections() {
    local collection headers content_type

    for collection in followers following; do
        headers="$WORK_DIR/takahe-$collection-headers"
        curl -sS -D "$headers" -o /dev/null \
            -H 'Accept: application/activity+json' \
            "$GTS_BASE/@$GTS_USERNAME@$GTS_HOST/$collection/"
        content_type="$(awk 'BEGIN { IGNORECASE=1 } /^content-type:/ { print $2 }' "$headers" | tr -d '\r')"

        if [[ "$content_type" == application/activity+json* ]] || [[ "$content_type" == application/ld+json* ]]; then
            printf 'supported: stock Takahe exposes its %s collection as ActivityPub JSON\n' "$collection"
        else
            printf 'not_supported: stock Takahe advertises a %s URL but negotiates it as %s\n' "$collection" "${content_type:-unknown content}"
        fi
    done
}

run_takahe_extended_smoke() {
    local be_account_id takahe_account_id
    local takahe_media takahe_media_id takahe_media_text takahe_media_post
    local takahe_media_status_id be_view_takahe_media be_media_view
    local be_media be_media_id be_media_text be_media_post be_media_status_id
    local be_media_uri takahe_view_be_media takahe_media_view
    local takahe_edit_text be_edit_text
    local takahe_poll_text takahe_poll takahe_poll_id
    local be_view_takahe_poll be_takahe_poll_status be_takahe_poll_id
    local be_poll_text be_poll be_poll_id be_poll_uri
    local takahe_view_be_poll takahe_be_poll_status takahe_be_poll_id

    log 'Restoring reciprocal follows for extended Takahe workflows'
    be_account_id="$(resolve_account_id \
        "$GTS_BASE" "$GTS_TOKEN" "alice@$BE_HOST" \
        'Takahe could not resolve the Unfathomably account')"
    takahe_account_id="$(resolve_account_id \
        "$BE_BASE" "$ALICE_TOKEN" "$GTS_USERNAME@$GTS_HOST" \
        'Unfathomably could not resolve the Takahe account')"
    http_form POST "$GTS_BASE/api/v1/accounts/$be_account_id/follow" "$GTS_TOKEN" 200 >/dev/null
    http_form POST "$BE_BASE/api/v1/accounts/$takahe_account_id/follow" "$ALICE_TOKEN" 200 >/dev/null
    poll_relationship_following "$GTS_BASE" "$GTS_TOKEN" "$be_account_id" \
        'Takahe extended follow did not settle'
    poll_relationship_following "$BE_BASE" "$ALICE_TOKEN" "$takahe_account_id" \
        'Unfathomably extended follow did not settle'

    log 'Testing media delivery in both directions'
    takahe_media="$(upload_takahe_media)"
    takahe_media_id="$(json_get "$takahe_media" id)"
    takahe_media_text="Takahe media to Unfathomably $(basename "$WORK_DIR")"
    takahe_media_post="$(http_form POST "$GTS_BASE/api/v1/statuses" "$GTS_TOKEN" 200 \
        "status=$takahe_media_text @alice@$BE_HOST" \
        'visibility=public' \
        "media_ids[]=$takahe_media_id")"
    takahe_media_status_id="$(json_get "$takahe_media_post" id)"
    be_view_takahe_media="$(poll_home_status_by_text \
        "$BE_BASE" "$ALICE_TOKEN" "$takahe_media_text" \
        'Unfathomably did not receive the Takahe media post')"
    be_media_view="$(http_form GET "$BE_BASE/api/v1/statuses/$be_view_takahe_media" "$ALICE_TOKEN" 200)"
    json_assert "$be_media_view" \
        'len(data.get("media_attachments") or []) == 1' \
        'Unfathomably did not preserve the Takahe media attachment'

    be_media="$(upload_be_media)"
    be_media_id="$(json_get "$be_media" id)"
    be_media_text="Unfathomably media to Takahe $(basename "$WORK_DIR")"
    be_media_post="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$be_media_text" \
        'visibility=public' \
        "media_ids[]=$be_media_id")"
    be_media_status_id="$(json_get "$be_media_post" id)"
    be_media_uri="$(json_get "$be_media_post" uri)"
    takahe_view_be_media="$(resolve_status_id \
        "$GTS_BASE" "$GTS_TOKEN" "$be_media_uri" \
        'Takahe did not import the Unfathomably media post')"
    takahe_media_view="$(http_form GET "$GTS_BASE/api/v1/statuses/$takahe_view_be_media" "$GTS_TOKEN" 200)"
    json_assert "$takahe_media_view" \
        'len(data.get("media_attachments") or []) == 1' \
        'Takahe did not preserve the Unfathomably media attachment'

    log 'Testing boosts and Undo boosts in both directions'
    http_form POST "$GTS_BASE/api/v1/statuses/$takahe_view_be_media/reblog" "$GTS_TOKEN" 200 >/dev/null
    poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$be_media_status_id" \
        'int(data.get("reblogs_count") or 0) >= 1' \
        'Unfathomably did not receive the Takahe boost'
    http_form POST "$GTS_BASE/api/v1/statuses/$takahe_view_be_media/unreblog" "$GTS_TOKEN" 200 >/dev/null
    poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$be_media_status_id" \
        'int(data.get("reblogs_count") or 0) == 0' \
        'Unfathomably did not receive the Takahe Undo boost'

    http_form POST "$BE_BASE/api/v1/statuses/$be_view_takahe_media/reblog" "$ALICE_TOKEN" 200 >/dev/null
    poll_status_count "$GTS_BASE" "$GTS_TOKEN" "$takahe_media_status_id" \
        'int(data.get("reblogs_count") or 0) >= 1' \
        'Takahe did not receive the Unfathomably boost'
    http_form POST "$BE_BASE/api/v1/statuses/$be_view_takahe_media/unreblog" "$ALICE_TOKEN" 200 >/dev/null
    poll_status_count "$GTS_BASE" "$GTS_TOKEN" "$takahe_media_status_id" \
        'int(data.get("reblogs_count") or 0) == 0' \
        'Takahe did not receive the Unfathomably Undo boost'

    log 'Testing status edits in both directions'
    takahe_edit_text="Takahe edited status $(basename "$WORK_DIR")"
    http_form PUT "$GTS_BASE/api/v1/statuses/$takahe_media_status_id" "$GTS_TOKEN" 200 \
        "status=$takahe_edit_text @alice@$BE_HOST" \
        "media_ids[]=$takahe_media_id" >/dev/null
    poll_status_content "$BE_BASE" "$ALICE_TOKEN" "$be_view_takahe_media" \
        "$takahe_edit_text" 'Unfathomably did not receive the Takahe Update'

    be_edit_text="Unfathomably edited status $(basename "$WORK_DIR")"
    http_form PUT "$BE_BASE/api/v1/statuses/$be_media_status_id" "$ALICE_TOKEN" 200 \
        "status=$be_edit_text" \
        "media_ids[]=$be_media_id" >/dev/null
    poll_status_content "$GTS_BASE" "$GTS_TOKEN" "$takahe_view_be_media" \
        "$be_edit_text" 'Takahe did not receive the Unfathomably Update'

    log 'Testing poll creation, delivery, and voting in both directions'
    takahe_poll_text="Takahe poll to Unfathomably $(basename "$WORK_DIR")"
    takahe_poll="$(http_form POST "$GTS_BASE/api/v1/statuses" "$GTS_TOKEN" 200 \
        "status=$takahe_poll_text @alice@$BE_HOST" \
        'visibility=public' \
        'poll[options][]=north' \
        'poll[options][]=south' \
        'poll[expires_in]=300')"
    takahe_poll_id="$(json_get "$takahe_poll" id)"
    be_view_takahe_poll="$(poll_home_status_by_text \
        "$BE_BASE" "$ALICE_TOKEN" "$takahe_poll_text" \
        'Unfathomably did not receive the Takahe poll')"
    be_takahe_poll_status="$(http_form GET "$BE_BASE/api/v1/statuses/$be_view_takahe_poll" "$ALICE_TOKEN" 200)"
    be_takahe_poll_id="$(json_get "$be_takahe_poll_status" poll.id)"
    http_form POST "$BE_BASE/api/v1/polls/$be_takahe_poll_id/votes" "$ALICE_TOKEN" 200 \
        'choices[]=0' >/dev/null
    poll_poll_votes "$GTS_BASE" "$GTS_TOKEN" "$takahe_poll_id" \
        'Takahe did not receive the Unfathomably poll vote'

    be_poll_text="Unfathomably poll to Takahe $(basename "$WORK_DIR")"
    be_poll="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$be_poll_text" \
        'visibility=public' \
        'poll[options][]=east' \
        'poll[options][]=west' \
        'poll[expires_in]=300')"
    be_poll_id="$(json_get "$be_poll" id)"
    be_poll_uri="$(json_get "$be_poll" uri)"
    takahe_view_be_poll="$(resolve_status_id \
        "$GTS_BASE" "$GTS_TOKEN" "$be_poll_uri" \
        'Takahe did not receive the Unfathomably poll')"
    takahe_be_poll_status="$(http_form GET "$GTS_BASE/api/v1/statuses/$takahe_view_be_poll" "$GTS_TOKEN" 200)"
    takahe_be_poll_id="$(json_get "$takahe_be_poll_status" poll.id)"
    http_form POST "$GTS_BASE/api/v1/polls/$takahe_be_poll_id/votes" "$GTS_TOKEN" 200 \
        'choices[]=1' >/dev/null
    poll_poll_votes "$BE_BASE" "$ALICE_TOKEN" "$be_poll_id" \
        'Unfathomably did not receive the Takahe poll vote'

    log 'Cleaning up extended Takahe workflow objects'
    http_form DELETE "$GTS_BASE/api/v1/statuses/$takahe_media_status_id" "$GTS_TOKEN" 200 >/dev/null
    http_form DELETE "$GTS_BASE/api/v1/statuses/$takahe_poll_id" "$GTS_TOKEN" 200 >/dev/null
    http_form DELETE "$BE_BASE/api/v1/statuses/$be_media_status_id" "$ALICE_TOKEN" 200 >/dev/null
    http_form DELETE "$BE_BASE/api/v1/statuses/$be_poll_id" "$ALICE_TOKEN" 200 >/dev/null
    http_form POST "$BE_BASE/api/v1/accounts/$takahe_account_id/unfollow" "$ALICE_TOKEN" 200 >/dev/null
    http_form POST "$GTS_BASE/api/v1/accounts/$be_account_id/unfollow" "$GTS_TOKEN" 200 >/dev/null

    sleep 5
    probe_takahe_collections
    check_logs "$BE_CONTAINER" 'Unfathomably'
    check_logs "$GTS_CONTAINER" 'Takahe'

    printf 'supported: Takahe media, boosts, Undo boosts, Updates, polls, and votes work in both directions\n'
    printf 'tested: Takahe source revision %s completed the stock compatibility lane\n' "$TAKAHE_REF"
}

prepare_takahe_image
prepare_smoke_tls
create_image_fixture
run_account_peer_smoke
run_takahe_extended_smoke

printf '\nTakahe extended federation smoke passed.\n'

# end of build_scripts/unfathomably-takahe-smoke.sh
