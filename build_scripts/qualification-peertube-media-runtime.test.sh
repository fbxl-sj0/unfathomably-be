#!/usr/bin/env bash
#
# Project: Unfathomably federation qualification
# File: qualification-peertube-media-runtime.test.sh
# Purpose: Keep nested media permissions explicit and restricted to QA.
# Responsibilities: Test real option parsing, BE wiring, and TLS verification.
# This file intentionally does NOT alter host policy or launch Docker services.
#

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

python3 - "$SCRIPT_DIR/unfathomably-peertube-smoke.sh" <<'PY'
import os
from pathlib import Path
import re
import subprocess
import sys

source = Path(sys.argv[1]).read_text(encoding="utf-8")


def function(name):
    match = re.search(r"(?ms)^" + re.escape(name) + r"\(\) \{\n.*?^\}", source)
    if match is None:
        raise RuntimeError(f"PeerTube fixture function is missing: {name}")
    return match.group(0)


configure = function("configure_peertube_media_runtime")
expected = [
    "--security-opt", "seccomp=unconfined",
    "--security-opt", "apparmor=unconfined",
    "--security-opt", "systempaths=unconfined",
]
cases = [(None, 0, []), ("0", 0, []), ("1", 0, expected),
         ("2", 2, []), ("-1", 2, []), ("1 --privileged", 2, [])]
for value, exit_code, arguments in cases:
    env = dict(os.environ)
    env.pop("UNFATHOMABLY_SMOKE_NESTED_MEDIA", None)
    if value is not None:
        env["UNFATHOMABLY_SMOKE_NESTED_MEDIA"] = value
    script = ("set -euo pipefail\n" + configure
              + '\nconfigure_peertube_media_runtime\nprintf "%s\\n" "${PEERTUBE_BE_DOCKER_ARGS[@]}"\n')
    result = subprocess.run(["bash", "-s"], input=script, env=env,
                            capture_output=True, text=True, timeout=10)
    actual = [line for line in result.stdout.splitlines() if line]
    if result.returncode != exit_code or actual != arguments:
        raise RuntimeError(f"Unexpected PeerTube media fixture options for {value!r}: {result.stderr}")

if '"${PEERTUBE_BE_DOCKER_ARGS[@]}"' not in function("start_be"):
    raise RuntimeError("The BE container does not use the tested media options")
probe = function("probe_peertube_media_runtime")
if "media_sandbox.py" not in probe or '"${PEERTUBE_BE_DOCKER_ARGS[@]}"' not in probe:
    raise RuntimeError("The real media sandbox is not preflighted with the tested options")
secret = function("write_be_secret")
if "verify_none" in secret or "insecure: true" in secret:
    raise RuntimeError("PeerTube smoke TLS verification must remain enabled")

print(f"PEERTUBE_MEDIA_RUNTIME=passed cases={len(cases)} wiring=passed tls=verified")
PY

# end of qualification-peertube-media-runtime.test.sh
