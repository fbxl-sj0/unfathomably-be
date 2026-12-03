#!/usr/bin/env python3
"""Unfathomably public matrix result qualification.

File: qualification-public-matrix-results.test.py
Run the actual shell dispatcher and report recorder with an isolated fake
auditor. Prove that successful discovery cannot mask rejected or incomplete
coverage. This file does not contact peers, build images, or publish activities.
"""

import csv
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class PublicMatrixResultTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="uf-public-matrix-results-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        source = Path(__file__).resolve().parent
        for name in ("unfathomably-wide-federation-smoke.sh",
                     "unfathomably-federation-selection.sh"):
            shutil.copyfile(source / name, self.root / name)
        # Only the transport is replaced. The production dispatcher, summary
        # parser, capability accounting, and final exit logic remain real.
        (self.root / "live-federation-compat-audit.py").write_text(
            "import argparse,json,os,pathlib\n"
            "p=argparse.ArgumentParser()\n"
            "p.add_argument('--report');p.add_argument('--only-platform')\n"
            "a,_=p.parse_known_args()\n"
            "rows=json.loads(os.environ['UF_PUBLIC_ROWS'])\n"
            "mode=os.environ.get('UF_PUBLIC_REPORT_MODE','json')\n"
            "if mode=='malformed':pathlib.Path(a.report).write_text('{broken')\n"
            "elif mode!='missing':pathlib.Path(a.report).write_text(json.dumps({'rows':[rows[a.only_platform]]}))\n"
            "raise SystemExit(int(os.environ.get('UF_PUBLIC_AUDITOR_EXIT','0')))\n"
        )
        self.row = {
            "ok": True, "resolved": True, "followed": True,
            "items_count": 1, "native_status_count": 1,
            "follow_cleanup": True,
            "follow_preexisting": False, "follow_cleanup_mode": "removed_created",
            "actions": {"favourite": "ok", "unfavourite": "ok",
                        "reply": "ok", "delete_reply": "ok"},
        }

    def invoke(self, rows=None, partial=False, report_mode="json", auditor_exit=0):
        tool_dirs = []
        for executable in (shutil.which("bash"), shutil.which("python3")):
            self.assertIsNotNone(executable)
            directory = str(Path(executable).parent)
            if directory not in tool_dirs:
                tool_dirs.append(directory)
        if rows is None:
            rows = {"nodebb": self.row}
        report = self.root / "reports"
        env = {
            "PATH": os.pathsep.join(tool_dirs + [os.defpath]),
            "HOME": str(self.root), "UF_PUBLIC_ROWS": json.dumps(rows),
            "UF_PUBLIC_REPORT_MODE": report_mode,
            "UF_PUBLIC_AUDITOR_EXIT": str(auditor_exit),
        }
        command = ["bash", str(self.root / "unfathomably-wide-federation-smoke.sh"),
                   "--public-only", "--no-safety", "--base-url", "https://fixture.invalid",
                   "--token", "isolated-fixture-token", "--platforms", ",".join(rows),
                   "--report-dir", str(report)]
        if partial:
            command.append("--allow-partial")
        result = subprocess.run(command, env=env, capture_output=True, text=True, timeout=15)
        with (report / "summary.tsv").open() as stream:
            summary = list(csv.DictReader(stream, delimiter="\t"))
        with (report / "full-matrix.tsv").open() as stream:
            matrix = list(csv.DictReader(stream, delimiter="\t"))
        return result, summary, matrix

    def test_full_mode_rejects_untested_reverse_paths_after_successful_discovery(self):
        result, summary, matrix = self.invoke()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual(summary[0]["public_result"], "tested")
        self.assertEqual(summary[0]["full_result"], "not_tested")
        self.assertTrue(any(row["result"] == "not_tested" for row in matrix))

    def test_explicit_partial_mode_retains_unmeasured_capabilities(self):
        result, summary, matrix = self.invoke(partial=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(summary[0]["full_result"], "passed")
        self.assertTrue(any(row["result"] == "not_tested" for row in matrix))

    def test_partial_mode_does_not_hide_a_tested_failure(self):
        self.row["resolved"] = False
        result, summary, matrix = self.invoke(partial=True)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual(summary[0]["full_result"], "failed")
        self.assertTrue(any(row["result"] == "failed" for row in matrix))

    def test_reported_failure_survives_a_successful_auditor_exit(self):
        self.row["ok"] = False
        result, summary, _ = self.invoke(partial=True)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual(summary[0]["public_result"], "not_tested")

    def test_preserving_an_existing_follow_is_not_unfollow_evidence(self):
        self.row.update(follow_preexisting=True, follow_cleanup_mode="preserved_preexisting")
        result, _, matrix = self.invoke(partial=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        cleanup = next(row for row in matrix if row["capability"] == "local_unfollow_remote")
        self.assertEqual(cleanup["result"], "not_tested")

    def test_missing_cleanup_ownership_is_not_unfollow_evidence(self):
        self.row.pop("follow_cleanup_mode")
        result, _, matrix = self.invoke(partial=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        cleanup = next(row for row in matrix if row["capability"] == "local_unfollow_remote")
        self.assertEqual(cleanup["result"], "not_tested")

    def test_malformed_report_cannot_pass(self):
        result, summary, _ = self.invoke(partial=True, report_mode="malformed")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual(summary[0]["full_result"], "failed")

    def test_missing_report_cannot_pass(self):
        result, summary, _ = self.invoke(partial=True, report_mode="missing")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual(summary[0]["full_result"], "failed")

    def test_failed_auditor_exit_cannot_pass_with_success_data(self):
        result, _, _ = self.invoke(partial=True, auditor_exit=17)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)

    def test_failed_platform_does_not_stop_later_reports_or_clear_failure(self):
        failed = dict(self.row, resolved=False)
        result, summary, _ = self.invoke(rows={"nodebb": failed, "discourse": self.row}, partial=True)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual([row["platform"] for row in summary], ["nodebb", "discourse"])
        self.assertEqual([row["full_result"] for row in summary], ["failed", "passed"])


if __name__ == "__main__":
    unittest.main()

# end of qualification-public-matrix-results.test.py
