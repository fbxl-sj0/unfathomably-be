#!/usr/bin/env python3
# Project: Unfathomably federation qualification
# File: qualification-wafrn-replies.test.py
# Purpose: Verify Wafrn's native reply payload without Docker or network calls.
# Responsibilities: Preserve content and include the exact parent author.
# Does not simulate federation delivery or replace the stock API smoke test.

import json
import os
from pathlib import Path
import subprocess
import unittest


HARNESS = (Path(__file__).resolve().parent / "unfathomably-wafrn-smoke.sh").read_text()
START = HARNESS.index("wafrn_create_post() {")
FUNCTION = HARNESS[START:HARNESS.index("poll_wafrn_remote_post_id() {", START)]


class WafrnReplyTest(unittest.TestCase):
    def payload(self, parent="", author="", content="fixture content"):
        script = (
            "set -euo pipefail\n" + FUNCTION +
            '\nfail() { printf "%s\\n" "$*" >&2; exit 1; }\n'
            'wafrn_request() { printf "%s\\n" "$5"; }\n'
            'wafrn_create_post "$CONTENT" "$PARENT" "$AUTHOR"\n'
        )
        return subprocess.run(
            ["bash", "-c", script], capture_output=True, text=True,
            env=dict(os.environ, WAFRN_TOKEN="fixture", CONTENT=content,
                     PARENT=parent, AUTHOR=author),
        )

    def test_top_level_posts_do_not_add_mentions(self):
        result = self.payload()
        self.assertEqual(result.returncode, 0, result.stderr)
        body = json.loads(result.stdout)
        self.assertNotIn("parent", body)
        self.assertEqual(body["mentionedUserIds"], [])

    def test_reply_mentions_the_exact_parent_author(self):
        result = self.payload("parent-post", "parent-author")
        self.assertEqual(result.returncode, 0, result.stderr)
        body = json.loads(result.stdout)
        self.assertEqual(body["parent"], "parent-post")
        self.assertEqual(body["mentionedUserIds"], ["parent-author"])

    def test_rejects_a_reply_without_a_parent_author(self):
        result = self.payload("parent-post")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")
        self.assertIn("parent author's local user ID", result.stderr)

    def test_parent_author_alone_does_not_mention_a_top_level_post(self):
        result = self.payload(author="unused-author")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["mentionedUserIds"], [])

    def test_content_is_json_encoded_without_shell_interpolation(self):
        content = 'Quotes " and apostrophes \' and a newline\n$(not-a-command)'
        result = self.payload("parent-post", "parent-author", content)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["content"], content)

    def test_wire_reply_passes_the_resolved_native_author(self):
        self.assertIn(
            'wafrn_create_post "$WAFRN_REPLY_TEXT" "$WAFRN_BE_POST_ID" "$WAFRN_BE_USER_ID"',
            HARNESS,
        )


if __name__ == "__main__":
    unittest.main()

# end of qualification-wafrn-replies.test.py
