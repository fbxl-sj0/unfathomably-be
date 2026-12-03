#!/usr/bin/env python3
# Project: Unfathomably federation qualification
# File: qualification-hubzilla-cache.test.py
# Purpose: Verify stock-source pins and reusable Hubzilla BE build mounts.
# Responsibilities: Check launcher arguments, input bounds and cache provenance.
# Does not start Docker, download source or qualify federation delivery.

import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest


HARNESS = (Path(__file__).resolve().parent / "unfathomably-hubzilla-smoke.sh").read_text()


def function(name):
    return re.search(r"(?ms)^" + name + r"\(\) \{\n.*?^\}", HARNESS).group(0)


class HubzillaCacheTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.source = self.root / "candidate source"
        self.cache = self.root / "shared cache"
        self.source.mkdir()
        self.cache.mkdir()
        for root in [self.source, self.cache]:
            (root / "mix.lock").write_text("frozen lock\n")
        for name in ["deps", "_build"]:
            (self.cache / name).mkdir()
        self.capture = self.root / "arguments"

    def run_shell(self, body, **overrides):
        helpers = '\n'.join(function(name) for name in [
            "configure_be_cache", "configure_hubzilla_sources", "docker_run_mix", "start_be"
        ])
        env = dict(os.environ, BE_ROOT=str(self.source), SMOKE_BE_CACHE_ROOT=str(self.cache),
                   WORK_DIR=str(self.root), BE_SECRET=str(self.root / "secret.exs"),
                   BE_CONTAINER="fixture-be", BE_APP_HOST="fixture-app", NETWORK="fixture-net",
                   HUBZILLA_HOST="fixture-peer", IMAGE="fixture-image", CAPTURE=str(self.capture),
                   HUBZILLA_CORE_REVISION="", HUBZILLA_ADDONS_REVISION="", HUBZILLA_THEMES_REVISION="")
        env.update(overrides)
        script = ('set -euo pipefail\nBE_CACHE_MOUNTS=()\nHUBZILLA_SOURCE_ARGS=()\n' + helpers +
                  '\nfail() { printf "%s\\n" "$*" >&2; exit 1; }\n'
                  'docker() { printf "%s\\0" "$@" > "$CAPTURE"; }\n' + body)
        return subprocess.run(["bash", "-c", script], env=env, capture_output=True, text=True)

    def test_both_launchers_mount_the_same_existing_cache(self):
        for command in ['docker_run_mix fixture "true"', 'start_be']:
            with self.subTest(command=command):
                result = self.run_shell("configure_be_cache\n" + command)
                self.assertEqual(result.returncode, 0, result.stderr)
                args = self.capture.read_bytes().decode().split("\0")
                self.assertIn(str(self.source) + ":/work", args)
                self.assertIn(str(self.cache / "deps") + ":/work/deps", args)
                self.assertIn(str(self.cache / "_build") + ":/work/_build", args)

    def test_default_keeps_the_original_source_mount(self):
        result = self.run_shell("configure_be_cache\nstart_be", SMOKE_BE_CACHE_ROOT="")
        self.assertEqual(result.returncode, 0, result.stderr)
        args = self.capture.read_bytes().decode().split("\0")
        self.assertIn(str(self.source) + ":/work", args)
        self.assertFalse(any(arg.endswith(":/work/deps") for arg in args))

    def test_refuses_a_missing_cache_directory(self):
        (self.cache / "deps").rmdir()
        result = self.run_shell("configure_be_cache")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((self.cache / "deps").exists())

    def test_refuses_a_different_dependency_lock(self):
        (self.cache / "mix.lock").write_text("different lock\n")
        self.assertNotEqual(self.run_shell("configure_be_cache").returncode, 0)

    def test_refuses_relative_cache_paths(self):
        self.assertNotEqual(self.run_shell("configure_be_cache", SMOKE_BE_CACHE_ROOT="relative").returncode, 0)

    def test_refuses_symlinked_build_directories(self):
        (self.cache / "deps").rmdir()
        (self.cache / "deps").symlink_to(self.source, target_is_directory=True)
        self.assertNotEqual(self.run_shell("configure_be_cache").returncode, 0)

    def test_passes_complete_pins_to_the_stock_startup_environment(self):
        result = self.run_shell(
            'configure_hubzilla_sources\nprintf "%s\\0" "${HUBZILLA_SOURCE_ARGS[@]}" > "$CAPTURE"',
            HUBZILLA_CORE_REVISION="a" * 40, HUBZILLA_ADDONS_REVISION="b" * 40,
            HUBZILLA_THEMES_REVISION="c" * 40,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        args = self.capture.read_bytes().decode().split("\0")
        self.assertIn("HUBZILLA_VERSION=" + "a" * 40, args)
        self.assertIn("ADDON_REPOS=https://framagit.org/hubzilla/addons.git addons-official " + "b" * 40, args)
        self.assertIn("THEME_REPOS=https://github.com/saiwal/Utsukta-hub-themes.git utsukta-themes " + "c" * 40, args)
        self.assertIn('"${HUBZILLA_SOURCE_ARGS[@]}"', function("start_hubzilla"))

    def test_rejects_partial_or_interpretable_source_pins(self):
        for revision in ["", "main", "a" * 39, "a" * 40 + ";false"]:
            result = self.run_shell("configure_hubzilla_sources", HUBZILLA_CORE_REVISION="a" * 40,
                                    HUBZILLA_ADDONS_REVISION=revision, HUBZILLA_THEMES_REVISION="c" * 40)
            self.assertNotEqual(result.returncode, 0, revision)

    def test_fixture_uses_current_native_channel_permission_roles(self):
        self.assertIn("Config::Set('system', 'default_permissions_role', 'public')", HARNESS)
        self.assertIn("$role = $group_actor ? 'group' : 'public';", HARNESS)
        self.assertIn("PermissionRoles::role_perms($role)", HARNESS)
        self.assertIn("'permissions_role' => $role", HARNESS)
        self.assertIn("empty($permissions['perms_connect'])", HARNESS)
        self.assertIn("'permissions_role') !== $role", HARNESS)
        self.assertNotIn("'permissions_role' => 'social'", HARNESS)


if __name__ == "__main__":
    unittest.main()

# end of qualification-hubzilla-cache.test.py
