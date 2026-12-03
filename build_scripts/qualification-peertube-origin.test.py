#!/usr/bin/env python3
"""Unfathomably PeerTube origin qualification.

File: qualification-peertube-origin.test.py
Exercise public/private origin selection before any service or directory is
created. This file does not change DNS, start peers, or relax certificate checks.
"""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class PeerTubeOriginTests(unittest.TestCase):
    def invoke(self, overrides=None, public=True):
        scripts = Path(__file__).resolve().parent
        with tempfile.TemporaryDirectory(prefix="peertube-origin-") as directory:
            root = Path(directory)
            env = os.environ.copy()
            for name in ("SMOKE_BE_ORIGIN", "PEERTUBE_ORIGIN", "BE_PROXY_ALIAS", "PEERTUBE_PROXY_ALIAS",
                         "PEERTUBE_PUBLIC_ORIGINS", "PEERTUBE_RUN_PUBLIC_AUDIT", "SMOKE_BIND_ADDRESS"):
                env.pop(name, None)
            env.update(PEERTUBE_SMOKE_VALIDATE_ORIGINS="1", SMOKE_PREFIX="qa-origin",
                       SMOKE_WORK_DIR=str(root / "must-not-exist"), TMPDIR=str(root))
            if public:
                env.update(PEERTUBE_PUBLIC_ORIGINS="1", SMOKE_BE_ORIGIN="https://matrix-a.social.fbxl.net",
                           PEERTUBE_ORIGIN="https://matrix-peer.social.fbxl.net", SMOKE_BIND_ADDRESS="192.168.250.179")
            env.update(overrides or {})
            result = subprocess.run(["bash", str(scripts / "unfathomably-peertube-smoke.sh")],
                                    env=env, capture_output=True, text=True, timeout=15)
            self.assertFalse((root / "must-not-exist").exists(), result.stderr)
            self.assertEqual(list(root.iterdir()), [], "Validation allocated fixture artifacts")
            return result

    def test_public_origins_remain_distinct_from_container_aliases(self):
        result = self.invoke()
        self.assertEqual(result.returncode, 0, result.stderr)
        data = json.loads(result.stdout)
        self.assertEqual(data["public"], 1)
        self.assertEqual(data["bind"], "192.168.250.179")
        self.assertTrue(data["ssrf"])
        self.assertNotEqual(data["be_host"], data["be_alias"])
        self.assertNotEqual(data["peer_host"], data["peer_alias"])

    def test_private_fixture_defaults_are_preserved(self):
        result = self.invoke(public=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        data = json.loads(result.stdout)
        self.assertEqual(data["public"], 0)
        self.assertEqual(data["bind"], "127.0.0.1")
        self.assertFalse(data["ssrf"])

    def test_invalid_public_settings_fail_before_allocation(self):
        cases = [
            {"SMOKE_BE_ORIGIN": "http://matrix-a.social.fbxl.net"},
            {"SMOKE_BE_ORIGIN": "https://be.test"},
            {"SMOKE_BE_ORIGIN": "https://matrix-a.social.fbxl.net:444"},
            {"SMOKE_BE_ORIGIN": "https://matrix-a.social.fbxl.net/path"},
            {"PEERTUBE_ORIGIN": "https://matrix-a.social.fbxl.net"},
            {"SMOKE_BIND_ADDRESS": "127.0.0.1"},
            {"SMOKE_BIND_ADDRESS": "0.0.0.0"},
            {"BE_PROXY_ALIAS": "matrix-a.social.fbxl.net"},
            {"PEERTUBE_PROXY_ALIAS": "matrix-peer.social.fbxl.net"},
            {"BE_PROXY_ALIAS": "same", "PEERTUBE_PROXY_ALIAS": "same"},
            {"PEERTUBE_PUBLIC_ORIGINS": "2"},
        ]
        for settings in cases:
            with self.subTest(settings=settings):
                self.assertNotEqual(self.invoke(settings).returncode, 0)

    def test_public_audit_is_not_enabled_in_private_mode(self):
        self.assertNotEqual(self.invoke({"PEERTUBE_RUN_PUBLIC_AUDIT": "1"}, public=False).returncode, 0)


if __name__ == "__main__":
    unittest.main()

# end of qualification-peertube-origin.test.py
