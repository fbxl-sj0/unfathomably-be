#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-wide-federation-smoke.sh
#
# Purpose:
#
#   Run the broad platform federation lane across disposable stock peers and
#   public targets where a locally controlled peer is not available.
#
# Responsibilities:
#
#   * run the shared moderation and defederation safety contract
#   * exercise public target discovery, follow, content hydration,
#     favourite, unfavourite, and follow cleanup through Unfathomably
#   * run the locally controlled peer adapters, retain their full logs, and
#     preserve both remote-workflow and local-origination evidence
#   * optionally exercise reply and reply-delete against public targets
#   * record which full-matrix capabilities still require a local peer
#   * distinguish unsupported platform behavior from behavior that was
#     testable but not tested
#
# This file intentionally does NOT contain:
#
#   * production deployment logic
#   * private OAuth tokens
#   * hidden success for untested reverse-direction federation paths
#   * duplicated service setup that belongs in a platform adapter
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/unfathomably-federation-selection.sh"
PLAN_ONLY=0

BASE_URL="${FEDERATION_WIDE_BASE_URL:-https://social.fbxl.net}"
TOKEN="${FEDERATION_WIDE_TOKEN:-${FEDERATION_AUDIT_TOKEN:-}}"
PLATFORMS="${FEDERATION_WIDE_PLATFORMS:-peertube,nodebb,discourse,fedigroups,hubzilla,friendica}"
LIMIT="${FEDERATION_WIDE_LIMIT:-6}"
TIMEOUT="${FEDERATION_WIDE_TIMEOUT:-45}"
REPORT_DIR="${FEDERATION_WIDE_REPORT_DIR:-}"
REPORT_DIR_EXPLICIT=0
if [ -n "$REPORT_DIR" ]; then
    REPORT_DIR_EXPLICIT=1
fi
ACTIONS="${FEDERATION_WIDE_ACTIONS:-1}"
PUBLIC_REPLIES="${FEDERATION_WIDE_PUBLIC_REPLIES:-0}"
REQUIRE_FULL="${FEDERATION_WIDE_REQUIRE_FULL:-1}"
PUBLIC_EVIDENCE_DIR="${FEDERATION_WIDE_PUBLIC_EVIDENCE_DIR:-}"
CANDIDATE_SHA256="${FEDERATION_WIDE_CANDIDATE_SHA256:-}"
REQUIRE_NATIVE_WORKFLOWS="${FEDERATION_WIDE_REQUIRE_NATIVE_WORKFLOWS:-1}"
RUN_LOCAL_ADAPTERS="${FEDERATION_WIDE_LOCAL_ADAPTERS:-1}"
RUN_PUBLIC_AUDIT="${FEDERATION_WIDE_PUBLIC_AUDIT:-1}"
LOCAL_PLATFORMS="${FEDERATION_WIDE_LOCAL_PLATFORMS:-bookwyrm,forgefed,manyfold,ibis,neodb,wanderer,dokieli,flohmarkt,castling,bonfire-valueflows,zenpub,activitypods,mutual-aid,fedigroups,gancio,mobilizon,wordpress,xwiki,writefreely,snac,mitra,owncast,sharkey,wafrn,postmarks,hollo,ghost,loops,takahe,smithereen,activityrelay}"
LOCAL_KEEP_CONTAINERS="${FEDERATION_WIDE_KEEP_CONTAINERS:-0}"
LOCAL_SMOKE_PREFIX="${FEDERATION_WIDE_SMOKE_PREFIX:-unfathomably-wide}"
RUN_SAFETY="${FEDERATION_WIDE_SAFETY:-1}"
SAFETY_BE_IMAGE="${FEDERATION_WIDE_SAFETY_BE_IMAGE:-${UNFATHOMABLY_SMOKE_IMAGE:-${SMOKE_IMAGE:-unfathomably-elixir-smoke:otp29}}}"

adapter_script() {
    case "$1" in
        activitypods|activityrelay|bonfire-valueflows|bookwyrm|castling|discourse|dokieli|fedigroups|flohmarkt|forgefed|friendica|funkwhale|gancio|ghost|gotosocial|hollo|hubzilla|ibis|iceshrimp|lemmy|loops|manyfold|mastodon|mbin|misskey|mitra|mobilizon|mutual-aid|neodb|nodebb|owncast|peertube|piefed|pixelfed|postmarks|sharkey|smithereen|snac|takahe|vervis|wafrn|wanderer|wordpress|writefreely|xwiki|zenpub)
            printf '%s/unfathomably-%s-smoke.sh\n' "$SCRIPT_DIR" "$1"
            ;;
        *)
            return 1
            ;;
    esac
}

usage() {
    cat <<'EOF'
Usage:
  unfathomably-wide-federation-smoke.sh [options]

Options:
  --base-url URL          Unfathomably base URL. Default:
                          FEDERATION_WIDE_BASE_URL or https://social.fbxl.net.
  --token TOKEN           OAuth token with read/write/follow access. May also
                          be provided as FEDERATION_WIDE_TOKEN or
                          FEDERATION_AUDIT_TOKEN.
  --platforms CSV         Comma-separated platform list. Default:
                          peertube,nodebb,discourse,fedigroups,hubzilla,friendica.
  --limit N               Preview/status item limit per platform. Default: 6.
  --timeout SECONDS       HTTP timeout per request. Default: 45.
  --report-dir DIR        Directory for JSON and TSV reports.
  --local-platforms CSV   Comma-separated disposable peer adapters. Default:
                          bookwyrm,forgefed,manyfold,ibis,neodb,wanderer,dokieli,flohmarkt,castling,bonfire-valueflows,zenpub,activitypods,mutual-aid,fedigroups,gancio,mobilizon,
                          wordpress,xwiki,writefreely,snac,mitra,owncast,sharkey,
                          wafrn,postmarks,hollo,ghost,loops,takahe,smithereen,
                          activityrelay.
  --local-only            Run disposable local adapters without public targets.
  --public-only           Run the earlier public-target lane only.
  --no-safety             Skip the shared moderation/defederation contract.
  --keep-containers       Preserve local adapter containers after each run.
                          FEDERATION_WIDE_SMOKE_PREFIX selects a unique local
                          Docker prefix when multiple QA runs may overlap.
  --public-replies        Post and delete a reply against public remote targets.
                          This is disabled by default.
  --no-actions            Skip favourite/unfavourite checks.
  --allow-partial         Exit zero when public-target checks pass even though
                          reverse-direction full-matrix checks are not tested.
  --allow-wire-only       Do not require the four-layer ordinary-user workflow
                          result from specialized local adapters.
  --validate-plan        Validate selection without builders, tokens or reports.
  -h, --help              Show this help.

The wide local lane first runs the shared moderation and defederation safety
contract, then each selected locally controlled stock peer adapter. Those
adapters contain the service-specific setup and broad bidirectional operation
checks. Their supported and not_supported result lines are collected into a
local adapter matrix without duplicating the setup here.

The public-target portion is deliberately stricter than a resolver probe, but
it is limited by public-target access. For each platform it writes a matrix row for
discovery, follow, inbound remote content, local favourite/unfavourite,
optional local reply/delete, follow cleanup, reverse follow, reverse posting,
reverse comments, reverse reactions, reverse deletes, moderation, and modlog
visibility. Capabilities that require an authenticated local peer are marked
not_tested here and should be covered by the platform-specific Docker harnesses.

For an owned public peer, FEDERATION_WIDE_PUBLIC_EVIDENCE_DIR may select a
previously completed, hash-bound public/native run instead of contacting a
live target. FEDERATION_WIDE_CANDIDATE_SHA256 and the explicit per-platform
FEDERATION_WIDE_PEERTUBE_IDENTIFIER must match that evidence. This never
substitutes one instance for a curated target. See README-public-companion.md.

All 46 names accepted by --local-platforms dispatch to their authoritative
peer-specific Docker harness. The default list is the 31 newest adapters so
the older established lanes are not repeated in every ordinary invocation.
The public portion remains available for externally hosted targets. If a
platform cannot perform a capability, the matrix says unsupported. If a
capability cannot be exercised in the selected lane, the matrix says
not_tested and the public audit fails unless --allow-partial is used.
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --base-url)
            BASE_URL="${2:-}"
            shift 2
            ;;
        --token)
            TOKEN="${2:-}"
            shift 2
            ;;
        --platforms)
            PLATFORMS="${2:-}"
            shift 2
            ;;
        --limit)
            LIMIT="${2:-}"
            shift 2
            ;;
        --timeout)
            TIMEOUT="${2:-}"
            shift 2
            ;;
        --report-dir)
            REPORT_DIR="${2:-}"
            REPORT_DIR_EXPLICIT=1
            shift 2
            ;;
        --local-platforms)
            LOCAL_PLATFORMS="${2:-}"
            shift 2
            ;;
        --local-only)
            RUN_LOCAL_ADAPTERS=1
            RUN_PUBLIC_AUDIT=0
            shift
            ;;
        --public-only)
            RUN_LOCAL_ADAPTERS=0
            RUN_PUBLIC_AUDIT=1
            shift
            ;;
        --no-safety)
            RUN_SAFETY=0
            shift
            ;;
        --keep-containers)
            LOCAL_KEEP_CONTAINERS=1
            shift
            ;;
        --public-replies)
            PUBLIC_REPLIES=1
            shift
            ;;
        --no-actions)
            ACTIONS=0
            shift
            ;;
        --allow-partial)
            REQUIRE_FULL=0
            shift
            ;;
        --allow-wire-only)
            REQUIRE_NATIVE_WORKFLOWS=0
            shift
            ;;
        --validate-plan)
            PLAN_ONLY=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 64
            ;;
    esac
done

# Validate the entire plan before creating reports or starting builders.
for setting in RUN_LOCAL_ADAPTERS RUN_PUBLIC_AUDIT RUN_SAFETY ACTIONS PUBLIC_REPLIES REQUIRE_FULL REQUIRE_NATIVE_WORKFLOWS LOCAL_KEEP_CONTAINERS; do
    unfathomably_selection_boolean "$setting" "${!setting}"
done
if [ "$RUN_LOCAL_ADAPTERS" = 0 ] && [ "$RUN_PUBLIC_AUDIT" = 0 ]; then
    printf "At least one federation lane must be enabled.\n" >&2
    exit 64
fi
if [[ ! "$LOCAL_SMOKE_PREFIX" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]]; then
    printf 'Invalid local smoke prefix: %s\n' "$LOCAL_SMOKE_PREFIX" >&2
    exit 64
fi
if [ "$RUN_LOCAL_ADAPTERS" = 1 ]; then
    LOCAL_PLATFORMS="$(unfathomably_selection_csv "$LOCAL_PLATFORMS" FEDERATION_WIDE_LOCAL_PLATFORMS)"
    IFS=',' read -r -a LOCAL_PLATFORM_LIST <<< "$LOCAL_PLATFORMS"
    for platform in "${LOCAL_PLATFORM_LIST[@]}"; do
        if ! adapter_script "$platform" >/dev/null; then
            printf "Unknown local federation platform: %s\n" "$platform" >&2
            exit 64
        fi
    done
fi
if [ "$RUN_PUBLIC_AUDIT" = 1 ]; then
    PLATFORMS="$(unfathomably_selection_csv "$PLATFORMS" FEDERATION_WIDE_PLATFORMS)"
    IFS=',' read -r -a PLATFORM_LIST <<< "$PLATFORMS"
    for platform in "${PLATFORM_LIST[@]}"; do
        case "$platform" in
            peertube|nodebb|discourse|fedigroups|hubzilla|friendica) ;;
            *) printf "Unknown public federation platform: %s\n" "$platform" >&2; exit 64 ;;
        esac
    done
fi
if [ "$PLAN_ONLY" = 1 ]; then
    printf '{"schema":1,"plan_only":true,"local_platforms":"%s","public_platforms":"%s","local_enabled":%s,"public_enabled":%s}\n' "$LOCAL_PLATFORMS" "$PLATFORMS" "$RUN_LOCAL_ADAPTERS" "$RUN_PUBLIC_AUDIT"
    exit 0
fi
if [ "$RUN_PUBLIC_AUDIT" = "1" ] && [ -z "$TOKEN" ] && [ -z "$PUBLIC_EVIDENCE_DIR" ]; then
    cat >&2 <<'EOF'
FEDERATION_WIDE_TOKEN or FEDERATION_AUDIT_TOKEN is required.

Use a normal local test account token with read, write, and follow scopes.
The wide lane performs reversible follow and favourite checks by default.
EOF
    exit 64
fi

if [ "$REPORT_DIR_EXPLICIT" = "1" ]; then
    if [ -z "$REPORT_DIR" ]; then
        printf '%s\n' 'An explicit federation report directory must not be empty.' >&2
        exit 64
    fi

    if [ -L "$REPORT_DIR" ]; then
        printf 'Refusing symlinked federation report directory: %s\n' "$REPORT_DIR" >&2
        exit 73
    fi

    mkdir -p "$REPORT_DIR"

    if [ -n "$(find "$REPORT_DIR" -mindepth 1 -maxdepth 1 -print -quit)" ]; then
        printf 'Federation report directory already contains files: %s\n' "$REPORT_DIR" >&2
        exit 73
    fi
else
    report_parent="${TMPDIR:-/tmp}"

    if [ ! -d "$report_parent" ] || [ ! -w "$report_parent" ]; then
        printf 'Federation report parent is not a writable directory: %s\n' "$report_parent" >&2
        exit 73
    fi

    REPORT_DIR="$(mktemp -d "$report_parent/unfathomably-wide-federation-smoke.XXXXXXXX")" || {
        printf 'Could not create an isolated federation report directory under: %s\n' "$report_parent" >&2
        exit 73
    }
fi

if [ "$RUN_LOCAL_ADAPTERS" = "1" ]; then
    bash "$SCRIPT_DIR/unfathomably-smoke-image.sh"
fi

mkdir -p "$REPORT_DIR"

IFS=',' read -r -a PLATFORM_LIST <<< "$PLATFORMS"
IFS=',' read -r -a LOCAL_PLATFORM_LIST <<< "$LOCAL_PLATFORMS"

summary_file="$REPORT_DIR/summary.tsv"
matrix_file="$REPORT_DIR/full-matrix.tsv"
local_summary_file="$REPORT_DIR/local-adapter-summary.tsv"
local_matrix_file="$REPORT_DIR/local-adapter-matrix.tsv"

printf 'platform\tpublic_result\tresolved\tfollowed\titems\tnative_status\tactions\tfollow_cleanup\tfull_result\tnote\n' > "$summary_file"
printf 'platform\tcapability\tresult\tnote\n' > "$matrix_file"
printf 'platform\tresult\tlog\n' > "$local_summary_file"
printf 'platform\tresult\tcapability\n' > "$local_matrix_file"

failures=0

record_local_adapter() {
    local platform="$1"
    local result="$2"
    local output="$3"

    local stock_error=""

    # Wire-only runs still need the Bonfire stock receipt. Keep the resulting
    # diagnostic in the matrix row just like the native workflow diagnostics.
    if [ "$platform" = "bonfire-valueflows" ] && [ "$result" = "passed" ]; then
        stock_error="$(unfathomably_bonfire_stock_provenance "$output" 2>&1)" ||
            stock_error="${stock_error:-Could not read Bonfire stock peer proof}"
    fi


    python3 - "$platform" "$result" "$output" "$local_summary_file" "$local_matrix_file" "$REQUIRE_NATIVE_WORKFLOWS" "$stock_error" <<'PY'
import pathlib
import shlex
import sys

platform, result, output_path, summary_path, matrix_path, require_native, *stock_errors = sys.argv[1:]
output = pathlib.Path(output_path)
lines = output.read_text(encoding="utf-8", errors="replace").splitlines() if output.exists() else []
capabilities = []
native_workflow = {}
native_origination = {}
browser_workflows = []
stream_workflows = []
native_lifecycle = {}
native_workflow_markers = 0
native_origination_markers = 0
native_lifecycle_markers = 0
marker_errors = []


def marker_fields(line):
    # Result lines are qualification evidence. Never let a later field silently
    # overwrite an earlier failure, or a malformed quote lose the report row.
    fields = {}
    try:
        for token in shlex.split(line)[1:]:
            if "=" not in token:
                raise ValueError("result field has no equals sign")
            key, value = token.split("=", 1)
            if not key or key in fields:
                raise ValueError(f"empty or duplicate result field: {key}")
            fields[key] = value
    except ValueError as error:
        marker_errors.append(str(error))
        return {}
    return fields

native_platforms = {
    "activitypods",
    "bonfire-valueflows",
    "bookwyrm",
    "castling",
    "flohmarkt",
    "forgefed",
    "vervis",
    "funkwhale",
    "gancio",
    "manyfold",
    "mobilizon",
    "mutual-aid",
    "neodb",
    "owncast",
    "peertube",
    "pixelfed",
    "smithereen",
    "wanderer",
}

native_capabilities = {
    "wire": "native_wire_compatibility",
    "remote_application_state": "native_stock_peer_application_state",
    "human_workflow": "native_ordinary_user_workflow",
    "lifecycle": "native_lifecycle",
}

native_origination_capabilities = {
    "local_authoring": "native_local_authoring",
    "stock_application_state": "native_origin_stock_peer_application_state",
    "lifecycle": "native_origin_lifecycle",
}

dimensioned_lifecycle_platforms = {"castling", "wanderer"}

dimensioned_lifecycle_capabilities = {
    "streaming": "native_lifecycle_streaming",
    "edits": "native_lifecycle_edits",
    "errors": "native_lifecycle_errors",
    "retries": "native_lifecycle_retries",
    "deletes": "native_lifecycle_deletes",
    "concurrency": "native_lifecycle_concurrency",
}

prerequisite_platform = "activitypods" if platform == "mutual-aid" else None
prerequisite_results = {kind: [] for kind in ("workflow", "origination", "lifecycle", "browser", "stream")}


def record_prerequisite(kind, fields):
    # Composite adapters retain the provider's real qualification evidence.
    # It must neither inflate the selected adapter's result count nor stand in
    # for that adapter's own browser and lifecycle results.
    if require_native != "1":
        return
    if prerequisite_platform and fields.get("platform") == prerequisite_platform:
        prerequisite_results[kind].append(fields)
    else:
        marker_errors.append(f"unexpected {kind} result platform: {fields.get('platform', 'missing')}")


def marker_integer(fields, name):
    try:
        return int(fields.get(name, "-1"))
    except ValueError:
        return -1


for line in lines:
    stripped = line.strip()
    if stripped.startswith("* supported:"):
        capability = stripped.removeprefix("* supported:").strip()
        if capability:
            capabilities.append(("passed", capability))
        else:
            marker_errors.append("empty supported capability")
    elif stripped.startswith("* not_supported:"):
        capability = stripped.removeprefix("* not_supported:").strip()
        if capability:
            capabilities.append(("unsupported", capability))
        else:
            marker_errors.append("empty unsupported capability")
    elif stripped.startswith("* stock_limitation:"):
        note = stripped.removeprefix("* stock_limitation:").strip()
        capabilities.append(("unsupported", f"stock limitation: {note}"))
    elif stripped.startswith("NATIVE_WORKFLOW_RESULT "):
        fields = marker_fields(stripped)

        if fields.get("platform") == platform:
            native_workflow_markers += 1
            native_workflow = fields
        else:
            record_prerequisite("workflow", fields)
    elif stripped.startswith("NATIVE_ORIGINATION_RESULT "):
        fields = marker_fields(stripped)

        if fields.get("platform") == platform:
            native_origination_markers += 1
            native_origination = fields
        else:
            record_prerequisite("origination", fields)
    elif stripped.startswith("NATIVE_LIFECYCLE_RESULT "):
        fields = marker_fields(stripped)

        if fields.get("platform") == platform:
            native_lifecycle_markers += 1
            native_lifecycle = fields
        else:
            record_prerequisite("lifecycle", fields)
    elif stripped.startswith("BROWSER_WORKFLOW_RESULT "):
        fields = marker_fields(stripped)

        if fields.get("platform") == platform:
            browser_workflows.append(fields)
        else:
            record_prerequisite("browser", fields)
    elif stripped.startswith("NATIVE_WORKFLOW_STREAM "):
        fields = marker_fields(stripped)

        if fields.get("platform") == platform:
            stream_workflows.append(fields)
        else:
            record_prerequisite("stream", fields)

if require_native == "1" and prerequisite_platform:
    for kind, required in (
        ("workflow", native_capabilities),
        ("origination", native_origination_capabilities),
        ("lifecycle", dimensioned_lifecycle_capabilities),
    ):
        entries = prerequisite_results[kind]
        if len(entries) != 1:
            marker_errors.append(f"{prerequisite_platform} prerequisite {kind} count: expected 1, received {len(entries)}")
        elif any(entries[0].get(field) != "passed" for field in required):
            marker_errors.append(f"{prerequisite_platform} prerequisite {kind} did not pass every required field")

    if not prerequisite_results["browser"]:
        marker_errors.append(f"{prerequisite_platform} prerequisite has no browser audit")
    for browser in prerequisite_results["browser"]:
        positive = ("tasks", "direct_actions", "instrument_interactions", "natural_instruments", "websocket_connections", "stream_update_events")
        errors = ("browser_errors", "browser_warnings", "websocket_errors", "backend_5xx")
        if (browser.get("human_workflow") != "passed"
                or any(marker_integer(browser, field) < 1 for field in positive)
                or any(marker_integer(browser, field) != 0 for field in errors)):
            marker_errors.append(f"{prerequisite_platform} prerequisite browser audit failed or is incomplete")

    if not prerequisite_results["stream"]:
        marker_errors.append(f"{prerequisite_platform} prerequisite has no causal stream checkpoint")
    for stream in prerequisite_results["stream"]:
        if (stream.get("result") != "passed"
                or marker_integer(stream, "update_events") < 1
                or marker_integer(stream, "navigation_count") != 0):
            marker_errors.append(f"{prerequisite_platform} prerequisite stream checkpoint failed")

missing_explicit_results = False
if not capabilities:
    missing_explicit_results = result == "passed"
    note = "adapter exited successfully without explicit supported or not_supported capability lines" if missing_explicit_results else "adapter did not complete"
    capabilities.append(("failed", note))

if platform == "bonfire-valueflows" and result == "passed":
    stock_error = stock_errors[0] if len(stock_errors) == 1 else "No Bonfire stock proof verdict"
    if stock_error:
        marker_errors.append(stock_error)
    else:
        capabilities.append(("passed", "native_stock_peer_provenance"))

marker_failed = bool(marker_errors)
for error in marker_errors:
    capabilities.append(("failed", f"invalid result marker: {error}"))

native_required = require_native == "1" and platform in native_platforms
native_failed = False
origination_failed = False
browser_workflow_failed = False
stream_workflow_failed = False
dimensioned_lifecycle_failed = False

if native_required:
    if native_workflow_markers != 1:
        native_failed = True
        capabilities.append(("failed", f"native workflow result count: expected 1, received {native_workflow_markers}"))

    for field, capability in native_capabilities.items():
        status = native_workflow.get(field)

        if status == "passed":
            capabilities.append(("passed", capability))
        elif status in {"unsupported", "not_tested"}:
            capabilities.append((status, f"{capability}: reported {status}"))
            if status == "not_tested":
                native_failed = True
        else:
            native_failed = True
            note = "missing four-layer native workflow result" if status is None else f"reported {status}"
            capabilities.append(("failed", f"{capability}: {note}"))

    if native_origination_markers != 1:
        origination_failed = True
        capabilities.append(("failed", f"native origination result count: expected 1, received {native_origination_markers}"))

    for field, capability in native_origination_capabilities.items():
        status = native_origination.get(field)

        if status == "passed":
            capabilities.append(("passed", capability))
        elif status in {"not_tested", "unsupported"}:
            capabilities.append((status, f"{capability}: reported {status}"))
            if status == "not_tested":
                origination_failed = True
        else:
            origination_failed = True
            note = "missing native origination result" if status is None else f"reported invalid status {status}"
            capabilities.append(("failed", f"{capability}: {note}"))

    if platform in dimensioned_lifecycle_platforms:
        if native_lifecycle_markers != 1:
            dimensioned_lifecycle_failed = True
            capabilities.append((
                "failed",
                f"dimensioned native lifecycle result count: expected 1, received {native_lifecycle_markers}",
            ))

        for field, capability in dimensioned_lifecycle_capabilities.items():
            status = native_lifecycle.get(field)

            if status == "passed":
                capabilities.append(("passed", capability))
            elif status == "not_supported":
                capabilities.append(("unsupported", f"{capability}: measured stock limitation"))
            else:
                dimensioned_lifecycle_failed = True
                note = "missing dimensioned lifecycle evidence" if status is None else f"reported {status}"
                capabilities.append(("failed", f"{capability}: {note}"))

    browser_required = (
        native_workflow.get("human_workflow") == "passed"
        or native_origination.get("local_authoring") == "passed"
    )

    if browser_required and not browser_workflows:
        browser_workflow_failed = True
        capabilities.append(("failed", "native browser workflow emitted no runtime result"))

    total_stream_update_events = 0

    for index, browser in enumerate(browser_workflows, start=1):
        problems = []

        if browser.get("human_workflow") != "passed":
            problems.append(f"human_workflow={browser.get('human_workflow', 'missing')}")

        for field in (
            "tasks",
            "direct_actions",
            "instrument_interactions",
            "natural_instruments",
            "websocket_connections",
        ):
            try:
                value = int(browser.get(field, "0"))
            except ValueError:
                value = 0

            if value < 1:
                problems.append(f"{field}={browser.get(field, 'missing')}")

        try:
            stream_update_events = int(browser.get("stream_update_events", "-1"))
            if stream_update_events < 0:
                problems.append(f"stream_update_events={browser.get('stream_update_events', 'missing')}")
            else:
                total_stream_update_events += stream_update_events
        except ValueError:
            problems.append(f"stream_update_events={browser.get('stream_update_events', 'missing')}")

        for field in ("browser_errors", "browser_warnings", "websocket_errors", "backend_5xx"):
            try:
                value = int(browser.get(field, "-1"))
            except ValueError:
                value = -1

            if value != 0:
                problems.append(f"{field}={browser.get(field, 'missing')}")

        if problems:
            browser_workflow_failed = True
            capabilities.append((
                "failed",
                f"native browser workflow run {index}: {', '.join(problems)}",
            ))

    if native_workflow.get("lifecycle") == "passed" and total_stream_update_events < 1:
        browser_workflow_failed = True
        capabilities.append((
            "failed",
            "native lifecycle reported passed without a streamed browser update",
        ))

    if native_workflow.get("lifecycle") == "passed" and not stream_workflows:
        stream_workflow_failed = True
        capabilities.append((
            "failed",
            "native lifecycle reported passed without checkpointed stream evidence",
        ))

    for index, stream in enumerate(stream_workflows, start=1):
        problems = []

        if stream.get("result") != "passed":
            problems.append(f"result={stream.get('result', 'missing')}")

        try:
            update_events = int(stream.get("update_events", "0"))
        except ValueError:
            update_events = 0

        try:
            navigation_count = int(stream.get("navigation_count", "-1"))
        except ValueError:
            navigation_count = -1

        if update_events < 1:
            problems.append(f"update_events={stream.get('update_events', 'missing')}")
        if navigation_count != 0:
            problems.append(f"navigation_count={stream.get('navigation_count', 'missing')}")

        if problems:
            stream_workflow_failed = True
            capabilities.append((
                "failed",
                f"native stream checkpoint {index}: {', '.join(problems)}",
            ))

    if stream_workflows and not stream_workflow_failed:
        capabilities.append((
            "passed",
            f"checkpointed native stream updates: {len(stream_workflows)}",
        ))

    if browser_workflows and not browser_workflow_failed:
        capabilities.append((
            "passed",
            f"native browser workflow runs: {len(browser_workflows)}; streamed updates: {total_stream_update_events}",
        ))

effective_result = "failed" if marker_failed or missing_explicit_results or native_failed or origination_failed or browser_workflow_failed or stream_workflow_failed or dimensioned_lifecycle_failed else result

with open(summary_path, "a", encoding="utf-8") as handle:
    handle.write(f"{platform}\t{effective_result}\t{output_path}\n")

with open(matrix_path, "a", encoding="utf-8") as handle:
    for status, capability in capabilities:
        clean = capability.replace("\t", " ").replace("\n", " ")[:300]
        handle.write(f"{platform}\t{status}\t{clean}\n")

if marker_failed or missing_explicit_results or native_failed or origination_failed or browser_workflow_failed or stream_workflow_failed or dimensioned_lifecycle_failed:
    raise SystemExit(2)
PY
}

run_safety_contract() {
    local output="$REPORT_DIR/local-shared-safety.log"

    echo "checking shared moderation and defederation safety contract"

    if FEDERATION_SAFETY_BE_IMAGE="$SAFETY_BE_IMAGE" \
        bash "$SCRIPT_DIR/unfathomably-federation-safety-smoke.sh" >"$output" 2>&1; then
        if record_local_adapter shared-safety passed "$output"; then
            return 0
        fi

        tail -n 40 "$output" >&2 || true
        return 1
    fi

    record_local_adapter shared-safety failed "$output"
    tail -n 40 "$output" >&2 || true
    return 1
}

run_local_adapter() {
    local platform="$1"
    local script output smoke_prefix

    if ! script="$(adapter_script "$platform")"; then
        printf 'unknown local adapter: %s\n' "$platform" >&2
        return 1
    fi

    output="$REPORT_DIR/local-$platform.log"
    smoke_prefix="${LOCAL_SMOKE_PREFIX}-${platform}-smoke"
    echo "checking local federation adapter: $platform"

    if env KEEP_CONTAINERS="$LOCAL_KEEP_CONTAINERS" \
        SMOKE_PREFIX="$smoke_prefix" \
        SMOKE_WORK_DIR= \
        bash "$script" >"$output" 2>&1; then
        # Adapter cleanup must never turn a failed assertion into a pass.  The
        # explicit error marker is a second line of defense for specialized
        # cleanup functions and remains useful for older external adapters.
        if grep -q '^ERROR:' "$output"; then
            record_local_adapter "$platform" failed "$output"
            tail -n 40 "$output" >&2 || true
            return 1
        fi

        if record_local_adapter "$platform" passed "$output"; then
            return 0
        fi

        tail -n 40 "$output" >&2 || true
        return 1
    fi

    record_local_adapter "$platform" failed "$output"
    tail -n 40 "$output" >&2 || true
    return 1
}

run_platform() {
    local platform="$1"
    local report="$REPORT_DIR/$platform.json"
    local output="$REPORT_DIR/$platform.log"
    local action_args=()
    local identifier_env="FEDERATION_WIDE_${platform^^}_IDENTIFIER"

    # Replay only explicitly bound owned-peer evidence. Never replace a
    # curated live target merely because another server of its type passed.
    if [ -n "$PUBLIC_EVIDENCE_DIR" ]; then
        if cp -- "$PUBLIC_EVIDENCE_DIR/$platform.public.json" "$report"; then
            summarize_platform "$platform" "$report" "tested"
            return $?
        fi
        summarize_platform "$platform" "$report" "not_tested"
        return 1
    fi

    if [ -n "${!identifier_env:-}" ]; then
        action_args+=(--identifier "${!identifier_env}")
    fi

    if [ "$ACTIONS" = "1" ]; then
        action_args+=(--actions)
    fi

    if [ "$PUBLIC_REPLIES" = "1" ]; then
        action_args+=(--replies --public-replies)
    fi

    echo "checking broad federation platform: $platform"

    if python3 "$SCRIPT_DIR/live-federation-compat-audit.py" \
        --base-url "$BASE_URL" \
        --token "$TOKEN" \
        --only-lane group \
        --only-platform "$platform" \
        --limit "$LIMIT" \
        --timeout "$TIMEOUT" \
        --cleanup-follow \
        --report "$report" \
        "${action_args[@]}" >"$output" 2>&1; then
        summarize_platform "$platform" "$report" "tested"
        # This function runs inside an if/! condition, where Bash suppresses
        # errexit. Preserve the recorder's rejection explicitly: a successful
        # discovery process is not proof that the required matrix passed.
        return $?
    fi

    summarize_platform "$platform" "$report" "not_tested"
    return 1
}

summarize_platform() {
    local platform="$1"
    local report="$2"
    local fallback_result="$3"
    local identifier_env="FEDERATION_WIDE_${platform^^}_IDENTIFIER"

    python3 - "$platform" "$report" "$fallback_result" "$summary_file" "$matrix_file" "$PUBLIC_REPLIES" "$REQUIRE_FULL" "$PUBLIC_EVIDENCE_DIR" "$CANDIDATE_SHA256" "$BASE_URL" "${!identifier_env:-}" "$SCRIPT_DIR" <<'PY'
import json
import pathlib
import subprocess
import sys

platform, report_path, fallback_result, summary_path, matrix_path, public_replies, require_full = sys.argv[1:8]
evidence_dir, candidate_sha256, base_url, identifier, script_dir = sys.argv[8:13]
report = pathlib.Path(report_path)
row = {}
result = fallback_result
note = ""

if report.exists():
    try:
        data = json.loads(report.read_text(encoding="utf-8"))
        rows = data.get("rows") or []
        row = rows[0] if rows else {}
        result = "tested" if row.get("ok") else "not_tested"
        note = str(row.get("error") or row.get("preview_warning") or "")
    except Exception as exc:
        note = f"could not parse report: {exc}"
else:
    note = "no report produced"

actions = row.get("actions") if isinstance(row.get("actions"), dict) else {}

def tested(ok, success_note="ok", fail_note="failed"):
    return ("passed", success_note) if ok else ("failed", fail_note)

capabilities = []
capabilities.append(("local_resolve_remote", *tested(row.get("resolved"), "target resolved", "target did not resolve")))
capabilities.append(("local_follow_remote", *tested(row.get("followed"), "join/follow accepted", "join/follow failed")))
capabilities.append(("remote_content_hydrated_locally", *tested(row.get("items_count", 0) > 0, "remote rows present", "no remote rows")))
capabilities.append(("remote_content_rendered_as_status", *tested(row.get("native_status_count", 0) > 0, "native status rows present", "no native status rows")))

if actions:
    capabilities.append(("local_like_remote", *tested(actions.get("favourite") in {"ok", "already favourited"}, str(actions.get("favourite")), str(actions.get("favourite")))))
    capabilities.append(("local_unlike_remote", *tested(actions.get("unfavourite") in {"ok", "preserved"}, str(actions.get("unfavourite")), str(actions.get("unfavourite")))))
else:
    capabilities.append(("local_like_remote", "not_tested", "actions disabled or no status row"))
    capabilities.append(("local_unlike_remote", "not_tested", "actions disabled or no status row"))

if public_replies == "1":
    capabilities.append(("local_reply_remote", *tested(actions.get("reply") == "ok", str(actions.get("reply")), str(actions.get("reply")))))
    capabilities.append(("local_delete_remote_reply", *tested(actions.get("delete_reply") == "ok", str(actions.get("delete_reply")), str(actions.get("delete_reply")))))
else:
    capabilities.append(("local_reply_remote", "not_tested", "public replies disabled"))
    capabilities.append(("local_delete_remote_reply", "not_tested", "public replies disabled"))

if row.get("follow_cleanup_error"):
    capabilities.append(("local_unfollow_remote", "failed", str(row["follow_cleanup_error"])))
elif row.get("follow_cleanup_mode") == "removed_created":
    capabilities.append(("local_unfollow_remote", *tested(bool(row.get("follow_cleanup")), "audit-created follow removed", "cleanup was not confirmed")))
else:
    capabilities.append(("local_unfollow_remote", "not_tested", "pre-existing follow preserved or no audit-created follow was removed"))

unsupported = {
    "fedigroups": {
        "remote_follow_local_group": "FediGroup is a group relay service, not a full local user/forum peer that can follow an arbitrary remote group.",
        "remote_unfollow_local_group": "FediGroup is a group relay service, not a full local user/forum peer that can unfollow an arbitrary remote group.",
        "remote_comment_local_post": "FediGroup boosts mentioned posts rather than exposing a general remote-comment surface for arbitrary local group posts.",
        "local_receive_remote_comment": "FediGroup boosts mentioned posts rather than hosting a threaded comment model.",
        "remote_delete_comment": "FediGroup upstream lists Delete activity support as not implemented.",
        "local_receive_remote_comment_delete": "FediGroup upstream lists Delete activity support as not implemented.",
        "remote_like_local_post": "FediGroup upstream lists like/share support from the web UI as not implemented.",
        "local_receive_remote_like": "FediGroup upstream lists like/share support from the web UI as not implemented.",
        "remote_unlike_local_post": "FediGroup upstream lists like/share support from the web UI as not implemented.",
        "local_receive_remote_unlike": "FediGroup upstream lists like/share support from the web UI as not implemented.",
        "local_delete_post": "FediGroup upstream lists Delete activity support as not implemented.",
        "remote_receive_local_post_delete": "FediGroup upstream lists Delete activity support as not implemented.",
        "remote_moderation_local_group": "FediGroup upstream lists moderation as not implemented.",
        "remote_modlog_visible": "FediGroup upstream lists moderation as not implemented."
    },
    "peertube": {
        "remote_follow_local_group": "PeerTube video channels do not provide Threadiverse-style group membership.",
        "local_post_remote_group": "PeerTube channels are video publishers, not text community groups.",
        "remote_comment_local_post": "PeerTube cannot comment on an arbitrary local group post without a local PeerTube peer adapter.",
        "remote_moderation_local_group": "PeerTube has no compatible group moderator/modlog surface.",
        "remote_modlog_visible": "PeerTube has no compatible group modlog surface."
    },
    "hubzilla": {
        "local_receive_remote_comment": "Stock Hubzilla did not materialize remote replies under Hubzilla-authored content in the smoke-observable item table.",
        "remote_comment_local_post": "Stock Hubzilla item/update returned invalid post id for authenticated replies to imported Unfathomably ActivityPub objects.",
        "remote_like_local_post": "Stock Hubzilla accepted the local like action but did not federate Like to Unfathomably during the smoke window.",
        "local_receive_remote_like": "Stock Hubzilla accepted the local like action but did not federate Like to Unfathomably during the smoke window.",
        "remote_unlike_local_post": "Stock Hubzilla did not expose a completed federated Like state to undo in the smoke window.",
        "local_receive_remote_unlike": "Stock Hubzilla did not expose a completed federated Like state to undo in the smoke window.",
        "remote_receive_local_post_delete": "Stock Hubzilla accepted the Delete inbox delivery but did not mark imported Unfathomably posts deleted in the smoke-observable item table.",
        "remote_unfollow_local_group": "No matching stock Hubzilla CLI/API unfollow helper was available in the local harness surface."
    }
}

reverse_caps = [
    "remote_resolve_local_group",
    "remote_follow_local_group",
    "local_post_remote_group",
    "remote_receive_local_post",
    "remote_comment_local_post",
    "local_receive_remote_comment",
    "remote_delete_comment",
    "local_receive_remote_comment_delete",
    "remote_like_local_post",
    "local_receive_remote_like",
    "remote_unlike_local_post",
    "local_receive_remote_unlike",
    "local_delete_post",
    "remote_receive_local_post_delete",
    "remote_unfollow_local_group",
    "remote_moderation_local_group",
    "remote_modlog_visible",
]

for cap in reverse_caps:
    if cap in unsupported.get(platform, {}):
        capabilities.append((cap, "unsupported", unsupported[platform][cap]))
    else:
        capabilities.append((cap, "not_tested", "no local platform peer or authenticated adapter configured"))

if evidence_dir:
    # The helper rechecks raw reports, terminal status, browser counters and
    # native capability markers. A failed live check must never be overwritten.
    proof = subprocess.run([
        sys.executable, str(pathlib.Path(script_dir) / "unfathomably_public_companion.py"),
        "validate", "--directory", evidence_dir, "--platform", platform,
        "--base-url", base_url, "--identifier", identifier,
        "--candidate-sha256", candidate_sha256,
    ], capture_output=True, text=True)
    try:
        if proof.returncode:
            raise ValueError(proof.stderr.strip() or "companion validation failed")
        overrides = json.loads(proof.stdout)["capabilities"]
        capabilities = [
            (cap, *overrides[cap]) if status != "failed" and cap in overrides
            else (cap, status, cap_note)
            for cap, status, cap_note in capabilities
        ]
    except (ValueError, KeyError, TypeError) as error:
        capabilities.append(("companion_evidence", "failed", str(error)))

hard_failures = [cap for cap in capabilities if cap[1] == "failed"]
not_tested = [cap for cap in capabilities if cap[1] == "not_tested"]
full_result = "passed"

if hard_failures:
    full_result = "failed"
elif require_full == "1" and not_tested:
    full_result = "not_tested"

with open(matrix_path, "a", encoding="utf-8") as handle:
    for cap, status, cap_note in capabilities:
        cap_note = str(cap_note or "").replace("\t", " ").replace("\n", " ")[:240]
        handle.write(f"{platform}\t{cap}\t{status}\t{cap_note}\n")

summary_note = note
if full_result == "not_tested":
    summary_note = f"{len(not_tested)} full-matrix capabilities need a local peer or adapter"
elif full_result == "failed":
    summary_note = f"{len(hard_failures)} tested capabilities failed"

summary_note = str(summary_note or "").replace("\t", " ").replace("\n", " ")[:240]

with open(summary_path, "a", encoding="utf-8") as handle:
    handle.write(
        "{platform}\t{public_result}\t{resolved}\t{followed}\t{items}\t{native}\t{actions}\t{cleanup}\t{full_result}\t{note}\n".format(
            platform=platform,
            public_result=result,
            resolved="1" if row.get("resolved") else "0",
            followed="1" if row.get("followed") else "0",
            items=row.get("items_count", 0),
            native=row.get("native_status_count", 0),
            actions="1" if actions else "0",
            cleanup="0" if row.get("follow_cleanup_error") else ("1" if row.get("follow_cleanup") else "0"),
            full_result=full_result,
            note=summary_note,
        )
    )

if result != "tested" or full_result == "failed" or (require_full == "1" and full_result == "not_tested"):
    raise SystemExit(1)
PY
}

if [ "$RUN_LOCAL_ADAPTERS" = "1" ]; then
    if [ "$RUN_SAFETY" = "1" ] && ! run_safety_contract; then
        failures=$((failures + 1))
    fi

    for raw_platform in "${LOCAL_PLATFORM_LIST[@]}"; do
        platform="$(printf '%s' "$raw_platform" | tr '[:upper:]' '[:lower:]' | xargs)"

        if [ -z "$platform" ]; then
            continue
        fi

        if ! run_local_adapter "$platform"; then
            failures=$((failures + 1))
        fi
    done

    echo
    echo "Local adapter summary:"
    cat "$local_summary_file"
    echo
    echo "Local adapter capability matrix:"
    cat "$local_matrix_file"
fi

if [ "$RUN_PUBLIC_AUDIT" = "1" ]; then
    for raw_platform in "${PLATFORM_LIST[@]}"; do
        platform="$(printf '%s' "$raw_platform" | tr '[:upper:]' '[:lower:]' | xargs)"

        if [ -z "$platform" ]; then
            continue
        fi

        if ! run_platform "$platform"; then
            failures=$((failures + 1))
        fi
    done

    echo
    cat "$summary_file"
    echo
    echo "Full public-target capability matrix:"
    cat "$matrix_file"
fi

echo
echo "Reports: $REPORT_DIR"

if [ "$failures" -gt 0 ]; then
    exit 1
fi

exit 0

# end of unfathomably-wide-federation-smoke.sh
