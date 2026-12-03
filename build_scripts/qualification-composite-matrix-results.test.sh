#!/usr/bin/env bash

# Project: Unfathomably federation qualification
# File: qualification-composite-matrix-results.test.sh
# Purpose: Validate composite adapters without merging their result identities.
# Responsibilities: Exercise the actual wide-runner recorder and failure gates.
# This file does not start peer services or replace runtime workflow evidence.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
python3 - "$SCRIPT_DIR/unfathomably-wide-federation-smoke.sh" <<'PY'
import pathlib
import subprocess
import sys
import tempfile

source = pathlib.Path(sys.argv[1]).read_text()
start = source.index("record_local_adapter() {")
start = source.index("<<'PY'\n", start) + len("<<'PY'\n")
end = source.index("\nPY\n}", start)
recorder = source[start:end]

def evidence(platform):
    return [
        "* supported: fixture workflow",
        f"NATIVE_WORKFLOW_RESULT platform={platform} wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed",
        f"NATIVE_ORIGINATION_RESULT platform={platform} local_authoring=passed stock_application_state=passed lifecycle=passed",
        f"NATIVE_LIFECYCLE_RESULT platform={platform} streaming=passed edits=passed errors=passed retries=passed deletes=passed concurrency=passed",
        f"BROWSER_WORKFLOW_RESULT platform={platform} human_workflow=passed tasks=1 direct_actions=1 instrument_interactions=1 natural_instruments=1 websocket_connections=1 stream_update_events=1 browser_errors=0 browser_warnings=0 websocket_errors=0 backend_5xx=0",
        f"NATIVE_WORKFLOW_STREAM platform={platform} result=passed update_events=1 navigation_count=0",
    ]

provider = evidence("activitypods")
selected = evidence("mutual-aid")
valid = provider + selected

def replace(lines, fragment, old, new):
    return [line.replace(old, new) if fragment in line else line for line in lines]

def omit(lines, prefix):
    return [line for line in lines if not line.startswith(prefix)]

cases = [
    ("standalone", "activitypods", provider, True),
    ("composite", "mutual-aid", valid, True),
    ("missing provider", "mutual-aid", selected, False),
    ("failed provider", "mutual-aid", replace(valid, "NATIVE_WORKFLOW_RESULT platform=activitypods", "wire=passed", "wire=failed"), False),
    ("duplicate provider", "mutual-aid", valid + [provider[1]], False),
    ("duplicate selected", "mutual-aid", valid + [selected[1]], False),
    ("unexpected platform", "mutual-aid", valid + evidence("manyfold"), False),
    ("provider browser error", "mutual-aid", replace(valid, "BROWSER_WORKFLOW_RESULT platform=activitypods", "browser_errors=0", "browser_errors=1"), False),
    ("provider socket error", "mutual-aid", replace(valid, "BROWSER_WORKFLOW_RESULT platform=activitypods", "websocket_errors=0", "websocket_errors=1"), False),
    ("provider warning", "mutual-aid", replace(valid, "BROWSER_WORKFLOW_RESULT platform=activitypods", "browser_warnings=0", "browser_warnings=1"), False),
    ("missing provider stream", "mutual-aid", omit(valid, "NATIVE_WORKFLOW_STREAM platform=activitypods"), False),
    ("missing selected browser", "mutual-aid", omit(valid, "BROWSER_WORKFLOW_RESULT platform=mutual-aid"), False),
    ("missing selected stream", "mutual-aid", omit(valid, "NATIVE_WORKFLOW_STREAM platform=mutual-aid"), False),
    ("malformed selected", "mutual-aid", replace(valid, "NATIVE_WORKFLOW_RESULT platform=mutual-aid", "wire=passed", "wire=passed wire=failed"), False),
]

for name, platform, lines, expected in cases:
    with tempfile.TemporaryDirectory(prefix="matrix-result-test-") as directory:
        root = pathlib.Path(directory)
        log = root / "adapter.log"
        summary = root / "summary.tsv"
        matrix = root / "matrix.tsv"
        log.write_text("\n".join(lines) + "\n")
        result = subprocess.run(
            [sys.executable, "-", platform, "passed", str(log), str(summary), str(matrix), "1"],
            input=recorder, text=True, capture_output=True,
        )
        assert (result.returncode == 0) == expected, (name, result.stderr, matrix.read_text())
        actual = summary.read_text().split("\t")[1]
        assert actual == ("passed" if expected else "failed"), (name, actual)

print(f"COMPOSITE_MATRIX_RESULT_GUARD=passed cases={len(cases)} network=none")
PY

# end of qualification-composite-matrix-results.test.sh
