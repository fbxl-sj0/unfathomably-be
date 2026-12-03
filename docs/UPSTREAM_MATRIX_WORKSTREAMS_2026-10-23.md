# Upstream matrix workstreams

Date: 2026-10-23

Keep the historical ledger and current upstream patch review as separate tasks.
Their denominators overlap and must not be added into one progress percentage.

## Task 1: Legacy commit ledger

Canonical input: docs/UPSTREAM_MATRIX_WINDOW_2026-10-01.csv.

- Rows: 1412
- Explicit _closed dispositions: 957
- Explicit _open dispositions: 23
- Explicit _pending dispositions: 199
- Explicit _partial dispositions: 0
- Other dispositions: 233
- Reconciled this pass: Gancio 6a24f8e139e5d8ee540fbba6810cd4a1e55696d6, changed from local_activity_authorization_assessment_open to local_activity_authorization_assessment_closed.

The Gancio assessment is closed because the local inbox does not accept a
signature/payload-actor mismatch through the normal identity-mapped path.
MappedSignatureToIdentityPlug demotes that request to the failed-signature
retry path. SignatureRetryWorker authenticates the transport and delegates
forwarded content to ForwardedActivityVerifier; ingestion uses the canonical
origin document, not altered relay-supplied audience or content. Existing
regressions cover canonical-origin processing, private-activity rejection,
origin mismatch, invalid legacy proof, and altered forwarded payloads.

Evidence: lib/pleroma/web/plugs/mapped_signature_to_identity_plug.ex,
test/pleroma/workers/signature_retry_worker_test.exs, and
test/pleroma/web/activity_pub/forwarded_activity_verifier_test.exs.
No product source or changelog change was needed.

Next: continue the remaining explicit-open ledger rows, then review pending and
other dispositions separately. Do not treat a nonblank disposition as proof of
patch-level review.

## Task 2: Current matrix patch stream

- Latest reconciled review note: docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BH.md.
- Refreshed all 54 saved repository/branch references. 49 returned exact heads
  from official APIs; four official repository pages corroborate the saved
  10-character SHA prefix, including FediGroups at `131a59b3b3`. Friendica
  addons remains unresolved: the tested API routes returned 404 and its native
  smart-HTTP ref request stalled, so that probe was interrupted without a head
  claim. These are ref-refresh counts, not patch-review counts.
- Exact patch: Discourse ba74bb404ab4439f5b1f0204e848d62099db8ae1.
- The official diff adds permission-group routing for Discourse category chat.
  Unfathomably has no category-chat channel or equivalent permission-group
  model, so this is a documented no-port rather than a reason to add a second
  authorization system.
- All seven BE source/test hashes recorded in Batch BD match the current
  canonical files. The note records 86 focused tests passing; this pass did not
  rerun that suite. Its qualification is not warnings-as-errors, full-suite,
  HA, or deployment evidence.
- The prior current-window checkpoint of 55 dispositions is not promoted to a
  cumulative total until exact repository/SHA receipts are joined to refreshed
  heads. Batch BD, Batch BE, Batch BF, Batch BG, and Batch BH remain separate
  exact receipts.
- Reviewed Pleroma commit 9921e802c9b0e76c9d0f3f8021bfd7df1da30b15, merged at
  saved current head 256c493ec6935ccc9994d4c3b1126cba779bce12. The BE already
  contains an equivalent, more explicitly reversible migration, focused
  up/down coverage, and entries in both changelogs. No source change was
  needed. The migration test was not rerun in this pass.
- The Pleroma cleanup is sequence/schema hygiene, not bulk database compaction;
  it cannot materially shrink the instance's object tables.
- Reviewed Forgejo commit `6da0518d095d2f75cbada58bca11ac8d88a0a1d1` in Batch
  BF. Forgejo centralizes key-family/algorithm constraints; the BE already
  applies equivalent signer-family checks for JWT signing and verification,
  with separate ATProto DPoP key handling. The note records formatter success
  and 33 focused tests passing on the isolated runner; it also records the
  pinned OTP mismatch, existing compiler warnings, 19 full-suite failures, and
  open FE/release/HA qualification. No new code change was warranted.
- Reviewed Mastodon current-head commit
  `559688e153ce3a50b26e327bfe488743da99f3dc` in Batch BG. Its `all_actions`
  default and `NOT NULL` migration apply to Mastodon's account warning presets;
  neither BE nor FE has that model or workflow. No direct port was warranted.
- Reviewed GoToSocial current-head commit
  `311cecaeb6e302509c847d20e21185a7ec41d28d` in Batch BH. Its final/requested
  object-origin checks are already present in the BE. The additional aggregate
  `attributedTo` and `url` host rule has cross-domain author and external-link
  compatibility implications, so it remains deferred pending evidence.

Next: resolve Friendica addons through a bounded supported endpoint, join exact
repository/SHA receipts to the refreshed heads, then review newly advanced
ranges and adopt applicable improvements with focused regression coverage.
Keep this count separate from the legacy CSV.

## Current-head patch review: Batch BI

Reviewed four saved current-head patches in `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BI.md`: Lemmy scheduled-content privacy (not applicable because scheduled drafts are stored as parameters and materialized only at publication), Manyfold's signed-package move (no equivalent local package path), Pleroma's legacy-sequence cleanup (already implemented with rollback recreation), and ActivityPods avatar compression (already covered by the shared bounded FE resizer). No source changes were warranted. The historical ledger remains a separate workstream and its counts are unchanged.

## Current-head patch review: Batch BJ

Reviewed BookWyrm and Bonfire saved heads in `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BJ.md`. BookWyrm's head is translation/template cleanup only. Bonfire's head is changelog-only but points to a useful moderation UX candidate: make remote Block delivery and unfollow choices explicit. Current Unfathomably behavior remains unchanged; a per-action choice requires a defined FE/API contract and federation qualification. Historical-ledger status remains separate.

## Current-head patch review: Batch BK

Reviewed Castling.club, Discourse, and Discourse ActivityPub saved heads in `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BK.md`. The seven-day package release-age control is already present in the FE's pinned Yarn setup. Discourse's lazy-loaded house-ad category fix and its ActivityPub French translation refresh have no product/protocol behavior to port. No source or changelog changes were warranted; the legacy ledger is unchanged.

## Current-head patch review: Batch BL

Reviewed Dokieli and Friendica saved heads in `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BL.md`. Dokieli's sanitizer-specific profile input change has no matching FE form path. Friendica's PeerTube remote-item resolution is covered at the core resolver layer by the existing contained `NativeObjectResolver`; exact display-redirect UX remains unqualified. No product code or changelog changes were needed.

## 2026-10-23 - current-head patch review Batch BM

- Reviewed ten saved repository-head patches: Ibis, Mbin, Misskey, PeerTube,
  Mobilizon, Mutual-aid Shape Trees, NeoDB, NodeBB, Official Nostr NIPs, and
  Gancio. Cumulative current-head patch review is 23/54; 31 saved references
  remain. The historical 1,412-row ledger remains a separate, unchanged task.
- No local BE/FE source change was justified. Iceshrimp JS and Vervis patch
  access remain blocked; Friendica addons has a saved candidate hash but no
  corroborated branch-tip identity. The Gancio external-event control behavior
  is a separate FE ownership follow-up, not a confirmed defect.
- Full dispositions: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BM.md`.
## Batch BN (2026-10-23)

- Kept the historical legacy ledger and current saved-head matrix patch queue as separate workstreams. Legacy ledger remains at its existing 1,412-entry denominator; saved current-head references patch-reviewed: 29/54, with 25 remaining.
- Reviewed current heads for Mitra, Streams release/dev, Postmarks, Mastodon, and WriteFreely. No product change was warranted: Streams first-object truncation is intentionally not adopted; Mastodon has no equivalent warning-preset subsystem; WriteFreely's IPv6-transition SSRF lesson is already covered by the BE address policy, pinned transport, redirect checks, and focused wire-level tests.
- WAFRN's saved patch is a 248-file, 1,199,418-character change and remains unreviewed pending topical slicing. Pleroma's saved GitLab patch endpoint returned 404 and Forgejo's Codeberg endpoint returned 429; neither is counted as reviewed.
- No backend/frontend product source, product changelog, tests, build, or deployment changed. Legacy ledger untouched.
## Reconciled current matrix heads, Batch BO, 2026-10-23

- Keep the legacy Native API/UI ledger and current-head matrix patch review separate. The latest canonical legacy audit status is 1,403/9/1,412; this batch did not change that ledger.
- Batch BN's 29/54 is a historical checkpoint against older saved refs. After exact-SHA reconciliation with later receipts and the 16:12Z provider refresh, 48/54 latest current-head refs have complete dispositions. Three branch identities remain unconfirmed, two resolved refs have inaccessible patches, and WAFRN's large merge is unsliced. Do not report 29/54 as current progress or add Batch 13's 54-commit compare-window count to the 54-ref denominator.
- Batch BO reviewed eight new commits on five advanced heads: Discourse, dokieli, Manyfold, Mastodon, and GoToSocial. No direct product change was justified. Six other advanced heads were carried forward by exact current SHA receipts.
- The Hollo semantic-markup source subset is present in BE/FE with changelog entries but remains unqualified until its focused regression tests run.
- Full dispositions and access blockers: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BO.md`.
## Current matrix follow-up, Batch BP, 2026-10-23

- Batch BP reviewed Vervis `08ce4d8018a88d85618cde70a524dc5a2b3bb567`; the official diff only removes obsolete Codeberg mirror links from Vervis' revision display. No local repository-revision feature exists to port.
- This resolves one patch-access blocker after Batch BO: current matrix is 49/54 complete, with five remaining (three head-identity blockers, Iceshrimp JS patch access, and the unsliced WAFRN merge).
- WAFRN's bounded patch request did not return a usable response. Do not count the commit as reviewed.
- Legacy remains 1,403/9/1,412 and unchanged. Full receipt: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BP.md`.
## Batch BQ, 2026-10-23

Current-head patch queue: 51/54 reconciled. FediGroups and Pleroma are now resolved; see `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BQ.md`. Remaining patch-level rows are Iceshrimp JS (historical patch access gate), WAFRN (large merge diff), and microblog.pub (canonical Sourcehut log access). The legacy commit ledger remains separate at its last recorded 1,403/1,412 status and was not advanced in this batch.
2026-10-23 current-matrix Batch BR
- WAFRN PR #867 (merge eb538e20402244b9335f6548369cb658d8beb9da): body-bearing Note replies to polls were being coerced into Answer votes. Fixed normalization to require absent/empty content and added a regression test. Qualification pending; WAFRN review remains open for thread/JSON-LD changes.
- Iceshrimp JS image metadata already caps optional blurhash work at about 20.97 MP and 16,384 pixels per axis, stricter than the reviewed 64 MP candidate. No duplicate cap.
- microblog.pub authoritative Sourcehut head remains unverified. Current platform matrix remains 51/54; legacy ledger unchanged and separate.

### Current-patch continuation, 2026-10-23, Batch BY

- eMudhra coverage was checked against the official impacted-intermediates and roots JSON. The BE list matches all eight unique compromised intermediate SPKIs. Clarified in source and its regression-test description that the separately filtered emSign certificate is a cross-signed root certificate, not a compromised intermediate key; the broad AAA trust anchor remains intact because exact key rejection avoids breaking unrelated TLS chains.
- Iceshrimp's public commit-list metadata confirmed its current `dev` head `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`, but commit/compare content redirects to sign-in. No patch was inferred from titles. Discourse's two-commit delta was reviewed and needs no port. WAFRN's merge body and microblog.pub's canonical log remain access-blocked.
- Current patch-level coverage remains 51/54. Remaining rows are Iceshrimp JS patch contents, WAFRN merge contents, and canonical microblog.pub HEAD.
- Block synchronization remains current-patch work, separate from the legacy ledger and protected live-migration operation. No live migration/guardian/supervisor action occurred.
- Legacy task advanced the next five open records in `UPSTREAM_MATRIX_LEGACY_OPEN_SLICE_2026-10-23_NEXT5.md`; no CSV disposition changed.
### Batch BZ: current-head reconciliation, 2026-10-23

- Kept the 2025 legacy commit ledger separate from the current-head matrix-patch lane.
- Legacy ledger receipt: canonical CSV has 1,412 rows, 19 open, 1,393 non-open; cursor remains row 1,344. The five-row slice reconciled as four closed and one deferred; no ledger edits were made in this continuation.
- Current-head matrix: 52/54 rows closed after patch-level review or evidence-backed no-port. The remaining rows are WAFRN and Iceshrimp JS.
- microblog.pub: verified Sourcehut `v2`/`HEAD` at `9c8693ea555d6363c8e56798df640489fa6b4f44`; the tip only changes retry-cap equality checks to greater-than-or-equal checks. No matching custom equality cap exists in our worker code, so no port is needed.
- WAFRN: reviewed the applicable poll-vote and poll-update implementation in merged PR #867. The local BE current-patch change coalesces updates after accepted standard `Answer` votes; WAFRN's custom inbound `Note`-with-`name` poll vote format remains a distinct compatibility gap and is not treated as complete.
- Iceshrimp JS: current dev head is `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`. Official v2026.5.4 notes confirm eMudhra mitigation, admin-token restrictions, image megapixel/axis limits, signin-history header removal, and other hardening. Existing image metadata processing already bounds raster work and suppresses blurhash above its safe limits; release notes alone do not establish a safe ingestion-policy port. Forge commit detail pages/API returned sign-in HTML, so this row stays open for patch-level review rather than inference.
- Adopted the existing block-synchronization migration as current-patch work. The production migration boundary remains protected; no guardians, supervisors, or production migration state were changed.
- The canonical BE poll-update patch and formatter receipt are from the preceding batch. Functional tests remain unqualified on this Windows toolchain; no deployment was made.
#### Security source verification: eMudhra certificate compromise

- Direct source inspection confirms the canonical BE mitigation is wired, not changelog-only: `Pleroma.HTTP` protects configured adapters, the mailer protects TLS options, and `CAStore` removes the affected emSign cross-certificate only by exact DER fingerprint.
- `TLSKeyBlocklist` rejects the eight compromised intermediate subject-public-key hashes while retaining `verify_peer`, configured trust roots, hostname checks and any valid adapter verifier; inspection failures fail closed. Focused tests cover all eight hashes and the callback contract.
- This was compromise of eight intermediate CA private keys, not eight root CA private keys. The canonical BE source is correct; whether these exact files are running on production nodes remains unverified in this task.
#### Block-synchronization migration source review

- Reviewed `20261017213000_create_block_synchronization_states.exs` and its worker/test contract as current-patch work. The reversible schema is additive: composite `(source_id, target_id)` key, cascading cleanup when either account is deleted, plus target and changed-time indexes.
- The worker uses bounded peer admission, stale-hint expiry, durable progress in job args, limited actor resolution, and current policy rechecks before reconciliation. A focused SQL-backed worker test file exists.
- No migration or test was executed. No production migration boundary, guardian, or supervisor was touched; qualification remains pending.
#### Iceshrimp image-size hardening implementation

- Adapted the Iceshrimp image megapixel/axis-limit lesson to Unfathomably's existing sandbox budget: the image driver now reports an explicit dimension-limit failure rather than merely skipping optional blurhash generation, and the AnalyzeMetadata upload filter rejects only that explicit case.
- Other image metadata/tool/blurhash failures remain non-fatal. Enforcement occurs when the AnalyzeMetadata filter is enabled (including the Soapbox configuration); the generic Pleroma default filter list does not enable metadata analysis.
- Added a focused regression test and an Unreleased BE changelog entry. `mix format --check-formatted` passed for the changed Elixir files. The ExUnit test was not run because the known Windows compile path is not qualified; no deployment or production write occurred.
- Iceshrimp remains an open matrix row because the exact remaining commit diffs are still gated by the upstream forge.
#### Image-limit qualification receipt

- Added `test/python/test_media_image.py` as a repeatable, codec-free unit test for the image driver's bounds and structured rejection response.
- Result: Python driver tests passed 3/3; `mix format --check-formatted` passed for the changed Elixir files. The focused ExUnit test and full BE suite remain unrun because the known Windows compilation path is not qualified.
- No .41/social-a/social-b deployment was made; the BE patch is not release-qualified.
- Current-head matrix remains 52/54 closed, with WAFRN and Iceshrimp JS open for remaining patch-level review.
## 2026-10-23 current-head reconciliation
- WAFRN is closed for this pass at head `eb538e20402244b9335f6548369cb658d8beb9da`. Its outbound poll vote is a contentless `Create`/`Note` carrying `name` and `inReplyTo`. The canonical BE already rewrites that exact compatible shape to `Answer`; `test/pleroma/web/activity_pub/transmogrifier/answer_handling_test.exs` covers accepted Note poll votes and ensures content-bearing replies are not rewritten. Its PollView retains ActivityPub option-array order and consumes per-option `replies.totalItems`, with existing tests for vote counts. No duplicate patch is needed.
- Iceshrimp.JS remains open at `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` (`v2026.5.5`). The megapixel/axis upload cap is implemented and the Python boundary suite passed 3/3; the eMudhra key blocklist is present; admin scopes and the admin-only dashboard gate were already verified. Remaining release-line dispositions (signin enumeration, XML escaping, rate limits, auth/key details, and private-page metadata) still need focused local/source comparisons before closing this row.
- Current-head coverage is now 53/54 rows closed; Iceshrimp.JS is the sole remaining open row. The historical ledger remains a separate task and its cursor/counts are unchanged.
- Adopted the existing `20261017213000_create_block_synchronization_states.exs` migration, bounded worker, and SQL-backed test as current-patch work. The migration is additive/reversible. Its focused SQL-backed test remains unrun; no production migration, guardian, or supervisor action was taken.

## 2026-10-23 Iceshrimp current-head dispositions
- Rechecked official heads: Iceshrimp.JS `dev` remains `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` (`v2026.5.5`); WAFRN `main` remains `eb538e20402244b9335f6548369cb658d8beb9da` (PR #867 merge).
- Iceshrimp image megapixel/axis cap: ported to the existing bounded image-analysis path; Python boundary tests passed 3/3. Elixir focused test and full suite remain unqualified on the known Windows build path.
- eMudhra CA compromise: exact affected-key filtering already exists in canonical BE; no duplicate patch.
- Admin tokens and queue dashboard: existing Admin API scope checks and admin-only dashboard gate cover the applicable boundary.
- Sign-in user enumeration: password-reset route returns the same 204 response; OAuth fallback maps failed credentials to the same 401 and generic message. No response distinction to port from this change.
- Private post metadata: static frontend tests assert 404 for private local and cached-remote posts on both notice routes; metadata is not emitted for those routes.
- Blocked notifications: recipient generation filters both directions of block relationships and suppresses creation for blocked recipients.
- XML output: feed serialization escapes untrusted text and attribute values through the HTML escape helper and safely splits CDATA terminators.
- Rate limiting: existing per-endpoint named limiters remain the relevant architecture; no Iceshrimp endpoint-specific limiter was identified as an equivalent missing Unfathomably route.
- No direct subsystem to port for Iceshrimp secureMode, sign-in history header storage, WebAuthn authenticatorData/security-key removal, or moderator-tier password-reset restrictions; those features do not have corresponding local behavior/data model.
- Current-head matrix coverage is now 54/54 rows dispositioned. This is not a claim that the separate historical commit ledger is complete: it remains at row 1,344/1,412 with 19 open rows. No production migration or deployment occurred.

## Qualification environment receipt (2026-10-23)
- Local qualification preflight: WSL not installed, Docker unavailable, and E: has 6,687,125,504 free bytes. No local subsystem/container was installed and no BE build was started.
- Midcom pinned SSH identity succeeded; the probe found no `mix`/`elixir` on its command path and exited nonzero after the absent-command checks. No packages or configuration were changed there.
- Read-only Proxmox1 cluster status was quorate; proxmox4 is offline. The resource inventory returned no VM/LXC named for social, test, federation, WAFRN, or Iceshrimp. `.99` is the retired host identity and was not used.
- Therefore no safe isolated environment was available for the pending BE ExUnit/full-suite or block-sync SQL-backed test. Do not treat them as passed and do not deploy the unqualified candidate on this basis.

## Canonical ledger reconciliation (2026-10-24)

- The canonical `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv` has 1,412 rows. The
  latest CSV read found one disposition ending in `_open`; 202 disposition
  values contain `pending`. These are different evidence buckets and must not
  be collapsed into one completion percentage.
- Mobilizon row 555 is now `tz_world_update_backend_alignment_fixed` in the
  CSV. The older five-row note has been reconciled to that state. Current BE
  source includes a media-less actor-import/no-fetch regression case, but it
  was not executed in this pass.
- Mobilizon row 556 is already `no_port_remote_media_proxy_architecture` in
  the CSV; the older slice note was stale on that point. The sole explicit-open
  row is Pixelfed commit `ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f`, covering
  BlockSyncService inbox integration and the still-unqualified private
  block-sync assessment. Rows whose dispositions contain `pending` remain a
  separate qualification/release queue.
- Current-head patch review remains a separate workstream. These legacy CSV
  counts do not change its repository-head denominator or disposition count.
