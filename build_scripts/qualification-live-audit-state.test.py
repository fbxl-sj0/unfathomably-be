#!/usr/bin/env python3
"""Unfathomably live audit state qualification.

File: qualification-live-audit-state.test.py
Exercise the actual audit lifecycle against a stateful API fixture. Preserve
existing relationships and compensate owned actions after errors. This file
does not contact federated peers or use production accounts.
"""

import importlib.util
from pathlib import Path
import sys
import unittest

spec = importlib.util.spec_from_file_location(
    "unfathomably_live_audit", Path(__file__).with_name("live-federation-compat-audit.py"))
audit = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = audit
spec.loader.exec_module(audit)


class StatefulClient:
    def __init__(self, lane="group", active=False, requested=False):
        self.lane = lane
        self.active = active
        self.requested = requested
        self.calls = []
        self.preview_error = False
        self.join_error = False
        self.join_lost_response = False
        self.join_confirmed = True
        self.cleanup_error = False
        self.cleanup_stuck = False
        self.relationship_rows = None
        self.favourite_error = False
        self.favourite_confirmed = True
        self.favourite = False

    def relationship(self):
        key = "member" if self.lane == "group" else "following"
        return {"id": "target", key: self.active, "requested": self.requested}

    def get(self, path, params=None):
        self.calls.append(("GET", path, params))
        if path.endswith("/lookup"):
            # Deliberately omit embedded state: the audit must read it fresh.
            return {"id": "target", "uri": "https://fixture.invalid/channel"}
        if path.endswith("/relationships"):
            if params != {"id[]": "target"}:
                raise AssertionError("Incorrect relationship ID query")
            if self.relationship_rows is not None:
                return self.relationship_rows
            return [self.relationship()]
        if path.endswith(("/preview", "/items")):
            if self.preview_error:
                raise RuntimeError("preview failed")
            return {"items": [{"id": "item", "status": {"id": "status", "uri": "https://fixture.invalid/post", "favourited": self.favourite}}]}
        raise AssertionError("Unexpected GET: " + path)

    def post_form(self, path, data=None):
        self.calls.append(("POST", path, data))
        if path.endswith(("/join", "/follow")):
            if self.join_error:
                raise RuntimeError("join failed")
            if self.join_confirmed:
                self.active = True
            if self.join_lost_response:
                raise RuntimeError("join response lost")
            return self.relationship()
        if path.endswith(("/leave", "/unfollow")):
            if self.cleanup_error:
                raise RuntimeError("cleanup failed")
            if not self.cleanup_stuck:
                self.active = self.requested = False
            return self.relationship()
        if path.endswith("/favourite"):
            if self.favourite_error:
                raise RuntimeError("favourite failed")
            if self.favourite_confirmed:
                self.favourite = True
            return {"favourited": self.favourite}
        if path.endswith("/unfavourite"):
            self.favourite = False
            return {"favourited": False}
        raise AssertionError("Unexpected POST: " + path)

    def mutations(self):
        return [call[1] for call in self.calls if call[0] == "POST"]


class LiveAuditStateTests(unittest.TestCase):
    def run_audit(self, client, cleanup=True):
        candidate = audit.Candidate(client.lane, "fixture", "https://fixture.invalid/channel", "Fixture")
        return audit.audit_candidate(client, candidate, 1, False, False, False, cleanup)

    def test_existing_follows_are_preserved_for_groups_and_feeds(self):
        for lane in ("group", "source"):
            with self.subTest(lane=lane):
                client = StatefulClient(lane, active=True)
                row = self.run_audit(client)
                self.assertTrue(row["ok"], row)
                self.assertTrue(client.active)
                self.assertEqual(client.mutations(), [])
                self.assertEqual(row["follow_cleanup_mode"], "preserved_preexisting")

    def test_existing_pending_requests_are_preserved(self):
        for lane in ("group", "source"):
            with self.subTest(lane=lane):
                client = StatefulClient(lane, requested=True)
                row = self.run_audit(client)
                self.assertTrue(row["ok"], row)
                self.assertTrue(client.requested)
                self.assertEqual(client.mutations(), [])

    def test_owned_follows_are_removed_and_verified(self):
        for lane in ("group", "source"):
            with self.subTest(lane=lane):
                client = StatefulClient(lane)
                row = self.run_audit(client)
                self.assertTrue(row["ok"], row)
                self.assertFalse(client.active)
                self.assertEqual(len(client.mutations()), 2)
                self.assertEqual(row["follow_cleanup_mode"], "removed_created")
                self.assertEqual(client.calls[-1][1].split("/")[-1], "relationships")

    def test_owned_follow_is_removed_after_preview_failure(self):
        for lane in ("group", "source"):
            with self.subTest(lane=lane):
                client = StatefulClient(lane)
                client.preview_error = True
                row = self.run_audit(client)
                self.assertFalse(row["ok"], row)
                self.assertIn("preview failed", row["error"])
                self.assertFalse(client.active)
                self.assertEqual(row["follow_cleanup_mode"], "removed_created")

    def test_existing_follow_survives_preview_failure(self):
        client = StatefulClient(active=True)
        client.preview_error = True
        row = self.run_audit(client)
        self.assertFalse(row["ok"])
        self.assertTrue(client.active)
        self.assertEqual(client.mutations(), [])

    def test_successful_join_with_lost_response_is_compensated(self):
        client = StatefulClient()
        client.join_lost_response = True
        row = self.run_audit(client)
        self.assertFalse(row["ok"])
        self.assertFalse(client.active)
        self.assertEqual(row["follow_cleanup_mode"], "removed_created")

    def test_failed_join_does_not_emit_an_unnecessary_leave(self):
        client = StatefulClient()
        client.join_error = True
        row = self.run_audit(client)
        self.assertFalse(row["ok"])
        self.assertEqual(len(client.mutations()), 1)
        self.assertEqual(row["follow_cleanup_mode"], "no_created_follow")

    def test_an_id_alone_is_not_follow_confirmation(self):
        client = StatefulClient()
        client.join_confirmed = False
        row = self.run_audit(client)
        self.assertFalse(row["followed"])
        self.assertFalse(row["ok"])

    def test_cleanup_failure_is_not_reported_as_success(self):
        client = StatefulClient()
        client.cleanup_error = True
        row = self.run_audit(client)
        self.assertFalse(row["ok"])
        self.assertIn("cleanup failed", row["follow_cleanup_error"])

    def test_accepted_cleanup_must_actually_remove_the_follow(self):
        client = StatefulClient()
        client.cleanup_stuck = True
        row = self.run_audit(client)
        self.assertFalse(row["ok"])
        self.assertIn("remained", row["follow_cleanup_error"])

    def test_cleanup_disabled_retains_a_new_follow(self):
        client = StatefulClient()
        row = self.run_audit(client, cleanup=False)
        self.assertTrue(row["ok"])
        self.assertTrue(client.active)
        self.assertEqual(len(client.mutations()), 1)

    def test_unknown_relationship_state_causes_no_mutation(self):
        for rows in (None, [], [{"id": "other", "member": False, "requested": False}],
                     [{"id": "target", "member": False}],
                     [{"id": "target", "member": "false", "requested": False}]):
            with self.subTest(rows=rows):
                client = StatefulClient()
                client.relationship_rows = {} if rows is None else rows
                row = self.run_audit(client)
                self.assertFalse(row["ok"])
                self.assertEqual(client.mutations(), [])

    def test_existing_favourite_is_preserved(self):
        client = StatefulClient()
        candidate = audit.Candidate("group", "fixture", "target", "Fixture")
        result = audit.perform_status_actions(client, candidate, {"id": "status", "favourited": True}, True, False, False)
        self.assertEqual(result["unfavourite"], "preserved")
        self.assertEqual(client.mutations(), [])

    def test_failed_favourite_does_not_trigger_unfavourite(self):
        client = StatefulClient()
        client.favourite_error = True
        candidate = audit.Candidate("group", "fixture", "target", "Fixture")
        result = audit.perform_status_actions(client, candidate, {"id": "status", "favourited": False}, True, False, False)
        self.assertTrue(result["favourite"].startswith("failed:"))
        self.assertEqual(len(client.mutations()), 1)

    def test_unconfirmed_favourite_does_not_trigger_unfavourite(self):
        client = StatefulClient()
        client.favourite_confirmed = False
        candidate = audit.Candidate("group", "fixture", "target", "Fixture")
        result = audit.perform_status_actions(client, candidate, {"id": "status", "favourited": False}, True, False, False)
        self.assertTrue(result["favourite"].startswith("failed:"))
        self.assertEqual(len(client.mutations()), 1)

    def test_owned_favourite_is_reversed(self):
        client = StatefulClient()
        candidate = audit.Candidate("group", "fixture", "target", "Fixture")
        result = audit.perform_status_actions(client, candidate, {"id": "status", "favourited": False}, True, False, False)
        self.assertEqual((result["favourite"], result["unfavourite"]), ("ok", "ok"))
        self.assertEqual(len(client.mutations()), 2)


if __name__ == "__main__":
    unittest.main()

# end of qualification-live-audit-state.test.py
