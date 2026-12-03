#!/usr/bin/env python3
# Project: Unfathomably federation qualification
# File: qualification-vervis-tls.test.py
# Purpose: Exercise the Vervis fixture's actual certificate generators.
# Responsibilities: Require strict trust, server usage and hostname validation.
# Does not start peers, disable TLS verification or qualify federation delivery.

import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest


HARNESS = (Path(__file__).resolve().parent / "unfathomably-vervis-smoke.sh").read_text()


def function(name):
    return re.search(r"(?ms)^" + name + r"\(\) \{\n.*?^\}", HARNESS).group(0)


class VervisTlsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temporary = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temporary.cleanup)
        cls.root = Path(temporary.name)
        (cls.root / "tls").mkdir()
        env = dict(os.environ, WORK_DIR=str(cls.root))
        script = "set -euo pipefail\n" + "\n".join(
            function(name) for name in ["generate_ca_certificate", "generate_certificate"]
        ) + "\ngenerate_ca_certificate\ngenerate_certificate vervis vervis-ref.test\n"
        subprocess.run(["bash", "-c", script], env=env, check=True,
                       capture_output=True, text=True, timeout=30)

    def verify(self, hostname, ca="ca.crt"):
        return subprocess.run(
            ["openssl", "verify", "-x509_strict", "-purpose", "sslserver",
             "-verify_hostname", hostname, "-CAfile", str(self.root / "tls" / ca),
             str(self.root / "tls" / "vervis.crt")],
            capture_output=True, text=True, timeout=10,
        )

    def test_strict_server_chain_and_hostname(self):
        result = self.verify("vervis-ref.test")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_rejects_a_different_hostname(self):
        result = self.verify("unrelated.example")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("hostname mismatch", result.stderr)

    def test_leaf_is_not_accepted_as_the_signing_authority(self):
        result = self.verify("vervis-ref.test", ca="vervis.crt")
        self.assertNotEqual(result.returncode, 0)


if __name__ == "__main__":
    unittest.main()

# end of qualification-vervis-tls.test.py
