#!/usr/bin/env python3
# Project: Unfathomably unmodified-peer qualification
# File: qualification-piefed-origin.test.py
# Purpose: Exercise PieFed HTTPS preflight without starting services.
# Responsibilities: Early rejection, real public identities and image provenance.
# This file does not change DNS, TLS, peer source or production routes.

import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
SOURCE = (HERE / "unfathomably-piefed-smoke.sh").read_text()


class PieFedOriginTest(unittest.TestCase):
    def configuration(self, changes=None):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            marker = root / "docker-called"
            docker = root / "docker"
            docker.write_text('#!/bin/sh\nprintf called > "$DOCKER_MARKER"\nexit 87\n')
            docker.chmod(0o700)
            env = dict(os.environ, PATH=str(root) + os.pathsep + os.environ["PATH"],
                       DOCKER_MARKER=str(marker), SMOKE_PREFIX="origin-preflight",
                       SMOKE_A_ORIGIN="https://matrix-a.social.fbxl.net",
                       SMOKE_B_ORIGIN="https://matrix-b.social.fbxl.net",
                       PIEFED_ORIGIN="https://matrix-piefed.social.fbxl.net",
                       PIEFED_PROXY_ALIAS="piefed-private.test", KEEP_SMOKE="0",
                       SMOKE_BIND_ADDRESS="192.168.250.179",
                       SMOKE_WORK_DIR=str(root / "must-not-exist"),
                       PIEFED_SMOKE_VALIDATE_ORIGINS="1",
                       PIEFED_SOURCE_ARCHIVE="", PIEFED_SOURCE_REVISION="",
                       PIEFED_ARCHIVE_SHA256="")
            env.update(changes or {})
            result = subprocess.run(["bash", str(HERE / "unfathomably-piefed-smoke.sh")],
                                    env=env, capture_output=True, text=True, timeout=15)
            self.assertFalse(marker.exists(), result.stdout + result.stderr)
            self.assertFalse((root / "must-not-exist").exists())
            return result

    def test_origin_only_preflight_is_side_effect_free(self):
        result = self.configuration()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("proxy=piefed-private.test", result.stdout)
        self.assertIn("bind=192.168.250.179", result.stdout)

    def test_missing_origins_fail_before_any_cleanup(self):
        for name in ["SMOKE_A_ORIGIN", "SMOKE_B_ORIGIN", "PIEFED_ORIGIN"]:
            with self.subTest(name=name):
                self.assertNotEqual(self.configuration({name: ""}).returncode, 0)

    def test_private_and_insecure_origins_are_not_stock_qualification(self):
        for name in ["SMOKE_A_ORIGIN", "SMOKE_B_ORIGIN", "PIEFED_ORIGIN"]:
            for value in ["http://matrix-piefed.social.fbxl.net", "https://peer.test",
                          "https://127.0.0.1", "https://matrix-piefed.social.fbxl.net:8443"]:
                with self.subTest(name=name, value=value):
                    self.assertNotEqual(self.configuration({name: value}).returncode, 0)

    def test_origin_identity_cannot_collapse_across_servers(self):
        for name in ["SMOKE_B_ORIGIN", "PIEFED_ORIGIN"]:
            result = self.configuration({name: "https://MATRIX-a.social.fbxl.net:443/"})
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("distinct", result.stderr)

    def test_public_names_cannot_become_private_proxy_aliases(self):
        for value in ["matrix-a.social.fbxl.net", "MATRIX-PIEFED.social.fbxl.net",
                      "matrix-b.social.fbxl.net", "alias with spaces"]:
            with self.subTest(value=value):
                self.assertNotEqual(self.configuration({"PIEFED_PROXY_ALIAS": value}).returncode, 0)

    def test_publication_requires_a_narrow_explicit_interface(self):
        self.assertNotEqual(self.configuration({"SMOKE_BIND_ADDRESS": "0.0.0.0"}).returncode, 0)

    def test_missing_source_pins_fail_before_docker_or_workdir_creation(self):
        result = self.configuration({"PIEFED_SMOKE_VALIDATE_ORIGINS": "0"})
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("pinned", result.stderr)

    def test_proxy_preserves_loopback_and_adds_only_the_explicit_lan_bind(self):
        function = re.search(r"(?ms)^start_piefed_proxy\(\) \{\n.*?^\}", SOURCE).group(0)
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "arguments"
            env = dict(os.environ, PREFIX="fixture", NETWORK="fixture-net", WORK_DIR="/fixture",
                       PIEFED_PORT="4634", PIEFED_PROXY_ALIAS="piefed-private.test",
                       NGINX_IMAGE="fixture", CAPTURE=str(target))
            command = ("set -euo pipefail\n" + function +
                       '\ndocker() { printf "%s\\0" "$@" > "$CAPTURE"; }\nstart_piefed_proxy\n')
            for bind in ["127.0.0.1", "192.168.250.179"]:
                env["SMOKE_BIND_ADDRESS"] = bind
                result = subprocess.run(["bash", "-c", command], env=env,
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                args = target.read_bytes().decode().split("\0")
                self.assertEqual(args[args.index("--network-alias") + 1], "piefed-private.test")
                self.assertIn("127.0.0.1:4634:80", args)
                self.assertEqual("192.168.250.179:4634:80" in args, bind != "127.0.0.1")

    def test_cached_private_http_image_is_not_relabelled_as_stock(self):
        function = "ensure_piefed_image() {" + SOURCE.split("ensure_piefed_image() {", 1)[1].split(
            "\nwrite_piefed_proxy_config() {", 1)[0]
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "build-called"
            env = dict(os.environ, SCRIPT_DIR=str(HERE), PIEFED_SOURCE_ARCHIVE="/fixture/source.tar.gz",
                       PIEFED_SOURCE_REVISION="a" * 40, PIEFED_ARCHIVE_SHA256="b" * 64,
                       PIEFED_IMAGE="fixture", PIEFED_REBUILD="0", BUILD_MARKER=str(target))
            command = ('set -euo pipefail\nfail() { printf "%s\\n" "$*" >&2; exit 13; }\n' +
                       'python3() { if [ "$1" = "$SCRIPT_DIR/unfathomably-stock-source-archive.py" ]; '
                       'then return 0; fi; command python3 "$@"; }\n' +
                       'docker() { if [ "$1 $2" = "image inspect" ]; then '
                       'if [ "${3:-}" = "--format" ]; then printf "%s\\n" "$IMAGE_LABELS"; fi; '
                       'return 0; fi; printf called > "$BUILD_MARKER"; return 91; }\n' +
                       function + '\nensure_piefed_image\n')
            for profile, expected in [("private-http-v2", 13), ("stock-https-v1", 0)]:
                env["IMAGE_LABELS"] = json.dumps({
                    "org.opencontainers.image.revision": "a" * 40,
                    "org.unfathomably.stock.archive-sha256": "b" * 64,
                    "org.unfathomably.stock.profile": profile,
                })
                result = subprocess.run(["bash", "-c", command], env=env,
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode, expected, result.stderr)
                self.assertFalse(target.exists())

    def test_no_peer_rewrites_or_fetch_policy_bypass_remain(self):
        for forbidden in ["patch_piefed_source_for_smoke", "PIEFED_SMOKE_ALLOW_PRIVATE_HTTP",
                          "SESSION_COOKIE_SECURE=0", '"HTTP_PROTOCOL=http"', "git clone"]:
            self.assertNotIn(forbidden, SOURCE)
        self.assertIn("proxy_set_header X-Forwarded-Proto https;", SOURCE)
        self.assertLess(SOURCE.index("--public-https"), SOURCE.index("trap cleanup EXIT"))


if __name__ == "__main__":
    unittest.main()

# end of qualification-piefed-origin.test.py
