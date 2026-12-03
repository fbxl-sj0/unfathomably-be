#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-smithereen-smoke.sh
#
# Purpose:
#
#   Prove specialized social-network federation against an unmodified,
#   digest-pinned Smithereen server.
#
# Responsibilities:
#
#   * boot isolated Unfathomably, PostgreSQL, Smithereen, MySQL, and TLS
#   * create and configure a stock Smithereen administrator and community
#     through supported application interfaces
#   * prove actor collection and collection-query capability discovery
#   * prove person relationships and public Group membership cleanup
#   * prove group wall create, edit, reply, reaction, and delete lifecycles
#   * prove a native Unfathomably PhotoAlbum reaches, updates, and deletes
#   * prove board topic creation, replies, rename, and deletion
#   * prove Smithereen's authoritative BoardTopic returns to Unfathomably
#   * reject crash-class logs from either implementation
#
# This file intentionally does NOT contain fixture-only success, direct SQL
# mutation of Smithereen state, or production credentials.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAMILY_HARNESS="$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"

if [ ! -f "$FAMILY_HARNESS" ]; then
    printf 'Required federation harness is missing: %s\n' "$FAMILY_HARNESS" >&2
    exit 1
fi

export SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-smithereen-smoke}"
export BE_HOST="${BE_HOST:-unfathomably-smithereen.example.com}"
export BE_PORT="${BE_PORT:-5201}"
export BE_DB_NAME="${BE_DB_NAME:-unfathomably_smithereen_smoke_be}"
export GTS_HOST="${GTS_HOST:-smithereen-ref.test}"
export GTS_PORT="${GTS_PORT:-5202}"
export GTS_APP_PORT=8080
export GTS_LABEL=Smithereen
export GTS_USERNAME=id1
export SMOKE_TLS=1
export BE_FEDERATION_SCHEME=https
export BE_FEDERATION_PORT=443
export GTS_FORWARDED_PROTO=https

# shellcheck source-path=SCRIPTDIR
# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$FAMILY_HARNESS"

SMITHEREEN_IMAGE="${SMITHEREEN_IMAGE:-grishkaa/smithereen@sha256:bd54349a31b589779e7c61ddf83254b33a2f114d122abf0e2b228c0c6bc1105f}"
SMITHEREEN_SOURCE_COMMIT="${SMITHEREEN_SOURCE_COMMIT:-d60c6e4c5abf2682d203f948770e6f63ce3bdeb5}"
MYSQL_IMAGE="${MYSQL_IMAGE:-mysql:8}"
MYSQL_CONTAINER="${PREFIX}-mysql"
MYSQL_VOLUME="${PREFIX}-mysql-data"
MYSQL_PASSWORD="${MYSQL_PASSWORD:-smithereen-smoke-db}"
SMITHEREEN_CONFIG="$WORK_DIR/smithereen.properties"
SMITHEREEN_SCHEMA="$WORK_DIR/smithereen-schema.sql"
SMITHEREEN_EMAIL="smithereen-smoke@$GTS_HOST"
SMITHEREEN_PASSWORD="${SMITHEREEN_PASSWORD:-SmithereenSmoke123!}"
SMITHEREEN_COOKIE_JAR="$WORK_DIR/smithereen.cookies"

# shellcheck source-path=SCRIPTDIR
# shellcheck source=unfathomably-smithereen-workflow.sh
source "$SCRIPT_DIR/unfathomably-smithereen-workflow.sh"

cleanup_smithereen_smoke() {
    local incoming_status="$?"
    local status="${1:-$incoming_status}"

    if [ "$KEEP_CONTAINERS" != "1" ]; then
        native_workflow_cleanup_frontend "$SMITHEREEN_FE_CONTAINER"
        docker rm -f -v "$MYSQL_CONTAINER" >/dev/null 2>&1 || true
        docker volume rm "$MYSQL_VOLUME" >/dev/null 2>&1 || true
    fi
    cleanup "$status"
}

trap cleanup_smithereen_smoke EXIT

write_smithereen_config() {
    cat >"$SMITHEREEN_CONFIG" <<EOF
db.host=$MYSQL_CONTAINER
db.name=smithereen
db.user=root
db.password=$MYSQL_PASSWORD
server.ip=0.0.0.0
server.port=$GTS_APP_PORT
domain=$GTS_HOST
upload.path=/uploads/uploads
upload.url_path=/s/uploads
media_cache.path=/uploads/media_cache
media_cache.url_path=/s/media_cache
media_cache.max_size=256M
media_cache.file_size_limit=25M
imgproxy.url_prefix=/i
imgproxy.local_uploads=/uploads
imgproxy.local_media_cache=/media_cache
imgproxy.key=0000000000000000000000000000000000000000000000000000000000000000
imgproxy.salt=1111111111111111111111111111111111111111111111111111111111111111
EOF
}

start_mysql() {
    docker volume create "$MYSQL_VOLUME" >/dev/null
    docker run -d --name "$MYSQL_CONTAINER" --network "$NETWORK" \
        -e "MYSQL_ROOT_PASSWORD=$MYSQL_PASSWORD" -e MYSQL_DATABASE=smithereen \
        -v "$MYSQL_VOLUME:/var/lib/mysql" "$MYSQL_IMAGE" >/dev/null

    for _ in $(seq 1 90); do
        if docker exec "$MYSQL_CONTAINER" mysql \
            -uroot "-p$MYSQL_PASSWORD" -Nse 'SELECT 1 FROM information_schema.schemata WHERE schema_name="smithereen"' |
            grep -qx 1; then
            # The official image briefly accepts connections before its
            # initialization scripts restart mysqld. Require it to remain
            # queryable instead of racing Smithereen against that restart.
            sleep 3
            if docker exec "$MYSQL_CONTAINER" mysql \
                -uroot "-p$MYSQL_PASSWORD" -Nse 'SELECT 1' |
                grep -qx 1; then
                return 0
            fi
        fi
        sleep 1
    done

    docker logs "$MYSQL_CONTAINER" >&2 || true
    fail "Timed out waiting for Smithereen MySQL"
}

initialize_smithereen_schema() {
    curl -fsSL \
        "https://raw.githubusercontent.com/grishka/Smithereen/$SMITHEREEN_SOURCE_COMMIT/schema.sql" \
        -o "$SMITHEREEN_SCHEMA"
    docker exec -i "$MYSQL_CONTAINER" mysql \
        -uroot "-p$MYSQL_PASSWORD" smithereen <"$SMITHEREEN_SCHEMA"
}

start_smithereen() {
    docker volume create "$GTS_VOLUME" >/dev/null
    docker run -d --name "$GTS_CONTAINER" --hostname "$GTS_APP_HOST" \
        -e SMITHEREEN_DEBUG=1 \
        --network "$NETWORK" --network-alias "$GTS_APP_HOST" \
        -v "$GTS_VOLUME:/uploads" \
        -v "$SMITHEREEN_CONFIG:/usr/local/etc/config.properties:ro" \
        -v "$SMOKE_CA_CERT:/usr/local/share/ca-certificates/unfathomably-smoke.crt:ro" \
        --entrypoint bash "$SMITHEREEN_IMAGE" \
        -lc 'set -euo pipefail
            update-ca-certificates >/dev/null
            # Replace only our owned test alias on restart. Other JVM trust
            # anchors remain unchanged, and a failed import must stop startup.
            if keytool -list -alias unfathomably-smoke -cacerts -storepass changeit >/dev/null 2>&1; then
                keytool -delete -alias unfathomably-smoke -cacerts -storepass changeit >/dev/null
            fi
            keytool -importcert -noprompt -trustcacerts -alias unfathomably-smoke -file /usr/local/share/ca-certificates/unfathomably-smoke.crt -cacerts -storepass changeit >/dev/null
            exec java -Djna.library.path=/opt/smithereen --module-path /opt/smithereen/smithereen.jar:/opt/smithereen/lib -m smithereen.server/smithereen.SmithereenApplication /usr/local/etc/config.properties' \
        >/dev/null
}

wait_smithereen() {
    for _ in $(seq 1 150); do
        if curl -fsS "$GTS_BASE/" >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
    done

    docker logs "$GTS_CONTAINER" >&2 || true
    fail "Timed out waiting for stock Smithereen"
}

initialize_smithereen_admin() {
    require_command script
    printf '%s\n%s\n%s\n' \
        "$SMITHEREEN_EMAIL" "$SMITHEREEN_PASSWORD" "$SMITHEREEN_PASSWORD" |
        timeout 45 script -qfec \
            "docker exec -it $GTS_CONTAINER java -jar /opt/smithereen/smithereen.jar /usr/local/etc/config.properties init_admin" \
            /dev/null >/dev/null
}

smithereen_login() {
    local response csrf

    curl -sS -o /dev/null -c "$SMITHEREEN_COOKIE_JAR" \
        --data-urlencode "username=$SMITHEREEN_EMAIL" \
        --data-urlencode "password=$SMITHEREEN_PASSWORD" \
        "$GTS_BASE/account/login"
    response="$(curl -fsS -b "$SMITHEREEN_COOKIE_JAR" "$GTS_BASE/feed")"
    csrf="$(printf '%s' "$response" | sed -n 's/.*"csrf":"\([^"]*\)".*/\1/p' | head -n 1)"
    [ -n "$csrf" ] || fail "Could not authenticate the stock Smithereen administrator"
    printf '%s\n' "$csrf"
}

create_smithereen_group() {
    local csrf="$1"
    local headers="$WORK_DIR/create-group.headers"

    curl -sS -D "$headers" -o /dev/null -b "$SMITHEREEN_COOKIE_JAR" \
        --data-urlencode "csrf=$csrf" \
        --data-urlencode 'name=Unfathomably Smithereen Interop' \
        --data-urlencode 'description=Stock Smithereen board interoperability test.' \
        "$GTS_BASE/my/groups/create"
    grep -q '^HTTP/.* 302' "$headers" || fail "Stock Smithereen did not create the test group"
}

configure_smithereen_group() {
    local csrf="$1"
    local group_actor board_state

    curl -fsS -o /dev/null -b "$SMITHEREEN_COOKIE_JAR" \
        --data-urlencode "csrf=$csrf" \
        --data-urlencode 'name=Unfathomably Smithereen Interop' \
        --data-urlencode 'username=club1' \
        --data-urlencode 'about=Stock Smithereen board interoperability test.' \
        --data-urlencode 'website=' \
        --data-urlencode 'access=OPEN' \
        --data-urlencode 'wallState=ENABLED_OPEN' \
        --data-urlencode 'photosState=ENABLED_RESTRICTED' \
        --data-urlencode 'boardState=ENABLED_OPEN' \
        "$GTS_BASE/groups/1/saveGeneral"

    # Smithereen may return either an empty redirect or a WebDeltaResponse,
    # depending on request headers. The actor document is the authoritative
    # proof that the form persisted the permission needed by this lane.
    group_actor="$(smithereen_actor /groups/1)"
    board_state="$(json_get_optional "$group_actor" featureState.board)"
    [ "$board_state" = 'sm:Open' ] ||
        fail "Stock Smithereen did not enable remote board-topic creation"
}

smithereen_actor() {
    curl -fsS -H 'Accept: application/activity+json' "$GTS_BASE$1"
}

resolve_be_account() {
    local result
    result="$(curl -fsS -G -H 'Accept: application/json' \
        -H "Authorization: Bearer $2" --data-urlencode "q=$1" \
        --data-urlencode 'resolve=true' --data-urlencode 'type=accounts' \
        "$BE_BASE/api/v2/search")"
    json_get "$result" accounts.0.id
}

resolve_be_group() {
    local result

    result="$(http_form GET \
        "$BE_BASE/api/v1/groups/lookup?uri=$(urlencode "$1")" "$2" 200)"
    json_get "$result" id
}

stock_url() {
    printf '%s\n' "${1/https:\/\/$GTS_HOST/$GTS_BASE}"
}

wait_stock_collection_contains() {
    local actor_path="$1" collection_field="$2" needle="$3" message="$4"
    local actor collection_url body first

    for _ in $(seq 1 90); do
        actor="$(smithereen_actor "$actor_path" 2>/dev/null || true)"
        collection_url="$(json_get_optional "$actor" "$collection_field")"

        if [ -n "$collection_url" ]; then
            body="$(curl -fsS -H 'Accept: application/activity+json' \
                "$(stock_url "$collection_url")" 2>/dev/null || true)"
            printf '%s' "$body" | grep -Fq "$needle" && return 0

            first="$(json_get_optional "$body" first)"
            if [ -n "$first" ]; then
                body="$(curl -fsS -H 'Accept: application/activity+json' \
                    "$(stock_url "$first")" 2>/dev/null || true)"
                printf '%s' "$body" | grep -Fq "$needle" && return 0
            fi
        fi
        sleep 2
    done

    fail "$message"
}

wait_stock_album_state() {
    local album_ap_id="$1" expected_count="$2" message="$3"
    local count

    for _ in $(seq 1 90); do
        count="$(docker exec "$MYSQL_CONTAINER" mysql -uroot "-p$MYSQL_PASSWORD" \
            smithereen -Nse \
            "SELECT COUNT(*) FROM photo_albums WHERE ap_id='$album_ap_id'" 2>/dev/null || true)"

        if [ "$count" = "$expected_count" ]; then
            return 0
        fi

        sleep 2
    done

    fail "$message"
}

wait_stock_album_title() {
    local album_ap_id="$1" expected_title="$2" message="$3"
    local title

    for _ in $(seq 1 90); do
        title="$(docker exec "$MYSQL_CONTAINER" mysql -uroot "-p$MYSQL_PASSWORD" \
            smithereen -Nse \
            "SELECT title FROM photo_albums WHERE ap_id='$album_ap_id' LIMIT 1" \
            2>/dev/null || true)"

        [ "$title" = "$expected_title" ] && return 0
        sleep 2
    done

    fail "$message"
}

wait_stock_wall_post_state() {
    local post_ap_id="$1" expected_count="$2" message="$3"
    local count

    for _ in $(seq 1 90); do
        count="$(docker exec "$MYSQL_CONTAINER" mysql -uroot "-p$MYSQL_PASSWORD" \
            smithereen -Nse \
            "SELECT COUNT(*) FROM wall_posts WHERE ap_id='$post_ap_id'" 2>/dev/null || true)"

        [ "$count" = "$expected_count" ] && return 0
        sleep 2
    done

    fail "$message"
}

wait_stock_wall_post_text() {
    local post_ap_id="$1" needle="$2" message="$3"
    local text

    for _ in $(seq 1 90); do
        text="$(docker exec "$MYSQL_CONTAINER" mysql -uroot "-p$MYSQL_PASSWORD" \
            smithereen -Nse \
            "SELECT text FROM wall_posts WHERE ap_id='$post_ap_id' LIMIT 1" \
            2>/dev/null || true)"

        printf '%s' "$text" | grep -Fq "$needle" && return 0
        sleep 2
    done

    fail "$message"
}

wait_stock_wall_like_count() {
    local post_ap_id="$1" expected_count="$2" message="$3"
    local count

    for _ in $(seq 1 90); do
        count="$(docker exec "$MYSQL_CONTAINER" mysql -uroot "-p$MYSQL_PASSWORD" \
            smithereen -Nse \
            "SELECT COUNT(*) FROM likes WHERE object_id=(SELECT id FROM wall_posts WHERE ap_id='$post_ap_id' LIMIT 1)" \
            2>/dev/null || true)"

        [ "$count" = "$expected_count" ] && return 0
        sleep 2
    done

    fail "$message"
}

wait_stock_collection_absent() {
    local actor_path="$1" collection_field="$2" needle="$3" message="$4"
    local actor collection_url body first first_body stable=0

    for _ in $(seq 1 90); do
        actor="$(smithereen_actor "$actor_path" 2>/dev/null || true)"
        collection_url="$(json_get_optional "$actor" "$collection_field")"

        if [ -n "$collection_url" ]; then
            body="$(curl -fsS -H 'Accept: application/activity+json' \
                "$(stock_url "$collection_url")" 2>/dev/null || true)"
            first="$(json_get_optional "$body" first)"
            first_body=""

            if [ -n "$first" ]; then
                first_body="$(curl -fsS -H 'Accept: application/activity+json' \
                    "$(stock_url "$first")" 2>/dev/null || true)"
            fi

            if printf '%s\n%s' "$body" "$first_body" | grep -Fq "$needle"; then
                stable=0
            elif [ -n "$body" ]; then
                stable=$((stable + 1))
                [ "$stable" -ge 3 ] && return 0
            fi
        fi
        sleep 2
    done

    fail "$message"
}

wait_be_board_topic() {
    local needle="$1"

    for _ in $(seq 1 90); do
        if docker exec "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atqc \
            "SELECT 1 FROM objects WHERE data->>'type'='BoardTopic' AND data->>'name'='$needle' LIMIT 1" |
            grep -qx 1; then
            return 0
        fi
        sleep 2
    done

    fail "Unfathomably did not ingest Smithereen's authoritative BoardTopic"
}

stock_board_topic_id() {
    local title="$1" topic_id

    for _ in $(seq 1 90); do
        topic_id="$(docker exec "$MYSQL_CONTAINER" mysql -uroot "-p$MYSQL_PASSWORD" \
            smithereen -Nse \
            "SELECT id FROM board_topics WHERE title='$title' LIMIT 1" \
            2>/dev/null || true)"
        [ -n "$topic_id" ] && printf '%s' "$topic_id" && return 0
        sleep 2
    done

    fail "Stock Smithereen did not expose the requested board topic identity"
}

wait_stock_board_topic_title() {
    local topic_id="$1" expected_title="$2" message="$3"
    local title

    for _ in $(seq 1 90); do
        title="$(docker exec "$MYSQL_CONTAINER" mysql -uroot "-p$MYSQL_PASSWORD" \
            smithereen -Nse \
            "SELECT title FROM board_topics WHERE id=$topic_id LIMIT 1" \
            2>/dev/null || true)"
        [ "$title" = "$expected_title" ] && return 0
        sleep 2
    done

    fail "$message"
}

wait_stock_board_topic_state() {
    local topic_id="$1" expected_count="$2" message="$3"
    local count

    for _ in $(seq 1 90); do
        count="$(docker exec "$MYSQL_CONTAINER" mysql -uroot "-p$MYSQL_PASSWORD" \
            smithereen -Nse \
            "SELECT COUNT(*) FROM board_topics WHERE id=$topic_id" \
            2>/dev/null || true)"
        [ "$count" = "$expected_count" ] && return 0
        sleep 2
    done

    fail "$message"
}

wait_stock_board_comment_state() {
    local comment_ap_id="$1" expected_count="$2" message="$3"
    local count

    for _ in $(seq 1 90); do
        count="$(docker exec "$MYSQL_CONTAINER" mysql -uroot "-p$MYSQL_PASSWORD" \
            smithereen -Nse \
            "SELECT COUNT(*) FROM comments WHERE ap_id='$comment_ap_id'" \
            2>/dev/null || true)"
        [ "$count" = "$expected_count" ] && return 0
        sleep 2
    done

    fail "$message"
}

run_smithereen_smoke() {
    local csrf user_actor group_actor user_id group_account_id group_id
    local wall_text wall_updated_text wall_post wall_post_id wall_post_uri
    local wall_reply_text wall_reply wall_reply_id wall_reply_uri
    local album_title album_updated_title album_payload album_update_payload album album_id album_uri
    local topic_title topic_payload topic topic_id stock_topic_id
    local rename_topic_title rename_updated_title rename_payload rename_update_payload
    local rename_topic rename_topic_id rename_stock_topic_id
    local board_reply board_reply_id board_reply_uri

    require_command jq
    prepare_smithereen_native_frontend
    prepare_smoke_tls
    write_be_secret
    write_proxy_configs
    write_smithereen_config

    log "Creating isolated Smithereen federation network"
    docker rm -f -v "$GTS_PROXY_CONTAINER" "$GTS_CONTAINER" "$MYSQL_CONTAINER" \
        "$BE_PROXY_CONTAINER" "$BE_CONTAINER" "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    docker volume rm "$GTS_VOLUME" "$MYSQL_VOLUME" >/dev/null 2>&1 || true
    # Smithereen rejects remote fetch targets that resolve to RFC1918 space.
    # Use IANA's isolated benchmarking range so the stock SSRF guard remains
    # enabled while both disposable peers can still resolve one another.
    docker network create --subnet "${SMITHEREEN_QA_SUBNET:-198.18.42.0/24}" "$NETWORK" >/dev/null

    docker run -d --name "$BE_DB_CONTAINER" --network "$NETWORK" \
        -e POSTGRES_PASSWORD="$BE_DB_PASSWORD" "$POSTGRES_IMAGE" >/dev/null
    wait_postgres
    prepare_database
    start_mysql
    initialize_smithereen_schema

    log "Starting digest-pinned stock Smithereen"
    start_smithereen
    start_gts_proxy
    wait_smithereen
    initialize_smithereen_admin
    csrf="$(smithereen_login)"
    create_smithereen_group "$csrf"
    configure_smithereen_group "$csrf"

    user_actor="$(smithereen_actor /users/1)"
    group_actor="$(smithereen_actor /groups/1)"
    json_assert "$user_actor" \
        "data.get('type') == 'Person' and isinstance(data.get('wall'), str) and isinstance(data.get('photoAlbums'), str) and isinstance(data.get('endpoints', {}).get('collectionSimpleQuery'), str)" \
        "Stock Smithereen user actor omitted its native collection capabilities"
    json_assert "$group_actor" \
        "data.get('type') == 'Group' and isinstance(data.get('boardTopics'), str)" \
        "Stock Smithereen group actor omitted its board collection"

    log "Migrating and starting Unfathomably"
    migrate_and_create_be_user alice "alice@$BE_HOST"
    start_be
    start_be_proxy
    wait_be
    ALICE_TOKEN="$(create_be_token alice)"

    user_id="$(resolve_be_account "https://$GTS_HOST/users/1" "$ALICE_TOKEN")"
    group_account_id="$(resolve_be_account "https://$GTS_HOST/groups/1" "$ALICE_TOKEN")"
    group_id="$(resolve_be_group "https://$GTS_HOST/groups/1" "$ALICE_TOKEN")"
    [ -n "$user_id" ] || fail "Unfathomably did not resolve the stock Smithereen user"
    [ -n "$group_account_id" ] || fail "Unfathomably did not resolve the stock Smithereen group account"
    [ -n "$group_id" ] || fail "Unfathomably did not resolve the stock Smithereen group"
    http_form POST "$BE_BASE/api/v1/accounts/$user_id/follow" "$ALICE_TOKEN" 200 >/dev/null
    wait_stock_collection_contains /users/1 followers \
        "https://$BE_HOST/users/alice" \
        "Stock Smithereen did not accept Unfathomably's person follow"
    http_form POST "$BE_BASE/api/v1/accounts/$group_account_id/follow" "$ALICE_TOKEN" 200 >/dev/null
    wait_stock_collection_contains /groups/1 members \
        "https://$BE_HOST/users/alice" \
        "Stock Smithereen did not retain Unfathomably's Group membership"

    log "Testing public Smithereen group wall lifecycle"
    wall_text="Smithereen wall post $(basename "$WORK_DIR")"
    wall_post="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$wall_text" "group_id=$group_id")"
    wall_post_id="$(json_get "$wall_post" id)"
    wall_post_uri="$(json_get "$wall_post" uri)"
    wait_stock_wall_post_state "$wall_post_uri" 1 \
        "Stock Smithereen did not retain Unfathomably's Group wall post"

    wall_updated_text="Updated Smithereen wall post $(basename "$WORK_DIR")"
    http_form PUT "$BE_BASE/api/v1/statuses/$wall_post_id" "$ALICE_TOKEN" 200 \
        "status=$wall_updated_text" >/dev/null
    wait_stock_wall_post_text "$wall_post_uri" "$wall_updated_text" \
        "Stock Smithereen did not apply Unfathomably's Group wall edit"

    wall_reply_text="Smithereen wall reply $(basename "$WORK_DIR")"
    wall_reply="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$wall_reply_text" "in_reply_to_id=$wall_post_id")"
    wall_reply_id="$(json_get "$wall_reply" id)"
    wall_reply_uri="$(json_get "$wall_reply" uri)"
    wait_stock_wall_post_state "$wall_reply_uri" 1 \
        "Stock Smithereen did not retain Unfathomably's Group wall reply"

    http_form POST "$BE_BASE/api/v1/statuses/$wall_post_id/favourite" \
        "$ALICE_TOKEN" 200 >/dev/null
    wait_stock_wall_like_count "$wall_post_uri" 1 \
        "Stock Smithereen did not retain Unfathomably's Group wall like"
    http_form POST "$BE_BASE/api/v1/statuses/$wall_post_id/unfavourite" \
        "$ALICE_TOKEN" 200 >/dev/null
    wait_stock_wall_like_count "$wall_post_uri" 0 \
        "Stock Smithereen retained Unfathomably's removed Group wall like"

    http_form DELETE "$BE_BASE/api/v1/statuses/$wall_reply_id" "$ALICE_TOKEN" 200 >/dev/null
    wait_stock_wall_post_state "$wall_reply_uri" 0 \
        "Stock Smithereen retained Unfathomably's deleted Group wall reply"
    http_form DELETE "$BE_BASE/api/v1/statuses/$wall_post_id" "$ALICE_TOKEN" 200 >/dev/null
    wait_stock_wall_post_state "$wall_post_uri" 0 \
        "Stock Smithereen retained Unfathomably's deleted Group wall post"

    log "Testing native PhotoAlbum delivery and deletion"
    album_title="Smithereen album $(basename "$WORK_DIR")"
    album_payload="$(jq -nc --arg title "$album_title" \
        --arg content "Album shared with @id1@$GTS_HOST" \
        --arg target "https://$GTS_HOST/users/1" \
        '{template:"smithereen_album",title:$title,content:$content,fields:{license:"CC BY 4.0",target_actor:$target},media_ids:[],visibility:"public"}')"
    album="$(http_json POST "$BE_BASE/api/v1/discovery/native-objects" "$ALICE_TOKEN" 200 "$album_payload")"
    album_id="$(json_get "$album" id)"
    album_uri="$(json_get "$album" uri)"
    wait_stock_album_state "$album_uri" 1 \
        "Stock Smithereen did not retain Unfathomably's PhotoAlbum"

    album_updated_title="Updated Smithereen album $(basename "$WORK_DIR")"
    album_update_payload="$(jq -nc --arg title "$album_updated_title" \
        --arg content 'Updated album description from Unfathomably.' \
        --arg target "https://$GTS_HOST/users/1" \
        '{template:"smithereen_album",title:$title,content:$content,fields:{license:"CC BY 4.0",target_actor:$target},media_ids:[],visibility:"public"}')"
    http_json PUT "$BE_BASE/api/v1/discovery/native-objects/$album_id" \
        "$ALICE_TOKEN" 200 "$album_update_payload" >/dev/null
    wait_stock_album_title "$album_uri" "$album_updated_title" \
        "Stock Smithereen did not apply Unfathomably's PhotoAlbum edit"

    http_form DELETE "$BE_BASE/api/v1/statuses/$album_id" "$ALICE_TOKEN" 200 >/dev/null
    wait_stock_album_state "$album_uri" 0 \
        "Stock Smithereen retained Unfathomably's deleted PhotoAlbum"

    log "Testing TopicCreationRequest and authoritative BoardTopic return"
    topic_title="Smithereen topic $(basename "$WORK_DIR")"
    topic_payload="$(jq -nc --arg title "$topic_title" \
        --arg content 'Opening post created through Unfathomably native Worlds.' \
        --arg target "https://$GTS_HOST/groups/1" \
        '{template:"smithereen_topic",title:$title,content:$content,fields:{target_group:$target},media_ids:[],visibility:"public"}')"
    topic="$(http_json POST "$BE_BASE/api/v1/discovery/native-objects" "$ALICE_TOKEN" 200 "$topic_payload")"
    topic_id="$(json_get "$topic" id)"
    [ -n "$topic_id" ] || fail "Unfathomably did not create the topic request entry"
    wait_stock_collection_contains /groups/1 boardTopics "$topic_title" \
        "Stock Smithereen did not create the requested board topic"
    wait_be_board_topic "$topic_title"

    stock_topic_id="$(stock_board_topic_id "$topic_title")"
    board_reply="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        'status=Reply created from Unfathomably inside the Smithereen board.' \
        "in_reply_to_id=$topic_id")"
    board_reply_id="$(json_get "$board_reply" id)"
    board_reply_uri="$(json_get "$board_reply" uri)"
    wait_stock_board_comment_state "$board_reply_uri" 1 \
        "Stock Smithereen did not retain Unfathomably's board-topic reply"

    http_form DELETE "$BE_BASE/api/v1/statuses/$board_reply_id" "$ALICE_TOKEN" 200 >/dev/null
    wait_stock_board_comment_state "$board_reply_uri" 0 \
        "Stock Smithereen retained Unfathomably's deleted board-topic reply"

    # Stock Smithereen 1.0.3 caches the new topic before writing its
    # first_comment_id. An immediate first-comment Delete is consequently
    # misclassified as an ordinary comment deletion and leaves an orphaned
    # board_topics row. Restarting only the stock application clears its cache
    # while preserving MySQL rows. The truststore setup is now restart-safe.
    # This peer limitation remains explicit below.
    smithereen_reset_topic_cache

    http_form DELETE "$BE_BASE/api/v1/statuses/$topic_id" "$ALICE_TOKEN" 200 >/dev/null
    wait_stock_board_topic_state "$stock_topic_id" 0 \
        "Stock Smithereen retained Unfathomably's deleted board topic"

    # Stock Smithereen 1.0.3 caches a partial native topic after handling an
    # embedded TopicRenameRequest. Deleting that same topic before its cache is
    # rebuilt trips its firstCommentID=0 bug. Exercise both supported operations
    # on independent topics so the matrix proves each wire contract while
    # keeping the peer defect visible in the final report.
    rename_topic_title="Smithereen rename source $(basename "$WORK_DIR")"
    rename_payload="$(jq -nc --arg title "$rename_topic_title" \
        --arg content 'A separate board topic used to prove native rename.' \
        --arg target "https://$GTS_HOST/groups/1" \
        '{template:"smithereen_topic",title:$title,content:$content,fields:{target_group:$target},media_ids:[],visibility:"public"}')"
    rename_topic="$(http_json POST "$BE_BASE/api/v1/discovery/native-objects" \
        "$ALICE_TOKEN" 200 "$rename_payload")"
    rename_topic_id="$(json_get "$rename_topic" id)"
    wait_stock_collection_contains /groups/1 boardTopics "$rename_topic_title" \
        "Stock Smithereen did not create the topic used for rename coverage"
    wait_be_board_topic "$rename_topic_title"
    rename_stock_topic_id="$(stock_board_topic_id "$rename_topic_title")"

    rename_updated_title="Renamed Smithereen topic $(basename "$WORK_DIR")"
    rename_update_payload="$(jq -nc --arg title "$rename_updated_title" \
        --arg content 'A separate board topic used to prove native rename.' \
        --arg target "https://$GTS_HOST/groups/1" \
        '{template:"smithereen_topic",title:$title,content:$content,fields:{target_group:$target},media_ids:[],visibility:"public"}')"
    http_json PUT "$BE_BASE/api/v1/discovery/native-objects/$rename_topic_id" \
        "$ALICE_TOKEN" 200 "$rename_update_payload" >/dev/null
    wait_stock_board_topic_title "$rename_stock_topic_id" "$rename_updated_title" \
        "Stock Smithereen did not apply Unfathomably's TopicRenameRequest"

    run_smithereen_native_workflow "$group_id"

    log "Testing Smithereen relationship cleanup"
    http_form POST "$BE_BASE/api/v1/accounts/$group_account_id/unfollow" \
        "$ALICE_TOKEN" 200 >/dev/null
    wait_stock_collection_absent /groups/1 members \
        "https://$BE_HOST/users/alice" \
        "Stock Smithereen retained Unfathomably's removed Group membership"
    http_form POST "$BE_BASE/api/v1/accounts/$user_id/unfollow" \
        "$ALICE_TOKEN" 200 >/dev/null
    wait_stock_collection_absent /users/1 followers \
        "https://$BE_HOST/users/alice" \
        "Stock Smithereen retained Unfathomably's removed person follow"

    check_logs "$BE_CONTAINER" "Unfathomably"
    check_logs "$GTS_CONTAINER" "Smithereen"

    cat <<EOF

Smithereen federation smoke passed.

Covered against stock Smithereen image sha256:bd54349a31b5:
* actor wall, album, board, and collection-query capability discovery
* person follow/unfollow and public Group membership/unmembership
* Group wall create, edit, reply, like, unlike, and delete lifecycles
* native PhotoAlbum create, edit, and delete lifecycles
* public Group follow and membership negotiation
* TopicCreationRequest delivery to exactly one cached remote Group
* stock BoardTopic creation, reply, independent rename, reply delete, and topic delete after cache recovery
* authoritative BoardTopic delivery back into Unfathomably
* ordinary-browser album create/edit/delete and board create/reply/rename/delete
* independent native discussion contexts and live authenticated UI updates
* explicit stock 1.0.3 topic-creation and renamed-topic cache limitation coverage
EOF
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    run_smithereen_smoke
fi

# end of build_scripts/unfathomably-smithereen-smoke.sh
