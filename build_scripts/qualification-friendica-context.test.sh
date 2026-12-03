#!/usr/bin/env bash
#
# Project: Unfathomably federation qualification
# File: qualification-friendica-context.test.sh
# Purpose: Qualify the actual stock-peer context parser used by the smoke lane.
# Responsibilities: Check direct/boosted reply identity and reject false matches.
# This file intentionally does NOT contain Docker mutations or federation writes.
#

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

python3 - "$SCRIPT_DIR/unfathomably-friendica-smoke.sh" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys

source = Path(sys.argv[1]).read_text(encoding="utf-8")
helper = source.split("friendica_context_status_by_text() {", 1)[1].split("\n}\n", 1)[0]
parser = helper.split("python3 - <<'PY'\n", 1)[1].split("\nPY", 1)[0]

needle = "expected reply"
reply = {"id": "22", "in_reply_to_id": "11", "content": needle}
cases = [
    ("direct reply", {"descendants": [reply]}, needle, "22"),
    ("boosted reply", {"descendants": [{"id": "25", "content": "", "reblog": reply}]}, needle, "22"),
    ("different parent", {"descendants": [{**reply, "in_reply_to_id": "99"}]}, needle, None),
    ("quote is not a reply", {"descendants": [{"content": "", "quote": reply}]}, needle, None),
    ("wrapper text is not reply text", {"descendants": [
        {"content": needle, "reblog": {**reply, "content": "unrelated"}}
    ]}, needle, None),
    ("malformed reblog", {"descendants": [{"content": needle, "reblog": "invalid"}]}, needle, None),
    ("malformed descendants", {"descendants": reply}, needle, None),
    ("malformed response", None, needle, None),
    ("empty search", {"descendants": [reply]}, "", None),
]

for name, payload, target, expected_id in cases:
    env = os.environ.copy()
    env.update({
        "JSON_PAYLOAD": json.dumps(payload),
        "TARGET_TEXT": target,
        "TARGET_PARENT_ID": "11",
    })
    result = subprocess.run(
        [sys.executable, "-c", parser],
        env=env, capture_output=True, text=True, timeout=5, check=False,
    )
    expected_exit = 0 if expected_id is not None else 1
    if result.returncode != expected_exit or result.stderr:
        raise RuntimeError(f"{name}: parser returned {result.returncode}: {result.stderr}")
    if expected_id is None:
        if result.stdout:
            raise RuntimeError(f"{name}: rejected response produced a status")
    else:
        status = json.loads(result.stdout)
        if status.get("id") != expected_id or str(status.get("in_reply_to_id")) != "11":
            raise RuntimeError(f"{name}: parser returned the wrapper or wrong parent")

print(f"FRIENDICA_CONTEXT_PARSER=passed cases={len(cases)}")
PY

# end of qualification-friendica-context.test.sh
