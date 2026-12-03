#!/usr/bin/env python3
# Project: Unfathomably stock source qualification
# File: unfathomably-pixelfed-stock-image-test.py
# Purpose: Test archive admission without Docker, network access or a Git checkout.
# Responsibilities: Checksum, scope, type and extraction-boundary regressions.
# This file does not build a peer image or claim a federation exchange.
import hashlib
import io
import os
from pathlib import Path
import subprocess
import tarfile
import tempfile
import unittest


class StockArchiveTest(unittest.TestCase):
    revision = "a" * 40
    root = "pixelfed-" + revision
    helper = Path(__file__).with_name("unfathomably-pixelfed-stock-image.sh")

    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="uf-pixelfed-source-test-")
        self.addCleanup(self.directory.cleanup)
        self.archive = Path(self.directory.name) / "source.tar.gz"

    def write_archive(self, extra=None, omitted=None):
        with tarfile.open(self.archive, "w:gz") as package:
            for name in ["Dockerfile", "artisan", "composer.json", "composer.lock"]:
                if name == omitted:
                    continue
                member = tarfile.TarInfo(self.root + "/" + name)
                data = b"stock fixture\n"
                member.size = len(data)
                package.addfile(member, io.BytesIO(data))
            if extra:
                package.addfile(extra, io.BytesIO(b""))
        return hashlib.sha256(self.archive.read_bytes()).hexdigest()

    def validate(self, digest, revision=None):
        target = Path(self.directory.name) / "must-not-be-created"
        result = subprocess.run(
            ["bash", str(self.helper), str(self.archive), digest,
             revision or self.revision, str(target)],
            env=dict(os.environ, PIXELFED_VALIDATE_ONLY="1"),
            capture_output=True, text=True, timeout=15)
        self.assertFalse(target.exists())
        return result

    def test_valid_stock_archive(self):
        result = self.validate(self.write_archive())
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(self.revision, result.stdout)

    def test_wrong_checksum(self):
        self.write_archive()
        self.assertNotEqual(self.validate("0" * 64).returncode, 0)

    def test_wrong_revision_root(self):
        self.assertNotEqual(self.validate(self.write_archive(), "b" * 40).returncode, 0)

    def test_required_application_file_missing(self):
        self.assertNotEqual(self.validate(self.write_archive(omitted="composer.lock")).returncode, 0)

    def test_parent_traversal(self):
        self.assertNotEqual(self.validate(self.write_archive(tarfile.TarInfo(self.root + "/../escape"))).returncode, 0)

    def test_absolute_member(self):
        self.assertNotEqual(self.validate(self.write_archive(tarfile.TarInfo("/escape"))).returncode, 0)

    def test_symlink(self):
        member = tarfile.TarInfo(self.root + "/link")
        member.type = tarfile.SYMTYPE
        member.linkname = "../../escape"
        self.assertNotEqual(self.validate(self.write_archive(member)).returncode, 0)

    def test_hardlink(self):
        member = tarfile.TarInfo(self.root + "/link")
        member.type = tarfile.LNKTYPE
        member.linkname = self.root + "/artisan"
        self.assertNotEqual(self.validate(self.write_archive(member)).returncode, 0)

    def test_device(self):
        member = tarfile.TarInfo(self.root + "/device")
        member.type = tarfile.CHRTYPE
        self.assertNotEqual(self.validate(self.write_archive(member)).returncode, 0)

    def test_duplicate_member(self):
        self.assertNotEqual(self.validate(self.write_archive(tarfile.TarInfo(self.root + "/artisan"))).returncode, 0)


if __name__ == "__main__":
    unittest.main()

# end of unfathomably-pixelfed-stock-image-test.py
