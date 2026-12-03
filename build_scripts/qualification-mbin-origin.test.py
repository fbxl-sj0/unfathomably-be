#!/usr/bin/env python3
# Project: Unfathomably federation qualification
# File: qualification-mbin-origin.test.py
# Purpose: Guard the unmodified MBin fixture's advertised identity and startup.
# Responsibilities: Side-effect-free preflight and stock-peer configuration.
# This file does not replace the bidirectional live federation lifecycle.

import json
import os
import re
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parent
HARNESS = ROOT / "unfathomably-mbin-smoke.sh"
SOURCE = HARNESS.read_text()
PIN = "ghcr.io/mbinorg/mbin@sha256:ca2df3cdf09b646f724072cca7e52d05383fc42ef7285dd1ae5a12913897b600"


class MbinOriginTests(unittest.TestCase):
    def preflight(self, changes=None, valid=False):
        with tempfile.TemporaryDirectory(prefix="mbin-origin-test-") as directory:
            root = Path(directory)
            docker = root / "docker"
            docker.write_text('#!/bin/sh\nprintf "%s\\n" "$*" >>"$DOCKER_CALL_LOG"\nexit 91\n')
            docker.chmod(0o700)
            work = root / "must-not-exist"
            calls = root / "docker-calls"
            env = os.environ.copy()
            env.update(
                PATH=str(root) + os.pathsep + env["PATH"],
                DOCKER_CALL_LOG=str(calls),
                SMOKE_WORK_DIR=str(work),
                SMOKE_PREFIX="qa-mbin-origin-only",
                SMOKE_A_ORIGIN="https://matrix-a.social.fbxl.net",
                SMOKE_B_ORIGIN="https://matrix-b.social.fbxl.net",
                MBIN_ORIGIN="https://matrix-peer.social.fbxl.net",
                SMOKE_A_HOST="be-a-internal",
                SMOKE_B_HOST="be-b-internal",
                MBIN_PROXY_ALIAS="mbin-internal",
                SMOKE_BIND_ADDRESS="192.168.250.179",
                MBIN_IMAGE=PIN,
                MBIN_SMOKE_VALIDATE_ORIGINS="1",
            )
            env.update(changes or {})
            result = subprocess.run(
                ["bash", str(HARNESS)], env=env, capture_output=True, text=True,
                timeout=15,
            )
            self.assertEqual(result.returncode == 0, valid, result.stdout + result.stderr)
            self.assertFalse(calls.exists(), "Preflight invoked Docker")
            self.assertFalse(work.exists(), "Preflight created a work directory")

    def test_valid_public_origins_have_no_side_effects(self):
        self.preflight(valid=True)

    def test_https_normalization_accepts_default_port_and_slash(self):
        self.preflight({"MBIN_ORIGIN": "https://matrix-peer.social.fbxl.net:443/"}, valid=True)

    def test_each_origin_is_required(self):
        for name in ("SMOKE_A_ORIGIN", "SMOKE_B_ORIGIN", "MBIN_ORIGIN"):
            with self.subTest(name=name):
                self.preflight({name: ""})

    def test_http_and_nonstandard_ports_are_rejected(self):
        for name in ("SMOKE_A_ORIGIN", "SMOKE_B_ORIGIN", "MBIN_ORIGIN"):
            for value in ("http://matrix-peer.social.fbxl.net", "https://matrix-peer.social.fbxl.net:8443"):
                with self.subTest(name=name, value=value):
                    self.preflight({name: value})

    def test_private_and_malformed_advertised_origins_are_rejected(self):
        for value in ("https://127.0.0.1", "https://mbin.test",
                      "https://user@matrix-peer.social.fbxl.net",
                      "https://matrix-peer.social.fbxl.net/path"):
            with self.subTest(value=value):
                self.preflight({"MBIN_ORIGIN": value})

    def test_normalized_origin_collisions_are_rejected(self):
        self.preflight({"MBIN_ORIGIN": "https://matrix-a.social.fbxl.net/"})
        self.preflight({"SMOKE_B_ORIGIN": "https://matrix-a.social.fbxl.net:443"})

    def test_only_explicit_lan_publication_is_accepted(self):
        for value in ("", "127.0.0.1", "127.0.0.2", "8.8.8.8"):
            with self.subTest(value=value):
                self.preflight({"SMOKE_BIND_ADDRESS": value})

    def test_aliases_do_not_shadow_public_dns_or_each_other(self):
        for name in ("SMOKE_A_HOST", "SMOKE_B_HOST", "MBIN_PROXY_ALIAS"):
            with self.subTest(name=name):
                self.preflight({name: "matrix-peer.social.fbxl.net"})
        self.preflight({"MBIN_PROXY_ALIAS": "be-a-internal"})

    def test_official_image_digest_is_required(self):
        for image in ("ghcr.io/mbinorg/mbin:latest", "patched-mbin:smoke", "sha256:" + "a" * 64):
            with self.subTest(image=image):
                self.preflight({"MBIN_IMAGE": image})

    def test_no_peer_source_or_fetch_policy_rewrites_remain(self):
        for forbidden in ("patch_file(", "Dockerfile.mbin-smoke", "MBIN_SMOKE_ALLOW_PRIVATE",
                          "NoPrivateNetworkHttpClient", "mbin-smoke-api-patch",
                          "docker build", "--insecure", "--cacert", "docker restart"):
            self.assertNotIn(forbidden, SOURCE)
        self.assertIn('docker image inspect "$MBIN_IMAGE"', SOURCE)

    def test_public_identity_and_private_aliases_are_separate(self):
        self.assertIn('ALICE_AP_ID="$A_ORIGIN/users/alice"', SOURCE)
        self.assertIn('--network-alias "$MBIN_PROXY_ALIAS"', SOURCE)
        self.assertNotIn('--network-alias "$MBIN_HOST"', SOURCE)
        self.assertIn('SMOKE_A_ORIGIN="$A_ORIGIN"', SOURCE)
        self.assertIn("SMOKE_PUBLIC_ORIGINS=1", SOURCE)
        self.assertIn('SMOKE_B_ORIGIN="$B_ORIGIN"', SOURCE)

    def test_native_discovery_and_mercure_configuration_are_used(self):
        self.assertIn('mbin_get_auth "/api/search/v2?onlyAP=true&q=$(urlencode "$uri")"', SOURCE)
        self.assertIn('MERCURE_EXTRA_DIRECTIVES=protocol_version_compatibility 8', SOURCE)
        self.assertNotIn('bin/console mbin:ap:import "$uri"', SOURCE)


    def test_docker_receives_spaced_environment_and_volume_values_intact(self):
        with tempfile.TemporaryDirectory(prefix="mbin-argv-test-") as directory:
            root = Path(directory)
            docker = root / "docker"
            docker.write_text("#!/usr/bin/env python3\nimport json, os, sys\nwith open(os.environ['DOCKER_CALL_LOG'], 'a') as out:\n    print(json.dumps(sys.argv[1:]), file=out)\n")
            docker.chmod(0o700)
            functions = SOURCE[SOURCE.index("mbin_env_args() {"):SOURCE.index("drain_mbin_queue() {")]
            env = os.environ.copy()
            for name in set(re.findall(r"\$([A-Z][A-Z0-9_]*)", functions)):
                env[name] = "qa-value"
            env.update(
                PATH=str(root) + os.pathsep + os.environ["PATH"],
                DOCKER_CALL_LOG=str(root / "calls"),
                WORK_DIR=str(root / "work with spaces"),
                PREFIX="qa-argv-mbin",
                MBIN_IMAGE=PIN,
                MBIN_PORT="4634",
                SMOKE_BIND_ADDRESS="192.168.250.179",
                OAUTH_PASSPHRASE="passphrase with spaces",
            )
            script = "set -euo pipefail\n" + functions + "\nwrite_mbin_oauth_keys() { :; }\nprepare_mbin_rabbitmq_data() { :; }\nverify_mbin_peer() { :; }\nwait_http() { :; }\nstart_mbin\n"
            result = subprocess.run(["bash", "-c", script], env=env, capture_output=True, text=True, timeout=20)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            records = [json.loads(line) for line in (root / "calls").read_text().splitlines()]
            peers = [args for args in records if args[:1] == ["run"] and "--name" in args
                     and args[args.index("--name") + 1] in ("qa-argv-mbin-mbin-php", "qa-argv-mbin-mbin-messenger")]
            self.assertEqual(len(peers), 2)
            worker = next(args for args in peers if args[args.index("--name") + 1].endswith("-messenger"))
            self.assertEqual(worker[worker.index("--health-cmd") + 1], "bin/console messenger:stats async --format=json --no-interaction")
            for args in peers:
                self.assertIn("MERCURE_EXTRA_DIRECTIVES=protocol_version_compatibility 8", args)
                self.assertIn("OAUTH_PASSPHRASE=passphrase with spaces", args)
                self.assertIn(str(root / "work with spaces/mbin-oauth") + ":/app/config/oauth2:ro", args)
                self.assertIn(PIN, args)
                self.assertNotIn("8", args)

    def test_checks_both_peers_before_the_federation_workflow(self):
        ready = SOURCE.index('wait_http "$MBIN_URL/api/info"')
        php = SOURCE.index('verify_mbin_peer php')
        messenger = SOURCE.index('verify_mbin_peer messenger')
        credentials = SOURCE.index('log "Creating API credentials"')
        self.assertLess(php, ready)
        self.assertLess(ready, messenger)
        self.assertLess(messenger, credentials)

    def test_native_push_and_worker_proxy_configuration_are_not_suppressed(self):
        self.assertIn("mbin:push:keys:update --no-interaction", SOURCE)
        self.assertLess(SOURCE.index("mbin:push:keys:update"), SOURCE.index("bin/console mbin:user:create"))
        self.assertIn("TRUSTED_PROXIES=${MBIN_TRUSTED_PROXIES:-}", SOURCE)
        self.assertIn("--health-cmd 'bin/console messenger:stats async --format=json --no-interaction'", SOURCE)
        self.assertNotIn("--no-healthcheck", SOURCE)

    def test_preflight_precedes_workdir_and_cleanup_registration(self):
        preflight = SOURCE.index('MBIN_SMOKE_VALIDATE_ORIGINS')
        self.assertLess(preflight, SOURCE.index('WORK_DIR="${SMOKE_WORK_DIR:-}"'))
        self.assertLess(preflight, SOURCE.index('trap cleanup EXIT'))


class MbinRuntimeProvenanceTests(unittest.TestCase):
    def verify_peer(self, change=None):
        image_id = "sha256:" + "a" * 64
        with tempfile.TemporaryDirectory(prefix="mbin-peer-") as directory:
            root = Path(directory)
            inspection = root / "inspect.json"
            mounts = [
                {"Type": "bind", "Source": str(root / source), "Destination": target,
                 "RW": writable}
                for source, target, writable in (
                    ("mbin-oauth", "/app/config/oauth2", False),
                    ("mbin-media", "/app/public/media", True),
                    ("mbin-data", "/data", True),
                    ("mbin-config", "/config", True),
                    ("mbin-logs-messenger", "/app/var/log", True),
                )
            ]
            mounts.append({"Type": "volume", "Destination": "/app/var"})
            peer = {"Image": image_id, "State": {"Running": True}, "Mounts": mounts}
            if change:
                change(peer)
            inspection.write_text(json.dumps([peer]))
            beginning = SOURCE.index("verify_mbin_peer() {")
            ending = SOURCE.index("start_mbin() {", beginning)
            script = (
                'set -euo pipefail\n'
                'docker() { cat "$INSPECTION"; }\n'
                'fail() { printf "%s\\n" "$*" >&2; exit 1; }\n'
                + SOURCE[beginning:ending] + '\nverify_mbin_peer messenger\n'
            )
            env = dict(os.environ, PREFIX="qa-peer", MBIN_IMAGE=PIN,
                       MBIN_IMAGE_ID=image_id, WORK_DIR=str(root), INSPECTION=str(inspection))
            return subprocess.run(["bash", "-c", script], env=env, capture_output=True,
                                  text=True, timeout=10)

    def test_reports_the_verified_runtime_image(self):
        result = self.verify_peer()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(f"MBIN_STOCK_PEER role=messenger image={PIN}", result.stdout)

    def test_rejects_wrong_image_and_stopped_peer(self):
        for change in (
            lambda peer: peer.update(Image="sha256:" + "b" * 64),
            lambda peer: peer["State"].update(Running=False),
        ):
            with self.subTest(change=change):
                result = self.verify_peer(change)
                self.assertEqual(result.returncode, 1)
                self.assertIn("is not running the inspected image", result.stderr)
                self.assertNotIn("MBIN_STOCK_PEER", result.stdout)

    def test_rejects_source_overlay_wrong_binding_and_missing_mount(self):
        for change, diagnostic in (
            (lambda peer: peer["Mounts"].append(
                {"Type": "bind", "Destination": "/app/src"}),
             "Unexpected MBin mount"),
            (lambda peer: peer["Mounts"][0].update(RW=True),
             "Invalid MBin fixture bind"),
            (lambda peer: peer["Mounts"][1].update(Source="/foreign/media"),
             "Invalid MBin fixture bind"),
            (lambda peer: peer["Mounts"].pop(0),
             "missing a fixture data bind"),
        ):
            with self.subTest(diagnostic=diagnostic):
                result = self.verify_peer(change)
                self.assertEqual(result.returncode, 1)
                self.assertIn(diagnostic, result.stderr)
                self.assertNotIn("MBIN_STOCK_PEER", result.stdout)



class MbinReplyPurgeTests(unittest.TestCase):
    def check_purge(self, kind, rows, expected_calls=None, query_exit=0):
        start = SOURCE.index("poll_mbin_reply_purged() {")
        end = SOURCE.index("poll_mbin_visibility_deleted() {", start)
        function = SOURCE[start:end]
        # One shell per case and no Docker. Each query takes the next stored
        # row, so the real loop can be tested without waiting for PostgreSQL.
        fixture = r"""
set -euo pipefail
fail() { printf '%s\n' "$*" >&2; exit 1; }
seq() { printf '1\n2\n3\n'; }
sleep() { :; }
mbin_sql() {
    printf '%s\n' "$1" >>"$QUERY_LOG"
    [ "$QUERY_EXIT" = 0 ] || return "$QUERY_EXIT"
    head -n 1 "$ROWS"
    sed -i '1d' "$ROWS"
}
"""
        with tempfile.TemporaryDirectory(prefix="mbin-reply-purge-test-") as directory:
            root = Path(directory)
            data = root / "rows"
            data.write_text("".join(f"{row}\n" for row in rows))
            queries = root / "queries"
            env = dict(os.environ, QUERY_EXIT=str(query_exit), QUERY_LOG=str(queries), ROWS=str(data))
            command = fixture + function + '\npoll_mbin_reply_purged "$1" "$2" "$3"\n'
            reply_id = "27" if kind != "bad-id" else "27; SELECT 1"
            parent_kind = "post" if kind == "bad-id" else kind
            result = subprocess.run(
                ["bash", "-c", command, "reply-purge", parent_kind, reply_id, "5"],
                env=env, capture_output=True, text=True, timeout=8,
            )
            sql = queries.read_text() if queries.exists() else ""
            if expected_calls is not None:
                self.assertEqual(sql.count("SELECT NOT EXISTS"), expected_calls)
            return result, sql

    def test_both_reply_types_require_physical_removal_and_consistent_counts(self):
        for kind in ("entry", "post"):
            with self.subTest(kind=kind):
                result, sql = self.check_purge(kind, ["f|t", "t|f", "t|t"], expected_calls=3)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(f"FROM {kind}_comment WHERE id = 27", sql)
                self.assertIn(f"m.{kind}_comment_count", sql)
                self.assertIn("WHERE m.id = 5", sql)

    def test_retained_reply_and_inconsistent_counts_fail(self):
        for rows in (["f|t"] * 3, ["t|f"] * 3, [""] * 3):
            with self.subTest(rows=rows):
                result, _ = self.check_purge("entry", rows, expected_calls=3)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("was not purged with consistent counts", result.stderr)

    def test_sql_failure_cannot_count_as_a_removed_row(self):
        result, _ = self.check_purge("post", [], expected_calls=1, query_exit=2)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Could not check MBin post reply purge", result.stderr)

    def test_rejects_invalid_table_and_reply_id_before_querying(self):
        for kind in ("entry_comment", "bad-id"):
            with self.subTest(kind=kind):
                result, _ = self.check_purge(kind, [], expected_calls=0)
                self.assertNotEqual(result.returncode, 0)

    def test_reply_checks_precede_both_parent_deletes(self):
        scenarios = (
            ('DELETE "$BASE_URL/api/v1/statuses/$BE_REPLY_ID"',
             "poll_mbin_reply_purged post", 'mbin_json DELETE "/api/post/$MBIN_POST_ID"'),
            ('DELETE "$BASE_URL/api/v1/statuses/$BE_DISLIKE_REPLY_ID"',
             "poll_mbin_reply_purged entry", 'mbin_json DELETE "/api/entry/$MBIN_DISLIKE_ARTICLE_ID"'),
        )
        for reply_delete, check, parent_delete in scenarios:
            with self.subTest(check=check):
                self.assertLess(SOURCE.index(reply_delete), SOURCE.index(check))
                self.assertLess(SOURCE.index(check), SOURCE.index(parent_delete))


class MbinObserverTests(unittest.TestCase):
    def test_observer_uses_a_distinct_backend_and_keeps_its_subscription(self):
        ready = 'wait_http "$OBSERVER_URL/api/v1/instance"'
        join = 'http_form POST "$OBSERVER_URL/api/v1/groups/$BOB_GROUP_ID/join"'
        leave = 'http_form POST "$OBSERVER_URL/api/v1/groups/$BOB_GROUP_ID/leave"'
        self.assertIn('OBSERVER_URL="http://127.0.0.1:$B_PORT"', SOURCE)
        self.assertIn('BOB_TOKEN="$(be_token bob "$OBSERVER_URL")"', SOURCE)
        self.assertIn('follower.ap_id = :\'bob\' AND author.ap_id = :\'alice\'', SOURCE)
        self.assertLess(SOURCE.index(ready), SOURCE.index(join))
        self.assertLess(SOURCE.index(join), SOURCE.index('cache_observer_status "$BE_REPLY_AP_ID"'))
        self.assertLess(SOURCE.index('poll_mbin_relayed_delete "$BE_TO_MBIN_POST_AP_ID"'),
                        SOURCE.index(leave))
        self.assertNotIn('docker stop -t 15 "$BE_PREFIX-b"', SOURCE)

    def test_observer_caches_each_live_object_before_delete_and_checks_relay_afterward(self):
        for status in ("BE_REPLY", "BE_DISLIKE_REPLY", "BE_TO_MBIN_POST"):
            with self.subTest(status=status):
                cache = f'cache_observer_status "${status}_AP_ID"'
                delete = f'DELETE "$BASE_URL/api/v1/statuses/${status}_ID"'
                receipt = f'poll_mbin_relayed_delete "${status}_AP_ID"'
                self.assertLess(SOURCE.index(cache), SOURCE.index(delete))
                self.assertLess(SOURCE.index(delete), SOURCE.index(receipt))
        helper_start = SOURCE.index("poll_mbin_relayed_delete() {")
        helper_end = SOURCE.index("poll_mbin_visibility_deleted() {", helper_start)
        observer_check = SOURCE[helper_start:helper_end]
        self.assertNotIn("http_form", observer_check)
        self.assertNotIn("curl", observer_check)
        self.assertIn("completed|Tombstone", observer_check)


if __name__ == "__main__":
    unittest.main()

# end of qualification-mbin-origin.test.py
