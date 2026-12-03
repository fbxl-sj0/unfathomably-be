#!/usr/bin/env python3
"""Unfathomably Discourse evidence-bundle replay checks.

Project: Unfathomably federation matrix
---------------------------------------

File: qualification-discourse-companion.test.py

Purpose:

    Check the Discourse companion's evidence boundary and replay the captured
    QA bundle without contacting the peer or backend.

Responsibilities:

    * check the exact required phase-file inventory
    * reject incomplete evidence and altered prepared bytes
    * bind replay to the recorded backend, actor and candidate

This file intentionally does NOT contain:

    * live interoperability probes
    * browser automation or database access
    * production release or deployment steps
"""

import os
from pathlib import Path
import shutil
import tempfile
import unittest

import unfathomably_public_companion as companion


EXPECTED_BASE = "https://matrix-piefed-a.social.fbxl.net"
EXPECTED_ACTOR = "https://matrix-piefed-b.social.fbxl.net/ap/actor/03881a1f15d915fb5e7a481295641d2f"
EVIDENCE_DIRECTORY = os.environ.get("UNFATHOMABLY_DISCOURSE_COMPANION_BUNDLE")
CANDIDATE_SHA256 = os.environ.get("UNFATHOMABLY_DISCOURSE_CANDIDATE_SHA256")


class DiscourseCompanionContractTests(unittest.TestCase):
    def test_discourse_file_map_contains_every_phase(self):
        expected = set(companion.FILES) | set(companion.DISCOURSE_PHASE_FILES)
        self.assertEqual(set(companion.evidence_files("discourse")), expected)
        self.assertEqual(len(companion.DISCOURSE_PHASE_FILES), 24)

    def test_prepare_rejects_an_incomplete_phase_set_before_writing(self):
        with tempfile.TemporaryDirectory(prefix="discourse-companion-empty-") as temporary:
            target = Path(temporary) / "bundle"
            with self.assertRaisesRegex(ValueError, "exact evidence file set"):
                companion.prepare_blobs(
                    target, "discourse", EXPECTED_BASE, EXPECTED_ACTOR, "e" * 64,
                    {"audit": b"", "native": b"", "run": b""},
                )
            self.assertFalse(target.exists())


@unittest.skipUnless(EVIDENCE_DIRECTORY and CANDIDATE_SHA256,
                     "set bundle and candidate environment variables for captured-evidence replay")
class CapturedDiscourseBundleTests(unittest.TestCase):
    def setUp(self):
        self.bundle = Path(EVIDENCE_DIRECTORY)
        self.assertTrue(self.bundle.is_dir(), "captured evidence directory is missing")
        self.temporary = tempfile.TemporaryDirectory(prefix="discourse-companion-replay-")
        self.addCleanup(self.temporary.cleanup)

    def validate(self, directory=None, *, candidate=CANDIDATE_SHA256, actor=EXPECTED_ACTOR):
        return companion.validate(directory or self.bundle, "discourse", EXPECTED_BASE,
                                  actor, candidate)

    def test_captured_bundle_replays_for_its_candidate_and_actor(self):
        verified = self.validate()
        self.assertEqual(verified["candidate_sha256"], CANDIDATE_SHA256)
        self.assertEqual(verified["ap_id"], EXPECTED_ACTOR)
        self.assertEqual(len(verified["capabilities"]), 18)
        self.assertEqual(verified["capabilities"]["remote_moderation_local_group"][0], "unsupported")
        self.assertEqual(verified["capabilities"]["remote_modlog_visible"][0], "unsupported")

    def test_changed_raw_phase_bytes_are_rejected(self):
        altered = Path(self.temporary.name) / "altered"
        shutil.copytree(self.bundle, altered)
        source = altered / "discourse.stock-source-receipt.json"
        source.write_bytes(source.read_bytes() + b" ")
        with self.assertRaisesRegex(ValueError, "evidence digest mismatch"):
            self.validate(altered)

    def test_missing_phase_receipt_is_rejected(self):
        altered = Path(self.temporary.name) / "missing"
        shutil.copytree(self.bundle, altered)
        (altered / "discourse.protocol-r7-result.json").unlink()
        with self.assertRaisesRegex(ValueError, "evidence must be regular files"):
            self.validate(altered)

    def test_candidate_and_actor_cannot_be_substituted(self):
        with self.assertRaises(ValueError):
            self.validate(candidate="f" * 64)
        with self.assertRaises(ValueError):
            self.validate(actor="https://matrix-piefed-b.social.fbxl.net/ap/actor/other")


if __name__ == "__main__":
    unittest.main()


# end of qualification-discourse-companion.test.py
