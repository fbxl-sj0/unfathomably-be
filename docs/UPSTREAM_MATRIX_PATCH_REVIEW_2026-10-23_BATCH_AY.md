# Upstream patch review - Batch AY

Date: 2026-10-23
Scope: Pixelfed local content-warning lock candidate `785630f` from the 2026-10-01 ledger window.

## Candidate 785630f - remote edits must preserve an active local sensitivity lock

Upstream commit: https://github.com/pixelfed/pixelfed/commit/785630f60d6f043e719e5f14672d08ae38fae9ee
Primary diff SHA256: `9a3f0bcc76b38935d558080f4d035a8f18a7a8a09a3926d0b839630fd296197d`

Pixelfed fixes a mismatch between the two admin moderation-log row shapes. A remote `sensitive:false` edit must not remove a staff-applied warning merely because the lookup uses the other path's object type or identifier convention.

The native backend stores local warning authority in nullable `objects.local_sensitive`, separate from signed ActivityPub JSON. Applying or releasing it operates on the exact locked object; all object-update paths recheck the latest row before persistence. Historical recovery resolves Create aliases to the canonical object, parses bounded native IDs, chooses the latest explicit exact-status decision, and ignores user-shaped or malformed subjects. Tests cover stale prepared writers, normal and custom updates, release, author warnings, cache consistency, visibility preservation, malformed IDs and repeated backfill.

## Current source and capture

The current canonical BE files below match capture r5 byte-for-byte:

| File | SHA256 | Capture match |
| --- | --- | --- |
| `lib/pleroma/object.ex` | `7b2e48474a583797c41006718428209ac0535ff9ac94621725ae6db57fe6fbb3` | yes |
| `lib/pleroma/object/updater.ex` | `5efff16e08c6b02a44b458dce4cd1929fa6f543f39931ee43184ebb27cbe63e5` | yes |
| `lib/pleroma/web/common_api.ex` | `a756088a8ea63c9092508df96a455f7eafc269a8cad3c0a7c9e1df42eba64d42` | yes |
| `test/pleroma/object/local_sensitive_test.exs` | `207e89cf416ecf8fc3fab55ee92c216a1364ed4c2cd102231e056e44d3e4de2c` | yes |
| `test/pleroma/object_cache_commit_test.exs` | `fc0dc73b5c25bff4b2c195ad7c7c2c6eaba6697b0e4c883f2a2c9a25f3049b0f` | yes |
| `test/pleroma/web/common_api/sensitive_override_result_test.exs` | `ef71c76a64b260c98b6383a5b03301ee65abf9195c0525f9e0a3fa3bfbeaf770` | yes |
| `priv/repo/migrations/20261005080000_add_local_sensitive_to_objects.exs` | `aa90f6d4f5d7a232e8a5b780203da49ff9bde6e8b28426454e080063271f187c` | yes |

Full-suite attempt 4 ran these untagged regression files. None of its 19 reported failures names the sensitive-overlay owner. That run passed 12,604/12,623, with 107 excluded, on OTP 29.0 rather than the pinned 29.1.1. This qualifies the candidate source and its current regressions; release qualification and deployment remain open. BE `CHANGELOG.md` already records this behavior, and a matching concise entry was added to the working-tree `changelog.txt` (SHA256 `f6a7884ed28fc93ff1c27d5fbb8689eb898f216ec56327e898b2e29552e1e95b`). The text file is not in capture r5 and must be included in final release capture. No product source, build artifact, or live node changed.
