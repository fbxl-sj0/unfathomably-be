#!/usr/bin/env python3
"""Unfathomably qualification: qualification-matrix-results.test.py.

Exercise real dispatcher exit status and reports using disposable fake peers.
Owns only its temporary fixture; never builds images or contacts a server.
These tests prove result accounting, not actual federation compatibility.
"""
import csv
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class MatrixResultTests(unittest.TestCase):
    """A successful peer exit must not hide contradictory result evidence."""

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="uf-matrix-results-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        source = Path(__file__).resolve().parent
        for name in ("unfathomably-wide-federation-smoke.sh",
                     "unfathomably-federation-selection.sh"):
            shutil.copyfile(source / name, self.root / name)
        (self.root / "unfathomably-smoke-image.sh").write_text(
            "#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
        for platform in ("bookwyrm", "bonfire-valueflows"):
            (self.root / f"unfathomably-{platform}-smoke.sh").write_text(
                '#!/usr/bin/env bash\nprintf "%s\\n" "$UF_RESULT_FIXTURE"\n'
                'exit "${UF_RESULT_EXIT:-0}"\n', encoding="utf-8")
        self.lines = [
            "* supported: isolated result-accounting fixture",
            "NATIVE_WORKFLOW_RESULT platform=bookwyrm wire=passed "
            "remote_application_state=passed human_workflow=passed lifecycle=passed",
            "NATIVE_ORIGINATION_RESULT platform=bookwyrm local_authoring=passed "
            "stock_application_state=passed lifecycle=passed",
            "BROWSER_WORKFLOW_RESULT platform=bookwyrm human_workflow=passed "
            "tasks=1 direct_actions=1 instrument_interactions=1 natural_instruments=1 "
            "websocket_connections=1 stream_update_events=1 browser_errors=0 "
            "browser_warnings=0 websocket_errors=0 backend_5xx=0",
            "NATIVE_WORKFLOW_STREAM platform=bookwyrm result=passed "
            "update_events=1 navigation_count=0",
        ]

    @staticmethod
    def shell_path(path):
        resolved = Path(path).resolve()
        if os.name == "nt":
            drive = resolved.drive.rstrip(":").lower()
            return "/" + drive + resolved.as_posix()[2:]
        return str(resolved)

    def invoke_matrix(self, report=None, tmpdir=None, wire_only=False, peer_exit=0,
                      platform="bookwyrm"):
        tool_dirs = []
        for executable in (shutil.which("bash"), shutil.which("python3")):
            self.assertIsNotNone(executable, "matrix test requires bash and python3")
            tool_dir = str(Path(executable).parent)
            if tool_dir not in tool_dirs:
                tool_dirs.append(tool_dir)
        environment = {
            "PATH": os.pathsep.join(tool_dirs + [os.defpath]), "HOME": str(self.root),
            "UF_RESULT_FIXTURE": "\n".join(self.lines),
            "UF_RESULT_EXIT": str(peer_exit),
        }
        if tmpdir is not None:
            environment["TMPDIR"] = self.shell_path(tmpdir)

        command = ["bash", str(self.root / "unfathomably-wide-federation-smoke.sh"),
                   "--local-only", "--no-safety", "--local-platforms", platform,
                   ]
        if report is not None:
            command.extend(["--report-dir", str(report)])
        if wire_only:
            command.append("--allow-wire-only")
        return subprocess.run(command, env=environment, capture_output=True,
                              text=True, timeout=15)

    def run_matrix(self, expected, diagnostic=None, peer_exit=0, wire_only=False,
                   default_report=False, platform="bookwyrm"):
        report = self.root / "reports"
        if default_report:
            report_argument = None
            tmpdir = self.root
        else:
            report_argument = report
            tmpdir = None

        result = self.invoke_matrix(report=report_argument, tmpdir=tmpdir,
                                    wire_only=wire_only, peer_exit=peer_exit, platform=platform)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        if default_report:
            prefix = "Reports: "
            report_lines = [line for line in result.stdout.splitlines()
                            if line.startswith(prefix)]
            self.assertEqual(len(report_lines), 1, result.stdout + result.stderr)
            self.assertIn("Local adapter summary:", result.stdout)
            self.assertIn("bookwyrm\tpassed\t", result.stdout)
            return result

        with (report / "local-adapter-summary.tsv").open(encoding="utf-8") as stream:
            rows = list(csv.DictReader(stream, delimiter="\t"))
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["platform"], platform)
        self.assertEqual(rows[0]["result"], "passed" if expected == 0 else "failed")
        if diagnostic:
            self.assertIn(diagnostic, (report / "local-adapter-matrix.tsv").read_text(
                encoding="utf-8"))
        return result

    def use_bonfire_results(self, *provenance):
        self.lines = [line.replace("platform=bookwyrm", "platform=bonfire-valueflows")
                      for line in self.lines]
        self.lines.extend(f"NATIVE_PEER_PROVENANCE {fields}" for fields in provenance)

    def test_bonfire_stock_result_passes(self):
        self.use_bonfire_results("platform=bonfire-valueflows peer=stock stock_evidence=passed")
        self.run_matrix(0, "native_stock_peer_provenance", platform="bonfire-valueflows")

    def test_bonfire_patched_result_fails_even_with_successful_workflows(self):
        self.use_bonfire_results(
            "platform=bonfire-valueflows peer=patched_reference stock_evidence=failed")
        self.run_matrix(1, "peer=patched_reference", platform="bonfire-valueflows")

    def test_bonfire_missing_provenance_fails_even_in_wire_only_mode(self):
        self.use_bonfire_results()
        self.run_matrix(1, "Bonfire peer provenance result count: expected 1, received 0",
                        platform="bonfire-valueflows", wire_only=True)

    def test_bonfire_later_stock_marker_cannot_override_patched_result(self):
        self.use_bonfire_results(
            "platform=bonfire-valueflows peer=patched_reference stock_evidence=failed",
            "platform=bonfire-valueflows peer=stock stock_evidence=passed")
        self.run_matrix(1, "Bonfire peer provenance result count: expected 1, received 2",
                        platform="bonfire-valueflows")

    def test_bonfire_marker_requires_matching_platform_and_passed_evidence(self):
        for fields in ("platform=bookwyrm peer=stock stock_evidence=passed",
                       "platform=bonfire-valueflows peer=stock stock_evidence=failed",
                       "platform=bonfire-valueflows peer=stock stock_evidence=failed stock_evidence=passed"):
            with self.subTest(fields=fields), tempfile.TemporaryDirectory() as directory:
                original = self.lines[:]
                self.use_bonfire_results(fields)
                result = self.invoke_matrix(report=Path(directory) / "report",
                                            platform="bonfire-valueflows")
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                self.lines = original

    def test_complete_evidence_passes(self):
        self.run_matrix(0)

    def test_untested_native_dimensions_cannot_pass(self):
        for field in ("wire", "remote_application_state", "human_workflow", "lifecycle"):
            with self.subTest(field=field), tempfile.TemporaryDirectory() as directory:
                original = self.lines[1]
                self.lines[1] = original.replace(field + "=passed", field + "=not_tested")
                result = self.invoke_matrix(report=Path(directory) / "report")
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                self.lines[1] = original

    def test_untested_origination_dimensions_cannot_pass(self):
        for field in ("local_authoring", "stock_application_state", "lifecycle"):
            with self.subTest(field=field), tempfile.TemporaryDirectory() as directory:
                original = self.lines[2]
                self.lines[2] = original.replace(field + "=passed", field + "=not_tested")
                result = self.invoke_matrix(report=Path(directory) / "report")
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                self.lines[2] = original

    def test_explicit_stock_limitation_is_not_an_untested_dimension(self):
        self.lines[1] = self.lines[1].replace("lifecycle=passed", "lifecycle=unsupported")
        self.run_matrix(0)

    def test_browser_warning_rejects_selected_workflow(self):
        self.lines[3] = self.lines[3].replace("browser_warnings=0", "browser_warnings=1")
        self.run_matrix(1, "browser_warnings=1")

    def test_websocket_error_rejects_selected_workflow(self):
        self.lines[3] = self.lines[3].replace("websocket_errors=0", "websocket_errors=1")
        self.run_matrix(1, "websocket_errors=1")

    def test_missing_browser_warning_counter_is_incomplete(self):
        self.lines[3] = self.lines[3].replace(" browser_warnings=0", "")
        self.run_matrix(1, "browser_warnings=missing")

    def test_missing_websocket_error_counter_is_incomplete(self):
        self.lines[3] = self.lines[3].replace(" websocket_errors=0", "")
        self.run_matrix(1, "websocket_errors=missing")

    def test_default_report_directories_are_isolated(self):
        first = self.run_matrix(0, default_report=True)
        second = self.run_matrix(0, default_report=True)
        prefix = "Reports: "
        first_report = next(line[len(prefix):].strip()
                            for line in first.stdout.splitlines()
                            if line.startswith(prefix))
        second_report = next(line[len(prefix):].strip()
                             for line in second.stdout.splitlines()
                             if line.startswith(prefix))

        self.assertNotEqual(first_report, second_report)
        report_parent = self.shell_path(self.root) + "/unfathomably-wide-federation-smoke."
        self.assertTrue(first_report.startswith(report_parent))
        self.assertTrue(second_report.startswith(report_parent))

    def test_nonempty_explicit_report_directory_is_not_overwritten(self):
        report = self.root / "reports"
        report.mkdir()
        previous_log = report / "local-bookwyrm.log"
        previous_log.write_text("previous run evidence\n", encoding="utf-8")

        result = self.invoke_matrix(report=report)

        self.assertEqual(result.returncode, 73, result.stdout + result.stderr)
        self.assertIn("already contains files", result.stderr)
        self.assertEqual(previous_log.read_text(encoding="utf-8"),
                         "previous run evidence\n")
        self.assertFalse((report / "summary.tsv").exists())

    def test_peer_failure_survives_success_markers(self):
        self.run_matrix(1, peer_exit=23)

    def test_duplicate_workflow_failure_cannot_be_overwritten(self):
        self.lines[1] += " human_workflow=passed"
        self.lines[1] = self.lines[1].replace("human_workflow=passed", "human_workflow=failed", 1)
        self.run_matrix(1, "duplicate result field: human_workflow")

    def test_duplicate_origination_failure_cannot_be_overwritten(self):
        self.lines[2] += " local_authoring=passed"
        self.lines[2] = self.lines[2].replace("local_authoring=passed", "local_authoring=failed", 1)
        self.run_matrix(1, "duplicate result field: local_authoring")

    def test_duplicate_browser_error_cannot_be_overwritten(self):
        self.lines[3] = self.lines[3].replace("browser_errors=0", "browser_errors=1 browser_errors=0")
        self.run_matrix(1, "duplicate result field: browser_errors")

    def test_duplicate_stream_failure_cannot_be_overwritten(self):
        self.lines[4] = self.lines[4].replace("result=passed", "result=failed result=passed")
        self.run_matrix(1, "duplicate result field: result")

    def test_duplicate_lifecycle_marker_is_invalid_even_in_wire_only_mode(self):
        self.lines.append("NATIVE_LIFECYCLE_RESULT platform=bookwyrm edits=failed edits=passed")
        self.run_matrix(1, "duplicate result field: edits", wire_only=True)

    def test_malformed_quote_is_reported(self):
        self.lines[1] += ' note="unterminated'
        self.run_matrix(1, "No closing quotation")

    def test_field_without_equals_is_reported(self):
        self.lines[1] += " incomplete"
        self.run_matrix(1, "result field has no equals sign")

    def test_empty_supported_capability_is_not_evidence(self):
        self.lines[0] = "* supported: "
        self.run_matrix(1, "empty supported capability")

    def test_empty_unsupported_capability_is_not_evidence(self):
        self.lines.append("* not_supported: ")
        self.run_matrix(1, "empty unsupported capability")

    def test_negative_stream_counter_cannot_hide_behind_another_browser(self):
        self.lines.append(self.lines[3].replace("stream_update_events=1", "stream_update_events=-1"))
        self.lines[3] = self.lines[3].replace("stream_update_events=1", "stream_update_events=2")
        self.run_matrix(1, "stream_update_events=-1")

    def test_missing_stream_counter_is_not_silently_zero(self):
        self.lines.append(self.lines[3].replace(" stream_update_events=1", ""))
        self.run_matrix(1, "stream_update_events=missing")


if __name__ == "__main__":
    unittest.main()
# end of qualification-matrix-results.test.py
