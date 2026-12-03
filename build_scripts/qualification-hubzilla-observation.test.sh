#!/usr/bin/env bash

# Project: Unfathomably federation qualification
# File: qualification-hubzilla-observation.test.sh
# Purpose: Keep Hubzilla cache rows from masquerading as channel delivery.
# Responsibilities: Exercise the maintained SQL helpers and deletion states.
# This file does not start containers or change a live database.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
python3 - "$SCRIPT_DIR/unfathomably-hubzilla-smoke.sh" <<'PY'
import pathlib
import re
import sqlite3
import subprocess
import sys

source = pathlib.Path(sys.argv[1]).read_text()
names = ("sql_literal", "hubzilla_item_row_by_text", "hubzilla_like_count",
         "hubzilla_item_deleted_count")
helpers = []
for name in names:
    match = re.search(r"^" + name + r"\(\) \{\n[\s\S]*?^\}", source, re.MULTILINE)
    assert match, name
    helpers.append(match.group())
script = "\n".join([
    "set -euo pipefail",
    'fail() { printf "%s\\n" "$*" >&2; exit 64; }',
    'hubzilla_sql() { printf "%s\\n" "$1"; }',
    *helpers,
    '"$@"',
])

def query(name, *args):
    result = subprocess.run(["bash", "-c", script, "fixture", name, *args],
                            capture_output=True, text=True, check=True)
    return result.stdout.strip()

db = sqlite3.connect(":memory:")
db.create_function("concat", -1, lambda *parts: "".join(str(p) for p in parts))
db.execute("create table item (id integer, uid integer, mid text, body text, "
           "verb text, thr_parent text, item_deleted integer)")
db.executemany("insert into item values (?,?,?,?,?,?,?)", [
    (2, 2, "author-post", "same visible post", "Create", "root", 0),
    (3, 3, "forum-post", "same visible post", "Create", "root", 0),
    (100, 1, "system-cache", "same visible post", "Create", "root", 0),
    (11, 1, "system-like", "", "Like", "root", 0),
    (12, 2, "author-like", "", "Like", "root", 0),
    (13, 3, "forum-like", "", "Like", "root", 0),
    (14, 2, "old-like", "", "Like", "root", 1),
    (16, 2, "tombstone", "", "Create", "root", 1),
    (17, 3, "removed-later", "", "Create", "root", 0),
])

assert db.execute(query("hubzilla_item_row_by_text", "same visible post", "2")).fetchone() == (2, "author-post")
assert db.execute(query("hubzilla_item_row_by_text", "same visible post", "3")).fetchone() == (3, "forum-post")
assert db.execute(query("hubzilla_like_count", "root", "2")).fetchone() == (1,)
assert db.execute(query("hubzilla_item_deleted_count", "16")).fetchone() == (1,)
assert db.execute(query("hubzilla_item_deleted_count", "2")).fetchone() == (0,)
assert db.execute(query("hubzilla_item_deleted_count", "17")).fetchone() == (0,)
db.execute("delete from item where id=17")
assert db.execute(query("hubzilla_item_deleted_count", "17")).fetchone() == (1,)
for name, args in [
    ("hubzilla_item_row_by_text", ["same visible post", "2 OR 1=1"]),
    ("hubzilla_like_count", ["root", "2 OR 1=1"]),
    ("hubzilla_item_deleted_count", ["17 OR 1=1"]),
]:
    result = subprocess.run(["bash", "-c", script, "fixture", name, *args],
                            capture_output=True, text=True)
    assert result.returncode == 64 and not result.stdout, name

print("HUBZILLA_OBSERVATION_GUARD=passed cases=9 network=none")
PY

# end of qualification-hubzilla-observation.test.sh
