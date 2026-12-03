# Upstream patch review - Batch AW

Date: 2026-10-23
Scope: Pixelfed media reuse candidates `94b2b6f` and `a311652` from the 2026-10-01 ledger window.

## Candidate 94b2b6f - verify an existing destination while the source remains

Upstream commit: https://github.com/pixelfed/pixelfed/commit/94b2b6fd714c7ad427e88d56a358c9d2f220c82d
Primary diff SHA256: `1ff2629f61fc11809422a7ca2aeac1469bcc84f44c064a30c3a6b50a8ea909da`

Pixelfed now verifies a pre-existing cloud destination against the source whenever the source is still available, so an incorrect pre-seeded object cannot be adopted before the source is removed. It skips the comparison only when the source is already absent, for an idempotent resume after an earlier successful move.

Native `LocalStore` compares the complete source and existing destination contents in bounded 64-KiB reads. Equal-sized different content returns a conflict; it is not accepted based on destination existence or size. The local migration path separately retains source files through upload acknowledgement and verifies the current file identity and digest before optional cleanup. Native local migration does not rewrite cloud media URLs or adopt a destination after its source has disappeared, so there is no matching native owner for Pixelfed's absent-source URL-rewrite resume case.

## Candidate a311652 - do not compare optimized output to a stale upload digest

Upstream commit: https://github.com/pixelfed/pixelfed/commit/a311652f19fe6dde8ddc4f827b52474d774665aa
Primary diff SHA256: `87b9a9b203ab9015cbb43002e97a317c9778fdaca42c53fb97d5e351051c893e`

Pixelfed removes a comparison against `original_sha256`, which may describe the pre-optimization upload rather than the current media bytes. The upstream cloud migration then checks existence and size. Native migration does not trust a stale upload digest: it calculates SHA-256 from the current source and checks the copied bytes, while `LocalStore` checks current source and destination bytes directly. This preserves exact-content validation without relying on the historical upload hash.

## Current native source and capture

All files below were rehashed in the canonical BE tree and compared byte-for-byte with BE capture r5.

| File | SHA256 | Capture match |
| --- | --- | --- |
| `lib/pleroma/uploaders/local_store.ex` | `a10ec6ff8f96048e76dff58592a500130009ae7dc44a68a6ff28e3805fa6482b` | yes |
| `test/pleroma/uploaders/local_store_reuse_test.exs` | `ea060c5bc90b305509f40979927909f0a6a4e0a13f4a038db889eed15aff49d3` | yes |
| `lib/pleroma/uploaders/local_migration.ex` | `c4e544fe66c5323eba31cfb7408c26a0148961f909f48197887ae1a61e9f53c5` | yes |
| `test/pleroma/uploaders/local_migration_test.exs` | `90ed80870962b9d205f8f98f4bc40f376081e389a184f11ae43f1790def171dd` | yes |
| `test/pleroma/uploaders/migration_root_boundary_test.exs` | `85816ceded88e6ccae69152cdb349cd540751a71b7553912662f835de8473e3f` | yes |

The ledger contains prior focused storage and migration checks; this source comparison did not rerun them. The refreshed full BE capture remains non-green at 12,604/12,623 passed, 19 failed and 107 excluded on OTP 29.0 versus the pinned 29.1.1. These dispositions close source-owner review only. Consolidated release qualification and HA rollout remain open. No product source, changelog, build artifact, or live node changed.
