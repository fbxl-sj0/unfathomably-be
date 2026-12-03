#!/usr/bin/env python3
"""
Project: Unfathomably HA delivery
File: unfathomably-rollback-inventory.py
Purpose: Select the frontend preimages that a deployment actually replaces.
Responsibilities: Unchanged-file exclusion and immutable asset collision refusal.
Does not discover files, trust a manifest, copy assets or perform rollback.
"""
from pathlib import PurePosixPath
import re


def frontend_backup_required(relative, before_sha256, after_sha256, mutable_paths):
    """Use already verified hashes, never file timestamps or source-map size.

    The caller owns manifest admission, filesystem checks and atomic activation.
    An unchanged mutable entrypoint needs no rollback copy. Immutable files must
    retain their existing identity even when a caller forgets its own guard.
    """
    if not isinstance(relative, str) or not relative or "\\" in relative:
        raise ValueError("Invalid frontend artifact path")
    path = PurePosixPath(relative)
    if path.is_absolute() or ".." in path.parts:
        raise ValueError("Frontend artifact path escapes its root")
    digests = [after_sha256]
    if before_sha256 is not None:
        digests.append(before_sha256)
    for digest in digests:
        if not isinstance(digest, str) or re.fullmatch(r"[0-9a-f]{64}", digest) is None:
            raise ValueError("Invalid frontend SHA-256")

    if before_sha256 is None or before_sha256 == after_sha256:
        return False
    if relative not in mutable_paths:
        raise ValueError("Immutable frontend asset collision: " + relative)
    return True

# end of unfathomably-rollback-inventory.py
