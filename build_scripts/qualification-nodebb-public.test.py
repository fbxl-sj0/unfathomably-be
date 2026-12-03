#!/usr/bin/env python3
"""Unfathomably: qualification-nodebb-public.test.py.

Exercise generated public/private fixture configuration and single-backend
bootstrap control flow without Docker, DNS, databases or network mutations.
This does not substitute for a stock-peer federation or browser workflow run.
"""

import json
import os
from pathlib import Path
import shlex
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parent
IMAGE = "ghcr.io/nodebb/nodebb@sha256:" + "a" * 64


class PublicFixtureTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.nodebb = (ROOT / "unfathomably-nodebb-smoke.sh").read_text()
        cls.pair = (ROOT / "two-instance-federation-smoke.sh").read_text()
        cls.nodebb_prefix = cls.nodebb.split('\ndocker rm -f -v \\\n    "$PREFIX-nodebb-proxy"', 1)[0]
        cls.pair_prefix, cls.pair_main = cls.pair.split(
            '\nstep "Cleaning any previous smoke containers"', 1)

    def run_fixture(self, public=True, extra=None, pair=False, bootstrap=False):
        temporary = tempfile.TemporaryDirectory(prefix="nodebb-public-config-")
        self.addCleanup(temporary.cleanup)
        work = Path(temporary.name)
        binary = work / "bin"
        binary.mkdir()
        docker = binary / "docker"
        docker.write_text(
            "#!/usr/bin/env python3\nimport json,os,sys\nfrom pathlib import Path\n"
            "with open(os.environ['DOCKER_CALLS'],'a') as f: "
            "f.write(json.dumps(sys.argv[1:])+'\\n')\n"
            "if sys.argv[1:2]==['inspect'] or sys.argv[1:3]==['volume','inspect']:sys.exit(1)\n"
            "if '--name' in sys.argv and sys.argv[sys.argv.index('--name')+1].endswith('-nodebb-setup'):\n"
            " p=Path(os.environ['SMOKE_WORK_DIR'])/'nodebb-config/config.json';p.write_text('{}')\n"
            "print('fixture-token')\n")
        docker.chmod(0o700)
        env = os.environ.copy()
        for key in list(env):
            if key.startswith(("SMOKE_", "NODEBB_", "NODE_TLS_")):
                del env[key]
        env.update(PATH=str(binary) + os.pathsep + env["PATH"],
                   DOCKER_CALLS=str(work / "docker.jsonl"),
                   SMOKE_WORK_DIR=str(work / "fixture"), KEEP_SMOKE="1",
                   SMOKE_A_HOST="private-a", SMOKE_B_HOST="private-b",
                   SMOKE_A_ORIGIN="https://backend.example.org",
                   SMOKE_BOOTSTRAP_ONLY="1" if bootstrap else "0",
                   SMOKE_PUBLIC_ORIGINS="1" if public else "0",
                   NODEBB_PUBLIC_ORIGINS="1" if public else "0",
                   NODEBB_PRIVATE_TLS="0",
                   NODEBB_ORIGIN="https://forum.example.org", NODEBB_IMAGE=IMAGE,
                   SMOKE_BIND_ADDRESS="192.168.250.179")
        env.update(extra or {})
        fixture = work / "fixture"
        fixture.mkdir()
        if pair and bootstrap:
            overrides = '''
sleep() { :; }
prepare_database() { printf 'MIGRATED:%s\\n' "$1"; }
create_users() { printf 'USERS:%s\\n' "$1"; }
start_instance() { printf 'STARTED:%s\\n' "$1"; }
wait_http() { :; }
create_token() { printf 'bootstrap-token'; }
http_json() { printf '{}'; }
'''
            body = self.pair_prefix + overrides + '\nstep "Cleaning any previous smoke containers"' + self.pair_main
        elif pair:
            body = self.pair_prefix + '''
write_secret "$WORK_DIR/generated.exs" "Public fixture" "$A_HOST" pleroma_smoke_a /uploads /static "$A_ORIGIN"
start_instance fixture-a "$A_HOST" 4631 "$WORK_DIR/generated.exs"
'''
        else:
            body = self.nodebb_prefix + '\nwait_nodebb() { :; }\nprepare_nodebb_private_tls\nstart_nodebb\n'
        # Keep SCRIPT_DIR at the real helper directory while the fixture is
        # generated elsewhere. The actual origin parser remains under test.
        body = body.replace('SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"',
                            'SCRIPT_DIR=' + shlex.quote(str(ROOT)))
        script = work / "fixture.sh"
        script.write_text(body)
        result = subprocess.run(["bash", str(script)], env=env, text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                timeout=20)
        calls = [json.loads(line) for line in (work / "docker.jsonl").read_text().splitlines()] if (work / "docker.jsonl").exists() else []
        return result, fixture, calls

    def test_public_nodebb_has_no_transport_plugin_or_public_dns_alias(self):
        result, fixture, calls = self.run_fixture()
        self.assertEqual(result.returncode, 0, result.stdout)
        server = next(call for call in calls if call[0] == "run" and "unfathomably-nodebb-smoke-nodebb" in call)
        self.assertNotIn("NODEBB_ADDITIONAL_PLUGINS=/tmp/nodebb-plugin-smoke-allowlist", server)
        self.assertFalse(any("NODEBB_SMOKE_" in part or "plugin-smoke-allowlist" in part for part in server))
        self.assertFalse(any(part.startswith("CI=") for part in server))
        self.assertIn("CONFIG=/opt/config/config.json", server)
        self.assertEqual(server[server.index("--entrypoint") + 1], "node")
        self.assertEqual(server[server.index(IMAGE) + 1:], ["loader.js", "--no-silent", "--no-daemon"])
        proxy = next(call for call in calls if call[0] == "run" and "unfathomably-nodebb-smoke-nodebb-proxy" in call)
        self.assertIn("nodebb-smoke", proxy)
        self.assertNotIn("forum.example.org", proxy)
        self.assertIn("192.168.250.179:4653:80", proxy)
        self.assertIn("X-Forwarded-Proto https;", (fixture / "nodebb-nginx.conf").read_text())
        self.assertEqual(json.loads((fixture / "nodebb-setup.json").read_text())["url"], "https://forum.example.org")
        token = next(call for call in calls if "/tmp/nodebb-init-token.js" in call)
        self.assertIn("NODEBB_PUBLIC_ORIGINS=1", token)
        for call in calls:
            if call[0] == "run" and IMAGE in call:
                self.assertIn("unfathomably-nodebb-smoke-nodebb-modules:/usr/src/app/node_modules:ro", call)
                self.assertFalse(any(part.startswith("CI=") for part in call))

    def test_private_nodebb_retains_explicit_fixture_shim(self):
        result, fixture, calls = self.run_fixture(public=False)
        self.assertEqual(result.returncode, 0, result.stdout)
        server = next(call for call in calls if call[0] == "run" and "unfathomably-nodebb-smoke-nodebb" in call)
        self.assertFalse(any(part.startswith("CI=") for call in calls for part in call))
        self.assertIn("NODEBB_ADDITIONAL_PLUGINS=/tmp/nodebb-plugin-smoke-allowlist", server)
        self.assertIn("unfathomably-nodebb-smoke-nodebb-modules:/usr/src/app/node_modules", server)
        self.assertIn("X-Forwarded-Proto http;", (fixture / "nodebb-nginx.conf").read_text())

    def test_private_sender_rejects_explicit_ci_configuration_before_start(self):
        for value in ("true", "false", "0"):
            with self.subTest(value=value):
                result, _, calls = self.run_fixture(public=False, extra={"NODEBB_CI": value})
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertFalse(any(call[0] in ("run", "rm") for call in calls))

    def test_public_rejects_insecure_or_mutable_configuration_before_start(self):
        cases = [{"NODEBB_CI": "true"}, {"NODEBB_CI": "false"}, {"NODEBB_CI": "0"},
                 {"NODEBB_ENV": "development"},
                 {"NODE_TLS_REJECT_UNAUTHORIZED": "0"}, {"NODEBB_IMAGE": "ghcr.io/nodebb/nodebb:latest"},
                 {"NODEBB_ORIGIN": "http://forum.example.org"}, {"NODEBB_ORIGIN": "https://nodebb-smoke"},
                 {"SMOKE_A_ORIGIN": ""}, {"NODEBB_PUBLIC_ORIGINS": "unexpected"}]
        for extra in cases:
            with self.subTest(extra=extra):
                result, _, calls = self.run_fixture(extra=extra)
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertFalse(any(call[0] in ("run", "rm") for call in calls))

    def test_backend_scheduler_budget_is_explicit_and_overridable(self):
        for extra, expected in (({}, "+S 2:2 +SDcpu 1 +SDio 1"),
                                ({"SMOKE_ERL_FLAGS": "+S 3:3 +SDcpu 1 +SDio 1"},
                                 "+S 3:3 +SDcpu 1 +SDio 1")):
            with self.subTest(extra=extra):
                result, _, calls = self.run_fixture(pair=True, extra={
                    "SMOKE_B_ORIGIN": "https://backend-b.example.org", **extra})
                self.assertEqual(result.returncode, 0, result.stdout)
                server = next(call for call in calls if call[0] == "run" and "fixture-a" in call)
                self.assertIn("ERL_FLAGS=" + expected, server)

    def test_private_tls_uses_trusted_edge_aliases_without_scheme_rewrites(self):
        result, fixture, calls = self.run_fixture(public=False, extra={
            "NODEBB_PRIVATE_TLS": "1", "SMOKE_A_ORIGIN": "https://smoke-a.test",
            "SMOKE_B_ORIGIN": "https://smoke-b.test"})
        self.assertEqual(result.returncode, 0, result.stdout)
        server = next(call for call in calls if call[0] == "run" and "unfathomably-nodebb-smoke-nodebb" in call)
        self.assertFalse(any(part.startswith("CI=") or part.startswith("NODEBB_SMOKE_A_HOST=") for part in server))
        self.assertIn("NODE_EXTRA_CA_CERTS=/tmp/nodebb-smoke-ca.crt", server)
        self.assertIn("NODEBB_SMOKE_ALLOW_HOSTS=smoke-a.test,smoke-b.test,nodebb-smoke.test", server)
        proxy = next(call for call in calls if call[0] == "run" and "unfathomably-nodebb-smoke-nodebb-proxy" in call)
        self.assertIn("smoke-a.test", proxy)
        self.assertIn("nodebb-smoke.test", proxy)
        config = (fixture / "nodebb-private-tls.conf").read_text()
        self.assertIn("listen 443 ssl", config)
        self.assertIn("proxy_set_header X-Forwarded-Proto https;", config)
        self.assertTrue(json.loads((fixture / "nodebb-config/config.json").read_text())["trust_proxy"])
        verify = ["openssl", "verify", "-CAfile", str(fixture / "tls/ca.crt"),
                  "-verify_hostname", "nodebb-smoke.test", str(fixture / "tls/edge.crt")]
        self.assertEqual(subprocess.run(verify, capture_output=True).returncode, 0)
        verify[-2] = "foreign.example.org"
        self.assertNotEqual(subprocess.run(verify, capture_output=True).returncode, 0)

    def test_public_backend_preserves_ordinary_validation_and_signing(self):
        result, fixture, calls = self.run_fixture(pair=True, bootstrap=False,
            extra={"SMOKE_B_ORIGIN": "https://backend-b.example.org"})
        self.assertEqual(result.returncode, 0, result.stdout)
        config = (fixture / "generated.exs").read_text()
        self.assertIn("skip_thread_containment: false", config)
        self.assertIn("sign_object_fetches: true", config)
        self.assertIn("config :pleroma, :http, private_address_allowlist: []", config)
        self.assertIn("config :pleroma, :media_proxy, enabled: true", config)
        self.assertFalse(any("UNFATHOMABLY_TEST_PRIVATE_FEDERATION" in part for call in calls for part in call))

    def test_bootstrap_only_never_starts_or_migrates_b_or_claims_pair_acceptance(self):
        result, _, _ = self.run_fixture(pair=True, bootstrap=True)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("MIGRATED:pleroma_smoke_a", result.stdout)
        self.assertNotIn("MIGRATED:pleroma_smoke_b", result.stdout)
        self.assertIn("STARTED:unfathomably-pair-smoke-a", result.stdout)
        self.assertNotIn("STARTED:unfathomably-pair-smoke-b", result.stdout)
        self.assertIn("pair_baseline_tested=0", result.stdout)

    def test_json_comprehensions_share_the_assertion_namespace(self):
        body = self.nodebb_prefix + '''
json_assert '{"rows":[{"id":7}]}' 'any(row["id"] == int("7") for row in data["rows"])' 'comprehension scope'
'''
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "assert.sh"
            path.write_text(body)
            env = {**os.environ, "KEEP_SMOKE": "1", "NODEBB_PUBLIC_ORIGINS": "0",
                   "SMOKE_WORK_DIR": directory}
            result = subprocess.run(["bash", str(path)], env=env, text=True,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=20)
            self.assertEqual(result.returncode, 0, result.stdout)

    def test_bootstrap_log_creates_the_requested_work_directory(self):
        with tempfile.TemporaryDirectory(prefix="nodebb-workdir-") as directory:
            work = Path(directory)
            binary = work / "bin"
            binary.mkdir()
            # Stop at the bootstrap boundary before any API or peer mutation.
            for name, body in {
                "docker": "#!/bin/sh\nexit 1\n",
                "bash": "#!/bin/sh\nprintf 'controlled bootstrap failure\\n' >&2\nexit 7\n",
            }.items():
                executable = binary / name
                executable.write_text(body)
                executable.chmod(0o700)
            fixture = work / "previously-absent"
            env = {**os.environ, "PATH": str(binary) + os.pathsep + os.environ["PATH"],
                   "SMOKE_WORK_DIR": str(fixture), "KEEP_SMOKE": "1",
                   "NODEBB_PUBLIC_ORIGINS": "0"}
            result = subprocess.run(["/bin/bash", str(ROOT / "unfathomably-nodebb-smoke.sh")],
                                    env=env, text=True, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, timeout=20)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("controlled bootstrap failure", (fixture / "backend-bootstrap.log").read_text())
            self.assertNotIn("No such file or directory", result.stdout)


if __name__ == "__main__":
    unittest.main()

# end of qualification-nodebb-public.test.py
