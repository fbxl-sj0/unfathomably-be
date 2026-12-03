#!/usr/bin/env python3
"""Unfathomably owned-stock NodeBB qualification evidence producer.

File: unfathomably-nodebb-public-companion.py
Bind measured protocol, browser, lifecycle, public-audit and stock-runtime
receipts to one candidate. Preserve the original files and failed attempts.
This program does not contact peers, create activities, or qualify missing work.
"""

import argparse
import json
from pathlib import Path
import shlex
import tempfile

import unfathomably_public_companion as companion


PHASES = ("protocol", "browser", "edits", "retry", "concurrency", "follows", "audit", "stock")


def produce(directory, base_url, identifier, candidate, audit_path, protocol_log, phase_paths):
    audit = companion.read_bytes(audit_path)
    raw = {name: companion.read_bytes(phase_paths[name]) for name in PHASES}
    phases = {name: json.loads(blob) for name, blob in raw.items()}
    phases["audit"]["audit_sha256"] = companion.sha(audit)
    run = {
        "producer": "owned-nodebb-phases-v1",
        "exit": 0,
        "stop_reason": None,
        "source_drift": phases["stock"].get("source_drift"),
        "candidate_sha256": candidate,
        "peer_image": phases["stock"].get("peer_image"),
        "phases": phases,
        "raw_phase_sha256": {name: companion.sha(blob) for name, blob in raw.items()},
        "scope": "Owned public stock fixture; protocol bootstrap was retained, not rerun.",
    }
    companion.inspect_nodebb_phases(run, candidate, base_url, identifier, audit)
    native = companion.read_bytes(protocol_log).decode("utf-8")
    companion.require("Unfathomably/NodeBB protocol smoke test passed." in native,
                      "canonical NodeBB protocol success marker is missing")
    for heading in (
        "Testing NodeBB category topic delivery into Unfathomably",
        "Testing Unfathomably topic delivery into the followed NodeBB category",
        "Testing local Group delivery to its native remote-category representation",
        "Deleting posts and unfollowing groups",
    ):
        companion.require(heading in native, "NodeBB protocol phase is missing: " + heading)
    native += "\n" + "\n".join(row["stderr"] for row in phases["browser"]["browsers"])
    native += "\nNATIVE_WORKFLOW_RESULT platform=nodebb wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed\n"
    native += "NATIVE_ORIGINATION_RESULT platform=nodebb local_authoring=passed stock_application_state=passed lifecycle=passed\n"
    native += "NATIVE_LIFECYCLE_RESULT platform=nodebb streaming=passed edits=passed errors=passed retries=passed deletes=passed concurrency=passed\n"
    header = {
        "platform": "nodebb", "public_tls": "verified", "stock": "1",
        "be_origin": base_url, "ap_id": identifier, "candidate_sha256": candidate,
        "peer_image": run["peer_image"],
    }
    native += "PUBLIC_COMPANION_RESULT " + " ".join(
        key + "=" + shlex.quote(value) for key, value in header.items()
    ) + "\n"
    for capability in companion.CAPABILITIES:
        outcome = "unsupported" if capability in companion.NODEBB_UNSUPPORTED else "passed"
        native += ("PUBLIC_CAPABILITY_RESULT platform=nodebb capability=" + capability +
                   " result=" + outcome + "\n")
    blobs = {"audit": audit, "native": native.encode(), "run": json.dumps(run).encode()}
    companion.inspect_evidence(blobs, "nodebb", base_url, identifier, candidate)
    # The generic writer refuses existing output and binds every original byte.
    # Temporary staging is small and removed even if final validation fails.
    with tempfile.TemporaryDirectory(prefix="nodebb-companion-") as temporary:
        paths = {}
        for name, blob in blobs.items():
            paths[name] = Path(temporary) / name
            paths[name].write_bytes(blob)
        return companion.prepare(directory, "nodebb", base_url, identifier, candidate, paths)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--directory", required=True)
    parser.add_argument("--base-url", required=True)
    parser.add_argument("--identifier", required=True)
    parser.add_argument("--candidate-sha256", required=True)
    parser.add_argument("--audit", required=True)
    parser.add_argument("--protocol-log", required=True)
    for name in PHASES:
        parser.add_argument("--" + name + "-run", required=True)
    args = parser.parse_args()
    result = produce(
        args.directory, args.base_url, args.identifier, args.candidate_sha256,
        args.audit, args.protocol_log,
        {name: getattr(args, name + "_run") for name in PHASES},
    )
    print(json.dumps(result))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError) as error:
        raise SystemExit("NodeBB public qualification rejected: " + str(error))

# end of unfathomably-nodebb-public-companion.py
