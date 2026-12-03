<!--
Project: Unfathomably federation qualification
File: FEDERATION_MBIN_STOCK_FINDINGS.md
Purpose: Preserve the MBin stock-behavior qualification boundary.
Responsibilities: Separate peer defects, harness mistakes and unresolved signals.
This file does not contain credentials or claim a complete passing MBin lane.
-->

# MBin stock-behavior findings, 2026-11-06

## Fixture integrity

The MBin lane remains open. The complete R1 run failed; subsequent diagnostic
continuations do not replace that result or count as a passing matrix entry.

The official base is pinned to
`ghcr.io/mbinorg/mbin@sha256:52d3f0ec16f631352d681c457705e7a78c447097da1357fd921b1cc8b3cbdcfc`,
upstream revision `9597a5d3685e0e79e538a61fb0b69816da9c852a`.

The old fixture repaired nine peer persistence, deletion, entity and
notification paths. Those repairs have been removed. The new
`http-ap-v15-stock-federation` fixture retains explicit HTTP transport and API
setup adapters, so it must not be described as a wholly unmodified image.
All nine restored files were hash-compared with the official image, including
inside the running R2 peer; they match byte-for-byte.

## Confirmed failure

An Unfathomably reply Delete reached MBin's `DeleteMessage` handler, but the
reply remained visible. The worker raised `ORMInvalidArgumentException` for
the `Activity#objectPostComment` relationship. The relevant upstream path is
[DeleteHandler](https://github.com/MbinOrg/mbin/blob/9597a5d3685e0e79e538a61fb0b69816da9c852a/src/MessageHandler/ActivityPub/Inbox/DeleteHandler.php).

A native MBin control created a local comment with HTTP 201, deleted it with
HTTP 204, and found no remaining row. This distinguishes the received Delete
path from native deletion; it is not a stock-to-stock federation control.
Do not restore foreign code patches or declare this capability supported.
Equivalent wire representations and an independent peer control remain useful
before treating every possible compatibility adaptation as exhausted.

## Other observed coverage

The retained-fixture continuation completed reverse-direction posts, replies,
reactions, article-comment vote checks, and post deletion assertions. Both
unfollow checks were completed, including a final native unsubscribe returning
HTTP 200 and `isUserSubscribed: false`.

The end-of-run scan is not clean. MBin logs missing deleted entry/comment
notification targets as critical and removes those tasks after zero retries.
These terminal notification races are separate from the retrying received
comment Delete failure. The scoped BE scan found no crash markers.

## Unresolved fetch signal

MBin's `AnnounceLikeMessage` jobs also refetch Like and Undo IDs that return
404. The original Like has been removed after Undo, and the retained Undo
does not have a public audience. The request signer's authority and the
withdrawal timing still need analysis. Do not make private activities public
or relax visibility checks merely to eliminate these errors.

## Harness corrections

Diagnostic setup initially hit client-registration rate limits, reused-consent
handling, and an invalid attempt to authenticate with a stored secret hash.
The harness now retains the actually issued OAuth response in an atomically
written owner-only receipt. Runtime mode `0600` and a one-hour expiry were
verified. Continuations must check expiry and never print the token.

This MBin version stores a qualified handle, not an actor URL, in
`magazine.ap_id`. An incorrect diagnostic SQL assumption produced an empty
unsubscribe ID. A uniquely verified native row ID fixed that control; this
was not an application routing defect.

## Evidence and next action

The full R1 report is
`/tmp/unfathomably-matrix-20261106-mbin-stock-r1` on the QA runner.
Detailed receipts are under
`/tmp/unfathomably-friendica-delete-qualification-20261106-r01`:

- `final-local-harnesses/mbin-stock-file-parity.json`
- `mbin-stock-r2-runtime-parity.json`
- `mbin-stock-r1-messenger-signals.json`
- `mbin-stock-r1-related-jobs.json`
- `mbin-stock-r2-critical-signals.json`
- `final-local-harnesses/native-mbin-delete-control.json`
- `mbin-stock-final-unfollow.json`

The 3.9.0 release records this stock failure as an
[upstream limitation](../FEDERATION_TESTING.md#390-release-disposition).
Keep the stock lane open until a published peer passes the same checks.

## MBin 1.11.1 follow-up, 2026-11-13

The stock R19 peer used the official v1.11.1 image in its PHP and messenger
containers with one test transport mount for the isolated TLS network.
Both running containers had the stock Delete handler. The same round trip
proved that stock MBin discovered the unchanged Unfathomably Group, could
interact with its posts, and handled top-level post Delete.

Remote article replies and post replies stayed visible in MBin before any
parent removal. The messenger logged the Doctrine association failures
for both `Activity#objectEntryComment` and `Activity#objectPostComment`.
Unfathomably returned HTTP 200 for each exact signed Delete activity and
HTTP 410 with a Tombstone for each original object. An independent
Unfathomably follower completed its receiver jobs and stored all three
Tombstones. This places the remaining failure in MBin's local reply
purge on that fixture. The related upstream issue remains open.
[MBin issue #2078](https://github.com/MbinOrg/mbin/issues/2078)

The separate R18 peer used a patch that schedules removal of Doctrine
activities associated with purged comments and treats deleted notification
targets as terminal. Both reply-purge cases and the independent follower
checks passed with the patched peer. The stock qualification gate remains
open until the same checks pass on a published peer.

The CT141 reports `reports/mbin-r18` and `reports/mbin-r19` preserve the
runtime source receipts, per-object HTTP/observer results and a checksum
inventory. R19 also records the stock rows before the parent Delete.

## Public HTTPS control, 2026-11-14

The release harness reproduced the post-reply failure on CT141 using the
published MBin 1.11.1 image in both peer processes. The three QA names used
ordinary public DNS and verified HTTPS. The MBin processes mounted fixture
configuration and data. Both Unfathomably backends used signed object fetches
and normal thread containment.

MBin retained the post reply with visibility `visible`, and its messenger
recorded `Activity#objectPostComment`. The independent subscriber completed
the magazine's Announce/Delete job and stored a Tombstone for the same
object. The harness exited 1 at the physical purge check. The later article
and parent checks in this document refer to R19.

CT141 report `reports/mbin-canonical-public-bootstrap` contains the exact
image and mount receipts, backend policy checks, native reply and subscriber
rows, runtime log, and exit status. The nine-file receipt archive has
SHA-256 `3f38bddfab83f4b4905e9aac2daa0a8c501109dfbe2c27d2208cf73d7c0293e9`.

<!-- end of FEDERATION_MBIN_STOCK_FINDINGS.md -->
