#!/usr/bin/env bash
# Project: Unfathomably federation qualification
# File: qualification-pair-startup.test.sh
# Purpose: Test the real pair-harness readiness function without starting peers.
# Responsibilities: cover cold startup, request/deadline bounds and bad budgets.
# This file does not compile code, contact servers or mutate Docker state.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
python3 - "${1:-$SCRIPT_DIR/two-instance-federation-smoke.sh}" <<'PY'
import pathlib
import re
import subprocess
import sys

source = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
match = re.search(r"(?ms)^wait_http\(\) \{.*?^\}", source)
if match is None:
    raise SystemExit("pair readiness function missing")
function = match.group(0)

cases = [
    ("ready immediately", "curl() { return 0; }; wait_http http://fixture/instance A", 0),
    ("cold compilation exceeds the old three-minute budget",
     "curl() { (( SECONDS >= 200 )); }; wait_http http://fixture/instance A", 0),
    ("unreachable service exhausts a bounded budget",
     "SMOKE_STARTUP_TIMEOUT=6; curl() { return 22; }; wait_http http://fixture/instance A", 1),
    ("zero budget rejected before a request",
     "SMOKE_STARTUP_TIMEOUT=0; curl() { return 0; }; wait_http http://fixture/instance A", 1),
    ("non-numeric budget rejected",
     "SMOKE_STARTUP_TIMEOUT=bad; curl() { return 0; }; wait_http http://fixture/instance A", 1),
    ("oversized budget rejected without arithmetic overflow",
     "SMOKE_STARTUP_TIMEOUT=999999999999999999999999; curl() { return 0; }; wait_http http://fixture/instance A", 1),
    ("each request has independent connection and total bounds",
     'curl() { [ "$1" = --connect-timeout ] && [ "$2" = 2 ] && '
     '[ "$3" = --max-time ] && [ "$4" = 5 ]; }; wait_http http://fixture/instance A', 0),
    ("final request uses only the remaining budget",
     'SMOKE_STARTUP_TIMEOUT=1; curl() { [ "$4" = 1 ]; }; wait_http http://fixture/instance A', 0),
]

for label, body, expected in cases:
    # Bash's SECONDS is advanced by the sleep stub. No wall-clock waiting or
    # network operation is required to reproduce the former 180-second failure.
    script = ("set -uo pipefail\nSECONDS=0\n"
              "fail() { printf 'FAIL: %s\\n' \"$*\" >&2; return 1; }\n"
              "sleep() { SECONDS=$((SECONDS + $1)); }\n"
              + function + "\n" + body + "\n")
    result = subprocess.run(["bash", "-c", script], capture_output=True, text=True, timeout=5)
    if result.returncode != expected:
        raise SystemExit(f"FAIL {label}: exit {result.returncode}, expected {expected}: {result.stderr}")
    print(f"PASS {label}")

print(f"PAIR_STARTUP_TEST_RESULT cases={len(cases)} failures=0")
PY

# end of qualification-pair-startup.test.sh
