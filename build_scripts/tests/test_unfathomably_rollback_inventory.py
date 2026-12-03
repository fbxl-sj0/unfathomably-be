#!/usr/bin/env python3
"""
Project: Unfathomably HA delivery qualification
File: test_unfathomably_rollback_inventory.py
Purpose: Prove minimal frontend rollback selection and preimage restoration.
Responsibilities: Hash boundaries, collision refusal and real bounded tar fixtures.
Does not contact production, install dependencies or simulate backend availability.
"""
import hashlib
import importlib.util
from pathlib import Path
import tarfile
import tempfile
import unittest

MODULE = Path(__file__).resolve().parents[1] / "unfathomably-rollback-inventory.py"
SPEC = importlib.util.spec_from_file_location("rollback_inventory", MODULE)
INVENTORY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(INVENTORY)


class FrontendRollbackInventoryTest(unittest.TestCase):
    mutable = {"index.html", "sw.js", "packs/js/page.js.map"}
    before = "a" * 64
    after = "b" * 64

    def selected(self, name, before, after):
        return INVENTORY.frontend_backup_required(name, before, after, self.mutable)

    def test_unchanged_entrypoints_and_maps_need_no_backup(self):
        for name in self.mutable:
            self.assertFalse(self.selected(name, self.before, self.before))

    def test_changed_mutable_file_retains_its_preimage(self):
        self.assertTrue(self.selected("index.html", self.before, self.after))

    def test_new_file_has_no_preimage_to_archive(self):
        self.assertFalse(self.selected("sw.js", None, self.after))

    def test_unchanged_immutable_file_needs_no_backup(self):
        self.assertFalse(self.selected("packs/app-abc.js", self.before, self.before))

    def test_changed_immutable_file_is_refused(self):
        with self.assertRaisesRegex(ValueError, "Immutable"):
            self.selected("packs/app-abc.js", self.before, self.after)

    def test_invalid_hashes_are_refused(self):
        for before, after in [("bad", self.after), (self.before, "bad"), (None, None)]:
            with self.assertRaises(ValueError):
                self.selected("index.html", before, after)

    def test_paths_cannot_escape_the_artifact_root(self):
        for name in ["../index.html", "/index.html", "packs\\index.html", ""]:
            with self.assertRaises(ValueError):
                self.selected(name, self.before, self.after)

    def test_real_archive_contains_only_changed_preimages_and_restores_them(self):
        with tempfile.TemporaryDirectory(prefix="uf-rollback-") as directory:
            root = Path(directory)
            original = b"previous entrypoint"
            replacement = b"next entrypoint"
            unchanged = b"unchanged source map"
            entry = root / "index.html"
            source_map = root / "packs/js/page.js.map"
            source_map.parent.mkdir(parents=True)
            entry.write_bytes(original)
            source_map.write_bytes(unchanged)
            digest = lambda value: hashlib.sha256(value).hexdigest()
            rows = [(entry, digest(original), digest(replacement)),
                    (source_map, digest(unchanged), digest(unchanged))]
            archive = root / "preimages.tar.gz"
            with tarfile.open(archive, "w:gz") as stream:
                for target, before, after in rows:
                    name = target.relative_to(root).as_posix()
                    if self.selected(name, before, after):
                        stream.add(target, arcname=name, recursive=False)
            entry.write_bytes(replacement)
            with tarfile.open(archive, "r:gz") as stream:
                self.assertEqual(stream.getnames(), ["index.html"])
                entry.write_bytes(stream.extractfile("index.html").read())
            self.assertEqual(entry.read_bytes(), original)
            self.assertEqual(source_map.read_bytes(), unchanged)
            self.assertLess(archive.stat().st_size, 1024)


if __name__ == "__main__":
    unittest.main()

# end of test_unfathomably_rollback_inventory.py
