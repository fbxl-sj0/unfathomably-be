#!/usr/bin/env python3
# Project: Unfathomably federation qualification
# File: unfathomably-block-sync-fault-smoke-test.py
# Purpose: Test fault-harness refusal and restoration without Docker or a peer.
# Responsibilities: Private-origin bounds, isolated-network refusal and fault cleanup.
# This file does not send federation traffic or run application containers.

import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch


SPEC = importlib.util.spec_from_file_location(
    "fault_smoke", Path(__file__).with_name("unfathomably-block-sync-fault-smoke.py"))
HARNESS = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(HARNESS)


class FaultHarnessTest(unittest.TestCase):
    def test_private_https_origin(self):
        self.assertEqual(HARNESS.origin("https://peer.test/"), "https://peer.test")

    def test_rejects_non_fixture_origins(self):
        for value in ("http://peer.test", "https://social.example", "https://peer.test:444",
                      "https://user@peer.test", "https://peer.test/path",
                      "https://peer.test/?key=value", "https://peer.test/#fragment"):
            with self.subTest(value=value), self.assertRaises(RuntimeError):
                HARNESS.origin(value)

    def fixture(self, root):
        proxy = root / "proxy.conf"
        proxy.write_text("server {\n server_name peer.test;\n}\n")
        secret = root / "api.json"
        secret.write_text(json.dumps({"Token": "private-test-placeholder",
                                      "RemoteProfileId": "1"}))
        return HARNESS.Fixture({
            "backend_origin": "https://backend.test", "stock_origin": "https://peer.test",
            "username": "fixture", "network": "private-fixture-net",
            "backend_container": "private-backend", "stock_container": "private-peer",
            "proxy_container": "private-proxy", "proxy_config": str(proxy),
            "stock_api_file": str(secret)}, root)

    def test_restores_proxy_after_operation_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = self.fixture(Path(directory))
            before = fixture.proxy.read_bytes()
            with patch.object(fixture, "run", return_value=""), patch.object(
                    HARNESS.time, "sleep"), self.assertRaisesRegex(ValueError, "operation"):
                with fixture.drop_inbox(fixture.stock):
                    raise ValueError("operation")
            self.assertEqual(fixture.proxy.read_bytes(), before)

    def test_no_delivery_is_not_a_passing_fault(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = self.fixture(Path(directory))
            before = fixture.proxy.read_bytes()
            with patch.object(fixture, "run", return_value=""), patch.object(
                    HARNESS.time, "sleep"), self.assertRaisesRegex(RuntimeError, "No real inbox"):
                with fixture.drop_inbox(fixture.stock):
                    pass
            self.assertEqual(fixture.proxy.read_bytes(), before)

    def test_concurrent_proxy_change_is_preserved(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = self.fixture(Path(directory))
            external = b"independently changed fixture configuration\n"
            with patch.object(fixture, "run", return_value=""), patch.object(
                    HARNESS.time, "sleep"), self.assertRaisesRegex(RuntimeError, "concurrently"):
                with fixture.drop_inbox(fixture.stock):
                    fixture.proxy.write_bytes(external)
                    raise ValueError("operation")
            self.assertEqual(fixture.proxy.read_bytes(), external)

    def test_external_network_is_refused_before_container_operations(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = self.fixture(Path(directory))
            with patch.object(fixture, "run", return_value='[{"Internal":false}]') as runner:
                with self.assertRaisesRegex(RuntimeError, "external route"):
                    fixture.preflight()
            self.assertEqual(runner.call_count, 1)

    def test_fresh_undo_requires_the_matching_fault_direction(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = self.fixture(Path(directory))
            with patch.object(fixture, "be_state") as state:
                with self.assertRaisesRegex(RuntimeError, "pixelfed-block"):
                    fixture.scenario("unfathomably-block", fresh_undo=True)
            state.assert_not_called()


if __name__ == "__main__":
    unittest.main()

# end of unfathomably-block-sync-fault-smoke-test.py
