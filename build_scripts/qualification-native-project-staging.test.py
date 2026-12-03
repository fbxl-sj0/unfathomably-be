#!/usr/bin/env python3
# Unfathomably QA: qualification-native-project-staging.test.py
# Exercise writable native-project staging without Docker or copied build caches.
# Owns temporary fixture sources only; does not compile or patch vendored projects.

import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest


HARNESS = (Path(__file__).resolve().parent / "unfathomably-gotosocial-smoke.sh").read_text()
FUNCTION = re.search(r"(?ms)^prepare_be_run_root\(\) \{\n.*?^\}", HARNESS).group(0)


START_BE = re.search(r"(?ms)^start_be\(\) \{\n.*?^\}", HARNESS).group(0)


class NativeProjectStagingTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.source = self.root / "maintained source"
        self.cache = self.root / "shared cache"
        self.work = self.root / "disposable work"
        self.source.mkdir()
        self.work.mkdir()
        (self.source / "mix.exs").write_text("fixture metadata\n")
        for name in ["cowboy", "cowlib", "gun", "hackney"]:
            project = self.source / "vendor" / name
            (project / "src").mkdir(parents=True)
            (project / "src" / (name + ".erl")).write_text("fixture source\n")
            (project / "rebar.config").write_text("{erl_opts, [debug_info]}.\n")
        (self.source / "vendor/cowboy/ebin").mkdir()
        (self.source / "vendor/cowboy/ebin/cowboy.app").write_text("fixture descriptor\n")
        self.capture = self.root / "mounts"

    def stage(self):
        env = dict(os.environ, BE_ROOT=str(self.source), BE_CACHE_ROOT=str(self.cache),
                   BE_RUN_ROOT=str(self.work / "unfathomably-be"), WORK_DIR=str(self.work),
                   BE_DEPS_CACHE=str(self.cache / "deps"), BE_BUILD_CACHE=str(self.cache / "_build"),
                   CAPTURE=str(self.capture), UNFATHOMABLY_SMOKE_SEED_CACHE="0")
        script = ('set -euo pipefail\n' + FUNCTION +
                  '\nfail() { printf "%s\\n" "$*" >&2; exit 1; }\n'
                  'normalize_be_cache_permissions() { :; }\n'
                  'prepare_be_run_root\nprintf "%s\\0" "${BE_SOURCE_MOUNTS[@]}" > "$CAPTURE"\n')
        return subprocess.run(["bash", "-c", script], env=env, capture_output=True,
                              text=True, timeout=15)

    def test_be_node_options_are_opt_in_and_stay_in_one_docker_argument(self):
        script = (
            'set -euo pipefail\n' + START_BE + '\n'
            'prepare_be_run_root() { :; }\n'
            'docker() { printf "%s\\0" "$@" > "$CAPTURE"; }\n'
            'SMOKE_TLS=0; BE_CONTAINER=be; BE_APP_HOST=app; NETWORK=fixture\n'
            'SMOKE_MIX_HOME=/tmp/mix; SMOKE_HEX_HOME=/tmp/hex\n'
            'BE_RUN_ROOT=/work; BE_DEPS_CACHE=/deps; BE_BUILD_CACHE=/build\n'
            'BE_SECRET=/secret; IMAGE=fixture; MIX_DEPENDENCY_SETUP=""\n'
            'BE_SOURCE_MOUNTS=(); start_be\n'
        )
        env = dict(os.environ, CAPTURE=str(self.capture))
        env.pop("SMOKE_BE_ERL_OPTIONS", None)
        result = subprocess.run(["bash", "-c", script], env=env, capture_output=True,
                                text=True, timeout=15)
        self.assertEqual(result.returncode, 0, result.stderr)
        args = self.capture.read_bytes().decode().split("\0")
        self.assertFalse(any(arg.startswith("ELIXIR_ERL_OPTIONS=") for arg in args))

        env["SMOKE_BE_ERL_OPTIONS"] = "-sname matrix_be -setcookie fixture_cookie"
        result = subprocess.run(["bash", "-c", script], env=env, capture_output=True,
                                text=True, timeout=15)
        self.assertEqual(result.returncode, 0, result.stderr)
        args = self.capture.read_bytes().decode().split("\0")
        option = args.index("ELIXIR_ERL_OPTIONS=" + env["SMOKE_BE_ERL_OPTIONS"])
        self.assertEqual(args[option - 1], "-e")


    def test_cowboy_has_a_writable_owned_overlay_after_the_readonly_vendor_mount(self):
        result = self.stage()
        self.assertEqual(result.returncode, 0, result.stderr)
        args = self.capture.read_bytes().decode().split("\0")
        readonly = str(self.source / "vendor") + ":/work/vendor:ro"
        writable = str(self.cache / "native-projects/cowboy") + ":/work/vendor/cowboy"
        self.assertGreater(args.index(writable), args.index(readonly))
        self.assertEqual((self.cache / "native-projects/cowboy/src/cowboy.erl").read_text(),
                         "fixture source\n")
        self.assertFalse((self.source / "vendor/cowboy/.rebar3").exists())
        self.assertEqual((self.cache / "native-projects/cowboy/ebin/cowboy.app").read_text(),
                         "fixture descriptor\n")

    def test_missing_cowboy_descriptor_fails_before_compilation(self):
        (self.source / "vendor/cowboy/ebin/cowboy.app").unlink()
        result = self.stage()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("maintained application descriptor", result.stderr)

    def test_unchanged_sources_reuse_the_same_native_project(self):
        self.assertEqual(self.stage().returncode, 0)
        target = self.cache / "native-projects/cowboy/src/cowboy.erl"
        before = target.stat().st_mtime_ns
        self.assertEqual(self.stage().returncode, 0)
        self.assertEqual(target.stat().st_mtime_ns, before)

    def test_changed_sources_do_not_overwrite_an_existing_native_project(self):
        self.assertEqual(self.stage().returncode, 0)
        (self.source / "vendor/cowboy/src/cowboy.erl").write_text("changed fixture\n")
        result = self.stage()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Native source changed", result.stderr)
        self.assertEqual((self.cache / "native-projects/cowboy/src/cowboy.erl").read_text(),
                         "fixture source\n")


if __name__ == "__main__":
    unittest.main()

# end of qualification-native-project-staging.test.py
