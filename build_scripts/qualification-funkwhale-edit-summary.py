#!/usr/bin/env python3
"""Unfathomably federation qualification.

File: qualification-funkwhale-edit-summary.py
Purpose: Exercise the shell harness's actual audio-edit summary assertion.
Responsibilities: Reject stale overwrites, missing recovery and unrelated errors.
This file does not run a browser, contact peers or qualify backend mutations.
"""

import pathlib
import unittest


def summary_expression():
    source = pathlib.Path(__file__).with_name(
        "unfathomably-funkwhale-smoke.sh"
    ).read_text(encoding="utf-8")
    lines = source.splitlines()
    start = lines.index('json_assert "$BE_AUDIO_EDITING" \\')
    quoted = lines[start + 1].strip().removesuffix("\\").strip()
    if not (quoted.startswith('"') and quoted.endswith('"')):
        raise ValueError("The audio-edit assertion is not a quoted expression")
    return quoted[1:-1].replace(
        "$BE_AUDIO_ID", "status-1"
    ).replace("$BE_AUDIO_EDITED_TITLE", "Revised track")


EXPRESSION = summary_expression()


class AudioEditSummaryQualification(unittest.TestCase):
    def accepts(self, **changes):
        data = {
            "localAudioId": "status-1",
            "editedTrackTitle": "Revised track",
            "concurrentStatuses": [200, 409],
            "conflictRetries": [200],
            "expectedError": "This track changed elsewhere. Review it and try again.",
        }
        data.update(changes)
        # Evaluate only our checked-in assertion, with the same data/helpers
        # as the harness. No expression comes from a peer or command argument.
        return eval(EXPRESSION, {"__builtins__": {}}, {
            "data": data, "any": any, "all": all,
            "len": len, "str": str, "int": int,
        })

    def test_first_tab_wins(self):
        self.assertTrue(self.accepts())

    def test_second_tab_wins(self):
        self.assertTrue(self.accepts(concurrentStatuses=[409, 200]))

    def test_rejects_two_stale_successes(self):
        self.assertFalse(self.accepts(concurrentStatuses=[200, 200]))

    def test_rejects_two_conflicts(self):
        self.assertFalse(self.accepts(concurrentStatuses=[409, 409]))

    def test_rejects_missing_retry(self):
        self.assertFalse(self.accepts(conflictRetries=[]))

    def test_rejects_failed_retry(self):
        self.assertFalse(self.accepts(conflictRetries=[409]))

    def test_rejects_unrelated_error(self):
        self.assertFalse(self.accepts(concurrentStatuses=[200, 500]))

    def test_rejects_wrong_track(self):
        self.assertFalse(self.accepts(localAudioId="another-track"))

    def test_rejects_wrong_title(self):
        self.assertFalse(self.accepts(editedTrackTitle="Unchanged title"))

    def test_rejects_missing_recovery_message(self):
        self.assertFalse(self.accepts(expectedError=None))


if __name__ == "__main__":
    unittest.main()

# end of qualification-funkwhale-edit-summary.py
