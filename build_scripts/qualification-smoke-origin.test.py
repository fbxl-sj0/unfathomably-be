#!/usr/bin/env python3
# Project: Unfathomably federation smoke tests
# File: qualification-smoke-origin.test.py
# Purpose: Qualify public advertised origins without services or network writes.
# Responsibilities: Validate origins, generated endpoint settings and Docker arguments.
# This file does not start Docker, alter proxies or disable any peer checks.

import importlib.util
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("smoke_origin", HERE / "unfathomably-smoke-origin.py")
ORIGIN = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ORIGIN)
PAIR = (HERE / "two-instance-federation-smoke.sh").read_text()


class SmokeOriginTest(unittest.TestCase):
    def test_canonicalizes_explicit_origins(self):
        cases = [
            ("http://smoke-a:4000", ("http", "smoke-a", 4000, "http://smoke-a:4000")),
            ("https://MATRIX-a.social.fbxl.net:443/",
             ("https", "matrix-a.social.fbxl.net", 443, "https://matrix-a.social.fbxl.net")),
            ("https://peer.test:8443", ("https", "peer.test", 8443, "https://peer.test:8443")),
            ("http://127.0.0.1", ("http", "127.0.0.1", 80, "http://127.0.0.1")),
        ]
        for value, expected in cases:
            with self.subTest(value=value):
                self.assertEqual(ORIGIN.parse_origin(value), expected)

    def test_rejects_non_origins_and_config_interpolation(self):
        for value in ["", "peer.test", "ftp://peer.test", "https://u:p@peer.test",
                      "https://peer.test/path", "https://peer.test?q=1", "https://peer.test#x",
                      "https://peer.test:0", "https://peer.test:65536", "https://peer.test:abc",
                      'https://peer.test\\"', "https://peer.test\n", "https://peer..test",
                      "https://-peer.test", "https://peer_.test", "https://" + "a" * 64 + ".test"]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                ORIGIN.parse_origin(value)

    def test_strict_public_https_origin_keeps_real_dns_and_default_tls(self):
        self.assertEqual(
            ORIGIN.parse_public_https_origin("https://MATRIX-a.social.fbxl.net:443/"),
            ("https", "matrix-a.social.fbxl.net", 443, "https://matrix-a.social.fbxl.net"),
        )

    def test_stock_origin_rejects_private_fixtures_and_nonstandard_tls(self):
        for value in ["http://matrix-a.social.fbxl.net", "https://matrix-a.social.fbxl.net:8443",
                      "https://127.0.0.1", "https://192.168.250.179", "https://8.8.8.8",
                      "https://peer", "https://peer.test", "https://peer.local",
                      "https://peer.internal", "https://peer.home.arpa", "https://peer.onion",
                      "https://example.org", "https://sub.example.com"]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                ORIGIN.parse_public_https_origin(value)

    def test_bind_is_loopback_by_default_or_an_explicit_private_interface(self):
        for value in ["127.0.0.1", "192.168.250.168", "10.1.2.3", "172.31.5.4"]:
            self.assertEqual(ORIGIN.parse_bind_address(value), value)
        for value in ["0.0.0.0", "8.8.8.8", "203.0.113.1", "::", "peer.test"]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                ORIGIN.parse_bind_address(value)

    def test_generated_secret_keeps_bind_port_separate_from_advertised_origin(self):
        function = re.search(r"(?ms)^write_secret\(\) \{\n.*?^\}", PAIR).group(0)
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "secret.exs"
            env = dict(os.environ, SCRIPT_DIR=str(HERE), A_HOST="smoke-a", B_HOST="smoke-b",
                       DB_PASSWORD="fixture-only", DB_CONTAINER="fixture-db", TARGET=str(target))
            for origin, scheme, host, port in [
                ("http://smoke-a:4000", "http", "smoke-a", 4000),
                ("https://matrix-a.social.fbxl.net", "https", "matrix-a.social.fbxl.net", 443),
            ]:
                env["ORIGIN"] = origin
                command = ("set -euo pipefail\n" + function +
                           '\nwrite_secret "$TARGET" "Smoke" smoke-a fixture /uploads /static "$ORIGIN"\n')
                result = subprocess.run(["bash", "-c", command], env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                body = target.read_text()
                self.assertIn(f'url: [scheme: "{scheme}", host: "{host}", port: {port}]', body)
                self.assertIn('    port: 4000,', body)
                self.assertIn(f'  domain: "{host}"', body)

    def test_public_identity_never_becomes_a_private_docker_dns_alias(self):
        function = re.search(r"(?ms)^start_instance\(\) \{\n.*?^\}", PAIR).group(0)
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "arguments"
            env = dict(os.environ, A_HOST="smoke-a", B_HOST="smoke-b", NETWORK="fixture-net",
                       REPO_ROOT="/fixture", MIX_BUILD_PATH="/work/_build/dev", IMAGE="fixture",
                       SMOKE_BIND_ADDRESS="192.168.250.168", CAPTURE=str(target))
            command = ("set -euo pipefail\n" + function +
                       '\ndocker() { printf "%s\\0" "$@" > "$CAPTURE"; }\n' +
                       'start_instance fixture-be smoke-a 4831 /secret.exs\n')
            result = subprocess.run(["bash", "-c", command], env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            arguments = target.read_bytes().decode().split("\0")
            self.assertEqual(arguments[arguments.index("--hostname") + 1], "smoke-a")
            self.assertEqual(arguments[arguments.index("--network-alias") + 1], "smoke-a")
            self.assertIn("192.168.250.168:4831:4000", arguments)
            self.assertIn("127.0.0.1:4831:4000", arguments)


    def test_account_family_can_keep_a_private_proxy_alias_for_a_public_actor(self):
        family = (HERE / "unfathomably-gotosocial-smoke.sh").read_text()
        function = re.search(r"(?ms)^start_be_proxy\(\) \{\n.*?^\}", family).group(0)
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "arguments"
            env = dict(os.environ, SCRIPT_DIR=str(HERE), SMOKE_TLS="0", NETWORK="fixture-net",
                       BE_HOST="matrix-a.social.fbxl.net", BE_PORT="4831", NGINX_IMAGE="fixture",
                       BE_PROXY_CONTAINER="fixture-proxy", BE_NGINX_CONF="/fixture.conf",
                       CAPTURE=str(target))
            env.pop("SMOKE_BIND_ADDRESS", None)
            env.pop("BE_PROXY_ALIAS", None)
            command = ("set -euo pipefail\n" + function +
                       '\ndocker() { printf "%s\\0" "$@" > "$CAPTURE"; }\nstart_be_proxy\n')
            for private in [False, True]:
                if private:
                    env.update(BE_PROXY_ALIAS="be-private.test", SMOKE_BIND_ADDRESS="192.168.250.168")
                result = subprocess.run(["bash", "-c", command], env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                arguments = target.read_bytes().decode().split("\0")
                self.assertEqual(arguments[arguments.index("--network-alias") + 1],
                                 "be-private.test" if private else "matrix-a.social.fbxl.net")
                self.assertIn("127.0.0.1:4831:80", arguments)
                self.assertEqual("192.168.250.168:4831:80" in arguments, private)


if __name__ == "__main__":
    unittest.main()

# end of qualification-smoke-origin.test.py
