#!/usr/bin/env python3
"""Unfathomably Discourse public-origin fixture regressions.

File: qualification-discourse-public.test.py
Exercise public/private proxy configuration and stock launch arguments without
starting peers. This file does not qualify wire delivery, browsers or native UI.
"""

import json
import os
from pathlib import Path
import shlex
import subprocess
import tempfile
import unittest


SCRIPTS = Path(__file__).resolve().parent
SOURCE = (SCRIPTS / "unfathomably-discourse-smoke.sh").read_text()
MAIN = '\ndocker rm -f -v "$PREFIX-discourse-proxy" "$PREFIX-discourse"'
PREFIX = SOURCE[:SOURCE.index(MAIN)]
PREFIX = PREFIX.replace(
    'SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"',
    "SCRIPT_DIR=" + shlex.quote(str(SCRIPTS)), 1,
)


class PublicOriginsTest(unittest.TestCase):
    def fixture(self, *, public=True, extra=None, start=False):
        with tempfile.TemporaryDirectory(prefix="discourse-public-test-") as tmp:
            root = Path(tmp)
            binary = root / "bin"
            binary.mkdir()
            docker = binary / "docker"
            docker.write_text(
                "#!/usr/bin/env python3\nimport json,os,sys\n"
                "with open(os.environ['DOCKER_CALLS'], 'a') as f: "
                "f.write(json.dumps(sys.argv[1:])+'\\n')\n"
                "if sys.argv[1:2] == ['inspect']: print('true')\n"
            )
            docker.chmod(0o755)
            work = root / "work"
            work.mkdir()
            env = {
                **os.environ,
                "PATH": str(binary) + os.pathsep + os.environ["PATH"],
                "DOCKER_CALLS": str(root / "docker.jsonl"),
                "SMOKE_WORK_DIR": str(work),
                "SMOKE_PREFIX": "discourse-public-unit",
                "KEEP_SMOKE": "1",
                "DISCOURSE_PUBLIC_ORIGINS": "1" if public else "0",
                "DISCOURSE_HOST": "discourse.example.org" if public else "discourse.test",
                "SMOKE_A_ORIGIN": "https://backend-a.example.org",
                "SMOKE_B_ORIGIN": "https://backend-b.example.org",
            }
            for key in ["SMOKE_EXTRA_CA_CERT", "DISCOURSE_ALLOWED_INTERNAL_HOSTS"]:
                env.pop(key, None)
            env.update(extra or {})
            tail = '\nwrite_discourse_proxy_config\ntrust_discourse_ca_in_be\n'
            if start:
                tail += 'wait_http() { :; }\nstart_discourse\n'
            tail += 'printf "CA_BUNDLE=%s\\n" "$DISCOURSE_BE_CA_BUNDLE"\n'
            script = root / "run.sh"
            script.write_text(PREFIX + tail)
            result = subprocess.run(
                ["bash", str(script)], env=env, text=True,
                capture_output=True, timeout=35,
            )
            calls = root / "docker.jsonl"
            config = work / "discourse-nginx.conf"
            return {
                "exit": result.returncode,
                "stdout": result.stdout,
                "stderr": result.stderr,
                "calls": [json.loads(line) for line in calls.read_text().splitlines()]
                if calls.exists() else [],
                "config": config.read_text() if config.exists() else "",
                "private_ca": (work / "discourse-certs/ca.crt").exists(),
            }

    def test_public_proxy_uses_edge_origin_without_private_ca(self):
        result = self.fixture()
        self.assertEqual(result["exit"], 0, result["stderr"])
        self.assertIn("proxy_set_header Host discourse.example.org;", result["config"])
        self.assertIn("proxy_set_header X-Forwarded-Proto https;", result["config"])
        self.assertNotIn("ssl_certificate", result["config"])
        self.assertFalse(result["private_ca"])
        self.assertIn("CA_BUNDLE=\n", result["stdout"])
        self.assertEqual(result["calls"], [])

    def test_public_launch_keeps_real_dns_and_no_ca_installation(self):
        result = self.fixture(start=True)
        self.assertEqual(result["exit"], 0, result["stderr"])
        proxy = next(call for call in result["calls"]
                     if "discourse-public-unit-discourse-proxy" in call
                     and call[:2] == ["run", "-d"])
        self.assertNotIn("--network-alias", proxy)
        self.assertFalse(any("smoke-certs" in arg for arg in proxy))
        self.assertIn("127.0.0.1:4833:80", proxy)
        self.assertFalse(any(call[:1] == ["cp"] for call in result["calls"]))

    def test_private_fixture_retains_trusted_ca_and_alias(self):
        result = self.fixture(public=False, start=True)
        self.assertEqual(result["exit"], 0, result["stderr"])
        self.assertTrue(result["private_ca"])
        self.assertIn("listen 443 ssl;", result["config"])
        proxy = next(call for call in result["calls"]
                     if "discourse-public-unit-discourse-proxy" in call
                     and call[:2] == ["run", "-d"])
        self.assertIn("--network-alias", proxy)
        self.assertIn("discourse.test", proxy)
        self.assertTrue(any(call[:1] == ["cp"] for call in result["calls"]))

    def test_public_rejects_invalid_transport_before_startup(self):
        cases = [
            {"DISCOURSE_PUBLIC_ORIGINS": "true"},
            {"SMOKE_A_ORIGIN": "http://backend-a.example.org"},
            {"SMOKE_B_ORIGIN": "http://backend-b.example.org"},
            {"SMOKE_A_ORIGIN": "https://smoke-a", "SMOKE_A_HOST": "smoke-a"},
            {"SMOKE_A_ORIGIN": "https://backend-a.example.org:444"},
            {"DISCOURSE_HOST": "private-alias"},
            {"DISCOURSE_ALLOWED_INTERNAL_HOSTS": "smoke-a|smoke-b"},
            {"SMOKE_EXTRA_CA_CERT": "/tmp/non-system-ca.pem"},
        ]
        for extra in cases:
            with self.subTest(extra=extra):
                result = self.fixture(extra=extra)
                self.assertNotEqual(result["exit"], 0)
                self.assertFalse(result["config"])
                self.assertFalse(any(call[:1] == ["run"] for call in result["calls"]))


if __name__ == "__main__":
    unittest.main()

# end of qualification-discourse-public.test.py
