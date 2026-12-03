#!/usr/bin/env python3
"""Unfathomably fixture log-capture boundary tests.

File: qualification-smoke-log-cursor.test.py
Prove old/new error separation and fail-closed retained-log capture.
Does not run Docker, contact peers, alter real logs or classify federation.
"""

import base64
import copy
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock


HELPER = Path(__file__).with_name("unfathomably-smoke-log-cursor.py")
SPEC = importlib.util.spec_from_file_location("smoke_log_cursor", HELPER)
cursor = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(cursor)


class LogCursorTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name) / "web.log"
        self.path.write_bytes(b"old error\n")
        self.name = str(self.path)

    def append(self, data):
        with self.path.open("ab") as stream:
            stream.write(data)

    def test_old_error_is_not_reintroduced(self):
        self.path.write_bytes(b"500 Internal Server Error\n")
        marker = cursor.snapshot([self.name])
        self.append(b"Completed 200 OK\n")
        self.assertEqual(cursor.read_capture(marker, self.name), b"Completed 200 OK\n")

    def test_new_error_is_preserved(self):
        marker = cursor.snapshot([self.name])
        self.append(b"NameError: new failure\n")
        self.assertEqual(cursor.read_capture(marker, self.name), b"NameError: new failure\n")

    def test_no_append_is_empty(self):
        marker = cursor.snapshot([self.name])
        self.assertEqual(cursor.read_capture(marker, self.name), b"")

    def test_each_file_has_its_own_boundary(self):
        second = Path(self.directory.name) / "worker.log"
        second.write_bytes(b"old worker\n")
        marker = cursor.snapshot([self.name, str(second)])
        self.append(b"new web\n")
        self.assertEqual(cursor.read_capture(marker, self.name), b"new web\n")
        self.assertEqual(cursor.read_capture(marker, str(second)), b"")

    def test_partial_error_line_cannot_be_lost(self):
        self.path.write_bytes(b"healthy\nNa")
        marker = cursor.snapshot([self.name])
        self.append(b"meError: completed failure\n")
        self.assertEqual(cursor.read_capture(marker, self.name),
                         b"NameError: completed failure\n")

    def test_rotation_is_rejected(self):
        marker = cursor.snapshot([self.name])
        self.path.rename(self.path.with_suffix(".old"))
        self.path.write_bytes(b"old error\nnew file\n")
        with self.assertRaises(ValueError):
            cursor.read_capture(marker, self.name)

    def test_truncation_is_rejected(self):
        marker = cursor.snapshot([self.name])
        self.path.write_bytes(b"x")
        with self.assertRaises(ValueError):
            cursor.read_capture(marker, self.name)

    def test_truncate_and_regrow_is_rejected(self):
        marker = cursor.snapshot([self.name])
        self.path.write_bytes(b"different beginning and enough new bytes\n")
        with self.assertRaises(ValueError):
            cursor.read_capture(marker, self.name)

    def test_missing_log_is_rejected(self):
        marker = cursor.snapshot([self.name])
        self.path.unlink()
        with self.assertRaises(OSError):
            cursor.read_capture(marker, self.name)

    def test_non_regular_log_is_rejected(self):
        with self.assertRaises((OSError, ValueError)):
            cursor.snapshot([self.directory.name])

    def test_symlink_is_rejected(self):
        link = Path(self.directory.name) / "linked.log"
        try:
            link.symlink_to(self.path)
        except OSError:
            self.skipTest("Host does not permit creating symlinks")
        with self.assertRaises((OSError, ValueError)):
            cursor.snapshot([str(link)])

    def test_capture_limit_fails_instead_of_truncating(self):
        marker = cursor.snapshot([self.name])
        self.append(b"123456789\n")
        with mock.patch.object(cursor, "MAX_CAPTURE_BYTES", 8):
            with self.assertRaises(ValueError):
                cursor.read_capture(marker, self.name)

    def test_invalid_cursor_offset_is_rejected(self):
        marker = cursor.snapshot([self.name])
        marker["files"][self.name]["offset"] = -1
        with self.assertRaises(ValueError):
            cursor.read_capture(marker, self.name)

    def test_untracked_file_is_rejected(self):
        marker = cursor.snapshot([self.name])
        other = Path(self.directory.name) / "other.log"
        other.write_bytes(b"unexpected\n")
        with self.assertRaises(ValueError):
            cursor.read_capture(marker, str(other))

    def test_duplicate_snapshot_paths_are_rejected(self):
        with self.assertRaises(ValueError):
            cursor.snapshot([self.name, self.name])

    def test_large_unfinished_line_is_not_silently_skipped(self):
        self.path.write_bytes(b"x" * (cursor.WINDOW_BYTES + 1))
        with self.assertRaises(ValueError):
            cursor.snapshot([self.name])

    def test_cli_failure_emits_no_success_output(self):
        marker = cursor.snapshot([self.name])
        self.path.write_bytes(b"x")
        encoded = base64.b64encode(json.dumps(marker).encode()).decode()
        result = subprocess.run([sys.executable, str(HELPER), "read",
                                 "--cursor-b64", encoded, "--path", self.name],
                                capture_output=True)
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, b"")
        self.assertIn(b"LOG_CAPTURE_ERROR", result.stderr)


if __name__ == "__main__":
    unittest.main()

# end of qualification-smoke-log-cursor.test.py
