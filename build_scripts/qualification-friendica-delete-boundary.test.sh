#!/usr/bin/env bash
#
# Project: Unfathomably federation qualification
# File: qualification-friendica-delete-boundary.test.sh
# Purpose: Keep stock Friendica deletion limitations narrowly classified.
# Responsibilities: Exercise the actual owner/author/object identity predicate.
# This file intentionally does NOT mutate Docker or replace wire-level tests.
#

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

python3 - "$SCRIPT_DIR/unfathomably-friendica-smoke.sh" <<'PY'
import json
import os
from pathlib import Path
import re
import subprocess
import sys

source = Path(sys.argv[1]).read_text(encoding="utf-8")
function = re.search(
    r"(?ms)^friendica_group_owned_status_matches\(\) \{\n(.*?)^\}", source
)
if function is None:
    raise RuntimeError("Friendica owner classifier is missing")
program = re.search(r"<<'PY'\n(.*?)\nPY\n", function.group(1), re.S)
if program is None:
    raise RuntimeError("Friendica owner predicate is missing")

owner = "https://group.example/users/forum"
author = "https://author.example/users/alice"
uri = "https://author.example/objects/reply"
row = {
    "uri": uri, "owner": owner, "author": author,
    "gravity": 6, "deleted": 0, "visible": 1,
}
cases = [
    ("group-owned reply", row, True, owner),
    ("group-owned root", {**row, "gravity": 0}, True, owner),
    ("wrong owner", {**row, "owner": "https://other.example/group"}, False, owner),
    ("wrong author", {**row, "author": owner}, False, owner),
    ("wrong object", {**row, "uri": uri + "-other"}, False, owner),
    ("activity wrapper", {**row, "gravity": 3}, False, owner),
    ("already deleted", {**row, "deleted": 1}, False, owner),
    ("not visible", {**row, "visible": 0}, False, owner),
    ("missing row", {}, False, owner),
    ("malformed JSON", "{bad", False, owner),
    ("oversized JSON", " " * 8193 + json.dumps(row), False, owner),
    ("author-owned content", {**row, "owner": author}, False, author),
]

for name, value, expected, expected_owner in cases:
    env = dict(os.environ, EXPECTED_OWNER=expected_owner, EXPECTED_AUTHOR=author,
               EXPECTED_URI=uri,
               JSON_PAYLOAD=value if isinstance(value, str) else json.dumps(value))
    result = subprocess.run([sys.executable, "-c", program.group(1)], env=env,
                            capture_output=True, text=True, timeout=10)
    if result.returncode not in (0, 1) or (result.returncode == 0) != expected:
        raise RuntimeError(f"Friendica deletion classification failed: {name}: {result.stderr}")

print(f"FRIENDICA_DELETE_BOUNDARY=passed cases={len(cases)}")
PY

# end of qualification-friendica-delete-boundary.test.sh
