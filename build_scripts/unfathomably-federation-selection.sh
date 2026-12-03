#!/usr/bin/env bash
#
# Project: Unfathomably federation qualification
# File: unfathomably-federation-selection.sh
# Purpose: validate lane declarations and the Bonfire stock result.
# Responsibilities: selection checks and stock peer provenance validation.
# Peer startup, workflow execution and reports are managed by the callers.
#

unfathomably_selection_boolean() {
    local field="$1"
    local value="$2"

    case "$value" in
        0|1) return 0 ;;
        *)
            printf '%s must be 0 or 1.\n' "$field" >&2
            # EX_USAGE distinguishes an invalid plan from a failed peer test.
            return 64
            ;;
    esac
}

unfathomably_selection_csv() {
    local value="$1"
    local field="$2"
    local LC_ALL=C
    local raw name previous
    local entries=()
    local selected=()

    # Bounds permit growth beyond today's 46 peers without accepting an
    # accidentally generated, resource-exhausting matrix declaration.
    if [ "${#value}" -gt 8192 ]; then
        printf '%s exceeds the selection size limit.\n' "$field" >&2
        return 64
    fi

    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"

    if [ -z "$value" ] || [[ "$value" == *, ]]; then
        printf '%s must contain nonempty platform names.\n' "$field" >&2
        return 64
    fi

    # read consumes only one line. Split the bounded CSV ourselves so a
    # newline cannot silently discard a later platform or duplicate.
    while [[ "$value" == *,* ]]; do
        entries+=("${value%%,*}")
        value="${value#*,}"
    done
    entries+=("$value")

    if [ "${#entries[@]}" -gt 128 ]; then
        printf '%s exceeds the platform count limit.\n' "$field" >&2
        return 64
    fi

    for raw in "${entries[@]}"; do
        name="${raw#"${raw%%[![:space:]]*}"}"
        name="${name%"${name##*[![:space:]]}"}"
        name="$(printf '%s' "$name" | LC_ALL=C tr '[:upper:]' '[:lower:]')"

        if [[ ! "$name" =~ ^[a-z][a-z0-9_-]*$ ]]; then
            printf '%s contains an invalid or empty platform name.\n' "$field" >&2
            return 64
        fi

        for previous in "${selected[@]}"; do
            if [ "$previous" = "$name" ]; then
                printf '%s repeats platform %s.\n' "$field" "$name" >&2
                return 64
            fi
        done

        selected+=("$name")
    done

    local IFS=','
    printf '%s\n' "${selected[*]}"
}

# Both release entry points require the same stock decision. Parse the one
# Bonfire receipt independently of workflow dimensions and adapter exit status.
unfathomably_bonfire_stock_provenance() {
    python3 - "$1" <<'PY'
from pathlib import Path
import shlex
import sys

prefix = "NATIVE_PEER_PROVENANCE"
receipt = None
count = 0
with Path(sys.argv[1]).open(encoding="utf-8", errors="replace") as log:
    for line in log:
        line = line.strip()
        if line == prefix or line.startswith(prefix + " "):
            receipt = line
            count += 1

if count != 1:
    sys.exit(f"Bonfire peer provenance result count: expected 1, received {count}")

fields = {}
try:
    for field in shlex.split(receipt)[1:]:
        key, separator, value = field.partition("=")
        if not separator:
            raise ValueError("result field has no equals sign")
        if not key or key in fields:
            raise ValueError(f"empty or duplicate result field: {key}")
        fields[key] = value
except ValueError as error:
    sys.exit(str(error))

expected = {"platform": "bonfire-valueflows", "peer": "stock", "stock_evidence": "passed"}
if any(fields.get(key) != value for key, value in expected.items()):
    details = ", ".join(f"{key}={fields.get(key, 'missing')}" for key in expected)
    sys.exit(f"Bonfire stock peer proof is incomplete ({details})")
PY
}


# end of unfathomably-federation-selection.sh
