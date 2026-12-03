#!/usr/bin/env python3
"""Unfathomably PeerTube JSON assertion qualification.

File: qualification-peertube-json-assertions.test.py
Exercise the actual shell evaluator, including Python comprehension scope and
ordinary rejection paths. This file does not start services or change payloads.
"""

import json
from pathlib import Path
import re
import subprocess
import unittest


class PeerTubeJsonAssertions(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        source = Path(__file__).with_name("unfathomably-peertube-smoke.sh").read_text()
        match = re.search(r"(?ms)^json_matches\(\) \{\n.*?^\}", source)
        if match is None:
            raise AssertionError("Missing actual PeerTube JSON evaluator")
        cls.function = match.group(0)

    def evaluate(self, data, expression, raw=False):
        payload = data if raw else json.dumps(data)
        script = 'set -euo pipefail\n' + self.function + '\njson_matches "$1" "$2"\n'
        return subprocess.run(["bash", "-c", script, "json-qualification", payload, expression],
                              capture_output=True, text=True, timeout=10)

    def test_flat_success(self):
        self.assertEqual(self.evaluate({"ok": True}, 'data.get("ok") is True').returncode, 0)

    def test_flat_failure_is_not_success(self):
        self.assertNotEqual(self.evaluate({"ok": False}, 'data.get("ok") is True').returncode, 0)

    def test_generator_can_read_outer_data(self):
        data = {"rows": [{"actions": {"favourite": "ok", "unfavourite": "ok", "reply": "ok", "delete_reply": "ok"}}]}
        expression = 'all(data["rows"][0]["actions"].get(key) == "ok" for key in ["favourite", "unfavourite", "reply", "delete_reply"])'
        self.assertEqual(self.evaluate(data, expression).returncode, 0)

    def test_helpers_are_visible_inside_nested_expressions(self):
        result = self.evaluate({"values": ["1", "2"]}, 'any(int(value) == len(data["values"]) for value in data["values"])')
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_list_comprehension_can_read_data(self):
        result = self.evaluate({"values": [1, 2]}, '[data["values"][index] for index in [0, 1]] == [1, 2]')
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_malformed_json_is_rejected(self):
        self.assertNotEqual(self.evaluate('{broken', "True", raw=True).returncode, 0)

    def test_unlisted_helpers_are_not_available(self):
        self.assertNotEqual(self.evaluate({}, 'sum([1, 2]) == 3').returncode, 0)


if __name__ == "__main__":
    unittest.main()

# end of qualification-peertube-json-assertions.test.py
