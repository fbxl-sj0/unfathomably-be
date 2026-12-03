#!/usr/bin/env bash
#
# Project: Unfathomably federation qualification
# File: qualification-smoke-volume-cleanup.test.sh
# Purpose: Prevent anonymous-volume leaks in disposable smoke-container cleanup.
# Responsibilities: Check force-removal flags and exercise the flag detector.
# This file intentionally does NOT contain Docker mutations or live-site checks.
#

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

python3 - "$SCRIPT_DIR" <<'PY'
from pathlib import Path
import re
import sys


def inspect_removals(text):
    # Shell continuations must not hide a volume flag on the following line.
    logical = re.sub(r"\\\r?\n", " ", text)
    pattern = re.compile(
        r"\bdocker[ \t]+rm[ \t]+"
        r"(?P<flags>(?:(?:--?[A-Za-z][A-Za-z-]*|--)[ \t]+)+)"
    )
    removals = 0
    failures = []
    for match in pattern.finditer(logical):
        flags = match.group("flags").split()

        def has_flag(short, long):
            return any(
                flag == long
                or (flag.startswith("-") and not flag.startswith("--") and short in flag[1:])
                for flag in flags
            )

        if not has_flag("f", "--force"):
            continue
        removals += 1
        if not has_flag("v", "--volumes"):
            failures.append(logical.count("\n", 0, match.start()) + 1)
    return removals, failures


fixtures = [
    ("docker rm -f fixture\n", False),
    ("docker rm -f -v fixture\n", True),
    ("docker rm -fv fixture\n", True),
    ("docker rm --force --volumes fixture\n", True),
    ("docker rm -f \\\n    fixture\n", False),
    ("docker rm -f \\\n    -v fixture\n", True),
]
for command, expected in fixtures:
    count, failures = inspect_removals(command)
    if count != 1 or (not failures) != expected:
        raise RuntimeError("Smoke cleanup flag detector fixture failed")

files = sorted(Path(sys.argv[1]).glob("unfathomably-*-smoke.sh"))
total = 0
problems = []
for path in files:
    count, failures = inspect_removals(path.read_text(encoding="utf-8"))
    total += count
    problems.extend(f"{path.name}:{line}: force removal omits anonymous volumes" for line in failures)

if not files or not total:
    raise RuntimeError("Smoke cleanup inventory is empty")
if problems:
    raise SystemExit("\n".join(problems))
print(f"SMOKE_VOLUME_CLEANUP_GUARD=passed files={len(files)} force_removals={total}")
PY

# end of qualification-smoke-volume-cleanup.test.sh
