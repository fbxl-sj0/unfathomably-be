#!/usr/bin/env python3
"""Unfathomably qualification-public-companion.test.py.

Exercise real evidence validation and the wide dispatcher without networking.
Synthetic receipts test accounting boundaries, not external interoperability.
"""

import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("companion", SOURCE / "unfathomably_public_companion.py")
COMPANION = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(COMPANION)


class PublicCompanionTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="uf-companion-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.candidate = "a" * 64
        self.base = "https://backend.example"
        self.actor = "https://peer.example/video-channels/channel"
        self.image = "chocobozzz/peertube@sha256:" + "b" * 64
        self.run = {"exit": 0, "stop_reason": None, "source_drift": [],
                    "candidate_sha256": self.candidate, "peer_image": self.image}
        self.audit = {"rows": [{"ap_id": self.actor, "ok": True, "resolved": True,
                               "followed": True, "items_count": 1, "native_status_count": 1,
                               "follow_cleanup_mode": "preserved_preexisting",
                               "actions": {key: "ok" for key in
                                           ("favourite", "unfavourite", "reply", "delete_reply")}}]}
        self.lines = [
            "NATIVE_WORKFLOW_RESULT platform=peertube wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed",
            "NATIVE_ORIGINATION_RESULT platform=peertube local_authoring=passed stock_application_state=passed lifecycle=passed",
            "NATIVE_LIFECYCLE_RESULT platform=peertube streaming=passed edits=passed errors=passed retries=passed deletes=passed concurrency=passed",
            "BROWSER_WORKFLOW_RESULT platform=peertube human_workflow=passed browser_errors=0 browser_warnings=0 websocket_errors=0 backend_5xx=0 websocket_connections=1 stream_update_events=1",
            f"PUBLIC_COMPANION_RESULT platform=peertube public_tls=verified stock=1 be_origin={self.base} ap_id={self.actor} candidate_sha256={self.candidate} peer_image={self.image}",
        ] + [f"PUBLIC_CAPABILITY_RESULT platform=peertube capability={cap} result=" +
             ("unsupported" if cap in COMPANION.UNSUPPORTED else "passed")
             for cap in COMPANION.CAPABILITIES]

    def blobs(self):
        return {"run": json.dumps(self.run).encode(), "audit": json.dumps(self.audit).encode(),
                "native": ("\n".join(self.lines) + "\n").encode()}

    def inspect(self, **kwargs):
        return COMPANION.inspect_evidence(self.blobs(), "peertube",
                                         kwargs.get("base", self.base), kwargs.get("actor", self.actor),
                                         kwargs.get("candidate", self.candidate))

    def prepare(self):
        paths = {}
        for key, blob in self.blobs().items():
            paths[key] = self.root / key
            paths[key].write_bytes(blob)
        directory = self.root / "evidence"
        COMPANION.prepare(directory, "peertube", self.base, self.actor, self.candidate, paths)
        return directory

    def test_complete_bound_evidence_passes(self):
        self.assertEqual(len(self.inspect()["capabilities"]), 18)

    def test_wrong_target_backend_and_candidate_rejected(self):
        for kwargs in ({"actor": "https://other.example/channel"},
                       {"base": "https://other.example"}, {"candidate": "c" * 64}, {"actor": ""}):
            with self.subTest(kwargs=kwargs), self.assertRaises(ValueError):
                self.inspect(**kwargs)

    def test_missing_browser_counters_cannot_pass(self):
        self.lines[3] = self.lines[3].replace("browser_warnings=0 ", "")
        with self.assertRaises(ValueError):
            self.inspect()

    def test_browser_errors_cannot_pass(self):
        self.lines[3] = self.lines[3].replace("websocket_errors=0", "websocket_errors=1")
        with self.assertRaises(ValueError):
            self.inspect()

    def test_missing_capability_cannot_pass(self):
        self.lines.pop()
        with self.assertRaises(ValueError):
            self.inspect()

    def test_duplicate_marker_cannot_pass(self):
        self.lines.append(self.lines[-1])
        with self.assertRaises(ValueError):
            self.inspect()

    def test_unqualified_native_dimension_cannot_pass(self):
        self.lines[1] = self.lines[1].replace("lifecycle=passed", "lifecycle=not_tested")
        with self.assertRaises(ValueError):
            self.inspect()

    def test_failed_or_drifted_runner_cannot_pass(self):
        for update in ({"exit": 1}, {"source_drift": ["lib/changed.ex"]}, {"stop_reason": "deadline"}):
            with self.subTest(update=update):
                saved = dict(self.run)
                self.run.update(update)
                with self.assertRaises(ValueError):
                    self.inspect()
                self.run = saved

    def test_no_arbitrary_unsupported_claims(self):
        self.lines[-4] = self.lines[-4].replace("result=passed", "result=unsupported")
        with self.assertRaises(ValueError):
            self.inspect()

    def test_mutable_or_patched_peer_reference_rejected(self):
        self.lines[4] = self.lines[4].replace(self.image, "custom/peertube:latest")
        with self.assertRaises(ValueError):
            self.inspect()

    def test_digests_detect_changed_evidence(self):
        directory = self.prepare()
        (directory / "peertube.native.log").write_text("changed")
        with self.assertRaises(ValueError):
            COMPANION.validate(directory, "peertube", self.base, self.actor, self.candidate)

    def test_existing_receipts_are_not_overwritten(self):
        self.prepare()
        with self.assertRaises(ValueError):
            self.prepare()

    def test_wide_replay_completes_without_contacting_a_peer(self):
        directory = self.prepare()
        for name in ("unfathomably-wide-federation-smoke.sh", "unfathomably-federation-selection.sh",
                     "unfathomably_public_companion.py"):
            shutil.copyfile(SOURCE / name, self.root / name)
        env = {"PATH": os.defpath, "HOME": str(self.root),
               "FEDERATION_WIDE_PUBLIC_EVIDENCE_DIR": str(directory),
               "FEDERATION_WIDE_CANDIDATE_SHA256": self.candidate,
               "FEDERATION_WIDE_PEERTUBE_IDENTIFIER": self.actor}
        command = ["bash", str(self.root / "unfathomably-wide-federation-smoke.sh"),
                   "--public-only", "--no-safety", "--platforms", "peertube", "--public-replies",
                   "--base-url", self.base, "--report-dir", str(self.root / "reports")]
        result = subprocess.run(command, env=env, capture_output=True, text=True, timeout=15)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("\tnot_tested\t", (self.root / "reports/full-matrix.tsv").read_text())


if __name__ == "__main__":
    unittest.main()

# end of qualification-public-companion.test.py
