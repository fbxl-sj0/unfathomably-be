#!/usr/bin/env bash
# Project: Unfathomably federation qualification
# File: qualification-pixelfed-media-runtime.test.sh
# Purpose: Keep nested media runtime permissions explicit and QA-only.
# Responsibilities: Check option parsing, container wiring and sandbox preflight.
# This file does not launch Docker services or change the decoder's isolation.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

python3 - "$SCRIPT_DIR/unfathomably-pixelfed-smoke.sh" <<'PY'
import os
from pathlib import Path
import re
import subprocess
import sys

source = Path(sys.argv[1]).read_text(encoding="utf-8")


def function(name):
    match = re.search(r"(?ms)^" + re.escape(name) + r"\(\) \{\n.*?^\}", source)
    if match is None:
        raise RuntimeError("Pixelfed fixture function is missing: " + name)
    return match.group(0)


configure = function("configure_pixelfed_media_runtime")
expected = ["--security-opt", "seccomp=unconfined",
            "--security-opt", "apparmor=unconfined",
            "--security-opt", "systempaths=unconfined"]
cases = [(None, 0, []), ("0", 0, []), ("1", 0, expected),
         ("2", 2, []), ("-1", 2, []), ("1 --privileged", 2, [])]
for value, exit_code, arguments in cases:
    env = dict(os.environ)
    env.pop("UNFATHOMABLY_SMOKE_NESTED_MEDIA", None)
    if value is not None:
        env["UNFATHOMABLY_SMOKE_NESTED_MEDIA"] = value
    script = ("set -euo pipefail\n" + configure
              + '\nconfigure_pixelfed_media_runtime\nprintf "%s\\n" "${PIXELFED_BE_DOCKER_ARGS[@]}"\n')
    result = subprocess.run(["bash", "-s"], input=script, env=env,
                            capture_output=True, text=True, timeout=10)
    actual = [line for line in result.stdout.splitlines() if line]
    if result.returncode != exit_code or actual != arguments:
        raise RuntimeError("Unexpected Pixelfed media options for " + repr(value))

for name in ("run_be_mix", "start_be"):
    if '"${PIXELFED_BE_DOCKER_ARGS[@]}"' not in function(name):
        raise RuntimeError("Missing tested media options in " + name)
probe = function("probe_pixelfed_media_runtime")
if "media_sandbox.py" not in probe or '"${PIXELFED_BE_DOCKER_ARGS[@]}"' not in probe:
    raise RuntimeError("The real decoder sandbox must be preflighted")
if "--network none" not in probe or "--memory 256m" not in probe:
    raise RuntimeError("The decoder probe must remain bounded and offline")
begin = source.index("\nconfigure_pixelfed_media_runtime\n")
if begin > source.index('log "Preparing Pixelfed stock image and smoke files"'):
    raise RuntimeError("Media runtime must be checked before fixture startup")

print(f"PIXELFED_MEDIA_RUNTIME=passed cases={len(cases)} wiring=passed sandbox=required")
PY

# end of qualification-pixelfed-media-runtime.test.sh
