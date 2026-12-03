#!/usr/bin/env python3
# Project: Unfathomably stock peer qualification
# File: unfathomably-stock-source-archive.py
# Purpose: Admit checksum-pinned peer source archives before extraction.
# Responsibilities: Bound compression, inflation, paths, members and identities.
# This file does not extract archives, fetch source or build peer images.

import gzip
import hashlib
import json
import os
from pathlib import PurePosixPath
import posixpath
import re
import sys
import tarfile

# One source tree, not dependency caches or a full checkout backup.
MAX_COMPRESSED_BYTES = 64 * 1024 * 1024
MAX_SOURCE_BYTES = 256 * 1024 * 1024
MAX_MEMBERS = 50_000
# Leave space for bounded tar/PAX metadata in addition to source payloads.
MAX_INFLATED_BYTES = 320 * 1024 * 1024


class BoundedReader:
    """Bound headers too: tarfile consumes PAX data before yielding a member."""

    def __init__(self, stream):
        self.stream = stream
        self.remaining = MAX_INFLATED_BYTES

    def read(self, size):
        if size < 0 or size > self.remaining:
            raise ValueError("Archive inflation exceeds its budget")
        value = self.stream.read(size)
        self.remaining -= len(value)
        return value


def validate_archive(archive, expected, revision, root, required):
    if not re.fullmatch(r"[0-9a-f]{64}", expected):
        raise ValueError("Invalid pinned archive checksum")
    if not re.fullmatch(r"[0-9a-f]{40}", revision):
        raise ValueError("Invalid pinned source revision")
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9._-]{0,180}", root):
        raise ValueError("Invalid archive root")
    required = set(required)
    if not required or len(required) > 128:
        raise ValueError("Invalid required-file inventory")
    for name in required:
        path = PurePosixPath(name)
        if (
            path.is_absolute()
            or ".." in path.parts
            or not path.parts
            or path.as_posix() != name
            or any(character in name for character in "\\\x00\r\n")
        ):
            raise ValueError("Invalid required-file path")
    if not os.path.isfile(archive) or os.path.getsize(archive) > MAX_COMPRESSED_BYTES:
        raise ValueError("Archive is missing or exceeds its compressed budget")

    digest = hashlib.sha256()
    with open(archive, "rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    if digest.hexdigest() != expected:
        raise ValueError("Archive checksum mismatch")

    seen = set()
    files = set()
    links = {}
    ordinary = set()
    expanded = 0
    count = 0
    with gzip.open(archive, "rb") as compressed:
        with tarfile.open(fileobj=BoundedReader(compressed), mode="r|") as package:
            for member in package:
                count += 1
                path = PurePosixPath(member.name)
                if (
                    count > MAX_MEMBERS
                    or path.is_absolute()
                    or not path.parts
                    or path.parts[0] != root
                ):
                    raise ValueError("Invalid archive root or member count")
                if ".." in path.parts or any(
                    character in member.name for character in "\\\x00\r\n"
                ):
                    raise ValueError("Unsafe archive path")
                # PieFed carries relative links to its templates and docs.
                # Admit only links to ordinary members inside this same root;
                # never extract through a linked directory or resolve a chain.
                if member.issym():
                    target = member.linkname
                    if (
                        not target
                        or PurePosixPath(target).is_absolute()
                        or any(character in target for character in "\\\x00\r\n")
                    ):
                        raise ValueError("Unsafe archive link target")
                    resolved = PurePosixPath(posixpath.normpath(str(path.parent / target)))
                    if not resolved.parts or resolved.parts[0] != root:
                        raise ValueError("Archive link escapes its root")
                    links[path.as_posix()] = resolved.as_posix()
                elif not member.isfile() and not member.isdir():
                    raise ValueError("Archive links and special files are not supported")
                else:
                    ordinary.add(path.as_posix())
                key = path.as_posix()
                if key in seen or (len(path.parts) == 1 and not member.isdir()):
                    raise ValueError("Duplicate or malformed archive member")
                seen.add(key)
                if member.size < 0:
                    raise ValueError("Invalid archive member size")
                expanded += member.size
                if expanded > MAX_SOURCE_BYTES:
                    raise ValueError("Expanded source exceeds its budget")
                if member.isfile():
                    files.add("/".join(path.parts[1:]))
    for name in seen:
        if any(parent.as_posix() in links for parent in PurePosixPath(name).parents):
            raise ValueError("Archive member traverses a linked directory")
    for target in links.values():
        if target not in ordinary or any(
            parent.as_posix() in links for parent in PurePosixPath(target).parents
        ):
            raise ValueError("Archive link target is missing or chained")
    if not required.issubset(files):
        raise ValueError("Archive lacks required stock application files")
    return {
        "revision": revision,
        "archive_sha256": expected,
        "root": root,
        "members": count,
        "expanded_bytes": expanded,
    }


def main(argv):
    if len(argv) < 5:
        print("Usage: archive sha256 revision root required-file [...]", file=sys.stderr)
        return 64
    try:
        result = validate_archive(*argv[:4], argv[4:])
    except (OSError, ValueError, tarfile.TarError) as error:
        print(str(error), file=sys.stderr)
        return 1
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))

# end of unfathomably-stock-source-archive.py
