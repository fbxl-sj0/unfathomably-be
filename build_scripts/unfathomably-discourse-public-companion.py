#!/usr/bin/env python3
"""Prepare or replay the pinned Discourse public-matrix evidence bundle.

Project: Unfathomably federation matrix
---------------------------------------

File: unfathomably-discourse-public-companion.py

Purpose:

    Bind the retained Discourse lifecycle receipts to one candidate and one
    public category actor without contacting either service.

Responsibilities:

    * require the complete, named set of measured Discourse receipts
    * derive the phase summary and browser markers from those receipts
    * delegate byte binding and replay validation to the shared companion

This file intentionally does NOT contain:

    * network requests or peer control
    * browser automation or native database queries
    * release, deployment, or production mutation logic
"""

import argparse
import json
from pathlib import Path
import sys

import unfathomably_public_companion as companion


def parse_file_argument(value):
    key, separator, path = value.partition("=")
    if not separator or not key or not path:
        raise ValueError("each --file must use KEY=PATH")
    return key, path


def prepare(directory, base_url, identifier, candidate, audit_path, file_arguments):
    paths = dict(parse_file_argument(value) for value in file_arguments)
    expected = set(companion.DISCOURSE_PHASE_FILES)
    if len(paths) != len(file_arguments):
        raise ValueError("duplicate Discourse phase file key")
    if set(paths) != expected:
        missing = sorted(expected - set(paths))
        extra = sorted(set(paths) - expected)
        raise ValueError("Discourse phase file set mismatch; missing=" + repr(missing)
                         + " extra=" + repr(extra))

    blobs = {key: companion.read_bytes(path) for key, path in paths.items()}
    blobs["audit"] = companion.read_bytes(audit_path)
    run = companion.discourse_phase_receipts(blobs, candidate, base_url, identifier)
    blobs["run"] = (json.dumps(run, sort_keys=True, indent=2) + "\n").encode("utf-8")
    blobs["native"] = companion.discourse_native_log(
        run, companion.public_origin(base_url), identifier, candidate, blobs["protocol_log"]
    )
    return companion.prepare_blobs(directory, "discourse", base_url, identifier, candidate, blobs)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("prepare", "validate"))
    parser.add_argument("--directory", required=True)
    parser.add_argument("--base-url", required=True)
    parser.add_argument("--identifier", required=True)
    parser.add_argument("--candidate-sha256", required=True)
    parser.add_argument("--audit", help="public audit report JSON used by prepare")
    parser.add_argument("--file", action="append", default=[], metavar="KEY=PATH",
                        help="one required raw phase receipt; repeat for every Discourse phase file")
    args = parser.parse_args(argv)

    if args.action == "prepare":
        if not args.audit:
            parser.error("prepare requires --audit")
        result = prepare(args.directory, args.base_url, args.identifier,
                         args.candidate_sha256, args.audit, args.file)
    else:
        if args.audit or args.file:
            parser.error("validate reads only the prepared bundle; omit --audit and --file")
        result = companion.validate(args.directory, "discourse", args.base_url,
                                    args.identifier, args.candidate_sha256)

    print(json.dumps(result, sort_keys=True))
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, json.JSONDecodeError) as error:
        print("Discourse companion rejected evidence: " + str(error), file=sys.stderr)
        raise SystemExit(1)


# end of unfathomably-discourse-public-companion.py
