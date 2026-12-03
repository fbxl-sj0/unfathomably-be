#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-native-workflow-contract-audit.sh
#
# Purpose:
#
#   Verify that every specialized federation lane declares one honest,
#   machine-readable native workflow result before an expensive release
#   matrix is started.
#
# Responsibilities:
#
#   * require one four-layer result marker per specialized platform
#   * require a separate local-origination result for authoring claims
#   * reject missing, duplicate, malformed, or unexpectedly changed results
#   * reject success wording in lanes whose native interoperability failed
#
# This file intentionally does NOT contain:
#
#   * stock peer execution
#   * runtime claims derived from source inspection alone
#   * exceptions that convert a failed native workflow into a passing lane
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

node "$SCRIPT_DIR/unfathomably-native-workflow-contract-test.cjs"

#
# These expectations are deliberately explicit. A platform changes state only
# after its stock harness and human workflow have been repaired or a measured
# stock limitation has been demonstrated. Generic ActivityPub success is not
# enough to promote a specialized native lane.
#
NATIVE_WORKFLOW_CONTRACTS=(
    'activitypods|unfathomably-activitypods-smoke.sh|passed|passed|passed|passed|passed|passed|passed|create-local-project,file-local-project-issue,recover-from-simultaneous-issue-change,resolve-local-project-issue,reopen-local-project-issue,discuss-project-in-context'
    'bookwyrm|unfathomably-bookwyrm-smoke.sh|passed|passed|passed|passed|passed|passed|passed|add-to-shelf-without-posting,track-progress-without-posting,publish-deliberate-review'
    'castling|unfathomably-castling-smoke.sh|passed|passed|passed|passed|passed|passed|passed|choose-opponent-and-send-challenge,select-legal-move-on-board,reject-stale-board-move'
    'bonfire-valueflows|unfathomably-bonfire-valueflows-stock.sh|passed|passed|passed|passed|passed|not_tested|not_tested|create-offer-with-plain-language-editor,save-without-posting,respond-in-context,manage-coordination-lifecycle,delete-coordination-item'
    'flohmarkt|unfathomably-flohmarkt-smoke.sh|passed|passed|passed|passed|passed|passed|passed|publish-photo-listing,save-without-posting,message-seller-with-context,manage-saved-listing'
    'forgefed|unfathomably-forgefed-smoke.sh|unsupported|unsupported|passed|passed|passed|unsupported|not_tested|create-local-project,file-local-project-issue,resolve-local-project-issue,reopen-local-project-issue,delete-local-project-issue,delete-local-project'
    'funkwhale|unfathomably-funkwhale-smoke.sh|passed|passed|passed|passed|passed|passed|passed|create-music-library,select-owned-music-library,publish-audio-with-upload-editor,edit-audio-metadata,delete-audio,follow-publisher,unfollow-publisher,play-track-in-local-player,favourite-through-visible-status,unfavourite-through-visible-status'
    'gancio|unfathomably-gancio-smoke.sh|passed|passed|passed|passed|passed|passed|passed|create-event-from-calendar-editor,edit-event-from-calendar-editor,delete-event,add-event-to-calendar,like-event,unlike-event,discuss-event'
    'ghost|unfathomably-ghost-smoke.sh|passed|passed|passed|passed|passed|passed|passed|publish-long-form-article,edit-long-form-article,delete-long-form-article'
    'manyfold|unfathomably-manyfold-smoke.sh|passed|passed|passed|passed|passed|passed|passed|inspect-model-geometry,track-print-state-without-posting,publish-model-with-upload-editor'
    'mobilizon|unfathomably-mobilizon-smoke.sh|passed|passed|passed|passed|passed|not_tested|not_tested|create-event-from-calendar-editor,edit-event-from-calendar-editor,delete-event,add-event-to-calendar,attend-event,leave-event,discuss-event'
    'mutual-aid|unfathomably-mutual-aid-smoke.sh|passed|passed|passed|passed|passed|not_tested|not_tested|create-offer-with-plain-language-editor,save-without-posting,respond-to-coordination-item-with-natural-action,respond-in-context,manage-coordination-lifecycle,delete-coordination-item'
    'neodb|unfathomably-neodb-smoke.sh|passed|passed|passed|passed|passed|passed|passed|add-to-list-without-posting,rate-and-track-without-posting,publish-deliberate-review,remove-from-library'
    'owncast|unfathomably-owncast-smoke.sh|passed|passed|passed|passed|unsupported|unsupported|unsupported|play-in-local-player,retry-reaction-after-visible-error,concurrent-reaction,react-through-visible-status,unreact-through-visible-status'
    'peertube|unfathomably-peertube-smoke.sh|passed|passed|passed|passed|passed|passed|passed|publish-video-with-upload-editor,edit-video-details,delete-video,follow-channel,leave-channel,play-video-in-local-player,like-through-visible-status,unlike-through-visible-status,dislike-through-visible-status,undislike-through-visible-status,reply-through-visible-status'
    'pixelfed|unfathomably-pixelfed-smoke.sh|passed|passed|passed|passed|passed|passed|passed|publish-photo,edit-photo-caption,open-photo-lightbox,follow-photographer,unfollow-photographer,retry-reaction-after-visible-error,concurrent-reaction,favourite-through-visible-status,unfavourite-through-visible-status,reply-through-visible-status'
    'wanderer|unfathomably-wanderer-smoke.sh|passed|passed|passed|passed|passed|passed|passed|download-gpx,inspect-local-map,track-route-without-posting,reject-invalid-route-file-and-retry,import-and-publish-gpx-route,edit-published-route,remove-route-from-library'
)

DIMENSIONED_LIFECYCLE_CONTRACTS=(
    'activitypods|passed|passed|passed|passed|passed|passed'
    'bookwyrm|passed|passed|passed|passed|passed|passed'
    'bonfire-valueflows|passed|passed|passed|passed|passed|passed'
    'castling|passed|not_supported|passed|passed|not_supported|passed'
    'flohmarkt|passed|passed|passed|passed|passed|passed'
    'forgefed|passed|passed|not_supported|not_supported|passed|not_supported'
    'funkwhale|passed|passed|passed|passed|passed|passed'
    'gancio|passed|passed|passed|passed|passed|passed'
    'ghost|passed|not_supported|passed|passed|passed|passed'
    'manyfold|passed|passed|passed|passed|passed|passed'
    'mobilizon|passed|passed|passed|passed|passed|passed'
    'mutual-aid|passed|passed|passed|passed|passed|passed'
    'neodb|passed|passed|passed|passed|passed|passed'
    'owncast|passed|not_supported|passed|passed|not_supported|passed'
    'peertube|passed|passed|passed|passed|passed|passed'
    'pixelfed|passed|passed|passed|passed|not_supported|passed'
    'wanderer|passed|passed|passed|passed|passed|passed'
)

failures=0
origin_passed=0
origin_incomplete=0
origin_runtime_gated=0
local_authoring_passed=0
stock_origin_passed=0
origin_lifecycle_passed=0
lifecycle_dimensions_complete=0
lifecycle_dimensions_incomplete=0

report_failure() {
    printf 'native workflow contract failure: %s\n' "$*" >&2
    failures=$((failures + 1))
}

validate_runtime_origin_gate() {
    local platform="$1"
    local script_path="$2"
    local stock_variable="$3"
    local lifecycle_variable="$4"
    local stock_default stock_pass lifecycle_default lifecycle_result

    stock_default="$(tr -d '\r' <"$script_path" | grep -En "^[[:space:]]*${stock_variable}=\"?not_tested\"?$" | cut -d: -f1 | sed -n '1p' || true)"
    stock_pass="$(tr -d '\r' <"$script_path" | grep -En "^[[:space:]]*${stock_variable}=\"?passed\"?$" | cut -d: -f1 | sed -n '1p' || true)"
    lifecycle_default="$(tr -d '\r' <"$script_path" | grep -En "^[[:space:]]*${lifecycle_variable}=\"?not_tested\"?$" | cut -d: -f1 | sed -n '1p' || true)"
    lifecycle_result="$(tr -d '\r' <"$script_path" | grep -En "^[[:space:]]*${lifecycle_variable}=\"?(passed|partial)\"?$" | cut -d: -f1 | sed -n '1p' || true)"

    if [ -z "$stock_default" ] || [ -z "$stock_pass" ]; then
        report_failure "$platform does not conservatively gate stock application-state promotion"
    elif [ "$stock_pass" -le "$stock_default" ]; then
        report_failure "$platform promotes stock application state before initializing its runtime gate"
    fi

    if [ -z "$lifecycle_default" ] || [ -z "$lifecycle_result" ]; then
        report_failure "$platform does not conservatively gate stock lifecycle promotion"
    elif [ "$lifecycle_result" -le "$lifecycle_default" ]; then
        report_failure "$platform promotes stock lifecycle before initializing its runtime gate"
    fi
}

validate_runtime_human_gate() {
    local platform="$1"
    local script_path="$2"
    local human_variable="$3"
    local human_default human_pass

    human_default="$(tr -d '\r' <"$script_path" | grep -En "^[[:space:]]*${human_variable}=\"?failed\"?$" | cut -d: -f1 | sed -n '1p' || true)"
    human_pass="$(tr -d '\r' <"$script_path" | grep -En "^[[:space:]]*${human_variable}=\"?passed\"?$" | cut -d: -f1 | sed -n '1p' || true)"

    if [ -z "$human_default" ] || [ -z "$human_pass" ]; then
        report_failure "$platform does not conservatively gate its human workflow result"
    elif [ "$human_pass" -le "$human_default" ]; then
        report_failure "$platform promotes its human workflow before initializing the runtime gate"
    fi
}

for contract in "${NATIVE_WORKFLOW_CONTRACTS[@]}"; do
    IFS='|' read -r platform script_name wire remote_state human_workflow lifecycle \
        local_authoring stock_origin_state origin_lifecycle required_direct_tasks <<<"$contract"

    script_path="$SCRIPT_DIR/$script_name"
    marker_prefix="NATIVE_WORKFLOW_RESULT platform=$platform "
    expected_marker="$marker_prefix"'wire='"$wire"' remote_application_state='"$remote_state"' human_workflow='"$human_workflow"' lifecycle='"$lifecycle"
    origin_marker_prefix="NATIVE_ORIGINATION_RESULT platform=$platform "
    expected_origin_marker="$origin_marker_prefix"'local_authoring='"$local_authoring"' stock_application_state='"$stock_origin_state"' lifecycle='"$origin_lifecycle"

    if [ ! -f "$script_path" ]; then
        report_failure "$platform is missing $script_name"
        continue
    fi

    marker_count="$(grep -F -c "$marker_prefix" "$script_path" || true)"

    if [ "$marker_count" != "1" ]; then
        report_failure "$platform declares $marker_count result markers; expected exactly one"
        continue
    fi

    origin_marker_count="$(grep -F -c "$origin_marker_prefix" "$script_path" || true)"

    runtime_stock_variable=""
    runtime_lifecycle_variable=""
    runtime_human_variable=""
    runtime_local_authoring="passed"
    expected_runtime_marker="$expected_marker"

    case "$platform" in
        bonfire-valueflows)
            runtime_stock_variable="BONFIRE_ORIGIN_STOCK_STATE"
            runtime_lifecycle_variable="BONFIRE_ORIGIN_LIFECYCLE"
            runtime_human_variable="BONFIRE_HUMAN_WORKFLOW"
            runtime_local_authoring="\$BONFIRE_HUMAN_WORKFLOW"
            expected_runtime_marker="${marker_prefix}wire=\$BONFIRE_NATIVE_OUTBOUND remote_application_state=\$BONFIRE_ORIGIN_STOCK_STATE human_workflow=\$BONFIRE_HUMAN_WORKFLOW lifecycle=\$BONFIRE_ORIGIN_LIFECYCLE"
            ;;
        funkwhale)
            runtime_stock_variable="FW_LOCAL_STOCK_STATE"
            runtime_lifecycle_variable="FW_LOCAL_LIFECYCLE"
            ;;
        mobilizon)
            runtime_stock_variable="MOBILIZON_ORIGIN_STOCK_STATE"
            runtime_lifecycle_variable="MOBILIZON_ORIGIN_LIFECYCLE"
            ;;
        mutual-aid)
            runtime_stock_variable="MUTUAL_AID_ORIGIN_STOCK_STATE"
            runtime_lifecycle_variable="MUTUAL_AID_ORIGIN_LIFECYCLE"
            ;;
        peertube)
            runtime_stock_variable="PEERTUBE_ORIGIN_STOCK_STATE"
            runtime_lifecycle_variable="PEERTUBE_ORIGIN_LIFECYCLE"
            ;;
    esac

    if ! grep -Fq "$expected_runtime_marker" "$script_path"; then
        report_failure "$platform does not declare the expected four-layer result: $expected_runtime_marker"
    fi

    if [ -n "$runtime_human_variable" ]; then
        validate_runtime_human_gate "$platform" "$script_path" "$runtime_human_variable"
    fi

    if [ -n "$runtime_stock_variable" ]; then
        expected_runtime_origin_marker="${origin_marker_prefix}local_authoring=$runtime_local_authoring stock_application_state=\$$runtime_stock_variable lifecycle=\$$runtime_lifecycle_variable"
        validate_runtime_origin_gate \
            "$platform" \
            "$script_path" \
            "$runtime_stock_variable" \
            "$runtime_lifecycle_variable"
        origin_runtime_gated=$((origin_runtime_gated + 1))
    else
        expected_runtime_origin_marker="$expected_origin_marker"
    fi

    if [ "$origin_marker_count" != "1" ]; then
        report_failure "$platform declares $origin_marker_count origination markers; expected exactly one"
    elif ! grep -Fq "$expected_runtime_origin_marker" "$script_path"; then
        report_failure "$platform does not declare the expected origination result: $expected_runtime_origin_marker"
    fi

    if [ "$local_authoring" = "passed" ] &&
       [ "$stock_origin_state" = "passed" ] &&
       [ "$origin_lifecycle" = "passed" ]; then
        origin_passed=$((origin_passed + 1))
    else
        origin_incomplete=$((origin_incomplete + 1))
    fi

    [ "$local_authoring" != "passed" ] || local_authoring_passed=$((local_authoring_passed + 1))
    [ "$stock_origin_state" != "passed" ] || stock_origin_passed=$((stock_origin_passed + 1))
    [ "$origin_lifecycle" != "passed" ] || origin_lifecycle_passed=$((origin_lifecycle_passed + 1))

    if [ "$stock_origin_state" = "passed" ] && [ "$local_authoring" != "passed" ]; then
        report_failure "$platform passes stock origination state without a passing local authoring workflow"
    fi

    if [ "$origin_lifecycle" = "passed" ] && [ "$stock_origin_state" != "passed" ]; then
        report_failure "$platform passes origination lifecycle without passing stock application state"
    fi

    marker_line="$(grep -Fn "$marker_prefix" "$script_path" | cut -d: -f1)"

    if [ "$human_workflow" = "passed" ] || [ "$local_authoring" = "passed" ]; then
        evidence_marker_line="$marker_line"
        workflow_claim="human workflow"

        if [ "$human_workflow" != "passed" ]; then
            evidence_marker_line="$(grep -Fn "$origin_marker_prefix" "$script_path" | cut -d: -f1)"
            workflow_claim="local authoring workflow"
        fi

        workflow_sources=("$script_path")

        while IFS= read -r driver_name; do
            [ -n "$driver_name" ] || continue

            driver_path="$SCRIPT_DIR/$driver_name"

            if [ ! -f "$driver_path" ]; then
                report_failure "$platform references missing browser driver $driver_name"
                continue
            fi

            workflow_sources+=("$driver_path")
        done < <(
            grep -Eo 'unfathomably-[a-z0-9-]+-workflow-browser[.]cjs' "$script_path" |
                sort -u || true
        )

        if [ -z "$required_direct_tasks" ]; then
            report_failure "$platform has no required human task contract"
        else
            IFS=',' read -ra task_contracts <<<"$required_direct_tasks"

            for required_task in "${task_contracts[@]}"; do
                if ! grep -Fq "$required_task" "${workflow_sources[@]}"; then
                    report_failure "$platform is missing required browser task $required_task"
                fi

                if ! grep -Fq "['$required_task'," \
                    "$SCRIPT_DIR/unfathomably-native-workflow-contract.cjs"; then
                    report_failure "$platform task $required_task has no natural-instrument contract"
                fi
            done
        fi

        if ! grep -Eq 'native_workflow_prepare_frontend|prepare_[[:alnum:]_]*frontend' "$script_path"; then
            report_failure "$platform passes its $workflow_claim without building the current frontend"
        fi

        if ! grep -Eq 'native_workflow_run_browser|run_[[:alnum:]_]*browser' "$script_path"; then
            report_failure "$platform passes its $workflow_claim without invoking a browser driver"
        else
            last_browser_line="$(
                grep -En 'native_workflow_run_browser|run_[[:alnum:]_]*browser' "$script_path" |
                    tail -n 1 |
                    cut -d: -f1
            )"

            if [ "$evidence_marker_line" -le "$last_browser_line" ]; then
                report_failure "$platform emits its $workflow_claim result before its final browser workflow"
            fi
        fi

        if ! grep -Eq 'createNativeWorkflowAudit' "${workflow_sources[@]}"; then
            report_failure "$platform passes its $workflow_claim without the shared browser error contract"
        fi

        if ! grep -Eq 'audit[.]directPass' "${workflow_sources[@]}"; then
            report_failure "$platform passes its $workflow_claim without a defining direct-manipulation action"
        fi

        if ! grep -Eq 'audit[.]requireNaturalInstrument' "${workflow_sources[@]}"; then
            report_failure "$platform passes its $workflow_claim without a visible domain instrument"
        fi
    fi

    if [ "$lifecycle" = "passed" ]; then
        last_log_check_line="$(
            grep -En 'check[_[:alnum:]]*logs|docker logs' "$script_path" |
                tail -n 1 |
                cut -d: -f1 || true
        )"

        if [ -z "$last_log_check_line" ]; then
            report_failure "$platform passes lifecycle without a final application log check"
        elif [ "$marker_line" -le "$last_log_check_line" ]; then
            report_failure "$platform emits its result before its final application log check"
        fi
    fi

    if [ "$wire" = "failed" ] ||
       [ "$remote_state" = "failed" ] ||
       [ "$human_workflow" = "failed" ] ||
       [ "$lifecycle" = "failed" ]; then
        if grep -Eiq 'federation smoke passed[.]|smoke passed[.]' "$script_path"; then
            report_failure "$platform reports a native failure but still prints a passing smoke summary"
        fi

        if ! tail -n +"$marker_line" "$script_path" |
             grep -Eq '^[[:space:]]*return 1([[:space:]]|$)'; then
            report_failure "$platform reports a native failure but returns successful process status"
        fi
    elif [ "$wire" != "passed" ] ||
         [ "$remote_state" != "passed" ] ||
         [ "$human_workflow" != "passed" ] ||
         [ "$lifecycle" != "passed" ]; then
        if grep -Eiq 'federation smoke passed[.]|smoke passed[.]' "$script_path"; then
            report_failure "$platform has explicit untested native work but still prints a passing smoke summary"
        fi
    fi
done

for workflow_contract in "${NATIVE_WORKFLOW_CONTRACTS[@]}"; do
    IFS='|' read -r workflow_platform _rest <<<"$workflow_contract"
    lifecycle_contract_count=0

    for lifecycle_contract in "${DIMENSIONED_LIFECYCLE_CONTRACTS[@]}"; do
        IFS='|' read -r lifecycle_platform _rest <<<"$lifecycle_contract"
        if [ "$lifecycle_platform" = "$workflow_platform" ]; then
            lifecycle_contract_count=$((lifecycle_contract_count + 1))
        fi
    done

    if [ "$lifecycle_contract_count" != "1" ]; then
        report_failure "$workflow_platform declares $lifecycle_contract_count dimensioned lifecycle contracts; expected exactly one"
    fi
done

for contract in "${DIMENSIONED_LIFECYCLE_CONTRACTS[@]}"; do
    IFS='|' read -r platform streaming edits errors retries deletes concurrency <<<"$contract"
    script_name=""
    workflow_lifecycle=""

    for workflow_contract in "${NATIVE_WORKFLOW_CONTRACTS[@]}"; do
        IFS='|' read -r workflow_platform workflow_script _wire _remote _human \
            declared_lifecycle _rest <<<"$workflow_contract"
        if [ "$workflow_platform" = "$platform" ]; then
            script_name="$workflow_script"
            workflow_lifecycle="$declared_lifecycle"
            break
        fi
    done

    if [ -z "$script_name" ]; then
        report_failure "$platform has dimensioned lifecycle expectations but no native workflow contract"
        continue
    fi

    expected_lifecycle="NATIVE_LIFECYCLE_RESULT platform=$platform streaming=$streaming edits=$edits errors=$errors retries=$retries deletes=$deletes concurrency=$concurrency"
    lifecycle_marker_count="$(grep -F -c "NATIVE_LIFECYCLE_RESULT platform=$platform " "$SCRIPT_DIR/$script_name" || true)"

    if [ "$lifecycle_marker_count" != "1" ]; then
        report_failure "$platform declares $lifecycle_marker_count dimensioned lifecycle markers; expected exactly one"
    elif ! grep -Fq "$expected_lifecycle" "$SCRIPT_DIR/$script_name"; then
        report_failure "$platform does not declare the expected dimensioned lifecycle result: $expected_lifecycle"
    fi

    if [ "$streaming" = "not_tested" ] ||
       [ "$edits" = "not_tested" ] ||
       [ "$errors" = "not_tested" ] ||
       [ "$retries" = "not_tested" ] ||
       [ "$deletes" = "not_tested" ] ||
       [ "$concurrency" = "not_tested" ]; then
        lifecycle_dimensions_incomplete=$((lifecycle_dimensions_incomplete + 1))

        if [ "$workflow_lifecycle" != "not_tested" ]; then
            report_failure "$platform claims aggregate lifecycle=$workflow_lifecycle while detailed lifecycle work remains not_tested"
        fi
    else
        lifecycle_dimensions_complete=$((lifecycle_dimensions_complete + 1))

        if [ "$workflow_lifecycle" != "passed" ]; then
            report_failure "$platform declares aggregate lifecycle=$workflow_lifecycle despite complete supported lifecycle evidence"
        fi
    fi
done

wide_matrix_script="$SCRIPT_DIR/unfathomably-wide-federation-smoke.sh"
bonfire_script="$SCRIPT_DIR/unfathomably-bonfire-valueflows-smoke.sh"

if ! grep -Fq "NATIVE_PEER_PROVENANCE platform=bonfire-valueflows peer=\$BONFIRE_PEER_PROVENANCE stock_evidence=" "$bonfire_script"; then
    report_failure "Bonfire ValueFlows does not expose peer provenance separately from workflow results"
fi

if ! grep -Fq 'BONFIRE_PEER_PROVENANCE="patched_reference"' "$bonfire_script"; then
    report_failure "Bonfire ValueFlows allows compatibility peer provenance to be promoted outside source review"
fi

bonfire_stock_script="$SCRIPT_DIR/unfathomably-bonfire-valueflows-stock.sh"
if ! grep -Fq 'exec bash "$SCRIPT_DIR/unfathomably-bonfire-valueflows-stock.sh"' "$bonfire_script"; then
    report_failure "Bonfire entry point does not select the published runner by default"
fi

if ! grep -Fq 'NATIVE_PEER_PROVENANCE platform=bonfire-valueflows peer=stock stock_evidence=passed' "$bonfire_stock_script"; then
    report_failure "Published Bonfire runner does not emit stock provenance"
fi

if grep -Fq 'Run an unmodified current Bonfire Cooperation instance' "$bonfire_script"; then
    report_failure "Bonfire ValueFlows still describes a compatibility-rewritten peer as unmodified stock"
fi

if ! grep -Fq 'NATIVE_ORIGINATION_RESULT ' "$wide_matrix_script" ||
   ! grep -Fq 'native_origination_capabilities' "$wide_matrix_script" ||
   ! grep -Fq 'origination_failed' "$wide_matrix_script" ||
   ! grep -Fq 'BROWSER_WORKFLOW_RESULT ' "$wide_matrix_script" ||
   ! grep -Fq 'browser_workflow_failed' "$wide_matrix_script" ||
   ! grep -Fq 'NATIVE_WORKFLOW_STREAM ' "$wide_matrix_script" ||
   ! grep -Fq 'stream_workflow_failed' "$wide_matrix_script" ||
   ! grep -Fq 'NATIVE_LIFECYCLE_RESULT ' "$wide_matrix_script" ||
   ! grep -Fq 'dimensioned_lifecycle_failed' "$wide_matrix_script"; then
    report_failure "the wide federation matrix does not enforce native origination evidence"
fi

if [ "$failures" -ne 0 ]; then
    printf '%s native workflow contract problem(s) found.\n' "$failures" >&2
    exit 1
fi

printf 'Native workflow contract audit passed for %s specialized lanes.\n' \
    "${#NATIVE_WORKFLOW_CONTRACTS[@]}"
printf 'Native origination ledger: %s complete; %s incomplete or failed.\n' \
    "$origin_passed" "$origin_incomplete"
printf 'Origination runtime gates declared: %s (static contract checks do not substitute for adapter runtime evidence).\n' \
    "$origin_runtime_gated"
printf 'Origination layers: local authoring %s/%s; stock state %s/%s; lifecycle %s/%s.\n' \
    "$local_authoring_passed" "${#NATIVE_WORKFLOW_CONTRACTS[@]}" \
    "$stock_origin_passed" "${#NATIVE_WORKFLOW_CONTRACTS[@]}" \
    "$origin_lifecycle_passed" "${#NATIVE_WORKFLOW_CONTRACTS[@]}"
printf 'Dimensioned lifecycle ledger: %s complete; %s still has explicit not-tested work.\n' \
    "$lifecycle_dimensions_complete" "$lifecycle_dimensions_incomplete"

# end of build_scripts/unfathomably-native-workflow-contract-audit.sh
