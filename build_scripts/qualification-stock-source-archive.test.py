#!/usr/bin/env python3
# Project: Unfathomably stock peer qualification
# File: qualification-stock-source-archive.test.py
# Purpose: Exercise the shared archive gate with small local source fixtures.
# Responsibilities: Preserve Pixelfed admission and cover PieFed archive layout.
# This file does not download source, extract it or build images.

import hashlib
import importlib.util
import io
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location(
    "stock_source_archive", HERE / "unfathomably-stock-source-archive.py"
)
GATE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(GATE)
REVISION = "a" * 40


class ArchiveGateTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.archive = Path(self.temporary.name) / "source.tar.gz"

    def make_archive(self, root="pyfedi", additions=(), required=("Dockerfile",)):
        with tarfile.open(self.archive, "w:gz", format=tarfile.PAX_FORMAT) as package:
            directory = tarfile.TarInfo(root)
            directory.type = tarfile.DIRTYPE
            package.addfile(directory)
            for name in required:
                info = tarfile.TarInfo(root + "/" + name)
                body = b"fixture"
                info.size = len(body)
                package.addfile(info, io.BytesIO(body))
            for info, body in additions:
                package.addfile(info, io.BytesIO(body) if body is not None else None)
        return hashlib.sha256(self.archive.read_bytes()).hexdigest()

    def admit(self, digest, root="pyfedi", required=("Dockerfile",)):
        return GATE.validate_archive(
            self.archive, digest, REVISION, root, required
        )

    def test_accepts_piefed_root(self):
        digest = self.make_archive(required=("Dockerfile", "requirements.txt"))
        result = self.admit(digest, required=("Dockerfile", "requirements.txt"))
        self.assertEqual(result["root"], "pyfedi")
        self.assertEqual(result["members"], 3)

    def test_accepts_pixelfed_revision_root(self):
        root = "pixelfed-" + REVISION
        digest = self.make_archive(root=root)
        self.assertEqual(self.admit(digest, root)["revision"], REVISION)

    def test_rejects_checksum_mismatch(self):
        self.make_archive()
        with self.assertRaisesRegex(ValueError, "checksum mismatch"):
            self.admit("0" * 64)

    def test_rejects_invalid_identity(self):
        digest = self.make_archive()
        with self.assertRaisesRegex(ValueError, "revision"):
            GATE.validate_archive(self.archive, digest, "main", "pyfedi", ["Dockerfile"])

    def test_rejects_wrong_archive_root(self):
        digest = self.make_archive(root="another-peer")
        with self.assertRaisesRegex(ValueError, "archive root"):
            self.admit(digest)

    def test_rejects_missing_required_file(self):
        digest = self.make_archive()
        with self.assertRaisesRegex(ValueError, "required stock"):
            self.admit(digest, required=("Dockerfile", "requirements.txt"))

    def test_rejects_traversal_and_windows_paths(self):
        for name in ["pyfedi/../outside", "pyfedi/..\\outside", "/outside"]:
            with self.subTest(name=name):
                info = tarfile.TarInfo(name)
                digest = self.make_archive(additions=[(info, b"")])
                with self.assertRaises(ValueError):
                    self.admit(digest)

    def test_rejects_hard_links_and_special_files(self):
        for kind in [tarfile.LNKTYPE, tarfile.FIFOTYPE]:
            with self.subTest(kind=kind):
                info = tarfile.TarInfo("pyfedi/linked")
                info.type = kind
                info.linkname = "Dockerfile"
                digest = self.make_archive(additions=[(info, None)])
                with self.assertRaisesRegex(ValueError, "links and special"):
                    self.admit(digest)

    def test_accepts_relative_links_within_the_source_tree(self):
        link = tarfile.TarInfo("pyfedi/docs/docker")
        link.type = tarfile.SYMTYPE
        link.linkname = "../Dockerfile"
        digest = self.make_archive(additions=[(link, None)])
        self.assertEqual(self.admit(digest)["members"], 3)

    def test_rejects_escaping_and_malformed_link_targets(self):
        for target in ["../../outside", "/outside", "..\\outside", ""]:
            with self.subTest(target=target):
                link = tarfile.TarInfo("pyfedi/linked")
                link.type = tarfile.SYMTYPE
                link.linkname = target
                digest = self.make_archive(additions=[(link, None)])
                with self.assertRaises(ValueError):
                    self.admit(digest)

    def test_rejects_missing_and_chained_link_targets(self):
        first = tarfile.TarInfo("pyfedi/first")
        first.type = tarfile.SYMTYPE
        first.linkname = "second"
        second = tarfile.TarInfo("pyfedi/second")
        second.type = tarfile.SYMTYPE
        second.linkname = "Dockerfile"
        for additions in [[(first, None)], [(first, None), (second, None)]]:
            with self.subTest(members=len(additions)):
                digest = self.make_archive(additions=additions)
                with self.assertRaisesRegex(ValueError, "missing or chained"):
                    self.admit(digest)

    def test_rejects_members_extracted_through_linked_directories(self):
        link = tarfile.TarInfo("pyfedi/linked")
        link.type = tarfile.SYMTYPE
        link.linkname = "."
        child = tarfile.TarInfo("pyfedi/linked/child")
        digest = self.make_archive(additions=[(link, None), (child, b"")])
        with self.assertRaisesRegex(ValueError, "linked directory"):
            self.admit(digest)

    def test_rejects_duplicate_normalized_paths(self):
        info = tarfile.TarInfo("pyfedi//Dockerfile")
        digest = self.make_archive(additions=[(info, b"")])
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            self.admit(digest)

    def test_rejects_compressed_budget_overflow(self):
        digest = self.make_archive()
        with patch.object(GATE, "MAX_COMPRESSED_BYTES", 1):
            with self.assertRaisesRegex(ValueError, "compressed budget"):
                self.admit(digest)

    def test_rejects_declared_source_budget_overflow(self):
        digest = self.make_archive()
        with patch.object(GATE, "MAX_SOURCE_BYTES", 1):
            with self.assertRaisesRegex(ValueError, "source exceeds"):
                self.admit(digest)

    def test_rejects_inflated_stream_budget_overflow(self):
        info = tarfile.TarInfo("pyfedi/large")
        body = b"x" * 65536
        info.size = len(body)
        digest = self.make_archive(additions=[(info, body)])
        with patch.object(GATE, "MAX_INFLATED_BYTES", 16384):
            with self.assertRaisesRegex(ValueError, "inflation"):
                self.admit(digest)

    def test_rejects_member_budget_overflow(self):
        digest = self.make_archive(required=("Dockerfile", "requirements.txt"))
        with patch.object(GATE, "MAX_MEMBERS", 2):
            with self.assertRaisesRegex(ValueError, "member count"):
                self.admit(digest)

    def test_rejects_unsafe_required_inventory(self):
        digest = self.make_archive()
        with self.assertRaisesRegex(ValueError, "required-file path"):
            self.admit(digest, required=("../Dockerfile",))

    @unittest.skipUnless(shutil.which("bash"), "Bash is required for the stock helper")
    def test_pixelfed_validate_only_still_uses_the_shared_gate(self):
        root = "pixelfed-" + REVISION
        digest = self.make_archive(
            root=root, required=("Dockerfile", "artisan", "composer.json", "composer.lock")
        )
        env = os.environ.copy()
        env["PIXELFED_VALIDATE_ONLY"] = "1"
        result = subprocess.run(
            [
                "bash", str(HERE / "unfathomably-pixelfed-stock-image.sh"),
                str(self.archive), digest, REVISION,
                str(Path(self.temporary.name) / "not-extracted"),
            ],
            env=env, capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((Path(self.temporary.name) / "not-extracted").exists())

    def test_piefed_keeps_the_official_dockerfile(self):
        source = (HERE / "unfathomably-piefed-smoke.sh").read_text()
        self.assertNotIn("Dockerfile.smoke-legacy", source)
        self.assertIn('"$WORK_DIR/pyfedi-src/Dockerfile"', source)
        self.assertIn("unfathomably-stock-source-archive.py", source)


if __name__ == "__main__":
    unittest.main()

# end of qualification-stock-source-archive.test.py
