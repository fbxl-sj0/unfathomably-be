#!/usr/bin/env python3
"""Unfathomably NodeBB companion accounting qualification.

File: qualification-nodebb-companion.test.py
Exercise the actual producer and validator using explicitly synthetic receipts.
These tests do not claim stock interoperability, browser coverage or deployment.
"""

import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

import unfathomably_public_companion as companion


SPEC = importlib.util.spec_from_file_location(
    "nodebb_producer", Path(__file__).with_name("unfathomably-nodebb-public-companion.py")
)
PRODUCER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PRODUCER)


class NodeBBCompanionTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="nodebb-companion-test-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.base = "https://backend.example"
        self.actor = "https://peer.example/category/7"
        self.identity = {
            "parent_candidate_sha256": "a" * 64,
            "overlays": {"lib/qualified.ex": "c" * 64},
            "frontend_sha256": "d" * 64,
            "runtime_config": {"media_proxy.enabled": True},
        }
        self.candidate = companion.sha(json.dumps(self.identity, sort_keys=True).encode())
        self.image = "ghcr.io/nodebb/nodebb@sha256:" + "b" * 64
        base = {"exit": 0, "candidate_sha256": self.candidate, "production_changed": False}
        self.phases = {name: copy.deepcopy(base) for name in PRODUCER.PHASES}
        self.phases["protocol"]["script_sha256"] = "e" * 64
        self.phases["stock"].update({
            "candidate_identity": self.identity, "runtime_source_hashes": self.identity["overlays"],
            "peer_image": self.image, "public_tls_verified": True, "ci_absent": True,
            "stock_source_unmodified": True, "no_transport_rewrites": True, "source_drift": [],
            "be_origin": self.base, "ap_id": self.actor, "protocol_script_sha256": "e" * 64,
        })
        self.phases["browser"]["browsers"] = []
        for index, action in enumerate(("publish", "reply")):
            status = {"id": str(index), "uri": self.base + "/objects/" + str(index),
                      "group": {"ap_id": self.actor}}
            marker = ("BROWSER_WORKFLOW_RESULT platform=nodebb human_workflow=passed "
                      "browser_errors=0 browser_warnings=0 websocket_errors=0 backend_5xx=0 "
                      "websocket_connections=1 stream_update_events=1\n")
            self.phases["browser"]["browsers"].append({
                "action": action, "exit": 0, "stderr": marker,
                "stdout": json.dumps({"status": status}),
                "delivery": {"id": status["id"], "uri": status["uri"], "stored_before_api_read": True},
            })
        self.check("edits", "bidirectional_edits_and_delete", {
            "native_edit_received": True, "local_edit_received": True, "edited_reply_deleted": True,
        })
        self.check("retry", "stock_native_retry_after_qa_outage", {
            "expected_qa_outage_http": 502, "retry": {"attempts": 2},
            "received_after_stock_retry": True, "deleted_after_retry": True,
        })
        self.check("concurrency", "concurrent_local_category_topics", {
            "parallel_posts": 2, "native_topics": [
                {"uri": self.base + "/objects/" + str(i), "native_tid": str(i),
                 "stored_before_api_read": True, "deleted": True} for i in (1, 2)
            ],
        })
        self.check("follows", "bidirectional_group_follow_cycle", {
            "category_actor": self.actor, "native_follow_accepted": True,
            "native_unfollowed": True, "local_unfollowed": True, "local_follow_accepted": True,
            "local_group_post_delivered": True, "remote_category_identity_preserved": True,
            "local_group_post_deleted": True,
        })
        self.audit = {"rows": [{
            "ap_id": self.actor, "ok": True, "resolved": True, "followed": True,
            "items_count": 1, "native_status_count": 1,
            "actions": {key: "ok" for key in ("favourite", "unfavourite", "reply", "delete_reply")},
        }]}

    def check(self, phase, name, detail):
        self.phases[phase]["checks"] = {name: {"result": "passed", "detail": detail}}

    def produce(self):
        paths = {}
        for name, phase in self.phases.items():
            paths[name] = self.root / ("phase-" + name + ".json")
            paths[name].write_text(json.dumps(phase))
        audit = self.root / "audit.json"
        audit.write_text(json.dumps(self.audit))
        log = self.root / "native.log"
        log.write_text("\n".join((
            "Testing NodeBB category topic delivery into Unfathomably",
            "Testing Unfathomably topic delivery into the followed NodeBB category",
            "Testing local Group delivery to its native remote-category representation",
            "Deleting posts and unfollowing groups",
            "Unfathomably/NodeBB protocol smoke test passed.",
        )))
        return PRODUCER.produce(self.root / "output", self.base, self.actor, self.candidate,
                                audit, log, paths)

    def test_complete_measured_contract_is_accepted(self):
        self.assertEqual(len(self.produce()["capabilities"]), 18)

    def test_each_failed_phase_is_rejected(self):
        for name in PRODUCER.PHASES:
            with self.subTest(name=name):
                self.phases[name]["exit"] = 1
                with self.assertRaises(ValueError):
                    self.produce()
                self.phases[name]["exit"] = 0

    def test_unknown_candidate_cannot_pass(self):
        self.phases["edits"]["candidate_sha256"] = "f" * 64
        with self.assertRaises(ValueError):
            self.produce()

    def test_missing_browser_delivery_cannot_pass(self):
        self.phases["browser"]["browsers"][0]["delivery"]["stored_before_api_read"] = False
        with self.assertRaises(ValueError):
            self.produce()

    def test_another_group_browser_cannot_pass(self):
        row = self.phases["browser"]["browsers"][0]
        status = json.loads(row["stdout"])
        status["status"]["group"]["ap_id"] = "https://peer.example/category/8"
        row["stdout"] = json.dumps(status)
        with self.assertRaises(ValueError):
            self.produce()

    def test_unobserved_retry_cannot_pass(self):
        self.phases["retry"]["checks"]["stock_native_retry_after_qa_outage"]["detail"]["retry"]["attempts"] = 1
        with self.assertRaises(ValueError):
            self.produce()

    def test_serial_or_missing_concurrent_post_cannot_pass(self):
        self.phases["concurrency"]["checks"]["concurrent_local_category_topics"]["detail"]["parallel_posts"] = 1
        with self.assertRaises(ValueError):
            self.produce()

    def test_ci_or_transport_shim_cannot_pass(self):
        for key in ("ci_absent", "stock_source_unmodified", "no_transport_rewrites", "public_tls_verified"):
            with self.subTest(key=key):
                self.phases["stock"][key] = False
                with self.assertRaises(ValueError):
                    self.produce()
                self.phases["stock"][key] = True

    def test_runtime_source_drift_cannot_pass(self):
        self.phases["stock"]["runtime_source_hashes"] = {"lib/changed.ex": "f" * 64}
        with self.assertRaises(ValueError):
            self.produce()

    def test_browser_errors_cannot_pass(self):
        row = self.phases["browser"]["browsers"][0]
        row["stderr"] = row["stderr"].replace("browser_errors=0", "browser_errors=1")
        with self.assertRaises(ValueError):
            self.produce()

    def test_prepared_bytes_are_revalidated(self):
        self.produce()
        result = companion.validate(self.root / "output", "nodebb", self.base, self.actor, self.candidate)
        self.assertEqual(result["ap_id"], self.actor)


if __name__ == "__main__":
    unittest.main()

# end of qualification-nodebb-companion.test.py
