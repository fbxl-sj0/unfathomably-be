#!/usr/bin/env python3

"""
Unfathomably pinned Mix lock reader
-----------------------------------

File: unfathomably-pinned-mix-lock.py

Purpose:
    Resolve one reproducible git revision for a named dependency from one or
    more Elixir mix.lock files.

Responsibilities:
    - ignore lock paths that do not exist
    - accept the normal Mix git dependency tuple format
    - require one unambiguous 40-character commit across all supplied locks

This file intentionally does not clone repositories, select branches, or
modify lock files.
"""

from __future__ import annotations

import pathlib
import re
import sys


def locked_git_commit(dependency: str, lock_paths: list[str]) -> str:
    """Return the one git commit pinned for dependency across lock_paths."""

    commits: set[str] = set()
    pattern = re.compile(
        rf'"{re.escape(dependency)}"\s*:\s*\{{:git,\s*"[^"]+",\s*"([0-9a-f]{{40}})"'
    )

    for candidate in lock_paths:
        path = pathlib.Path(candidate)
        if not path.is_file():
            continue
        commits.update(pattern.findall(path.read_text(encoding="utf-8")))

    if len(commits) != 1:
        raise ValueError(
            f"expected one pinned git commit for {dependency}, found {sorted(commits)}"
        )

    return commits.pop()


def main(arguments: list[str]) -> int:
    if len(arguments) < 3:
        print(f"usage: {arguments[0]} DEPENDENCY MIX_LOCK [MIX_LOCK ...]", file=sys.stderr)
        return 2

    try:
        print(locked_git_commit(arguments[1], arguments[2:]))
    except (OSError, UnicodeError, ValueError) as error:
        print(error, file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))

# end of unfathomably-pinned-mix-lock.py
