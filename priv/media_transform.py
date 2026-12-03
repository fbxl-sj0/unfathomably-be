#!/usr/bin/env python3
"""Unfathomably BE: media_transform.py.

Run a modifying codec inside the existing media sandbox's bounded tmpfs.
Owns one private working copy and a bounded JSON result, never host replacement.
This driver must be invoked through MediaCommand.run_readonly with scratch.
"""

import argparse
import json
import os
import pathlib
import re
import shutil
import stat
import subprocess
import sys
import tempfile

MAXIMUM_BYTES = 64 * 1024 * 1024
DIAGNOSTIC_BYTES = 16 * 1024


def result_error(reason, diagnostic="", exit_code=None):
    print(json.dumps({"status": "error", "reason": reason,
                      "diagnostic": diagnostic[:DIAGNOSTIC_BYTES], "exit_code": exit_code}),
          file=sys.stderr)
    raise SystemExit(1)


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kind", choices=["mogrify", "exiftool", "avif"], required=True)
    parser.add_argument("--input", required=True)
    parser.add_argument("--tool", required=True)
    parser.add_argument("--argv0")
    parser.add_argument("--format")
    parser.add_argument("arguments", nargs=argparse.REMAINDER)
    options = parser.parse_args()
    source = pathlib.Path(options.input)
    if not stat.S_ISREG(source.lstat().st_mode) or source.stat().st_size > MAXIMUM_BYTES:
        raise ValueError("invalid transform input")
    if options.format and not re.fullmatch(r"[A-Za-z0-9]{1,16}", options.format):
        raise ValueError("invalid transform output format")
    arguments = options.arguments[1:] if options.arguments[:1] == ["--"] else options.arguments

    # This is private tmpfs supplied by the outer namespace policy, not the
    # upload directory. The quota covers input copies, output and diagnostics.
    with tempfile.TemporaryDirectory(prefix="uf-transform-", dir="/tmp") as directory:
        workspace = pathlib.Path(directory)
        working = workspace / ("input" + source.suffix)
        shutil.copyfile(source, working)
        candidate = working
        if options.kind == "avif":
            # The AVIF muxer seeks while writing its container. Only the
            # private sandbox filesystem receives the seekable output.
            candidate = workspace / "preview.avif"
            arguments = ["-hide_banner", "-loglevel", "error", "-threads", "1",
                         "-filter_threads", "1", "-protocol_whitelist", "file",
                         "-noautorotate", "-i", str(working), *arguments, str(candidate)]
        else:
            arguments = [*arguments, str(working)]

        log_path = workspace / "diagnostics"
        with log_path.open("wb") as log:
            decoder = pathlib.Path(__file__).with_name("media_sandbox.py")
            process = subprocess.run([sys.executable, "-I", str(decoder), "--decoder",
                                     "--decoder-executable", options.tool, "--",
                                     options.argv0 or options.tool, *arguments],
                                     stdout=log, stderr=subprocess.STDOUT, check=False)
        with log_path.open("rb") as log:
            diagnostic = log.read(DIAGNOSTIC_BYTES).decode("utf-8", errors="replace")
        if process.returncode != 0:
            result_error("codec_failed", diagnostic, process.returncode)
            return

        if options.kind == "mogrify" and options.format:
            candidates = [path for path in workspace.iterdir()
                          if path.stem == "input" and path.suffix.lower() == "." + options.format.lower()]
            if len(candidates) != 1:
                result_error("ambiguous_transform_output", diagnostic)
                return
            candidate = candidates[0]

        # Pin the regular output before streaming it. A codec-created symlink
        # is not authority to read a different granted input or tool resource.
        descriptor = os.open(candidate, os.O_RDONLY | os.O_NOFOLLOW)
        with os.fdopen(descriptor, "rb") as stream:
            info = os.fstat(stream.fileno())
            if not stat.S_ISREG(info.st_mode) or not 0 < info.st_size <= MAXIMUM_BYTES:
                result_error("invalid_transform_output", diagnostic)
            total = 0
            while True:
                chunk = stream.read(64 * 1024)
                if not chunk:
                    break
                total += len(chunk)
                if total > MAXIMUM_BYTES:
                    result_error("invalid_transform_output", diagnostic)
                written = sys.stdout.buffer.write(chunk)
                if written != len(chunk):
                    raise OSError("short write while returning transformed media")
            if total != info.st_size:
                result_error("transform_output_changed", diagnostic)
            sys.stdout.buffer.flush()


if __name__ == "__main__":
    try:
        run()
    except (OSError, ValueError) as error:
        result_error("transform_failed", str(error))

# end of media_transform.py
