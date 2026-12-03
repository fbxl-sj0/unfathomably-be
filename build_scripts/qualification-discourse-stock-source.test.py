#!/usr/bin/env python3
# Project: Unfathomably stock peer qualification
# File: qualification-discourse-stock-source.test.py
# Purpose: Qualify archive-backed Discourse setup without services or downloads.
# Responsibilities: Cache ownership, paired admission and private networking.
# This file does not run Rails, Docker, Git or externally visible activities.

import hashlib
import importlib.util
import io
import os
import re
from pathlib import Path
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location(
    "discourse_stock_source", HERE / "unfathomably-discourse-stock-source.py"
)
SOURCE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SOURCE)
HARNESS = (HERE / "unfathomably-discourse-smoke.sh").read_text()


class StockSourceTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.target = self.root / "peer"
        self.core_revision = "a" * 40
        self.plugin_revision = "b" * 40
        self.core, self.core_sha = self.archive(
            "discourse-" + self.core_revision, SOURCE.CORE_FILES)
        self.plugin, self.plugin_sha = self.archive(
            "discourse-activity-pub-" + self.plugin_revision, SOURCE.PLUGIN_FILES)

    def archive(self, name, files):
        path = self.root / (name + ".tar.gz")
        with tarfile.open(path, "w:gz") as package:
            for name_in_archive in files:
                info = tarfile.TarInfo(name + "/" + name_in_archive)
                body = b"stock fixture\n"
                info.size = len(body)
                package.addfile(info, io.BytesIO(body))
        return path, hashlib.sha256(path.read_bytes()).hexdigest()

    def prepare(self, plugin_sha=None):
        return SOURCE.prepare(self.target, self.core, self.core_sha, self.core_revision,
                              self.plugin, plugin_sha or self.plugin_sha,
                              self.plugin_revision)

    def test_extracts_and_reuses_both_pinned_sources(self):
        self.assertFalse(self.prepare()["reused"])
        self.assertTrue((self.target / "plugins/discourse-activity-pub/plugin.rb").is_file())
        self.assertTrue(self.prepare()["reused"])

    def test_rejects_bad_plugin_before_extracting_core(self):
        with self.assertRaisesRegex(ValueError, "checksum mismatch"):
            self.prepare("0" * 64)
        self.assertFalse(self.target.exists())

    def test_never_overwrites_a_foreign_source_tree(self):
        self.target.mkdir()
        (self.target / "owned-by-caller").write_text("preserve")
        with self.assertRaisesRegex(ValueError, "provenance"):
            self.prepare()
        self.assertEqual((self.target / "owned-by-caller").read_text(), "preserve")

    def test_rejects_changed_stock_source_without_repairing_it_silently(self):
        self.prepare()
        plugin = self.target / "plugins/discourse-activity-pub/plugin.rb"
        plugin.write_text("different")
        with self.assertRaisesRegex(ValueError, "Cached stock source changed"):
            self.prepare()
        self.assertEqual(plugin.read_text(), "different")

    def test_private_network_contract(self):
        begin = HARNESS.index("validate_discourse_network() {")
        end = HARNESS.index("prepare_discourse_source() {", begin)
        function = HARNESS[begin:end]
        for network, allowed in [("172.30.242.0/24", True), ("10.250.0.0/24", True),
                                 ("45.67.89.0/24", False), ("192.0.2.0/24", False),
                                 ("127.0.0.0/8", False), ("fd00::/64", False)]:
            with self.subTest(network=network):
                env = dict(os.environ, DISCOURSE_SMOKE_NETWORK_SUBNET=network)
                result = subprocess.run(
                    ["bash", "-c", "set -euo pipefail\n" + function +
                     "\nvalidate_discourse_network\n"],
                    env=env, capture_output=True, text=True,
                )
                self.assertEqual(result.returncode == 0, allowed, result.stderr)

    def test_refuses_symlink_destinations_and_oversized_provenance(self):
        other = self.root / "caller-owned"
        other.mkdir()
        self.target.symlink_to(other, target_is_directory=True)
        with self.assertRaisesRegex(ValueError, "symbolic link"):
            self.prepare()
        self.target.unlink()
        with patch.object(SOURCE, "MAX_RECEIPT_BYTES", 1):
            with self.assertRaisesRegex(ValueError, "provenance exceeds"):
                self.prepare()
        self.assertFalse(self.target.exists())

    def test_toolchain_locks_and_signed_fetch_remain_enabled(self):
        # Lifecycle scripts invoke pnpm directly, so they need the same shim
        # as the outer install rather than the image's older global binary.
        self.assertIn("corepack enable pnpm && COREPACK_ENABLE_DOWNLOAD_PROMPT=0", HARNESS)
        self.assertIn("corepack pnpm install --frozen-lockfile", HARNESS)
        self.assertIn("BUNDLE_FROZEN=true bundle install", HARNESS)
        self.assertIn('DISCOURSE_REQUIRE_SIGNED="${DISCOURSE_REQUIRE_SIGNED:-1}"', HARNESS)
        self.assertIn('SiteSetting.allowed_internal_hosts = ENV.fetch("DISCOURSE_ALLOWED_INTERNAL_HOSTS")',
                      HARNESS)

    def test_runtime_entrypoint_and_preflight_are_explicit(self):
        start = re.search(r"(?ms)^start_discourse\(\) \{\n.*?^\}", HARNESS).group(0)
        self.assertIn("--entrypoint bash", start)
        self.assertRegex(start, r'"\$DISCOURSE_IMAGE" \\\n\s+-lc ')
        self.assertIn("{{.State.Running}}", start)
        self.assertLess(HARNESS.index("\nprobe_discourse_runtime\n"),
                        HARNESS.index('log "Bootstrapping Unfathomably smoke pair"'))
        probe = re.search(r"(?ms)^probe_discourse_runtime\(\) \{\n.*?^\}", HARNESS).group(0)
        self.assertIn("--network none --entrypoint bash", probe)

    def test_web_pid_is_local_and_unique_for_each_launch(self):
        self.assertIn('mktemp -d /tmp/unfathomably-discourse-puma.XXXXXX', HARNESS)
        self.assertIn('--pid "$pid_dir/server.pid"', HARNESS)
        command = re.search(r"'(cd /src && pid_dir=.*?discourse-web\.log 2>&1)'", HARNESS).group(1)
        source = self.root / "source"
        stale = source / "tmp/pids/server.pid"
        stale.parent.mkdir(parents=True)
        stale.write_text("17\n")
        executable = self.root / "bin/bundle"
        executable.parent.mkdir()
        executable.write_text(
            '#!/usr/bin/env bash\nset -euo pipefail\npidfile=tmp/pids/server.pid\n'
            'while [ "$#" -gt 0 ]; do\n'
            '  if [ "$1" = --pid ]; then shift; pidfile="$1"; fi\n'
            '  shift\ndone\n'
            '[ ! -e "$pidfile" ] || exit 73\n'
            'printf "%s" "$pidfile" > "$SMOKE_SELECTED_PID"\n'
        )
        executable.chmod(0o700)
        selected = self.root / "selected-pid"
        env = dict(os.environ, PATH=str(executable.parent) + os.pathsep + os.environ["PATH"],
                   SMOKE_SOURCE=str(source), SMOKE_PID_TEMPLATE=str(self.root / "puma.XXXXXX"),
                   SMOKE_WEB_LOG=str(self.root / "web.log"), SMOKE_SELECTED_PID=str(selected))
        command = command.replace("cd /src", 'cd "$SMOKE_SOURCE"')
        command = command.replace("/tmp/unfathomably-discourse-puma.XXXXXX", '"$SMOKE_PID_TEMPLATE"')
        command = command.replace("/tmp/discourse-web.log", '"$SMOKE_WEB_LOG"')
        paths = []
        for _ in range(2):
            result = subprocess.run(["bash", "-c", command], env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            paths.append(selected.read_text())
        self.assertNotEqual(paths[0], paths[1])
        self.assertEqual(stale.read_text(), "17\n")

    def test_native_activitypub_origins_are_checked_without_rewriting_peer_records(self):
        self.assertNotIn("force_https_activity_pub_urls!", HARNESS)
        self.assertNotIn("force_https_activity_pub_actor_urls!", HARNESS)
        self.assertNotIn("record.save!(validate: false)", HARNESS)
        self.assertEqual(HARNESS.count("def assert_native_activity_pub_origin!(record)"), 3)
        self.assertIn("Stock Discourse generated an unexpected ActivityPub origin", HARNESS)

    def test_exact_peer_origins_reach_both_backend_instances(self):
        self.assertIn('SMOKE_TEST_PRIVATE_FEDERATION_PEER_ORIGINS="$A_ORIGIN,$B_ORIGIN,https://$DISCOURSE_HOST"', HARNESS)
        pair = (HERE / "two-instance-federation-smoke.sh").read_text()
        function = re.search(r"(?ms)^start_instance\(\) \{\n.*?^\}", pair).group(0)
        self.assertIn('SMOKE_TEST_PRIVATE_FEDERATION_PEER_ORIGINS:-http://$A_HOST:4000,http://$B_HOST:4000', function)
        self.assertIn('UNFATHOMABLY_TEST_PRIVATE_FEDERATION_PEER_ORIGINS=$test_origins', function)
        self.assertIn('-e SSL_CERT_FILE=/tmp/smoke-extra-ca.pem', function)

    def test_deletion_uses_stock_immediate_workflow_and_exact_new_activity(self):
        self.assertIn("SiteSetting.delete_removed_posts_after = 0", HARNESS)
        function = re.search(r"(?ms)^discourse_delete_post\(\) \{\n.*?^\}", HARNESS).group(0)
        self.assertLess(function.index("actor = post.activity_pub_actor"),
                        function.index("PostDestroyer.new"))
        for constraint in ["actor_id: actor.id", "object_type: object.class.name",
                           "object_id: object.id", 'ap_type: "Delete"',
                           '.where("id > ?", previous_activity_id)']:
            self.assertIn(constraint, function)
        self.assertIn('delete_object_id == object.ap_id', function)
        self.assertIn('unless post.trashed?', function)
        self.assertNotIn("rescue StandardError", function)
        self.assertNotIn('post.raw ==', function)

    def test_both_peer_delete_directions_require_receiver_removal(self):
        self.assertNotIn("discourse_delete_is_deliverable", HARNESS)
        self.assertNotIn("log_discourse_delete_not_supported", HARNESS)
        for variable, target in [("DISCOURSE_REPLY_DELETE_SUMMARY", "$BE_VIEW_OF_DISCOURSE_REPLY_ID"),
                                 ("DISCOURSE_POST_DELETE_SUMMARY", "$BE_VIEW_OF_DISCOURSE_POST_ID")]:
            start = HARNESS.index(variable + '=')
            section = HARNESS[start:HARNESS.index('\n\n', start)]
            self.assertIn("confirm_discourse_delete", section)
            self.assertIn(target, section)
        function = re.search(r"(?ms)^discourse_delete_post\(\) \{\n.*?^\}", HARNESS).group(0)
        for proof in ["hidden_object.local?", "hidden_object.tombstoned?",
                      "hidden_object.ap_id == object.ap_id", "delete_activity.object.nil?",
                      "!delete_activity.ready?", "!delete_activity.publish?"]:
            self.assertIn(proof, function)

    def test_delete_outcome_requires_exact_scope_proof_and_checks_the_receiver(self):
        functions = "\n".join(
            re.search(r"(?ms)^" + name + r"\(\) \{\n.*?^\}", HARNESS).group(0)
            for name in ["json_get", "json_matches", "confirm_discourse_delete"]
        )
        mock = r'''
fail() { printf '%s\n' "$*" >&2; exit 1; }
sleep() { :; }
poll_http_status() { [ "$MOCK_STATUS" = 404 ] || fail "Delete did not propagate"; }
curl() {
    local output=""
    while [ "$#" -gt 0 ]; do
        if [ "$1" = -o ]; then shift; output="$1"; fi
        shift
    done
    printf '{"uri":"%s"}' "$MOCK_URI" > "$output"
    printf '%s' "$MOCK_STATUS"
}
confirm_discourse_delete "$MOCK_PROOF" fixture "native Delete"
'''
        uri = "https://discourse-smoke/ap/object/exact"
        for proof, status, receiver, expected in [
            (True, "404", uri, "supported"),
            (True, "200", uri, "stock_limitation"),
            (True, "500", uri, "failed"),
            (True, "200", uri + "-other", "failed"),
            (False, "200", uri, "failed"),
            (False, "404", uri, "supported"),
        ]:
            with self.subTest(proof=proof, status=status, receiver=receiver):
                payload = ('{"stock_delete_scope_defect":' + str(proof).lower() +
                           ',"expected_object_ap_id":"' + uri + '"}')
                env = dict(os.environ, BASE_URL="http://fixture", ALICE_TOKEN="fixture",
                           MOCK_STATUS=status, MOCK_URI=receiver, MOCK_PROOF=payload)
                result = subprocess.run(["bash", "-c", "set -euo pipefail\n" + functions + mock],
                                        env=env, capture_output=True, text=True)
                if expected == "failed":
                    self.assertNotEqual(result.returncode, 0, result.stdout)
                    self.assertNotIn("* stock_limitation:", result.stdout)
                else:
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertIn("* " + expected + ":", result.stdout)

    def test_cleanup_waits_for_remote_follower_removal(self):
        start = HARNESS.index('BE_LEAVE_DISCOURSE=')
        end = HARNESS.index('DISCOURSE_UNFOLLOW_BE_GROUP=', start)
        cleanup = HARNESS[start:end]
        self.assertRegex(
            cleanup,
            r'poll_discourse_following\s+\\\n\s+"\$DISCOURSE_REMOTE_ALICE_ID"\s+\\\n'
            r'\s+"\$DISCOURSE_CATEGORY_ACTOR_ID"\s+\\\n\s+false',
        )

    def test_backend_launcher_passes_exact_origins_as_single_environment_arguments(self):
        pair = (HERE / "two-instance-federation-smoke.sh").read_text()
        function = re.search(r"(?ms)^start_instance\(\) \{\n.*?^\}", pair).group(0)
        capture = self.root / "docker-arguments"
        env = dict(os.environ, A_HOST="first-smoke", B_HOST="second-smoke",
                   NETWORK="fixture-net", REPO_ROOT="/fixture source",
                   MIX_BUILD_PATH="/work/_build/dev", IMAGE="fixture-image",
                   PUBLIC_ORIGINS="0", SMOKE_BIND_ADDRESS="127.0.0.1",
                   ERL_FLAGS="+S 2:2 +SDcpu 1 +SDio 1",
                   SMOKE_EXTRA_CA_CERT="/fixture ca.pem", CAPTURE=str(capture))
        env.pop("SMOKE_TEST_PRIVATE_FEDERATION_PEER_ORIGINS", None)
        for configured in [None, "http://first-smoke:4000,https://discourse-smoke:8443"]:
            with self.subTest(configured=configured):
                if configured is not None:
                    env["SMOKE_TEST_PRIVATE_FEDERATION_PEER_ORIGINS"] = configured
                script = ("set -euo pipefail\n" + function +
                          '\ndocker() { printf "%s\\0" "$@" > "$CAPTURE"; }\n' +
                          'start_instance fixture-be first-smoke 4831 "/fixture secret.exs"\n')
                result = subprocess.run(["bash", "-c", script], env=env,
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                arguments = capture.read_bytes().decode().split("\0")
                expected = configured or "http://first-smoke:4000,http://second-smoke:4000"
                self.assertIn("UNFATHOMABLY_TEST_PRIVATE_FEDERATION_PEER_ORIGINS=" + expected,
                              arguments)
                self.assertIn("/fixture ca.pem:/tmp/smoke-extra-ca.pem:ro", arguments)
                self.assertIn("/fixture secret.exs:/work/config/dev.secret.exs:ro", arguments)
                self.assertIn("ERL_FLAGS=+S 2:2 +SDcpu 1 +SDio 1", arguments)

    def test_public_backend_launcher_omits_private_network_exceptions(self):
        pair = (HERE / "two-instance-federation-smoke.sh").read_text()
        function = re.search(r"(?ms)^start_instance\(\) \{\n.*?^\}", pair).group(0)
        capture = self.root / "public-docker-arguments"
        env = dict(os.environ, A_HOST="first-smoke", B_HOST="second-smoke",
                   NETWORK="fixture-net", REPO_ROOT="/fixture source",
                   MIX_BUILD_PATH="/work/_build/dev", IMAGE="fixture-image",
                   PUBLIC_ORIGINS="1", SMOKE_BIND_ADDRESS="127.0.0.1",
                   ERL_FLAGS="+S 2:2 +SDcpu 1 +SDio 1", CAPTURE=str(capture))
        env.pop("SMOKE_EXTRA_CA_CERT", None)
        script = ("set -euo pipefail\n" + function +
                  '\ndocker() { printf "%s\\0" "$@" > "$CAPTURE"; }\n' +
                  'start_instance fixture-be first-smoke 4831 "/fixture secret.exs"\n')
        result = subprocess.run(["bash", "-c", script], env=env,
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        arguments = capture.read_bytes().decode().split("\0")
        self.assertFalse(any(arg.startswith("UNFATHOMABLY_TEST_PRIVATE_") for arg in arguments))
        self.assertFalse(any(arg.startswith("SSL_CERT_FILE=") for arg in arguments))
        self.assertFalse(any("smoke-extra-ca.pem" in arg for arg in arguments))
        self.assertIn("ERL_FLAGS=+S 2:2 +SDcpu 1 +SDio 1", arguments)


if __name__ == "__main__":
    unittest.main()

# end of qualification-discourse-stock-source.test.py
