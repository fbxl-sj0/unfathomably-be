#!/usr/bin/env python3
"""Unfathomably native browser runtime qualification.

File: qualification-native-browser-runtime.test.py
Exercise the actual shell helper with isolated package manifests and Docker
argument capture. This does not install packages or start application services.
"""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class NativeBrowserRuntimeTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="native-browser-runtime-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.runtime = self.root / "runtime with spaces" / "node_modules"
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.capture = self.root / "docker-argv.json"
        docker = self.bin / "docker"
        docker.write_text(
            "#!/usr/bin/env python3\n"
            "import json, os, pathlib, sys\n"
            "pathlib.Path(os.environ['ARGV_CAPTURE']).write_text(json.dumps(sys.argv[1:]))\n"
        )
        docker.chmod(0o700)
        self.scripts = Path(__file__).resolve().parent

    def packages(self, version="1.62.1", core_version=None):
        for name, value in [("playwright", version), ("playwright-core", core_version or version)]:
            package = self.runtime / name
            package.mkdir(parents=True)
            (package / "package.json").write_text(json.dumps({"version": value}))

    def invoke(self, runtime=True, version="1.62.1", isolated=False):
        env = os.environ.copy()
        env.update(PATH=str(self.bin) + os.pathsep + env["PATH"], ARGV_CAPTURE=str(self.capture))
        env.pop("UNFATHOMABLY_SMOKE_PLAYWRIGHT_NODE_MODULES", None)
        env["SMOKE_INTERNAL_NETWORK"] = "1" if isolated else "0"
        if runtime:
            env["UNFATHOMABLY_SMOKE_PLAYWRIGHT_NODE_MODULES"] = str(self.runtime)
        command = 'set -euo pipefail; SCRIPT_DIR="$1"; source "$1/unfathomably-native-workflow-browser.sh"; native_workflow_run_browser network http://fixture "$2" "$3" browser-image -e "EXTRA=value with spaces"'
        return subprocess.run(
            ["bash", "-c", command, "qualification", str(self.scripts), str(self.root / "driver with spaces.cjs"), version],
            env=env, capture_output=True, text=True, timeout=15,
        )

    def test_reuses_matching_runtime_read_only_without_installing(self):
        self.packages()
        result = self.invoke()
        self.assertEqual(result.returncode, 0, result.stderr)
        argv = json.loads(self.capture.read_text())
        self.assertIn(str(self.runtime) + ":/opt/unfathomably-playwright/node_modules:ro", argv)
        self.assertIn("EXTRA=value with spaces", argv)
        self.assertIn(str(self.root / "driver with spaces.cjs") + ":/work/native-workflow-browser.cjs:ro", argv)
        self.assertIn("NODE_PATH=/opt/unfathomably-playwright/node_modules", argv[-1])
        self.assertNotIn("npm", argv[-1])

    def test_missing_runtime_stops_before_docker(self):
        result = self.invoke()
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.capture.exists())

    def test_missing_core_package_stops_before_docker(self):
        self.packages()
        (self.runtime / "playwright-core" / "package.json").unlink()
        self.assertNotEqual(self.invoke().returncode, 0)
        self.assertFalse(self.capture.exists())

    def test_stale_core_package_stops_before_docker(self):
        self.packages(core_version="1.61.0")
        self.assertNotEqual(self.invoke().returncode, 0)
        self.assertFalse(self.capture.exists())

    def test_stale_playwright_package_stops_before_docker(self):
        self.packages(version="1.61.0", core_version="1.62.1")
        self.assertNotEqual(self.invoke().returncode, 0)
        self.assertFalse(self.capture.exists())

    def test_invalid_version_stops_before_docker(self):
        self.assertNotEqual(self.invoke(runtime=False, version="latest; exit 0").returncode, 0)
        self.assertFalse(self.capture.exists())

    def test_isolated_browser_rejects_missing_runtime_before_docker(self):
        result = self.invoke(runtime=False, isolated=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("requires UNFATHOMABLY_SMOKE_PLAYWRIGHT_NODE_MODULES", result.stderr)
        self.assertFalse(self.capture.exists())

    def test_isolated_browser_uses_validated_runtime(self):
        self.packages()
        result = self.invoke(isolated=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        argv = json.loads(self.capture.read_text())
        self.assertNotIn("npm", argv[-1])

    def test_without_runtime_preserves_pinned_install_path(self):
        result = self.invoke(runtime=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        argv = json.loads(self.capture.read_text())
        self.assertIn("npm install --silent playwright@1.62.1", argv[-1])
        self.assertNotIn("/opt/unfathomably-playwright", argv[-1])


if __name__ == "__main__":
    unittest.main()

# end of qualification-native-browser-runtime.test.py
