#!/usr/bin/env python3
# Project: Unfathomably disposable peer qualification
# File: qualification-piefed-init.test.py
# Purpose: Exercise the real pseudo-terminal initializer without a database.
# Responsibilities: Prompt ordering, credentials, failures and bounded waits.
# This file does not start peer services or create accounts.

import os
import importlib.util
from contextlib import nullcontext
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from types import ModuleType, SimpleNamespace
from unittest.mock import Mock, patch

HERE = Path(__file__).resolve().parent

SPEC = importlib.util.spec_from_file_location("piefed_initializer",
                                            HERE / "unfathomably-piefed-init.py")
INITIALIZER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(INITIALIZER)


class PieFedFixtureOwnershipTest(unittest.TestCase):
    def inspect_fixture(self, site=True, account=True, password_valid=True, **changes):
        admin = SimpleNamespace(ap_id=None, email="admin@example.test", verified=True,
                                banned=False, deleted=False, roles=[SimpleNamespace(name="Admin")],
                                password_hash="fixture-hash", public_key="public",
                                private_key="private")
        for name, value in changes.items():
            setattr(admin, name, value)
        models = ModuleType("app.models")
        models.Site = SimpleNamespace(query=Mock())
        models.Site.query.first.return_value = SimpleNamespace(public_key="site-key") if site else None
        models.User = SimpleNamespace(query=Mock())
        models.User.query.first.return_value = admin if account else None
        models.User.query.filter_by.return_value.first.return_value = admin if account else None
        application = ModuleType("pyfedi")
        application.app = SimpleNamespace(app_context=nullcontext)
        security = ModuleType("werkzeug.security")
        security.check_password_hash = Mock(return_value=password_valid)
        modules = {"pyfedi": application, "app.models": models, "werkzeug.security": security}
        with patch.dict(sys.modules, modules):
            return INITIALIZER.fixture_is_initialized("fixtureadmin", "admin@example.test",
                                                      "PrivateFixture_01")

    def test_reuses_the_owned_initialized_native_database(self):
        self.assertTrue(self.inspect_fixture())

    def test_an_empty_migrated_database_still_requires_initialization(self):
        self.assertFalse(self.inspect_fixture(site=False, account=False))

    def test_missing_site_never_authorizes_erasing_existing_accounts(self):
        with self.assertRaisesRegex(RuntimeError, "existing accounts"):
            self.inspect_fixture(site=False)

    def test_rejects_missing_or_mismatched_administrator(self):
        for changes in [{"account": False}, {"email": "other@example.test"},
                        {"ap_id": "https://remote.example/u/admin"},
                        {"verified": False}, {"banned": True}, {"deleted": True},
                        {"roles": []}, {"public_key": ""}, {"private_key": ""},
                        {"password_valid": False}]:
            with self.subTest(changes=changes), self.assertRaisesRegex(RuntimeError, "owned fixture"):
                self.inspect_fixture(**changes)

    def test_main_skips_destructive_cli_for_an_owned_database(self):
        with patch.object(sys, "argv", ["initializer", "fixtureadmin", "admin@example.test"]), \
             patch.dict(os.environ, PIEFED_SMOKE_INIT_PASSWORD="PrivateFixture_01"), \
             patch.object(INITIALIZER, "fixture_is_initialized", return_value=True), \
             patch.object(INITIALIZER, "initialize") as initialize:
            INITIALIZER.main()
            initialize.assert_not_called()

    def test_invalid_credentials_are_rejected_before_database_inspection(self):
        with patch.object(sys, "argv", ["initializer", "fixtureadmin", "admin@example.test"]), \
             patch.dict(os.environ, PIEFED_SMOKE_INIT_PASSWORD="short"), \
             patch.object(INITIALIZER, "fixture_is_initialized") as inspect_fixture:
            with self.assertRaises(ValueError):
                INITIALIZER.main()
            inspect_fixture.assert_not_called()


@unittest.skipUnless(os.name == "posix", "A POSIX pseudo-terminal is required")
class PieFedInitTest(unittest.TestCase):
    def run_cli(self, body, timeout="5"):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            cli = root / "flask"
            cli.write_text("#!" + sys.executable + "\n" + body)
            cli.chmod(0o700)
            # Prompt tests need an empty native model facade, not a peer DB.
            (root / "pyfedi.py").write_text(
                "from contextlib import nullcontext\n"
                "from types import SimpleNamespace\n"
                "app = SimpleNamespace(app_context=nullcontext)\n")
            (root / "app").mkdir()
            (root / "app/__init__.py").write_text("")
            (root / "app/models.py").write_text(
                "from types import SimpleNamespace\n"
                "class EmptyQuery:\n"
                " def first(self): return None\n"
                "Site = SimpleNamespace(query=EmptyQuery())\n"
                "User = SimpleNamespace(query=EmptyQuery())\n")
            env = os.environ.copy()
            env.update(PATH=str(root) + os.pathsep + env["PATH"],
                       PYTHONPATH=str(root) + os.pathsep + env.get("PYTHONPATH", ""),
                       PIEFED_SMOKE_INIT_PASSWORD="PrivateFixture_01",
                       PIEFED_SMOKE_INIT_TIMEOUT=timeout)
            return subprocess.run(
                [sys.executable, str(HERE / "unfathomably-piefed-init.py"),
                 "fixtureadmin", "admin@example.test"],
                env=env, capture_output=True, text=True, timeout=10,
            )

    def test_runs_stock_style_prompts_with_a_real_terminal(self):
        result = self.run_cli(
            "import os,termios,sys,tty,time\n"
            "assert sys.argv[1:] == ['init-db']\n"
            "assert os.isatty(0)\n"
            "termios.tcgetattr(0)\n"
            "assert input('Admin user name (ideally not admin): ') == 'fixtureadmin'\n"
            "assert input('Admin email address: ') == 'admin@example.test'\n"
            "print('Admin password: ', end='', flush=True)\n"
            "time.sleep(0.15)\n"
            "password = ''\n"
            "while True:\n"
            " old = termios.tcgetattr(0)\n"
            " try:\n"
            "  tty.setraw(0)\n"
            "  char = sys.stdin.read(1)\n"
            " finally:\n"
            "  termios.tcsetattr(0, termios.TCSADRAIN, old)\n"
            " if char == '\\r': break\n"
            " password += char\n"
            " print('*', end='', flush=True)\n"
            "assert password == os.environ['PIEFED_SMOKE_INIT_PASSWORD']\n"
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("PrivateFixture_01", result.stdout + result.stderr)

    def test_reports_a_failed_cli_without_exposing_credentials(self):
        result = self.run_cli(
            "import os,sys\n"
            "print(os.environ['PIEFED_SMOKE_INIT_PASSWORD'], flush=True)\n"
            "sys.exit(3)\n"
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("PrivateFixture_01", result.stdout + result.stderr)

    def test_stalled_cli_has_a_bounded_lifetime(self):
        result = self.run_cli("import time\ntime.sleep(30)\n", timeout="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("time budget", result.stderr)

    def test_harness_uses_the_terminal_helper_and_bounded_readiness(self):
        source = (HERE / "unfathomably-piefed-smoke.sh").read_text()
        self.assertIn("python3 /tmp/piefed-smoke-init.py", source)
        self.assertNotIn("| flask init-db", source)
        self.assertIn("curl --connect-timeout 3 --max-time 10", source)
        self.assertIn("exited during startup", source)
        self.assertIn("celery inspect ping", source)


if __name__ == "__main__":
    unittest.main()

# end of qualification-piefed-init.test.py
