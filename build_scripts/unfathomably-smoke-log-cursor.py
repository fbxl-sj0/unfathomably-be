#!/usr/bin/env python3
"""Unfathomably smoke-test log boundaries.

File: unfathomably-smoke-log-cursor.py
Capture appended bytes from retained fixture logs without changing those logs.
Detect missing files, rotation, truncation and ordinary copy-truncate regrowth.
This does not classify errors, authenticate remote hosts or provide tamper proof.
"""

import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import sys


# Check two 4 KiB boundaries rather than rescan potentially large old logs.
WINDOW_BYTES = 4096
MAX_FILES = 16
# Fail instead of silently truncating unusually verbose qualification output.
MAX_CAPTURE_BYTES = 16 * 1024 * 1024
ENTRY_FIELDS = {"device", "inode", "size", "offset", "head", "tail"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def log_path(value):
    require(isinstance(value, str) and 0 < len(value) <= 4096, "invalid log path")
    require("\x00" not in value and Path(value).is_absolute(), "log path must be absolute")
    return value


def identity(stream, path):
    current = os.fstat(stream.fileno())
    named = os.stat(path, follow_symlinks=False)
    require(stat.S_ISREG(current.st_mode) and stat.S_ISREG(named.st_mode),
            "log must remain a regular file")
    require((current.st_dev, current.st_ino) == (named.st_dev, named.st_ino),
            "log rotated during capture")
    return current


def open_log(path):
    path = log_path(path)
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_BINARY", 0)
    descriptor = os.open(path, flags)
    try:
        require(stat.S_ISREG(os.fstat(descriptor).st_mode), "log must be a regular file")
        stream = os.fdopen(descriptor, "rb")
    except BaseException:
        try:
            os.close(descriptor)
        except OSError:
            pass
        raise
    try:
        identity(stream, path)
    except BaseException:
        stream.close()
        raise
    return stream


def exact(stream, offset, length):
    stream.seek(offset)
    result = stream.read(length)
    require(len(result) == length, "log truncated during capture")
    return result


def fingerprints(stream, size):
    length = min(size, WINDOW_BYTES)
    head = exact(stream, 0, length)
    tail = exact(stream, size - length, length)
    return hashlib.sha256(head).hexdigest(), hashlib.sha256(tail).hexdigest()


def snapshot(paths):
    require(0 < len(paths) <= MAX_FILES and len(set(paths)) == len(paths),
            "invalid or duplicate log selection")
    files = {}
    for path in paths:
        with open_log(path) as stream:
            info = identity(stream, path)
            size = info.st_size
            offset = size
            tail = exact(stream, max(0, size - WINDOW_BYTES), min(size, WINDOW_BYTES))
            # Keep an unfinished line: its completion may contain an error name.
            if tail and not tail.endswith(b"\n"):
                boundary = tail.rfind(b"\n")
                require(boundary >= 0 or size <= WINDOW_BYTES, "unfinished log line exceeds boundary")
                offset = size - len(tail) + boundary + 1
            head_hash, tail_hash = fingerprints(stream, size)
            require(identity(stream, path).st_size >= size, "log truncated during snapshot")
            require(fingerprints(stream, size) == (head_hash, tail_hash),
                    "log changed during snapshot")
            files[path] = {"device": info.st_dev, "inode": info.st_ino,
                           "size": size, "offset": offset,
                           "head": head_hash, "tail": tail_hash}
    return {"version": 1, "files": files}


def validate(cursor):
    require(isinstance(cursor, dict) and set(cursor) == {"version", "files"},
            "invalid cursor schema")
    require(type(cursor["version"]) is int and cursor["version"] == 1,
            "unsupported cursor version")
    files = cursor["files"]
    require(isinstance(files, dict) and 0 < len(files) <= MAX_FILES, "invalid cursor files")
    for path, entry in files.items():
        log_path(path)
        require(isinstance(entry, dict) and set(entry) == ENTRY_FIELDS, "invalid cursor entry")
        for field in ("device", "inode", "size", "offset"):
            require(type(entry[field]) is int and 0 <= entry[field] < 2 ** 63,
                    "invalid cursor integer")
        require(entry["offset"] <= entry["size"], "cursor offset exceeds size")
        for field in ("head", "tail"):
            require(isinstance(entry[field], str)
                    and re.fullmatch(r"[0-9a-f]{64}", entry[field]) is not None,
                    "invalid cursor fingerprint")
    return files


def read_capture(cursor, path):
    files = validate(cursor)
    require(path in files, "log is not in this cursor")
    entry = files[path]
    with open_log(path) as stream:
        info = identity(stream, path)
        require((info.st_dev, info.st_ino) == (entry["device"], entry["inode"]),
                "log rotated since snapshot")
        require(info.st_size >= entry["size"], "log truncated since snapshot")
        expected = (entry["head"], entry["tail"])
        require(fingerprints(stream, entry["size"]) == expected,
                "log boundary changed since snapshot")
        end = info.st_size
        require(end - entry["offset"] <= MAX_CAPTURE_BYTES, "log capture exceeds byte limit")
        captured = exact(stream, entry["offset"], end - entry["offset"])
        require(identity(stream, path).st_size >= end, "log truncated during capture")
        require(fingerprints(stream, entry["size"]) == expected,
                "log boundary changed during capture")
    return captured


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    capture = commands.add_parser("snapshot")
    capture.add_argument("paths", nargs="+")
    read = commands.add_parser("read")
    read.add_argument("--cursor-b64", required=True)
    read.add_argument("--path", required=True)
    args = parser.parse_args()
    try:
        if args.command == "snapshot":
            print(json.dumps(snapshot(args.paths), sort_keys=True))
        else:
            require(len(args.cursor_b64) <= 65536, "cursor exceeds input limit")
            cursor = json.loads(base64.b64decode(args.cursor_b64, validate=True))
            # Emit nothing until the complete bounded capture has been checked.
            sys.stdout.buffer.write(read_capture(cursor, args.path))
    except (OSError, ValueError, TypeError, KeyError) as error:
        print("LOG_CAPTURE_ERROR: " + str(error), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())

# end of unfathomably-smoke-log-cursor.py
