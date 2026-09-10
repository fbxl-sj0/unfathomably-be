#!/usr/bin/env python3

"""
Unfathomably pinned Mix lock reader tests
-----------------------------------------

File: unfathomably-pinned-mix-lock-test.py

Purpose:
    Protect reproducible extraction of Bonfire extension revisions.

Responsibilities:
    - accept duplicate agreement across lockfiles
    - reject absent and conflicting dependency revisions

This file intentionally does not access a network or a live Bonfire checkout.
"""

from __future__ import annotations

import pathlib
import subprocess
import sys
import tempfile
import unittest


SCRIPT = pathlib.Path(__file__).with_name("unfathomably-pinned-mix-lock.py")
FIRST_COMMIT = "0123456789abcdef0123456789abcdef01234567"
SECOND_COMMIT = "89abcdef0123456789abcdef0123456789abcdef"


def lock_entry(commit: str) -> str:
    return (
        '%{\n  "bonfire_api_graphql": '
        f'{{:git, "https://github.com/bonfire-networks/bonfire_api_graphql.git", "{commit}", []}}\n}}\n'
    )


class PinnedMixLockTest(unittest.TestCase):
    def run_parser(self, *paths: pathlib.Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "bonfire_api_graphql", *(str(path) for path in paths)],
            check=False,
            capture_output=True,
            text=True,
        )

    def test_accepts_one_revision_repeated_across_locks(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            first = pathlib.Path(directory, "first.lock")
            second = pathlib.Path(directory, "second.lock")
            first.write_text(lock_entry(FIRST_COMMIT), encoding="utf-8")
            second.write_text(lock_entry(FIRST_COMMIT), encoding="utf-8")

            result = self.run_parser(first, second)

            self.assertEqual(result.returncode, 0)
            self.assertEqual(result.stdout.strip(), FIRST_COMMIT)

    def test_rejects_missing_revision(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            lock = pathlib.Path(directory, "mix.lock")
            lock.write_text("%{}\n", encoding="utf-8")

            result = self.run_parser(lock)

            self.assertEqual(result.returncode, 1)
            self.assertIn("expected one pinned git commit", result.stderr)

    def test_rejects_conflicting_revisions(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            first = pathlib.Path(directory, "first.lock")
            second = pathlib.Path(directory, "second.lock")
            first.write_text(lock_entry(FIRST_COMMIT), encoding="utf-8")
            second.write_text(lock_entry(SECOND_COMMIT), encoding="utf-8")

            result = self.run_parser(first, second)

            self.assertEqual(result.returncode, 1)
            self.assertIn(FIRST_COMMIT, result.stderr)
            self.assertIn(SECOND_COMMIT, result.stderr)


if __name__ == "__main__":
    unittest.main()

# end of unfathomably-pinned-mix-lock-test.py
