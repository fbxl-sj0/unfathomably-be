#!/usr/bin/env bash
# Project: Unfathomably native federation qualification
# File: unfathomably-smithereen-workflow.sh
# Purpose: Make ordinary-user album and board workflows part of the stock lane.
# Responsibilities: Reuse one pinned FE artifact, drive visible controls and
# compare their effects with unmodified stock application state.
# This file does not seed peer SQL, patch the peer or create production posts.

# shellcheck source-path=SCRIPTDIR
# shellcheck source=unfathomably-native-workflow-browser.sh
source "$SCRIPT_DIR/unfathomably-native-workflow-browser.sh"

SMITHEREEN_FE_CONTAINER="qa-${PREFIX}-fe"
SMITHEREEN_FE_DIST="$WORK_DIR/native-frontend/dist"

prepare_smithereen_native_frontend() {
    local fe_root
    fe_root="${UNFATHOMABLY_SMOKE_FE_ROOT:-${FE_ROOT:-$BE_ROOT/../unfathomably-fe}}"
    native_workflow_prepare_frontend "$fe_root" "$WORK_DIR/native-frontend" "$SMITHEREEN_FE_DIST"
}

smithereen_reset_topic_cache() {
    # Stock 1.0.3 caches a newly created topic before writing first_comment_id.
    # Clear only its process cache before testing first-comment deletion. The
    # database and image remain unchanged; the stock limitation stays reported.
    docker restart "$GTS_CONTAINER" >/dev/null
    docker exec "$GTS_PROXY_CONTAINER" nginx -s reload
    wait_smithereen
}

smithereen_browser_action() {
    local action="$1" receipt="$2" status_id="$3" title="$4" body="$5" result

    export SMITHEREEN_ACTION="$action"
    export SMITHEREEN_TOKEN="$ALICE_TOKEN"
    export SMITHEREEN_GROUP_ID="$SMITHEREEN_NATIVE_GROUP_ID"
    export SMITHEREEN_GROUP_URI="https://$GTS_HOST/groups/1"
    export SMITHEREEN_SHARE_ACTOR="https://$GTS_HOST/users/1"
    export SMITHEREEN_STATUS_ID="$status_id"
    export SMITHEREEN_TITLE="$title"
    export SMITHEREEN_BODY="$body"

    if ! result="$(native_workflow_run_browser "$NETWORK" \
        "http://$SMITHEREEN_FE_CONTAINER:8080" \
        "$SCRIPT_DIR/unfathomably-smithereen-workflow-browser.cjs" \
        1.62.1 mcr.microsoft.com/playwright:v1.62.1-noble \
        --memory 768m \
        -e SMITHEREEN_ACTION -e SMITHEREEN_TOKEN -e SMITHEREEN_GROUP_ID \
        -e SMITHEREEN_GROUP_URI -e SMITHEREEN_SHARE_ACTOR \
        -e SMITHEREEN_STATUS_ID -e SMITHEREEN_TITLE -e SMITHEREEN_BODY)"; then
        fail "Smithereen ordinary-user workflow failed: $action"
    fi
    printf '%s\n' "$result" >"$WORK_DIR/native-browser-$receipt.json"
    printf '%s' "$result"
}

wait_smithereen_native_topic_association() {
    local status_id="$1" status

    for _ in $(seq 1 90); do
        status="$(http_form GET "$BE_BASE/api/v1/statuses/$status_id" "$ALICE_TOKEN" 200)"
        if printf '%s' "$status" | jq -e \
            --arg group "https://$GTS_HOST/groups/1" \
            --arg topics "https://$GTS_HOST/topics/" \
            '.pleroma.native.fields.target_group == $group and
             .pleroma.native.context != $group and
             (.pleroma.native.fields.target | type == "string" and startswith($topics))' \
            >/dev/null; then
            return 0
        fi
        sleep 1
    done
    fail "Native board topic did not retain its authoritative target and independent context"
}

run_smithereen_native_workflow() {
    local group_id="$1" marker result album_id album_uri topic_id stock_id
    local reply_uri delete_id delete_stock_id context descendant_id
    SMITHEREEN_NATIVE_GROUP_ID="$group_id"
    marker="$(basename "$WORK_DIR")"

    log "Testing ordinary-user Smithereen albums and board discussions"
    native_workflow_write_gateway "$WORK_DIR/native-frontend/gateway.conf" \
        "$BE_PROXY_CONTAINER" "$BE_HOST"
    native_workflow_start_frontend "$SMITHEREEN_FE_CONTAINER" "$NETWORK" \
        "$SMITHEREEN_FE_DIST" "$WORK_DIR/native-frontend/gateway.conf" "$NGINX_IMAGE"
    native_workflow_wait_frontend "$SMITHEREEN_FE_CONTAINER"

    result="$(smithereen_browser_action album-create album-create '' \
        "Native album $marker" 'An album created through ordinary visible controls.')"
    album_id="$(printf '%s' "$result" | jq -er '.status.id')"
    album_uri="$(printf '%s' "$result" | jq -er '.status.uri')"
    wait_stock_album_state "$album_uri" 1 "Stock did not receive the UI-created album"

    smithereen_browser_action album-edit album-edit "$album_id" \
        "Edited native album $marker" 'An edited description, not a content warning.' >/dev/null
    wait_stock_album_title "$album_uri" "Edited native album $marker" \
        "Stock did not receive the UI album title edit"
    smithereen_browser_action album-delete album-delete "$album_id" '' '' >/dev/null
    wait_stock_album_state "$album_uri" 0 "Stock retained the UI-deleted album"

    result="$(smithereen_browser_action topic-create topic-create '' \
        "Native discussion $marker" 'A discussion opened from its community.')"
    topic_id="$(printf '%s' "$result" | jq -er '.status.id')"
    wait_stock_collection_contains /groups/1 boardTopics "Native discussion $marker" \
        "Stock did not receive the UI-created board topic"
    wait_smithereen_native_topic_association "$topic_id"
    stock_id="$(stock_board_topic_id "Native discussion $marker")"

    result="$(smithereen_browser_action topic-reply topic-reply "$topic_id" '' \
        'A reply through the ordinary discussion composer.')"
    reply_uri="$(printf '%s' "$result" | jq -er '.status.uri')"
    descendant_id="$(printf '%s' "$result" | jq -er '.status.id')"
    wait_stock_board_comment_state "$reply_uri" 1 "Stock did not receive the UI board reply"
    context="$(http_form GET "$BE_BASE/api/v1/statuses/$topic_id/context" "$ALICE_TOKEN" 200)"
    json_assert "$context" \
        "[str(s.get('id')) for s in data.get('descendants', [])] == ['$descendant_id']" \
        "The native discussion included unrelated community topics"

    smithereen_browser_action topic-edit topic-edit "$topic_id" \
        "Renamed native discussion $marker" 'An edited discussion opening.' >/dev/null
    wait_stock_board_topic_title "$stock_id" "Renamed native discussion $marker" \
        "Stock did not receive the UI board title rename"

    # Keep rename and deletion on independent topics: stock also caches a
    # partial object after rename. Both native operations remain exercised.
    result="$(smithereen_browser_action topic-create deletion-topic-create '' \
        "Native deletion $marker" 'A separate topic for author-controlled deletion.')"
    delete_id="$(printf '%s' "$result" | jq -er '.status.id')"
    wait_stock_collection_contains /groups/1 boardTopics "Native deletion $marker" \
        "Stock did not create the UI topic used for deletion"
    wait_smithereen_native_topic_association "$delete_id"
    delete_stock_id="$(stock_board_topic_id "Native deletion $marker")"
    smithereen_reset_topic_cache
    smithereen_browser_action topic-delete topic-delete "$delete_id" '' '' >/dev/null
    wait_stock_board_topic_state "$delete_stock_id" 0 "Stock retained the UI-deleted board topic"

    log "Ordinary-user album and board-topic lifecycles passed against stock state"
}

# end of build_scripts/unfathomably-smithereen-workflow.sh
