#!/usr/bin/env python3
# Project: Unfathomably stock peer qualification
# File: qualification-pixelfed-private-peer.test.py
# Purpose: Keep the Pixelfed fixture on private, explicitly trusted addresses.
# Responsibilities: Exercise real shell setup helpers without starting Docker.
# This file does not modify peer source or relax production fetch policy.

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
SOURCE = (HERE / "unfathomably-pixelfed-smoke.sh").read_text()
FUNCTIONS = SOURCE[SOURCE.index("validate_pixelfed_network() {"):
                   SOURCE.index("write_pixelfed_env() {")]


class PrivatePeerTest(unittest.TestCase):
    def run_helper(self, network="172.30.241.0/24", address="172.30.241.7", peer="qa-net"):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            docker = root / "docker"
            docker.write_text("#!/bin/sh\nprintf '%s\\n' \"$FIXTURE_NETWORKS\"\n")
            docker.chmod(0o700)
            env = os.environ.copy()
            env.update(PATH=str(root) + os.pathsep + env["PATH"],
                       NETWORK_SUBNET=network, NETWORK="qa-net",
                       BE_PROXY_CONTAINER="qa-backend-proxy",
                       PIXELFED_ENV=str(root / ".env"),
                       FIXTURE_NETWORKS=json.dumps({peer: {"IPAddress": address}}))
            result = subprocess.run(
                ["bash", "-c", "set -euo pipefail\n" + FUNCTIONS +
                 "\nvalidate_pixelfed_network\nconfigure_pixelfed_private_peer\n"],
                env=env, capture_output=True, text=True,
            )
            output = root / ".env"
            return result, output.read_text() if output.exists() else ""

    def test_allows_only_the_exact_backend_proxy(self):
        result, output = self.run_helper()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(output.strip(), "AP_ALLOWED_PRIVATE_ADDRESSES=172.30.241.7")

    def test_rejects_public_reserved_and_ipv6_networks(self):
        for network in ("11.241.0.0/24", "192.0.2.0/24", "127.0.0.0/8", "fd00::/64"):
            with self.subTest(network=network):
                result, output = self.run_helper(network=network)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(output, "")

    def test_rejects_other_network_and_invalid_proxy_addresses(self):
        for address in ("172.30.242.7", "172.30.241.0", "172.30.241.255", "not-an-ip"):
            with self.subTest(address=address):
                result, output = self.run_helper(address=address)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(output, "")
        result, output = self.run_helper(peer="other-net")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(output, "")

    def test_configures_the_peer_before_stock_application_startup(self):
        self.assertIn('NETWORK_SUBNET="${PIXELFED_NETWORK_SUBNET:-172.30.241.0/24}"', SOURCE)
        self.assertIn('log "Migrating and starting stock Pixelfed"\n'
                      'configure_pixelfed_private_peer\nmigrate_pixelfed', SOURCE)
        self.assertNotIn("AP_ALLOW_UNRESOLVED_HOSTS=", SOURCE)


if __name__ == "__main__":
    unittest.main()

# end of qualification-pixelfed-private-peer.test.py
