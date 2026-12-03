#!/usr/bin/env python3
# Project: Unfathomably stock peer qualification
# File: unfathomably-discourse-stock-source.py
# Purpose: Prepare pinned Discourse and ActivityPub plugin source archives.
# Responsibilities: Admission, owned extraction and cache provenance.
# This file does not fetch source, patch peer code or install dependencies.

import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile

HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location(
    "stock_source_archive", HERE / "unfathomably-stock-source-archive.py"
)
GATE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(GATE)
CORE_FILES = ["Gemfile", "Gemfile.lock", "package.json", "pnpm-lock.yaml",
              "config/site_settings.yml"]
PLUGIN_FILES = ["plugin.rb", "config/settings.yml"]
RECEIPT = ".unfathomably-stock-source.json"
MAX_RECEIPT_BYTES = 8 * 1024 * 1024


def digest(path):
    value = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(block)
    return value.hexdigest()


def inventory(root):
    guards = {}
    for path in root.rglob("*"):
        name = path.relative_to(root).as_posix()
        if path.is_symlink():
            guards[name] = {"link": os.readlink(path)}
        elif path.is_file():
            guards[name] = {"sha256": digest(path)}
    return guards


def prepare(destination, core_archive, core_sha, core_revision,
            plugin_archive, plugin_sha, plugin_revision):
    destination = Path(destination)
    pins = {"core_sha256": core_sha, "core_revision": core_revision,
            "plugin_sha256": plugin_sha, "plugin_revision": plugin_revision}
    # Validate both inputs before creating even a partial peer source tree.
    GATE.validate_archive(core_archive, core_sha, core_revision,
                          "discourse-" + core_revision, CORE_FILES)
    GATE.validate_archive(plugin_archive, plugin_sha, plugin_revision,
                          "discourse-activity-pub-" + plugin_revision, PLUGIN_FILES)
    if destination.is_symlink():
        raise ValueError("Existing Discourse source must not be a symbolic link")
    if destination.exists():
        receipt = destination / RECEIPT
        if not receipt.is_file() or receipt.stat().st_size > MAX_RECEIPT_BYTES:
            raise ValueError("Existing Discourse source has no bounded provenance receipt")
        saved = json.loads(receipt.read_text())
        if saved.get("pins") != pins or not saved.get("source_guards"):
            raise ValueError("Existing Discourse source has different provenance")
        root = destination.resolve()
        for name, expected in saved["source_guards"].items():
            relative = Path(name)
            if relative.is_absolute() or ".." in relative.parts:
                raise ValueError("Unsafe cached source inventory")
            path = destination / relative
            if "link" in expected:
                matches = path.is_symlink() and os.readlink(path) == expected["link"]
            else:
                matches = (not path.is_symlink() and path.is_file()
                           and path.resolve().is_relative_to(root)
                           and digest(path) == expected.get("sha256"))
            if not matches:
                raise ValueError("Cached stock source changed: " + name)
        return {"reused": True, "pins": pins, "source_files": len(saved["source_guards"])}

    destination.parent.mkdir(parents=True, exist_ok=True)
    stage = Path(tempfile.mkdtemp(prefix=".discourse-source-", dir=destination.parent))
    try:
        core = stage / "core"
        core.mkdir(mode=0o700)
        subprocess.run(["tar", "--extract", "--gzip", "--file", str(core_archive),
                        "--directory", str(core), "--strip-components=1",
                        "--no-same-owner", "--no-same-permissions"], check=True)
        plugin = core / "plugins/discourse-activity-pub"
        if plugin.exists():
            raise ValueError("Pinned Discourse core already contains the plugin target")
        plugin.mkdir(parents=True, mode=0o700)
        subprocess.run(["tar", "--extract", "--gzip", "--file", str(plugin_archive),
                        "--directory", str(plugin), "--strip-components=1",
                        "--no-same-owner", "--no-same-permissions"], check=True)
        guards = inventory(core)
        receipt = json.dumps({"pins": pins, "source_guards": guards}) + "\n"
        if len(receipt.encode()) > MAX_RECEIPT_BYTES:
            raise ValueError("Stock source provenance exceeds its budget")
        (core / RECEIPT).write_text(receipt)
        core.rename(destination)
    finally:
        # Only our newly allocated staging directory is retired, never a
        # caller-supplied source tree or a dependency/cache directory.
        shutil.rmtree(stage)
    return {"reused": False, "pins": pins, "source_files": len(guards)}


def main():
    if len(sys.argv) != 8:
        raise ValueError("Expected source directory and two archive/checksum/revision triples")
    print(json.dumps(prepare(*sys.argv[1:])))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError, tarfile.TarError) as error:
        print(str(error), file=sys.stderr)
        raise SystemExit(1)

# end of unfathomably-discourse-stock-source.py
