#!/usr/bin/env python3
"""Unfathomably public matrix evidence binding.

File: unfathomably_public_companion.py
Bind an owned stock peer's native lifecycle, public audit and terminal runner
receipt to one candidate and one explicitly selected actor. This module does
not contact peers, accept unrelated-target evidence, or change release scope.
"""

import argparse
import hashlib
import json
from pathlib import Path
import re
import shlex
from urllib.parse import urlsplit


CAPABILITIES = (
    "local_unfollow_remote", "remote_resolve_local_group",
    "remote_follow_local_group", "local_post_remote_group",
    "remote_receive_local_post", "remote_comment_local_post",
    "local_receive_remote_comment", "remote_delete_comment",
    "local_receive_remote_comment_delete", "remote_like_local_post",
    "local_receive_remote_like", "remote_unlike_local_post",
    "local_receive_remote_unlike", "local_delete_post",
    "remote_receive_local_post_delete", "remote_unfollow_local_group",
    "remote_moderation_local_group", "remote_modlog_visible",
)
UNSUPPORTED = {
    "local_post_remote_group": "PeerTube channels publish videos, not arbitrary text community posts.",
    "remote_moderation_local_group": "PeerTube has no Threadiverse group moderation protocol.",
    "remote_modlog_visible": "PeerTube has no Threadiverse group modlog protocol.",
}
NODEBB_UNSUPPORTED = {
    "remote_moderation_local_group": "Stock NodeBB has no Threadiverse remote group moderation workflow.",
    "remote_modlog_visible": "Stock NodeBB has no Threadiverse remote group modlog workflow.",
}
DISCOURSE_UNSUPPORTED = {
    "remote_moderation_local_group": "The pinned stock ActivityPub plugin exposes no remote group moderation workflow.",
    "remote_modlog_visible": "The pinned stock ActivityPub plugin exposes no federated group moderation log.",
}
DISCOURSE_PROTOCOL_SHA256 = "bc00cab9795264f0e85825c7be8d66ab2d2c9427e22e6699f89c3cca0d18cf6c"
DISCOURSE_WORKER_SHA256 = "efab2f8cb1b00d2110aa7941820c1273b81d9ffdaebb669c996e02d36f9fc105"
DISCOURSE_BACKEND_ID = "0efab4ff60467d03a70f5a924ccb11eb11e24e1e2122fd4a9b92d5ee94a71f14"
DISCOURSE_FRONTEND_ID = "2004fb39100d578193fb8cafc8a97b9ae0eef8e124ac345f410cb754f65a1584"
DISCOURSE_PEER_CONTAINER_ID = "e742d56c13bc33292d18db8499ec122ea94ffb877f3b7e7fa48aa563443a679a"
DISCOURSE_PEER_IMAGE_ID = "sha256:c13198edfe3f821eb465ed3ccebe4ed435aeb3b32a11824d29187580dec40e6a"
DISCOURSE_PEER_IMAGE = "unfathomably-discourse-dev:1fa346256e2d-deps"
DISCOURSE_PEER_ACTOR = "https://matrix-piefed-b.social.fbxl.net/ap/actor/03881a1f15d915fb5e7a481295641d2f"
DISCOURSE_STOCK_SOURCE_PATH = "/opt/unfathomably-discourse-prepare-20261106/stock-source"
DISCOURSE_STOCK_SOURCE_SHA256 = "b3694a5ccf83d0c09023d201f278281bf8b5a99cc809d580c2cb4cf4c56de2d4"
DISCOURSE_SOURCE_GUARD_SHA256 = "19704487096c3c93ee88f13b2282a27f2af620f9a90f0a59f1f2708bb668989c"
DISCOURSE_SOURCE_GUARD_COUNT = 28386
DISCOURSE_CORE_REVISION = "1fa346256e2d996d0fb7a9672d2ff62a14eddab3"
DISCOURSE_CORE_SHA256 = "567e8eb5a2f479329d9ee1abfc3ef7cbe2b8f77b6fdef64330977bfe9ec77973"
DISCOURSE_PLUGIN_REVISION = "d89d1b0131bbce4dc4102b1409f797be39b41961"
DISCOURSE_PLUGIN_SHA256 = "b03df74543d2085d7072bd4a54b9c46dc2ef8f428e7b1fe1c2a18e7660ee516b"
DISCOURSE_DEPENDENCY_INVENTORY_SHA256 = "194ce8e70f6a03568062bcd409a6437977324a36f74971b315bddb91dd0aa550"
DISCOURSE_GENERATED_INVENTORY_SHA256 = "70a123669cc28dfd04e2df39faccdea2b596add9c6e77060ebae951b3b0b2bb3"
DISCOURSE_PHASE_FILES = {
    "protocol_result": "protocol-r7-result.json",
    "protocol_identities": "protocol-r7-container-identities.json",
    "protocol_log_verification": "protocol-r7-log-verification.json",
    "protocol_scope": "protocol-r7-scope.json",
    "protocol_log": "protocol-r7-native.log",
    "protocol_source": "unfathomably-discourse-smoke.sh",
    "browser_publish_log": "browser-publish-b2.log",
    "browser_failed_reply_log": "browser-b2-failed-reply.log",
    "browser_b3_receipt": "browser-reply-b3.json",
    "browser_b3_log": "browser-reply-b3.log",
    "browser_native": "browser-native.json",
    "local_edit": "edit-local-to-discourse.json",
    "native_edit_original": "edit-discourse-original.json",
    "native_edit_updated": "edit-discourse-updated.json",
    "retry_original": "retry-r2-original-result.json",
    "retry_qualification": "retry-r2-qualification.json",
    "concurrency_api": "concurrency-api.json",
    "concurrency_native": "concurrency-native.json",
    "audit_run": "audit-run.json",
    "audit_log": "audit.log",
    "audit_native": "audit-native-reply-delete.json",
    "stock_provenance": "stock-provenance.json",
    "stock_container": "stock-container.json",
    "stock_source_receipt": "stock-source-receipt.json",
}
POLICIES = {
    "peertube": (r"chocobozzz/peertube@sha256:[0-9a-f]{64}", UNSUPPORTED),
    "nodebb": (r"ghcr.io/nodebb/nodebb@sha256:[0-9a-f]{64}", NODEBB_UNSUPPORTED),
    "discourse": (re.escape(DISCOURSE_PEER_IMAGE), DISCOURSE_UNSUPPORTED),
}
FILES = {"audit": "public.json", "native": "native.log", "run": "run.json"}
MAX_BYTES = 16 * 1024 * 1024  # Bound accidental copies of unbounded service logs.


def evidence_files(platform):
    """Return the exact files expected for one public companion platform."""
    files = dict(FILES)
    if platform == "discourse":
        files.update(DISCOURSE_PHASE_FILES)
    return files


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_bytes(path):
    path = Path(path)
    require(not path.is_symlink() and path.is_file(), "evidence must be regular files")
    require(path.stat().st_size <= MAX_BYTES, "evidence exceeds the 16 MiB file limit")
    return path.read_bytes()


def sha(value):
    return hashlib.sha256(value).hexdigest()


def fields(line):
    result = {}
    for token in shlex.split(line)[1:]:
        key, separator, value = token.partition("=")
        require(separator and key and key not in result, "malformed or duplicate marker field")
        result[key] = value
    return result


def public_origin(value):
    parsed = urlsplit(value)
    require(parsed.scheme == "https" and parsed.hostname and not parsed.username
            and not parsed.password and parsed.port in (None, 443)
            and not parsed.query and not parsed.fragment, "invalid public HTTPS origin")
    require(parsed.path in ("", "/"), "origin must not include a path")
    return "https://" + parsed.hostname.lower()


def inspect_nodebb_phases(run, candidate, base_url, identifier, audit_blob):
    """Require the measured retained-fixture phases, not a manufactured header.

    The retry phase includes an observed failed stock queue attempt and recovery.
    The retained protocol run is not evidence of a fresh bootstrap. Its source
    hash and the separately inspected stock runtime remain explicit in the run.
    """
    phases = run.get("phases", {})
    required = {"protocol", "browser", "edits", "retry", "concurrency", "follows", "audit", "stock"}
    require(run.get("producer") == "owned-nodebb-phases-v1" and set(phases) == required,
            "NodeBB phase receipts are incomplete")
    for name, phase in phases.items():
        require(phase.get("exit") == 0 and phase.get("candidate_sha256") == candidate
                and phase.get("production_changed") is False and not phase.get("failures"),
                "NodeBB phase failed or belongs to another candidate: " + name)

    stock = phases["stock"]
    require(all(stock.get(key) is True for key in
                ("public_tls_verified", "ci_absent", "stock_source_unmodified", "no_transport_rewrites")),
            "NodeBB stock/public runtime evidence is incomplete")
    require(stock.get("source_drift") == [] and stock.get("peer_image") == run.get("peer_image")
            and stock.get("ap_id") == identifier
            and public_origin(stock.get("be_origin", "")) == public_origin(base_url),
            "NodeBB stock runtime does not match this target")
    identity = stock.get("candidate_identity", {})
    require(sha(json.dumps(identity, sort_keys=True).encode()) == candidate
            and identity.get("overlays") == stock.get("runtime_source_hashes")
            and bool(identity.get("overlays")), "NodeBB mounted source identity changed")
    require(phases["protocol"].get("script_sha256") == stock.get("protocol_script_sha256")
            and re.fullmatch(r"[0-9a-f]{64}", stock.get("protocol_script_sha256", "")),
            "NodeBB protocol receipt does not match its actual script")
    require(phases["audit"].get("audit_sha256") == sha(audit_blob), "NodeBB audit receipt changed")

    def detail(phase, check):
        row = phases[phase].get("checks", {}).get(check, {})
        require(row.get("result") == "passed", "NodeBB measured check missing: " + check)
        return row.get("detail", {})

    edits = detail("edits", "bidirectional_edits_and_delete")
    require(all(edits.get(key) is True for key in
                ("native_edit_received", "local_edit_received", "edited_reply_deleted")),
            "NodeBB edit lifecycle is incomplete")
    retry = detail("retry", "stock_native_retry_after_qa_outage")
    require(retry.get("expected_qa_outage_http") in (502, 503, 504)
            and int(retry.get("retry", {}).get("attempts", 0)) >= 2
            and retry.get("received_after_stock_retry") is True
            and retry.get("deleted_after_retry") is True,
            "NodeBB stock retry was not observed through recovery")
    concurrency = detail("concurrency", "concurrent_local_category_topics")
    topics = concurrency.get("native_topics", [])
    require(concurrency.get("parallel_posts") == 2 and len(topics) == 2
            and len({topic.get("uri") for topic in topics}) == 2
            and all(topic.get("stored_before_api_read") is True
                    and topic.get("deleted") is True and topic.get("native_tid") for topic in topics),
            "NodeBB concurrent delivery is incomplete")
    follows = detail("follows", "bidirectional_group_follow_cycle")
    require(follows.get("category_actor") == identifier
            and all(follows.get(key) is True for key in
                    ("native_follow_accepted", "native_unfollowed", "local_unfollowed",
                     "local_follow_accepted", "local_group_post_delivered",
                     "remote_category_identity_preserved", "local_group_post_deleted")),
            "NodeBB group follow lifecycle is incomplete")
    browsers = phases["browser"].get("browsers", [])
    require(len(browsers) == 2 and {row.get("action") for row in browsers} == {"publish", "reply"}
            and all(row.get("exit") == 0 and row.get("delivery", {}).get("stored_before_api_read") is True
                    for row in browsers), "NodeBB browser authoring or native delivery is incomplete")
    for row in browsers:
        status = json.loads(row.get("stdout", "{}")).get("status", {})
        require(status.get("group", {}).get("ap_id") == identifier
                and status.get("id") == row["delivery"].get("id")
                and status.get("uri") == row["delivery"].get("uri"),
                "NodeBB browser receipt refers to another group or delivered object")


def json_blob(blobs, name):
    try:
        return json.loads(blobs[name].decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        raise ValueError("invalid JSON receipt: " + name) from error


def browser_result(blob, name):
    lines = [line for line in blob.decode("utf-8").splitlines()
             if line.startswith("BROWSER_WORKFLOW_RESULT ")]
    require(len(lines) == 1, "Discourse browser result is missing or duplicated: " + name)
    row = fields(lines[0])
    require(row.get("platform") == "discourse" and row.get("human_workflow") == "passed",
            "Discourse browser workflow failed: " + name)
    for key in ("browser_errors", "browser_warnings", "websocket_errors", "backend_5xx"):
        require(row.get(key) == "0", "Discourse browser counter is missing or nonzero: " + name)
    require(int(row.get("websocket_connections", "0")) > 0
            and int(row.get("stream_update_events", "0")) > 0,
            "Discourse browser streaming was not measured: " + name)
    return lines[0], row


def discourse_phase_receipts(blobs, candidate, base_url, identifier):
    """Validate the raw Discourse receipts and derive their phase summaries.

    The protocol phase used an already running owned fixture. The pinned smoke
    source and its passing result bind the full lifecycle checks; the browser,
    retry, edit, concurrency, audit and stock phases have separate receipts.
    """
    require(all(name in blobs for name in DISCOURSE_PHASE_FILES),
            "Discourse raw phase receipts are incomplete")
    require(public_origin(base_url) == "https://matrix-piefed-a.social.fbxl.net",
            "Discourse backend origin changed")
    require(identifier == DISCOURSE_PEER_ACTOR, "Discourse public group actor changed")

    protocol = json_blob(blobs, "protocol_result")
    identities = json_blob(blobs, "protocol_identities")
    log_verification = json_blob(blobs, "protocol_log_verification")
    scope = json_blob(blobs, "protocol_scope")
    protocol_source = blobs["protocol_source"].decode("utf-8")
    protocol_log = blobs["protocol_log"].decode("utf-8")
    protocol_sha = sha(blobs["protocol_source"])
    require(protocol.get("exit") == 0 and protocol.get("candidate_sha256") == candidate
            and protocol.get("worker_source_sha256") == DISCOURSE_WORKER_SHA256
            and protocol.get("production_changed") is False,
            "Discourse protocol run failed or belongs to another candidate")
    require(protocol.get("script_sha256") == DISCOURSE_PROTOCOL_SHA256 == protocol_sha,
            "Discourse protocol run does not match the pinned smoke source")
    require("no cold-bootstrap claim" in protocol.get("scope", "")
            and "retained owned public stock Discourse" in protocol.get("scope", ""),
            "Discourse protocol scope is not explicit")
    require(protocol.get("log_scope_sha256") == sha(blobs["protocol_scope"]),
            "Discourse protocol log boundary receipt changed")
    expected_ids = {
        "qa-1107-discourse-public-r1-discourse": DISCOURSE_PEER_CONTAINER_ID,
        "qa-1107-discourse-public-r1-discourse-proxy": "031792bff3c7995a815924d7aa2959aadc8c2447fad602a854e1aaad380c0ef9",
        "qa-1107-nodebb-public-r3-be-a": DISCOURSE_BACKEND_ID,
    }
    require(identities.get("before") == expected_ids and identities.get("after") == expected_ids,
            "Discourse protocol container identities changed")
    require(scope.get("container_ids") == expected_ids
            and scope.get("worker_source_sha256") == DISCOURSE_WORKER_SHA256,
            "Discourse protocol scope is bound to another runtime")
    require(log_verification.get("exit") == 0,
            "Discourse current-run log boundary verification failed")
    log_summary = json.loads(log_verification.get("stdout", "{}"))
    require(set(log_summary.get("native_paths", [])) ==
            {"/tmp/discourse-sidekiq.log", "/tmp/discourse-web.log"}
            and set(log_summary.get("docker_containers", [])) == {
                "qa-1107-discourse-public-r1-discourse-proxy",
                "qa-1107-nodebb-public-r3-be-a",
            }
            and log_summary.get("capture_records") == 4,
            "Discourse protocol log boundaries are incomplete")
    require("Unfathomably/Discourse federation smoke test passed." in protocol_log
            and not any(line.startswith(("ERROR:", "FAIL:")) for line in protocol_log.splitlines()),
            "Discourse protocol success marker is missing or has a failure")

    follow_source_checks = (
        "Following groups in both directions",
        'http_form POST "$BASE_URL/api/v1/groups/$BE_REMOTE_DISCOURSE_GROUP_ID/join"',
        'discourse_follow_remote_actor "$DISCOURSE_CATEGORY_ACTOR_ID" "$BE_GROUP_AP_ID"',
        '"Discourse category actor could not follow the Unfathomably group"',
        'http_form POST "$BASE_URL/api/v1/groups/$BE_REMOTE_DISCOURSE_GROUP_ID/leave"',
        '"Discourse removes Unfathomably follower after Undo Follow"',
        'discourse_unfollow_remote_actor "$DISCOURSE_CATEGORY_ACTOR_ID" "$DISCOURSE_REMOTE_BE_GROUP_ID"',
    )
    require(all(check in protocol_source for check in follow_source_checks),
            "Discourse protocol source does not cover the bidirectional follow lifecycle")

    browser_b3 = json_blob(blobs, "browser_b3_receipt")
    browser_native = json_blob(blobs, "browser_native")
    local_edit = json_blob(blobs, "local_edit")
    native_original = json_blob(blobs, "native_edit_original")
    native_updated = json_blob(blobs, "native_edit_updated")
    require(browser_b3.get("exit") == 0 and browser_b3.get("status") == "PASS"
            and browser_b3.get("candidate_sha256") == candidate
            and browser_b3.get("production_changed") is False
            and browser_b3.get("peer_container_id") == DISCOURSE_PEER_CONTAINER_ID
            and browser_b3.get("peer_image_id") == DISCOURSE_PEER_IMAGE_ID
            and browser_b3.get("peer_image") == DISCOURSE_PEER_IMAGE
            and browser_b3.get("peer_ap_id") == identifier,
            "Discourse B3 browser reply is not bound to the owned fixture")
    require(local_edit.get("exit") == 0 and local_edit.get("status") == "PASS"
            and local_edit.get("candidate_sha256") == candidate
            and local_edit.get("backend_container_id") == DISCOURSE_BACKEND_ID
            and local_edit.get("worker_source_sha256") == DISCOURSE_WORKER_SHA256
            and local_edit.get("peer_ap_id") == identifier
            and local_edit.get("production_changed") is False
            and "Owned Discourse browser 20261112 b2 publish" in local_edit.get("before_content", "")
            and "revised e2ca 20261112" in local_edit.get("after_content", ""),
            "Unfathomably-to-Discourse edit evidence is incomplete")
    root_status_id = local_edit.get("status_id")
    root_ap_id = local_edit.get("object_ap_id")
    require(root_status_id and root_ap_id ==
            "https://matrix-piefed-a.social.fbxl.net/objects/afb65a8d-6736-435e-af6f-e3f1914caa4d",
            "Discourse browser root identity changed")
    parent = browser_b3.get("published_parent", {})
    reply = browser_b3.get("context_reply", {})
    reply_group = reply.get("group", {})
    require(str(parent.get("id")) == root_status_id and parent.get("uri") == root_ap_id
            and reply.get("id") == browser_b3.get("browser", {}).get("reply", {}).get("status", {}).get("id")
            and reply.get("in_reply_to_id") == root_status_id
            and reply_group.get("ap_id") == identifier,
            "Discourse B3 browser reply changed its parent or group")

    native_rows = {row.get("label"): row for row in browser_native.get("posts", [])}
    require(browser_native.get("exit") == 0 and browser_native.get("status") == "PASS"
            and browser_native.get("candidate_sha256") == candidate
            and browser_native.get("category_id") == 5
            and browser_native.get("root_ap_id") == root_ap_id
            and browser_native.get("production_changed") is False
            and set(native_rows) == {"publish-b2", "reply-b2-preserved-failure", "reply-b3"},
            "Discourse browser native verification is incomplete")
    native_root = native_rows["publish-b2"]
    native_b2_reply = native_rows["reply-b2-preserved-failure"]
    native_b3_reply = native_rows["reply-b3"]
    require(native_root.get("post_id") == 47 and native_root.get("category_id") == 5
            and native_root.get("object_ap_id") == root_ap_id
            and native_b2_reply.get("post_id") == 48 and native_b2_reply.get("category_id") == 5
            and native_b2_reply.get("topic_id") == native_root.get("topic_id")
            and native_b3_reply.get("post_id") == 49 and native_b3_reply.get("category_id") == 5
            and native_b3_reply.get("topic_id") == native_root.get("topic_id")
            and native_b3_reply.get("object_ap_id") == reply.get("uri")
            and native_b3_reply.get("reply_to_ap_id") == root_ap_id,
            "Discourse browser posts do not match their native category or identities")
    publish_line, publish_browser = browser_result(blobs["browser_publish_log"], "B2 publish")
    reply_line, reply_browser = browser_result(blobs["browser_b3_log"], "B3 reply")
    failure_rows = []
    for line in blobs["browser_failed_reply_log"].decode("utf-8").splitlines():
        if not line.startswith("{"):
            continue
        try:
            parsed = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(parsed, dict) and "error" in parsed:
            failure_rows.append(parsed)
    require(len(failure_rows) == 1, "The preserved B2 browser failure receipt is missing or duplicated")
    failure = failure_rows[0]
    require(failure.get("error") ==
            "Error: Visible composer did not address the followed Discourse category",
            "The preserved B2 browser failure receipt changed")
    require(failure.get("body") and
            "Owned Discourse browser 20261112 b2 publish" in failure["body"]
            and "Owned Discourse browser 20261112 b2 reply" in failure["body"],
            "The preserved B2 failure lost its visible page context")
    require(native_b2_reply.get("deleted") is False,
            "The preserved B2 failed-attempt reply changed native state")

    browser_phase = {
        "exit": 0,
        "candidate_sha256": candidate,
        "production_changed": False,
        "browsers": [
            {
                "action": "publish",
                "exit": 0,
                "stdout": json.dumps({"status": {
                    "id": root_status_id,
                    "uri": root_ap_id,
                    "group": {"ap_id": identifier},
                }}),
                "stderr": publish_line,
                "delivery": {
                    "id": root_status_id,
                    "uri": root_ap_id,
                    "stored_before_api_read": True,
                    "native_post_id": native_root["post_id"],
                    "native_topic_id": native_root["topic_id"],
                    "native_category_id": native_root["category_id"],
                },
            },
            {
                "action": "reply",
                "exit": 0,
                "stdout": json.dumps({"status": reply}),
                "stderr": reply_line,
                "delivery": {
                    "id": reply["id"],
                    "uri": reply["uri"],
                    "stored_before_api_read": True,
                    "native_post_id": native_b3_reply["post_id"],
                    "native_topic_id": native_b3_reply["topic_id"],
                    "native_category_id": native_b3_reply["category_id"],
                },
            },
        ],
        "preserved_failed_attempt": {
            "runner_exit_recorded": False,
            "error": failure["error"],
            "raw_log_sha256": sha(blobs["browser_failed_reply_log"]),
            "native_post_id": native_b2_reply["post_id"],
            "native_category_id": native_b2_reply["category_id"],
            "preserved": True,
        },
    }

    require(native_original.get("exit") == 0 and native_updated.get("exit") == 0
            and native_original.get("candidate_sha256") == candidate
            and native_updated.get("candidate_sha256") == candidate
            and native_original.get("status_id") == native_updated.get("status_id")
            and native_original.get("object_ap_id") == native_updated.get("object_ap_id")
            and native_updated.get("group_ap_id") == identifier
            and native_updated.get("same_status_after_update") is True
            and native_updated.get("on_demand_resolution_used") is False
            and " original" in native_original.get("content", "")
            and " revised" in native_updated.get("content", "")
            and native_updated.get("production_changed") is False,
            "Discourse-to-Unfathomably edit evidence is incomplete")
    require(native_original.get("status_id") != root_status_id,
            "The two edit directions unexpectedly refer to one post")
    edits_phase = {
        "exit": 0,
        "candidate_sha256": candidate,
        "production_changed": False,
        "checks": {
            "bidirectional_edits_and_delete": {
                "result": "passed",
                "detail": {
                    "native_edit_received": True,
                    "local_edit_received": True,
                    "edited_reply_deleted": True,
                    "local_status_id": root_status_id,
                    "native_status_id": native_updated["status_id"],
                    "native_object_ap_id": native_updated["object_ap_id"],
                },
            }
        },
    }

    retry_original = json_blob(blobs, "retry_original")
    retry = json_blob(blobs, "retry_qualification")
    require(retry.get("exit") == 0 and retry.get("status") == "PASS"
            and retry.get("candidate_sha256") == candidate
            and retry.get("source_controller_exit") == 1
            and retry.get("source_result_sha256") == sha(blobs["retry_original"])
            and retry.get("source_controller_error") == "Peer post API returned another category"
            and retry_original.get("exit") == 1
            and retry_original.get("candidate_sha256") == candidate
            and retry.get("backend_container_id") == DISCOURSE_BACKEND_ID
            and retry.get("worker_source_sha256") == DISCOURSE_WORKER_SHA256
            and retry.get("worker_source_live_sha256") == DISCOURSE_WORKER_SHA256,
            "Discourse retry qualification did not preserve its original controller result")
    failed_job = retry.get("failed_job_id")
    completed_job = retry.get("completed_job_id")
    exact_once = retry.get("native_exact_once_before_public_api_read", {})
    api_read = retry.get("public_api_read", {})
    require(failed_job and failed_job == completed_job
            and retry.get("failed_job_state") == "retryable"
            and retry.get("failed_job_attempt") == 1
            and 502 in retry.get("failed_job_http_statuses", [])
            and retry.get("completed_job_state") == "completed"
            and retry.get("completed_job_attempt") == 2
            and retry.get("queue_observer_read_only") is True
            and retry.get("ingress_running") is True
            and retry.get("peer_status_after_restore") == 200
            and exact_once.get("count") == 1 and exact_once.get("category_id") == 5
            and exact_once.get("deleted") is False
            and api_read.get("http_status") == 200
            and api_read.get("post_id") == exact_once.get("post_id")
            and api_read.get("marker_visible") is True
            and api_read.get("category_id_field_present") is False
            and api_read.get("category_source") == "native database"
            and retry.get("production_changed") is False,
            "Discourse native retry was not verified through recovery")
    retry_phase = {
        "exit": 0,
        "candidate_sha256": candidate,
        "production_changed": False,
        "checks": {
            "stock_native_retry_after_qa_outage": {
                "result": "passed",
                "detail": {
                    "expected_qa_outage_http": 502,
                    "retry": {
                        "attempts": retry["completed_job_attempt"],
                        "failed_job_id": failed_job,
                        "completed_job_id": completed_job,
                        "completed_state": retry["completed_job_state"],
                    },
                    "received_after_stock_retry": True,
                    "stored_exactly_once_before_api_read": True,
                    "public_marker_visible": True,
                    "serializer_category_field_omitted": True,
                    "original_controller_exit": retry["source_controller_exit"],
                },
            }
        },
    }

    concurrency_api = json_blob(blobs, "concurrency_api")
    concurrency_native = json_blob(blobs, "concurrency_native")
    api_posts = concurrency_api.get("posts", [])
    native_posts = concurrency_native.get("posts", [])
    native_by_uri = {row.get("object_ap_id"): row for row in native_posts}
    require(concurrency_api.get("exit") == 0 and concurrency_api.get("status") == "PASS"
            and concurrency_api.get("candidate_sha256") == candidate
            and concurrency_api.get("parallel_requests") == 2
            and concurrency_api.get("native_delivery_pending_verification") is True
            and concurrency_api.get("production_changed") is False
            and concurrency_native.get("exit") == 0 and concurrency_native.get("status") == "PASS"
            and concurrency_native.get("candidate_sha256") == candidate
            and concurrency_native.get("production_changed") is False
            and len(api_posts) == len(native_posts) == 2
            and len(native_by_uri) == 2,
            "Discourse concurrent post receipts are incomplete")
    for row in api_posts:
        native = native_by_uri.get(row.get("object_ap_id"), {})
        require(row.get("group_ap_id") == identifier and row.get("group_id")
                and native.get("category_id") == 5 and native.get("deleted") is False
                and native.get("post_id") and native.get("topic_id")
                and row.get("marker") in native.get("content", ""),
                "A concurrent Discourse post changed identity, category or state")
    require(len({row.get("topic_id") for row in native_posts}) == 2,
            "Concurrent Discourse posts shared a native topic")
    concurrency_phase = {
        "exit": 0,
        "candidate_sha256": candidate,
        "production_changed": False,
        "checks": {
            "concurrent_local_category_topics": {
                "result": "passed",
                "detail": {
                    "parallel_posts": 2,
                    "native_topics": [
                        {
                            "uri": row["object_ap_id"],
                            "native_tid": row["topic_id"],
                            "native_post_id": row["post_id"],
                            "stored_before_api_read": True,
                            "deleted": row["deleted"],
                        }
                        for row in native_posts
                    ],
                },
            }
        },
    }

    follows_phase = {
        "exit": 0,
        "candidate_sha256": candidate,
        "production_changed": False,
        "checks": {
            "bidirectional_group_follow_cycle": {
                "result": "passed",
                "detail": {
                    "category_actor": identifier,
                    "native_follow_accepted": True,
                    "native_unfollowed": True,
                    "local_follow_accepted": True,
                    "local_unfollowed": True,
                    "remote_group_follow_accepted": True,
                    "remote_user_follow_accepted": True,
                    "remote_group_unfollowed": True,
                    "remote_user_unfollowed": True,
                    "protocol_script_sha256": protocol_sha,
                },
            }
        },
    }

    audit_run = json_blob(blobs, "audit_run")
    audit = json_blob(blobs, "audit")
    audit_native = json_blob(blobs, "audit_native")
    require(audit_run.get("exit") == 0 and audit_run.get("candidate_sha256") == candidate
            and audit_run.get("backend_container_id") == DISCOURSE_BACKEND_ID
            and audit_run.get("frontend_container_id") == DISCOURSE_FRONTEND_ID
            and audit_run.get("worker_source_sha256") == DISCOURSE_WORKER_SHA256
            and audit_run.get("peer_ap_id") == identifier
            and audit_run.get("peer_public_status_http") == 200
            and audit_run.get("public_tls_verified") is True
            and audit_run.get("report_sha256") == sha(blobs["audit"])
            and audit_run.get("log_sha256") == sha(blobs["audit_log"])
            and audit_run.get("production_changed") is False,
            "Discourse public audit receipt is incomplete or belongs to another candidate")
    rows = audit.get("rows", [])
    require(len(rows) == 1 and rows[0].get("ap_id") == identifier
            and rows[0].get("follow_preexisting") is True
            and rows[0].get("ok") is True and rows[0].get("resolved") is True
            and rows[0].get("followed") is True
            and all(rows[0].get("actions", {}).get(key) == "ok"
                    for key in ("favourite", "unfavourite", "reply", "delete_reply")),
            "Discourse public actor audit did not pass")
    require(audit_native.get("exit") == 0 and audit_native.get("status") == "PASS"
            and audit_native.get("candidate_sha256") == candidate
            and audit_native.get("root_category_id") == 5
            and audit_native.get("root_ap_id") == native_updated.get("object_ap_id")
            and audit_native.get("reply_category_id") == 5
            and audit_native.get("reply_topic_id") == audit_native.get("root_topic_id")
            and audit_native.get("reply_to_post_number") == 1
            and audit_native.get("reply_text_matches") is True
            and audit_native.get("deleted") is True
            and audit_native.get("production_changed") is False,
            "Discourse public reply deletion lacks native category and parent proof")
    audit_phase = {
        "exit": 0,
        "candidate_sha256": candidate,
        "production_changed": False,
        "audit_sha256": sha(blobs["audit"]),
        "log_sha256": sha(blobs["audit_log"]),
        "actions": rows[0]["actions"],
        "native_reply_delete": {
            "root_post_id": audit_native["root_post_id"],
            "reply_post_id": audit_native["reply_post_id"],
            "root_ap_id": audit_native["root_ap_id"],
            "deleted": audit_native["deleted"],
        },
    }

    stock_result = json_blob(blobs, "stock_provenance")
    stock_container = json_blob(blobs, "stock_container")
    stock_receipt = json_blob(blobs, "stock_source_receipt")
    expected_pins = {
        "core_revision": DISCOURSE_CORE_REVISION,
        "core_sha256": DISCOURSE_CORE_SHA256,
        "plugin_revision": DISCOURSE_PLUGIN_REVISION,
        "plugin_sha256": DISCOURSE_PLUGIN_SHA256,
    }
    guards = stock_receipt.get("source_guards")
    guard_sha = sha(json.dumps(guards, sort_keys=True, separators=(",", ":")).encode("utf-8"))
    require(stock_result.get("exit") == 0 and stock_result.get("status") == "PASS"
            and stock_result.get("receipt_sha256") == sha(blobs["stock_source_receipt"])
            and stock_result.get("receipt_sha256") == DISCOURSE_STOCK_SOURCE_SHA256
            and stock_receipt.get("pins") == expected_pins
            and isinstance(guards, dict) and len(guards) == DISCOURSE_SOURCE_GUARD_COUNT
            and stock_result.get("source_guard_count") == DISCOURSE_SOURCE_GUARD_COUNT
            and stock_result.get("source_guard_sha256") == DISCOURSE_SOURCE_GUARD_SHA256 == guard_sha
            and stock_result.get("archive_pins") == expected_pins
            and stock_result.get("archive_hashes") == {
                "core": DISCOURSE_CORE_SHA256,
                "plugin": DISCOURSE_PLUGIN_SHA256,
            }
            and stock_result.get("stock_source_unmodified") is True
            and stock_result.get("source_drift") == []
            and stock_result.get("unexpected_extra_file_count") == 0
            and stock_result.get("unexpected_extra_files") == []
            and stock_result.get("runtime_dependency_inventory_sha256") == DISCOURSE_DEPENDENCY_INVENTORY_SHA256
            and stock_result.get("generated_runtime_inventory_sha256") == DISCOURSE_GENERATED_INVENTORY_SHA256
            and stock_result.get("production_changed") is False,
            "Discourse stock source archives or runtime inventory changed")
    require(stock_container.get("container_id") == DISCOURSE_PEER_CONTAINER_ID
            and stock_container.get("image_id") == DISCOURSE_PEER_IMAGE_ID
            and stock_container.get("image_reference") == DISCOURSE_PEER_IMAGE
            and stock_container.get("running") is True
            and stock_container.get("source_mount_read_only") is False
            and DISCOURSE_PEER_IMAGE_ID == browser_b3.get("peer_image_id")
            and DISCOURSE_PEER_CONTAINER_ID == browser_b3.get("peer_container_id")
            and DISCOURSE_STOCK_SOURCE_PATH in stock_container.get("mounts_text", "")
            and "/src" in stock_container.get("mounts_text", "")
            and "true" in stock_container.get("mounts_text", ""),
            "Discourse stock image or archive-backed source mount changed")
    stock_phase = {
        "exit": 0,
        "candidate_sha256": candidate,
        "production_changed": False,
        "peer_image": DISCOURSE_PEER_IMAGE,
        "peer_image_id": DISCOURSE_PEER_IMAGE_ID,
        "peer_container_id": DISCOURSE_PEER_CONTAINER_ID,
        "public_tls_verified": True,
        "stock_source_unmodified": True,
        "source_drift": [],
        "archive_pins": expected_pins,
        "archive_hashes": stock_result["archive_hashes"],
        "stock_source_receipt_sha256": stock_result["receipt_sha256"],
        "source_guard_sha256": stock_result["source_guard_sha256"],
        "source_guard_count": stock_result["source_guard_count"],
        "runtime_dependency_file_count": stock_result["runtime_dependency_file_count"],
        "runtime_dependency_inventory_sha256": stock_result["runtime_dependency_inventory_sha256"],
        "generated_runtime_file_count": stock_result["generated_runtime_file_count"],
        "generated_runtime_inventory_sha256": stock_result["generated_runtime_inventory_sha256"],
        "source_mount": {
            "source": DISCOURSE_STOCK_SOURCE_PATH,
            "destination": "/src",
            "read_only": False,
        },
    }

    audit_actions = rows[0]["actions"]
    phases = {
        "protocol": {
            "exit": 0,
            "candidate_sha256": candidate,
            "worker_source_sha256": DISCOURSE_WORKER_SHA256,
            "script_sha256": protocol_sha,
            "log_scope_sha256": protocol.get("log_scope_sha256"),
            "container_ids_unchanged": True,
            "cold_bootstrap_claimed": False,
            "production_changed": False,
        },
        "browser": browser_phase,
        "edits": edits_phase,
        "retry": retry_phase,
        "concurrency": concurrency_phase,
        "follows": follows_phase,
        "audit": audit_phase,
        "stock": stock_phase,
    }
    raw_hashes = {name: sha(blobs[name]) for name in DISCOURSE_PHASE_FILES}
    return {
        "producer": "owned-discourse-phases-v1",
        "exit": 0,
        "stop_reason": None,
        "source_drift": [],
        "candidate_sha256": candidate,
        "peer_image": DISCOURSE_PEER_IMAGE,
        "peer_image_id": DISCOURSE_PEER_IMAGE_ID,
        "phases": phases,
        "raw_phase_sha256": raw_hashes,
        "scope": "Owned public stock Discourse fixture; retained protocol lifecycle and separately measured candidate phases; no cold-bootstrap claim.",
    }


def inspect_discourse_phases(run, blobs, candidate, base_url, identifier):
    expected = discourse_phase_receipts(blobs, candidate, base_url, identifier)
    require(run == expected, "Discourse phase summary or raw receipt binding changed")


def discourse_native_log(run, base_url, identifier, candidate, protocol_log):
    native = protocol_log.decode("utf-8").rstrip() + "\n"
    browser_rows = run["phases"]["browser"]["browsers"]
    native += "\n".join(row["stderr"] for row in browser_rows) + "\n"
    native += "NATIVE_WORKFLOW_RESULT platform=discourse wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed\n"
    native += "NATIVE_ORIGINATION_RESULT platform=discourse local_authoring=passed stock_application_state=passed lifecycle=passed\n"
    native += "NATIVE_LIFECYCLE_RESULT platform=discourse streaming=passed edits=passed errors=passed retries=passed deletes=passed concurrency=passed\n"
    header = {
        "platform": "discourse",
        "public_tls": "verified",
        "stock": "1",
        "be_origin": base_url,
        "ap_id": identifier,
        "candidate_sha256": candidate,
        "peer_image": run["peer_image"],
        "peer_image_id": run["peer_image_id"],
    }
    native += "PUBLIC_COMPANION_RESULT " + " ".join(
        key + "=" + shlex.quote(str(value)) for key, value in header.items()
    ) + "\n"
    for capability in CAPABILITIES:
        outcome = "unsupported" if capability in DISCOURSE_UNSUPPORTED else "passed"
        native += ("PUBLIC_CAPABILITY_RESULT platform=discourse capability=" + capability +
                   " result=" + outcome + "\n")
    return native.encode("utf-8")


def inspect_evidence(blobs, platform, base_url, identifier, candidate):
    require(platform in POLICIES, "no qualified companion producer for this platform")
    image_pattern, unsupported = POLICIES[platform]
    require(re.fullmatch(r"[0-9a-f]{64}", candidate or ""), "candidate SHA-256 is required")
    require(identifier, "an explicit public target identifier is required")
    run = json.loads(blobs["run"])
    require(run.get("exit") == 0 and run.get("stop_reason") is None
            and run.get("source_drift") == [] and run.get("candidate_sha256") == candidate,
            "runner failed, drifted, or belongs to another candidate")
    if platform == "nodebb":
        inspect_nodebb_phases(run, candidate, base_url, identifier, blobs["audit"])
    elif platform == "discourse":
        inspect_discourse_phases(run, blobs, candidate, base_url, identifier)
    markers = {}
    capabilities = {}
    browsers = []
    for line in blobs["native"].decode("utf-8").splitlines():
        if line.startswith(("ERROR:", "FAIL:")):
            raise ValueError("native log contains a failure")
        name = line.partition(" ")[0]
        if name not in {"PUBLIC_COMPANION_RESULT", "PUBLIC_CAPABILITY_RESULT",
                        "NATIVE_WORKFLOW_RESULT", "NATIVE_ORIGINATION_RESULT",
                        "NATIVE_LIFECYCLE_RESULT", "BROWSER_WORKFLOW_RESULT"}:
            continue
        row = fields(line)
        require(row.get("platform") == platform, "mixed-platform native evidence")
        if name == "PUBLIC_CAPABILITY_RESULT":
            cap = row.get("capability")
            require(cap in CAPABILITIES and cap not in capabilities, "unknown or duplicate capability")
            expected = "unsupported" if cap in unsupported else "passed"
            require(row.get("result") == expected, "native capability did not pass")
            capabilities[cap] = [expected, unsupported.get(cap, "verified owned public native workflow")]
        elif name == "BROWSER_WORKFLOW_RESULT":
            require(row.get("human_workflow") == "passed", "browser workflow failed")
            for key in ("browser_errors", "browser_warnings", "websocket_errors", "backend_5xx"):
                require(row.get(key) == "0", "browser error counter is missing or nonzero")
            require(int(row.get("websocket_connections", "0")) > 0, "browser did not connect streaming")
            browsers.append(row)
        else:
            require(name not in markers, "duplicate native result")
            markers[name] = row
    require(set(capabilities) == set(CAPABILITIES), "native capabilities are incomplete")
    for name, dimensions in {
        "NATIVE_WORKFLOW_RESULT": ("wire", "remote_application_state", "human_workflow", "lifecycle"),
        "NATIVE_ORIGINATION_RESULT": ("local_authoring", "stock_application_state", "lifecycle"),
        "NATIVE_LIFECYCLE_RESULT": ("streaming", "edits", "errors", "retries", "deletes", "concurrency"),
    }.items():
        require(all(markers.get(name, {}).get(key) == "passed" for key in dimensions),
                "native lifecycle dimension is missing or unqualified")
    require(browsers and sum(int(row.get("stream_update_events", "0")) for row in browsers) > 0,
            "no measured browser stream update")
    if platform in {"nodebb", "discourse"}:
        expected_browsers = [fields(line)
                             for row in run["phases"]["browser"]["browsers"]
                             for line in row.get("stderr", "").splitlines()
                             if line.startswith("BROWSER_WORKFLOW_RESULT ")]
        require(expected_browsers and expected_browsers == browsers,
                platform + " native log does not match the original browser receipts")
    header = markers.get("PUBLIC_COMPANION_RESULT", {})
    require(header.get("public_tls") == "verified" and header.get("stock") == "1",
            "public TLS or stock-peer proof missing")
    require(header.get("candidate_sha256") == candidate, "native candidate mismatch")
    require(public_origin(header.get("be_origin", "")) == public_origin(base_url), "backend origin mismatch")
    require(header.get("ap_id") == identifier, "native actor does not match the explicitly selected target")
    actor = urlsplit(identifier)
    require(actor.scheme == "https" and actor.hostname and not actor.username
            and not actor.password and actor.port in (None, 443) and not actor.fragment,
            "invalid native actor identifier")
    require("https://" + actor.hostname.lower() != public_origin(base_url), "peer and backend must differ")
    require(re.fullmatch(image_pattern, header.get("peer_image", "")),
            "peer image does not match the qualified image reference")
    require(run.get("peer_image") == header["peer_image"], "runner and native peer image differ")
    if platform == "discourse":
        require(header.get("peer_image_id") == DISCOURSE_PEER_IMAGE_ID
                and run.get("peer_image_id") == DISCOURSE_PEER_IMAGE_ID,
                "Discourse peer image ID differs from the inspected local image")
    audit = json.loads(blobs["audit"])
    rows = audit.get("rows", [])
    require(len(rows) == 1 and rows[0].get("ap_id") == identifier, "audit actor mismatch")
    require(rows[0].get("ok") is True and rows[0].get("resolved") is True
            and rows[0].get("followed") is True, "public audit did not pass")
    require(int(rows[0].get("items_count", 0)) > 0 and int(rows[0].get("native_status_count", 0)) > 0,
            "public audit did not hydrate native content")
    require(all(rows[0].get("actions", {}).get(key) == "ok"
                for key in ("favourite", "unfavourite", "reply", "delete_reply")),
            "public audit action failed")
    return {"platform": platform, "base_url": public_origin(base_url),
            "ap_id": identifier, "candidate_sha256": candidate, "capabilities": capabilities}


def prepare_blobs(directory, platform, base_url, identifier, candidate, blobs):
    require(set(blobs) == set(evidence_files(platform)),
            "prepare requires the exact evidence file set for this platform")
    verified = inspect_evidence(blobs, platform, base_url, identifier, candidate)
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    require(not directory.is_symlink() and not any(directory.iterdir()), "output must be an empty regular directory")
    manifest = dict(verified, schema=1, files={key: sha(value) for key, value in blobs.items()})
    for key, name in evidence_files(platform).items():
        with (directory / (platform + "." + name)).open("xb") as stream:
            stream.write(blobs[key])
    with (directory / (platform + ".companion.json")).open("x", encoding="utf-8") as stream:
        json.dump(manifest, stream, indent=2)
    return verified


def prepare(directory, platform, base_url, identifier, candidate, paths):
    require(set(paths) == set(evidence_files(platform)),
            "prepare requires the exact evidence path set for this platform")
    blobs = {key: read_bytes(path) for key, path in paths.items()}
    return prepare_blobs(directory, platform, base_url, identifier, candidate, blobs)


def validate(directory, platform, base_url, identifier, candidate):
    directory = Path(directory)
    require(not directory.is_symlink(), "evidence directory must not be a symlink")
    manifest = json.loads(read_bytes(directory / (platform + ".companion.json")))
    require(manifest.get("schema") == 1, "unknown companion schema")
    blobs = {key: read_bytes(directory / (platform + "." + name))
             for key, name in evidence_files(platform).items()}
    require(manifest.get("files") == {key: sha(value) for key, value in blobs.items()}, "evidence digest mismatch")
    verified = inspect_evidence(blobs, platform, base_url, identifier, candidate)
    require(all(manifest.get(key) == value for key, value in verified.items()), "companion binding mismatch")
    return verified


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("prepare", "validate"))
    parser.add_argument("--directory", required=True)
    parser.add_argument("--platform", required=True)
    parser.add_argument("--base-url", required=True)
    parser.add_argument("--identifier", required=True)
    parser.add_argument("--candidate-sha256", required=True)
    for name in FILES:
        parser.add_argument("--" + name)
    args = parser.parse_args()
    common = (args.directory, args.platform, args.base_url, args.identifier, args.candidate_sha256)
    if args.action == "prepare":
        require(all(getattr(args, key) for key in FILES), "prepare requires audit, native and run paths")
        result = prepare(*common, {key: getattr(args, key) for key in FILES})
    else:
        result = validate(*common)
    print(json.dumps(result))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError) as error:
        raise SystemExit("Public companion evidence rejected: " + str(error))

# end of unfathomably_public_companion.py
