#!/usr/bin/env python3
"""Unfathomably NodeBB delivery-only lookup regression tests.

File: qualification-nodebb-delivery.test.py
Prove that the shell lane waits for a delivered object before API lookup,
uses cached-only search, and rejects missing objects or database failures.
These isolated shell checks do not replace stock-peer or browser tests.
"""

from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("unfathomably-nodebb-smoke.sh")


class DeliveredLookupTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.bash = shutil.which("bash")
        if not cls.bash:
            raise unittest.SkipTest("bash is required for the actual shell helper")
        source = SCRIPT.read_text(encoding="utf-8")
        start = source.index("resolve_be_status_id() {")
        end = source.index("resolve_be_context_status_id() {", start)
        cls.helper = source[start:end]

    def lookup(self, docker_result, docker_exit=0):
        # Stub only external boundaries. The helper under test is the actual
        # lane function, including its delivery gate and search arguments.
        with tempfile.TemporaryDirectory(prefix="nodebb-delivery-") as root:
            trace = Path(root) / "trace"
            setup = """set -euo pipefail
POLL_ATTEMPTS=1
BE_PREFIX=fixture
BASE_URL=https://backend.example
fail() { printf '%s\\n' "$*" >&2; exit 77; }
sql_escape() { printf '%s' "$1"; }
urlencode() { printf '%s' "$1"; }
sleep() { :; }
json_get() { printf '%s\\n' delivered-status-id; }
docker() {
    printf '%s\\n' database >> "$TRACE"
    printf '%s\\n' "$DOCKER_RESULT"
    return "$DOCKER_EXIT"
}
poll_json_assert() {
    printf '%s\\n' "$2" >> "$TRACE"
    case "$2" in
        *'resolve=false&type=statuses&'*) printf '%s\\n' cached-status ;;
        *) exit 78 ;;
    esac
}
"""
            import os

            environment = dict(os.environ, TRACE=str(trace),
                               DOCKER_RESULT=docker_result,
                               DOCKER_EXIT=str(docker_exit))
            result = subprocess.run(
                [self.bash, "-s"],
                input=setup + self.helper +
                '\nresolve_be_status_id https://peer.example/post/1 token delivered\n',
                text=True, capture_output=True, env=environment, timeout=10,
            )
            events = trace.read_text().splitlines() if trace.exists() else []
            return result, events

    def test_delivered_object_uses_only_cached_search_after_database_proof(self):
        result, events = self.lookup("1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "delivered-status-id")
        self.assertEqual(events, [
            "database",
            "https://backend.example/api/v2/search?resolve=false&type=statuses&q=https://peer.example/post/1",
        ])

    def test_missing_delivery_fails_without_searching(self):
        result, events = self.lookup("")
        self.assertEqual(result.returncode, 77, result.stderr)
        self.assertIn("object was not delivered before lookup", result.stderr)
        self.assertEqual(events, ["database"])

    def test_database_failure_cannot_fall_through_to_search(self):
        result, events = self.lookup("", docker_exit=9)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(events, ["database"])


if __name__ == "__main__":
    unittest.main()

# end of qualification-nodebb-delivery.test.py
