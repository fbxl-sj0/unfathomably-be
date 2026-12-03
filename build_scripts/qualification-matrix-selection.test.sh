#!/usr/bin/env bash
#
# Project: Unfathomably qualification infrastructure
# File: qualification-matrix-selection.test.sh
# Purpose: exercise real matrix/release selection paths without launching peers.
# Responsibilities: independent case inventory, isolated tools, and exact TAP.
# This file does not prove stock federation, build images, or contact a server.
#

set -euo pipefail

SOURCE_DIR="${UNFATHOMABLY_MATRIX_TEST_SOURCE:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
# The fixture is shared only by this serial test process. Child commands receive
# an empty environment and fake build tools, so no credentials or real builders
# can leak in from the host. No test changes the source scripts themselves.
PARENT="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
FIXTURE="$(mktemp -d "$PARENT/unfathomably-matrix-selection.XXXXXX")"
FIXTURE_REAL="$(cd "$FIXTURE" && pwd -P)"
COMMAND_STATUS=0
CASE_NUMBER=0
CASE_FAILURES=0

cleanup() {
    if [ ! -d "$FIXTURE" ]; then
        return
    fi

    if [ -L "$FIXTURE" ] ||
       [ "$(cd "$FIXTURE" && pwd -P)" != "$FIXTURE_REAL" ] ||
       [[ "$FIXTURE_REAL" != "$PARENT"/unfathomably-matrix-selection.* ]]; then
        printf 'Refusing cleanup outside the owned fixture.\n' >&2
        return 1
    fi

    rm -rf -- "$FIXTURE_REAL"
}
trap cleanup EXIT

# ---------------------------------------------------------------------------
# Isolated command fixture
# ---------------------------------------------------------------------------

mkdir -p "$FIXTURE/bin" "$FIXTURE/be/build_scripts" "$FIXTURE/fe" "$FIXTURE/wide"
cp "$SOURCE_DIR/unfathomably-release-gate.sh" "$FIXTURE/be/build_scripts/"
cp "$SOURCE_DIR/unfathomably-wide-federation-smoke.sh" "$FIXTURE/wide/"
cp "$SOURCE_DIR/unfathomably-federation-selection.sh" "$FIXTURE/be/build_scripts/"
cp "$SOURCE_DIR/unfathomably-federation-selection.sh" "$FIXTURE/wide/"

cat > "$FIXTURE/be/mix.exs" <<'EOF'
version: version("3.8.0")
EOF
printf '{"version":"3.8.0"}\n' > "$FIXTURE/fe/package.json"

cat > "$FIXTURE/bin/node" <<'EOF'
#!/usr/bin/env bash
printf 'node-version\n' >> "$CALL_LOG"
printf '3.8.0'
EOF
cat > "$FIXTURE/bin/mix" <<'EOF'
#!/usr/bin/env bash
printf 'mix:%s\n' "$*" >> "$CALL_LOG"
EOF
cat > "$FIXTURE/bin/corepack" <<'EOF'
#!/usr/bin/env bash
printf 'corepack:%s\n' "$*" >> "$CALL_LOG"
EOF
chmod +x "$FIXTURE/bin/node" "$FIXTURE/bin/mix" "$FIXTURE/bin/corepack"

# This expectation is independent of the command output. The established lanes
# plus the wide dispatcher must all be represented before release is claimed.
default_scripts=()
while IFS= read -r script; do
    default_scripts+=("$script")
done < <(
    sed -n '/^FEDERATION_SCRIPTS_DEFAULT=(/,/^)/{
        s/^[[:space:]]*"\(build_scripts\/[^\"]*\)"$/\1/p
    }' "$SOURCE_DIR/unfathomably-release-gate.sh"
)

local_matrix_adapters=(
    activitypods activityrelay bonfire-valueflows bookwyrm castling discourse
    dokieli fedigroups flohmarkt forgefed friendica funkwhale gancio ghost
    gotosocial hollo hubzilla ibis iceshrimp lemmy loops manyfold mastodon mbin
    misskey mitra mobilizon mutual-aid neodb nodebb owncast peertube piefed
    pixelfed postmarks sharkey smithereen snac takahe vervis wafrn wanderer
    wordpress writefreely xwiki zenpub
)

public_matrix_targets=(peertube nodebb discourse fedigroups hubzilla friendica)

write_peer() {
    cat > "$1" <<'EOF'
#!/usr/bin/env bash
name="${BASH_SOURCE[0]##*/}"
printf 'peer:%s\n' "$name" >> "$CALL_LOG"
if [ "$name" = "unfathomably-bonfire-valueflows-smoke.sh" ]; then
    printf '%s\n' "${UF_FAKE_BONFIRE_PROVENANCE-NATIVE_PEER_PROVENANCE platform=bonfire-valueflows peer=stock stock_evidence=passed}"
fi

if [ "$name" = "${UF_FAKE_FAIL_PEER:-}" ]; then
    exit 23
fi
EOF
}

for script in "${default_scripts[@]}"; do
    write_peer "$FIXTURE/be/$script"
done
write_peer "$FIXTURE/be/build_scripts/custom-smoke.sh"
write_peer "$FIXTURE/be/build_scripts/unfathomably-native-workflow-contract-audit.sh"
for directory in "$FIXTURE/be/build_scripts" "$FIXTURE/wide"; do
    cat > "$directory/unfathomably-smoke-image.sh" <<'EOF'
#!/usr/bin/env bash
printf 'image\n' >> "$CALL_LOG"
EOF
done
write_peer "$FIXTURE/wide/unfathomably-bookwyrm-smoke.sh"
write_peer "$FIXTURE/wide/unfathomably-neodb-smoke.sh"

run_fixture() {
    COMMAND_STATUS=0
    rm -f -- "$FIXTURE/calls"
    env -i PATH="$FIXTURE/bin:/usr/bin:/bin" HOME="$FIXTURE" \
        BE_ROOT="$FIXTURE/be" FE_ROOT="$FIXTURE/fe" CALL_LOG="$FIXTURE/calls" \
        RELEASE_GATE_LOG_DIR="$FIXTURE/release-logs" FEDERATION_WIDE_REPORT_DIR="$FIXTURE/reports" \
        "$@" > "$FIXTURE/output" 2>&1 || COMMAND_STATUS=$?
}

expect_status() {
    if [ "$COMMAND_STATUS" != "$1" ]; then
        printf '# Expected exit %s, received %s.\n' "$1" "$COMMAND_STATUS" >&2
        sed 's/^/# /' "$FIXTURE/output" >&2
        return 1
    fi
}

expect_no_build() {
    if [ -f "$FIXTURE/calls" ] && grep -q '^image$' "$FIXTURE/calls"; then
        printf '# Invalid selection reached the image builder.\n' >&2
        return 1
    fi
}

expect_no_release_claim() {
    if grep -q '^ready to release$' "$FIXTURE/output"; then
        printf '# Scoped work was incorrectly declared release-ready.\n' >&2
        return 1
    fi
}

invalid_csv() {
    local status=0
    unfathomably_selection_csv "$1" TEST_SELECTION > "$FIXTURE/output" 2>&1 || status=$?
    [ "$status" = 64 ]
}

. "$SOURCE_DIR/unfathomably-federation-selection.sh"

# ---------------------------------------------------------------------------
# Stable case registration and assertions
# ---------------------------------------------------------------------------

case_ids=(
    platform_csv_normalizes_ascii_names
    platform_csv_preserves_multiline_members
    platform_csv_rejects_embedded_newline_name
    platform_csv_rejects_duplicate_after_newline
    platform_csv_rejects_empty_selection
    platform_csv_rejects_blank_member
    platform_csv_rejects_case_duplicate
    platform_csv_rejects_trailing_separator
    platform_csv_rejects_unsafe_name
    platform_csv_rejects_excessive_count
    switch_rejects_non_boolean
    wide_matrix_rejects_disabled_lanes
    wide_matrix_rejects_empty_local
    wide_matrix_rejects_duplicate_local
    wide_matrix_rejects_unknown_local
    wide_matrix_plan_preserves_selection
    wide_matrix_public_plan_needs_no_token
    wide_matrix_rejects_invalid_switch_before_build
    release_gate_defaults_cover_all_52_matrix_lanes
    release_gate_rejects_empty_selection_before_build
    release_gate_rejects_duplicate_selection_before_build
    release_gate_rejects_glob_selection_before_build
    release_gate_subset_is_not_release_ready
    release_gate_accepts_complete_selection
    release_gate_preserves_newline_selection
    release_gate_preserves_selected_peer_failure
    release_gate_requires_bonfire_stock_receipt
    release_gate_rejects_bonfire_patched_receipt
    release_gate_rejects_duplicate_bonfire_receipt
    release_gate_rejects_failed_bonfire_with_stock_receipt
    release_gate_requires_bonfire_stock_receipt_through_path_alias
    release_gate_rejects_invalid_skip_before_build
)

check_case() {
    local value status i

    case "$1" in
        platform_csv_normalizes_ascii_names)
            value="$(unfathomably_selection_csv ' BookWyrm , NEOdb ' TEST_SELECTION)" || return
            [ "$value" = 'bookwyrm,neodb' ]
            ;;
        platform_csv_preserves_multiline_members)
            value="$(unfathomably_selection_csv $' BookWyrm ,\n NEOdb \n' TEST_SELECTION)" || return
            [ "$value" = 'bookwyrm,neodb' ]
            ;;
        platform_csv_rejects_embedded_newline_name) invalid_csv $'bookwyrm\nneodb' ;;
        platform_csv_rejects_duplicate_after_newline) invalid_csv $'bookwyrm,\nBOOKWYRM' ;;
        platform_csv_rejects_empty_selection) invalid_csv '   ' ;;
        platform_csv_rejects_blank_member) invalid_csv 'bookwyrm, ,neodb' ;;
        platform_csv_rejects_case_duplicate) invalid_csv 'bookwyrm, BOOKWYRM' ;;
        platform_csv_rejects_trailing_separator) invalid_csv 'bookwyrm, ' ;;
        platform_csv_rejects_unsafe_name) invalid_csv '../bookwyrm' ;;
        platform_csv_rejects_excessive_count)
            value=p0
            for ((i = 1; i < 129; i++)); do value+=",p$i"; done
            invalid_csv "$value"
            ;;
        switch_rejects_non_boolean)
            status=0
            unfathomably_selection_boolean TEST_SWITCH 2 > "$FIXTURE/output" 2>&1 || status=$?
            [ "$status" = 64 ]
            ;;
        wide_matrix_rejects_disabled_lanes)
            run_fixture env FEDERATION_WIDE_LOCAL_ADAPTERS=0 FEDERATION_WIDE_PUBLIC_AUDIT=0 \
                bash "$FIXTURE/wide/unfathomably-wide-federation-smoke.sh"
            expect_status 64 && expect_no_build
            ;;
        wide_matrix_rejects_empty_local)
            run_fixture env FEDERATION_WIDE_LOCAL_PLATFORMS='   ' \
                bash "$FIXTURE/wide/unfathomably-wide-federation-smoke.sh" --local-only
            expect_status 64 && expect_no_build
            ;;
        wide_matrix_rejects_duplicate_local)
            run_fixture env FEDERATION_WIDE_LOCAL_PLATFORMS='bookwyrm, BOOKWYRM' \
                bash "$FIXTURE/wide/unfathomably-wide-federation-smoke.sh" --local-only
            expect_status 64 && expect_no_build
            ;;
        wide_matrix_rejects_unknown_local)
            run_fixture env FEDERATION_WIDE_LOCAL_PLATFORMS='not-a-peer' \
                bash "$FIXTURE/wide/unfathomably-wide-federation-smoke.sh" --local-only
            expect_status 64 && expect_no_build
            ;;
        wide_matrix_plan_preserves_selection)
            run_fixture bash "$FIXTURE/wide/unfathomably-wide-federation-smoke.sh" \
                --local-only --local-platforms ' BookWyrm , NEOdb ' --validate-plan
            expect_status 0 && expect_no_build &&
                grep -Fq '"plan_only":true' "$FIXTURE/output" &&
                grep -Fq '"local_platforms":"bookwyrm,neodb"' "$FIXTURE/output" &&
                [ ! -d "$FIXTURE/reports" ]
            ;;
        wide_matrix_public_plan_needs_no_token)
            run_fixture bash "$FIXTURE/wide/unfathomably-wide-federation-smoke.sh" \
                --public-only --platforms peertube --validate-plan
            expect_status 0 && expect_no_build &&
                grep -Fq '"public_platforms":"peertube"' "$FIXTURE/output"
            ;;
        wide_matrix_rejects_invalid_switch_before_build)
            run_fixture env FEDERATION_WIDE_LOCAL_ADAPTERS=2 FEDERATION_WIDE_PUBLIC_AUDIT=0 \
                bash "$FIXTURE/wide/unfathomably-wide-federation-smoke.sh"
            expect_status 64 && expect_no_build
            ;;
        release_gate_defaults_cover_all_52_matrix_lanes)
            local plan_local plan_public peer script total_lanes required_script found
            local -A selected_local=()
            local -A selected_public=()

            for required_script in \
                build_scripts/two-instance-federation-smoke.sh \
                build_scripts/be-fe-pleroma-smoke.sh \
                build_scripts/unfathomably-federation-safety-smoke.sh \
                build_scripts/unfathomably-protocol-bridges-smoke.sh \
                build_scripts/unfathomably-wide-federation-smoke.sh; do
                found=0
                for script in "${default_scripts[@]}"; do
                    if [ "$script" = "$required_script" ]; then
                        found=1
                        break
                    fi
                done
                [ "$found" = 1 ] || return 1
            done

            run_fixture bash "$FIXTURE/wide/unfathomably-wide-federation-smoke.sh" \
                --local-only --validate-plan
            expect_status 0 && expect_no_build || return 1
            plan_local="$(sed -n 's/.*"local_platforms":"\([^"]*\)".*/\1/p' "$FIXTURE/output")"
            [ -n "$plan_local" ] || return 1
            IFS=',' read -r -a wide_selection <<< "$plan_local"

            for peer in "${wide_selection[@]}"; do
                selected_local["$peer"]=1
            done

            for script in "${default_scripts[@]}"; do
                case "$script" in
                    build_scripts/unfathomably-wide-federation-smoke.sh|\
                    build_scripts/unfathomably-federation-safety-smoke.sh|\
                    build_scripts/unfathomably-protocol-bridges-smoke.sh)
                        continue
                        ;;
                    build_scripts/unfathomably-*-smoke.sh)
                        peer="${script#build_scripts/unfathomably-}"
                        peer="${peer%-smoke.sh}"
                        selected_local["$peer"]=1
                        ;;
                esac
            done

            [ "${#local_matrix_adapters[@]}" = 46 ] || return 1
            [ "${#selected_local[@]}" = "${#local_matrix_adapters[@]}" ] || return 1
            for peer in "${local_matrix_adapters[@]}"; do
                [ "${selected_local[$peer]:-}" = 1 ] || return 1
            done

            run_fixture bash "$FIXTURE/wide/unfathomably-wide-federation-smoke.sh" \
                --public-only --validate-plan
            expect_status 0 && expect_no_build || return 1
            plan_public="$(sed -n 's/.*"public_platforms":"\([^"]*\)".*/\1/p' "$FIXTURE/output")"
            [ -n "$plan_public" ] || return 1
            IFS=',' read -r -a public_selection <<< "$plan_public"
            for peer in "${public_selection[@]}"; do
                selected_public["$peer"]=1
            done

            [ "${#public_matrix_targets[@]}" = 6 ] || return 1
            [ "${#selected_public[@]}" = "${#public_matrix_targets[@]}" ] || return 1
            for peer in "${public_matrix_targets[@]}"; do
                [ "${selected_public[$peer]:-}" = 1 ] || return 1
            done

            total_lanes=$(( ${#local_matrix_adapters[@]} + ${#public_matrix_targets[@]} ))
            [ "$total_lanes" = 52 ]
            ;;
        release_gate_rejects_empty_selection_before_build)
            run_fixture env RELEASE_GATE_FEDERATION_SCRIPTS=$' \n\t ' \
                bash "$FIXTURE/be/build_scripts/unfathomably-release-gate.sh"
            expect_status 64 && expect_no_build && expect_no_release_claim
            ;;
        release_gate_rejects_duplicate_selection_before_build)
            run_fixture env RELEASE_GATE_FEDERATION_SCRIPTS="${default_scripts[0]} ${default_scripts[0]}" \
                bash "$FIXTURE/be/build_scripts/unfathomably-release-gate.sh"
            expect_status 64 && expect_no_build
            ;;
        release_gate_rejects_glob_selection_before_build)
            run_fixture env RELEASE_GATE_FEDERATION_SCRIPTS='build_scripts/*smoke.sh' \
                bash "$FIXTURE/be/build_scripts/unfathomably-release-gate.sh"
            expect_status 64 && expect_no_build
            ;;
        release_gate_subset_is_not_release_ready)
            run_fixture env RELEASE_GATE_FEDERATION_SCRIPTS='build_scripts/custom-smoke.sh' \
                bash "$FIXTURE/be/build_scripts/unfathomably-release-gate.sh"
            expect_status 2 && expect_no_release_claim &&
                grep -q '^peer:custom-smoke.sh$' "$FIXTURE/calls"
            ;;
        release_gate_accepts_complete_selection)
            run_fixture bash "$FIXTURE/be/build_scripts/unfathomably-release-gate.sh"
            expect_status 0 && grep -q '^ready to release$' "$FIXTURE/output" &&
                [ "$(grep -c '^peer:.*smoke.sh$' "$FIXTURE/calls")" = "${#default_scripts[@]}" ]
            ;;
        release_gate_preserves_newline_selection)
            value="$(printf '%s\n' "${default_scripts[@]}")"
            run_fixture env RELEASE_GATE_FEDERATION_SCRIPTS="$value" \
                bash "$FIXTURE/be/build_scripts/unfathomably-release-gate.sh"
            expect_status 0 && grep -q '^ready to release$' "$FIXTURE/output"
            ;;
        release_gate_preserves_selected_peer_failure)
            run_fixture env RELEASE_GATE_FEDERATION_SCRIPTS='build_scripts/custom-smoke.sh' \
                UF_FAKE_FAIL_PEER=custom-smoke.sh \
                bash "$FIXTURE/be/build_scripts/unfathomably-release-gate.sh"
            expect_status 23 && expect_no_release_claim
            ;;
        release_gate_requires_bonfire_stock_receipt|release_gate_rejects_bonfire_patched_receipt|release_gate_rejects_duplicate_bonfire_receipt)
            local stock_marker='NATIVE_PEER_PROVENANCE platform=bonfire-valueflows peer=stock stock_evidence=passed'
            local patched_marker='NATIVE_PEER_PROVENANCE platform=bonfire-valueflows peer=patched_reference stock_evidence=failed'
            local marker diagnostic
            case "$1" in
                release_gate_requires_bonfire_stock_receipt)
                    marker=
                    diagnostic='Bonfire peer provenance result count: expected 1, received 0'
                    ;;
                release_gate_rejects_bonfire_patched_receipt)
                    marker="$patched_marker"
                    diagnostic='peer=patched_reference'
                    ;;
                release_gate_rejects_duplicate_bonfire_receipt)
                    marker="$patched_marker"$'\n'"$stock_marker"
                    diagnostic='Bonfire peer provenance result count: expected 1, received 2'
                    ;;
            esac
            run_fixture env UF_FAKE_BONFIRE_PROVENANCE="$marker" \
                bash "$FIXTURE/be/build_scripts/unfathomably-release-gate.sh"
            expect_status 1 && expect_no_release_claim &&
                grep -Fq "$diagnostic" "$FIXTURE/output" &&
                ! grep -q '^mix:' "$FIXTURE/calls"
            ;;
        release_gate_rejects_failed_bonfire_with_stock_receipt)
            run_fixture env UF_FAKE_FAIL_PEER=unfathomably-bonfire-valueflows-smoke.sh \
                bash "$FIXTURE/be/build_scripts/unfathomably-release-gate.sh"
            expect_status 23 && expect_no_release_claim
            ;;
        release_gate_requires_bonfire_stock_receipt_through_path_alias)
            run_fixture env UF_FAKE_BONFIRE_PROVENANCE= \
                RELEASE_GATE_FEDERATION_SCRIPTS='./build_scripts/unfathomably-bonfire-valueflows-smoke.sh' \
                bash "$FIXTURE/be/build_scripts/unfathomably-release-gate.sh"
            expect_status 1 && expect_no_release_claim &&
                grep -Fq 'Bonfire peer provenance result count: expected 1, received 0' "$FIXTURE/output"
            ;;

        release_gate_rejects_invalid_skip_before_build)
            run_fixture env RELEASE_GATE_SKIP_FEDERATION=2 \
                bash "$FIXTURE/be/build_scripts/unfathomably-release-gate.sh"
            expect_status 64 && expect_no_build
            ;;
        *) return 64 ;;
    esac
}

selected_cases=("${case_ids[@]}")
if [ -n "${UNFATHOMABLY_MATRIX_TEST_CASES:-}" ]; then
    value="$(unfathomably_selection_csv "$UNFATHOMABLY_MATRIX_TEST_CASES" TEST_CASES)"
    IFS=',' read -r -a selected_cases <<< "$value"
    for selected in "${selected_cases[@]}"; do
        found=0
        for registered in "${case_ids[@]}"; do
            if [ "$selected" = "$registered" ]; then found=1; break; fi
        done
        if [ "$found" != 1 ]; then
            printf 'Unknown selected test case: %s\n' "$selected" >&2
            exit 64
        fi
    done
fi

printf 'TAP version 13\n1..%s\n' "${#selected_cases[@]}"
for case_id in "${selected_cases[@]}"; do
    CASE_NUMBER=$((CASE_NUMBER + 1))
    if check_case "$case_id"; then
        printf 'ok %s - %s\n' "$CASE_NUMBER" "$case_id"
    else
        CASE_FAILURES=$((CASE_FAILURES + 1))
        printf 'not ok %s - %s\n' "$CASE_NUMBER" "$case_id"
    fi
done

[ "$CASE_FAILURES" = 0 ]

# end of qualification-matrix-selection.test.sh
