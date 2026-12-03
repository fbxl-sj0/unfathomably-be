#!/usr/bin/env python3
# Project: Unfathomably stock-peer qualification
# File: qualification-smithereen-restart.test.py
# Purpose: Keep the actual Smithereen startup command restartable and fail-closed.
# Responsibilities: Execute its extracted command with bounded trust-tool stubs.
# This file does not weaken TLS, contact production or replace live restart proof.

from pathlib import Path
import os
import re
import subprocess
import sys
import tempfile
import unittest


class SmithereenRestartTest(unittest.TestCase):
    def setUp(self):
        self.work = tempfile.TemporaryDirectory(prefix="smithereen-trust-test-")
        self.addCleanup(self.work.cleanup)
        self.root = Path(self.work.name)
        source = (Path(__file__).parent / "unfathomably-smithereen-smoke.sh").read_text()
        function = source.split("start_smithereen() {", 1)[1].split("\n}\n", 1)[0]
        match = re.search(r"-lc '([^']+)'\s*\\", function)
        self.assertIsNotNone(match, "The real startup command must be exercised")
        self.command = match.group(1)
        self.environment = dict(os.environ, PATH=str(self.root) + os.pathsep + os.environ["PATH"],
                                QA_TRUST_STATE=str(self.root / "alias"),
                                QA_JAVA_STARTED=str(self.root / "java-started"))
        self.stub("update-ca-certificates", "import os, sys\nsys.exit(int(os.environ.get('FAIL_CA', '0')))\n")
        self.stub("java", "from pathlib import Path\nimport os\nPath(os.environ['QA_JAVA_STARTED']).write_text('started')\n")
        self.stub("keytool", """from pathlib import Path
import os, sys
state = Path(os.environ['QA_TRUST_STATE'])
if '-list' in sys.argv:
    sys.exit(0 if state.exists() else 1)
if '-delete' in sys.argv:
    if os.environ.get('FAIL_DELETE'): sys.exit(3)
    state.unlink()
elif '-importcert' in sys.argv:
    if os.environ.get('FAIL_IMPORT') or state.exists(): sys.exit(4)
    state.write_text('mounted test CA')
else:
    sys.exit(5)
""")

    def stub(self, name, body):
        path = self.root / name
        path.write_text("#!" + sys.executable + "\n" + body)
        path.chmod(0o700)

    def start(self):
        return subprocess.run(["bash", "-c", self.command], env=self.environment,
                              capture_output=True, text=True, timeout=10)

    def test_initial_start_imports_the_mounted_test_ca(self):
        self.assertEqual(self.start().returncode, 0)
        self.assertTrue((self.root / "java-started").exists())

    def test_second_start_replaces_only_the_owned_alias(self):
        self.assertEqual(self.start().returncode, 0)
        (self.root / "java-started").unlink()
        self.assertEqual(self.start().returncode, 0)
        self.assertEqual((self.root / "alias").read_text(), "mounted test CA")
        self.assertTrue((self.root / "java-started").exists())

    def test_failed_import_does_not_start_the_application(self):
        self.environment["FAIL_IMPORT"] = "1"
        self.assertNotEqual(self.start().returncode, 0)
        self.assertFalse((self.root / "java-started").exists())

    def test_failed_alias_replacement_does_not_start_the_application(self):
        (self.root / "alias").write_text("previous test CA")
        self.environment["FAIL_DELETE"] = "1"
        self.assertNotEqual(self.start().returncode, 0)
        self.assertFalse((self.root / "java-started").exists())

    def test_failed_system_ca_update_does_not_start_the_application(self):
        self.environment["FAIL_CA"] = "1"
        self.assertNotEqual(self.start().returncode, 0)
        self.assertFalse((self.root / "java-started").exists())


if __name__ == "__main__":
    unittest.main()

# end of qualification-smithereen-restart.test.py
