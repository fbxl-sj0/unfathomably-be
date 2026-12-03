# Tiered matrix review: 2026-10-02

The frozen corpus is 1,412 commits. The user-requested multiple-pass review covers the 1,250 rows that were initially unreconciled. Subject screening selects passes; it is not patch-level completion or implementation.

## Review order

1. Mechanical version, release calendar and empty template changes, proved from primary patches.
2. Unused dependency/image pins and foreign catalogue changes, with local direct/transitive and message-ID overlap checks.
3. Shared dependency versions, reusable translations, duplicate patches and maintenance/test changes that may hide behavior.
4. Runtime, federation and user workflows, including foreign-language and platform-local implementations.
5. Difficult identity, authorization, ordering, retry, security and trust-boundary adaptations.

An urgent confirmed security defect overrides this scheduling order. Never dismiss a workflow because the peer uses a different framework, or a relevant repair because its subject says docs or tests.

## Corrected checkpoint

- 317 net closed dispositions in this tiered review, not software fixes.
- 629 explicit dispositions out of 1,412: 431 closed, 198 open/pending, 783 unreconciled.
- All 1,250 target commits now have fixed-SHA primary evidence: 1,235 complete patches and 15 identical-parent-tree proofs. Capture and scope classification do not mean semantic review or implementation is complete.
- The first checkpoint incorrectly labelled 38 shared-transitive changes as unused. The parser missed JSON-shaped dependency constraints inside peer Yarn locks. All 38 labels have been corrected; one colord constraint is already satisfied locally, while the remaining shared updates stay pending.
- fast-uri is used locally and is already locked to peer version 3.1.8; both peer entries are already-current, not unused-library exclusions.
- pnpm peer-context rewrites are distinguished from actual upgrades. The two tsx patches are mechanically the single unused tsx replacement, not Vite/Vitest upgrades.
- Four Mastodon translation patches overlap local FE messages and remain pending. Only catalogue changes without such overlap or compatible PHP catalogue semantics are excluded.
- Duplicate merge dispositions require byte-identical complete primary patches and point to their original owner. Their underlying work remains open until the owner is resolved.
- No application code, runtime dependency, frontend artifact or service changed in this audit-only checkpoint. No deployment or behavior qualification is claimed.

## Retained signals

Fedify release notes and implementations retain verified-versus-unverified routed payloads, null-versus-missing storage behavior, alternate-document bounds, suppressed proof-loading errors, request-body ownership, signature limits, document loader deadlines and portable identity rules. Bonfire generated notes retain group federation/composer references. NeoDB stale/deleted catalogue index repair and Pixelfed canonical counter repair remain runtime/janitor candidates. CI/test changes that can hide real failures remain candidates, not generic test-only exclusions.

Shared CSS parser/tokenizer/color/calc changes, Vite/Vitest and browser data updates are tracked as one compatible dependency qualification workload, not dozens of independent runtime fixes. Current local versions come from the retained canonical Yarn snapshot, including virtual/aliased package identities, not a partial installed-state parser.

The Misskey changelog security announcement, Ghost Caddy image pin and docs network timeout changes remain for assessment. All primary capture failures have been recovered. Large and vendored patches remain subject to semantic review, not exclusion.

The overall implementation goal, previously open findings, global lint/tests, latest/vendored/security qualification and all-page ten-minute browser/backend soak remain unfinished.

Evidence and the resumable queue are retained at `E:/codex-state/unfathomably-matrix-tiered-20261002`. Each explicit CSV decision includes its primary URL, fixed commit SHA, patch SHA-256 and reason.

## Full-corpus structural pass

Pass 5 recorded 199 additional closed exclusions and 59 pending assessments. Of the original 1,250 targets, 
317
 are closed, 
150
 have explicit pending assessments, and 
783
 remain unreconciled.

The 143 new duplicate exclusions compare complete patch bytes, not subjects or selected added lines. Their owners remain open where the underlying lesson is unresolved. Fifteen empty merges have full committed trees identical to their first parents.

All 26 failed primary captures were recovered: five GitHub timeouts and 21 Forgejo patches from its documented read-only mirror at https://code.forgejo.org/forgejo/forgejo. Mirror provenance: https://forgejo.org/docs/v15.0/contributor/release/.

The corpus scope is 197 manifest/lock-only entries, 69 documentation/localization entries, 17 CI/devcontainer entries, 50 test-only entries, 902 runtime/mixed entries, and 15 empty merges. These are routing categories, not dismissal reasons.

Retained difficult signals include OAuth callback ordering hidden in a library upgrade, the maintained job-uniqueness replacement, internal Bonfire extension pins, vendored Go code, Nostr identity/event/relay specifications, Fedify DNS/proof/quote behavior, and shared FE dependency upgrades.

Markdown list changes are counted as real changed lines; only actual diff file headers are excluded. PowerShell JSON array wrappers were normalized before disposition processing. Neither bookkeeping issue was used to close a runtime lesson.

## Decision and resume records

The canonical ledger is UPSTREAM_MATRIX_WINDOW_2026-10-01.csv. Its per-commit evidence retains the fixed SHA, primary URL, evidence kind, SHA-256, reason and duplicate/tree owner where relevant. Empty-merge hashes identify commit metadata rather than patch bytes.

The owned state directory contains full-corpus-primary-index.json, decision-receipts-full-corpus.csv, next-review-queue-full-corpus.csv, and progress-full-corpus.json. The previous generated receipt table is preserved in the retained note snapshot; it is not duplicated here.

Runtime sources, FE assets, services and deployments were not changed in this audit-only checkpoint. Continue the increasingly difficult passes before consolidated implementation qualification and deployment.

## Semantic pass 6: small maintenance and workflow comparisons

- Original 1,250: 328 closed, 160 pending, 762 unreconciled.
- Overall corpus: 442 final dispositions, 208 open/pending, 762 unreconciled.
- Reviewed 24 primary/local comparisons; did not repeat already-final rows.
- Five candidate exclusions concern peer-only CI actions, a development image, a fixture comment and screenshot title text. Six source comparisons confirm guards already exist locally.
- Two adjacent local defects are now implemented with regression tests: malformed WebFinger links overwriting valid links, and modal Tab ownership/unmounted-container handling.
- No tests, strict lint, dependency/security qualification or live deployment were performed in this batch; these remain required.
- Current receipts and queue: E:/codex-state/unfathomably-matrix-tiered-20261002/decision-receipts-semantic.csv and next-review-queue-semantic.csv.

## Semantic pass 7: shared dependencies and browser-test foundations

- Original 1,250: 334 closed, 157 pending, 759 unreconciled.
- Reviewed 14 fixed-SHA maintenance comparisons; six peer-only actions/package-manager/gem/workspace-packing changes are exclusions.
- Staged fifteen current/compatible FE dependency declarations and Yarn 4.18.1; Vitest 5 exposes unawaited assertions rather than quietly accepting them.
- Added constructible observer lifecycle fixtures and mock-call isolation tests.
- Dependency resolution/fetch completed with a genuine ESLint peer-range warning; linking, full tests/lint, security qualification and live rollout remain pending.
- Retained Sentry 11 privacy, internationalization major contracts and transitive HTML-parser compatibility for explicit review.
- Current receipts/queue: E:/codex-state/unfathomably-matrix-tiered-20261002/decision-receipts-dependencies.csv and next-review-queue-dependencies.csv.


## Pass 8: maintenance and the smallest runtime patches

Checkpoint UTC: 2026-10-02T18:58:49.441Z. This supersedes earlier pass counters, not their evidence.

Original 1,250: 433 closed, 133 pending, 684 unreconciled. Whole corpus: 547 final, 181 open; 865 commit rows remain. Reviewed 184 rows in this batch, including 70 newly reconciled small-runtime primary patches.

Identical merge/source changed-line hashes share one semantic owner. A closed duplicate does not claim its pending owner is qualified. Unused CSS transformers, foreign dependency branches, annotations and version-only rows are separated from consumed transitive packages.

Canonical FE lock updates stay within existing parent constraints. CSS parser/color/selector helpers, browser-target data, native loader helpers, Rollup/Rolldown, source-map helpers, React Intl 10/message-format 11 and TypeScript-eslint resolutions were refreshed. Yarn linking was skipped deliberately; the old node_modules is not qualification evidence. ESLint 10 plugin compatibility, newer major API/privacy/parser migrations, global strict lint/tests, latest/vendored security qualification, B-to-A deployment and ten-minute page/backend soaks remain required.

Retained source comparisons include token redaction, login redirects, OAuth default guards, raw signed bodies, viewer-aware bookmarks, nullable edits, identity-domain cleanup, actual database transport readiness, DNS retry/blocked-destination separation, stale React callbacks and native/mobile workflow rendering. Bonfire automated notes contain new component pointers; pointer capture is not patch-level completion.


## Pass 9: small security repairs and medium semantic patches

Reviewed the first 81 of 120 prepared medium-pass patches (7-26 changed lines in this reviewed slice). Exact primary evidence is retained; the next cursor is 81, not zero. Closed 32 additional dispositions and newly reconciled 81 original rows.

Three source findings are implemented in canonical BE with seven new regression tests: OAuth callback logs use bounded failure categories instead of credential-bearing errors/assigns; application inspection hides client secrets; malformed token query/body/session inputs never reach string-typed database queries; callback validation rejects control characters and backslashes while preserving registered native and encoded callbacks. These are not deployed or qualified. The direct-controller callback log test needs flash initialization before qualification; no test pass is claimed. FE source/artifact is unchanged in this batch.

Source comparisons remain explicit for ownership/root authorization, private group collections, public operation allowlists, deletion/report visibility, email-normalized rate limiting, remote refresh admission, transformed media/range lengths, HA media/avatars, portable ID/key/inbox trust and native/mobile workflows. Four block-sync integration rows share one pending semantic owner with all requirements retained. A Fedify test labels nested Promise.all over an array-valued object as completed delivery; do not copy that non-recursive-await assumption. The Pixelfed empty-result cap for more than 100 mutual contacts is rejected rather than erasing legitimate recipients.

Original 1250: 465 closed dispositions, 182 open/pending, 603 unreconciled. Assessment is not implementation or qualification. Continue progressively larger patches and finish accepted source work before consolidated qualification, security/latest/vendored review, B-to-A deployment and every-page ten-minute browser/backend soak.


## Pass 10: complete medium patches and collection boundaries

Finished indices 81-119 of the prepared 120-row medium pass. Reviewed 39 additional complete patches; closed 15 dispositions. Original 1250: 480 closed, 206 pending, 564 unreconciled.

Two native BE source findings are staged with six regression tests: missing following/follower/outbox/audio-library/featured/moderator actors now return normal not-found results for roots and pages; featured uses the existing public/local-public predicates so a contradictory legacy directMessage flag cannot be advertised publicly. Existing outbox count reader scoping and ordinary featured public/unlisted/private/local-only guards were already present, not newly implemented. The owned OAuth direct-controller test now initializes Phoenix flash. No qualification or deploy is claimed.

Retained harder comparisons for emoji ownership and replacement, webhook job search redaction, parent moderation scope, push endpoint networking, nullable reply counters, streaming listener lifetimes, native/mobile/catalogue workflows and portable identity/filter boundaries. Bonfire version commits also carry component pins and remain pending. The Fedify release note is not a security fix: verified-document routing owner 95410a7792151750f152e01dd6415bc819845fe8 still needs primary/runtime comparison. WordPress slash storage, Git LFS cutoffs and foreign framework/agent rules are not blindly ported. Block-sync observer contracts join the existing pending owner.

Next: review progressively larger unreconciled patches without restarting the medium pass, implement beneficial source adaptations, then consolidated strict lint/tests, latest/vendored/security qualification, B-to-A deployment and all-page ten-minute browser/backend soaks.


## Pass 11: progressively larger primary patches, first slice

Reviewed complete patches at indices 0-40 of the immutable 100-row larger pass (prepared range 35-65 changed lines). Next cursor is 41, not zero. Closed 14 additional dispositions. Original 1250: 494 closed, 233 pending, 523 unreconciled.

Retained harder native comparisons for image-worker isolation, safe HTML attributes/static interpolation, independently due gateway retries, SQL parameters, invite capacity under lock, affected-row counters, private-field sort side channels, post-commit HA cache invalidation, verified portable key ownership and meaningful profile/DM/compose/discovery workflows. Media destinations must be verified against surviving sources before adoption; destination existence alone is not identity proof.

Release-note-only Fedify patches are closed as documentation, not as proof the verified-document routing security owner is complete. That runtime owner 95410a7792151750f152e01dd6415bc819845fe8 remains to review. Go/WordPress/Laravel/Discourse tooling specific to absent native subsystems is not introduced. Native FE dependency snapshot confirms the Storybook/MSW addon is not used.

No further application edits or changelog entries in this review-only slice. Prior collection/OAuth/WebFinger/modal/fixture/dependency source changes remain canonical and unqualified. No global lint/test/security/build, deployment or production test activity. Overall goal remains active.


## Pass 12: larger-pass authored-source review complete

Reconciled indices 41-99 (59 more rows); the immutable larger pass is now 100/100. Closed 19 additional rows. Original 1250: 513 closed, 273 pending, 464 unreconciled.

Reviewed complete emitted patches except WordPress 4678673fa79e56132c84ea61abec72e777e9b942: every authored source/test/style section was read, but three generated build sections (1360760 characters) were excluded. The full primary patch hash and exclusions are recorded; this is not an assertion of minified-bundle review.

Added pending native comparisons for typed NeoDB note titles versus content warnings, first-item create/discovery navigation, missing/mixed media, request-scoped layouts, inactive signup flow, profile actions, exact Follow/Undo identity, canonical hydration before fanout, email-send user cooldowns, oEmbed iframe siblings, dial-time SSRF/IPv6 policy, remote edit-history deletion and HA recovery from stale failure caches. Foreign test snippets are not native qualification.

Consolidated block-sync endpoint, deterministic Block/Undo identity and digest vectors into ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f, which remains pending. The peer BlockActivityBuilder has a missing comma; it is not copied or credited as a working implementation. Mutual merge/paging contracts remain under their pending owner; arbitrary five-page/full-contact truncation is not imported. Parent disable-hook semantics remain under the native feature-gate owner.

Closed unused Manyfold devcontainer, Discourse AMD/Solr/analytics/Voice internals, PHP image driver specifics, MariaDB migration removal, Forgejo Actions runner changes and Mastodon button-only redesigns. Native birthday Ecto date casting already covers the foreign Rails assignment exception at source level. No new application edits, changelog claims, global qualification or deployments in this review-only slice. Nine prior source findings remain staged, not qualified. Overall goal remains active.


## Pass 13: duplicate ownership guard and foreign agent exclusion

The exact semantic-match screen produced 98 candidates. Every matched closed duplicate points back to the still-unreviewed original; all 98 proposed closures were rejected. Do not treat duplicate disposition as independently reviewed runtime behavior or create circular ownership. No extra completion count from this screen.

Closed Pixelfed 69c882826133dec2bf37b437468d80bcb1975271 by its complete 44-file developer-agent/MCP-only inventory, not line-by-line instruction content. Primary patch hash retained. Original 1250: 514 closed, 273 pending, 463 unreconciled.

Prepared an immutable 100-row harder selection, range 66-109 changed lines. Prepared is not reviewed: cursor is zero. Completed medium/larger selections are not reopened. No application edits, runtime changelog claims, qualification or deployment in this pass. Goal remains active.
## Pass 14: harder authored-runtime review

- Reviewed all 100 immutable selected authored patches, including the complete oversized Forgejo patch and all nine oversized Bonfire sections.
- Closed or consolidated 39 rows; retained 61 native source/qualification comparisons. Consolidated owners remain pending, not implemented security fixes.
- Original 1,250: 887 dispositioned (70.96%), 363 still unreviewed.
- Priority: Fedify verified-document consistency before queueing/forwarding; exact signature target and candidate bounds; JWK/key rotation; private boost/backfill/stream audiences; deactivation credentials and bounded media cleanup.
- The nine accumulated source findings remain unqualified and undeployed. No additional application changes, global tests, deployment or browser soak were performed in this pass.
- The 98 circular duplicate candidates remain rejected. No progress was derived from their prior duplicate closures.
- Primary receipts and the remaining queue are in the harder-complete checkpoint. Recorded 2026-10-02T20:48:24.698Z.
## Pass 15: native verified-document comparison

- The Fedify verified-document queue/forwarding defect is not reproduced by the inspected native path: canonical content is returned, processed and forwarded instead of the received forwarding body. This is static source proof, not a new qualified test result.
- Repaired a distinct privacy edge case: Public addressing cannot override directMessage true on either envelope or embedded canonical object, including reconstructed fragment Updates. Public Delete/Tombstone behavior is preserved.
- Added four regression cases covering altered forwarding content/audience, direct-message guards and the recovery-worker canonical hand-off. They are not yet executed.
- Accumulated source findings: 10, all unqualified/undeployed. Original review coverage remains 887/1250, with 363 unreviewed.
- Native comparison and hashes: native-forwarding-comparison.json. Recorded 2026-10-02T20:57:03.806Z.
## Pass 16: progressive deeper runtime screening

- Screened the next 100 primary patches in ascending authored-change size. Coverage: 100 primary authored-change screenings: complete context for indices 0/1, otherwise unchanged context omitted; generated WordPress build output not semantically reviewed; Bonfire Hex checksums elided; Fedify documentation alignment compacted. Native comparisons remain pending.
- Closed/consolidated 47 rows and retained 53 native comparisons; consolidation is not implementation or qualification.
- Original 1,250: 987 dispositioned (78.96%), 263 still unreviewed. No earlier primary review was repeated for progress credit.
- Retained lessons include OAuth consent/client binding, RFC 9421 digest/body ownership, advisory-specific fetch and SSRF limits, actual media codecs, atomic counters and conflicts, permission-aware feeds, local moderation overlays and bounded typed orphan cleanup.
- Do not copy foreign defects: SHOW/HIDE action collisions, masked media/component build failures, host-only redirect authentication, or unbounded orphan ID loading.
- Ten accumulated source findings across 23 canonical files remain unqualified/undeployed. No application changes, tests, builds, deployment or soak were performed during this screening pass.
- The 98 circular duplicate candidates remain rejected without review credit. Full receipts and remaining queue are retained under deep-runtime-complete. Recorded 2026-10-02T21:30:41.240Z.
## Pass 17: progressively larger runtime triage (0-26)

- Coverage: 27 primary screenings: indices 0-5 all authored changes with unchanged context omitted; indices 6-26 runtime authored changes plus test titles/assertions only, excluding fixture bodies; index 21 WordPress generated build outputs explicitly omitted. This is triage, not complete native comparison or qualified test coverage.
- Closed/consolidated 14 and retained 13 native comparisons. These are not deployed changes.
- Original 1250: 1014 dispositioned (81.12%), 236 still unscreened.
- Next immutable selection cursor: 27/100. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T21:48:12.395Z; authoritative checkpoint complex-runtime-027.
## Pass 18: progressively larger runtime triage (27-59)

- Coverage: 33 primary screenings: indices 27-59 authored runtime changes with unchanged context omitted; ordinary test sections include titles and assertion lines only, not full fixture bodies. WordPress indices 38 and 40 omit generated builds; index 40 includes authored test changes. No native application edits, tests, builds, qualification or deployment in this slice. This is triage, not complete native comparison.
- Closed/consolidated 14 and retained 19 native comparisons. These are not deployed changes.
- Original 1250: 1047 dispositioned (83.76%), 203 still unscreened.
- Next immutable selection cursor: 60/100. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T21:59:24.143Z; authoritative checkpoint complex-runtime-060.
## Pass 19: progressively larger runtime triage (60-60)

- Coverage: Index 60 authored runtime changes and test purposes screened; unchanged context and full fixture bodies omitted. Matching expected-manifest implementation consolidated under the independently recorded index 58 owner. No native edits, tests, builds or deployment.
- Closed/consolidated 1 and retained 0 native comparisons. These are not deployed changes.
- Original 1250: 1048 dispositioned (83.84%), 202 still unscreened.
- Next immutable selection cursor: 61/100. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T21:59:25.115Z; authoritative checkpoint complex-runtime-061.
## Pass 20: progressively larger runtime triage (61-73)

- Coverage: Indices 61-73 authored runtime and documentation changes plus test titles/assertion lines screened. Unchanged context, full test fixture bodies and generated test snapshots omitted. The truncated index 68/69 output was recovered from immutable primary evidence; index 67 had only a seven-token filename-header elision, not omitted authored runtime. This is screening, not full patch/native proof. No application edits, tests, builds or deployment.
- Closed/consolidated 4 and retained 9 native comparisons. These are not deployed changes.
- Original 1250: 1061 dispositioned (84.88%), 189 still unscreened.
- Next immutable selection cursor: 74/100. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T22:08:44.932Z; authoritative checkpoint complex-runtime-074.
## Pass 21: progressively larger runtime triage (74-80)

- Coverage: Indices 74-80 authored runtime/documentation/dependency changes and test titles/assertion lines screened. Unchanged context, full fixture bodies and generated test snapshots omitted. Index 74 compared with the independently recorded index 68 owner, preserving its added relative-base constraint. No native application edits, qualification or deployment.
- Closed/consolidated 5 and retained 2 native comparisons. These are not deployed changes.
- Original 1250: 1068 dispositioned (85.44%), 182 still unscreened.
- Next immutable selection cursor: 81/100. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T22:08:45.737Z; authoritative checkpoint complex-runtime-081.
## Pass 22: progressively larger runtime triage (81-90)

- Coverage: Indices 81-90 authored runtime, documentation and dependency changes plus test titles/assertion lines screened. Unchanged context and full fixtures omitted. Mixed maintenance merges checked for distinct changes rather than closed by subject. No native source edit, qualification or deployment.
- Closed/consolidated 3 and retained 7 native comparisons. These are not deployed changes.
- Original 1250: 1078 dispositioned (86.24%), 172 still unscreened.
- Next immutable selection cursor: 91/100. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T22:19:13.591Z; authoritative checkpoint complex-runtime-091.
## Pass 23: progressively larger runtime triage (91-99)

- Coverage: Indices 91-99 authored runtime/documentation and test titles/assertion lines screened, with unchanged context/full fixtures omitted. Index 93's complete migration diff was screened separately; uv.lock compatibility/version lines only, artifact URLs/hashes omitted. Exact duplicate route merge consolidated under independently recorded index 90; other mixed merges retain distinct targets. No native edits, tests, builds or deployment. Complex selection 100/100 screened, not a completed implementation goal.
- Closed/consolidated 4 and retained 5 native comparisons. These are not deployed changes.
- Original 1250: 1087 dispositioned (86.96%), 163 still unscreened.
- Next immutable selection cursor: 100/100. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T22:19:14.297Z; authoritative checkpoint complex-runtime-100.
## Pass 24: progressively larger runtime triage (100-109)

- Coverage: Indices 100-109 screened from frozen primary evidence, authored runtime/documentation and test titles/assertion lines only except index 103 complete authored test and documentation. Captured fixture payloads and unchanged context omitted; index 106 recovered separately after combined-output truncation. The immutable selection preserves the previous 100 positions and appends all 163 genuinely unreconciled rows in increasing patch size. Four distinct native comparison targets retained; foreign test/lint/theme infrastructure disposed without claiming native implementation. No application edits, tests, builds or deployment.
- Closed/consolidated 6 and retained 4 native comparisons. These are not deployed changes.
- Original 1250: 1097 dispositioned (87.76%), 153 still unscreened.
- Next immutable selection cursor: 110/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T22:25:46.468Z; authoritative checkpoint large-runtime-110.
## Pass 25: progressively larger runtime triage (110-118)

- Coverage: Indices 110-118 authored runtime/documentation and test titles/assertion lines screened from frozen complete diffs; unchanged context and fixture bodies omitted. Three unused Fedify AST-linter slices closed and initial Pixelfed block-sync provider consolidated into the independently recorded reconciliation owner with explicit digest/cache/privacy constraints. Five distinct native comparison targets retained. No application edits, tests, builds, deployment or native completeness claim.
- Closed/consolidated 4 and retained 5 native comparisons. These are not deployed changes.
- Original 1250: 1106 dispositioned (88.48%), 144 still unscreened.
- Next immutable selection cursor: 119/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T22:28:59.157Z; authoritative checkpoint large-runtime-119.
## Pass 26: progressively larger runtime triage (119-123)

- Coverage: Indices 119-123 authored runtime/documentation and test titles/assertion lines screened; index 122 all changed paths/additions/removals/mode/binary markers exactly match independently screened index 121, excluding hunk locations and unchanged context. MCP-specific client management closed without inventing a native MCP feature. Native destination-bound draft and integrity-checked media comparisons retained; body ownership changes consolidated into already-recorded owner. No application edits, tests, builds or deployment.
- Closed/consolidated 3 and retained 2 native comparisons. These are not deployed changes.
- Original 1250: 1111 dispositioned (88.88%), 139 still unscreened.
- Next immutable selection cursor: 124/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T22:32:29.916Z; authoritative checkpoint large-runtime-124.
## Pass 27: progressively larger runtime triage (124-127)

- Coverage: Indices 124-127 screened. Index 124 all authored payload/file/mode/binary markers exactly match independently recorded index 123 and consolidates into its native owner. Indices 125-127 authored runtime/documentation and test titles/assertion lines screened, unchanged context/fixtures omitted. Scheduled lifecycle and alternate-chain security comparisons retained; unused MCP SQL explorer closed. Index 128 reader reported split required with no primary content emitted and remains unreconciled. No source edits, tests, builds, deployment or native vulnerability claim.
- Closed/consolidated 2 and retained 2 native comparisons. These are not deployed changes.
- Original 1250: 1115 dispositioned (89.20%), 135 still unscreened.
- Next immutable selection cursor: 128/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T22:34:29.397Z; authoritative checkpoint large-runtime-128.
## Pass 28: progressively larger runtime triage (128-140)

- Coverage: Indices 128-129 authored runtime additions/removals screened previously, with index 128 split across all file parts and index 129 test titles/assertions rather than fixture bodies. Indices 130-140 excluded using complete primary changed-file footprints confined to unused foreign translations, Go tests, or Fedify AST-linter components; their runtime bodies are not claimed reviewed or proof of native correctness. Reordered immutable queue preserves all commit identities and the prior reviewed prefix. Exact authored payload equality also established for index 134. No application edit, qualification, deployment, or native vulnerability claim.
- Closed/consolidated 11 and retained 2 native comparisons. These are not deployed changes.
- Original 1250: 1128 dispositioned (90.24%), 122 still unscreened.
- Next immutable selection cursor: 141/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T22:46:28.658Z; authoritative checkpoint final-tiered-141.
## Pass 29: progressively larger runtime triage (141-146)

- Coverage: Indices 141-144 authored runtime/docs and test titles/assertions screened; index 142 additionally has exact authored payload equality with 141. Index 145 full file footprint and complete smoke-script additions only: remaining infrastructure scripts are not claimed reviewed. Index 146 all authored runtime and tests screened, excluding generated build artifacts and unchanged context. Gateway identity cases consolidate into a previously recorded non-circular native authority owner. Three distinct comparison targets retained; foreign JSON:API implementation excluded. No application edit, tests, build, deployment, or native vulnerability claim.
- Closed/consolidated 3 and retained 3 native comparisons. These are not deployed changes.
- Original 1250: 1134 dispositioned (90.72%), 116 still unscreened.
- Next immutable selection cursor: 147/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T22:49:29.448Z; authoritative checkpoint final-tiered-147.
## Pass 30: progressively larger runtime triage (147-151)

- Coverage: Indices 147-149 authored runtime/docs and test titles/assertions screened. Index 150 authored view/cache/runtime additions and tests screened; output omitted unchanged context and a small repeated removed-template portion, so full patch coverage is not claimed. Index 151 config additions screened, foreign gettext bodies and API-coverage inventory omitted; before-send callback implementation is absent from this primary patch. Three irrelevant or overlapping targets closed/consolidated and two native comparisons retained. No source edit, tests, build, deployment, or native correctness claim.
- Closed/consolidated 3 and retained 2 native comparisons. These are not deployed changes.
- Original 1250: 1139 dispositioned (91.12%), 111 still unscreened.
- Next immutable selection cursor: 152/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T22:52:23.132Z; authoritative checkpoint final-tiered-152.
## Pass 31: progressively larger runtime triage (152-155)

- Coverage: Indices 152 and 154 authored runtime/docs and test titles/assertions screened. Index 153 all prior authored sections exactly match 152, with its only additional authored Cloudflare fixture-test changes screened separately. Index 155 complete 43-file footprint is confined to unused foreign JsonApiKit code/specs; body-level/native correctness coverage is not claimed. Diagnostic overlap consolidated into a previously recorded owner; actor-alias repair retained. No source edits, qualification or deployment.
- Closed/consolidated 3 and retained 1 native comparisons. These are not deployed changes.
- Original 1250: 1143 dispositioned (91.44%), 107 still unscreened.
- Next immutable selection cursor: 156/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:00:30.428Z; authoritative checkpoint final-tiered-156.
## Pass 32: progressively larger runtime triage (156-165)

- Coverage: Remaining easy exclusions moved ahead without changing the reviewed prefix or commit membership. Three unused JsonApiKit changes and one foreign AST-linter package change excluded using complete primary file scope. Fedify Temporal consumer-check authored configuration/script changes screened, locks omitted; its merge has exact authored payload equality. WordPress package manifest/style changes screened, generated bundles and lockfile omitted. Three Pixelfed assistant-document/tooling changes checked for absence of application code, with boost/composer authored changes screened and instruction bodies treated as data. Mixed Pixelfed merges with real account/media/security code remain unresolved, not excluded by subject. No native source edits, tests, build, deployment, or body-level/security-proof claims for excluded foreign subsystems.
- Closed/consolidated 10 and retained 0 native comparisons. These are not deployed changes.
- Original 1250: 1153 dispositioned (92.24%), 97 still unscreened.
- Next immutable selection cursor: 166/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:00:33.038Z; authoritative checkpoint final-easy-166.
## Pass 33: progressively larger runtime triage (166-166)

- Coverage: Authored runtime and documentation changes plus test titles/assertions screened. Fixture bodies and unchanged context omitted. Native verified-document invariant was statically compared previously under 95410a7792151750f152e01dd6415bc819845fe8; that is not executed qualification or deployment. Stored-null versus missing-cache semantics still need native comparison; unused symbol collection registries and foreign AST lint helpers are not native implementation proposals.
- Closed/consolidated 0 and retained 1 native comparisons. These are not deployed changes.
- Original 1250: 1154 dispositioned (92.32%), 96 still unscreened.
- Next immutable selection cursor: 167/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:07:40.138Z; authoritative checkpoint final-easy-167.
## Pass 34: progressively larger runtime triage (167-170)

- Coverage: 167 authored runtime/docs and test assertions; 168 authored build configuration plus test assertions, not fixture or integration-test body review; 169 authored runtime in two parts plus test assertions; 170 authored Python/SQL/migration/SCSS/templates with generated styles.css omitted and the truncated CLI/SQL/listing-route output gap recovered explicitly. No executed native qualification or deployment.
- Closed/consolidated 2 and retained 2 native comparisons. These are not deployed changes.
- Original 1250: 1158 dispositioned (92.64%), 92 still unscreened.
- Next immutable selection cursor: 171/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:10:24.070Z; authoritative checkpoint final-easy-171.
## Pass 35: progressively larger runtime triage (171-173)

- Coverage: 171 authored runtime and test assertions. 172 complete manifest/test-only changed-file footprint, manifest and visible authored test migration deltas; large test output was truncated and is not full body review, pnpm lock omitted. 173 authored styles/config/routes/sidebar/plugin runtime in two parts plus system-test assertions; unrelated test helper internals and fixture bodies omitted. No native execution or deployment.
- Closed/consolidated 1 and retained 2 native comparisons. These are not deployed changes.
- Original 1250: 1161 dispositioned (92.88%), 89 still unscreened.
- Next immutable selection cursor: 174/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:12:59.892Z; authoritative checkpoint final-easy-174.
## Pass 36: progressively larger runtime triage (174-176)

- Coverage: 174 authored runtime/docs and test assertions. 175 independent primary checked against 174: 19 file sections exactly equal in authored payload, zero missing baseline sections; two changelog fragments differ only in DNS cancellation wording and were read explicitly. Equality excludes unchanged context/hunk coordinates and is not full runtime equivalence proof. 176 authored PHP/templates/styles/docs/editor/shared hooks in two parts, test assertions, generated build artifacts omitted. No native qualification/deployment.
- Closed/consolidated 2 and retained 1 native comparisons. These are not deployed changes.
- Original 1250: 1164 dispositioned (93.12%), 86 still unscreened.
- Next immutable selection cursor: 177/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:16:31.385Z; authoritative checkpoint final-easy-177.
## Pass 37: progressively larger runtime triage (177-178)

- Coverage: 177 complete 78-file footprint and authored dropdown/dialog JS/CSS plus visible test titles/assertions; template bodies omitted, a small test-assertion output gap was not recovered and is not full test review. 178 complete 34-file footprint, all files except db/structure.sql belong to the unused discourse-data-explorer plugin; the authored schema exception was read and only adds that plugin's tags/mapping tables, indexes and migration row. No native qualification/deployment.
- Closed/consolidated 1 and retained 1 native comparisons. These are not deployed changes.
- Original 1250: 1166 dispositioned (93.28%), 84 still unscreened.
- Next immutable selection cursor: 179/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:18:42.823Z; authoritative checkpoint final-easy-179.
## Pass 38: progressively larger runtime triage (179-180)

- Coverage: 179: complete footprint and authored Python, JS, SCSS, configuration and installation changes screened, including recovery of the prior post/routes and shared/post output gap. Template bodies, generated CSS, font/sample binaries and full test setup omitted. 180: all authored non-localization runtime changes and visible test assertions screened; translations and full test fixtures omitted. These are upstream screening dispositions, not completed native comparisons, qualification or deployment.
- Closed/consolidated 0 and retained 2 native comparisons. These are not deployed changes.
- Original 1250: 1168 dispositioned (93.44%), 82 still unscreened.
- Next immutable selection cursor: 181/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:27:23.848Z; authoritative checkpoint final-easy-181.
## Pass 39: progressively larger runtime triage (181-187)

- Coverage: 181: authored runtime recovered after combined-output truncation and test assertions screened, not full test fixtures. 182: complete footprint, visible packaging/controllers/jobs/inbox/observer/configuration and test assertions screened; central service/delivery output gap remains explicitly deferred under the existing BlockSync owner. Exact equality was not established and is not claimed. 183: complete footprint, Markdown extraction, bounded atomic repository write service and recovered client batch/render modules screened; routers, templates and remaining service/test bodies deferred. 184: all authored editor and validator runtime recovered and screened, tests omitted. 185: complete 76-file footprint is confined to unused Discourse migration tooling; no full body review claimed. 186: authored generator exception handling screened; generated snapshots and fixtures omitted. 187: all authored configuration/Mix changes screened; localization bodies omitted. No application qualification or deployment.
- Closed/consolidated 4 and retained 3 native comparisons. These are not deployed changes.
- Original 1250: 1175 dispositioned (94.00%), 75 still unscreened.
- Next immutable selection cursor: 188/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:30:57.852Z; authoritative checkpoint final-easy-188.
## Pass 40: progressively larger runtime triage (188-188)

- Coverage: Maintenance-merge footprint and selected authored federation, signature, URL/document loading, PostgreSQL queue/cache and vocabulary generator changes screened. Property/type/WebFinger output gap recovered. Framework adapters, CLI, Cloudflare harness, fixture internals, manifests/lockfiles and generated snapshots remain deferred or foreign. This is not a full patch-level native audit or qualification.
- Closed/consolidated 0 and retained 1 native comparisons. These are not deployed changes.
- Original 1250: 1176 dispositioned (94.08%), 74 still unscreened.
- Next immutable selection cursor: 189/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:34:09.135Z; authoritative checkpoint final-easy-189.
## Pass 41: progressively larger runtime triage (189-193)

- Coverage: 189-191: overlapping authored runtime sections compared with exact repeated sections identified where available; differing queue/cache, vocabulary and loader integrations retained. Combined output gaps and adapter/CLI/harness/fixture/lock/generated bodies are not claimed reviewed. 192: complete dependency footprint classified, authored go.mod and visible vendored changelog portions screened; unused Go vendor bodies and truncated changelog omitted. 193: authored dispatcher/outbox/inbox/event-stream runtime and visible test assertions screened from the progressive reader; full fixtures omitted. No native qualification/deployment.
- Closed/consolidated 4 and retained 1 native comparisons. These are not deployed changes.
- Original 1250: 1181 dispositioned (94.48%), 69 still unscreened.
- Next immutable selection cursor: 194/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:34:10.234Z; authoritative checkpoint final-easy-194.
## Pass 42: progressively larger runtime triage (194-198)

- Coverage: 194: proof/cache/generator authored runtime and visible assertions screened; docs, generated snapshots and test vectors omitted. 195: authored portable-key deadline implementation and assertion names screened, fixtures omitted. 196: authored runtime recovered after output truncation; full tests omitted. 197: forwarding runtime screened but the handler/get-forwarding-keys output gap remains on the existing harder comparison. 198: admin controller/provider/widget lifecycle and recovered standalone test component screened; localization and full test bodies not systematically reviewed. No native qualification or deployment.
- Closed/consolidated 4 and retained 1 native comparisons. These are not deployed changes.
- Original 1250: 1186 dispositioned (94.88%), 64 still unscreened.
- Next immutable selection cursor: 199/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:36:28.359Z; authoritative checkpoint final-easy-199.
## Pass 43: progressively larger runtime triage (199-200)

- Coverage: 199: authored portable routing runtime, documentation and visible assertions screened, fixture bodies omitted. 200: authored Tombstone dispatcher, handler and middleware changes plus visible assertions screened; generated vocabulary and fixture bodies omitted. These are initial dispositions, not native comparisons, qualification or deployment.
- Closed/consolidated 1 and retained 1 native comparisons. These are not deployed changes.
- Original 1250: 1188 dispositioned (95.04%), 62 still unscreened.
- Next immutable selection cursor: 201/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:49:00.876Z; authoritative checkpoint final-easy-201.
## Pass 44: progressively larger runtime triage (201-209)

- Coverage: 201: seven authored runtime sections match the already recorded Tombstone owner exactly; no whole-patch equality claim. 202: authored key-owner snapshot runtime screened, tests and fixtures omitted. 203/204: three authored package runtime sections match exactly; runtime recovered after an earlier output gap. 205: complete file footprint confirms a single authored runtime file already screened; origin-semantics documentation and selected assertions recovered, captured interop bodies omitted. 206/207: sender-gateway provenance and forwarding runtime screened; the earlier handler setup output gap remains deferred, and one portable-owner predicate differs so no whole-patch equality is claimed. 208: authored scoped key-cache and proof runtime screened, fixtures omitted. 209: authored signature-cap runtime, documentation and visible test assertions screened, test bodies omitted. No native qualification or deployment.
- Closed/consolidated 7 and retained 2 native comparisons. These are not deployed changes.
- Original 1250: 1197 dispositioned (95.76%), 53 still unscreened.
- Next immutable selection cursor: 210/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-02T23:49:01.677Z; authoritative checkpoint final-easy-210.
## Pass 45: progressively larger runtime triage (210-215)

- Coverage: 210: complete test/fixture-only footprint, interop documentation and selected assertions screened; captured bodies omitted. 211: all authored package runtime recovered after output truncation, test bodies omitted. 212: complete footprint and authored app/role-guard runtime screened; harness bodies were not systematically reviewed. 213/215: all authored package runtime screened, test bodies omitted. 214: two authored sections match 209 exactly; two differ and remain deferred under the existing comparison. No native qualification or deployment.
- Closed/consolidated 5 and retained 1 native comparisons. These are not deployed changes.
- Original 1250: 1203 dispositioned (96.24%), 47 still unscreened.
- Next immutable selection cursor: 216/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-03T00:11:43.386Z; authoritative checkpoint final-easy-216.
## Pass 46: progressively larger runtime triage (216-224)

- Coverage: 216: seven authored runtime sections exactly match the screened 215 implementation. 217/218: complete runtime footprints and exact equality of seven selected authored sections established; complete dispatcher bodies remain for the owner comparison. 219/222: all authored package runtime screened. 220: seven sections match 219, differing context body deferred. 221: complete 55-file release/documentation footprint, no authored runtime change. 223: all six authored PHP runtime sections screened, tests and templates omitted. 224: complete seven-runtime-file footprint, full WebFinger and lookup bodies explicitly reserved for the harder pass. No native qualification or deployment.
- Closed/consolidated 7 and retained 2 native comparisons. These are not deployed changes.
- Original 1250: 1212 dispositioned (96.96%), 38 still unscreened.
- Next immutable selection cursor: 225/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-03T00:11:44.622Z; authoritative checkpoint final-easy-225.
## Pass 47: progressively larger runtime triage (225-237)

- Coverage: 225: six runtime sections match 224, differing WebFinger body deferred. 226/228/230/231/232/235/237: complete authored footprints screened; large runtime/proof bodies reserved for harder comparisons, not represented as fully read. 227: prior JSON:API runtime screening completed with the two remaining resource-spec changes; foreign framework only. 229: shared limiter, IP resolution, interaction and OAuth authorization bodies screened; remaining controllers deferred. 233: three sections match 231, two differ. 234: eight sections match 232, one differs. 236: authored provider/config/model/backfill/UI changes selected and read, but TVDB helper output was partially truncated; captured HTTP responses and translations omitted, missing helper coverage retained. No native qualification or deployment.
- Closed/consolidated 10 and retained 3 native comparisons. These are not deployed changes.
- Original 1250: 1225 dispositioned (98.00%), 25 still unscreened.
- Next immutable selection cursor: 238/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-03T00:11:45.945Z; authoritative checkpoint final-easy-238.
## Pass 48: progressively larger runtime triage (238-248)

- Coverage: 238: nine authored sections match 237, three differ and are deferred. 239/242/243/247: all authored package runtime changes screened, tests/generated snapshots omitted. 240/241: complete footprints and nine matching authored sections; six differing bodies and the large lifecycle implementation remain deferred. 244: all authored app and security-template changes screened, assistant configuration and docs treated only as data, tests omitted. 245: authored non-CLI inspector changes screened, full CLI bodies deferred; 246 has twelve matching runtime sections and a differing diagnostic body. 248: complete authored migration and schema changes screened, generated snapshot omitted. No native qualification or deployment.
- Closed/consolidated 9 and retained 2 native comparisons. These are not deployed changes.
- Original 1250: 1236 dispositioned (98.88%), 14 still unscreened.
- Next immutable selection cursor: 249/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-03T00:11:47.464Z; authoritative checkpoint final-easy-249.
## Pass 49: progressively larger runtime triage (249-262)

- Coverage: 249: both authored migration/schema sections match screened 248 exactly; generated snapshot and release bookkeeping omitted. 250: complete footprint, full differing bodies deferred. 251/252: twelve selected authored sections match exactly, but full signed-child implementation remains in the harder task. 253: all eight authored runtime sections screened; docs/tests/snapshots omitted. 254: earlier authored runtime screening retained; assistant instructions are data, not policy. 255/256: four authored sections screened and exactly matching. 257/259/260/262: complete authored footprints and selected overlap metadata screened, complete dereference/chain bodies reserved for harder review; 260 adds a request body difference. 258: full mixed footprint and six maintenance/media/migration bodies screened, remaining authored bodies deferred. 261: complete 712-line portable-collection trust implementation screened; other authored bodies and tests deferred. All 1250 original commits now have an initial disposition, not a completed native comparison. Next passes use native-pass-routing-final-easy-263.json. No global qualification, deployment or goal-completion claim.
- Closed/consolidated 13 and retained 1 native comparisons. These are not deployed changes.
- Original 1250: 1250 dispositioned (100.00%), 0 still unscreened.
- Next immutable selection cursor: 263/263. Do not repeat screened primary changes.
- Accumulated source findings: 10, unchanged and unqualified/undeployed. No new app edit, test, build, deployment or browser soak in this batch.
- Recorded 2026-10-03T00:11:48.852Z; authoritative checkpoint final-easy-263.









































































<!-- end of UPSTREAM_MATRIX_TIERED_PASSES_2026-10-02.md -->


## Native scope pass 1 (2026-10-03T00:30:36.396Z)

Original 1,250: 787 closed/consolidated, 463 retained, zero initially unscreened. This pass reviewed 31 retained rows and closed/consolidated 26. Scope evidence is saved in native-shared-resolution-deltas.json, bonfire-pin-scope-evidence.json and native-scope-decisions-001.json. The unused component pin closures do not assert review of the component histories or close other runtime findings. Dotenv is routed to one owning-consumer task; real shared lock gaps are retained rather than dismissed.

No application code changed in this pass. Ten existing findings across 23 files remain unqualified and undeployed. The active goal still requires native implementations, dependency/vendor security work, consolidated qualification, B-to-A deployment and the requested all-page browser/backend soak.


## Native protocol boundary finding (2026-10-03T00:39:34.6985114Z)

- Original 1,250 dispositions remain 787 closed/consolidated and 463 retained.
- Five retained Nostr specification patches were read in full. New event-kind table entries and NIP-39 external proof rules must not be discarded as mere prose. NIP-86/43 administrative methods are optional and not advertised in the native supported NIP list; no remote administration feature was added or conformance completion claimed.
- Native relay information, relay socket, moderation and profile-extension modules were read once and frozen under native-nostr-scope-snapshots. Native identity proof verification and ephemeral gift-wrap handling remain separate unfinished comparisons.
- Staged UF-NOSTR-RELAY-UTF8-BOUNDS: a byte prefix could split a multibyte character and break subsequent JSON encoding. The source repair drops only an incomplete suffix, retains the original byte limits and adds two regression cases. Canonical BE CHANGELOG.md records it. No FE runtime change was necessary in this pass.
- Source findings now total 11 across 25 guarded files, unqualified and undeployed. Consolidated strict qualification, dependency/vendor security work, B-to-A deployment and the requested all-page browser/backend soak remain required. Goal remains active and incomplete.

## Native API/UI pass: native-api-ui-001

Checkpoint UTC: 2026-10-03T01:02:35.828Z. Original 1,250: 793 closed/consolidated and 457 retained. Entire ledger: 1,412 rows, 907 closed and 505 open (463 assessment, 42 qualification).

Seven native comparisons are recorded, not twenty-two completed native assessments. Six close already-covered or peer-only behavior, or consolidate documentation into an explicitly open gateway owner. One thread-content comparison becomes staged qualification work.

Two actual FE findings are implemented: stale truncation/translation transitions in both status renderers, and ineffective script/iframe removal under the real HTML parser replacement contract. Twelve new regression cases are unexecuted; ordinary markup, links and native media players remain supported. Canonical FE changelog is updated.

There are thirteen staged source findings across thirty guarded files. No strict qualification, deployment or browser soak is claimed. Continue increasingly difficult native comparisons, then consolidated dependency/vendor/security qualification, B-to-A rollout and every accessible page ten-minute browser/backend soak.

## Native API/UI pass: native-api-ui-002

Checkpoint UTC: 2026-10-03T01:22:15.733Z. Original 1,250: 798 closed/consolidated, 452 retained. Entire ledger: 1412 rows, 912 closed and 500 open (456 assessment, 44 qualification).

Eight native comparisons recorded: five peer-only/already-covered exclusions, two implemented BE findings awaiting qualification, and one SSO policy comparison retained in the harder trust-boundary pass.

- UF-BOOKMARK-CURRENT-VISIBILITY: Recheck both bookmark envelope and object access using one current follow list; paginate through fetched boundaries even when entries are hidden. 4 new unexecuted regression cases.
- UF-EVENT-LOCATION-EDIT-PRESENCE: Preserve an omitted event place while retaining explicit null clearing and resolved replacement behavior. 4 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 15 source findings are staged across 34 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Run eight new bookmark access/pagination and local event-location update regressions during consolidated qualification.
- Evaluate the broader event partial-edit contract: OpenAPI marks start_time optional while the current event draft requires a DateTime. The location-presence repair does not claim that all partial-event requests are implemented.

## Native API/UI pass: native-api-ui-003

Checkpoint UTC: 2026-10-03T01:53:26.288Z. Original 1,250: 804 closed/consolidated, 446 retained. Entire ledger: 1412 rows, 918 closed and 494 open (449 assessment, 45 qualification).

Three source repairs: literal local-host account resolution, independent dislike totals and resilient optional list viewport caching. Six straightforward native comparisons closed; one implementation awaits qualification; trust/runtime/stateful findings retained in their proper later passes.

- UF-LITERAL-LOCAL-HANDLE-HOST: Compare whole literal local hosts, normalize one leading at sign, preserve exact remote handles and never qualify a bare remote alias as local. 7 new unexecuted regression cases.
- UF-DISLIKE-COUNTER-TOTAL: Display the dislike count rather than the unrelated favourites count, including singular and zero-count behavior. 3 new unexecuted regression cases.
- UF-OPTIONAL-SCROLL-CACHE: Validate cached viewport shape and finite values; tolerate optional storage failures on mount/cleanup; avoid an undefined shared cache key and cancel pending viewport sampling on unmount. 21 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 18 source findings are staged across 42 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Run the 31 new local-handle, counter and optional-cache regressions in consolidated qualification; do not claim they passed before execution.
- The new storage integration mock callbacks need explicit this: Storage typing if strict TypeScript does not infer it. This self-authored harness concern is disclosed and not counted as qualified.
- Qualify actual Virtuoso mount timing; use settled content assertions where rendering is asynchronous rather than hiding warnings or replacing the actual component.
- Native Lexical autosuggest cleanup uses the wrong capture flag, accepts a failed range position via a null check and has stale listener dependencies. Implement and regress these lifecycle paths in the stateful pass.
- Changing scrollKey within an already-mounted list has separate effect/ref ownership concerns. The optional-cache repair does not claim route-key lifecycle reconciliation.
- Recover primary/native evidence for the 28 legacy non-original Stage2 rows with null PrimaryPath rather than sorting them as zero-size changes or counting them closed.
- Keep shared OTP runtime, DNS/private-destination classification, shared signed-fetch deadlines, raw-body authentication, authenticated block-sync and reported-object deletion as real retained behavior contracts.

## Native API/UI pass: native-api-ui-004

Checkpoint UTC: 2026-10-03T02:36:55.649Z. Original 1,250: 809 closed/consolidated, 441 retained. Entire ledger: 1412 rows, 923 closed and 489 open (441 assessment, 48 qualification).

Thirty small-primary comparisons triaged; five narrow native/fixture decisions closed; three concrete source findings staged without qualification or deployment claims.

- UF-APPLICATION-SETTINGS-COHERENCE: Read authoritative application settings and merge row-locked patches against current JSON; preserve all applications, invalidate after commit and avoid unchanged user writes. 6 new unexecuted regression cases.
- UF-ACCOUNT-SEARCH-CONTINUATION: Cast bounded account-only offsets, emit existing search continuation links and provide deterministic final ranking order for equal matches. 4 new unexecuted regression cases.
- UF-EVENT-DETAILS-LOCATION-LAYOUT: Keep event descriptions and metadata shrinkable/wrapping, give external links stable keys and non-nested controls, and accept valid zero coordinates only when the complete pair is usable. 24 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 21 source findings are staged across 53 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Qualify all accumulated source findings only after the implementation batches, then strict lint, dependency/vendored/security qualification, B-to-A HA deployment and full ten-minute page/backend soak. No production test posts/follows/reactions/accounts/tokens.
- Account-only continuation now supports existing FE next links, but FASP top-user ranking that changes across offsets remains a harder consistency comparison; do not claim every protocol search page is stable.
- Application settings stale-caller regression tests are not a substitute for real concurrent transaction and cross-node qualification. Confirm indexed authoritative reads and no-op telemetry against the actual runtime.
- Event coordinate regressions cover 24 inputs; narrow viewport wrapping, zero-coordinate map modal operation and event route/fetch lifecycle remain browser/workflow qualification tasks.
- The 28 legacy stage-2 rows with missing primary paths are not part of the original 1250 and require primary-evidence recovery, not subject-only closure.
- Keep the disclosed previous storage-test this-typing concern in qualification; do not silently treat it as already tested or repaired.

## Native API/UI pass: native-api-ui-005

Checkpoint UTC: 2026-10-03T03:08:43.319Z. Original 1,250: 816 closed/consolidated, 434 retained. Entire ledger: 1412 rows, 930 closed and 482 open (432 assessment, 50 qualification).

Twenty-four complete peer diffs triaged; seven narrow native comparisons closed; three source findings staged with 23 unexecuted regression tests and explicit deeper/runtime follow-ups.

- UF-PUSH-SUBSCRIPTION-DELIVERY-LIFECYCLE: Keep valid push subscriptions on delivery errors; queue independent secret-free child deliveries with bounded retry/backoff/job age, preserve completed child uniqueness during parent retries, force public HTTPS at the transport boundary and let transient database exceptions retry. 11 new unexecuted regression cases.
- UF-ABOUT-LOCALE-REQUEST-WORKFLOW: Switch About languages without home navigation, maintain honest keyed loading/results, exclude obsolete completion and avoid absent-locales effect refetches. 6 new unexecuted regression cases.
- UF-REPLY-PARTICIPANTS-KEYBOARD-CONTROL: Use native button semantics for additional reply participants in both legacy and schema post renderers, preserving established appearance and modal arguments. 6 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 24 source findings are staged across 64 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Implementation remains ahead of consolidated qualification: do not claim tests, strict lint, latest dependency/vendored/security checks, HA B-to-A deployment or full ten-minute accessible-page/browser/backend soak passed.
- Web Push qualification must prove actual WebPushEncryption adapter wiring and current Oban unique states/runtime behavior, not only mocked transport responses. Verify all queue inserts, per-recipient HTTP results and max-attempt/runtime retry configuration.
- Concurrent expired-endpoint retirement still uses inherited Repo.delete!: test idempotency when two notification deliveries retire the same subscription, then repair the confirmed race before deployment.
- The push expiry bound currently measures child delivery-job age; separately qualify old parent backlog behavior before claiming notification-age expiry or quiet backlog handling.
- Raw push transport/exception inspection remains in the inherited logging path and must be compared under the retained job-diagnostic secret-redaction security finding.
- The minimally adapted existing push impl test still needs the project purpose/footer documentation convention during strict qualification; do not claim a clean formatting gate.
- About workflow tests isolate the footer and networking. Qualify actual configured Navlinks, locale route transitions, narrow layout and browser warnings on the real app before calling the page complete.
- Keep direct-conversation participant labels/counts separate from the now-staged reply more-button accessibility repair; no author-to-You workflow proof is claimed.

## Native API/UI pass: native-api-ui-006

Checkpoint UTC: 2026-10-03T03:32:22.490Z. Original 1,250: 826 closed/consolidated, 424 retained. Entire ledger: 1412 rows, 940 closed and 472 open (422 assessment, 50 qualification).

Read 24 additional primary source patches, close nine bounded native comparisons, and consolidate one earlier wrapper into its still-open response-contract owner. Finish the previously disclosed push endpoint-retirement and stale-parent/backlog-age source refinements. Twenty-four source findings remain staged, not qualified or deployed. Six new regression cases are unexecuted; their fixed public-key fixture has a disclosed typo requiring correction before qualification.



Canonical BE/FE changelogs updated. 24 source findings are staged across 65 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Disclosed fixture defect: delivery_lifecycle_test.exs p256dh has an extra H in IP7GmHhH1SMK; the known fixture is IP7GmHh1SMK. Correct before running/counting these six new cases. No test has run and no production artifact contains this test fixture.
- Existing UF-PUSH-SUBSCRIPTION-DELIVERY-LIFECYCLE strengthened: retirement compares stored ID, endpoint, and credentials, and delivery expiry applies to both job timestamps and original notification timestamps. Parent jobs cannot create a fresh delivery window for stale work. These refinements still require focused qualification.
- Preserve transient/authentication HTTP failure subscriptions; confirm runtime WebPush adapter wiring, Oban uniqueness/max-attempt behavior, and no duplicate successful endpoint deliveries during retries.
- Internal push exception/transport diagnostics still need secret-safe reason extraction. Production response redaction is not evidence of log secrecy.
- CounterCache is the remaining per-instance status-count comparison owner; native global aggregates are not enough to close it.
- The 22 surviving Stage-1 rows are already-retained protocol, security, shared-dependency, localization, or missing-primary tasks, not obvious unrelated version-only changes. Their harder-pass routing should be corrected without claiming new patch review.
- Run consolidated tests/lint/security/dependency qualification only after implementation batches finish, then deploy HA B-to-A and perform the authorized page/browser/backend soak. No production test posts, follows, reactions, DMs, accounts, or tokens.

## Native API/UI pass: native-api-ui-007

Checkpoint UTC: 2026-10-03T04:02:09.462Z. Original 1,250: 831 closed/consolidated, 419 retained. Entire ledger: 1412 rows, 945 closed and 467 open (414 assessment, 53 qualification).

Reviewed 23 primary source patches and one generated Bonfire reference-set delta. Closed five bounded native comparisons; retained 16 deeper comparisons and moved three new native repairs to qualification. Twenty-seven findings are staged, not qualified or deployed. Added 25 unexecuted regression cases and corrected the previously disclosed push fixture typo; no tests were run.

- UF-CLIPBOARD-DELIVERY-WORKFLOW: Wait for successful clipboard delivery, fall back on permission/API failures, and report honest profile copy results without unhandled expected rejection. 8 new unexecuted regression cases.
- UF-PROFILE-SUBPAGE-IDENTITY: Identify the owner of follower/following pages using their native protocol address and retain loading/route-change boundaries. 12 new unexecuted regression cases.
- UF-HASHTAG-BATCH-NORMALIZATION: Normalize and deduplicate bulk hashtag names, avoid empty transactions, ignore malformed optional entries, and reject wrong-shaped outer inputs with an ordinary error. 5 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 27 source findings are staged across 74 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- The previously disclosed push lifecycle fixture typo was corrected to the known p256dh value in this batch. The six lifecycle cases remain unexecuted; the old append-only warning is historical, not a remaining typo.
- Run the new clipboard, profile subpage, and hashtag cases during consolidated qualification; use actual browser/router behavior rather than tests alone for workflow closure.
- Bonfire reference-set analysis is not implementation review: inspect the 14 newly linked component patches before closing that row.
- Retained comparisons require native caller/consumer evidence. Generic helpers or unrelated prefix fixes are not enough to close security, privacy, moderation, Worlds identity, or registration workflows.

## Native API/UI pass: native-api-ui-008

Checkpoint UTC: 2026-10-03T04:12:47.113Z. Original 1,250: 837 closed/consolidated, 413 retained. Entire ledger: 1412 rows, 951 closed and 461 open (408 assessment, 53 qualification).

Reviewed 16 complete additional primary patches and compared native push ownership, filter contracts, search eligibility, display-name rendering, DNS rejection, and notification creation. Closed six bounded comparisons, retained ten deeper native workflows, and staged one newly discovered notification optional-content crash repair with 14 unexecuted cases. Twenty-eight findings remain unqualified and undeployed; this is not overall completion.

- UF-NOTIFICATION-OPTIONAL-CONTENT: Keep active notification content filters from crashing on specialized objects with missing or non-text optional content; retain matching text, own-author, unavailable-object, and inactive-pattern behavior. 14 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 28 source findings are staged across 76 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Run 14 new notification content cases during consolidated qualification. No production notification or post was created to test this repair.
- Ten retained rows now have harder native-owner scopes; do not restart their already-read primary patches after compaction.
- Remote-pin batching must not copy the peer empty-snapshot early return or erase valid pins after a partial failed fetch. Establish native completeness and trust boundaries first.
- Native BE received the notification repair and changelog entry; FE source/changelog remain at checkpoint007 because this batch has no FE source change.

## Native API/UI pass: native-api-ui-009

Checkpoint UTC: 2026-10-03T04:45:43.494Z. Original 1,250: 839 closed/consolidated, 411 retained. Entire ledger: 1412 rows, 953 closed and 459 open (405 assessment, 54 qualification).

Reviewed 19 complete additional primary source patches and one generated reference-set delta. Closed two bounded already-native lessons; staged content-warning keyboard/focus and announcement reaction/chronology/page-bound repairs with 32 unexecuted cases. Fourteen complex native comparisons and three workflow comparisons retain explicit open questions. Thirty staged findings remain unqualified and undeployed; this is not overall completion.

- UF-CONTENT-WARNING-KEYBOARD-BOUNDARY: Plain Enter no longer implicitly submits from the content-warning field; suggestion and IME ownership are preserved and warning removal restores body-editor focus. 8 new unexecuted regression cases.
- UF-ANNOUNCEMENT-CACHE-AND-PAGE-IDENTITY: Announcement reaction updates keep one entry per name, repair legacy duplicates, safely handle absent cache and route values, order full timestamps and keep accessible carousel selection in range. 24 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 30 source findings are staged across 83 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Continue remaining native comparisons in increasing difficulty; these 20 rows are not a restart of the original 1,250 and the two bounded closures do not claim production verification.
- Qualify all staged repairs together after implementation: link refreshed dependencies, strict lint/compile, regression suites, vendored/shared dependency security checks, B-to-A deployment and complete browser/backend soak remain pending.
- Establish #soapbox portal bootstrap for the eight new real-AutosuggestInput keyboard fixtures and exercise full-composer warning removal/focus in qualification before counting them as passing.
- Announcement reaction/cache and carousel repairs do not complete account/version-scoped dismissal, unread acknowledgement, or rollback reconciliation with interleaved streamed counts; the source row remains open for those owners.
- Bonfire generated note adds 223 linked references, not 223 reviewed source commits; resolve implementation scope and dates without silently expanding the frozen corpus.
- Recover actual primary evidence for 28 legacy Stage-2 rows with null PrimaryPath before their comparison or closure; do not sort absent patch sizes as easy zero-line changes.

## Native API/UI pass: native-api-ui-010

Checkpoint UTC: 2026-10-03T05:45:18.656Z. Original 1,250: 842 closed/consolidated, 408 retained. Entire ledger: 1412 rows, 956 closed and 456 open (401 assessment, 55 qualification).

Twenty short primary comparisons: nineteen complete source patches plus authored WordPress configuration/SCSS, not its generated bundles; Bonfire PO reference changes are not runtime lessons. Three bounded native comparisons closed, four substantive repairs staged with 101 new regression cases, difficult owners retained. No application tests, lint, deployment or browser soak executed.

- UF-STANDARD-ACTOR-PROFILE-IDENTITY: Require the five standard ActivityStreams actor-profile object identities to match the Update actor, including type arrays, without equating content ownership with actor identity. 17 new unexecuted regression cases.
- UF-MFA-CONFIRMATION-INPUT-STATE: Reject absent TOTP setup and malformed/bounded confirmation inputs before dereferencing pending state or generating recovery codes; preserve cryptographic failure and valid confirmation behavior. 18 new unexecuted regression cases.
- UF-REQUEST-DIGEST-CLIENT-ERROR: Reject unsupported legacy Digest algorithms with Plug.BadRequestError (HTTP 400), retaining SHA-256 computation, invalid-content-digest rejection and parser continuation/413 ownership. 6 new unexecuted regression cases.
- UF-MOBILE-COMPOSER-ROUTE-OWNERSHIP: Keep ordinary mobile posting on native timelines and target ID/slug group routes through their own resolvers, without unrelated composer actions on settings/admin/Worlds forms or unresolved-group fallback. 60 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 34 source findings are staged across 93 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Run the consolidated suite only after the chosen implementation batches: 101 new cases in checkpoint010 plus previous staged tests are not yet executed.
- Do not collapse actor and specialized Worlds type names: unknown Project/Library/etc actor-vs-content classification and Update side-effect ownership remain open in the Ghost row.
- MFA recovery-code lifecycle closure is bounded; concurrent enrollment and recovery-code consumption atomicity require the hard pass and real database tests.
- Native notification uniqueness is established by source/migration ownership here, not live schema inspection; qualification must cover concurrent event fanout.
- Digest client-error repair does not establish broader HTTP signature algorithm negotiation, multiple Digest-field handling or authorization behavior.
- Checkpoint009 spoiler-input harness portal-root bootstrap and whole-module action mocks remain unverified qualification risks. Current010 tests use partial mocks preserving native reducer exports.
- The application helper stopped before any canonical writes for two anchor mismatches (MFA do/comma and multiline Digest raise); both were corrected against bounded frozen recovery. Parameterized test names and first-only changelog anchoring were corrected before source application. No runtime test failure is being disguised as a passed repair.
- Twenty primary scope reads must not be reported as twenty completed native owner comparisons: pinned API, storage activation, hashtag atomicity, deleted parents, reauthentication, NodeInfo, typed filters, imports, secret storage, focus, themes, delivery lifetime, unread parity, remote column bounds and admin permission owners remain open.
- Source guard hashing is provenance, not code qualification. None of the staged fixes are live. Retain the dependency/vendor/security qualification and B-to-A deployment/full-page soak requirements.

## Native API/UI pass: native-api-ui-011

Checkpoint UTC: 2026-10-03T06:26:47.346Z. Original 1,250: 842 closed/consolidated, 408 retained. Entire ledger: 1412 rows, 956 closed and 456 open (398 assessment, 58 qualification).

Twenty small peer comparisons routed by actual native difficulty: three native source repairs staged with 54 new regression cases. Operator credentials, synchronous Groups/Worlds publishing, and translation scalar/cache contracts improved. Shared dependencies/generated bundles and difficult moderation, state, and protocol owners explicitly retained. No application tests, lint, deployment, or browser soak executed.

- UF-CLI-SECRET-TRANSPORT-REDACTION: Redact supplied account-creation secrets and provide explicit bounded stdin input with correct LF/CRLF/EOF handling, preserving reset-link defaults. 22 new unexecuted regression cases.
- UF-TRANSLATION-SCALAR-CACHE-AUTHORITY: Return client errors for malformed translation inputs, make anonymous language fallback total, and bind cached translation identity and delivery to the configured enabled provider. 25 new unexecuted regression cases.
- UF-CREATION-SYNCHRONOUS-SUBMISSION-LIFECYCLE: Synchronously claim group and Worlds object publication before React pending-state delivery, preserve success-view ownership, and show retryable group failures. 7 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 37 source findings are staged across 106 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Qualify the CLI reader/task, translation/controller, and Groups/Worlds regression cases together with the accumulated native batches; do not claim authored cases passed.
- Native translation comparison is a scalar-input/cache lesson, not imported Discourse caption-localization authorization parity.
- Before borrowing remote moderation overlay behavior, compare exact native apply/remove writers and latest-active state; historical row existence is insufficient.
- Compare nested music-library and video-channel creation submission lifecycles separately from the now-guarded main Worlds object form.
- Shared Hex updates and Hollo passkey updates retain current native manifest/vendor/security and compatibility qualification; generated bundles and underlying Bonfire git-component changes were not reviewed as source.
- Keep hard JWT key-class, JSON-LD lifetime/trust, infrastructure retry, all-surface moderation visibility, and nested update contract work in later passes.
- Preparation anchor failures and escaping correction occurred before canonical writes; no application validation was substituted with source hashing.

## Native API/UI pass: native-api-ui-012

Checkpoint UTC: 2026-10-03T07:20:09.664Z. Original 1,250: 842 closed/consolidated, 408 retained. Entire ledger: 1412 rows, 956 closed and 456 open (397 assessment, 59 qualification).

Twenty authored small peer patches screened and routed to harder native owners. Three frontend findings staged with 33 new regression cases. Tooltip accessibility and notification optional-text paths repaired; confirmed, scoped notification read/clear controls and acknowledged clear staged. Generic/non-HTTP clear error feedback remains a required source follow-up. No application tests, lint, build, deployment, or browser soak performed.

- UF-TOOLTIP-KEYBOARD-ARIA-REF-LIFECYCLE: Use the existing Floating UI toolkit for keyboard-visible focus, tooltip role/description, Escape/outside/scroll dismissal, and preservation of wrapped refs/handlers/existing help descriptions. Native icon-button title labels already present. No new dependency or native Popover requirement copied. 8 new unexecuted regression cases.
- UF-NOTIFICATION-ACTIONS-ACKNOWLEDGED-CLEAR-LIFECYCLE: Add native notification read and confirmed clear controls with scoped write availability, synchronous duplicate-clear claim, and stale-confirmation teardown. Clear local data only after server acknowledgement; retain failure action/error and list on rejection. Generic/non-HTTP user feedback is still incomplete and must be repaired before qualification/deployment. 15 new unexecuted regression cases.
- UF-NOTIFICATION-STREAM-OPTIONAL-TEXT: Do not require status/spoiler/content or complete actor display metadata in stream filtering and desktop notification formatting. Preserve the queue event and use bounded-shape text fallbacks rather than dropping the notification or raising on absent fields. 10 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 39 source findings are staged across 113 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Required source repair, not just qualification: the newly acknowledged clear path catches errors and dispatches NOTIFICATIONS_CLEAR_FAIL, but central errors middleware shows only HTTPError responses. Add explicit generic transport-failure feedback without suppressing actual errors or duplicating HTTP toasts. This batch must not deploy before that is resolved.
- Mastodon notification More-menu announcement visibility/settings parity remains Stage 3 despite staged native read/clear improvements. Announcement account/version/stream rollback work remains open from earlier findings.
- Continue the 24 remaining primary-backed small-patch rows, then recover primary evidence for 28 legacy Stage-2 rows. Do not restart primary screening of these twenty simply to recover context; harder-pass work is their native owner comparison.
- Retain block-sync disclosure/signature and destructive reconciliation authority for hard review. Do not copy unresolved-actor removals, self-reported collection digests, or parsed-but-unverified signature headers as proof.
- Retain remote JSON signature/storage boundaries, optional quote IRI ambiguity, lazy body route ownership, raw CAS/HA state, verified alias lifecycle, privilege-preserving maintenance configuration, and membership provenance for harder native proof.
- 33 new regression cases authored, zero executed. Native toolbar tests do not prove real modal portals, browser alarms, keyboard navigation across pages, or backend/API compatibility. Consolidated qualification and HA B-to-A deployment remain required.
- A Windows command-line-length rejection occurred before canonical writes. Recovery used direct file-backed apply_patch after before-image SHA guards. Use file-backed patches/payloads from the outset for large Windows operations.
- Compatible latest direct and vendored dependencies, security advisory qualification, strict consolidated tests/lint, and the all-pages ten-minute browser/backend soak remain unfinished goal work.

## Native API/UI pass: native-api-ui-013

Checkpoint UTC: 2026-10-03T07:55:53.587Z. Original 1,250: 842 closed/consolidated, 408 retained. Entire ledger: 1412 rows, 956 closed and 456 open (397 assessment, 59 qualification).

Ten compact authored primary patches read, fourteen larger/complex rows retiered by inventory only, not patch-reviewed. Completed the previously partial explicit-clear error feedback and staged one additional native scalar HTTP-toast repair; 25 new unexecuted regression cases. No backend runtime repair, tests, lint, build, deployment or browser soak performed.

- UF-NOTIFICATION-ACTIONS-ACKNOWLEDGED-CLEAR-LIFECYCLE: Complete explicit clear error delivery: ordinary transport failures and HTTP 401/404/410 receive visible feedback while all errors retain their original FAIL action and notification state. Other HTTP errors retain shared feedback without duplicate toasts. Synchronous duplicate-clear claim, write-scope checks, confirmation and unmount behavior remain as staged previously. 27 new unexecuted regression cases.
- UF-HTTP-ERROR-TOAST-WIRE-SCALARS: Accept only non-empty plain string API error messages and keep non-empty trusted status/generic fallbacks. Do not treat remote JSON error objects as Intl descriptors. Exercise the real response parser, Intl provider and toast renderer without console-error suppression. 13 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 41 source findings are staged across 115 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Retain native scheduled worker account freshness/activity guard, lookup transient-versus-missing classification, post error tuple handling, parameter normalization, duplicate execution lock and durable effects as harder transactional work. Fresh worker/model/test evidence is frozen; do not reread canonical owners.
- Retain immutable publisher envelope/signature payload, alternate combined budgets/private address/cancellation and moderation expiry/history provenance for harder native proof. No security unaffected claim has been made.
- Keep provider configuration tests admin-only, bounded and explicit; isolate them from signup tokens and guard stale widget callbacks. Native provider/admin feature parity is still open.
- Twenty-four primary-backed Stage-2 rows have been moved out of the provisional small tier: ten received authored-patch review; fourteen are inventory-only larger review, including two substantial merges. Recover primary proof for the remaining twenty-eight legacy Stage-2 rows without restarting the ten reviewed patches.
- The legacy toast.test.tsx blanket console spy was observed but not edited in this batch. New wire tests do not suppress console errors; qualification must explicitly assert expected legacy logging rather than hiding unexpected alarms.
- Qualification must exercise clear toasts through actual error middleware, modal portals and real routes, beyond the action and renderer unit cases. 25 additional cases authored, none executed.

## Native API/UI pass: native-api-ui-014

Checkpoint UTC: 2026-10-03T07:59:36.847Z. Original 1,250: 842 closed/consolidated, 408 retained. Entire ledger: 1412 rows, 956 closed and 456 open (397 assessment, 59 qualification).

Metadata-only corrective pass: nine normative protocol/security/runtime/qualification rows moved out of the easiest tier; zero new primary reviews or runtime source changes. Original 1250 has zero provisional Stage-2 rows. The remaining 28 Stage-2 entries belong to the additional 162-row legacy ledger and need primary evidence recovery. Shared dependencies remain owner/compatibility work, not automatically irrelevant.



Canonical BE/FE changelogs updated. 41 source findings are staged across 115 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Keep the original 1250 and additional 162-row ledger separate: original provisional small tier is exhausted; remaining 28 Stage-2 rows are legacy additions with no routed primary evidence. Recover those artifacts without restarting the original 1250.
- Do not equate docs_or_localization_only with irrelevance when files define protocol behavior; do not equate manifest-only changes with unused libraries. Nine retained normative/security/runtime rows have been moved out of Stage 1 by metadata, not newly reviewed.
- The remaining Stage-1 group contains shared dependency-owner/compatibility work and unavailable-primary evidence gates, not a list of safe automatic exclusions.

## Native API/UI pass: native-api-ui-015

Checkpoint UTC: 2026-10-03T08:33:19.664Z. Original 1,250: 845 closed/consolidated, 405 retained. Entire ledger: 1412 rows, 959 closed and 453 open (394 assessment, 59 qualification).

Finish routing the eleven remaining original1250 easy-pass rows: three implementations await qualification, four workflow/API comparisons and four harder compatibility comparisons remain open. Stage native HTML-owner replacement with16 unexecuted regressions and paired Three runtime/types update. Correct pnpm overlap evidence without false exclusions. Keep the full goal active.

- UF-EXPLICIT-HTML-BUILD-INPUT-OWNER: Replace obsolete general HTML/EJS/env dependency ownership with a pre-order Vite hook for the two actual shell inputs. Escape the CSP attribute, preserve trusted raw snippets and server/bootstrap metadata, reject unsupported/missing/duplicate template instructions, and prevent recursive interpretation of inserted snippets. 16 new unexecuted regression cases.
- UF-CONSENT-MODEL-VIEWER-R186-DEPENDENCY-PAIR: Stage Three0.186.1 and matching0.186.0 type definitions after comparing the actual consent-gated STL/OBJ viewer usage with the official185-to186 migration. Preserve the existing resource/consent bounds; real renderer and existing tests remain unqualified. 0 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 43 source findings are staged across 117 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Original1250 easy-pass Stage1 is now empty; proceed through smallest Stage3 workflow/API patches, then Stage4 protocol/security/concurrency. Do not re-open842 closed/consolidated rows without concrete contradictory evidence.
- The separate additional162 legacy tail retains4 missing-evidence Stage1 and28 Stage2 rows. These must not restart or inflate the original1250 denominator.
- Keep FormatJS transformer/parser owner updates open: the staged CLI refresh does not advance every retained transitive owner. Preserve actual ICU/message-ID contracts.
- Corrected pnpm overlap data supersedes the earlier zero-shared Ghost summary. No package-format parse failure may be treated as an unused-library exclusion.
- Consolidated qualification must cover the native HTML transform, CSP/bootstrap/operator snippets, existing model consent/size/cleanup workflows, dependency security/peers, strict lint/build and the full required browser/backend soak before HA B-to-A deployment.
- Visible primary review this turn is four complete small patches plus targeted or truncated larger evidence. Format-aware dependency inventory and message-ID triage do not imply full patch-level review of the larger retained commits.

## Native API/UI pass: native-api-ui-016

Checkpoint UTC: 2026-10-03T08:39:09.367Z. Original 1,250: 842 closed/consolidated, 408 retained. Entire ledger: 1412 rows, 956 closed and 456 open (394 assessment, 62 qualification).

Correct three qualification disposition labels from015. Original1250 closed/consolidated count remains842, with408 retained:158 workflow/API,188 hard comparisons and62 qualification rows. Source implementations remain43 staged and unqualified; no new reviews or source fixes are counted in this correction.



Canonical BE/FE changelogs updated. 43 source findings are staged across 117 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Use a disposition ending _open (or containing pending) for all retained work, including Stage5 qualification. A staged implementation is not a closed review until its required qualification is complete.
- Only the three incorrectly closed staged entries were removed from the015 active queue; the other453 entries remained intact. The separately recorded handoff restores those three without counting new primary reviews or source implementations. See native-api-ui-016-qualification-label-correction.json.
- Proceed to the original1250 Stage3 workflow/API pass in ascending difficulty; Stage1 is empty. Do not treat the additional162 legacy tail as a fresh original1250 pass.
- All43 current findings remain implemented_not_qualified. No tests, lint, builds, browser soak or HA deployment have occurred for this current batch.

## Native API/UI pass: native-api-ui-017

Checkpoint UTC: 2026-10-03T09:16:43.342Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (389 assessment, 63 qualification).

Review16 smallest workflow/API primary patches. Close four specific foreign/native boundary comparisons, stage a concrete composer lifetime/selection/keyboard repair with21 unexecuted regressions, and retain five harder permission/decoder/quota/health comparisons. Disclose native browser-harness and HA health gaps for repair before qualification. No new primary screening cycle or deployment is claimed.

- UF-AUTOSUGGEST-DOM-AND-EDITOR-LIFETIME: Require a valid owned DOM text range before lookup/open, release capture listeners/observers/queued frames, keep editor callbacks current without resolution-driven update-listener churn, use public Lexical selection reads, and preserve normal keyboard behavior for hidden/empty suggestions with guarded stale choices. 21 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 44 source findings are staged across 121 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Next source batch: repair audit-worlds-workflows readiness deadlines, requested-family coverage validation and DevTools pending-command lifetimes from its frozen owner, without rereading canonical sources or inventing live mutations.
- Compare the frozen audit-live-pages.mjs readiness/transport scopes next; it was copied for provenance but its body was not reviewed this turn. Do not claim it shares or lacks the Worlds defects before reading those scopes.
- Repair disclosed healthcheck parameterization and database-wide-versus-node-pool semantics using supported Ecto/DBConnection interfaces and focused regression coverage before calling HA health qualified.
- The21 new composer DOM/mounted-editor cases are declared and unexecuted. Qualification must exercise real editor state, changing compose/emojis inputs, empty/hidden keyboard ownership, capture cleanup and post-disposal callbacks; no console-error suppression or production actions are allowed.
- After this harness/health repair checkpoint, consolidate strict qualification of the accumulated staged batch and deploy qualified work B-to-A, then resume the remaining original1250 workflow/harder comparisons. Do not wait for every remaining peer commit before delivering a properly qualified batch.
- Four closures are specific native boundaries, not blanket account-deletion, ordered-collection, cache, readiness or HA certification. Other relevant mappings stay open with explicit evidence.
- Changelog insertion must target the first existing Fixed heading within Unreleased, not assume that historical sections contain one unique Fixed heading.

## Native API/UI pass: native-api-ui-018

Checkpoint UTC: 2026-10-03T09:41:17.246Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (389 assessment, 63 qualification).

Repair the three disclosed native audit/health defects before consolidated qualification. Browser transport and API discovery are bounded; Worlds coverage and view readiness cannot silently pass; live audit warnings/client errors fail qualification; read-only interception protects Worlds. Replace database-wide connection counting and interpolated SQL with a bounded literal probe and local Ecto pool metrics. No new peer screening, tests, or deployment are claimed.

- UF-AUDIT-WORLDS-READINESS-AND-COVERAGE: Readiness loops return normally after their deadlines; unrecognized requested families can result in a successful zero-workflow run. Require bounded, explicit readiness failure and validated nonempty requested coverage before qualification. Implemented in checkpoint 018; regression and deployment qualification remain outstanding. 13 new unexecuted regression cases.
- UF-AUDIT-DEVTOOLS-PENDING-LIFETIME: DevTools pending command promises have no deadline or close/error rejection, so browser failure can stall an audit indefinitely. Bound open/send lifetimes and drain pending work on terminal connection state without hiding errors. Implemented in checkpoint 018; regression and deployment qualification remain outstanding. 15 new unexecuted regression cases.
- UF-HEALTH-DATABASE-METRIC-SCOPE: Healthcheck interpolates the configured database name and compares all database-wide active connections to one node pool size. Parameterize identifiers-as-data and use node-appropriate health/pool semantics for HA; global activity must not create false unhealthy reports. Implemented in checkpoint 018; regression and deployment qualification remain outstanding. 14 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 47 source findings are staged across 128 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Run consolidated regression/lint/dependency-vendor security/build qualification for all accumulated findings before the next B-to-A deployment checkpoint; do not declare the original commit audit finished.
- Execute real browser/backend soaks with media enabled and the read-only request guard; the stricter audit now exposes warnings and HTTP client errors that previously did not fail its exit status.

## Native API/UI pass: native-api-ui-019

Checkpoint UTC: 2026-10-03T10:22:27.694Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (389 assessment, 63 qualification).

Initial consolidated FE qualification passed1407 tests and failed17 tests plus6 suites. Repair escaped mobile route expressions, native callback/mock/URL ownership in fixtures, and proper Node-versus-Vitest test ownership. Fix a real announcement wire contract: standard id/url references become local status routes, absent/malformed optional references do not erase content, and unsafe/internal path-normalizing values are not used as routes. Select published supported ESLint9.39.5/@eslint/js9.39.5 instead of unsupported ESLint10 peers. No extra primary commit screening or deployment claimed.

- UF-ANNOUNCEMENT-STATUS-REFERENCE-CONTRACT: Decode documented Announcement::Status id/url pairs into local post routes without requiring account.acct. Retain announcements when optional references are absent or individually unusable; preserve safe normalized routes and reject credentials/path-normalizing values. 15 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 48 source findings are staged across 130 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Run repaired focused FE tests and strict gates with file-backed logs/results; Node audit tests now have their own test:audit-runtime command and are not incorrectly claimed as Vitest suites.
- Retain the initial complete-suite result and follow up on visible selector/legacy lifecycle/act warnings rather than suppressing console output.
- Qualify all staged BE changes in an isolated environment, then roll B-to-A and complete browser/backend soaks. Production remains the prior qualified deployment.

## Native API/UI pass: native-api-ui-020

Checkpoint UTC: 2026-10-03T10:34:10.259Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (389 assessment, 63 qualification).

Qualification repairs only: use one real test router, root-owned HTML shell path and the actual Vite hook context, type the Storage receiver and Lexical method spy, replace four nested conditionals with explicit readable state, and apply existing ESLint formatting to exactly the failed owners. Preserve checkpoint019 failures: 140/146 focused tests, TypeScript errors and 195 lint diagnostics. No new primary peer screening or new finding count claimed.



Canonical BE/FE changelogs updated. 48 source findings are staged across 130 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Run corrected focused FE and Node audit-runtime tests plus strict type/lint gates.
- Complete full FE/BE and security qualification before the B-to-A deployment; do not count fixture repairs as more peer commits reviewed.
- Continue original148 workflow and193 protocol/security native comparisons without reopening easy exclusions.

## Checkpoint 020 qualification result

248 focused frontend tests across19 files and47 Node audit-runtime tests passed. TypeScript and full-scope ESLint with max-warnings0 passed. The focused run emitted no captured console signals. These are partial qualification gates, not deployment or whole-project completion.

Original1250 remains846 closed/consolidated and404 retained:148 native workflow/maintenance comparisons,193 protocol/security/concurrency comparisons,63 qualification rows. No new primary peer review or closure is claimed for repairing our fixtures. The additional162 rows remain outside that original denominator.

Next: continue the recorded native workflow comparisons using prior primary evidence, do not reread the same peer patches, then progress to the harder contracts. Keep original full-suite warnings actionable and finish consolidated qualification before deployment.

## Native API/UI pass: native-api-ui-021

Checkpoint UTC: 2026-10-03T11:22:07.377Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (387 assessment, 65 qualification).

Two original workflow comparisons implemented from already-recorded primary evidence, not re-screened: native chat synchronous send/readiness and optimistic cache ownership, plus deterministic sparse Worlds curation ordering. Add20 FE and3 BE regression cases and both changelogs. Formatting passed; functional/type/BE/full qualification and HA deployment remain incomplete.

- UF-CHAT-SUBMISSION-AND-CACHE-OWNERSHIP: Prevent send/preparation races and Enter readiness bypass, retain rejected text/media, and preserve streamed messages and request-scoped chat identity across optimistic completion. 20 new unexecuted regression cases.
- UF-WORLDS-CURATION-DETERMINISTIC-ORDER: Preserve sparse administrator rankings on deletion and make public/admin equal-position/equal-timestamp order deterministic with the permanent row identity. 3 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 50 source findings are staged across 138 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Run the new native FE regression cases and type/lint gates; backend curation cases must run in isolation, not against production.
- Complete accumulated full FE/BE/dependency/security qualification and B-to-A HA deployment before claiming these rows closed.
- Continue146 original native workflow comparisons and193 deeper contracts; do not re-screen frozen peers.

## Native API/UI pass: native-api-ui-022

Checkpoint UTC: 2026-10-03T11:39:12.205Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (387 assessment, 65 qualification).

Native checkpoint021 focused FE38/38 tests and strict ESLint passed with no console signals. TypeScript caught only an empty-array fixture inferred as never[]; annotate the empty cache using its real contract, without changing runtime types. No additional primary reviews, peer dispositions or finding count claimed.



Canonical BE/FE changelogs updated. 50 source findings are staged across 138 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Run one consolidated full FE qualification for the accumulated batch, with explicit test registration coverage and all console diagnostics retained.
- Qualify BE in a private database with loopback-only listeners and a complete canonical source snapshot, never the production database.
- Continue remaining146 original workflow comparisons and193 deeper comparisons;65 rows await qualification.

## Native API/UI pass: native-api-ui-023

Checkpoint UTC: 2026-10-03T12:33:49.166Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

Two retained native workflow comparisons produced direct-conversation removal/hydration safety and accurate ForgeFed issue lifecycle presentation. No repeated primary screening. The completed checkpoint022 full FE run passed 1533 tests across all268 registered files with zero skips after correcting the missing Tailwind inventory root, and its production build passed; those remain historical evidence, not qualification of newer023 source. Current delta and whole-project strict gates are in progress. Backend qualification runs only in a private source/database, and no current batch has been deployed.

- UF-DIRECT-CONVERSATION-ROW-LIFETIME: Tolerate missing or streamed-away direct conversations and remove unused account hydration before rendering their latest status. 8 new unexecuted regression cases.
- UF-FORGEFED-ISSUE-LIFECYCLE-PRESENTATION: Normalize received issue status whitespace and show lifecycle-flag labels instead of contradictory active/open wire descriptions. 11 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 52 source findings are staged across 142 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Finish corrected023 workflow regressions and strict whole-project TypeScript/ESLint. Initial22 issue workflow cases passed; the missing conversation suite was correctly a failed gate.
- Backend worker536975 on social-b uses the private022 snapshot plus the verified canonical restarter path dependency; inspect its actual PID/phase/logs before any resume, never restart on observation timeout.
- Keep the newly confirmed braces CVE-2026-93687 and ESLint9 end-of-life signal open for security/toolchain remediation, without forcing unsupported plugin peers or adding audit ignores.
- Continue the original harder workflow comparisons before protocol/security/concurrency comparisons; do not repeat primary screening or declare retained qualification rows closed prematurely.
- Qualification, HA B-to-A delivery and ten-minute browser/backend soaks remain required; current staging is not production.

## Native API/UI pass: native-api-ui-024

Checkpoint UTC: 2026-10-03T12:57:45.814Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

Checkpoint023 native workflow tests pass30/30 across both expected files, with zero skipped tests or failed suites; whole-project TypeScript passes. Correct the single test-fixture comma-spacing warning using native ESLint, retaining unchanged runtime/type semantics. Strict isolated BE compilation found the staged actor-profile guard calling unresolved ObjectID; use the already-established ObjectValidators.ObjectID namespace. Both canonical changelogs remain current. These are qualification repairs, not additional peer reviews or new source findings. Complete strict gates, backend tests/security, HA delivery and browser/backend soaks before release claims.



Canonical BE/FE changelogs updated. 52 source findings are staged across 142 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Qualify the024 validator overlay only in the existing private backend source, confirming the old worker exited and preserving compile-failure evidence before launch.
- Retain checkpoint02330/30 workflow and full TypeScript evidence: fixture024 changes only generic comma spacing. Finish whole-project zero-warning ESLint.
- Audit and resolve dependency/compiler/security signals without adding warning suppression or claiming raw audit success.
- Continue144 original workflow comparisons and193 deeper comparisons;67 rows await qualification. No production changes from this batch yet.

## Native API/UI pass: native-api-ui-025

Checkpoint UTC: 2026-10-03T13:15:53.287Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

FE workflow30/30, full TypeScript and full zero-warning ESLint now pass. Private BE compilation passed warnings-as-errors after the validator namespace repair. The next format gate caught a malformed default-argument backslash in the staged MFA fixture; correct only that test syntax, preserve the failure, and resume from formatting instead of repeating successful dependency/compile gates. No repeated primary reviews or added findings, and nothing from this batch is deployed.



Canonical BE/FE changelogs updated. 52 source findings are staged across 142 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Finish backend formatting then focused actor-identity, MFA, curation and health regressions, followed by broad BE tests in the private network namespace/database.
- Resume from completed compilation only for this verified test-only syntax change; do not skip compilation after future lib/config/dependency changes.
- Continue144 original workflow comparisons and193 deeper comparisons;67 rows await qualification. All52 findings remain staged and the goal stays active.
- Complete strict Credo, dependency/vendor security remediation, immutable builds, rolling B-to-A HA delivery and ten-minute browser/backend soaks before claiming completion.

## Native API/UI pass: native-api-ui-026

Checkpoint UTC: 2026-10-03T13:32:04.032Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

Native Mix formatter projected50 compiler-reported layout updates, all verified AST-equivalent; canonical application validates every before/after hash before any write and excludes private test secrets. Qualification formatting is not50 new findings or new peer reviews. FE workflow30/30, full TypeScript and zero-warning ESLint pass; strict private BE compilation passed before these semantic-equivalent formatting changes. Backend formatting/test/security, dependency remediation, remaining native comparisons, HA delivery and browser/backend soaks still required. Goal active; no batch deployment.



Canonical BE/FE changelogs updated. 52 source findings are staged across 169 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Verify the complete private BE format gate after native projection. Resume from formatting only because all projected changes have equal normalized ASTs; retain earlier strict compile evidence.
- Run isolated actor-identity, MFA, curation and health regressions and broad BE tests, strict Credo and dependency/vendor security review.
- Continue144 original workflow comparisons and193 deeper comparisons, with67 qualification rows retained.52 findings remain staged; no primary screening repeated.
- Resolve raw braces advisory, unsupported ESLint9 and third-party compiler diagnostics without warning/audit suppression, then perform immutable build, rolling B-to-A deployment and browser/backend soaks.

## Native API/UI pass: native-api-ui-027

Checkpoint UTC: 2026-10-03T13:50:24.121Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

Corrected the actor Update fixture helper collision with the imported Ecto.Query update macro. Native BE format and private PostgreSQL migrations passed at026, but focused cases did not execute because the fixture failed compilation. Resuming against the existing isolated database, preserving terminal evidence. No new finding, peer review or deployment claimed.



Canonical BE/FE changelogs updated. 52 source findings are staged across 169 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Observe the exact private027 worker handle and phase; do not restart merely because an observation timed out.
- Resolve any focused or full BE failures, complete strict Credo, dependency/vendor security remediation and current complete FE gates.
- Continue144 original workflow and193 deeper comparisons.52 findings remain staged and67 rows await qualification; no primary screening repeated.
- Perform immutable build, rolling B-to-A HA deployment and browser/backend soaks only after qualification.

## Native API/UI pass: native-api-ui-028

Checkpoint UTC: 2026-10-03T14:37:02.395Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

Qualification found and repaired two real source defects: supplied remote followers URIs were overwritten when following was absent, and unique future backup deletion prevented urgent cleanup. Added9 regressions. Corrected OAuth, valid cached identity, follow return-shape, public status and canonical group forwarding fixtures, plus System mock passthrough. Native formatting projected16 explicit Elixir files with equal normalized ASTs. The broad027 run stopped at25 failures after3109 passing cases; it is not full qualification. No deployment or new primary peer review claimed.

- UF-REMOTE-FOLLOWER-URI-PRESERVATION: Preserve supplied followers URLs independently of whether a remote actor advertises following, retaining correct discovery and validation. 2 new unexecuted regression cases.
- UF-BACKUP-URGENT-DELETE-OWNERSHIP: Reuse pending backup deletion across its full lifetime and atomically activate scheduled cleanup without disturbing executing, suspended or completed jobs. 7 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 54 source findings are staged across 181 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Run strict BE compile, native format check, corrected focused owners and a complete broad backend suite against the existing namespace-isolated PostgreSQL cluster.
- Resolve remaining backend failures and strict Credo, dependency/vendor security findings; retain raw braces advisory and unsupported ESLint9 signals without suppression.
- Continue144 original workflow and193 deeper native comparisons.54 findings are staged, with67 review rows awaiting qualification; no primary screening repeated.
- Complete current FE gates, immutable artifacts, rolling B-to-A HA deployment and browser/backend soaks. No production test writes.

## Native API/UI pass: native-api-ui-029

Checkpoint UTC: 2026-10-03T14:47:49.277Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

Expanded focused BE qualification executed17 files:205 passed, one retention-fixture timestamp assertion failed, and one existing test skipped. Strict compile and full format passed. Corrected the assertion to capture the persisted deadline before rescheduling, retaining the real non-postponement invariant. Main source is unchanged from028; no new finding, primary review or deployment.



Canonical BE/FE changelogs updated. 54 source findings are staged across 181 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Observe the current029 private worker by its exact handle. Preserve028 terminal evidence; do not repeat compile for a test-only assertion change.
- Resolve broad BE failures and complete strict Credo, current full FE, dependency/vendor security, immutable artifacts, B-to-A rollout and browser/backend soaks.
- Continue144 original workflow and193 deeper comparisons with67 qualification rows retained.54 staged findings; no initial screening repeated.

## Native API/UI pass: native-api-ui-030

Checkpoint UTC: 2026-10-03T15:10:04.023Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

All seven urgent-backup deletion regressions passed. Broad run029 found six obsolete fixture contracts before its VM literal allocator exhausted address space; host and container OOM counters were zero, VM terms used441MB and literal blocks113MB despite855MB carriers. Corrected the six fixtures without weakening origin authentication, unknown-object Update rejection, bookmark authorization or BookWyrm discovery. Native formatting preserved all six normalized ASTs. No new primary review, feature finding, deployment or full-suite pass is claimed.



Canonical BE/FE changelogs updated. 54 source findings are staged across 186 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Observe worker030 by its exact persisted PID/phase/exit markers;029 exited1 at2026-10-03T14:56:34Z and stopped its private PostgreSQL cleanly.
- Retain029 allocator and failure evidence. The4GB literal reservation is private qualification only, not production tuning or an OOM suppression.
- Complete broad BE, strict Credo, raw Hex/security/vendor audits, current full FE, immutable artifacts, B-to-A deployment and ten-minute browser/backend soaks.
- Continue144 original workflow and193 deeper comparisons;67 qualification rows and54 staged implementation findings remain, with no primary rescreening.

## Native API/UI pass: native-api-ui-031

Checkpoint UTC: 2026-10-03T15:26:03.122Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

Corrected-owner run030 passed65/66 tests; its remaining Update fixture incorrectly expected a second group Announce. It now checks the authenticated inner Update actor and ID, the actual origin-fetch call, updated content, context and group audience. Format passed. Strict Credo returned30 with3 warnings,1692 refactoring opportunities,13 readability issues and1568 design suggestions. Raw Hex returned0 while explicitly ignoring4 Gun/Cowlib advisory entries; vendor regression proof is required. Broad030 was correctly not run after focused failure. No primary rows, implementation findings or production deployment are added.



Canonical BE/FE changelogs updated. 54 source findings are staged across 186 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Observe worker031 by exact PID/phase/exit markers. Preserve030 terminal logs and avoid repeating unchanged full strict Credo or Hex until their owners are repaired.
- Resolve strict Credo warnings for Nostr events metadata and PeerTube test module/file casing, plus the remaining strict refactor/readability/design gate findings.
- Verify ignored Gun/Cowlib advisories against the compiled vendored implementation using HTTP dependency and vendor security regressions, not audit exit status alone.
- Complete current full FE, braces advisory and supported ESLint/dependency/vendor/security work, remaining native comparisons, immutable artifacts, B-to-A rollout and browser/backend soaks.

## Native API/UI pass: native-api-ui-032

Checkpoint UTC: 2026-10-03T15:31:07.084Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

Native formatter in031 stopped before any tests because the new assert_called macro required parentheses. Applied the exact formatter delta; authenticated Update assertions, group context/audience and origin-fetch proof remain unchanged. Resume corrected-owner/vendor regressions and broad BE tests without repeating main compilation, dependency resolution, strict Credo or Hex. This is formatting only, not a new finding or deployment.



Canonical BE/FE changelogs updated. 54 source findings are staged across 186 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Observe the actual032 worker by persisted PID, phase and exit markers;031 was terminal1 in format_check and never started its private PostgreSQL or tests.
- Retain030 strict Credo findings and ignored-advisory evidence, and verify compiled vendor hardening in the032 focused run.
- Complete remaining native comparisons, broad/current FE and BE qualification, dependency/vendor/security repairs, B-to-A rollout and browser/backend soaks. No production writes.

## Native API/UI pass: native-api-ui-033

Checkpoint UTC: 2026-10-03T15:36:42.630Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

Run032 format passed and focused owners/vendor regressions passed71/72. The remaining fixture compared a normalized public cc list with its wire representation, omitting the author follower collection. It now checks the exact expected recipient set, including both the author and group followers, independent of ordering. Author identity, original Update ID, actual origin fetch, content and context assertions remain intact. Broad032 did not run after focused failure. No new source finding, primary comparison, full-suite pass or deployment.



Canonical BE/FE changelogs updated. 54 source findings are staged across 186 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Observe actual worker033 by persisted PID/phase/exit markers. Preserve032 terminal evidence; source compilation and unchanged strict Credo/Hex are not repeated.
- A generated successor must use explicit previous checkpoint, previous terminal code and previous source identity; output-name substitution must not rewrite ownership guards.
- Complete strict lint remediation, current full FE, dependency/vendor/security work, remaining native comparisons, B-to-A release and browser/backend soaks. Production remains read-only.

## Native API/UI pass: native-api-ui-034

Checkpoint UTC: 2026-10-03T15:42:01.539Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (385 assessment, 67 qualification).

Run033 stopped in native format_check before tests because the multiline recipient assertion required a preceding blank line. Applied the exact formatter output; no assertion, runtime source or security guard changed. Resume focused owners and vendor regressions, then isolated broad BE tests. Strict Credo remains failing and release/security/native-review gates remain open; no new finding, primary review or deployment is claimed.



Canonical BE/FE changelogs updated. 54 source findings are staged across 186 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Observe actual worker034 by persisted PID/phase/exit markers. Preserve032 terminal evidence; source compilation and unchanged strict Credo/Hex are not repeated.
- A generated successor must use explicit previous checkpoint, previous terminal code and previous source identity; output-name substitution must not rewrite ownership guards.
- Complete strict lint remediation, current full FE, dependency/vendor/security work, remaining native comparisons, B-to-A release and browser/backend soaks. Production remains read-only.

## Native API/UI pass: native-api-ui-035

Checkpoint UTC: 2026-10-03T16:19:13.076Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (384 assessment, 68 qualification).

One retained native health comparison produced a real cross-node and NodeInfo stale-embed repair. Four regression cases are authored but not executed; a test URL-pattern correction awaits the requested answer. Broad qualification034 preserved with25 failures at its cap. Four confirmed fixture causes are corrected. No primary patch repeated; no source finding is marked qualified or deployed. FE unchanged in this backend batch.

- UF-INSTANCE-HEALTH-CONCURRENT-METADATA: Serialize instance health metadata across database connections and merge NodeInfo results into the current row after HTTP without restoring stale delivery state. 4 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 55 source findings are staged across 190 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Qualification034 terminated exit2 at25 failures:4710/4735 passed. Do not report it as a completed broad pass or restart old worker551306.
- Correct the authored NodeInfo test URL patterns after the asynchronous answer, then qualify instance serialization with independent private database connections. Preserve source/preimage identities in the new private launcher.
- Investigate remaining admin deletion, canonical group Like and NSFW classifier failures; do not weaken security or expected assertions to get a green suite.
- Four fixture corrections need focused qualification before another consolidated broad run. The refresh worker remains6 attempts with quadratic bounded backoff; streaming callback validation remains strict.
- FE unchanged035. Current BE changelog entry exists, but its placement should be consolidated into the existing Fixed section in the next correction phase.
- Complete strict lint remediation, current full FE, dependency/vendor/security work, remaining native comparisons, B-to-A release and browser/backend soaks. Production remains read-only.

## Native API/UI pass: native-api-ui-036

Checkpoint UTC: 2026-10-03T16:44:21.074Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (384 assessment, 68 qualification).

Continued native account-deletion comparison and found a real users_delete/messages_delete capability regression behind broad034. Validator repaired locally with6 unexecuted regression cases. Admin pipeline outcome handling has3 new cases but remains incomplete until its accidentally targeted Delete actor is corrected. Native reported-status comparison stays open; no primary patch repeated, no qualification or deployment claimed.

- UF-DELETE-TARGET-MODERATION-PRIVILEGE: Choose users_delete for account targets and messages_delete for post targets, preserving self-authority, local privilege boundaries and remote author checks. 6 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 56 source findings are staged across 194 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Do not qualify or deploy036 controller helper unchanged: delete_users must accept the administrator and Builder.delete must use admin as actor, not the target. Three authored API tests also need qualification after correction.
- Correct035 NodeInfo test URL patterns and consolidate the changelog after the existing asynchronous answer. No answer has arrived in this turn.
- Run new deletion privilege regressions, the existing failing single-user admin deletion case and current native health tests only after authored corrections. Current total56 staged findings does not count the incomplete admin controller helper as repaired.
- Reported-status deletion visibility and preserved admin report evidence remain open; do not close the Mastodon comparison based on tombstone source alone.
- Investigate canonical group Like fetch fixture and NSFW classifier failure before resuming one consolidated full suite. Preserve failed034 evidence and all source identities.
- FE unchanged036; canonical BE has the new source and tests. Complete remaining native comparisons, strict lint/dependency/vendor/security gates, full FE, B-to-A release and browser/backend soaks. Nothing current is deployed.

## Native API/UI pass: native-api-ui-037

Checkpoint UTC: 2026-10-03T17:41:01.009Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (383 assessment, 69 qualification).

Two retained native comparisons advanced without rereading peer patches. Keyset cursor/order defect repaired with6 regressions:5 baseline failures reproduced, repaired plus existing repository tests14/14 passed, native scoped format and strict compile passed. Actual writer catalog70-FK audit revealed1 missing approval-actor lookup index, retained for a concurrent migration. Current held source corrections and all global/release gates remain open.

- UF-KEYSET-STREAM-ORDER-AND-FIRST-BOUNDARY: Give ID-keyset streams exclusive cursor ordering, include non-positive IDs in their first page, and reject invalid batching arguments before querying. 6 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 57 source findings are staged across 196 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Scoped keyset037 is terminal exit0; worker553207 completed and stopped its isolated DB. Six new and8 existing repository cases passed14/14. Do not restart solely because observer logs omit scoped test names.
- Prepare the missing post_archive_imports.approved_by_id lookup index using actual schema evidence: concurrent migration, bounded lock handling and owned invalid-index retry behavior. No production DDL performed; estimated table rows0, so no current performance alarm is asserted.
- 035/036 authored corrections remain held pending the existing async question: NodeInfo test URL patterns, admin Delete actor and changelog Fixed-section consolidation. Nothing staged is safe to deploy unchanged.
- Continue edit-history/report visibility and actor cache cleanup comparisons, plus remaining broader native rows. Keep original1250 versus all1412 counts distinct.
- Consolidated broad BE034 failed at25 cases; remaining Like canonical-fetch and NSFW classifier failures need resolution. Complete full current FE, strict lint, dependency/vendor/security gates, B-to-A release and ten-minute browser/backend soaks. FE unchanged037.

## Native API/UI pass: native-api-ui-038

Checkpoint UTC: 2026-10-03T18:00:51.588Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (383 assessment, 69 qualification).

Applied the approved authored corrections, consolidated the changelog, passed scoped format and strict compile, then ran173 private backend cases.169 passed;3 new fixtures need JSON headers and the legacy single-user audit path remains failing. No release qualification or deployment claimed.



Canonical BE/FE changelogs updated. 57 source findings are staged across 196 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Correct required JSON headers in three new admin deletion fixtures; keep strict request validation enabled.
- Assert the legacy single-user request response before cleanup to determine whether the missing moderation record follows a rejected pipeline or cleanup.
- Preserve038 initial launcher failure and038b actual173-case results; do not restart either terminal worker.
- 035 instance concurrency and036 privilege regressions passed within the169 passing cases, but no global/current release qualification is claimed.
- Continue the remaining native comparisons, full backend/frontend, strict lint/dependency/vendor/security gates, B-to-A release and ten-minute page soaks. No current deployment.

## Native API/UI pass: native-api-ui-039

Checkpoint UTC: 2026-10-03T18:09:14.829Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (383 assessment, 69 qualification).

Corrected JSON request headers and asserted the administrative Delete actor. All3 new failure/partial-batch/missing-target cases passed. Legacy single-user test fails early with400 because its federation publisher mock returnsnil instead of the native success contract. Runtime source unchanged; qualification remains open.



Canonical BE/FE changelogs updated. 57 source findings are staged across 197 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Correct the legacy single-user publisher fixture success contract and rerun that one case.
- Investigate native pipeline late queueing errors: returning an error tuple from Repo.transaction can still commit earlier deletion effects, while the current admin outcome helper may omit that target from its completed-deletion audit.
- Preserve039 three passing regression cases,038 strict compile and formatting; do not repeat unrelated qualification gates for a fixture-only correction.
- Full current BE/FE, lint/dependency/vendor/security, remaining native comparisons, B-to-A release and ten-minute page soaks remain required. Nothing deployed.

## Native API/UI pass: native-api-ui-040

Checkpoint UTC: 2026-10-03T18:13:50.973Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (383 assessment, 69 qualification).

Completed approved qualification corrections. All4 previously failing admin deletion cases passed targeted retries; earlier169 scoped successes and strict compilation are preserved. Exact12-file private source identity and clean PostgreSQL stop confirmed. Full current release and deployment still open.



Canonical BE/FE changelogs updated. 57 source findings are staged across 197 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Do not restart completed038/038b/039/040 workers or repeat their unchanged passed gates. All four formerly failing deletion cases now pass scoped retries; final private source hashes are verified.
- Investigate and qualify late federation queue failure: native pipeline error tuple can commit earlier deletion effects, potentially leaving an unrecorded removed account. This is an inferred source risk, not a confirmed production event.
- Resolve canonical group Like fetch fixture and NSFW classifier failures before one consolidated backend suite. Keep remote authorization guards and real classifier behavior intact.
- Add a narrowly scoped concurrent approved_by_id index migration and private qualification; actual writer catalog proved the missing approval FK index, but its table has estimated zero rows.
- Finish remaining native comparisons, strict lint/dependency/vendor/security, full FE, B-to-A release and every accessible page ten-minute browser/backend soak. Current batch remains undeployed.

## Native API/UI pass: native-api-ui-041

Checkpoint UTC: 2026-10-03T18:44:05.027Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (383 assessment, 69 qualification).

Reproduced a real actor-deletion/outbox transaction defect with5 old-code failures. Reserved delivery before destructive effects, rolled back failed reservations/effects and cleared stale identity cache copies.71/71 focused cases pass;6 regressions added. One authored unnecessary remote lookup must be guarded before release. Global qualification and deployment still open.

- UF-ACTOR-DELETE-OUTBOX-BEFORE-PURGE: Reserve account Delete delivery before destructive effects; roll back reservation/effect failures and invalidate rolled-back identity caches while preserving the native error shape and disabled-federation mode. 6 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 58 source findings are staged across 199 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Await the existing authored-correction answer, then guard local metadata before target actor lookup in the041 helper. No production deployment yet; do not hide the extra query.
- Preserve completed041 red/green and71-case qualification proof. Worker557704 is terminal exit0; do not restart it or rerun unchanged cases unnecessarily.
- Direct reported-status/evidence visibility remains open; actor/outbox rollback does not prove those separate requirements.
- Resolve canonical group Like fixture and NSFW classifier failures before consolidated BE qualification; retain authentication and classifier behavior.
- Implement and privately qualify the missing post_archive_imports.approved_by_id cleanup index, identified by actual writer catalogs.
- Finish remaining native comparisons, strict lint/dependency/vendor/security, full FE/current BE, B-to-A release and every accessible page ten-minute browser/backend soak. Current batch remains undeployed.

## Native API/UI pass: native-api-ui-042

Checkpoint UTC: 2026-10-03T19:08:07.745Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (382 assessment, 70 qualification).

Staged the missing archive approval FK index migration identified by the actual writer catalog. Concurrent build, incomplete-build retry, strict definition validation, connection-pinned timeout restoration and bounded advisory serialization are implemented. Native/private migration qualification is not yet run; no production DDL.

- UF-ARCHIVE-APPROVER-FK-CLEANUP-INDEX: Cover the missing archive approver foreign-key prefix with concurrent, bounded and definition-validated index creation, including safe retry of an incomplete expected build. 0 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 59 source findings are staged across 200 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Apply the approved local-metadata short circuit for041 actor lookup, add the remote branch regression, then qualify its focused scope without repeating unrelated passes.
- Privately qualify042 native formatting, fresh index creation, correct-index reuse, unexpected-definition refusal, incomplete-build retry, rollback and timeout restoration. Nothing has run against production.
- Preserve completed041 baseline5 failures and fixed71-case evidence; do not restart the terminal worker.
- Resolve canonical group Like fixture and NSFW classifier before consolidated backend testing; finish direct reported-status/evidence visibility and remaining native comparisons.
- Full BE/FE, strict lint/dependency/vendor/security, B-to-A release and accessible-page ten-minute browser/backend soak remain open. Current source batch is undeployed.

## Native API/UI pass: native-api-ui-043

Checkpoint UTC: 2026-10-03T19:26:02.646Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (382 assessment, 70 qualification).

Applied the approved local-metadata short circuit so remote Deletes do not look up target actors, and added its regression. The old code reproduced exactly one failure among seven tests. Corrected one native migration formatting statement; seven of eight real private PostgreSQL lifecycle tests passed. Two qualification fixture problems remain explicit, and neither source scope is represented as fully qualified or deployed.

- UF-ACTOR-DELETE-OUTBOX-BEFORE-PURGE: Reserve local actor Delete delivery before destructive effects, roll back reservation and deletion on later failure, invalidate rolled-back identity caches, and now short-circuit target-actor resolution for remote Deletes. 7 new unexecuted regression cases.
- UF-ARCHIVE-APPROVER-FK-CLEANUP-INDEX: Concurrent, bounded and definition-validated missing approval-FK index, with native formatting corrected and seven lifecycle tests privately passing; final all-session restoration proof remains open. 0 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 61 source findings are staged across 200 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Resolve043 obsolete ExUnit summary parsing, then run native format, strict compile and actor/pipeline focused tests against the approved guard; preserve the already-proven old-code baseline.
- Investigate042 all-session probe test ownership and pool size, correct its private fixture, and qualify timeout restoration after success and refusal without repeating the seven passing lifecycle cases unnecessarily.
- Both private qualification workers are terminal; their private databases were stopped cleanly. No production DDL, deployment, accounts, tokens or social interactions occurred.
- Resolve canonical group Like fixture and NSFW classifier before consolidated backend testing; finish native reported-status/evidence visibility and remaining comparisons.
- Full BE/FE, strict lint/dependency/vendor/security, B-to-A release and accessible-page ten-minute browser/backend soak remain open. Current staged source is undeployed.

## Native API/UI pass: native-api-ui-044

Checkpoint UTC: 2026-10-03T19:44:31.368Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (382 assessment, 70 qualification).

Restored the configured NSFW classifier by using only the trusted default service pool, without weakening federation pools. Encoded media query values, preserved configured API parameters, refused redirects and failed HTTP responses, and accepted only numeric scores in range. Corrected the group-wrapped Like fixture to corroborate its actor at the origin. Baseline26/38 and fixed48/48 establish12 eliminated failures plus10 new regression cases. Native format and warning-strict compile passed. Overall audit and release are still incomplete.

- UF-TRUSTED-CLASSIFIER-DESTINATION-BOUNDARIES: Restore operator-configured private classifier connectivity with a non-redirecting service-only exception, encoded media parameters, HTTP status/score validation and preserved federation SSRF policy. Also provide origin verification in the existing group-Like fixture. 10 new unexecuted regression cases.

Canonical BE/FE changelogs updated. 62 source findings are staged across 203 guarded files. No tests, strict qualification, deployment or browser soak is claimed.

Retained followups:
- Scoped classifier/group-Like44 qualification is complete: native format, warning-strict compile and48/48 tests. Do not rerun those unchanged modules merely to restate success.
- Await the requested correction decision for043 old ExUnit parsing,042 session-probe accounting and repeated-ID receipt counting. The two existing IDs must not be presented as two additional source repairs.
- Preserve scoped041 deletion71-case proof,043 expected failing baseline and042 seven passing migration lifecycle cases; complete only their remaining focused gaps.
- Continue direct reported-status/evidence visibility and remaining native peer comparisons, without restarting the initial1250 commit selection.
- Complete consolidated full BE/FE, strict lint/dependency/vendor/security, B-to-A deployment and accessible-page ten-minute browser/backend soak. Current source batch remains undeployed.
- All private qualification workers are terminal and private PostgreSQL was stopped; no production accounts, tokens, social interactions or live DDL were performed.

## Native API/UI pass: native-api-ui-045

Checkpoint UTC: 2026-10-03T20:32:47.630Z. Original 1,250: 846 closed/consolidated, 404 retained. Entire ledger: 1412 rows, 960 closed and 452 open (381 assessment, 71 qualification).

Compared the retained Pixelfed accepted-follow cache fix with native relationship transitions. Reproduced two real cache regressions against the old owner (1/3 baseline passed): correct database counters and concurrent profile changes were replaced by stale account snapshots. Account updates now return authoritative persisted rows, unchanged changesets reload without forced writes, and deleted rows yield a stale changeset without recreating cache entries. Added six regressions;31/31 follow-cache, Accept and email-change tests passed, with native formatting and warning-strict compilation. Removed the now-unreachable email caller fallback. The explicitly approved local-only Delete lookup guard also passed14/14 pipeline tests, native format and warning-strict compilation; its baseline was preserved, not repeated. Fixed progress recording to consolidate two historical duplicate finding IDs, preserve evidence and report scoped qualification accurately.61 distinct repairs are staged; overall release qualification, HA proof, deployment and page soak remain incomplete.

- UF-ACCOUNT-CACHE-AUTHORITATIVE-ROWS: Use persisted account rows instead of stale caller snapshots when recaching updates, including opposite follow counters, concurrent profile edits and activation state; reload no-op changesets without a write and reject missing rows. Preserve explicit API error handling. 6 regression cases added. Scoped qualification passed: 31 tests; evidence: qualification-native-api-ui-045-result.json.
- UF-ACTOR-DELETE-OUTBOX-BEFORE-PURGE: Reserve local actor deletion delivery before purge and apply the actor lookup only to local Deletes; keep remote Delete side-effect handling free of the unnecessary target lookup. The seven-case actor suite and seven existing pipeline cases passed on the current private build. 7 regression cases added. Scoped qualification passed: 14 tests; evidence: qualification-native-api-ui-043c-result.json.

Canonical source and changelog hashes are recorded. 61 unique source findings are staged across 205 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Scoped045 account-cache/Accept/email qualification passed31/31; scoped043 approved local-delete guard/pipeline qualification passed14/14. Private PostgreSQL stopped and workers terminal. Do not repeat their proven red baselines.
- 61 unique staged repair IDs; the recorder consolidated two historical duplicate entries and now merges existing-ID qualification updates rather than counting another repair. Earlier receipt artifacts remain unchanged.
- 042 private migration session-probe connection accounting still requires correction and focused proof; retain seven passing lifecycle cases without claiming8/8.
- Continue direct reported-status/evidence visibility and remaining native peer comparisons; follow-cache comparison is now in qualification stage5, not closed on single-node proof.
- Complete consolidated BE/FE tests, strict lint, compatible dependency/vendor security qualification, then B-to-A rollout and every accessible page ten-minute browser/backend soak. Canonical FE had no new changes in this BE-only batch.
- Live HA remains uf-peer-media-20261002 v3.8.0. No production social writes, live schema changes or deployments were performed in this batch.

## Native API/UI pass: native-api-ui-046

Checkpoint UTC: 2026-10-03T21:57:36.923Z. Original 1,250: 847 closed/consolidated, 403 retained. Entire ledger: 1412 rows, 961 closed and 451 open (380 assessment, 71 qualification).

Completed the remaining approval-index all-session restoration case: one focused case passed with the other seven excluded, completing eight distinct lifecycle proofs without changing the migration. Added four direct reported-content visibility/staff-evidence cases. Corrected remote fixture provenance instead of weakening ownership checks. An old-source four-case baseline reproduced ignored activity cleanup failures, failed purge enqueueing, negative actor-cache cancellation and swallowed database outages. Native deletion now propagates bounded cleanup errors, gates work on successful purge, and resolves workers from authoritative database rows while leaving database failures retryable. The corrected source passed246 focused tests, native format and warning-strict compilation. The approved local-only actor Delete lookup guard remains passing. Closed the reported-content peer comparison, staged one additional unique repair and retained all consolidated release, HA, dependency/security and page-soak gates.

- UF-USER-DELETION-CLEANUP-RETRY-INTEGRITY: Fail account deletion when immediate purge or bounded per-activity cleanup fails instead of silently reporting success. Resolve existing inactive users directly from PostgreSQL, bypass stale actor-cache misses, and allow database outages to reach Oban retry handling. Preserve remote ownership validation, public deletion visibility and staff-only report evidence. 8 regression cases added. Scoped qualification passed: 246 tests; evidence: qualification-native-api-ui-046-cleanup-result.json.
- UF-ARCHIVE-APPROVER-FK-CLEANUP-INDEX: Concurrent, bounded and definition-validated approval-FK index now has scoped evidence for all eight distinct lifecycle cases: seven prior cases plus the corrected remaining all-session restoration case. Four pool sessions restored lock and statement timeouts after both successful creation and wrong-definition refusal. Migration source unchanged; live migration and consolidated qualification remain pending. 0 regression cases added. Scoped qualification passed: 8 tests; evidence: qualification-native-api-ui-046-index-result.json.
- UF-ACTOR-DELETE-OUTBOX-BEFORE-PURGE: Reserve local actor deletion delivery before purge and perform the extra target lookup only for local account Deletes. The seven actor-delivery and seven existing pipeline tests still pass; four direct reported-content/evidence cases now pass as well. Remote deletion authority is unchanged. 0 regression cases added. Scoped qualification passed: 18 tests; evidence: qualification-native-api-ui-046-cleanup-result.json.

Canonical source and changelog hashes are recorded. 62 unique source findings are staged across 208 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Scoped046 deletion integrity/visibility/account qualification passed246/246 with native format and warning-strict compilation. All four newly reproduced failures are repaired. Private PostgreSQL stopped; no worker remains running. Do not repeat proven old-source baselines.
- Approval-index scope now has eight distinct passing lifecycle proofs: seven earlier plus one remaining four-session restoration case. The migration source was not changed; global and live migration gates remain pending.
- The local-only actor Delete lookup guard remains passing. Remote Delete ownership checks were not loosened to accommodate invalid fixtures. Current guard qualification metadata is corrected to true.
- Continue the retained native comparisons and consolidated release qualification. Do not close remote individual status/edit-history, relationship cleanup or typed orphan comparisons from the reported-account deletion proof.
- Complete strict BE/FE suites, lint and compatible dependency/vendor security qualification, then B-to-A HA rollout and every accessible page ten-minute browser/backend soak. FE source is unchanged in this backend-only batch.
- Live HA remains uf-peer-media-20261002 v3.8.0, not this staged batch. No production social writes, live DDL, service restarts or deployments were performed.

## Native API/UI pass: native-api-ui-047

Checkpoint UTC: 2026-10-03T23:15:30.153Z. Original 1,250: 847 closed/consolidated, 403 retained. Entire ledger: 1412 rows, 961 closed and 451 open (378 assessment, 73 qualification).

Reproduced six deletion-integrity failures against the old source in a corrected ten-case private baseline (four passed, six failed). PostgreSQL row-locked object persistence now rejects Tombstones and physically pruned rows, keeps cache writes within the lock, and fences ordinary, custom and compatibility update paths. Attachment cleanup jobs retain only ownership and attachment fields and skip empty attachments. Physical actor deletion evicts affected warm block/mute projections, preserves soft-purge policy, and carries actor_id into durable missing-user cache retries. Fixed the cache-adapter contract and an authored hashtag association rebase regression exposed by existing tests; added a stale-association replacement case. Sixteen new regressions and forty existing owner tests passed (56 total), with native formatting and warning-strict compilation. Another233 existing account, federation pipeline, actor-delete delivery and report tests passed, giving289 distinct cases across the two non-overlapping scoped runs. Two peer comparisons advance to qualification, not closure. No production social writes or deployment.

- UF-OBJECT-DELETION-WRITER-FENCE: Fence stale object and specialist updater writes against Tombstones or physical pruning; hold cache writes inside PostgreSQL row locks, return ordinary errors, and rebuild hashtag joins against fresh associations. Real two-backend lock coordination proves the Delete/write ordering. Full HA/in-flight cache and consolidated release qualification remain open. 10 regression cases added. Scoped qualification passed: 289 tests; evidence: qualification-047b-red-baseline.log, qualification-047-greend.log, qualification-047-qualified-hashes.json, qualification-047-integration.log, qualification-native-api-ui-047-result.json.
- UF-ATTACHMENT-CLEANUP-PAYLOAD-MINIMIZATION: Remove deleted body/edit-history fields from newly enqueued attachment cleanup jobs, retaining id, actor and attachment ownership data. Avoid enqueuing empty attachment work. Legacy job payloads, shared live attachment references and uploader-error handling are not claimed repaired. 2 regression cases added. Scoped qualification passed: 289 tests; evidence: qualification-047b-red-baseline.log, qualification-047-greend.log, qualification-047-qualified-hashes.json, qualification-047-integration.log, qualification-native-api-ui-047-result.json.
- UF-PHYSICAL-ACTOR-POLICY-CACHE-RETRY: Evict affected cached block/mute projections after physical FK cascades without clearing unrelated caches or soft-deleted actor policy. Record actor_id in deletion jobs and retain retryable cache cleanup after physical removal. Cache abstraction exposes bounded, non-raising query streams through all adapters. Cross-node and in-flight memoization safety remain open. 4 regression cases added. Scoped qualification passed: 289 tests; evidence: qualification-047b-red-baseline.log, qualification-047-greend.log, qualification-047-qualified-hashes.json, qualification-047-integration.log, qualification-native-api-ui-047-result.json.

Canonical source and changelog hashes are recorded. 65 unique source findings are staged across 215 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- 047 scoped proof: valid old-source ten-case baseline4/10 (six real failures), corrected final56/56 with16 new cases. Do not repeat old-source baselines. Native formatting and warning-strict compilation pass. Another233/233 existing account/pipeline/report cases passed;289 distinct cases across two non-overlapping runs. Both private PostgreSQL instances stopped successfully.
- Retain full HA/in-flight cache qualification. PostgreSQL row-lock coordination was proved with two real backends, not shared Sandbox timing; local cache projection eviction is not a cross-node proof.
- Investigate AttachmentsCleanupWorker shared-upload reference safety and swallowed uploader failures with direct regressions. Existing upload-object counts must not be assumed to protect all live status/history references. These signals are unproved/unfixed, not normal cleanup noise.
- Legacy cleanup job payloads and historical edit attachment reclamation remain open under the individual remote deletion comparison. Typed orphan and Forgejo auth-join comparisons were not closed by this batch.
- Continue retained native comparisons, consolidated strict BE/FE tests/lint, compatible dependency and vendor-security qualification, then B-to-A deployment and every accessible page ten-minute browser/backend soak. Canonical FE source unchanged in this BE-only batch.
- Live HA remains uf-peer-media-20261002 v3.8.0. No production social writes, live DDL, service restart or deployment was performed.

## Native API/UI pass: native-api-ui-048

Checkpoint UTC: 2026-10-03T23:49:26.744Z. Original 1,250: 847 closed/consolidated, 403 retained. Entire ledger: 1412 rows, 961 closed and 451 open (378 assessment, 73 qualification).

A direct worker baseline proved shared live-post media deletion, retained-edit media deletion and swallowed storage failures. The initial six-case run had two passes, three real failures and one invalid ownership-control fixture; correcting and rerunning only that control passed1 with5 excluded, giving six validated distinct baseline cases (three passed, three failed) without repeating the valid baseline. Attachment cleanup now retains upload rows/files referenced by live objects or their orderedItems/items edit histories, propagates storage errors to Oban and removes metadata only after successful storage deletion. Database lookups are bounded at15 seconds. Read-only standby EXPLAIN exposed the old full-table upload scan; replaced it with typed JSONB-array containment that uses the existing GIN index even in a prepared generic plan. Final indexed source passed48 focused cases, native formatting and warning-strict compilation. No runtime benchmark, live DDL, production media deletion or deployment occurred. Broader typed references and concurrent creation remain open.

- UF-ATTACHMENT-CLEANUP-LIVE-REFERENCE-RETRY-INTEGRITY: Protect current and retained-revision attachment usage rather than assuming upload-row counts prove a file is unused. Keep upload metadata and propagate uploader failures for retries. Replace the full-table upload lookup with typed indexed JSON containment and bound database lookups. Preserve ownership and duplicate-upload controls. Concurrent creation, non-post media and complete HA/release qualification remain pending. 6 regression cases added. Scoped qualification passed: 48 tests; evidence: qualification-048-reference-red.log, qualification-048-reference-control.log, qualification-048-reference-indexed.log, qualification-048-live-readonly-plans.log, qualification-048-indexed-live-readonly-plan.log, qualification-native-api-ui-048-result.json, qualification-048-indexed-qualified-hashes.json.
- UF-ATTACHMENT-CLEANUP-PAYLOAD-MINIMIZATION: New cleanup jobs retain only id, actor and attachment ownership fields, not deleted body/edit history, and skip empty work. Those payload regressions remain passing in048. The separately tracked048 worker repair now protects existing live/revision media references and storage-error retries. Legacy queued content and broader resource-reference qualification remain open. 2 regression cases added. Scoped qualification passed: 48 tests; evidence: qualification-048-reference-red.log, qualification-048-reference-control.log, qualification-048-reference-indexed.log, qualification-048-live-readonly-plans.log, qualification-048-indexed-live-readonly-plan.log, qualification-native-api-ui-048-result.json, qualification-048-indexed-qualified-hashes.json.

Canonical source and changelog hashes are recorded. 66 unique source findings are staged across 217 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- 048 final indexed source passed48/48 focused cases, including six new worker regressions, native formatting and warning-strict compilation. Private PostgreSQL stopped. Baseline accounting excludes the invalid ownership-control fixture; corrected only that control, no repeat of valid old-source cases.
- 047's unproved shared live/revision upload-reference and swallowed storage-error signals now have direct native regressions and scoped repairs. Do not confuse this with complete typed-orphan, all-resource or HA proof.
- Read-only production standby EXPLAIN showed GIN bitmap plans for reference protection and typed JSONB-array upload lookup, including a forced generic prepared plan. The legacy lookup was a full-table scan. No ANALYZE, production status-content read, runtime benchmark, DDL or stored write occurred.
- Next directly test cleanup against non-post references: User avatar/banner/background, world-specific covers/model files and retained staff/archive media. Inspect actual owning schemas and workflows before claiming complete resource reclamation.
- Prove concurrent reference creation versus cleanup before claiming a race-free media lifecycle. Existing-reference SELECTs alone do not serialize a new writer; retain this release requirement.
- Broader typed-orphan aliases and Forgejo auth-join comparison rows remain assessment items; neither was closed by this worker proof. Legacy job payload minimization and complete HA cache/index behavior remain open under deletion-history qualification.
- Continue remaining native comparisons, then consolidated strict BE/FE suites/lint, compatible dependency/vendor security qualification, B-to-A rollout and every accessible page ten-minute browser/backend soak. FE source unchanged in this BE-only batch.
- Live HA remains uf-peer-media-20261002 v3.8.0. No production social actions, media removals, live DDL, service restarts or deployments occurred.

## Native API/UI pass: native-api-ui-049

Checkpoint UTC: 2026-10-04T01:11:01.608Z. Original 1,250: 847 closed/consolidated, 403 retained. Entire ledger: 1412 rows, 961 closed and 451 open (378 assessment, 73 qualification).

Reproduced eight non-post media-loss cases; implemented indexed profile and arbitrary nested object URI protection with conservative upload classification, 18 regressions, and fail-closed concurrent migration controls. Final native source passed44 focused cases and six migration controls. Complete typed references, concurrency, deferred reclamation and live deployment remain unproved.

- UF-MEDIA-CLEANUP-PROFILE-AND-EXTENSION-REFERENCES: Attachment-only cleanup deleted media still referenced by profile images, specialized custom object fields, or inline HTML. Added indexed vocabulary-independent URI guards, conservative upload provenance/classification, and safe concurrent migration verification. 18 regression cases added. Scoped qualification passed: true tests; evidence: qualification-049-specialized-red.log, qualification-049-migration-lifecycle.log, qualification-native-api-ui-049-result.json, qualification-049-qualified-hashes.json.

Canonical source and changelog hashes are recorded. 67 unique source findings are staged across 220 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- 049 supersedes the unproved profile/custom-object portion of048: eight valid old-source failures became44 passing focused tests with18 new regressions. URI projection covers retained object data/history and avatar/banner/background without a vocabulary-name whitelist.
- 049 concurrent indexes and versioned immutable functions passed interrupted retry, wrong-body and wrong-index refusal, rollback/reapply, explicitly prepared indexed generic plans, and settings restoration across the entire private ordinary connection pool. Final native formatting/strict compile passed; private PostgreSQL stopped.
- Do not infer complete media lifecycle safety: directly assess staff/archive/scheduled/library owners, serialize or otherwise safely handle concurrent new references, and implement deferred reclamation when protected references later disappear. SELECT guards alone do not prevent a concurrent writer.
- The added URI expression indexes have private functional/indexability proof, not live build cost/latency/disk proof. Qualify deployment resource footprint before production DDL; no live DDL, media removals, content changes, service restarts or deployment occurred in049.
- Continue remaining native comparisons, then consolidated strict BE/FE tests/lint and compatible latest dependency/vendor/security gates, B-to-A HA deployment and every accessible page ten-minute browser/backend soak. FE source unchanged in this BE-only batch.

## Native API/UI pass: native-api-ui-050

Checkpoint UTC: 2026-10-04T01:46:25.198Z. Original 1,250: 847 closed/consolidated, 403 retained. Entire ledger: 1412 rows, 961 closed and 451 open (378 assessment, 73 qualification).

Extended media reclamation guards to scheduled snapshots and legacy string/integer upload IDs, retained book-shelf presentation/URIs, and Flag inline-media snapshots. Six native old-source failures and one valid unrelated cleanup control; final51 focused tests and six migration controls passed. Full lifecycle, archive privacy, parent-object pruning and deployment remain open.

- UF-MEDIA-CLEANUP-SCHEDULED-LIBRARY-REPORT-OWNERS: Objects/profile-only cleanup ignored scheduled attachment snapshots and IDs, persistent shelf metadata/URIs, and retained Flag content. Added independent owning-table guards with bounded verified concurrent indexes and fixed partial-report predicate. 7 regression cases added. Scoped qualification passed: true tests; evidence: qualification-050-workflow-red-original.log, qualification-050-workflow-red-scheduled.log, qualification-050-workflow-green.log, qualification-050-migration-lifecycle.log, qualification-native-api-ui-050-result.json, qualification-050-qualified-hashes.json.

Canonical source and changelog hashes are recorded. 68 unique source findings are staged across 222 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- 050 supersedes the unproved scheduled/library/retained-Flag reference portions of049: six distinct native deletion failures plus a passing unrelated cleanup control; final51 focused cases with7 new regressions. Four invalid timestamp fixtures were excluded, corrected and rerun affected-only, never counted as source failures.
- 050 workflow indexes passed interrupted retry, wrong GIN operator class and wrong report predicate refusal, down/up with URI function preserved, all-pool settings restoration, and prepared generic OR/partial query plans. Selective report plan used1000 private fixtures, all rolled back; statistics refreshed afterward. Final native formatting/strict compile passed and private PostgreSQL stopped.
- Do not infer complete or privacy-perfect archival lifecycle from retained Flag-media protection. Review archive copies/access/retention and other configured or indirect owners. Backup ZIPs and archive imports use separate storage paths, not upload Object rows, and were not given blanket media-retention claims.
- Next assess whether parent Object pruning protects persistent world/library references, not just the physical upload. A kept shelf presentation does not prove its canonical Book object survives pruning. Full typed-orphan comparison remains open.
- Prove concurrent reference creation versus reclamation and deferred cleanup after the last protected owner disappears. Existing-reference SELECTs alone are not race serialization; successful protected cleanup jobs alone do not schedule eventual reclamation.
- Added expression/partial indexes have private functional/query-plan proof, not live build latency/disk proof. Bound and qualify production build footprint before any live DDL. No production content writes, media deletions, DDL, service restart or deployment occurred in050; FE source unchanged.
- Continue remaining native comparisons, then consolidated strict BE/FE tests/lint, compatible latest dependency/vendor/security qualification, B-to-A HA deployment and every accessible page ten-minute browser/backend soak. Keep goal active and incomplete.

## Native API/UI pass: native-api-ui-051

Checkpoint UTC: 2026-10-04T02:48:03.615Z. Original 1,250: 847 closed/consolidated, 403 retained. Entire ledger: 1412 rows, 961 closed and 451 open (378 assessment, 73 qualification).

Repaired six reproduced parent-loss seams: shared durable library and scheduled-parent retention now protects automatic post/group cleanup and manual pruning, with bounded API-ID conversion and orphan-envelope guards. All 62 focused native cases passed; consolidated release qualification and HA deployment remain pending.

- durable_workflow_parent_retention: Keep live cached parents and their envelopes for durable local bookshelves and scheduled replies/quotes across automatic and manual cleanup, without pinning unrelated remote graph references or overriding remote Delete authorization. 23 regression cases added. Scoped qualification passed: 62 tests; evidence: qualification-051-persistent-world-red-original.log, qualification-051-persistent-world-red-group-clean.log, qualification-051-persistent-world-green.log, qualification-native-api-ui-051-result.json.

Canonical source and changelog hashes are recorded. 69 unique source findings are staged across 227 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Full matrix source assessment and consolidated strict BE/FE tests, lint and dependency/vendor security gates remain open; no accumulated batch has been deployed.
- Prove multi-node/in-flight actor cache behavior and account-deletion auth-join/FK completeness before closing their retained rows.
- Serialize or otherwise prove concurrent schedule/library/media reference insertion against destructive cleanup; the new final recheck narrows but does not eliminate that race.
- Review other durable owners, including world_object_states, archive/access rules and configured/indirect assets, before claiming complete workflow/media retention coverage.
- Prove group cache-eviction Tombstone behavior does not incorrectly block refetch of still-live remote posts; the corrected negative control records existing behavior, not its correctness.
- Qualify actual scheduled publication after retention, deferred attachment cleanup when protections disappear, and lifecycle reconciliation, not just retained row eligibility.
- Measure production plan/footprint and concurrent index build budgets for the staged media/reference migrations before live DDL.
- Finish dependency/vendor advisory fixes, full FE build and consolidated release gates, then B-to-A deployment and every-accessible-page ten-minute browser/backend soak.

## Native API/UI pass: native-api-ui-052

Checkpoint UTC: 2026-10-04T03:51:06.298Z. Original 1,250: 848 closed/consolidated, 402 retained. Entire ledger: 1412 rows, 962 closed and 450 open (376 assessment, 74 qualification).

Repaired post-detail route readiness, stale cursor and retry ownership, rendered-post focus/centering, and unmounted delayed search. All 27 focused cases and strict scoped ESLint passed without test warnings. One native search-equivalence comparison closed; actual browser layout and consolidated release qualification remain pending.

- thread_route_readiness_and_rendered_focus: Keep post-detail loading, errors, cursors and retries within the committed route visit; center/focus the rendered post once only, without stealing subsequent user intent. 22 regression cases added. Scoped qualification passed: 22 tests; evidence: qualification-052-navigation-red-native.log, qualification-052-navigation-red-native-result.json, qualification-052-navigation-green-native.log, qualification-052-navigation-green-native-result.json, qualification-052-navigation-lint-fix.log, qualification-052-navigation-lint-fix-result.json.
- search_route_delayed_submission_cleanup: Cancel a debounced automatic search when its page unmounts while preserving an active search submission. 2 regression cases added. Scoped qualification passed: 2 tests; evidence: qualification-052-navigation-red-native.log, qualification-052-navigation-red-native-result.json, qualification-052-navigation-green-native.log, qualification-052-navigation-green-native-result.json, qualification-052-navigation-lint-fix.log, qualification-052-navigation-lint-fix-result.json.

Canonical source and changelog hashes are recorded. 71 unique source findings are staged across 236 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Full matrix source assessment and consolidated strict BE/FE tests, lint and dependency/vendor security gates remain open; no accumulated batch has been deployed.
- Prove multi-node/in-flight actor cache behavior and account-deletion auth-join/FK completeness before closing their retained rows.
- Serialize or otherwise prove concurrent schedule/library/media reference insertion against destructive cleanup; the new final recheck narrows but does not eliminate that race.
- Review other durable owners, including world_object_states, archive/access rules and configured/indirect assets, before claiming complete workflow/media retention coverage.
- Prove group cache-eviction Tombstone behavior does not incorrectly block refetch of still-live remote posts; the corrected negative control records existing behavior, not its correctness.
- Qualify actual scheduled publication after retention, deferred attachment cleanup when protections disappear, and lifecycle reconciliation, not just retained row eligibility.
- Measure production plan/footprint and concurrent index build budgets for the staged media/reference migrations before live DDL.
- Finish dependency/vendor advisory fixes, full FE build and consolidated release gates, then B-to-A deployment and every-accessible-page ten-minute browser/backend soak.
- Prove actual browser post centering/focus, sticky-header offsets and virtualized mount readiness on fresh/internal navigation without user-intent stealing; DOM tests do not close the browser/layout gate.

## Native API/UI pass: native-api-ui-053

Checkpoint UTC: 2026-10-04T04:18:43.619Z. Original 1,250: 848 closed/consolidated, 402 retained. Entire ledger: 1412 rows, 962 closed and 450 open (376 assessment, 74 qualification).

Reproduced eight failures in fifteen native remote-emoji cases, then repaired no-clobber publication, independent staging ownership, late shortcode arrivals, malformed queued URLs and empty responses. Forty focused native cases, native formatting and warning-strict compilation passed; exact qualified files synchronized to canonical BE. Manual pack lifecycle and HA media ownership remain open, so this peer row and the overall goal remain incomplete.

- remote_emoji_no_clobber_publication_and_queue_input: Preserve complete working emoji files against late filesystem writers, use exclusively owned random staging names and no-clobber publication, reject malformed queued URLs and empty responses, while preserving actor-host admission, CDN support and transient retries. 25 regression cases added. Scoped qualification passed: 40 tests; evidence: qualification-053-emoji-red-transport.log, qualification-053-emoji-red-result.json, qualification-053-emoji-green-transport.log, qualification-053-emoji-green-result.json, qualification-053-qualified-hashes.log, qualification-native-api-ui-053-result.json.

Canonical source and changelog hashes are recorded. 72 unique source findings are staged across 240 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Full matrix source assessment and consolidated strict BE/FE tests, lint and dependency/vendor security gates remain open; no accumulated batch has been deployed.
- Prove multi-node/in-flight actor cache behavior and account-deletion auth-join/FK completeness before closing their retained rows.
- Serialize or otherwise prove concurrent schedule/library/media reference insertion against destructive cleanup; the new final recheck narrows but does not eliminate that race.
- Review other durable owners, including world_object_states, archive/access rules and configured/indirect assets, before claiming complete workflow/media retention coverage.
- Prove group cache-eviction Tombstone behavior does not incorrectly block refetch of still-live remote posts; the corrected negative control records existing behavior, not its correctness.
- Qualify actual scheduled publication after retention, deferred attachment cleanup when protections disappear, and lifecycle reconciliation, not just retained row eligibility.
- Measure production plan/footprint and concurrent index build budgets for the staged media/reference migrations before live DDL.
- Finish dependency/vendor advisory fixes, full FE build and consolidated release gates, then B-to-A deployment and every-accessible-page ten-minute browser/backend soak.
- Prove actual browser post centering/focus, sticky-header offsets and virtualized mount readiness on fresh/internal navigation without user-intent stealing; DOM tests do not close the browser/layout gate.
- Repair and qualify manual remote emoji pack downloads: direct destination extraction, failure preservation, malformed checksum/status handling, manifest ownership and archive promotion remain open.
- Prove coordinated shortcode ownership and permission/error handling across replicated-local HA roots and final outside-writer different-extension races; complete no-clobber bytes per destination are not cross-root consensus.
- Review legacy blank/corrupt emoji and orphan staging cleanup using provenance and age bounds, without deleting operator files indiscriminately.

## Native API/UI pass: native-api-ui-054

Checkpoint UTC: 2026-10-04T05:04:05.228Z. Original 1,250: 848 closed/consolidated, 402 retained. Entire ledger: 1412 rows, 962 closed and 450 open (376 assessment, 74 qualification).

Reproduced26 failures in a clean28-case old-source pack baseline, then repaired remote pack wire validation, digest/status handling, inventory/path preflight, query encoding, metadata retention and API failure attribution while preserving valid refreshes. All100 focused native cases, native formatting and warning-strict compilation passed; five exact qualified files synchronized to canonical BE. Archive activation, crash recovery and HA pack ownership remain open.

- remote_emoji_pack_wire_integrity_and_metadata: Validate pack URLs, local aliases, response shapes, inventories, HTTP statuses, digest encodings and archive member presence before ordinary extraction; encode query parameters and preserve fallback metadata and returned counts without disabling authorized refreshes. 26 regression cases added. Scoped qualification passed: 100 tests; evidence: qualification-054-pack-red-transport.log, qualification-054-pack-red-result.json, qualification-054-pack-green-transport.log, qualification-054-pack-green-result.json, qualification-054-qualified-hashes.log, qualification-native-api-ui-054-result.json.
- emoji_pack_api_failure_attribution: Separate invalid client/capability selections and failed peer responses from genuine server-side pack storage failures in real controller responses and OpenAPI schemas, retaining local500 diagnostics instead of broadly suppressing errors. 3 regression cases added. Scoped qualification passed: 100 tests; evidence: qualification-054-pack-red-transport.log, qualification-054-pack-red-result.json, qualification-054-pack-green-transport.log, qualification-054-pack-green-result.json, qualification-054-qualified-hashes.log, qualification-native-api-ui-054-result.json.

Canonical source and changelog hashes are recorded. 74 unique source findings are staged across 245 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Full matrix source assessment and consolidated strict BE/FE tests, lint and dependency/vendor security gates remain open; no accumulated batch has been deployed.
- Prove multi-node/in-flight actor cache behavior and account-deletion auth-join/FK completeness before closing their retained rows.
- Serialize or otherwise prove concurrent schedule/library/media reference insertion against destructive cleanup; the new final recheck narrows but does not eliminate that race.
- Review other durable owners, including world_object_states, archive/access rules and configured/indirect assets, before claiming complete workflow/media retention coverage.
- Prove group cache-eviction Tombstone behavior does not incorrectly block refetch of still-live remote posts; the corrected negative control records existing behavior, not its correctness.
- Qualify actual scheduled publication after retention, deferred attachment cleanup when protections disappear, and lifecycle reconciliation, not just retained row eligibility.
- Measure production plan/footprint and concurrent index build budgets for the staged media/reference migrations before live DDL.
- Finish dependency/vendor advisory fixes, full FE build and consolidated release gates, then B-to-A deployment and every-accessible-page ten-minute browser/backend soak.
- Prove actual browser post centering/focus, sticky-header offsets and virtualized mount readiness on fresh/internal navigation without user-intent stealing; DOM tests do not close the browser/layout gate.
- Prove coordinated shortcode ownership and permission/error handling across replicated-local HA roots and final outside-writer different-extension races; complete no-clobber bytes per destination are not cross-root consensus.
- Review legacy blank/corrupt emoji and orphan staging cleanup using provenance and age bounds, without deleting operator files indiscriminately.
- Finish manual emoji pack lifecycle repair: stage and verify the archive manifest, serialize authorized pack writers/readers, preserve active data through write failures, and recover interrupted activation before claiming safe replacement.
- Review URL/JSON/status handling for fallback metadata edits, direct URL/upload imports and existing local manifest corruption; download boundary qualification does not prove all pack operations.
- Complete dependency/vendor advisory fixes, consolidated strict release gates, B-to-A deployment and every-accessible-page ten-minute browser/backend soak; none is replaced by the100-case scoped run.

## Native API/UI pass: native-api-ui-055

Checkpoint UTC: 2026-10-04T05:39:32.188Z. Original 1,250: 848 closed/consolidated, 402 retained. Entire ledger: 1412 rows, 962 closed and 450 open (376 assessment, 74 qualification).

Repaired corrupt local emoji manifests, string/atom fallback metadata validation, URL and HTTP/body handling, and exclusive direct-import directory creation. A corrected49-case baseline reproduced43 source failures with a valid import control.149 focused cases passed with native formatting and warning-strict compilation; four exact formatted source/test files synchronized. Full replacement/crash recovery, HA ownership and release qualification remain open. No production changes.

- UF-EMOJI-MANIFEST-LOAD-BOUNDARY: Decode and validate local pack manifests without raising, retain operator files on corruption, preserve valid catalogue entries and basename compatibility, and return an explicit documented corrupt-manifest API error. 19 regression cases added. Scoped qualification passed: 149 tests; evidence: qualification-055-pack-red-transport.log, qualification-055-pack-red-result.json, qualification-055-pack-green-transport.log, qualification-055-pack-green-result.json, qualification-055-qualified-hashes.log, qualification-native-api-ui-055-result.json.
- UF-EMOJI-FALLBACK-METADATA-INTEGRITY: Normalize string/OpenAPI atom metadata without atom creation or conflicting aliases; validate fallback URL, HTTP status, bytes and inventory before saving checksums; preserve existing metadata on failure and document gateway attribution. 22 regression cases added. Scoped qualification passed: 149 tests; evidence: qualification-055-pack-red-transport.log, qualification-055-pack-red-result.json, qualification-055-pack-green-transport.log, qualification-055-pack-green-result.json, qualification-055-qualified-hashes.log, qualification-native-api-ui-055-result.json.
- UF-EMOJI-DIRECT-IMPORT-CREATION-RACE: Reject invalid direct-import names/URLs/bodies before mkdir and use exclusive directory creation so a pack installed during HTTP cannot be overwritten. This is not crash-safe archive replacement. 8 regression cases added. Scoped qualification passed: 149 tests; evidence: qualification-055-pack-red-transport.log, qualification-055-pack-red-result.json, qualification-055-pack-green-transport.log, qualification-055-pack-green-result.json, qualification-055-qualified-hashes.log, qualification-native-api-ui-055-result.json.

Canonical source and changelog hashes are recorded. 77 unique source findings are staged across 246 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Full matrix source assessment and consolidated strict BE/FE tests, lint and dependency/vendor security gates remain open; no accumulated batch has been deployed.
- Prove multi-node/in-flight actor cache behavior and account-deletion auth-join/FK completeness before closing their retained rows.
- Serialize or otherwise prove concurrent schedule/library/media reference insertion against destructive cleanup; the new final recheck narrows but does not eliminate that race.
- Review other durable owners, including world_object_states, archive/access rules and configured/indirect assets, before claiming complete workflow/media retention coverage.
- Prove group cache-eviction Tombstone behavior does not incorrectly block refetch of still-live remote posts; the corrected negative control records existing behavior, not its correctness.
- Qualify actual scheduled publication after retention, deferred attachment cleanup when protections disappear, and lifecycle reconciliation, not just retained row eligibility.
- Measure production plan/footprint and concurrent index build budgets for the staged media/reference migrations before live DDL.
- Finish dependency/vendor advisory fixes, full FE build and consolidated release gates, then B-to-A deployment and every-accessible-page ten-minute browser/backend soak.
- Prove actual browser post centering/focus, sticky-header offsets and virtualized mount readiness on fresh/internal navigation without user-intent stealing; DOM tests do not close the browser/layout gate.
- Prove coordinated shortcode ownership and permission/error handling across replicated-local HA roots and final outside-writer different-extension races; complete no-clobber bytes per destination are not cross-root consensus.
- Review legacy blank/corrupt emoji and orphan staging cleanup using provenance and age bounds, without deleting operator files indiscriminately.
- Finish manual emoji pack lifecycle repair: stage and verify the archive manifest, serialize authorized pack writers/readers, preserve active data through write failures, and recover interrupted activation before claiming safe replacement.
- Complete dependency/vendor advisory fixes, consolidated strict release gates, B-to-A deployment and every-accessible-page ten-minute browser/backend soak; none is replaced by the100-case scoped run.
- Direct-import boundary and concurrent-creation guard are scoped proved; staging, embedded archive manifest ownership, partial extraction/crash recovery, save-pack atomic writes and all-writer/read coordination remain open.
- 149 focused native cases pass; do not repeat old-source baselines or infer full BE/FE/security/browser/HA/deployment qualification from this scoped run. Canonical FE is unchanged in this BE-only batch.

## Native API/UI pass: native-api-ui-056

Checkpoint UTC: 2026-10-04T07:06:48.839Z. Original 1,250: 848 closed/consolidated, 402 retained. Entire ledger: 1412 rows, 962 closed and 450 open (374 assessment, 76 qualification).

Implemented staged emoji-pack publication, local reader/writer coordination, ownership-checked interrupted-install recovery with a fair bounded janitor, symmetric cache retirement and full-inventory archive metadata before pagination. Corrected baseline passes15/20 with five old-source API regressions;172 focused cases pass including23 new. Eight exact native-formatted files synchronized. HA replication/consensus and consolidated release/deployment qualification remain open; production and FE unchanged.

- UF-EMOJI-PACK-STAGED-PUBLICATION: Stage complete imports before publication, check the embedded manifest against remote inventory, publish new directories atomically and replace existing manifests last while preserving historical/unlisted assets. 10 regression cases added. Scoped qualification passed: 172 tests; evidence: qualification-056-first-transport.log, qualification-056-first-transport-result.json, qualification-056-second-transport.log, qualification-056-second-transport-result.json, qualification-056-third-transport.log, qualification-056-third-transport-result.json, qualification-056-transport.log, qualification-056-transport-result.json, qualification-056-qualified-hashes.log, qualification-native-api-ui-056-result.json.
- UF-EMOJI-PACK-OWNED-RECOVERY-JANITOR: Recover interrupted owned publications using verified backups and file identities, preserve collisions and operator writes, clean failed owned candidates, and continue bounded recovery despite conflicting journals while reporting errors and reloading successful recoveries. 8 regression cases added. Scoped qualification passed: 172 tests; evidence: qualification-056-first-transport.log, qualification-056-first-transport-result.json, qualification-056-second-transport.log, qualification-056-second-transport-result.json, qualification-056-third-transport.log, qualification-056-third-transport-result.json, qualification-056-transport.log, qualification-056-transport-result.json, qualification-056-qualified-hashes.log, qualification-native-api-ui-056-result.json.
- UF-EMOJI-CACHE-RETIREMENT-WRITER-REBASE: Serialize local pack readers/writers and rebase stale editors on the latest manifest; retire deleted ETS emoji entries without clearing the whole cache. 3 regression cases added. Scoped qualification passed: 172 tests; evidence: qualification-056-first-transport.log, qualification-056-first-transport-result.json, qualification-056-second-transport.log, qualification-056-second-transport-result.json, qualification-056-third-transport.log, qualification-056-third-transport-result.json, qualification-056-transport.log, qualification-056-transport-result.json, qualification-056-qualified-hashes.log, qualification-native-api-ui-056-result.json.
- UF-EMOJI-PACK-PAGINATED-ARCHIVE-CACHE: Calculate downloadability and archive checksums from the complete pack before projecting a paginated file list, preventing zero/count-only and partial metadata pages from poisoning the shared archive cache. 2 regression cases added. Scoped qualification passed: 172 tests; evidence: qualification-056-first-transport.log, qualification-056-first-transport-result.json, qualification-056-second-transport.log, qualification-056-second-transport-result.json, qualification-056-third-transport.log, qualification-056-third-transport-result.json, qualification-056-transport.log, qualification-056-transport-result.json, qualification-056-qualified-hashes.log, qualification-native-api-ui-056-result.json.

Canonical source and changelog hashes are recorded. 81 unique source findings are staged across 251 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Full matrix source assessment and consolidated strict BE/FE tests, lint and dependency/vendor security gates remain open; no accumulated batch has been deployed.
- Prove multi-node/in-flight actor cache behavior and account-deletion auth-join/FK completeness before closing their retained rows.
- Serialize or otherwise prove concurrent schedule/library/media reference insertion against destructive cleanup; the new final recheck narrows but does not eliminate that race.
- Review other durable owners, including world_object_states, archive/access rules and configured/indirect assets, before claiming complete workflow/media retention coverage.
- Prove group cache-eviction Tombstone behavior does not incorrectly block refetch of still-live remote posts; the corrected negative control records existing behavior, not its correctness.
- Qualify actual scheduled publication after retention, deferred attachment cleanup when protections disappear, and lifecycle reconciliation, not just retained row eligibility.
- Measure production plan/footprint and concurrent index build budgets for the staged media/reference migrations before live DDL.
- Finish dependency/vendor advisory fixes, full FE build and consolidated release gates, then B-to-A deployment and every-accessible-page ten-minute browser/backend soak.
- Prove actual browser post centering/focus, sticky-header offsets and virtualized mount readiness on fresh/internal navigation without user-intent stealing; DOM tests do not close the browser/layout gate.
- Prove coordinated shortcode ownership and permission/error handling across replicated-local HA roots and final outside-writer different-extension races; complete no-clobber bytes per destination are not cross-root consensus.
- Review legacy blank/corrupt emoji and orphan staging cleanup using provenance and age bounds, without deleting operator files indiscriminately.
- Complete dependency/vendor advisory fixes, consolidated strict release gates, B-to-A deployment and every-accessible-page ten-minute browser/backend soak; none is replaced by the100-case scoped run.
- Qualify HA emoji publication before deployment: exclude reserved candidate names from replication, coordinate competing application-node writers, and prove remote-node cache reload and bulk/API coherence. The new coordinator is explicitly local-only.
- Twenty-three new native cases and172 focused passes do not replace consolidated release/security/dependency/browser/HA gates. Baseline15/20 proves five old-source API defects; other new cases are safety controls, not17 old-source defects from the invalid first attempt. The stock import test additionally exposed server-side shared-archive poisoning by metadata pagination.
- Recovery covers interrupted application processes and ordinary I/O errors, not guaranteed filesystem/power-loss durability. Keep uncertain journals for operator investigation instead of deleting them.

## Native API/UI pass: native-api-ui-057

Checkpoint UTC: 2026-10-04T08:04:16.335Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (371 assessment, 78 qualification).

Three native media/upload repair areas implemented: checked inline temporary-file admission and descriptor ownership, inclusive byte limits, and escaped cosmetic proxy filenames with rolling ban-cache aliases. Thirty new focused cases and 133 combined passes; corrected frozen baseline 18/30. Seven exact native-formatted files accepted. Existing raw/range/real-preview and storage-admission controls passed. FE and production unchanged; consolidated qualification and HA deployment remain open.

- UF-INLINE-UPLOAD-IO-ADMISSION: Validate detected MIME before allocating a tempfile; check allocation/write outcomes, close the write descriptor and remove failed owned candidates before uploader admission. 5 regression cases added. Scoped qualification passed: 133 tests; evidence: qualification-057-first-transport.log, qualification-057-first-transport-result.json, qualification-057-transport.log, qualification-057-transport-result.json, qualification-057-qualified-hashes.log, qualification-native-api-ui-057-result.json.
- UF-UPLOAD-INCLUSIVE-BYTE-LIMIT: Apply the same inclusive configured byte limit to decoded inline and multipart uploads, while rejecting bytes above it. 4 regression cases added. Scoped qualification passed: 133 tests; evidence: qualification-057-first-transport.log, qualification-057-first-transport-result.json, qualification-057-transport.log, qualification-057-transport-result.json, qualification-057-qualified-hashes.log, qualification-native-api-ui-057-result.json.
- UF-MEDIA-PROXY-COSMETIC-FILENAME-COMPATIBILITY: Escape cosmetic proxy filenames without changing signed origins or existing valid percent escapes; preserve and symmetrically remove old/new ban-cache aliases during rolling updates. 11 regression cases added. Scoped qualification passed: 133 tests; evidence: qualification-057-first-transport.log, qualification-057-first-transport-result.json, qualification-057-transport.log, qualification-057-transport-result.json, qualification-057-qualified-hashes.log, qualification-native-api-ui-057-result.json.

Canonical source and changelog hashes are recorded. 84 unique source findings are staged across 258 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Full matrix source assessment and consolidated strict BE/FE tests, lint and dependency/vendor security gates remain open; no accumulated batch has been deployed.
- Prove multi-node/in-flight actor cache behavior and account-deletion auth-join/FK completeness before closing their retained rows.
- Serialize or otherwise prove concurrent schedule/library/media reference insertion against destructive cleanup; the new final recheck narrows but does not eliminate that race.
- Review other durable owners, including world_object_states, archive/access rules and configured/indirect assets, before claiming complete workflow/media retention coverage.
- Prove group cache-eviction Tombstone behavior does not incorrectly block refetch of still-live remote posts; the corrected negative control records existing behavior, not its correctness.
- Qualify actual scheduled publication after retention, deferred attachment cleanup when protections disappear, and lifecycle reconciliation, not just retained row eligibility.
- Measure production plan/footprint and concurrent index build budgets for the staged media/reference migrations before live DDL.
- Finish dependency/vendor advisory fixes, full FE build and consolidated release gates, then B-to-A deployment and every-accessible-page ten-minute browser/backend soak.
- Prove actual browser post centering/focus, sticky-header offsets and virtualized mount readiness on fresh/internal navigation without user-intent stealing; DOM tests do not close the browser/layout gate.
- Prove coordinated shortcode ownership and permission/error handling across replicated-local HA roots and final outside-writer different-extension races; complete no-clobber bytes per destination are not cross-root consensus.
- Review legacy blank/corrupt emoji and orphan staging cleanup using provenance and age bounds, without deleting operator files indiscriminately.
- Complete dependency/vendor advisory fixes, consolidated strict release gates, B-to-A deployment and every-accessible-page ten-minute browser/backend soak; none is replaced by the100-case scoped run.
- Qualify HA emoji publication before deployment: exclude reserved candidate names from replication, coordinate competing application-node writers, and prove remote-node cache reload and bulk/API coherence. The new coordinator is explicitly local-only.
- Twenty-three new native cases and172 focused passes do not replace consolidated release/security/dependency/browser/HA gates. Baseline15/20 proves five old-source API defects; other new cases are safety controls, not17 old-source defects from the invalid first attempt. The stock import test additionally exposed server-side shared-archive poisoning by metadata pagination.
- Recovery covers interrupted application processes and ordinary I/O errors, not guaranteed filesystem/power-loss durability. Keep uncertain journals for operator investigation instead of deleting them.
- Thirty new media/upload cases and 133 focused passes do not replace consolidated release, dependency/vendor security, browser or HA qualification. The ten response/storage controls document existing behavior, not ten newly repaired bugs.
- Qualify rolling media URL output and old/new moderation keys through both real application nodes and browser routes; external invalidation providers may also require purging historical cosmetic URL variants.

## Native API/UI pass: native-api-ui-058

Checkpoint UTC: 2026-10-04T08:57:55.962Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (370 assessment, 79 qualification).

Compared configured-theme controls and native discovery/search ownership. Four complete peer diffs were read in this pass; WordPress inspector human-source changes were screened, but its generated bundle was not fully reviewed. Implemented four native improvements with 29 new cases; all 33 scoped tests, including four existing controls, pass. The frozen pre-change source fails 26 of those 29 new cases with no runtime/import failures, and strict scoped ESLint passes with zero warnings. No peer rows are closed merely because this focused batch passed. iOS navigation-triggered keyboard behavior, modal-root hit testing, standalone composer history and inspector selection remain explicit unfinished comparisons. Canonical product code and changelogs are updated; global release qualification and HA deployment are not complete.

- UF-CONFIGURED-BUTTON-FOREGROUND-CONTRAST: Configured button colors now retain their background and receive matching readable foreground tokens for normal, hover, focus and dark variants. 14 regression cases added. Scoped qualification passed: 14 tests; evidence: E:\codex-state\unfathomably-matrix-tiered-20261002\qualification-native-api-ui-058-result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-green-2026-10-04T08-57-37-601Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-lint-2026-10-04T08-53-42-853Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-baseline-2026-10-04T08-51-57-378Z\result.json.
- UF-SHARED-SEARCH-DEBOUNCE-OWNERSHIP: Shared search fields display the canonical query, cancel stale or duplicate submissions, preserve unrelated tokens and do not resolve whitespace-only input. 9 regression cases added. Scoped qualification passed: 9 tests; evidence: E:\codex-state\unfathomably-matrix-tiered-20261002\qualification-native-api-ui-058-result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-green-2026-10-04T08-57-37-601Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-lint-2026-10-04T08-53-42-853Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-baseline-2026-10-04T08-51-57-378Z\result.json.
- UF-DISCOVERY-SEARCH-ROUTE-READINESS: Signed-in discovery exposes the actual search workflow on the main route; tabs follow current navigation and avoid redundant same-filter searches. 5 regression cases added. Scoped qualification passed: 5 tests; evidence: E:\codex-state\unfathomably-matrix-tiered-20261002\qualification-native-api-ui-058-result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-green-2026-10-04T08-57-37-601Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-lint-2026-10-04T08-53-42-853Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-baseline-2026-10-04T08-51-57-378Z\result.json.
- UF-BLACK-SEARCH-FIELD-SURFACE: Search inputs use the same configured black-mode surface as normal inputs instead of an inconsistent gray field. 1 regression cases added. Scoped qualification passed: 1 tests; evidence: E:\codex-state\unfathomably-matrix-tiered-20261002\qualification-native-api-ui-058-result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-green-2026-10-04T08-57-37-601Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-lint-2026-10-04T08-53-42-853Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-058-baseline-2026-10-04T08-51-57-378Z\result.json.

Canonical source and changelog hashes are recorded. 88 unique source findings are staged across 266 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Build production CSS and verify actual configured palette variables, computed button contrast, hover/focus/dark behavior and mobile discovery navigation in a real browser; token and luminance tests do not establish site-wide accessibility.
- Complete iOS navigation-owned keyboard/hit-testing, actual modal-root, standalone composer-history and inspector-selection comparisons; this batch must not close those rows from partial native ownership evidence.
- Preserve all previous RequiredFollowups in source-change-receipt-native-api-ui-058.json, including private backend, HA in-flight deletion/cache/FK, janitor races, media projection/index budget, emoji consensus and pack-replication gates.
- Resolve consolidated backend-suite/Credo gates and dependency/vendor security findings, including Gun/Cowlib and braces/micromatch advisories; do not deploy unresolved security or release failures.
- Finish retained matrix comparisons, then run consolidated strict tests/lint/build/dependency qualification once for the final accumulated source.
- Build one immutable FE artifact, deploy backend/frontend B before A through the HA skills, and complete every accessible page ten-minute browser/backend soak without production posts, follows, reactions, DMs, accounts or tokens.

## Native API/UI pass: native-api-ui-059

Checkpoint UTC: 2026-10-04T09:40:03.791Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (369 assessment, 80 qualification).

Compared four retained NeoDB, Mastodon and Pixelfed primary patches with native column controls, source-only cards and both audio discovery adapters. Implemented five native improvements: bounded duration normalization/display, retaining tracks with unknown optional timing, safe audio links/pagination/envelopes, independently operable column-title scrolling, and provided publisher handles. All 114 scoped tests pass (99 new cases and 15 existing controls), strict scoped ESLint is warning-clean, and the final focused process log has no unexpected diagnostics. Frozen pre-change consumers/adapters fail 36 of 99 cases, with current pure utilities retained as explicit controls and no import/runtime failures. Podcast RSS persistence, all-Worlds author identity, and partial social-status hydration/visibility remain native assessment work, not closed by this frontend subset. Canonical BE/FE changelogs and FE source are updated; full release qualification and deployment remain incomplete.

- UF-AUDIO-DURATION-SHAPE-DISPLAY: Known media duration shapes normalize to bounded positive seconds and readable clocks; calendar durations and invalid metadata are not guessed into playback timing. 58 regression cases added. Scoped qualification passed: 58 tests; evidence: E:\codex-state\unfathomably-matrix-tiered-20261002\qualification-native-api-ui-059-result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-green-2026-10-04T09-34-26-641Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-lint-2026-10-04T09-35-05-119Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-baseline-2026-10-04T09-35-13-811Z\result.json.
- UF-OPTIONAL-AUDIO-METADATA-DISCOVERY: Usable audio entries survive missing or invalid optional duration instead of disappearing or being displayed as zero-length recordings. 10 regression cases added. Scoped qualification passed: 10 tests; evidence: E:\codex-state\unfathomably-matrix-tiered-20261002\qualification-native-api-ui-059-result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-green-2026-10-04T09-34-26-641Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-lint-2026-10-04T09-35-05-119Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-baseline-2026-10-04T09-35-13-811Z\result.json.
- UF-AUDIO-DISCOVERY-URL-OFFSET-VALIDATION: Audio discovery validates credential-free HTTPS source/media/publisher links, safe integer page offsets and object envelopes. 14 regression cases added. Scoped qualification passed: 14 tests; evidence: E:\codex-state\unfathomably-matrix-tiered-20261002\qualification-native-api-ui-059-result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-green-2026-10-04T09-34-26-641Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-lint-2026-10-04T09-35-05-119Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-baseline-2026-10-04T09-35-13-811Z\result.json.
- UF-COLUMN-HEADER-SCROLL-OWNERSHIP: A native heading button returns its own scrolling surface to the top without activating back/action controls or moving other columns. 14 regression cases added. Scoped qualification passed: 14 tests; evidence: E:\codex-state\unfathomably-matrix-tiered-20261002\qualification-native-api-ui-059-result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-green-2026-10-04T09-34-26-641Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-lint-2026-10-04T09-35-05-119Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-baseline-2026-10-04T09-35-13-811Z\result.json.
- UF-AUDIO-PUBLISHER-IDENTITY-ATTRIBUTION: Audio discovery shows the supplied publisher handle alongside a display name and does not fabricate one from the source host. 3 regression cases added. Scoped qualification passed: 3 tests; evidence: E:\codex-state\unfathomably-matrix-tiered-20261002\qualification-native-api-ui-059-result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-green-2026-10-04T09-34-26-641Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-lint-2026-10-04T09-35-05-119Z\result.json, E:\codex-state\unfathomably-matrix-tiered-20261002\fe-059-baseline-2026-10-04T09-35-13-811Z\result.json.

Canonical source and changelog hashes are recorded. 93 unique source findings are staged across 280 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Complete native podcast RSS parser/materialization/persistence comparison through FederatedTarget; the RSS ingest worker and FE adapters do not prove that incoming episode metadata is stored with correct units.
- Complete all-Worlds author and notification identity consumers and partial social-status selector/account/visibility readiness; the two related Stage 3 rows remain open.
- Qualify column scrolling in actual window/pane layouts, native keyboard activation and focus-ring visibility under truncated titles; inset focus outlines may be needed if the heading clips them.
- Build production FE CSS/assets and exercise the actual audio/video discovery and resolution workflows; numeric clock tests do not prove media playback or federation delivery.
- Preserve all earlier RequiredFollowups in source-change-receipt-native-api-ui-059.json, including HA in-flight account deletion/cache/FK, janitor races, media/index budgets, emoji consensus and pack replication.
- Finish retained comparisons and consolidated strict test/lint/build/dependency/vendor-security gates, including known Gun/Cowlib and braces/micromatch advisories, before any release claim.
- Build one immutable FE artifact, deploy backend/frontend B before A using HA skills, and run every accessible page for ten minutes while monitoring browser and backend logs without production social writes.

## Native API/UI pass: native-api-ui-060

Checkpoint UTC: 2026-10-04T10:31:18.927Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (368 assessment, 81 qualification).

Six native improvements staged from four retained peer comparisons and source-level investigation. Final focused scope: 79 passing tests (76 new cases, three legacy local-upload controls), warnings-as-errors backend compile, backend format check, zero-warning scoped FE lint, and six expected assertion failures on a seven-case frozen FE subset. Both canonical changelogs updated; exact formatter output returned to canonical BE. No production deployment or full release qualification is claimed.

- UF-LOCAL-UPLOAD-ATOMIC-PUBLICATION: Local uploads are staged and synced before atomic non-replacing publication; identical concurrent writers share the winner and conflicting/partial existing data is not accepted as success. 8 regression cases added. Scoped qualification passed: 47 tests; evidence: qualification-native-api-ui-060-result.json, be-060-proof/tests.log, be-060-proof/compile.log, be-060-proof/format-check.log, be-060-formatted-source-receipt.json, fe-060-green-2026-10-04T10-11-36-819Z/result.json, fe-060-lint-2026-10-04T10-09-48-412Z/result.json, fe-060-baseline-2026-10-04T10-18-49-178Z/result.json.
- UF-LOCAL-MEDIA-PATH-CONFINEMENT: Local media writes/deletes reject traversal, reserved staging names, malformed inputs and symlink descendants; filesystem failures return ordinary uploader errors. Trusted root ownership remains required. 36 regression cases added. Scoped qualification passed: 47 tests; evidence: qualification-native-api-ui-060-result.json, be-060-proof/tests.log, be-060-proof/compile.log, be-060-proof/format-check.log, be-060-formatted-source-receipt.json, fe-060-green-2026-10-04T10-11-36-819Z/result.json, fe-060-lint-2026-10-04T10-09-48-412Z/result.json, fe-060-baseline-2026-10-04T10-18-49-178Z/result.json.
- UF-STREAM-TOPIC-OWNERSHIP: Bound distinct subscriptions, reject invalid resolved topics, retain duplicate/unsubscribe semantics, own ping timer cleanup and return the allowlisted capacity error without silent topic eviction. 9 regression cases added. Scoped qualification passed: 13 tests; evidence: qualification-native-api-ui-060-result.json, be-060-proof/tests.log, be-060-proof/compile.log, be-060-proof/format-check.log, be-060-formatted-source-receipt.json, fe-060-green-2026-10-04T10-11-36-819Z/result.json, fe-060-lint-2026-10-04T10-09-48-412Z/result.json, fe-060-baseline-2026-10-04T10-18-49-178Z/result.json.
- UF-STREAM-CREDENTIAL-DIAGNOSTICS: Authentication diagnostics no longer inspect connection metadata; malformed/unsupported payload diagnostics retain cause/type/length without raw client contents or nested non-scalar event types. 4 regression cases added. Scoped qualification passed: 13 tests; evidence: qualification-native-api-ui-060-result.json, be-060-proof/tests.log, be-060-proof/compile.log, be-060-proof/format-check.log, be-060-formatted-source-receipt.json, fe-060-green-2026-10-04T10-11-36-819Z/result.json, fe-060-lint-2026-10-04T10-09-48-412Z/result.json, fe-060-baseline-2026-10-04T10-18-49-178Z/result.json.
- UF-ANIMATED-IMAGE-CANVAS-READINESS: Show an animated-image still frame only after drawing succeeds on its current canvas; preserve the image on failures, reset URLs, redraw cached images across autoplay changes and recognize queried/inline GIFs. 16 regression cases added. Scoped qualification passed: 19 tests; evidence: qualification-native-api-ui-060-result.json, be-060-proof/tests.log, be-060-proof/compile.log, be-060-proof/format-check.log, be-060-formatted-source-receipt.json, fe-060-green-2026-10-04T10-11-36-819Z/result.json, fe-060-lint-2026-10-04T10-09-48-412Z/result.json, fe-060-baseline-2026-10-04T10-18-49-178Z/result.json.
- UF-AVATAR-FALLBACK-ACCESSIBILITY: Failed-avatar placeholders retain the supplied accessible name and configured primary palette without inventing names for decorative avatars; new hydrated URLs remain renderable. 3 regression cases added. Scoped qualification passed: 19 tests; evidence: qualification-native-api-ui-060-result.json, be-060-proof/tests.log, be-060-proof/compile.log, be-060-proof/format-check.log, be-060-formatted-source-receipt.json, fe-060-green-2026-10-04T10-11-36-819Z/result.json, fe-060-lint-2026-10-04T10-09-48-412Z/result.json, fe-060-baseline-2026-10-04T10-18-49-178Z/result.json.

Canonical source and changelog hashes are recorded. 99 unique source findings are staged across 289 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Before rollout, exclude .unfathomably-upload-* staging files from public media serving and all HA/NAS replication paths. Add bounded crash-orphan staging cleanup that cannot delete an active upload or published referenced media; coordinate the existing .unfathomably-pack-* exclusion gate.
- Qualify local atomic publication against the real configured media roots, service ownership/umask, hard-link filesystem support, existing file conflicts, large-file I/O budgets, deletion/replication races and process/power-loss recovery. No automatic overwrite or repair of historical corrupt media was performed.
- Complete the retained Pixelfed avatar uploader selection/configuration and HA storage-policy comparison, and the Misskey profile refresh/dirty draft workflow; ordinary timeline streaming and driver tests do not close them.
- Exercise websocket capacity/unsubscribe/session expiry/termination over the real wire and registry, including HA fanout and abrupt process death. Keep new stream error codes allowlisted and preserve useful diagnostics without tokens or raw private client data.
- Qualify cached and queried GIFs, real canvas limits, autoplay/hover/touch, failed avatars and configured palette/computed contrast in the production build and browser; DOM drawing mocks do not prove image decoding or playback.
- Preserve all earlier RequiredFollowups from source-change-receipt-native-api-ui-059.json, including RSS podcast persistence, all-Worlds partial-status/identity readiness, HA account deletion/cache/FK races, janitor retention, media/index budgets, emoji consensus and pack recovery/replication.
- Finish remaining comparisons and consolidated strict test/lint/build/dependency/vendor-security gates, including Gun/Cowlib and braces/micromatch advisories, before any release claim.
- Build one immutable FE artifact, deploy qualified BE/FE to B before A with HA skills, verify exact source/artifact parity and run every accessible page for ten minutes with browser/backend log monitoring and no production social writes.

## Native API/UI pass: primary-recovery-061

Checkpoint UTC: 2026-10-04T11:05:22.335Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (368 assessment, 81 qualification).

Recovered nine exact primary captures from saved evidence; no semantic disposition, source finding, qualification or deployment claim changed.



Canonical source and changelog hashes are recorded. 99 unique source findings are staged across 289 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Recovered primary-path metadata is not a repeated semantic review or a disposition closure. Continue the 449 retained rows from the enriched routing checkpoint.

## Native API/UI pass: native-api-ui-061

Checkpoint UTC: 2026-10-04T11:20:33.239Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (367 assessment, 82 qualification).

One full native self-delete comparison produced two source repairs and 37 focused passing regressions. Strict lint is clean; frozen pre-edit consumers fail 28 cases and pass nine controls. Both changelogs updated, original deletion copy preserved, and nine saved primary paths recovered without repeated semantic review. Global qualification and deployment remain pending.

- UF-SELF-DELETE-CREDENTIAL-OWNERSHIP: Capture the confirmed account, credentials and request origin before request dispatch; reject unready or mismatched owners without a request and preserve exact passwords. Determine logout ownership after success subscribers run, remove only affected credentials and preserve other selected sessions, including cross-server ID reuse. 23 regression cases added. Scoped qualification passed: 23 tests; evidence: qualification-native-api-ui-061-result.json.
- UF-SELF-DELETE-FORM-LIFETIME: Identify the hydrated signed-in actor with its full handle; wait for a user credential, keep current-password autofill and existing copy. Reset password and pending state when the owner changes; prevent duplicate submits and ignore stale success/failure callbacks after switches or unmounts. 14 regression cases added. Scoped qualification passed: 14 tests; evidence: qualification-native-api-ui-061-result.json.

Canonical source and changelog hashes are recorded. 101 unique source findings are staged across 296 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify destructive account-settings behavior in the built browser without deleting production accounts. This focused suite uses mocked deletion requests and isolated account stores; it is not a production or HA deletion test.
- Audit shared logout-thunk asynchronous query/cache/Sentry cleanup and other auth-response lifetimes; the delete request/form and reducer ownership repair does not prove all cross-account request lifecycles.
- Nine restored primary-evidence paths are not newly repeated semantic reviews. Preserve those links and the 39 still-absent primary paths in the retained queue rather than restarting reviews.
- Keep all prior consolidated strict tests/lint/build, dependency/vendor-security, upload staging/replication/recovery, B-before-A deployment and every-page ten-minute browser/backend soak gates open.

## Native API/UI pass: native-api-ui-062

Checkpoint UTC: 2026-10-04T12:52:09.969Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (366 assessment, 83 qualification).

Qualified four native repairs with 83 new regressions, 91 total focused passing tests, clean strict FE lint and strict BE compile/format. Preserved the approved local-only actor lookup guard and proved 54 staff regressions against frozen owners. Notification backend comparisons remain open; no production operations.

- UF-STAFF-LIST-OWNER-SCOPE: Added real staff account search, context-preserving clear, actor/filter cache keys, readiness and automatic/manual query privilege gates. 16 regression cases added. Scoped qualification passed: 16 tests; evidence: qualification-native-api-ui-062-result.json, fe-062-tests-2026-10-04T12-42-26.876Z/results.json, fe-062-lint-2026-10-04T12-43-12.092Z/proof.json, fe-062-baseline-2026-10-04T12-47-11.232Z/results.json, be-062-proof/after-format.sha256.
- UF-STAFF-REPORT-ACK-OWNERSHIP: Report failures remain visible, stale account/token responses cannot populate the current queue, and only acknowledged individual mutations close rows; duplicate clicks and unmounted completions are fenced. 35 regression cases added. Scoped qualification passed: 35 tests; evidence: qualification-native-api-ui-062-result.json, fe-062-tests-2026-10-04T12-42-26.876Z/results.json, fe-062-lint-2026-10-04T12-43-12.092Z/proof.json, fe-062-baseline-2026-10-04T12-47-11.232Z/results.json, be-062-proof/after-format.sha256.
- UF-STAFF-REPORT-PLAINTEXT: Render staff evidence as literal text; add explicit backend plaintext without changing legacy sanitized HTML, preserving entities once and readable line boundaries. 25 regression cases added. Scoped qualification passed: 25 tests; evidence: qualification-native-api-ui-062-result.json, fe-062-tests-2026-10-04T12-42-26.876Z/results.json, fe-062-lint-2026-10-04T12-43-12.092Z/proof.json, fe-062-baseline-2026-10-04T12-47-11.232Z/results.json, be-062-proof/after-format.sha256.
- UF-AVATAR-EMPTY-SOURCE: Missing and whitespace-only avatar URLs reuse the configured accessible fallback rather than emitting an empty image/document request; hydrated or replaced URLs recover in place. 7 regression cases added. Scoped qualification passed: 7 tests; evidence: qualification-native-api-ui-062-result.json, fe-062-tests-2026-10-04T12-42-26.876Z/results.json, fe-062-lint-2026-10-04T12-43-12.092Z/proof.json, fe-062-baseline-2026-10-04T12-47-11.232Z/results.json, be-062-proof/after-format.sha256.

Canonical source and changelog hashes are recorded. 105 unique source findings are staged across 312 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify native staff search/reports in the built authenticated browser and the additive plaintext extension during mixed-version BE/FE rollout, without performing production moderation writes.
- Complete backend report notification audience/count/detail permission comparison. Frontend owner fencing is not server-side authorization proof and NodeBB-specific roles were intentionally not copied.
- The frozen baseline replaced seven staff owners, not Avatar or the newly introduced owner helper. The 54 failures establish staff defects, not a pre-repair avatar baseline.
- Keep prior global strict tests/build, dependency/vendor security, B-before-A deployment and every-page ten-minute browser/backend soak gates open.

## Native API/UI pass: native-api-ui-063

Checkpoint UTC: 2026-10-04T13:38:47.534Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (364 assessment, 85 qualification).

Implemented three native report-policy/state repairs with 34 new regressions and 118 focused passing tests. The corrected old-backend fixture proved seven failures, and old FE proved three stale-state failures. Strict FE lint and BE compile/format passed; two retained NodeBB rows advanced to release qualification. Canonical source/changelogs updated; no deployment or global completion claim.

- UF-REPORT-NOTIFICATION-POLICY-CONSISTENCY: Enforced current report privileges for retained notification lists/details/unread counts, direct creation and stream dispatch; checked both report API namespaces while preserving configured moderator/admin recipients and retained history. 19 regression cases added. Scoped qualification passed: 19 tests; evidence: qualification-native-api-ui-063-result.json, fe-063-tests-2026-10-04T13-32-01.003Z/results.json, fe-063-tests-2026-10-04T13-32-01.003Z/proof.json, fe-063-lint-2026-10-04T13-33-51.841Z/proof.json, fe-063-refresh-baseline.json, be-063-proof/tests.log, be-063-proof/compile.log, be-063-proof/strict-format.log, be-063-proof/after-format.sha256, be-063-corrected-baseline-tests.log.
- UF-STAFF-RUNTIME-POLICY-LOCAL-BOUNDARY: Shared safe runtime role-policy membership between SQL recipient selection and HTTP checks, retained the actual local/remote account boundary, and restricted local activity tracking to active local accounts. 11 regression cases added. Scoped qualification passed: 11 tests; evidence: qualification-native-api-ui-063-result.json, fe-063-tests-2026-10-04T13-32-01.003Z/results.json, fe-063-tests-2026-10-04T13-32-01.003Z/proof.json, fe-063-lint-2026-10-04T13-33-51.841Z/proof.json, fe-063-refresh-baseline.json, be-063-proof/tests.log, be-063-proof/compile.log, be-063-proof/strict-format.log, be-063-proof/after-format.sha256, be-063-corrected-baseline-tests.log.
- UF-REPORT-REFRESH-OPEN-INDEX: Fresh resolved reports remove stale open-report index entries while preserving partial-page peers and reopening support. 4 regression cases added. Scoped qualification passed: 4 tests; evidence: qualification-native-api-ui-063-result.json, fe-063-tests-2026-10-04T13-32-01.003Z/results.json, fe-063-tests-2026-10-04T13-32-01.003Z/proof.json, fe-063-lint-2026-10-04T13-33-51.841Z/proof.json, fe-063-refresh-baseline.json, be-063-proof/tests.log, be-063-proof/compile.log, be-063-proof/strict-format.log, be-063-proof/after-format.sha256, be-063-corrected-baseline-tests.log.

Canonical source and changelog hashes are recorded. 108 unique source findings are staged across 319 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify report-role changes at queued push execution and websocket consumers on both HA nodes; the tested Notification.stream boundary alone is not proof of already-enqueued delivery cancellation.
- Qualify refreshed and remotely resolved staff reports in the built authenticated browser, retaining existing failed-operation visibility and owner fences without production moderation writes.

## Native API/UI pass: native-api-ui-064

Checkpoint UTC: 2026-10-04T13:58:58.589Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (364 assessment, 85 qualification).

Completed the delayed-consumer follow-up with two native repairs, 16 new regressions and 55 backend tests passing. Old consumers reproduced eleven failures; authorized controls passed before and after repair. Strict BE compile/format passed; qualified FE source remains unchanged from checkpoint 063. Canonical BE changelog updated; no production writes, deployment, or global completion claim.

- UF-NOTIFICATION-LIVE-CONSUMER-OWNERSHIP: Added authoritative active local-recipient and report-role checks to clustered notification dispatch and final viewer filtering, preserving authorized notifications while preventing stale staff flags or account-switch ownership from authorizing mailbox delivery. 8 regression cases added. Scoped qualification passed: 8 tests; evidence: qualification-native-api-ui-064-result.json, be-064-proof/tests.log, be-064-proof/compile.log, be-064-proof/strict-format.log, be-064-proof/after-format.sha256, be-064-baseline-tests.log, be-064-collector.txt, qualification-native-api-ui-063-result.json.
- UF-PUSH-LIVE-RECIPIENT-CONSUMPTION: Checked current recipient eligibility at subscription enqueue and actual push send, cancelling deactivated/remote recipients and report-typed compatibility rows with revoked privileges; removed the redundant worker user preload without changing alert types or delivery expiry/deduplication. 8 regression cases added. Scoped qualification passed: 8 tests; evidence: qualification-native-api-ui-064-result.json, be-064-proof/tests.log, be-064-proof/compile.log, be-064-proof/strict-format.log, be-064-proof/after-format.sha256, be-064-baseline-tests.log, be-064-collector.txt, qualification-native-api-ui-063-result.json.

Canonical source and changelog hashes are recorded. 110 unique source findings are staged across 322 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Delayed push and notification-render role/account checks are now fixture-qualified; still exercise both live HA nodes and real authenticated websocket consumers in the consolidated release/browser gate without production content writes.

## Native API/UI pass: native-api-ui-065

Checkpoint UTC: 2026-10-04T14:44:29.518Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (362 assessment, 87 qualification).

Compared two full retained primary patches and implemented four native source improvements in canonical FE. Corrected baseline reproduced 25 failing cases; 110 focused tests now pass with empty stderr and strict lint exits zero at max-warnings zero. Added 89 regressions, retained 21 controls, updated FE changelog, and carried forward unchanged qualified BE evidence. No production writes, deployment, or global completion claim.

- UF-SOURCE-ITEM-MEDIA-SHAPE: Selected source preview and dock players from each explicit MIME or ActivityPub object type before legacy family fallback, preserved valid covers and supplied video frames, and stopped loading playable media as its own image. 16 regression cases added. Scoped qualification passed: 16 tests; evidence: qualification-native-api-ui-065-result.json, fe-065-tests-1791124879555/proof.json, fe-065-tests-1791124879555/results.json, fe-065-tests-1791124879555/stdout.log, fe-065-tests-1791124879555/stderr.log, fe-065-lint-1791124906666/proof.json, fe-065-lint-1791124906666/stdout.log, fe-065-lint-1791124906666/stderr.log, fe-065-corrected-baseline.json, native-api-ui-065-application-input.json.
- UF-SOURCE-CARD-BROWSER-ACTION-BOUNDARY: Rejected unsafe or credential-bearing preview/navigation URLs and inherited remote primary-action names, preserving safe relative media paths and plain title fallback without changing federation object identity. 18 regression cases added. Scoped qualification passed: 18 tests; evidence: qualification-native-api-ui-065-result.json, fe-065-tests-1791124879555/proof.json, fe-065-tests-1791124879555/results.json, fe-065-tests-1791124879555/stdout.log, fe-065-tests-1791124879555/stderr.log, fe-065-lint-1791124906666/proof.json, fe-065-lint-1791124906666/stdout.log, fe-065-lint-1791124906666/stderr.log, fe-065-corrected-baseline.json, native-api-ui-065-application-input.json.
- UF-CATALOGUE-PREVIEW-METADATA-THEME: Kept valid zero ratings, omitted missing/malformed scores, rendered supplied book/culture rating scale and count consistently, and used flat configured-theme cards with bounded long titles and proper covers instead of tinted shadow cards. 28 regression cases added. Scoped qualification passed: 28 tests; evidence: qualification-native-api-ui-065-result.json, fe-065-tests-1791124879555/proof.json, fe-065-tests-1791124879555/results.json, fe-065-tests-1791124879555/stdout.log, fe-065-tests-1791124879555/stderr.log, fe-065-lint-1791124906666/proof.json, fe-065-lint-1791124906666/stdout.log, fe-065-lint-1791124906666/stderr.log, fe-065-corrected-baseline.json, native-api-ui-065-application-input.json.
- UF-ATTACHMENT-GALLERY-BOUNDED-ASPECTS: Validated restored attachment dimensions before gallery arithmetic, limited metadata inspection to the visible four slots, and preserved original mixed photo/video/audio attachment order and full-album open indices. 27 regression cases added. Scoped qualification passed: 27 tests; evidence: qualification-native-api-ui-065-result.json, fe-065-tests-1791124879555/proof.json, fe-065-tests-1791124879555/results.json, fe-065-tests-1791124879555/stdout.log, fe-065-tests-1791124879555/stderr.log, fe-065-lint-1791124906666/proof.json, fe-065-lint-1791124906666/stdout.log, fe-065-lint-1791124906666/stderr.log, fe-065-corrected-baseline.json, native-api-ui-065-application-input.json.

Canonical source and changelog hashes are recorded. 114 unique source findings are staged across 334 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify source-only native catalogue previews and real mixed album playback/frame overlays on both HA nodes and the full browser/device soak. DOM fixtures are not proof of decoded media, theme rendering, codecs, or remote wire behavior.
- Checkpoint 065 corrects four source improvements with 89 new regressions and 21 retained controls. Global BE/FE suites, dependency/vendor security repairs, one immutable FE build and B-to-A deployment remain outstanding; prior account deletion and report repairs are not redeclared deployed.

## Native API/UI pass: native-api-ui-066

Checkpoint UTC: 2026-10-04T16:52:28.224Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (362 assessment, 87 qualification).

Recovered prior BookWyrm workflow review evidence instead of repeating primary patch reads. Implemented three native backend improvements and 32 new regressions in canonical BE, with 159 distinct passing tests including 127 existing controls. The notification suite initially excluded its existing erratic Move case; explicitly included and passed that case separately against the same formatted source. Strict compile and formatting passed without compiler warnings, private PostgreSQL shutdown is proven, nine formatter owners were guarded and copied back, and the BE changelog is updated. Retained earlier failed-run evidence and corrected launcher ownership, Phoenix reserved-attribute and reporter parsing mistakes. No production social writes or deployment; FE catalogue forms and peer-wire work are explicitly unfinished, both BookWyrm rows remain assessment-open, and no global completion is claimed. The recorder rejected legacy null primary-patch paths before checkpoint publication. Deferred both attempted commit decisions, preserved that failed input, and recorded source implementation without manufacturing primary evidence or advancing those commit dispositions.

- UF-BOOK-CATALOGUE-AUTHORING: Added native bibliographic Author, Work and Edition resource authoring, typed cache-only parent and author validation, distinct metadata boundaries, active-local creator checks, same-type owner edits and a controller resource envelope instead of invented statuses. 23 regression cases added. Scoped qualification passed: 23 tests; evidence: qualification-native-api-ui-066-final-result.json, qualification-native-api-ui-066-result.json, be-066e-proof/tests.log, be-066e-proof/compile.log, be-066e-proof/strict-format.log, be-066e-proof/exit-code.txt, be-066e-proof/be-066e-public-evidence.log, be-066-move-proof/tests.log, be-066-move-proof/input-hashes.log, be-066-move-proof/exit-code.txt, be-066-move-proof/be-066-move-public-evidence.log, native-api-ui-066-format-copyback.json, native-api-ui-066-application-input.json, native-api-ui-066c-repair-input.json, native-api-ui-066d-repair-input.json, native-api-ui-066e-repair-input.json.
- UF-BOOK-CATALOGUE-QUIET-MAINTENANCE: Kept catalogue maintenance out of ordinary public, local and home timelines and status streams, and prevented catalogue Create/Update mention notifications at the shared persistence path without disabling normal post notifications or other native entries. 5 regression cases added. Scoped qualification passed: 5 tests; evidence: qualification-native-api-ui-066-final-result.json, qualification-native-api-ui-066-result.json, be-066e-proof/tests.log, be-066e-proof/compile.log, be-066e-proof/strict-format.log, be-066e-proof/exit-code.txt, be-066e-proof/be-066e-public-evidence.log, be-066-move-proof/tests.log, be-066-move-proof/input-hashes.log, be-066-move-proof/exit-code.txt, be-066-move-proof/be-066-move-public-evidence.log, native-api-ui-066-format-copyback.json, native-api-ui-066-application-input.json, native-api-ui-066c-repair-input.json, native-api-ui-066d-repair-input.json, native-api-ui-066e-repair-input.json.
- UF-BOOK-CATALOGUE-COVER-CONTRACT: Preserved validated image MIME in catalogue covers, rejected selected missing or unowned uploads rather than silently dropping them, and preserved existing cover/image data during catalogue text edits. 4 regression cases added. Scoped qualification passed: 4 tests; evidence: qualification-native-api-ui-066-final-result.json, qualification-native-api-ui-066-result.json, be-066e-proof/tests.log, be-066e-proof/compile.log, be-066e-proof/strict-format.log, be-066e-proof/exit-code.txt, be-066e-proof/be-066e-public-evidence.log, be-066-move-proof/tests.log, be-066-move-proof/input-hashes.log, be-066-move-proof/exit-code.txt, be-066-move-proof/be-066-move-public-evidence.log, native-api-ui-066-format-copyback.json, native-api-ui-066-application-input.json, native-api-ui-066c-repair-input.json, native-api-ui-066d-repair-input.json, native-api-ui-066e-repair-input.json.

Canonical source and changelog hashes are recorded. 117 unique source findings are staged across 342 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Implement the dedicated FE catalogue creation/editing workflow; there is currently no completed Author/Work/Edition editor. Gate it on reading-discovery capabilities and retain ordinary review/comment/quotation compatibility with older backends.
- Provide bounded cached catalogue discovery, human-friendly typed author/work selection, owned-record listing, linked edition discovery and editor hydration rather than requiring users to paste protocol URIs.
- Qualify real uploads, cover display, privacy messaging, unchanged-cover edits, conflict handling and catalogue workflows in the configured theme with keyboard/mobile browser coverage.
- Prove outbound and inbound BookWyrm resource import, edits, relationships, shelfing and quiet maintenance on an isolated peer lane; no actual peer-wire compatibility claim is made by the model tests.
- Qualify catalogue quietness across the actual built FE, websocket sessions, protocol bridges and both HA nodes; the private controller and direct notification-worker checks are not a production browser soak.
- The legacy Move notification test remains tagged erratic. It passed when explicitly included in this private run; this is not proof that its historical flakiness has been repaired.
- Complete inherited full BE/FE tests, strict lint, dependency/vendor security gates, immutable FE build, B-to-A deployment and every-page ten-minute browser/backend soak before calling the overall goal complete.
- Recover and review retained full primary patches for the two BookWyrm workflow rows before updating their formal commit dispositions. Review notes and current API contract evidence are not full patch proof; their existing dispositions remain unchanged.

## Native API/UI pass: native-api-ui-067

Checkpoint UTC: 2026-10-04T18:08:15.808Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (362 assessment, 87 qualification).

Recovered complete official BookWyrm primary evidence and implemented a real quiet catalogue workflow. 47 BE and 46 FE tests passed with strict compile/format/lint. Two assessment rows advance to wire/global qualification, not closure. Production unchanged.

- UF-BOOK-CATALOGUE-LOCAL-DISCOVERY: Bounded private-safe cached author/work/edition discovery, shared Create identity ownership, current active-account guards and media-proxied covers. 15 regression cases added. Scoped qualification passed: 47 tests; evidence: qualification-native-api-ui-067-result.json, native-api-ui-067-format-copyback.json.
- UF-BOOK-CATALOGUE-WORKSPACE: Capability-gated, quiet author/book/edition editor and discovery workspace with typed references, owned cover uploads and account/context-safe drafts. 27 regression cases added. Scoped qualification passed: 46 tests; evidence: qualification-native-api-ui-067-result.json, native-api-ui-067-format-copyback.json.

Canonical source and changelog hashes are recorded. 119 unique source findings are staged across 355 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify catalogue author/work/edition Create/Update on stock BookWyrm wire, including covers and quiet bridge behavior.
- Complete work-to-edition reverse relationships, multi-author editing and catalogue/shelf participation links before claiming full BookWyrm parity.
- Provide scoped catalogue streaming/invalidation without reintroducing ordinary timeline or notification churn.
- Run consolidated global BE/FE tests, strict lint/build/security gates, HA B-to-A deployment and every-page ten-minute soak; 067 is not deployed.

## Native API/UI pass: native-api-ui-067b

Checkpoint UTC: 2026-10-04T18:11:56.714Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 963 closed and 449 open (360 assessment, 89 qualification).

Scheduling correction only: move the two staged BookWyrm adaptations to stage 5. Preserve all 067 source/proof and primary evidence without redoing review or claiming closure/deployment.



Canonical source and changelog hashes are recorded. 119 unique source findings are staged across 355 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- 067b only repairs scheduling. The 067 source batch has 47 BE plus 46 FE passing focused tests, 42 new regressions and 51 controls, with strict compile/format/lint; no new review or tests were counted in 067b.
- Use current User.is_active and the shared associated_object_id SQL identity; the obsolete user flag and string-only Create lookup were caught and repaired in isolated QA before deployment.
- No process remains running: private QA PostgreSQL stopped and final FE qualification exited 0. Live HA remains uf-peer-media-20261002 until consolidated release gates pass.

## Native API/UI pass: native-api-ui-068

Checkpoint UTC: 2026-10-04T18:47:39.562Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 964 closed and 448 open (359 assessment, 89 qualification).

Recovered two missing Gancio primary captures and one exact-key constituent; consolidated the aggregate merge without closing its retained candidates. Fixed a real legacy actor-path discovery defect, proved five red regressions and 74 green/control tests, strict compile/format passed. Canonical BE and changelog updated; FE unchanged, no HA deployment, private PostgreSQL stopped and full goal remains active.

- UF-SIGNATURE-KEY-URL-FINAL-SUFFIX: Normalize legacy publickey/main-key endpoints by removing exactly one final suffix, preserving earlier actor path components and query identity; retain ordinary endpoint and fragment compatibility. 7 regression cases added. Scoped qualification passed: 74 tests; evidence: qualification-native-api-ui-068-result.json, be-068-proof/red-baseline.log, be-068-proof/tests.log, be-068-proof/compile.log, be-068-proof/format.log, native-api-ui-068-format-copyback.json.

Canonical source and changelog hashes are recorded. 120 unique source findings are staged across 358 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Complete named HTTP key-ID selection and historical/shared-key rotation comparison; checkpoint 068 qualifies only endpoint-path preservation.
- Recovered Gancio dependency evidence still needs complete applicability/security qualification; installed package versions are not a global release proof.

## Native API/UI pass: native-api-ui-069

Checkpoint UTC: 2026-10-04T19:46:38.671Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 964 closed and 448 open (357 assessment, 91 qualification).

Implemented two native Gancio-derived improvements with 41 new regressions and 89 focused/control passes. Strict BE compile/format and FE owner lint passed. Preserved verified virtual operator administrators while rejecting stale grants; FE feedback handles malformed and bounded responses. Canonical BE/FE and changelogs updated, private PostgreSQL stopped, no production writes or HA deployment, full goal active.

- UF-AUTHENTICATION-CACHED-ACCOUNT-AUTHORITY: Use persisted account status, password hash and roles for native HTTP authentication instead of stale HA cache authority; preserve only an explicitly verified and identity-bound operator-secret virtual administrator. 19 regression cases added. Scoped qualification passed: 51 tests; evidence: qualification-native-api-ui-069-result.json, be-069-proof/red-baseline.log, be-069-proof/tests.log, be-069-proof/compile.log, be-069-proof/format.log, native-api-ui-069-format-copyback.json.
- UF-API-ERROR-FEEDBACK-BOUNDED-PARSING: Show useful safe API error text across Response, parsed client and plain-error forms; avoid blank-field masking and bound error decoding without consuming the caller response. 22 regression cases added. Scoped qualification passed: 38 tests; evidence: qualification-native-api-ui-069-result.json, fe-069-proof/tests.log, fe-069-proof/lint.log, fe-069-proof/qualified-owner-sha256.json.

Canonical source and changelog hashes are recorded. 122 unique source findings are staged across 367 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Gancio geocoding-test isolation d201a05 and event HTML negotiation 97060e7 remain assessment-open; their recovered primary evidence does not close native comparisons.
- Qualify authenticated HTTP/WebSocket behavior, PostgreSQL failure handling and HA freshness globally; scoped 069 does not prove every authentication path.
- Correct checkpoint 068 finding UF-SIGNATURE-KEY-URL-FINAL-SUFFIX source inventory: two paths were incorrectly stored as one space-joined string. This is an evidence inventory correction, not a new source repair.

## Native API/UI pass: native-api-ui-070

Checkpoint UTC: 2026-10-04T22:14:15.320Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 964 closed and 448 open (355 assessment, 93 qualification).

Implemented four native event/location improvements with 40 new regressions and 75 unique scoped passes. Strict BE compile/format and FE owner lint passed; exact final geospatial/FE rechecks passed without double-counting. Canonical BE/FE and changelogs updated; normal Vite-config startup remains open, private PostgreSQL stopped, no production writes or HA deployment, full goal active.

- UF-GEOSPATIAL-PROVIDER-WIRE-PRIVACY: Encode provider query values, preserve OSM namespaces and valid feature data, and replace raw provider URL logs with centralized safe diagnostics without changing legacy list-returning defaults. 12 regression cases added. Scoped qualification passed: 12 tests; evidence: qualification-native-api-ui-070-result.json, source-phase-native-070-provenance.json, be-070c-proof/tests.log, be-070c-proof/compile.log, be-070c-proof/format.log, be-070c-proof/vendor-compile.log, be-070c-proof/exit-code.txt, be-070c-proof/private-postgres-stopped.txt, be-070d-proof/tests.log, be-070d-proof/red-baseline.log, be-070d-proof/red-baseline-exit.txt, be-070d-proof/compile.log, be-070d-proof/format.log, be-070d-proof/exit-code.txt, be-070d-proof/private-postgres-stopped.txt, fe-070c-proof/tests.log, fe-070c-proof/tests-after-lint.log, fe-070c-proof/tests-after-lint-exit.txt, fe-070c-proof/lint.log, fe-070c-proof/lint-exit.txt, fe-070c-proof/qualified-owner-sha256.json, native-api-ui-070-format-copyback.json, native-api-ui-070d-format-copyback.json, vitest-private-070.mjs.
- UF-EVENT-SELECTED-VENUE-ERROR-BOUNDARY: Distinguish invalid inputs, unavailable geocoding and missing selected venues; failed lookups must not silently create locationless events or mutate existing events. 12 regression cases added. Scoped qualification passed: 39 tests; evidence: qualification-native-api-ui-070-result.json, source-phase-native-070-provenance.json, be-070c-proof/tests.log, be-070c-proof/compile.log, be-070c-proof/format.log, be-070c-proof/vendor-compile.log, be-070c-proof/exit-code.txt, be-070c-proof/private-postgres-stopped.txt, be-070d-proof/tests.log, be-070d-proof/red-baseline.log, be-070d-proof/red-baseline-exit.txt, be-070d-proof/compile.log, be-070d-proof/format.log, be-070d-proof/exit-code.txt, be-070d-proof/private-postgres-stopped.txt, fe-070c-proof/tests.log, fe-070c-proof/tests-after-lint.log, fe-070c-proof/tests-after-lint-exit.txt, fe-070c-proof/lint.log, fe-070c-proof/lint-exit.txt, fe-070c-proof/qualified-owner-sha256.json, native-api-ui-070-format-copyback.json, native-api-ui-070d-format-copyback.json, vitest-private-070.mjs.
- UF-EVENT-NATIVE-HTML-NEGOTIATION: Route local public event browser requests to the native event interface for compatible primary frontends while preserving ActivityPub JSON, private-object rejection and legacy routing. 6 regression cases added. Scoped qualification passed: 6 tests; evidence: qualification-native-api-ui-070-result.json, source-phase-native-070-provenance.json, be-070c-proof/tests.log, be-070c-proof/compile.log, be-070c-proof/format.log, be-070c-proof/vendor-compile.log, be-070c-proof/exit-code.txt, be-070c-proof/private-postgres-stopped.txt, be-070d-proof/tests.log, be-070d-proof/red-baseline.log, be-070d-proof/red-baseline-exit.txt, be-070d-proof/compile.log, be-070d-proof/format.log, be-070d-proof/exit-code.txt, be-070d-proof/private-postgres-stopped.txt, fe-070c-proof/tests.log, fe-070c-proof/tests-after-lint.log, fe-070c-proof/tests-after-lint-exit.txt, fe-070c-proof/lint.log, fe-070c-proof/lint-exit.txt, fe-070c-proof/qualified-owner-sha256.json, native-api-ui-070-format-copyback.json, native-api-ui-070d-format-copyback.json, vitest-private-070.mjs.
- UF-EVENT-PARTICIPANT-PAGINATION-STATE: Use independent attendee and pending-approval cursors/loading state; suppress overlap, release failures for retry and merge pages without duplicate participants. 10 regression cases added. Scoped qualification passed: 10 tests; evidence: qualification-native-api-ui-070-result.json, source-phase-native-070-provenance.json, be-070c-proof/tests.log, be-070c-proof/compile.log, be-070c-proof/format.log, be-070c-proof/vendor-compile.log, be-070c-proof/exit-code.txt, be-070c-proof/private-postgres-stopped.txt, be-070d-proof/tests.log, be-070d-proof/red-baseline.log, be-070d-proof/red-baseline-exit.txt, be-070d-proof/compile.log, be-070d-proof/format.log, be-070d-proof/exit-code.txt, be-070d-proof/private-postgres-stopped.txt, fe-070c-proof/tests.log, fe-070c-proof/tests-after-lint.log, fe-070c-proof/tests-after-lint-exit.txt, fe-070c-proof/lint.log, fe-070c-proof/lint-exit.txt, fe-070c-proof/qualified-owner-sha256.json, native-api-ui-070-format-copyback.json, native-api-ui-070d-format-copyback.json, vitest-private-070.mjs.

Canonical source and changelog hashes are recorded. 126 unique source findings are staged across 390 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Normal production-Vite-config Vitest worker startup timed out twice before tests. Private same-jsdom/setup/alias qualification is scoped only, not a fix for the global runner or a substitute for consolidated FE suite/build/browser qualification.
- Align the geospatial optional error-return typespec/callback contract before consolidated type qualification; other providers received logging-only changes and their query/error contracts are not qualified by the Nominatim tests.
- Keep Funkwhale 38d3679aefe45efb68adf97831fb0ea3d1675663 assessment-open: primary patch recovery remains incomplete; eight S3 controls do not qualify that comparison.
- Retain consolidated BE/FE suites, strict Credo/lint/type/dependency/vendor/security gates, immutable FE build, B-then-A deployment parity, and every-page ten-minute browser/backend soak. No staged source is claimed deployed.
- Before-image provenance for five BE runtime owners and two FE owners is recovered or reconstructed, not independently captured canonical pre-edit hashes; preserve source-phase-native-070-provenance.json.

## Native API/UI pass: native-api-ui-071

Checkpoint UTC: 2026-10-04T22:39:26.919Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 964 closed and 448 open (355 assessment, 93 qualification).

Qualified the normal FE unit/dev/build context boundary with10 new cases,10 pagination controls,three real config-factory checks and strict zero-warning owner lint. Preserved production artifact settings and unit security/application transforms without increasing timeouts or suppressing errors.85 unique cases across070/071; no new primary reads, no full-suite/build/deployment/soak claim; goal active.

- UF-FE-UNIT-ARTIFACT-CONFIGURATION-BOUNDARY: Lazily initialize PWA, copied-asset and report tooling outside the explicit Vitest server; retain application/CSP transforms in tests and artifact generation for ordinary dev and every build, including inherited test flags. 10 regression cases added. Scoped qualification passed: 20 tests; evidence: qualification-native-api-ui-071-result.json, fe-normal-startup-071-proof/result.json, fe-normal-startup-071-proof/tests.log, fe-normal-startup-071-proof/tests.stderr.log, fe-context-071-proof/lint-apply.log, fe-context-071-proof/lint-apply-exit.txt, fe-context-071-proof/lint.log, fe-context-071-proof/lint-exit.txt, fe-context-071-proof/tests.log, fe-context-071-proof/tests-exit.txt, fe-context-071-proof/config-contexts.json, fe-context-071-proof/config-contexts.log, fe-context-071-proof/config-contexts-exit.txt, fe-context-071-proof/qualified-owner-sha256.json.

Canonical source and changelog hashes are recorded. 127 unique source findings are staged across 392 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Focused normal-config startup and unit/dev/build plugin boundaries pass, but prior worker-start timeouts were not completely root-caused; qualify consolidated/cold/parallel execution and the immutable production build before release.
- Retain all prior BE/FE dependency/vendor/security, native-comparison, HA B-then-A parity and every-page browser/backend soak requirements. No accumulated source is claimed deployed.

## Native API/UI pass: native-api-ui-072

Checkpoint UTC: 2026-10-04T23:39:54.712Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 964 closed and 448 open (355 assessment, 93 qualification).

Three native Sharkey-inspired FE lifecycle/layout repairs are canonical with both changelogs and BE audit notes.48 unique scoped cases pass (44 new),strict owner lint passes,30 of the same48 cases fail frozen original runtime owners. Preserved initial 46/48 timer-fixture failure and startup-only CJS negative harness failure; neither is silently converted into behavior proof. One comparison records partial native progress and retains affix assessment-open; no duplicate primary count, no full-release/deployment/soak claim; goal active.

- UF-FE-ELEMENT-GEOMETRY-LIFECYCLE: Allocate observers after attachment; element-owned rects reject stale/foreign/invalid measurements, deduplicate unchanged sizes and provide a cleaned non-polling fallback. 10 regression cases added. Scoped qualification passed: 13 tests; evidence: qualification-native-api-ui-072-result.json, native-ui-072-native-assessment.json, fe-native-ui-072-proof/result.json, fe-native-ui-072-proof/qualified-owner-sha256.json, fe-native-ui-072-proof/lint-exit.txt, fe-native-ui-072-proof/lint-followup-exit.txt, fe-native-ui-072-proof/tests.json, fe-native-ui-072-proof/tests-followup.json, fe-native-ui-072-proof/frozen-baseline-2.json.
- UF-FE-TEXTAREA-CONTROLLED-AUTOGROW: Shared editors honor prefilled/controlled content and wrapping changes with measured line height/padding, bounded rows and row-driven height while preserving static styling and ref/scroll behavior. 20 regression cases added. Scoped qualification passed: 20 tests; evidence: qualification-native-api-ui-072-result.json, native-ui-072-native-assessment.json, fe-native-ui-072-proof/result.json, fe-native-ui-072-proof/qualified-owner-sha256.json, fe-native-ui-072-proof/lint-exit.txt, fe-native-ui-072-proof/lint-followup-exit.txt, fe-native-ui-072-proof/tests.json, fe-native-ui-072-proof/tests-followup.json, fe-native-ui-072-proof/frozen-baseline-2.json.
- UF-FE-COMMITTED-RELATIVE-TIMESTAMP-LIFECYCLE: Timestamp timers use committed data, cancel queued/stale work, pause hidden pages and update all presentation props; invalid dates have explicit localized output without hot timers or invalid Intl/metadata calls. 14 regression cases added. Scoped qualification passed: 15 tests; evidence: qualification-native-api-ui-072-result.json, native-ui-072-native-assessment.json, fe-native-ui-072-proof/result.json, fe-native-ui-072-proof/qualified-owner-sha256.json, fe-native-ui-072-proof/lint-exit.txt, fe-native-ui-072-proof/lint-followup-exit.txt, fe-native-ui-072-proof/tests.json, fe-native-ui-072-proof/tests-followup.json, fe-native-ui-072-proof/frozen-baseline-2.json.

Canonical source and changelog hashes are recorded. 130 unique source findings are staged across 400 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Keep the Sharkey input/select affix comparison open; the three native adaptations and scoped clock/geometry/editor evidence do not prove literal affix ownership coverage.
- Retain consolidated suites/build/dependency/vendor/security, HA B-before-A parity and every-page ten-minute browser/backend soak gates. No accumulated batch is claimed deployed.

## Native API/UI pass: native-api-ui-073

Checkpoint UTC: 2026-10-05T00:24:15.334Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 964 closed and 448 open (353 assessment, 95 qualification).

Added canonical bounded/read-only book-library metadata diagnostics and operator task with docs and both changelogs.38 distinct scoped cases pass (33 new);warning-as-error compile,format and all70 canonical Credo checks across four owners pass. Initial full-tree lint failure preserved; five new owner findings corrected without disabling checks. Two native BookWyrm comparisons move from assessment to release qualification; no duplicate primary count,no full-release/deployment/soak claim; goal active.

- UF-BE-NATIVE-BOOK-LIBRARY-QUALITY: Bounded/resumable read-only native library diagnostics identify malformed ISBN fields and same-reader duplicate candidates, with identity-only output and no hydration, merges, shelf writes, posts or notifications. 33 regression cases added. Scoped qualification passed: 38 tests; evidence: qualification-native-api-ui-073-result.json, native-ui-073-native-assessment.json, be-native-073b-proof/qualified-sha256.txt, be-native-073b-proof/tests.log, be-native-073b-proof/owner-lint.log, be-native-073b-proof/compile.log, be-native-073b-proof/format-check.log.

Canonical source and changelog hashes are recorded. 131 unique source findings are staged across 405 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:


## Native API/UI pass: native-api-ui-074

Checkpoint UTC: 2026-10-05T01:42:22.426Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 964 closed and 448 open (352 assessment, 96 qualification).

Canonical bounded remote-fetch recovery and safer quote queue diagnostics implemented. 59 distinct focused tests pass (41 new), warning-as-error compile/format pass,13 inherited owner Credo findings/zero new remain visible. Production-mode uniqueness with independent SQL connections passes two24-call bursts and nested single-target control. Legacy atom-key contract defect and initial qualification-harness mistakes corrected; failed raw evidence retained. Two previously reviewed snac primaries recovered,not counted twice; storage/signer comparisons remain open. Full qualification/HA deployment/soak pending; goal active.

- UF-BE-NATIVE-REMOTE-FETCH-RECOVERY: Restore explicit remote-fetch recovery after terminal history cooldown while retaining indefinite pending uniqueness, mode separation, delays/retries, existing atom-key calls, history and security fetchers. 40 regression cases added. Scoped qualification passed: 59 tests; evidence: qualification-native-api-ui-074-result.json, native-ui-074-native-assessment.json, be-native-074-final-proof/unfathomably-native-074c-result/tests.log, be-native-074-final-proof/unfathomably-native-074c-result/compile.log, native-074-lint-differential.json, be-native-074-final-proof/unfathomably-native-074-stressc-result/stress.log.
- UF-BE-NATIVE-QUOTE-QUEUE-DIAGNOSTICS: Identify newly queued quote hydration by job ID rather than target URL, avoid duplicate diagnostic chatter and retain static warnings on enqueue failures. 1 regression cases added. Scoped qualification passed: 59 tests; evidence: qualification-native-api-ui-074-result.json, native-ui-074-native-assessment.json, be-native-074-final-proof/unfathomably-native-074c-result/tests.log, be-native-074-final-proof/unfathomably-native-074c-result/compile.log, native-074-lint-differential.json, be-native-074-final-proof/unfathomably-native-074-stressc-result/stress.log.

Canonical source and changelog hashes are recorded. 133 unique source findings are staged across 416 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Before release, stress and resolve multi-target/cross-node transaction ordering for fetch scheduling; same-target bursts and a nested single-target control are not proof of arbitrary nested batch safety.
- Preserve all13 inherited owner lint findings for consolidated strict qualification; no checks were disabled.
- Complete native stored-thread visibility and resolved-signer controls before closing the two recovered snac comparisons.

## Native API/UI pass: native-api-ui-075

Checkpoint UTC: 2026-10-05T03:14:33.864Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 964 closed and 448 open (351 assessment, 97 qualification).

Confirmed an undeployed per-target scheduler deadlock with opposing parent transactions. Added ordered atomic batches and durable after-commit plans for nested quote/reply/pin/outbox work, including rollback, retry and stored-job checks. 153 focused tests plus seven existing account-Delete regressions pass; 34 new cases. Original opposing transactions now both commit; four plans coalesce into two actual jobs and replay safely. Two independent BEAM processes share three pending jobs while retaining terminal history. Format and warnings-as-errors compile pass; 44 inherited owner lint findings remain, with zero new. Stored-thread visibility comparison advances on four explicit controls; no newly read primary patch or deployment claimed. Canonical BE and both changelogs updated; goal and full release gates remain active.

- UF-BE-NATIVE-TRANSACTIONAL-FETCH-HANDOFF: Repair the newly reproduced undeployed scheduler deadlock by persisting fetch intentions with the parent and taking canonically ordered target locks only after commit; preserve retry/deadline/mode semantics and reject unsaved Oban conflicts. 30 regression cases added. Scoped qualification passed: 160 tests; evidence: qualification-native-api-ui-075-result.json, native-075d-owner-lint-comparison.json, native-075d-format-copyback.json, be-native-075d-proof/unfathomably-native-075d-result/tests.log, be-native-075d-proof/unfathomably-native-075d-result/compile.log, be-native-075d-proof/unfathomably-native-075-transaction-probe-result/probe.log, be-native-075d-proof/unfathomably-native-075d-transaction-probe-result/retry-args/probe.log, be-native-075d-proof/unfathomably-native-075d-transaction-probe-result/retry-args/cross-check.log, be-native-075d-proof/unfathomably-native-075d-transaction-probe-result/retry-args/actor-delete-tests.log.
- UF-BE-NATIVE-REMOTE-FETCH-RECOVERY: Retain incomplete fetch uniqueness and terminal recovery cooldown through atomic ordered batches and transaction-safe durable handoff; propagate producer scheduling failures rather than silently abandoning promised work. 0 regression cases added. Scoped qualification passed: 160 tests; evidence: qualification-native-api-ui-075-result.json, native-075d-owner-lint-comparison.json, native-075d-format-copyback.json, be-native-075d-proof/unfathomably-native-075d-result/tests.log, be-native-075d-proof/unfathomably-native-075d-result/compile.log, be-native-075d-proof/unfathomably-native-075-transaction-probe-result/probe.log, be-native-075d-proof/unfathomably-native-075d-transaction-probe-result/retry-args/probe.log, be-native-075d-proof/unfathomably-native-075d-transaction-probe-result/retry-args/cross-check.log, be-native-075d-proof/unfathomably-native-075d-transaction-probe-result/retry-args/actor-delete-tests.log.
- UF-ACTOR-DELETE-OUTBOX-BEFORE-PURGE: Reserve local actor deletion delivery before purge and perform the extra target lookup only for local account Deletes. The seven actor-delivery and seven existing pipeline tests still pass; four direct reported-content/evidence cases now pass as well. Remote deletion authority is unchanged. 0 regression cases added. Scoped qualification passed: 7 tests; evidence: qualification-native-api-ui-075-result.json, be-native-075d-proof/unfathomably-native-075d-transaction-probe-result/retry-args/actor-delete-tests.log.

Canonical source and changelog hashes are recorded. 134 unique source findings are staged across 423 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- The new fetch handoff has scoped real-SQL and independent-BEAM proof, not an actual production HA rollout or global release certificate. Complete the retained full BE/FE suites, strict lint/types/builds, dependency/vendor/security gates, B-to-A rollout and ten-minute accessible-page browser/backend soak.
- Keep all preceding RequiredFollowups. The resolved multi-target fetch-lock defect supersedes the 074 warning, but resolved signer/object-origin comparison, unavailable primaries and all unrelated native assessments remain open.
- The user-approved remote-Delete lookup correction was already implemented in 043; 075 requalified its seven regressions without repeating or redeclaring the source repair.
- Local audit staging hit a full E drive. Preserve originals, failed attempts and before-images; NTFS /C /F recovered capacity without deletion. Record native tool postconditions, not exit zero alone, and preflight staging capacity. Private cross-process proof requires privileged archive export, not recursive SCP of service-private directories.

## Native API/UI pass: native-api-ui-076

Checkpoint UTC: 2026-10-05T04:27:58.158Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 965 closed and 447 open (350 assessment, 97 qualification).

Two real native repairs: private-safe Tombstone responses and correct confined attachment-cleanup keys. Corrected baseline exposes 11 privacy failures; independent cleanup baseline reproduces four pre-existing failures. Final 214 focused cases pass, including 27 new regressions, native format/check and warnings-as-errors compilation. Owner lint retains 80 inherited findings with zero new; not global strict clean. Three newly completed authored patches, four decisions and one whole-child consolidation; Fedify portable dispatch, NeoDB identity and BookWyrm admin workflow stay open. Canonical BE and both changelogs updated, no deployment. Reuse one build tree and compact source/proof archives.

- UF-BE-DELETED-OBJECT-AUDIENCE-PRIVACY: Preserve original access metadata when erasing objects, authorize 410 and HEAD within that audience and emit only a minimal Tombstone. Unknown legacy audiences fail closed; repeated deletion retains the first acknowledgement and timelines remain unchanged. 23 regression cases added. Scoped qualification passed: 214 tests; evidence: qualification-native-api-ui-076-result.json, native-076c-owner-lint-comparison.json, native-076c-format-copyback.json, be-native-076c-proof/unfathomably-native-076c-result/tests.log, be-native-076c-proof/unfathomably-native-076c-result/compile.log.
- UF-BE-ATTACHMENT-CLEANUP-RELATIVE-KEY: Pass relative owned storage keys to the hardened uploader, require an exact base-directory prefix and preserve upload metadata for failed or invalid deletion. Four existing failures reproduced independently on the unmodified object baseline; uploader confinement remains intact. 4 regression cases added. Scoped qualification passed: 214 tests; evidence: qualification-native-api-ui-076-result.json, native-076c-owner-lint-comparison.json, native-076c-format-copyback.json, be-native-076c-proof/unfathomably-native-076c-result/tests.log, be-native-076c-proof/unfathomably-native-076c-result/compile.log.

Canonical source and changelog hashes are recorded. 136 unique source findings are staged across 428 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Keep all preceding RequiredFollowups. Full BE/FE suites, strict lint/types/builds, current dependency/vendor/security gates, qualified B-to-A HA rollout and ten-minute accessible-page browser/backend soak remain required.
- Authorized ordinary Tombstone/HEAD privacy is repaired and scoped qualified. Portable proof dispatch, its special statuses and canonical-ID binding remain a distinct open native assessment.
- Complete authored verified-alias patch read. Native identity/signature/Delete/Undo/Follow/moderation/client-ID comparison remains open. Do not trust movedTo, alsoKnownAs, names or same-URL claims as alias ownership. Retain still-addressable aliases and targets, bound/flatten chains, avoid retired-alias refetch loops and recheck concurrent merges. Preserve per-item shelf/review visibility and reliable after-commit reindex; no native merge implementation is claimed.
- Complete parent data-quality diff read. Qualified bounded read-only diagnostics are not an admin quality UI or safe merge workflow. Child empty-action change is fully accounted for by the exact official template blob in the retained parent; only that child is consolidated.
- Official primary retrieval returned HTTP 502 during 076; no new implementation or completed review claimed.
- Deleted legacy records with unknown audiences deliberately remain 404; do not infer that an old audience-less Tombstone was public.
- Respect hardware: reuse build/dependency trees, keep a narrow usable rollback set and compact proof, preflight capacity and avoid full backups for small source edits. Do not delete unrelated user data. Current observed C/E capacity improved externally; no own reclaimed-space claim.

## Native API/UI pass: native-api-ui-077

Checkpoint UTC: 2026-10-05T05:38:09.390Z. Original 1,250: 849 closed/consolidated, 401 retained. Entire ledger: 1412 rows, 965 closed and 447 open (350 assessment, 97 qualification).

Implemented a bounded, admin:read-scoped library quality endpoint and an explicitly capability-gated manual report in the existing FE Database cleanup page. Identity-only reports preserve bigint cursor precision, expose failures, and prevent stale credential/account responses. No merges, shelf writes, remote fetches, automatic scanning, posts or notifications. Final scoped proof: 49 BE and 24 FE tests; canonical-rule FE lint 0 findings; BE 37 inherited, 0 new. Full release qualification and the parent safe catalogue correction/merge workflow remain open. Existing private QA/build/dependency trees reused; 32 KiB BE input, no full backup or production mutation.

- native-book-library-admin-quality: Expose the existing bounded book-library quality scanner through admin:read and an advertised-capability-gated manual FE administration report. Keep reports identity-only, cursor IDs exact, query work bounded and failures visible; never merge books or change reading state automatically. 40 regression cases added. Scoped qualification passed: 73 tests; evidence: be-native-077e-proof/lint-result.json, be-native-077e-proof/tests.log, fe-native-077d-proof/result.json, fe-native-077d-proof/final-focused-tests.log, native-077-qualified-input-manifest.json.

Canonical source and changelog hashes are recorded. 137 unique source findings are staged across 437 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Respect hardware: reuse the one private QA/build/dependency tree; retain only narrow rollback files and compact evidence. Do not generate full source/build/database/media backups for small edits, and do not delete unrelated data or route around a rejected deletion.
- BookWyrm parent 3c92253d7fba4537f56529171d1f980594de0eac remains open for safe catalogue correction/merge and broader native admin workflow assessment. Readonly current-page diagnostics do not certify global catalogue duplicates.
- Keep prior receipt.RequiredFollowups and the rich continuity-before-native-api-ui-077.md as retained context. Complete remaining native comparisons, consolidated strict BE/FE tests/lint/types/builds, current dependency/vendor/security checks, B-to-A HA deployment and all-page ten-minute authenticated/anonymous browser/backend-log soak; no production test posts/follows/reactions/DMs/accounts/tokens.

## Native API/UI pass: native-api-ui-078

Checkpoint UTC: 2026-10-05T06:26:16.158Z. Original 1,250: 850 closed/consolidated, 400 retained. Entire ledger: 1412 rows, 966 closed and 446 open (348 assessment, 98 qualification).

Compared native queued-reply authority, rejected moderation results and per-item appeal metadata against three already-screened frozen peer patches. Repaired Activity-struct reply callers to resolve the persisted parent and apply normal visibility/type/reply/group checks. Bound staff note mutations to an actual Flag report and its matching note, with bounded bigint IDs, normal missing/concurrent-delete errors and foreign-key error conversion. Existing Mastodon report-service failure propagation is proven correct (400/404/422); no foreign chat review or companion-PM policy was invented. Final scoped proof: 80 tests, 37 new cases, 3 inherited Credo findings and zero new. Canonical BE source/changelog updated; FE unchanged. One existing QA tree reused, 432 KiB source input, no dependency/build/database/media copies or production changes. Object-state comparison, consolidated qualification, HA rollout and page soak remain open.

- native-persisted-reply-parent-context: Resolve supplied Activity reply structs by stored identity and apply the same visibility/type/reply policy and complete inherited-group validation as status-ID callers. Do not process content/group targets on an invalid draft. 10 regression cases added. Scoped qualification passed: 80 tests; evidence: native-078-contracts.md, native-078-qualified-input-manifest.json, be-native-078-proof/lint-result.json, be-native-078-proof/tests.log, be-native-078-proof/baseline-public-boundary-failures.json.
- native-report-note-route-context: Validate an actual Flag report before staff note mutation and bind deletion to its report. Keep audit context accurate and convert missing, malformed, overflowing and concurrently deleted notes plus missing foreign keys into ordinary service/client errors. 27 regression cases added. Scoped qualification passed: 80 tests; evidence: native-078-contracts.md, native-078-qualified-input-manifest.json, be-native-078-proof/lint-result.json, be-native-078-proof/tests.log, be-native-078-proof/baseline-public-boundary-failures.json.

Canonical source and changelog hashes are recorded. 139 unique source findings are staged across 444 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Retain native_bulk_status_scope_owner_assessment_open: compare CommonAPI.update_activity_scope per-object privacy/content-warning behavior without adding a foreign appeal workflow or making restored content public.
- ActivityDraft still unconditionally adds quote_mentions to ordinary mentions. Compare this with configured ForceMention and quote-notification policy using a focused native workflow test before deciding whether it is a quiet-quote regression; do not infer correctness solely from historical changelog prose.
- Assess historical reports whose reporter actor has been removed: preserve report access, note workflow and audit-log behavior without nil actor crashes or falsely acknowledging failed persistence.
- Resource policy remains source-only incremental staging into one existing private QA/build/dependency/database tree. No full backups, unrelated deletion or workaround for a rejected deletion. Keep prior receipt.RequiredFollowups and rich continuity snapshots.
- Complete remaining native comparisons, consolidated strict BE/FE tests/lint/types/builds, current dependency/vendor/security qualification, B-to-A HA deployment and every accessible page ten-minute authenticated/anonymous browser/backend soak. No production test posts/follows/reactions/DMs/accounts/tokens.

## Native API/UI pass: native-api-ui-079

Checkpoint UTC: 2026-10-05T08:06:10.414Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 967 closed and 445 open (346 assessment, 99 qualification).

Completed two retained Pixelfed native comparisons and repaired three real BE behaviors: persisted exact-object local warning authority across serialized writers/remote edits/native upgrades, independent optional ForceMention switches, and actual outgoing/API quiet-quote mention suppression while preserving explicit intent and delivery. Historical report-note behavior with an absent reporter is proven correct. Scoped qualification: 84 passing tests, 41 new cases, 59 inherited Credo findings and zero new, format/check and warnings-as-errors compile. Migration uses bounded native readable-ID-to-UUID conversion and latest canonical-object moderation decisions, including clears through Create aliases; no profile-wide lock or public restoration. Canonical BE/changelog updated; FE unchanged. Full release/dependency/security qualification, HA rollout and browser/backend soak remain open.

- native-local-sensitive-overlay: Preserve exact-object staff content warnings across remote edits/custom upgrades/stale writers, release them explicitly, propagate storage/deletion failures normally, and recover latest historical canonical-object decisions without profile or audience broadening. 22 regression cases added. Scoped qualification passed: 84 tests; evidence: native-079-contracts.md, native-079-qualified-input-manifest.json, be-native-079h-proof/tests.log, be-native-079h-proof/lint-result.json, be-native-079h-proof/migrate.log, be-native-079h-proof/compile.log.
- native-force-mention-configuration-flags: Read optional parent/quote ForceMention flags at their actual configuration keys, honoring false independently while retaining enabled-policy defaults. 8 regression cases added. Scoped qualification passed: 84 tests; evidence: native-079-contracts.md, native-079-qualified-input-manifest.json, be-native-079h-proof/tests.log, be-native-079h-proof/lint-result.json, be-native-079h-proof/migrate.log, be-native-079h-proof/compile.log.
- native-quiet-quote-wire-and-api-mentions: Separate quoted-author delivery from explicit human mentions in both API mention filters and outgoing tags. Keep intentional text/tag mentions and optional ForceMention intent, avoid network fetches in rendering and remove identical generated duplicate tags. 8 regression cases added. Scoped qualification passed: 84 tests; evidence: native-079-contracts.md, native-079-qualified-input-manifest.json, be-native-079h-proof/tests.log, be-native-079h-proof/lint-result.json, be-native-079h-proof/migrate.log, be-native-079h-proof/compile.log.

Canonical source and changelog hashes are recorded. 142 unique source findings are staged across 454 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Retained 078 quote-author signal is resolved by actual outbound/API tests, not stored-object tags. Historical report notes with a removed reporter pass their real API/audit workflows; no speculative reporter repair was added.
- Qualify the additive local_sensitive migration against live-size query planning and HA rollout ordering before deployment; old/new BE coexistence and post-rollout cache behavior remain release checks.
- Source-only incremental QA reused one build/dependency/database tree. Remove obsolete owned packages after retaining final evidence; no full backups or unrelated cleanup.
- Finish all remaining native comparisons, consolidated strict BE/FE tests/lint/types/builds and current dependency/vendor/security qualification, then immutable FE build, B-to-A HA deployment/readiness/parity/media and every accessible page ten-minute authenticated/anonymous browser AND backend-log soak. Keep prior receipt followups; no production verification posts/follows/reactions/DMs/accounts/tokens.

## Native API/UI pass: native-api-ui-080

Checkpoint UTC: 2026-10-05T08:19:34.275Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 967 closed and 445 open (346 assessment, 99 qualification).

Corrected 079 lint attribution: five findings belonged to newly created tests, not legacy source. Repaired four AliasUsage findings and one PipeChainStart finding in two test owners. Final scoped qualification passes all 84 cases; 41 were introduced in 079 and zero new cases in 080. Actual pre-existing source findings 54, current 54, zero new, all canonical checks retained. Reused unchanged application compile, migration and original baseline evidence. Three production findings retain their existing per-finding test totals and now point at corrected qualification. No new peer review, production behavior, FE change, deployment or full-release claim.

- native-local-sensitive-overlay: Preserve exact-object staff content warnings across remote edits/custom upgrades/stale writers, release them explicitly, propagate storage/deletion failures normally, and recover latest historical canonical-object decisions without profile or audience broadening. 22 regression cases added. Scoped qualification passed: 84 tests; evidence: native-080-contracts.md, native-080-qualified-input-manifest.json, native-079-lint-accounting-correction.json, be-native-080-proof/tests.log, be-native-080-proof/lint-result.json, be-native-080-proof/format-check.log, be-native-080-proof/compile.log, be-native-080-proof/migrate.log.
- native-force-mention-configuration-flags: Read optional parent/quote ForceMention flags at their actual configuration keys, honoring false independently while retaining enabled-policy defaults. 8 regression cases added. Scoped qualification passed: 84 tests; evidence: native-080-contracts.md, native-080-qualified-input-manifest.json, native-079-lint-accounting-correction.json, be-native-080-proof/tests.log, be-native-080-proof/lint-result.json, be-native-080-proof/format-check.log, be-native-080-proof/compile.log, be-native-080-proof/migrate.log.
- native-quiet-quote-wire-and-api-mentions: Separate quoted-author delivery from explicit human mentions in both API mention filters and outgoing tags. Keep intentional text/tag mentions and optional ForceMention intent, avoid network fetches in rendering and remove identical generated duplicate tags. 8 regression cases added. Scoped qualification passed: 84 tests; evidence: native-080-contracts.md, native-080-qualified-input-manifest.json, native-079-lint-accounting-correction.json, be-native-080-proof/tests.log, be-native-080-proof/lint-result.json, be-native-080-proof/format-check.log, be-native-080-proof/compile.log, be-native-080-proof/migrate.log.

Canonical source and changelog hashes are recorded. 142 unique source findings are staged across 454 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- 079 scoped zero-new lint attribution is superseded by 080: only original source owners can contribute inherited findings; new tests/migrations/configuration must remain current findings even if copied into a baseline scope.
- No new regression tests or peer comparisons in 080; per-finding regression counts remain cumulative 079 totals.
- Complete all retained comparisons, consolidated BE/FE tests/lint/types/builds, current dependency/vendor/security qualification, live-size migration and rolling-version/cache checks, B-to-A HA rollout, and every accessible page ten-minute authenticated/anonymous browser AND backend-log soak. Keep prior required followups; no production test writes.

## Native API/UI pass: native-api-ui-081

Checkpoint UTC: 2026-10-05T09:26:35.669Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 967 closed and 445 open (344 assessment, 101 qualification).

Implemented two additional retained snac2 native transport comparisons: preserve HTTP-version preferences through proxy tunnels and honor direct public-pin address family after all-answer validation. Canonical BE/changelog and operator documentation updated; FE unchanged. Focused qualification proves 24 new warning-clean cases and 10 existing controls, one pre-existing erratic exclusion, strict compile/format and four inherited/current Credo findings with zero new. Build/dependency/database reuse and approximately 16 KB source/proof archives; no deployment or production writes. All remaining comparisons and consolidated qualification/security/HA/soak obligations remain active.

- native-gun-tunnel-protocol-policy: Preserve explicit origin HTTP protocols and protocol-local settings through HTTP CONNECT/SOCKS, separate proxy-hop negotiation and retain verified TLS and Tor DNS. 9 regression cases added. Scoped qualification passed: 34 tests; evidence: native-081-contracts.md, native-081-qualified-input-manifest.json, native-081-qualification.json, be-native-081-proof/unfathomably-native-081b-result/tests.log, be-native-081-proof/unfathomably-native-081b-result/lint-result.json, be-native-081-proof/unfathomably-native-081b-result/current-scope.json, be-native-081-proof/unfathomably-native-081b-result/baseline-scope.json, be-native-081-proof/unfathomably-native-081b-result/format-check.log, be-native-081-proof/unfathomably-native-081b-result/compile.log.
- native-public-address-family-pinning: Choose explicitly requested direct IPv4/IPv6 only after validating all DNS answers, keep proxy socket family independent and return ordinary missing/conflicting-family errors without weakening exact allowlists. 15 regression cases added. Scoped qualification passed: 34 tests; evidence: native-081-contracts.md, native-081-qualified-input-manifest.json, native-081-qualification.json, be-native-081-proof/unfathomably-native-081b-result/tests.log, be-native-081-proof/unfathomably-native-081b-result/lint-result.json, be-native-081-proof/unfathomably-native-081b-result/current-scope.json, be-native-081-proof/unfathomably-native-081b-result/baseline-scope.json, be-native-081-proof/unfathomably-native-081b-result/format-check.log, be-native-081-proof/unfathomably-native-081b-result/compile.log.

Canonical source and changelog hashes are recorded. 144 unique source findings are staged across 459 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- New transport cases are warning-clean after generated constant-branch/alias corrections. ExUnit failure codes differ: original failures used 3; warnings-only qualification failed with 1. Read actual exit receipts, never infer their values from stat file sizes.
- Credo CLI included-file filtering broadened the first scan. Final explicit scope configuration preserves canonical checks, excludes newly introduced tests from inherited findings and restores the full private QA configuration on exit.
- Investigate missing public_only in the native connection-pool route fingerprint with deterministic trusted/public-only separation tests; treat as a source signal, not a proven exploit. Existing option keys cover protocols, TCP, TLS and proxy policy.
- Mobilizon ff6cf4a legacy actor-field and Gancio 14611e6 embed workflow comparisons remain open; selection and primary recovery are not completion.
- Finish all remaining native comparisons, consolidated strict BE/FE tests/lint/types/builds, current dependency/vendor/security and actual-wire matrix qualification, then immutable FE build, B-to-A HA deployment/readiness/parity/media and every accessible page ten-minute authenticated/anonymous browser AND backend-log soak. Keep prior receipt followups; no production verification posts/follows/reactions/DMs/accounts/tokens.
- Legacy primary rows with blank PrimaryPath require RecoveredPrimaryEvidence Snapshot/SHA256/Scope. Keep existing primary hashes immutable. Already-tracked files belong in ChangedExistingFiles, not duplicate ChangedFiles receipt entries. Recorder failed before canonical writes; only this unrecorded owned facts document was corrected.

## Native API/UI pass: native-api-ui-082

Checkpoint UTC: 2026-10-05T10:21:41.771Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 969 closed and 443 open (342 assessment, 101 qualification).

Closed two retained actor/embed comparisons with complete pinned primaries and native evidence. Staged three source repairs: trusted/public-only pool separation, startup failure and stale-route handoff, replacement embed error reporting. Canonical BE/FE and changelogs updated. Final focused backend 45 unique passes with one existing erratic exclusion; frontend four passes and strict ESLint. Scoped canonical-rule Credo has three inherited/current findings and zero new. Existing QA/build/dependency/database trees reused, no production writes or deployment. Full original objective, remaining native comparisons, consolidated qualification/security/matrix/HA/page soaks remain active.

- native-public-policy-pool-isolation: Prevent protected requests from borrowing warmed trusted/private sockets while preserving unset/false/nil and same-policy reuse. 8 regression cases added. Scoped qualification passed: 45 tests; evidence: native-082-qualification.json, native-082-qualified-input-manifest.json, native-082-primary-pins.json, be-native-082-proof/unfathomably-native-082-result/baseline-tests.log, be-native-082-proof/unfathomably-native-082c-result/tests.log, be-native-082-proof/unfathomably-native-082d-result/tests.log, be-native-082-proof/unfathomably-native-082d-result/lint-result.json, be-native-082-proof/unfathomably-native-082d-result/current-scope.json, be-native-082-proof/unfathomably-native-082b-result/baseline-scope.json, be-native-082-proof/unfathomably-native-082d-result/format-check.log, be-native-082-proof/unfathomably-native-082d-result/compile.log, native-082-fe-baseline.log, native-082-fe-tests.log, native-082-fe-lint.log.
- native-pool-startup-failure-handoff: Preserve immediate connection/policy failures, flush startup monitors, remove failed opening routes before publication and retry stale checkout. 3 regression cases added. Scoped qualification passed: 45 tests; evidence: native-082-qualification.json, native-082-qualified-input-manifest.json, native-082-primary-pins.json, be-native-082-proof/unfathomably-native-082-result/baseline-tests.log, be-native-082-proof/unfathomably-native-082c-result/tests.log, be-native-082-proof/unfathomably-native-082d-result/tests.log, be-native-082-proof/unfathomably-native-082d-result/lint-result.json, be-native-082-proof/unfathomably-native-082d-result/current-scope.json, be-native-082-proof/unfathomably-native-082b-result/baseline-scope.json, be-native-082-proof/unfathomably-native-082d-result/format-check.log, be-native-082-proof/unfathomably-native-082d-result/compile.log, native-082-fe-baseline.log, native-082-fe-tests.log, native-082-fe-lint.log.
- native-embed-replacement-error-transition: Report replacement request failures while isError remains true, with native preview/export markup parity controls. 4 regression cases added. Scoped qualification passed: 4 tests; evidence: native-082-qualification.json, native-082-qualified-input-manifest.json, native-082-primary-pins.json, be-native-082-proof/unfathomably-native-082-result/baseline-tests.log, be-native-082-proof/unfathomably-native-082c-result/tests.log, be-native-082-proof/unfathomably-native-082d-result/tests.log, be-native-082-proof/unfathomably-native-082d-result/lint-result.json, be-native-082-proof/unfathomably-native-082d-result/current-scope.json, be-native-082-proof/unfathomably-native-082b-result/baseline-scope.json, be-native-082-proof/unfathomably-native-082d-result/format-check.log, be-native-082-proof/unfathomably-native-082d-result/compile.log, native-082-fe-baseline.log, native-082-fe-tests.log, native-082-fe-lint.log.

Canonical source and changelog hashes are recorded. 147 unique source findings are staged across 465 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- 081 missing-public_only signal resolved by native pool isolation. Old warm IPv4/IPv6 checkout bypasses are demonstrated; no public endpoint exploit is claimed. Final focused BE/FE qualification passes, consolidated release remains open.
- Rapid startup regression exposed stale Registry opening routes after error publication; remove route first, normalize shutdown causes and retry stale checkout. 082c failure proof is preserved; corrected final 082d reruns all 45 focused controls.
- Three pre-existing strict Credo findings remain in pool/worker (nesting, pipe-chain start, with clauses). New test numeric findings were corrected, not suppressed. Full strict release cleanup remains required.
- Two retained Mobilizon/Gancio comparisons have exact native dispositions and pinned complete JSON primaries. Do not replay them or infer broad todo/widget interoperability from these narrow comparisons.
- All remaining comparisons, consolidated strict BE/FE tests/lint/types/builds, latest compatible dependency/vendor/security checks, actual-wire matrix, immutable FE, B-to-A HA deployment/parity/readiness/media and every accessible page ten-minute authenticated/anonymous browser/backend soak remain required. No production test posts/follows/reactions/DMs/accounts/tokens.

## Native API/UI pass: native-api-ui-083

Checkpoint UTC: 2026-10-05T11:18:20.462Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 970 closed and 442 open (340 assessment, 102 qualification).

Implemented measured logical input adornments and disabled password-control behavior, and added thirteen real signed-POST authentication contracts. Fourteen new FE cases plus four unchanged embed controls pass; the original component fails twelve of fourteen contracts. Forty-eight unique BE cases pass, including thirty-five unchanged controls and thirteen final new cases. Strict scoped canonical Credo/compile/format and flat ESLint pass. Five complete primaries pinned; exact Docker S3 nginx patch has no shipped proxy counterpart. Gancio downstream action and Sharkey select comparisons remain open. No global release or deployment claim; existing QA/dependency/build/database trees reused.

- native-measured-directional-input-affixes: Reserve actual adornment border-box widths and use field-local logical direction, with observer cleanup and safe hidden/invalid fallback. 12 regression cases added. Scoped qualification passed: 18 tests; evidence: native-083-qualification.json, native-083-qualified-input-manifest.json, native-083-primary-pins.json, native-083-comparison.md, be-native-083-proof/unfathomably-native-083b-result/tests.log, be-native-083-proof/unfathomably-native-083c-result/tests.log, be-native-083-proof/unfathomably-native-083c-result/compile.log, be-native-083-proof/unfathomably-native-083c-result/format-check.log, be-native-083-proof/unfathomably-native-083c-result/credo.json, be-native-083-proof/unfathomably-native-083c-result/qualified-input-sha256.log, native-083b-fe-tests.json, native-083b-fe-tests.log, native-083b-fe-lint.log.
- native-disabled-password-reveal-control: Make disabled password visibility controls noninteractive while preserving enabled toggling; not a secret-protection claim. 2 regression cases added. Scoped qualification passed: 18 tests; evidence: native-083-qualification.json, native-083-qualified-input-manifest.json, native-083-primary-pins.json, native-083-comparison.md, be-native-083-proof/unfathomably-native-083b-result/tests.log, be-native-083-proof/unfathomably-native-083c-result/tests.log, be-native-083-proof/unfathomably-native-083c-result/compile.log, be-native-083-proof/unfathomably-native-083c-result/format-check.log, be-native-083-proof/unfathomably-native-083c-result/credo.json, be-native-083-proof/unfathomably-native-083c-result/qualified-input-sha256.log, native-083b-fe-tests.json, native-083b-fe-tests.log, native-083b-fe-lint.log.
- native-real-post-signature-contract: Strengthen existing signer binding with real signed Create/Update/Delete/Follow/Undo POST bodies, embedded actors and digest tampering; no new production exploit or downstream-action claim. 13 regression cases added. Scoped qualification passed: 48 tests; evidence: native-083-qualification.json, native-083-qualified-input-manifest.json, native-083-primary-pins.json, native-083-comparison.md, be-native-083-proof/unfathomably-native-083b-result/tests.log, be-native-083-proof/unfathomably-native-083c-result/tests.log, be-native-083-proof/unfathomably-native-083c-result/compile.log, be-native-083-proof/unfathomably-native-083c-result/format-check.log, be-native-083-proof/unfathomably-native-083c-result/credo.json, be-native-083-proof/unfathomably-native-083c-result/qualified-input-sha256.log, native-083b-fe-tests.json, native-083b-fe-tests.log, native-083b-fe-lint.log.

Canonical source and changelog hashes are recorded. 150 unique source findings are staged across 469 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- 083 input DOM contracts pass; actual browser geometry/CSS generation still required. Sharkey native select-arrow subset remains open.
- Gancio key/proof and real POST authentication contracts strengthened; remaining downstream action authorization/state preservation/idempotence assessment remains open. Do not weaken OAuth/C2S mapped-user behavior without route evidence.
- Other pinned Funkwhale about/split-button native counterparts remain in assessment; do not repeat full primary reading or dismiss solely as Vue-local.
- All original remaining comparisons, consolidated strict BE/FE tests/lint/types/builds, latest compatible dependency/vendor/security checks, actual-wire matrix, immutable FE, B-to-A HA deployment and every accessible page ten-minute authenticated/anonymous browser/backend soak remain required. No production social test writes.

## Native API/UI pass: native-api-ui-084

Checkpoint UTC: 2026-10-05T12:15:23.755Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 970 closed and 442 open (338 assessment, 104 qualification).

Implemented field-local logical select arrows and correctly aligned compound copy controls. Twenty-eight unique focused current FE cases pass, including thirteen new cases; six old-owner contracts fail as expected. Strict scoped flat ESLint and eight read-only real-browser geometry scenarios pass with eighty current control and eight adornment measurements. Initial worker and browser startup failures and one PostCSS build-tool warning remain visible. Canonical changelogs updated; no production actions, new full build trees, global release claim or deployment.

- native-select-logical-arrow: Position native select padding and arrow using the field direction, not a distant RTL ancestor. 7 regression cases added. Scoped qualification passed: 28 tests; evidence: native-084-qualification.json, native-084-before-manifest.json, native-084-input-manifest.json, native-084-fe-tests.json, native-084-fe-tests.log, native-084-missing-controls.json, native-084-missing-controls.log, native-084-fe-lint.log, native-084c-browser-result.json, native-084c-browser.log, native-084-browser-result.json, native-084b-browser-result.json.
- native-compound-copy-field-geometry: Align copy field/action height, local direction and logical corner geometry without altering clipboard ordering or nested password controls. 6 regression cases added. Scoped qualification passed: 28 tests; evidence: native-084-qualification.json, native-084-before-manifest.json, native-084-input-manifest.json, native-084-fe-tests.json, native-084-fe-tests.log, native-084-missing-controls.json, native-084-missing-controls.log, native-084-fe-lint.log, native-084c-browser-result.json, native-084c-browser.log, native-084-browser-result.json, native-084b-browser-result.json.

Canonical source and changelog hashes are recorded. 152 unique source findings are staged across 474 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- The separate Funkwhale About/features presentation comparison remains in assessment. Native ServerInfo title/description and remote pin widget are not substitutes for that workflow.
- Gancio downstream action authorization, state preservation and idempotence assessment, plus all other retained native comparisons, remain required.
- Investigate the private fixture stylesheet PostCSS missing-from build warning during consolidated frontend build-tool qualification. Browser warnings were not disabled; preserve failed-start evidence.
- Consolidated strict BE/FE tests, lint, types, builds, latest compatible dependency/vendor/security review, actual-wire matrix, immutable FE packaging, B-to-A HA rollout and every accessible page ten-minute authenticated/anonymous browser/backend soak remain required. No production social test writes.

## Native API/UI pass: native-api-ui-085

Checkpoint UTC: 2026-10-05T12:42:25.374Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 970 closed and 442 open (337 assessment, 105 qualification).

Implemented native inline published server facts at /info with registration policy, version, post/poll and per-file upload limits, advertised translation/networks, loading/error guards and invalid-limit omission. Default About links to the existing information route. Applied the complete retained Funkwhale settings/visual comparison to native owners without inventing anonymous audio, total quota or allowlist flags. Forty-seven focused current FE cases and strict scoped flat ESLint pass; twenty-three cases are new. No new full trees, production activity, release-wide qualification or deployment.

- native-public-server-facts-workflow: Expose published policy and safe limits directly in the native server-information workflow, preserve older instance APIs, and protect existing readable audio credits/releases/playable entries. 23 regression cases added. Scoped qualification passed: 47 tests; evidence: native-085-qualification.json, native-085-before-manifest.json, native-085-qualified-input-manifest.json, native-085-fe-tests.json, native-085-fe-tests.log, native-085b-fe-lint.log, native-083-funkwhale-3d2c8aa895b001f57baabf20d59c37b4cb153c35.diff.json.

Canonical source and changelog hashes are recorded. 153 unique source findings are staged across 478 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Gancio downstream activity authorization, preservation and idempotence remains open; the prior real signed-POST identity contracts do not alone qualify every side effect.
- Retained BookWyrm safe correction/merge, dependency/vendor, OAuth diagnostics, Wanderer aggregate and all original Stage 3/4 native assessments still require completion; do not restart primary screening.
- The 084 private stylesheet PostCSS missing-from warning remains a build-tool follow-up. This checkpoint did not run a browser or claim a clean live page audit.
- All consolidated strict BE/FE tests/lint/types/builds, newest compatible dependency/vendor/security checks, actual-wire matrix, immutable FE packaging, B-to-A HA deployment including prior 079 migration/cache gates, and every accessible page ten-minute authenticated/anonymous browser/backend soak remain required. No production social test writes.

## Native API/UI pass: native-api-ui-086

Checkpoint UTC: 2026-10-05T13:52:43.196Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 970 closed and 442 open (336 assessment, 106 qualification).

Reproduced and repaired a post-validation/pre-lock duplicate Like race; added sixteen downstream action and public Note/Event contracts. Refactored existing listing ownership, reserved actor deletion and publication-result helpers without policy changes. All 110 focused cases, strict compilation, formatting and an exact three-file strict Credo scope pass. The accidental broad lint failure remains open. Reused isolated QA with small overlays/preimages; no production writes, full-tree copies or deployment.

- native-post-lock-like-idempotence: Recheck semantic actor/object Like uniqueness under the object mutation lock before persistence and notifications; protect native ownership, repeat delivery and unfollowed public Note/Event behavior. 16 regression cases added. Scoped qualification passed: 110 tests; evidence: native-086-before-manifest.json, native-086-baseline-tests.log, native-086-baseline-test-exit-code, native-086b-final-result/credo.log, native-086c-final-result/tests.log, native-086c-final-result/test-exit-code, native-086c-final-result/compile.log, native-086c-final-result/format-check.log, native-086c-final-result/formatted-inputs.sha256, native-086c-final-result/pg-stop.log, native-086d-lint-result/credo.log, native-086d-lint-result/credo-exit-code, native-086d-lint-result/credo-file-count.log, native-086d-lint-result/credo-scope.log, native-086d-lint-result/native-086.credo.exs, native-086d-lint-result/tested-source-parity.log, native-086d-lint-result/owner-parity.log, native-086-owner-parity.log, native-086c-final-result/tool-config-parity.log, native-086-qualification.json.
- native-pipeline-delivery-helper-boundaries: Separate reused-listing identity from object authorization and isolate reserved account-deletion and publisher-result handling to eliminate existing native pipeline complexity/nesting findings without policy changes. 0 regression cases added. Scoped qualification passed: 110 tests; evidence: native-086-before-manifest.json, native-086-baseline-tests.log, native-086-baseline-test-exit-code, native-086b-final-result/credo.log, native-086c-final-result/tests.log, native-086c-final-result/test-exit-code, native-086c-final-result/compile.log, native-086c-final-result/format-check.log, native-086c-final-result/formatted-inputs.sha256, native-086c-final-result/pg-stop.log, native-086d-lint-result/credo.log, native-086d-lint-result/credo-exit-code, native-086d-lint-result/credo-file-count.log, native-086d-lint-result/credo-scope.log, native-086d-lint-result/native-086.credo.exs, native-086d-lint-result/tested-source-parity.log, native-086d-lint-result/owner-parity.log, native-086-owner-parity.log, native-086c-final-result/tool-config-parity.log, native-086-qualification.json.

Canonical source and changelog hashes are recorded. 155 unique source findings are staged across 481 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- The retained Gancio action comparison is staged with real signed-request and downstream state contracts; final actual-wire, embedded-proof/security and release qualification are not replaced by the deterministic interleaving harness.
- The accidentally broad 1,823-file Credo failure remains an open consolidated-lint signal, including legacy design/refactoring findings, missing Nostr events logger metadata and the PeerTube test file/module-name mismatch. No project checks were suppressed; the final named three-file scope passed.
- Retained BookWyrm safe correction/merge, dependency/vendor, OAuth diagnostics, Wanderer aggregate and all original Stage 3/4 native assessments still require completion; do not restart primary screening.
- The 084 private stylesheet PostCSS missing-from warning remains a build-tool follow-up.
- All consolidated strict BE/FE tests/lint/types/builds, newest compatible dependency/vendor/security checks, actual-wire matrix, immutable FE packaging, B-to-A HA deployment including prior 079 migration/cache gates, and every accessible page ten-minute authenticated/anonymous browser/backend soak remain required. No production social test writes.

## Native API/UI pass: native-api-ui-087

Checkpoint UTC: 2026-10-05T15:25:03.421Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 970 closed and 442 open (336 assessment, 106 qualification).

Implemented capability-gated local book-library review/correction with actual client JSON serialization, fresh administrator authority, read/write scopes and locked full-state revisions. Reproduced and repaired a stored-JSONB size boundary that could make a saved entry unreadable; reject NUL as bad input. Thirty new BE contracts and 47 FE cases pass; 45 unchanged read-only BE controls also passed. Format, warning-clean compile and exact five-file/50-project-check Credo pass; FE strict lint passes. Safe duplicate merge remains open. Reused one private QA tree, no production writes or deployment.

- native-book-library-local-corrections: Add protected explicit local library-details corrections with stale-save protection, scope/capability gates, field validation, persisted-JSONB bounds and no changes to remote books, reading state, notifications or jobs. 53 regression cases added. Scoped qualification passed: 122 tests; evidence: native-087-before-manifest.json, native-087-canonical-qualified-inputs.json, native-087-results/unfathomably-native-087c-result/tests.log, native-087-results/unfathomably-native-087c-result/base-parity.log, native-087-latest-results/unfathomably-native-087h-result/tests.log, native-087-latest-results/unfathomably-native-087h-result/test-exit-code, native-087-latest-results/unfathomably-native-087h-result/compile.log, native-087-latest-results/unfathomably-native-087h-result/format-check.log, native-087-latest-results/unfathomably-native-087h-result/formatted-inputs.sha256, native-087-latest-results/unfathomably-native-087h-result/previous-qualified-inputs.log, native-087-latest-results/unfathomably-native-087h-result/base-parity.log, native-087-latest-results/unfathomably-native-087h-result/credo.log, native-087-latest-results/unfathomably-native-087h-result/credo-exit-code, native-087-latest-results/unfathomably-native-087h-result/credo-file-count.log, native-087-latest-results/unfathomably-native-087h-result/credo-scope.log, native-087-latest-results/unfathomably-native-087h-result/native-087.credo.exs, native-087-latest-results/unfathomably-native-087h-result/pg-stop.log, native-087-latest-results/unfathomably-native-087f-result/tests.log, native-087b-fe-tests.json, native-087-fe-lint-fixed.log, native-087b-fe-test-lint.log, native-087-qualification.json, native-087-owner-parity.log, native-087-owner-parity.exit, native-087-owner-inputs.sha256.

Canonical source and changelog hashes are recorded. 156 unique source findings are staged across 488 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- BookWyrm safe duplicate merging and shared-catalogue correction remain assessment work; matching ISBNs alone are not merge authority. This checkpoint only implements local presentation corrections.
- Native OAuth diagnostics, Wanderer aggregation, dependency/vendor and all original Stage 3/4 assessments remain; do not restart primary screening.
- The broad 1,823-file Credo failure remains open, including Nostr events logger metadata, PeerTube test/module naming and legacy design/refactor inventory. The named scope is not whole-BE lint.
- The 084 PostCSS missing-from warning remains a build-tool follow-up.
- All consolidated strict BE/FE tests/lint/types/builds, newest compatible dependency/vendor/security checks, actual-wire matrix, immutable FE packaging, B-to-A HA deployment including 079 migration/cache gates and every accessible page ten-minute authenticated/anonymous browser/backend soak remain required. No production social test writes.

## Native API/UI pass: native-api-ui-088

Checkpoint UTC: 2026-10-05T16:06:31.569Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 970 closed and 442 open (335 assessment, 107 qualification).

Reproduced and repaired a native typed-ISBN defect from the retained BookWyrm data-quality comparison. Thirty new regressions and seventy existing controls pass. Official changed-hunk evidence corrects the invented new-merge prerequisite; actual native diagnostic, administrator and candidate safety requirements are implemented and move to qualification, not closure. No repeated primary review or global release claim.

- UF-BOOK-LIBRARY-TYPED-ISBN-SLOTS: Report checksummed ISBNs in the wrong typed slot and exclude them from duplicate identity hints while retaining generic overrides, valid independent fields, original peer metadata and separate readers. 30 regression cases added. Scoped qualification passed: 100 tests; evidence: native-088-before-manifest.json, native-088-canonical-qualified-inputs.json, native-088-primary-scope-assessment.json, native-088-bookwyrm-official-files.json, native-088-qualification.json, native-088-owner-inputs.sha256, native-088-results/unfathomably-native-088b-result/baseline-test.log, native-088-results/unfathomably-native-088b-result/baseline-exit-code, native-088-results/unfathomably-native-088b-result/baseline-evidence-parity.log, native-088-results/unfathomably-native-088b-result/tests.log, native-088-results/unfathomably-native-088b-result/test-exit-code, native-088-results/unfathomably-native-088b-result/format-check.log, native-088-results/unfathomably-native-088b-result/compile.log, native-088-results/unfathomably-native-088b-result/credo.log, native-088-results/unfathomably-native-088b-result/credo-exit-code, native-088-results/unfathomably-native-088b-result/credo-scope.log, native-088-results/unfathomably-native-088b-result/native-088.credo.exs, native-088-results/unfathomably-native-088b-result/formatted-inputs.sha256, native-088-results/unfathomably-native-088b-result/final-owner-parity.log, native-088-results/unfathomably-native-088b-result/pg-stop.log, native-088-results/unfathomably-native-088b-result/exit-code.

Canonical source and changelog hashes are recorded. 157 unique source findings are staged across 490 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- BookWyrm PR #4194 native assessment is finished; its safeguards await consolidated release qualification. Prior followups inventing a new manual/shared-catalogue merger are superseded by the official changed-hunk scope assessment, not deferred defects in this patch.
- Native Lemmy OAuth diagnostics, Wanderer aggregation, Gancio dependency applicability and the original Stage 3/4 assessments remain; do not restart primary screening.
- Two retained Iceshrimp.NET primary patches remain unavailable: official pages were inaccessible and patch URLs returned HTML, not diffs. Retrieval evidence is retained; neither is counted reviewed or closed.
- The broad 1,823-file Credo failure and 084 PostCSS missing-from warning remain open. This named two-file scope is not whole-project lint.
- All consolidated strict BE/FE tests/lint/types/builds, newest compatible/security-safe dependencies and vendored code, actual-wire matrix, immutable FE artifact and B-to-A deployment including 079 migration/cache gates remain, followed by every accessible page ten-minute authenticated/anonymous browser/backend soak. No production social test writes.

## Native API/UI pass: native-api-ui-089

Checkpoint UTC: 2026-10-05T17:23:46.169Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 970 closed and 442 open (334 assessment, 108 qualification).

Applied Lemmy OAuth diagnostic lessons to the native ATProto consumer without duplicating existing legacy-login protections.

- UF-ATPROTO-OAUTH-RESPONSE-DIAGNOSTICS: Reject malformed OAuth claims without crashing, distinguish consumer failure stages without secrets, honor issuer expiry and make callback state one-use across independent SQL connections. 96 regression cases added. Scoped qualification passed: 103 tests; evidence: native-089-qualification.json.

Canonical source and changelog hashes are recorded. 158 unique source findings are staged across 498 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:


## Native API/UI pass: native-api-ui-090

Checkpoint UTC: 2026-10-05T18:31:44.209Z. Original 1,250: 851 closed/consolidated, 399 retained. Entire ledger: 1412 rows, 970 closed and 442 open (330 assessment, 112 qualification).

Applied four Pixelfed media-lifecycle lessons: migrate every native media leaf safely and reuse byte-verified stored media without redundant staging writes.

- UF-LOCAL-MEDIA-MIGRATION-LIFECYCLE: Migrate regular flat, UUID and sharded media leaves without deleting sibling directories, changing the active uploader, consuming failed sources or overwriting replacements during verified cleanup. 17 regression cases added. Scoped qualification passed: 71 tests; evidence: native-090-qualification.json.
- UF-LOCAL-UPLOAD-VERIFIED-REUSE: Reuse a stored identical media destination without an extra media-sized staging write; preserve byte-for-byte collision verification and reserve migration recovery paths. 5 regression cases added. Scoped qualification passed: 71 tests; evidence: native-090-qualification.json.

Canonical source and changelog hashes are recorded. 160 unique source findings are staged across 505 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:


## Native API/UI pass: native-api-ui-091

Checkpoint UTC: 2026-10-05T19:31:06.424Z. Original 1,250: 853 closed/consolidated, 397 retained. Entire ledger: 1412 rows, 972 closed and 440 open (326 assessment, 114 qualification).

Retain remote profiles owning surviving content, remove obsolete current search documents, and prove indexed native maintenance links without importing peer-specific database assumptions.

- UF-REMOTE-ACTOR-CONTENT-RETENTION: Preserve stale remote actors owning retained activity or live resource authority references. Twenty-two actor regressions plus three indexed maintenance-link ownership contracts cover this retention comparison. 25 regression cases added. Scoped qualification passed: 69 tests; evidence: native-091-qualification.json.
- UF-SEARCH-DOCUMENT-LIFECYCLE: Delete obsolete current search documents instead of silently skipping them after privacy, content or discovery changes; retain retryable errors and ordinary public indexing. 12 regression cases added. Scoped qualification passed: 69 tests; evidence: native-091-qualification.json.

Canonical source and changelog hashes are recorded. 162 unique source findings are staged across 513 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:


## Native API/UI pass: native-api-ui-092

Checkpoint UTC: 2026-10-05T20:31:27.046Z. Original 1,250: 853 closed/consolidated, 397 retained. Entire ledger: 1412 rows, 972 closed and 440 open (326 assessment, 114 qualification).

Bound historical external-index cleanup by IDs, persist HA-safe asynchronous progress, and recover eligibility changes without publishing timeline activity.

- UF-SEARCH-HISTORICAL-RECONCILIATION: Reconcile historical Meilisearch IDs against current native eligibility using bounded database reads, validated durable state and confirmed asynchronous deletion; retain retryable failures and prevent minute-by-minute HA queue amplification. 45 regression cases added. Scoped qualification passed: 65 tests; evidence: native-092-qualification.json.

Canonical source and changelog hashes are recorded. 163 unique source findings are staged across 521 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:


## Native API/UI pass: native-api-ui-093

Checkpoint UTC: 2026-10-05T21:20:08.806Z. Original 1,250: 853 closed/consolidated, 397 retained. Entire ledger: 1412 rows, 972 closed and 440 open (325 assessment, 115 qualification).

Validate decoded preview metadata at native JSONB persistence and publish only after cache warming; retain ordinary retry errors and safe expiration handling.

- UF-PREVIEW-DECODED-PERSISTENCE: Validate decoded preview fields through both direct changesets and create before JSONB writes, preserving signed identifiers and retained good cards. 39 regression cases added. Scoped qualification passed: 63 tests; evidence: native-093-qualification.json.
- UF-PREVIEW-CACHE-PUBLICATION: Warm the committed preview before streaming, use persisted fields for expiry, keep disabled streaming disabled, and preserve retryable failures without publication or invalid-expiry exceptions. 11 regression cases added. Scoped qualification passed: 63 tests; evidence: native-093-qualification.json.

Canonical source and changelog hashes are recorded. 165 unique source findings are staged across 528 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:


## Native API/UI pass: native-api-ui-094

Checkpoint UTC: 2026-10-05T21:54:28.161Z. Original 1,250: 853 closed/consolidated, 397 retained. Entire ledger: 1412 rows, 972 closed and 440 open (324 assessment, 116 qualification).

Complete the native podcast duration path by preserving RSS/Atom audio enclosures, typed media and same-object timing corrections; simplify flagged target resolver owners without lowering strict gates.

- UF-PODCAST-RSS-MATERIALIZATION: Preserve playable podcast media and bounded optional timing from RSS/Atom through object persistence and rendering, with duplicate-free legacy refresh and explicit URL controls. 54 regression cases added. Scoped qualification passed: 58 tests; evidence: native-094-qualification.json.

Canonical source and changelog hashes are recorded. 166 unique source findings are staged across 533 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:


## Native API/UI pass: native-api-ui-095

Checkpoint UTC: 2026-10-05T22:15:07.691Z. Original 1,250: 853 closed/consolidated, 397 retained. Entire ledger: 1412 rows, 972 closed and 440 open (324 assessment, 116 qualification).

Implemented shared social-status readiness from the Pixelfed partial-discovery comparison and repaired modern server-filter match loss in the same selector. Exact original code reproduced 13 failures; 46 scoped tests (28 new, 18 controls) and zero-warning strict lint passed. Backend serialization/visibility assessment remains open; this is not full release qualification or deployment.

- native-shared-status-author-and-boost-hydration: Require identified authors and loaded boosted originals before exposing a renderable social status; retain pending references and existing Worlds hydration/fallback recovery. 24 regression cases added. Scoped qualification passed: 46 tests; evidence: native-095-before-manifest.json, native-095-qualification.json, native-095-baseline-1-results/result.json, native-095-green-results/result.json, native-095-lint-1-results/result.json.
- native-modern-server-filter-match-preservation: Retain normalized V2 server filter matches from the displayed original instead of clearing them when the legacy client filter API is absent. 4 regression cases added. Scoped qualification passed: 46 tests; evidence: native-095-before-manifest.json, native-095-qualification.json, native-095-baseline-1-results/result.json, native-095-green-results/result.json, native-095-lint-1-results/result.json.

Canonical source and changelog hashes are recorded. 168 unique source findings are staged across 537 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Pixelfed d2435551: backend discovery serialization and block/visibility boundaries still require direct native comparison; FE readiness and filter preservation are proven scoped repairs, not authorization evidence.

## Native API/UI pass: native-api-ui-096

Checkpoint UTC: 2026-10-05T22:54:26.496Z. Original 1,250: 853 closed/consolidated, 397 retained. Entire ledger: 1412 rows, 972 closed and 440 open (323 assessment, 117 qualification).

Completed the Pixelfed-inspired native discovery backend association comparison: three scoped repair findings, 26 new regressions and seven controls pass; strict checks and warning-clean compile pass without additional build trees.

- native-096-discovery-publication-visibility: Exclude known private, blocked, inactive, invisible and Tombstone publications rather than leaking metadata-only fallback cards. 9 regression cases added. Scoped qualification passed: 33 tests; evidence: native-096-qualification.json.
- native-096-authoritative-status-references: Replace provider status IDs with verified local references, clear conflicting wire aliases, and avoid associating unrenderable missing-author statuses while preserving standalone catalogue records. 13 regression cases added. Scoped qualification passed: 33 tests; evidence: native-096-qualification.json.
- native-096-discovery-identifier-boundary: Keep malformed UTF-8, NUL-bearing, credential-bearing and unbounded identifiers away from canonical SQL lookup and strip unusable identifier strings from JSON results. 4 regression cases added. Scoped qualification passed: 33 tests; evidence: native-096-qualification.json.

Canonical source and changelog hashes are recorded. 171 unique source findings are staged across 541 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native discovery provider-query validation still needs direct malformed-input and controller error-boundary tests.
- Native catalogue metadata and instance-wide moderation policy require a separate assessment; provider totals remain advisory.

## Native API/UI pass: native-api-ui-097

Checkpoint UTC: 2026-10-05T23:40:32.793Z. Original 1,250: 853 closed/consolidated, 397 retained. Entire ledger: 1412 rows, 972 closed and 440 open (322 assessment, 118 qualification).

Implemented the Pixelfed-inspired boosted-original media-policy repair in both native renderers: 19 new regressions and 12 controls pass; six exact-original failures establish the defect; scoped six-file strict lint passes.

- native-097-boost-media-policy-state: Reset stale revealed media immediately when the original warning, sensitivity, review visibility, identity or reader preference changes, while preserving reveals across unrelated body edits. 19 regression cases added. Scoped qualification passed: 31 tests; evidence: native-097-qualification.json.

Canonical source and changelog hashes are recorded. 172 unique source findings are staged across 548 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Deprecated componentWillMount in a legacy mounted renderer component named cu; source ownership remains unestablished.
- Missing React child key during legacy body-edit rendering; source ownership remains unestablished.
- NeoDB author-handle comparison still needs native Worlds and notification consumers; generic Account controls alone do not close it.
- Discourse code-paste and upload completion/cancellation comparisons remain open; no behavioral changes were made for them.
- Gancio shared direct dependency versions were compared, but ESLint major/plugin compatibility and transitive dependency/security assessment remain open.
- Both Iceshrimp.NET primary patch recovery attempts were rejected as non-diff content; neither missing-source row is treated as reviewed.

## Native API/UI pass: native-api-ui-098

Checkpoint UTC: 2026-10-06T00:05:13.753Z. Original 1,250: 854 closed/consolidated, 396 retained. Entire ledger: 1412 rows, 973 closed and 439 open (320 assessment, 119 qualification).

Completed two native Discourse workflow comparisons: three upload/resource repairs, 35 new regressions and five real clipboard contracts; all 95 focused tests and nine-file strict lint pass. Exact original source fails three selected behavior assertions.

- native-098-upload-terminal-settlement: Await upload/processing completion, settle metadata and protocol failures exactly once, propagate cancellation, bound pending polling and validate attachment result identity. 16 regression cases added. Scoped qualification passed: 95 tests; evidence: native-098-qualification.json.
- native-098-draft-upload-ownership: Invalidate discarded or redrafted transfer callbacks without invalidating text/emoji edits or sibling completion; abort action-owned transfers and aggregate batch progress. 9 regression cases added. Scoped qualification passed: 95 tests; evidence: native-098-qualification.json.
- native-098-video-probe-resource-release: Release local video blob URLs, listeners and decoders on completion, failure, cancellation, timeout and failed cleanup while retaining Infinity metadata detection. 10 regression cases added. Scoped qualification passed: 95 tests; evidence: native-098-qualification.json.

Canonical source and changelog hashes are recorded. 175 unique source findings are staged across 558 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native raw ownership reset/redraft transfers are covered by the new real reducer tests, not claimed as an exact-original API baseline.
- Consolidated dependency/security, type, lint/test, build, matrix, HA deployment and full browser-soak gates remain open.
- The two retained legacy renderer warnings from checkpoint 097 remain source-ownership investigations.
- Owned staging cleanup remains pending after tool-policy rejection; no alternative deletion method was attempted.

## Native API/UI pass: native-api-ui-099

Checkpoint UTC: 2026-10-06T00:33:59.180Z. Original 1,250: 856 closed/consolidated, 394 retained. Entire ledger: 1412 rows, 975 closed and 437 open (317 assessment, 120 qualification).

Completed three NeoDB native comparisons: two actor-identity repairs with 34 new scoped cases; all 50 FE and five BE cases pass, strict eight-file FE lint and two-file BE Credo/format/warnings-as-errors pass. Exact originals fail three FE and four BE behavior assertions. Two catalogue layout comparisons have no equivalent native defect; no speculative layout rewrite was made.

- native-099-notification-actor-identity: Expose human protocol addresses beside ambiguous notification display names while preserving grouping, internal profile routes and actorless system messages. 14 regression cases added. Scoped qualification passed: 55 tests; evidence: native-099-qualification.json.
- native-099-cached-cultural-actor-identity: Carry reviewer/collection-owner handles through the existing cached-user batch, preserve them in fallback bylines, retain old API compatibility and reject malformed addresses without losing reviews; blank cached names use the acct. 20 regression cases added. Scoped qualification passed: 55 tests; evidence: native-099-qualification.json.

Canonical source and changelog hashes are recorded. 177 unique source findings are staged across 568 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Consolidated dependency/security, type, lint/test, build, matrix, HA deployment and full browser-soak gates remain open.
- The two retained legacy renderer warnings from checkpoint 097 remain source-ownership investigations; banner-body stubs are not a resolution of those signals.
- Owned staging cleanup remains pending after tool-policy rejection; no alternative deletion method was attempted.

## Native API/UI pass: native-api-ui-100

Checkpoint UTC: 2026-10-06T01:10:24.927Z. Original 1,250: 857 closed/consolidated, 393 retained. Entire ledger: 1412 rows, 976 closed and 436 open (316 assessment, 120 qualification).

Three notification lifecycle repairs implemented and scoped-qualified: 75 passing tests including 36 new regressions, eight-file strict lint and seven original-code behavioral failures. Applied the Discourse fixture-specificity lesson; announcement, follow-request navigation and name-policy comparisons remain explicitly open.

- native-100-acknowledged-notification-read-boundaries: Server-acknowledged markers, exact decimal IDs, home-marker isolation and duplicate-safe unread state retain retries and legacy Pleroma read compatibility. 19 regression cases added. Scoped qualification passed: 75 tests; evidence: native-100-qualification.json.
- native-100-session-owned-notification-operations: Account URL/token ownership and fetch generations prevent old fetch, marker, clear or confirmation operations from changing the next session or restoring cleared contents. 11 regression cases added. Scoped qualification passed: 75 tests; evidence: native-100-qualification.json.
- native-100-notification-page-readiness-and-controls: Credential hydration triggers the first fetch; follow requests respect scope, hidden raw contents retain mailbox controls and replaced pagination debounces are disposed. 6 regression cases added. Scoped qualification passed: 75 tests; evidence: native-100-qualification.json.

Canonical source and changelog hashes are recorded. 180 unique source findings are staged across 573 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Complete announcement workflow equivalence, follow-request navigation attention/count parity and operator-controlled name-redaction comparisons; these rows remain open.
- Consolidated dependency/vendor/security, type, lint/test, build, federation matrix, B-to-A HA deployment and full ten-minute browser/backend-soak gates remain open.
- The retained checkpoint097 legacy renderer warnings remain source-ownership investigations; stubbed page/body tests do not resolve them.
- Owned staging cleanup remains pending after its tool-policy rejection; no alternative deletion method was attempted.

## Native API/UI pass: native-api-ui-101

Checkpoint UTC: 2026-10-06T01:51:26.826Z. Original 1,250: 857 closed/consolidated, 393 retained. Entire ledger: 1412 rows, 976 closed and 436 open (314 assessment, 122 qualification).

Four native notification workflow repairs scoped-qualified: 153 passing tests, a final six-case overlapping navigation retest, strict lint on 17 files plus the final test correction, and nine original-source behavioral failures. Announcement access and pending follow attention implementations move two rows to qualification, not global completion. Only ten changed-file preimages totaling 119116 bytes were retained; no full tree copies or rebuilds.

- native-101-session-owned-follow-request-pages: Follow-request fetches wait for credentials/scopes, coalesce overlapping requests and ignore replaced-session or superseded-page responses. 18 regression cases added. Scoped qualification passed: 153 tests; evidence: native-101-qualification.json.
- native-101-shared-pending-follow-attention: Desktop, mobile, menu and browser indicators share pending-request attention without counting the same follow-request notification twice; notification-only tokens retain a scoped fallback. 14 regression cases added. Scoped qualification passed: 153 tests; evidence: native-101-qualification.json.
- native-101-notification-announcement-access: The native announcement panel can be opened from an empty notification mailbox and closes across account ownership changes; unsupported backends omit the control. 8 regression cases added. Scoped qualification passed: 153 tests; evidence: native-101-qualification.json.
- native-101-account-switcher-root-keys: Account-switcher mapper keys belong to the returned Link elements; a regression opens the switcher and checks the genuine React key diagnostic. 1 regression cases added. Scoped qualification passed: 153 tests; evidence: native-101-qualification.json.

Canonical source and changelog hashes are recorded. 184 unique source findings are staged across 586 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify the real announcement panel empty/loading/error/mobile workflow and full backend mutation permissions; stubbed page-body tests do not prove those.
- Complete the operator-controlled name-redaction comparison for Discourse dc24a92d9d4209e45756917b546c4f84f3078da1.
- Consolidated dependency/vendor/security, type, lint/test, build, federation matrix, B-to-A HA deployment and full ten-minute browser/backend-soak gates remain open.
- Checkpoint097 legacy renderer warnings remain separate source investigations, not implicitly repaired by the account-switcher key fix.
- Owned staging cleanup remains pending after its tool-policy rejection; no alternate deletion mechanism was attempted.

## Native API/UI pass: native-api-ui-102

Checkpoint UTC: 2026-10-06T02:02:02.412Z. Original 1,250: 859 closed/consolidated, 391 retained. Entire ledger: 1412 rows, 978 closed and 434 open (311 assessment, 123 qualification).

Three comparisons resolved to one scoped-qualified native modal repair and two contract-specific exclusions. Forty-two focused tests pass, including seven new modal cases; strict lint is clean on both changed FE files, and both padding regressions fail against frozen original code. One 11461-byte owner preimage was retained with no full-tree copies or rebuilds. Actual WebKit touch scrolling and all consolidated release/deployment gates remain pending.

- native-102-modal-padding-hit-testing: The modal padding receives touch input and dismisses only direct background clicks, retaining nested controls, captcha enforcement and unfinished-draft confirmation. 7 regression cases added. Scoped qualification passed: 42 tests; evidence: native-102-qualification.json.

Canonical source and changelog hashes are recorded. 185 unique source findings are staged across 588 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify actual WebKit/iOS modal touch scrolling and dismissal in the full browser workflow; jsdom class/event tests do not prove device behavior.
- If a future operator name-suppression policy is introduced, enforce it consistently at API serialization rather than only hiding frontend text.
- Consolidated types/dependency/vendor/security/tests/lint/build/matrix gates, pending079/091/092 migration/cache checks, immutable FE artifact, B-to-A HA deployment and every accessible-page ten-minute browser/backend soak remain incomplete.
- Owned staging cleanup remains pending after its earlier tool-policy rejection; no alternate deletion method was attempted.

## Native API/UI pass: native-api-ui-103

Checkpoint UTC: 2026-10-06T02:22:27.411Z. Original 1,250: 865 closed/consolidated, 385 retained. Entire ledger: 1412 rows, 984 closed and 428 open (305 assessment, 123 qualification).

Six complete primary comparisons resolved through the existing native Playwright selection, atomic input, acknowledgement, one-shot mutation and modal-compose contracts. Two additional source repairs strengthen browser warning/WebSocket failure detection and bound disposable build copies/cleanup status. Nineteen focused tests pass with a final overlapping nine-case contract retest; scoped strict CommonJS lint is clean on three files, and eleven assertions fail against frozen originals. Only two changed-owner preimages totaling 44244 bytes were retained; Docker/builds were mocked and tiny fixtures cleaned. Consolidated release qualification and deployment remain incomplete.

- native-103-browser-warning-and-websocket-signals: The shared browser workflow contract records warnings and WebSocket failures, keeps expected-console allowances error-only, and reports both signal classes in a successful result. A pre-existing unused inspection callback argument is explicitly marked without disabling lint. 9 regression cases added. Scoped qualification passed: 19 tests; evidence: native-103-qualification.json.
- native-103-disposable-build-resource-boundaries: Canonicalized output boundaries prevent recursive source copies; tar excludes Git metadata, copy failures stop before Docker, cleanup/ownership failures propagate and original build failures retain precedence. 10 regression cases added. Scoped qualification passed: 19 tests; evidence: native-103-qualification.json.

Canonical source and changelog hashes are recorded. 187 unique source findings are staged across 593 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Run real isolated native matrix lanes and browser soak with the stricter warning/WebSocket contract; mocked hook/control-flow tests do not establish a live human-workflow pass.
- Consolidated BE/FE lint/types/dependency/vendor/security/tests/build gates, pending079/091/092 migration/cache checks, immutable FE artifact and B-to-A HA deployment remain incomplete.
- Complete every accessible authenticated/anonymous page ten-minute browser/backend soak, including real WebKit modal touch qualification.
- Historical owned staging cleanup remains pending after the earlier tool-policy rejection; only this invocation tiny test fixtures were removed, with physical-parent and ownership-marker guards.

## Native API/UI pass: native-api-ui-104

Checkpoint UTC: 2026-10-06T02:45:47.854Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (302 assessment, 124 qualification).

Read four complete Fedify primaries. Fixed durable ActivityPub handoff acknowledgement with 12 focused regressions, strict Credo, formatting and warning-clean compile; original code fails eight checks. Closed the native single-response completion comparison and linked the changelog-only quote row to its retained runtime comparison. Bridged AT Protocol quote hydration, global qualification and deployment remain open. Reused existing QA; one 42,110-byte source preimage and no build-tree or database backup copies.

- native-104-durable-inbox-handoff-acknowledgement: Incoming ActivityPub is acknowledged only after successful durable handoff; queue rejection is retryable and cannot trigger follower synchronization prematurely. Existing uniqueness conflicts remain accepted and queue diagnostics omit private payloads. 12 regression cases added. Scoped qualification passed: 12 tests; evidence: native-104-qualification.json.

Canonical source and changelog hashes are recorded. 188 unique source findings are staged across 595 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Complete native bridged at:// scalar quote canonicalization, optional missing-target fallback and authorization comparisons without weakening ObjectID actor/object validation.
- Qualify durable inbox rejection through the real router and full federation matrix; direct controller/Federator fault injection is scoped evidence only.
- Complete retained native comparisons, consolidated strict tests/types/lint/build, compatible dependency/vendor security gates, immutable FE artifact, B-to-A HA deployment including pending079/091/092 migration/cache gates, and ten-minute page/backend soaks.
- Resolve retained097 renderer warning findings. Historical097 staging cleanup remains policy-rejected; no alternate deletion was attempted.

## Native API/UI pass: native-api-ui-105

Checkpoint UTC: 2026-10-06T03:17:25.122Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (301 assessment, 125 qualification).

Implemented the retained Fedify native quote comparison rather than rereading its primary. Native scalar and supported quote Link references now reconcile to mapped AP objects; optional missing/transient targets preserve the post; canonical fields and withdrawals prevent shadow lookups; SDK percent-encoding is decoded only in bounded optional quote context. Forty-three focused tests, strict Credo, formatting and warning-clean compile pass. Original evidence distinguishes 19 behavior failures from one corrected harness expectation. One small source preimage, existing QA reused, no full backups/build copies. Global qualification and deployment remain open.

- native-105-optional-native-quote-reconciliation: Reconcile scalar, legacy-alias and supported Link native quotes without losing the main post on an optional miss; preserve canonical/withdrawal precedence and keep identity and mandatory reference boundaries strict. 39 regression cases added. Scoped qualification passed: 43 tests; evidence: native-105-qualification.json.

Canonical source and changelog hashes are recorded. 189 unique source findings are staged across 598 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify native quote reconciliation through the real signed router, Update permission/immutability pipeline, private quote and consent/revocation cases, protocol matrix and ordinary FE quoted-status workflows.
- Optional unresolved native quote metadata can be omitted after validation; no deferred quote backfill or automatic late hydration is claimed. Compare that lifecycle before declaring it complete.
- Complete remaining native assessments, consolidated tests/types/lint/build, compatible dependency and vendored security gates, immutable FE build, B-to-A HA deployment with pending079/091/092 migration/cache gates, and authenticated/anonymous ten-minute page/backend soaks.
- Retained097 renderer warnings and policy-rejected historical staging cleanup remain open. No alternate cleanup or full source/build/database backup was attempted.

## Native API/UI pass: native-api-ui-106

Checkpoint UTC: 2026-10-06T03:44:43.661Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (299 assessment, 127 qualification).

Implemented three native quote-consent repairs from complete Pixelfed and WordPress primary comparisons: terminal revoked grants, durable/error-propagating response handoffs, and current-stamp revocation under lock. Original source failed 13 of 17 new cases; patched source passes 36 lifecycle/regression tests with formatting and warning-as-error compile. Strict analysis remains explicit: 35 issues, exit 10. No disabled rules, full backups, build copies or production content. Canonical BE/FE changelogs aligned; global qualification and deployment remain open.

- native-106-terminal-quote-revocation: Preserve revoked grants against repeat requests and all stale default transitions, without banning independent quoting objects. 8 regression cases added. Scoped qualification remains pending.
- native-106-durable-quote-response-handoff: Propagate verification insertion and quote response errors through side effects and the activity pipeline; accept existing unique jobs. 5 regression cases added. Scoped qualification remains pending.
- native-106-current-stamp-revocation-binding: Bind a revocation to the current stamp under lock; keep duplicate revocations harmless and malformed documents ordinary errors. 4 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 192 unique source findings are staged across 601 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Resolve remaining strict findings in SideEffects using native helpers and behavioral regressions, without suppressing rules or assuming every diagnostic is newly introduced. Detailed current report is native-106-green-fixed-results/strict-issues.json.
- Qualify quote consent through the real signed inbox/router, pre-publication third-party handshake, superseded request/target changes, private quote visibility, bounded target-delete/non-follower delivery and the federation matrix plus ordinary FE workflows.
- Complete retained native assessments, consolidated tests/types/lint/build, compatible dependency/vendor security, immutable FE build, B-to-A HA deployment with pending079/091/092 migration/cache gates, and all authenticated/anonymous ten-minute page/backend soaks.
- Retained097 renderer warnings and policy-rejected historical staging cleanup remain open; no alternate cleanup or full source/build/database backup was attempted.

## Native API/UI pass: native-api-ui-107

Checkpoint UTC: 2026-10-06T04:01:43.680Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (299 assessment, 127 qualification).

Resolved all 35 retained SideEffects strict findings without disabling rules. Extracted explicit announcement, collection, creation, update and chat boundaries while preserving validation and deferred delivery. Found and repaired the visible-quote deletion operand bug: the parent counter now receives its URI, not true. Original owner failed two of fourteen new cases; 98 focused cases and complete scoped strict/format/warning-as-error gates pass. Checkpoint106 quote regressions rerun, both canonical changelogs aligned. Reused immutable original evidence and existing QA; global qualification and deployment remain open. No new upstream primary review is credited.

- native-106-terminal-quote-revocation: Preserve terminal revocation and independent quote relationships; prior strict SideEffects gate now resolved and quote regressions rerun. 8 regression cases added. Scoped qualification passed: 98 tests; evidence: native-107-qualification.json.
- native-106-durable-quote-response-handoff: Durable and retriable quote responses retain their error propagation and same-ID redelivery coverage after the shared side-effect refactor. 5 regression cases added. Scoped qualification passed: 98 tests; evidence: native-107-qualification.json.
- native-106-current-stamp-revocation-binding: Current-stamp binding and locked stale-delete protection retain their regression coverage after the strict shared-owner cleanup. 4 regression cases added. Scoped qualification passed: 98 tests; evidence: native-107-qualification.json.
- native-107-side-effect-boundaries-and-quote-counter: Repair quote deletion counters and make shared announcement, collection, creation, update and chat effects strict-clean while retaining ordered ownership, origin checks and deferred streaming. 14 regression cases added. Scoped qualification passed: 98 tests; evidence: native-107-qualification.json.

Canonical source and changelog hashes are recorded. 193 unique source findings are staged across 603 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Checkpoint106 shared-owner strict failures are resolved by zero-issue checkpoint107 analysis and rerun quote regressions; its signed-router, private quote, pre-publication handshake, worker, peer-matrix and FE workflow requirements remain open.
- Audit and, where necessary, reconcile historical quote counters affected by the old deleted-quote boolean operand using bounded indexed work; prevention is proven, historical production repair is not claimed.
- Resume the retained native comparisons, then consolidated tests/types/lint/build, compatible dependency/vendor security, immutable FE build, B-to-A HA deployment with pending079/091/092 migration/cache gates, and all authenticated/anonymous ten-minute browser/backend soaks.
- Retained097 renderer warnings and policy-rejected historical staging cleanup remain open; no alternate deletion or full source/build/database backup was attempted.

## Native API/UI pass: native-api-ui-108

Checkpoint UTC: 2026-10-06T04:30:34.728Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (297 assessment, 129 qualification).

Completed two native comparisons from three peer patches. Added final websocket audience authorization for status updates and edits, and the missing hashtag-cap API response. Final unchanged originals fail 15 of 27 new cases without harness-only failures; patched owners pass 124 focused cases plus the separately repaired conversation-deletion case, and 70 strict checks across all five touched source/test files with no issues. The inherited erratic exclusion is removed; no covered case is left unqualified in this batch. WriteFreely creation-quota work remains assessment-open. No FE runtime edit, full release qualification or deployment is claimed.

- native-108-stream-render-audience-enforcement: Apply existing envelope/object audience permissions at the final update/edit renderer, independently of subscription access and containment opt-outs; retain authorized delivery and observe an unfollow. 23 regression cases added. Scoped qualification passed: 125 tests; evidence: native-108-qualification.json.
- native-108-hashtag-cap-api-contract: Document the existing cap response and prove real-route idempotence and slot recovery without adding another quota or lock. 4 regression cases added. Scoped qualification passed: 125 tests; evidence: native-108-qualification.json.

Canonical source and changelog hashes are recorded. 195 unique source findings are staged across 608 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Continue retained native comparisons; WriteFreely500a04e creation quota is still assessment-open. Guarded native creation evidence is in native-108-qualification.json; no new primary or implementation credit should be inferred beyond the two recorded comparisons.
- Prove competing last-slot hashtag follows with separate database connections before closing the retained atomic-quota qualification.
- Audit/reconcile historical visible quote counters affected by the checkpoint107 delete operand bug; no live counter repair is claimed.
- Complete consolidated tests, strict BE/FE lint/types/build, latest compatible dependency and vendored-security review, full peer matrix, immutable FE artifact, B-to-A deployment with pending079/091/092 migration/cache gates, and every accessible page ten-minute browser/backend soak.
- The former erratic direct-conversation deletion case now passes separately with bounded streamer synchronization and stronger payload checks; complete same-suite release qualification still remains required.
- Keep the full goal active. Historical097 cleanup was policy-rejected; do not bypass it or delete media/user backups.

## Native API/UI pass: native-api-ui-109

Checkpoint UTC: 2026-10-06T05:22:21.624Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (296 assessment, 130 qualification).

Implemented WriteFreely-inspired native local Group quota and atomic creation/setup handoff. 32 new plus 4 existing tests pass, strict70 checks on10 files clean, warnings-as-errors compile passes. Original constructor/controller fails18/32 cases; exact successful QA source restored. Full audit/release/matrix/deployment/browser/security work remains open; actual Nostr metadata publisher receipt contract is separately unresolved.

- native-109-local-group-atomic-admission-and-setup: Per-owner serialized local Group admission with validated quota, atomic owner/follow/counter/setup persistence, ordinary failure responses and authorized post-commit refresh without re-following. 32 regression cases added. Scoped qualification passed: 36 tests; evidence: native-109-qualification.json.

Canonical source and changelog hashes are recorded. 196 unique source findings are staged across 616 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Repair and prove actual Nostr metadata/admin publisher errors and durable relay handoff; Community.publish_metadata currently returns :ok for failed underlying publication operations.
- Complete retained native comparisons, consolidated BE/FE tests/types/strict lint/build, latest compatible dependency and vendored-security review, complete federation matrix, immutable FE artifact, rolling B-to-A deployment with pending079/091/092 migration/cache gates, and every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Historical visible quote counter consistency audit/repair from checkpoint107.
- Real separate-connection proof for competing last-slot followed hashtags.

## Native API/UI pass: native-api-ui-110

Checkpoint UTC: 2026-10-06T06:05:19.329Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (296 assessment, 130 qualification).

Implemented selected-signature coverage binding, restored legacy decoded-header synchronization and hardened bounded header/URI parsing. 29 new plus7 existing tests pass; strict70 checks on3 files and warnings-as-errors compile clean. Original synchronization owner fails11/29 identical regressions; exact qualified QA source restored and private PostgreSQL stopped. Three complete peer patches read, but block-sync privacy, Discourse artifact revocation and Fedify personal-inbox native comparisons remain open. Full release, matrix, security, deployment and browser gates remain incomplete.

- native-110-sync-selected-signature-coverage: Follower synchronization accepts coverage only from the selected verified RFC9421 signature format/label; other dictionary members cannot lend authority. 13 regression cases added. Scoped qualification passed: 36 tests; evidence: native-110-qualification.json.
- native-110-sync-legacy-decoded-header-contract: Restore verified legacy synchronization against the actual decoded header-name list contract, retaining binary adapter compatibility. 2 regression cases added. Scoped qualification passed: 36 tests; evidence: native-110-qualification.json.
- native-110-sync-bounded-nonraising-wire-parser: Enforce public header size/UTF8/complete boundaries and reject malformed ports, credentials and newline separators without raising. 14 regression cases added. Scoped qualification passed: 36 tests; evidence: native-110-qualification.json.

Canonical source and changelog hashes are recorded. 199 unique source findings are staged across 620 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Complete FEP-070c block-sync authentication, endpoint and private-block disclosure policy assessment. Exact reviewed Pixelfed service has no handleInboundHeaders method; do not copy the unresolved wire-up.
- Complete Discourse privacy-transition artifact revocation native comparison and Fedify personal-inbox signing identity comparison; both complete primary patches read but neither native comparison completed.
- Review follower-sync worker actor/URL uniqueness, temporary-failure snooze lifetime, reconciliation result propagation and full HTTP-plug selected-signer contract.

## Native API/UI pass: native-api-ui-111

Checkpoint UTC: 2026-10-06T07:07:52.477Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (295 assessment, 131 qualification).

Implemented ordered public audience withdrawal, canonical Create/HTML cache revocation and late serialized publication guards, including native/blind/embedded audience forms. 39 new plus30 existing tests pass; strict70 checks on7 files and warnings-as-errors compile clean. Original3 runtime owners fail24/39 identical regressions with0 fixture execution failures. Exact9-file qualified QA identity restored and private PostgreSQL stopped. Discourse native assessment advances to qualification, not closure; Fedify/Pixelfed and full release/matrix/deployment/browser gates remain incomplete.

- native-111-ordered-public-audience-withdrawal: Honor complete authorized public-grant withdrawal with ordered timestamps and no inferred re-publication, clearing stale hidden/native public grants. 14 regression cases added. Scoped qualification passed: 69 tests; evidence: native-111-qualification.json.
- native-111-derived-public-artifact-revocation: Synchronize author-owned Create recipient projections and embedded objects, invalidate all Create HTML aliases and request post-commit cache/search refresh. 10 regression cases added. Scoped qualification passed: 69 tests; evidence: native-111-qualification.json.
- native-111-late-serialized-publication-guard: Cancel pending public deliveries and revalidate late serialized Create/Update payloads against current object access, including native/blind/embedded audiences while retaining valid profiles, Deletes and restricted delivery. 15 regression cases added. Scoped qualification passed: 69 tests; evidence: native-111-qualification.json.

Canonical source and changelog hashes are recorded. 202 unique source findings are staged across 626 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify withdrawal through the full incoming/C2S pipeline and both HA cache domains; include notification failure rollback, delivery enqueue and anonymous fetch convergence.
- Audit historical withdrawn objects, Create envelopes, external search entries and public counters; repair boundedly without deleting media or user-owned backups.
- Qualify native custom-object and non-ActivityPub bridge audience transitions, real external search removal and all publication modules before release.

## Native API/UI pass: native-api-ui-112

Checkpoint UTC: 2026-10-06T08:03:21.318Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (294 assessment, 132 qualification).

Applied Fedify personal/shared identity lesson to native URL routing and durable worker identity. Personal inboxes require active local ownership; queued jobs recheck immutable identity and deferred final addressing; shared body nicknames cannot select a personal role. Safe cached actor redirects and signer-isolation proofs added.37 new plus185 existing tests pass, strict70 checks on7 files and warnings-as-errors compile clean. Original4 runtime owners fail25/37 identical regressions; exact10-file QA identity restored and private PostgreSQL stopped. Full deferred pipeline, remaining native comparisons and consolidated release/HA/browser qualification remain incomplete.

- native-112-personal-inbox-route-identity: Select personal delivery only from trusted URL parameters and reject cached remote, inactive or missing recipients in verified/deferred requests. 18 regression cases added. Scoped qualification passed: 222 tests; evidence: native-112-qualification.json.
- native-112-durable-personal-recipient-boundary: Preserve immutable personal recipient identity outside the activity JSON, fresh-check delayed and legacy recipients, enforce final deferred addressing and keep uniqueness recipient-specific; safely validate legacy Flake ID dumping before SQL. 13 regression cases added. Scoped qualification passed: 222 tests; evidence: native-112-qualification.json.
- native-112-safe-cached-actor-redirect: Reject malformed or credential-bearing cached remote actor URLs using non-raising URI validation, preserving valid canonical HTTP(S) query-bearing redirects. 3 regression cases added. Scoped qualification passed: 222 tests; evidence: native-112-qualification.json.

Canonical source and changelog hashes are recorded. 205 unique source findings are staged across 632 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify successful signed and forwarded personal delivery through the actual deferred worker and full incoming pipeline, including final canonical document addressing.

## Native API/UI pass: native-api-ui-113

Checkpoint UTC: 2026-10-06T09:01:35.542Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (294 assessment, 132 qualification).

Qualified actual deferred legacy/RFC9421 signatures and forwarded personal delivery, fixing parser digest-context loss and invalid modern signed-body admission, including historical retry body proof.21 new plus46 existing tests pass; strict70 checks on6 files, formatting and warnings-as-errors compile clean. Original4 runtime owners fail12/21 identical tests, including one explicitly recorded missing-context test assumption. Exact9-file QA identity restored and private PostgreSQL stopped. Reused one QA/build/dependency tree; zero full backups or production writes. Remaining comparisons and consolidated release/HA/browser gates remain open.

- native-113-deferred-parser-digest-context: Carry parser-produced request digest proof outside untrusted activity JSON and restore it for deferred legacy/RFC9421 verification without retaining another body; reject partial or malformed trusted metadata before key refresh. 0 regression cases added. Scoped qualification passed: 67 tests; evidence: native-113-qualification.json.
- native-113-invalid-signed-body-admission: Reject parser-invalid modern signed bodies before optimistic retry, prevent preauthenticated assigns bypassing that gate, and use server-computed historical digest evidence when old jobs lack explicit parser context. 0 regression cases added. Scoped qualification passed: 67 tests; evidence: native-113-qualification.json.

Canonical source and changelog hashes are recorded. 207 unique source findings are staged across 636 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Remaining retained native commit comparisons and full consolidated qualification

## Native API/UI pass: native-api-ui-114

Checkpoint UTC: 2026-10-06T09:51:26.027Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (294 assessment, 132 qualification).

Transferred conservative remote-state repair into native follower synchronization. Atomic selected-ID/state acceptance and stale deletion protect cancellation, replacement and concurrent decisions; recent removals snooze and incomplete jobs remain unique for their pending lifetime.16 new plus29 existing tests pass, strict70 checks on3 files and warnings-as-errors compilation clean. Original2 runtime owners fail10/16 with no execution exceptions, including both actual separate-connection row-lock races. Exact5-file QA identity restored; private PostgreSQL stopped. Native private block-sync endpoint/disclosure assessment remains open; no new FEP070c support or deployment claimed.

- native-114-conditional-follower-snapshot-mutations: Accept only the selected still-pending row and delete only the selected still-accepted stale row using atomic SQL predicates; do not recreate cancelled requests or overwrite replacement/concurrent states. Counters/events occur only for actual mutations. 0 regression cases added. Scoped qualification passed: 45 tests; evidence: native-114-qualification.json.
- native-114-protected-follow-removal-retry: Protect recent accepted follows from earlier snapshots, recheck skipped current state and snooze the existing job so quiet peers can eventually repair stale relationships; propagate mutation failures. 0 regression cases added. Scoped qualification passed: 45 tests; evidence: native-114-qualification.json.
- native-114-pending-lifetime-follow-repair-uniqueness: Keep the same actor/URL/digest repair unique throughout its incomplete lifetime, including snoozes longer than the former five-minute deduplication window. 0 regression cases added. Scoped qualification passed: 45 tests; evidence: native-114-qualification.json.

Canonical source and changelog hashes are recorded. 210 unique source findings are staged across 640 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Complete native private block-disclosure policy, actor-role, signed endpoint, authority-scoped pair, digest/complete-collection, authenticated bounded reconciliation, lifecycle and opt-in capability assessment before selecting or advertising FEP070c support.

## Native API/UI pass: native-api-ui-115

Checkpoint UTC: 2026-10-06T10:43:34.350Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (294 assessment, 132 qualification).

Native block lifecycle now commits cleanup and storage together, evicts both account caches on transaction exit, propagates incoming Block/Undo errors and returns normal missing-actor errors.17 new and46 existing tests pass; original2 runtime owners fail12/17. Formatting and warnings-as-errors compilation pass. Strict70 checks on3 files retain44 original User diagnostics with identical identities and no additions; strict/global qualification remains failed and pending. Exact3-file QA identity restored and private PostgreSQL stopped. No private block-sync support or production deployment claimed.

- native-115-atomic-block-cleanup: Apply follow and subscription cleanup, counters, read acknowledgement and block storage in one transaction, propagate failures and evict cached identities even when nested rollback unwinds the function. 9 regression cases added. Scoped qualification remains pending.
- native-115-block-failure-contracts: Propagate incoming global Block and Undo failures; return normal errors for missing cached block actors instead of success, nil or function-clause exceptions, preserving scoped moderation behavior. 8 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 212 unique source findings are staged across 642 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Finish native private block-sync disclosure provenance, legacy policy, managed/bridged actor roles, verified authority, endpoint, scoped digest pairs, complete snapshots, bounded reconciliation, lifecycle and opt-in capability assessment/implementation.
- Repair all 44 retained User module strict diagnostics before global release qualification; no suppression or passing strict gate is claimed.
- Complete remaining native comparisons, full tests/lint/types, compatible dependency and vendor-security gates, matrix, retained migration/cache gates, B-to-A deployment and all accessible page ten-minute browser/backend soak.
- Qualify cross-node cache convergence and concurrent follow creation at the native block boundary; this batch proves local rollback and error contracts, not those wider invariants.

## Native API/UI pass: native-api-ui-116

Checkpoint UTC: 2026-10-06T11:13:36.242Z. Original 1,250: 867 closed/consolidated, 383 retained. Entire ledger: 1412 rows, 986 closed and 426 open (294 assessment, 132 qualification).

Resolved all44 retained original User strict diagnostics with contract-preserving helpers, aliases and query composition. Full User215 plus63 block/side-effect tests pass:278 total. Strict70 configured checks on the changed User owner, zero issues; formatting and warnings-as-errors compile clean. Two unchanged115 owners retain exact clean strict identities. Exact5-file tested QA identity and stopped private PostgreSQL directly confirmed. No new runtime finding, repeated commit closure, private block-sync capability or deployment claimed.

- native-115-atomic-block-cleanup: Apply follow and subscription cleanup, counters, read acknowledgement and block storage in one transaction, propagate failures and evict cached identities even when nested rollback unwinds the function. 9 regression cases added. Scoped qualification passed: 278 tests; evidence: native-115-qualification.json, native-116-qualification.json.
- native-115-block-failure-contracts: Propagate incoming global Block and Undo failures; return normal errors for missing cached block actors instead of success, nil or function-clause exceptions, preserving scoped moderation behavior. 8 regression cases added. Scoped qualification passed: 278 tests; evidence: native-115-qualification.json, native-116-qualification.json.

Canonical source and changelog hashes are recorded. 212 unique source findings are staged across 643 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-117

Checkpoint UTC: 2026-10-06T11:44:13.782Z. Original 1,250: 871 closed/consolidated, 379 retained. Entire ledger: 1412 rows, 990 closed and 422 open (290 assessment, 132 qualification).

Compared four retained NIP39/86 owners and implemented one signed-profile gap: Bluesky/Discord claims plus safe proof links for all six providers, explicitly unverified and without feed activity.49 tests pass across six focused suites; original-owner control48/49 with the expected importer loss. Strict70 checks on the new parser/test pass; format and warnings-as-errors compile clean. Three full NIP86 patches are confirmed non-overlap, not implemented RPC features. Registry semantic comparison remains open. No deployment or global qualification claimed.

- native-117-nip39-external-proof-links: Preserve Bluesky/Discord signed identity claims, generate safe provider-specific proof links in standard profile fields, and keep claims unverified with no account merge, authority grant, timeline entry or notification. 10 regression cases added. Scoped qualification passed: 49 tests; evidence: native-117-qualification.json.

Canonical source and changelog hashes are recorded. 213 unique source findings are staged across 647 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Complete the retained Nostr event-registry semantic comparison, including kind21059 ephemeral gift wraps, without equating registry entries or generic kind classification with native feature support.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-118

Checkpoint UTC: 2026-10-06T12:52:31.049Z. Original 1,250: 871 closed/consolidated, 379 retained. Entire ledger: 1412 rows, 990 closed and 422 open (290 assessment, 132 qualification).

Implemented recipient/group relay read authorization, bounded multi-key NIP42 AUTH and live-only NIP59 kind21059 envelope validation. Three original-owner behavioral controls fail as intended; final59 tests across seven suites pass, with70 strict checks on three new files clean, formatting/WAE compilation clean and ten final QA/canonical hashes matching. No registry row closed:10040/33534/38000 and full private-envelope ingress/workflows remain open. FE runtime unchanged; both changelogs updated. No deployment or global qualification claimed.

- native-118-private-relay-reader-authorization: Authenticate connection-bound key sets and enforce recipient/private/hidden group read authority in stored, counted, local-live and trusted-cluster relay paths while preserving public traffic. 19 regression cases added. Scoped qualification passed: 59 tests; evidence: native-118-qualified-source-index.json, native-118-qualification.json.
- native-118-ephemeral-gift-wrap-boundary: Validate signed live-only NIP59 envelopes with bounded routing metadata and exactly one recipient; keep them ephemeral and out of persistent offline NIP17 chat projection. 2 regression cases added. Scoped qualification passed: 59 tests; evidence: native-118-qualified-source-index.json, native-118-qualification.json.

Canonical source and changelog hashes are recorded. 215 unique source findings are staged across 658 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Complete native assessment of registry kinds10040,33534,38000 and the end-to-end ephemeral/private-envelope workflow. The registry row remains open; validation/live callback evidence is not full ecosystem interoperability.
- Compare random outer-key private-envelope ingress and receive subscriptions with the existing writer/recipient approval boundary. AUTH is deliberately not a general publishing credential.
- Separate terminal invalid/unauthorized private-message failures from operational identity/storage/projection failures, and retain idempotent retry proof.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-119

Checkpoint UTC: 2026-10-06T13:56:28.977Z. Original 1,250: 871 closed/consolidated, 379 retained. Entire ledger: 1412 rows, 990 closed and 422 open (289 assessment, 133 qualification).

Completed native semantic comparisons for four registered Nostr kinds and implemented three private-message workflow repairs: recipient admission, operational retry/ack handling and stable committed-chat recovery. Three original-owner controls fail correctly; final75 tests across eight focused suites pass with16 new cases, warning/format gates clean and70 strict checks on the new test file clean. Six final QA/canonical hashes match; private PostgreSQL stopped. Registry moves to qualification, not closure. FE runtime unchanged; both changelogs updated. No global qualification or deployment claimed.

- native-119-private-envelope-recipient-admission: Admit and subscribe to native private envelopes only for active local chat recipients, while accepting bounded standard relay-hint and expiry metadata. 5 regression cases added. Scoped qualification passed: 75 tests; evidence: native-119-qualified-source-index.json, native-119-qualification.json.
- native-119-private-ingest-operational-recovery: Distinguish deterministic invalid/private-policy outcomes from operational key, actor, persistence and mapping failures; release failed queue dedup locks and preserve retries. 7 regression cases added. Scoped qualification passed: 75 tests; evidence: native-119-qualified-source-index.json, native-119-qualification.json.
- native-119-private-rumor-durable-projection: Use a verified sender/recipient/rumor digest to reuse committed chat objects across rewraps and unmapped-envelope retries; reject mismatched committed participants. 3 regression cases added. Scoped qualification passed: 75 tests; evidence: native-119-qualified-source-index.json, native-119-qualification.json.

Canonical source and changelog hashes are recorded. 218 unique source findings are staged across 662 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Enforce NIP17 recipient kind10050 inbox consent without falling back to public profile/discovery relays when no private inbox is advertised; qualify outbound retries, expiry and relay acknowledgements.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-120

Checkpoint UTC: 2026-10-06T14:42:21.005Z. Original 1,250: 871 closed/consolidated, 379 retained. Entire ledger: 1412 rows, 990 closed and 422 open (289 assessment, 133 qualification).

Implemented four native workflow repairs: explicit private inbox consent/destinations, safe omitted chat options, retryable inbox metadata persistence and durable signed-publish enqueue error propagation. Corrected original-owner controls reproduce five independent failures; final88 tests across nine suites pass with13 new cases, clean warning/format gates and70 strict checks on the new test file. Three exact QA/canonical hashes match; private PostgreSQL stopped. No new commit rows counted, registry remains qualification-pending. FE runtime unchanged; both changelogs updated. No global qualification or deployment claimed.

- native-120-private-inbox-consent: Use only advertised private inboxes, respect withdrawal/refusal and validate native readiness without public relay fallback. 5 regression cases added. Scoped qualification passed: 88 tests; evidence: native-120-qualified-source-index.json, native-120-qualification.json.
- native-120-private-chat-option-defaults: Handle omitted trusted-ingest markers as false; only explicit true bypasses outbound checks, avoiding ordinary chat request exceptions. 1 regression cases added. Scoped qualification passed: 88 tests; evidence: native-120-qualified-source-index.json, native-120-qualification.json.
- native-120-private-inbox-persistence-recovery: Keep lost inbox preference updates operational and retryable while malformed metadata remains terminal. 3 regression cases added. Scoped qualification passed: 88 tests; evidence: native-120-qualified-source-index.json, native-120-qualification.json.
- native-120-signed-publish-durable-enqueue: Propagate delivery insertion failures and defer local relay announcements until durable queue acceptance. 3 regression cases added. Scoped qualification passed: 88 tests; evidence: native-120-qualified-source-index.json, native-120-qualification.json.

Canonical source and changelog hashes are recorded. 222 unique source findings are staged across 664 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Implement safe foreign-relay NIP42 read authentication: the captured RelayConnection AUTH callback currently only logs a challenge. Authenticate only eligible active local private recipients, bind proofs to the actual relay/challenge, wait for matching AUTH OK and retry only auth-required subscriptions. Multiple authenticated keys are explicitly supported by the primary contract; no writer/group grants follow from authentication.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-121

Checkpoint UTC: 2026-10-06T15:21:23.965Z. Original 1,250: 871 closed/consolidated, 379 retained. Entire ledger: 1412 rows, 990 closed and 422 open (289 assessment, 133 qualification).

Implemented recipient-bound foreign private-relay authentication with challenge/acknowledgement correlation, multi-recipient proofs and bounded lifecycle/cancellation/policy guards. Three original callback controls fail; final118 tests across11 suites pass,26 new cases, real loopback wire and70 strict checks on two new files. Exact QA hashes and stopped private PostgreSQL independently proved. No new commit coverage, full qualification or deployment claimed; FE runtime unchanged and both release notes updated.

- native-121-foreign-private-relay-auth: Authenticate only eligible local private recipients to actual approved relay/challenge, wait for correlated acknowledgements and replay with bounded policy-aware cancellation/lifecycle handling. 26 regression cases added. Scoped qualification passed: 118 tests; evidence: native-121-qualified-source-index.json, native-121-qualification.json.

Canonical source and changelog hashes are recorded. 223 unique source findings are staged across 668 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-122

Checkpoint UTC: 2026-10-06T15:54:19.989Z. Original 1,250: 871 closed/consolidated, 379 retained. Entire ledger: 1412 rows, 990 closed and 422 open (286 assessment, 136 qualification).

Reviewed four authored upstream UI/filter patches. Implemented three native repairs for bounded duplicate-safe pagination, capability/authenticated desktop-mobile navigation parity, and configured-theme/route-boundary selection. Eight original controls fail; all30 focused tests and strict ESLint on ten affected files pass,22 new cases. Three comparisons move from assessment to qualification; Bonfire compound media/tag filters stay in assessment. No full release qualification, browser proof or deployment claimed.

- native-122-pagination-readiness: Coalesce automatic/manual next-page requests, block fetching placeholders and forward bounded early viewport padding while retaining explicit caller overrides. 11 regression cases added. Scoped qualification passed: 30 tests; evidence: native-122-qualification.json, native-122-green-fixed-results.json, native-122-strict-fixed-results.json.
- native-122-native-navigation-parity: Share supported/authenticated Worlds, Groups and Feeds availability across desktop/mobile and make Feeds directly reachable on mobile. 7 regression cases added. Scoped qualification passed: 30 tests; evidence: native-122-qualification.json, native-122-green-fixed-results.json, native-122-strict-fixed-results.json.
- native-122-theme-route-selection: Preserve configured black-theme navigation contrast and primary-color keyboard focus; select mobile sections by route boundaries rather than unrelated prefixes. 4 regression cases added. Scoped qualification passed: 30 tests; evidence: native-122-qualification.json, native-122-green-fixed-results.json, native-122-strict-fixed-results.json.

Canonical source and changelog hashes are recorded. 226 unique source findings are staged across 676 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Implement and qualify compound include/exclude media-type and tag filters where native Worlds feeds can use them. Bonfire2325 registers these distinct filters; existing typed family selection is not equivalent proof.
- Qualify actual Virtuoso early-pagination timing and native navigation/theme contrast in the consolidated browser gates. Mocked sentinel tests prove callback contracts and prop forwarding, not rendered pixel contrast or real scrolling.
- Review reused ScrollableList scroll-cache ownership: its existing empty-dependency cleanup captures the first scrollKey and index snapshot. The pagination identity latch is repaired here; cache-key lifecycle is not yet repaired by this batch.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-123

Checkpoint UTC: 2026-10-06T16:13:26.930Z. Original 1,250: 874 closed/consolidated, 376 retained. Entire ledger: 1412 rows, 993 closed and 419 open (286 assessment, 133 qualification).

Completed real loopback component qualification of the three native UI transfers: nineteen observations use actual CSS, navigation owners and Virtuoso at360/1280px. Original black contrast fails, current configured themes/focus pass; advance loading starts358px before the end, request reservations and supported/account visibility work. No browser warnings/errors or external/write requests. Three native component comparisons close; no new primary patches or source findings counted. Fixture compile-time omission corrected; production-template optimizer and generated PostCSS source diagnostics remain explicit global qualification work. No full application startup, CSP, route soak, release qualification or deployment claimed; all owned fixtures/profiles/caches removed.

- native-122-pagination-readiness: Coalesce automatic/manual next-page requests, block fetching placeholders and forward bounded early viewport padding while retaining explicit caller overrides. 11 regression cases added. Scoped qualification passed: 30 tests; evidence: native-122-qualification.json, native-122-green-fixed-results.json, native-122-strict-fixed-results.json, native-123-qualification.json, native-123b-browser-result.json.
- native-122-native-navigation-parity: Share supported/authenticated Worlds, Groups and Feeds availability across desktop/mobile and make Feeds directly reachable on mobile. 7 regression cases added. Scoped qualification passed: 30 tests; evidence: native-122-qualification.json, native-122-green-fixed-results.json, native-122-strict-fixed-results.json, native-123-qualification.json, native-123b-browser-result.json.
- native-122-theme-route-selection: Preserve configured black-theme navigation contrast and primary-color keyboard focus; select mobile sections by route boundaries rather than unrelated prefixes. 4 regression cases added. Scoped qualification passed: 30 tests; evidence: native-122-qualification.json, native-122-green-fixed-results.json, native-122-strict-fixed-results.json, native-123-qualification.json, native-123b-browser-result.json.

Canonical source and changelog hashes are recorded. 226 unique source findings are staged across 676 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Resolve the retained PostCSS generated-declaration source-provenance warning. Vite vite-url-rewrite warns on missing declaration.source.input.file even for URL-free declarations. Trace the producing plugin and preserve real imported asset origins rather than disabling or filtering the diagnostic.
- Implement and qualify compound include/exclude media-type and tag filters where native Worlds feeds can use them. Bonfire2325 registers these distinct filters; existing typed family selection is not equivalent proof.
- Review reused ScrollableList scroll-cache ownership: its existing empty-dependency cleanup captures the first scrollKey and index snapshot. The pagination identity latch is repaired here; cache-key lifecycle is not yet repaired by this batch.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-124

Checkpoint UTC: 2026-10-06T16:54:52.118Z. Original 1,250: 874 closed/consolidated, 376 retained. Entire ledger: 1412 rows, 993 closed and 419 open (286 assessment, 133 qualification).

Implemented and scoped-qualified bounded native include/exclude media-kind and hashtag query facets, explicit capability advertisement and stable filtered cursors. Actual root and attachment media shapes are classified without host-name guesses or duplicate SQL rows. All16 focused tests pass, including malformed cached data, MIME precedence, input bounds and different-user privacy isolation; format7, warnings-as-errors compilation and strict70 checks on3 new owners pass. Original API controls demonstrate2 actual feature failures, not3. Frontend controls, stream/cache integration, full owner/release gates and deployment remain pending; the Bonfire comparison stays open. Existing private QA/deps/build are reused; no full backup/build copies or production actions.

- native-124-native-feed-facets: Bounded native media/tag facets apply before query pagination, use declared media shapes, preserve viewer-aware visibility and all filtered cursor parameters, and advertise their API contract explicitly. 16 regression cases added. Scoped qualification passed: 16 tests; evidence: native-124-qualification.json, native-124-green-fixed2-parsed.json, native-124-baseline-parsed.json.

Canonical source and changelog hashes are recorded. 227 unique source findings are staged across 682 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Resolve the retained PostCSS generated-declaration source-provenance warning. Vite vite-url-rewrite warns on missing declaration.source.input.file even for URL-free declarations. Trace the producing plugin and preserve real imported asset origins rather than disabling or filtering the diagnostic.
- Complete frontend native-feed facet controls with explicit capability gating, URL and cache identity, preserved pagination parameters and equivalent incoming-stream filtering. Backend124 passes16 focused cases; native Bonfire local entity/mention IDs are not interchangeable with our hashtag names, and the full native workflow comparison remains open.
- Review reused ScrollableList scroll-cache ownership: its existing empty-dependency cleanup captures the first scrollKey and index snapshot. The pagination identity latch is repaired here; cache-key lifecycle is not yet repaired by this batch.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-125

Checkpoint UTC: 2026-10-06T18:37:09.991Z. Original 1,250: 874 closed/consolidated, 376 retained. Entire ledger: 1412 rows, 993 closed and 419 open (286 assessment, 133 qualification).

Implemented explicit-capability, configured-theme native facet controls with URL/REST/cache/stream predicate parity, deliberate Apply/Clear, older-backend degradation and viewer-scoped native timeline identity. Fixed root media classification, type-array native presentations and all9 SQL query owners; additive typed classifiers/indexes preserve old indexed functions during rolling upgrades. Scoped qualification passes33 frontend and29 backend cases, format20, WAE compile, FE strict12 and BE strict6/70 checks, including migration up/down/up and5 valid new indexes. No full source/dependency/build/backup copies or production writes. The follower-scoped live stream contract remains open, so the Bonfire row is not closed and global qualification/deployment are not claimed.

- native-124-native-feed-facets: Native media/tag facets now have real capability-gated themed controls, URL and pagination preservation, viewer-scoped cache identities, filtered empty states and equivalent client predicates; unsupported backends keep their prior API. 49 regression cases added. Scoped qualification passed: 62 tests; evidence: native-125-fixed5-be-parsed.json, native-125-fe-final-results.json, native-125-fe-strict-results.json, native-125-fe-final-owner-index.json, native-125-fixed5-be-input-identity.json.
- native-125-native-type-shape-discovery: Typed native discovery recognizes media/resource/review type sets and ActivityStreams IRIs across presentation, SQL feeds, catalogs and participation. Text/html Notes are not file media; Tombstone and publisher opt-outs stay excluded, bare Audio remains ineligible, and coordination namespaces survive base types. Additive classifiers leave old indexed definitions unchanged. 13 regression cases added. Scoped qualification passed: 29 tests; evidence: native-125-fixed5-be-parsed.json, native-125-fe-final-results.json, native-125-fe-strict-results.json, native-125-fe-final-owner-index.json, native-125-fixed5-be-input-identity.json.

Canonical source and changelog hashes are recorded. 228 unique source findings are staged across 704 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current native125 source passes33 FE and29 BE scoped tests, format20, WAE compilation and scoped strict lint. Full existing-owner types/strict tests, protocol/migration/concurrency qualification, dependencies/security, HA deployment and page soaks remain required.
- Before HA rollout, inspect live native index sizes/free space and qualify query plans and the additive typed migration on a representative data set. Retire superseded sparse native indexes only after both nodes use v2 and the bounded rollback window has ended; do not retain duplicate indexes indefinitely.
- Finish the native live-feed contract: signed-in Worlds currently uses the follower-scoped user stream while REST discovery can include other public native records. Preserve addressed private updates and connection ownership when adding full public native delivery; qualify edits moving into/out of facets, deletes and deduplication. Do not close the Bonfire comparison from predicate tests alone.
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Resolve the retained PostCSS generated-declaration source-provenance warning. Vite vite-url-rewrite warns on missing declaration.source.input.file even for URL-free declarations. Trace the producing plugin and preserve real imported asset origins rather than disabling or filtering the diagnostic.
- Review reused ScrollableList scroll-cache ownership: its existing empty-dependency cleanup captures the first scrollKey and index snapshot. The pagination identity latch is repaired here; cache-key lifecycle is not yet repaired by this batch.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-126

Checkpoint UTC: 2026-10-06T19:19:40.609Z. Original 1,250: 874 closed/consolidated, 376 retained. Entire ledger: 1412 rows, 993 closed and 419 open (285 assessment, 134 qualification).

Completed the retained native live-feed implementation: signed-in discovery subscribes to public and addressed user delivery, keeps shared per-store connection ownership, deduplicates queued IDs, reconciles edits/deletes within one feed, resolves current boosted originals for facets, and excludes boosted replies. Scope passes62 FE tests across9 suites with strict13 changed owners and79 BE delivery/API cases with distinct public/user receivers. Both canonical changelogs are updated. The already-reviewed Bonfire comparison moves to consolidated qualification, not closure; no additional primary patch was rereviewed. Full tests, types, strict/security/dependency/vendor gates, protocol/migration/concurrency qualification, HA deployment and ten-minute page soaks remain incomplete.

- native-126-public-viewer-feed-membership: Native discovery no longer loses public posts beyond follows, misreports shared socket state, or leaves stale edited/deleted/boosted records in selected facets. Anonymous streaming restrictions and ordinary timeline deletion behavior remain unchanged. 22 regression cases added. Scoped qualification passed: 141 tests; evidence: native-126-final-owner-index.json, native-126-fixed2-test-results.json, native-126-fixed2-strict.log, native-126-fixed2-tests-execution.json, native-126-fixed2-strict-execution.json, native-126-audience-be-parsed.json.

Canonical source and changelog hashes are recorded. 229 unique source findings are staged across 713 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Searched native feeds still use server-indexed refresh instead of client text matching. Qualify streamed search invalidation separately; this repair does not claim WebSocket coverage for indexed search views.
- Native126 public-plus-viewer subscriptions, scoped edit/delete membership, boost metadata and ownership pass62 FE cases with strict13 owners; separate BE socket receivers prove audience paths in79 cases. Full existing-owner types/strict tests, foreign socket wire, HA behavior, protocol/concurrency/migration qualification, dependencies/security and page soaks remain required.
- Before HA rollout, inspect live native index sizes/free space and qualify query plans and the additive typed migration on a representative data set. Retire superseded sparse native indexes only after both nodes use v2 and the bounded rollback window has ended; do not retain duplicate indexes indefinitely.
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Resolve the retained PostCSS generated-declaration source-provenance warning. Vite vite-url-rewrite warns on missing declaration.source.input.file even for URL-free declarations. Trace the producing plugin and preserve real imported asset origins rather than disabling or filtering the diagnostic.
- Review reused ScrollableList scroll-cache ownership: its existing empty-dependency cleanup captures the first scrollKey and index snapshot. The pagination identity latch is repaired here; cache-key lifecycle is not yet repaired by this batch.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-127

Checkpoint UTC: 2026-10-06T19:58:31.283Z. Original 1,250: 874 closed/consolidated, 376 retained. Entire ledger: 1412 rows, 993 closed and 419 open (285 assessment, 134 qualification).

Implemented metadata-only anonymous streaming grants/revocations and per-key list viewport ownership. All82 cases in12 explicitly required FE test files pass with no skips; strict4 changed owners pass. Both changelogs and a scoped BE audit note are updated. Gancio shared dependencies and the recovered305-block Wanderer aggregate advance to native assessment, not closure. Fedify expected-registration contracts are applied to scoped qualification only. Full release, security/dependency/vendor, foreign protocol/migration/concurrency, HA deployment and ten-minute page gates remain incomplete.

- native-127-streaming-capability-lifecycle: Anonymous public/local streaming is reconsidered when explicit metadata grants or revokes access without URL/token changes; unrelated local/public permissions remain separate. 3 regression cases added. Scoped qualification passed: 82 tests; evidence: native-127-final-owner-index.json, native-127-combined-manifest.json, native-127-combined-qualification.json, native-127-combined-test-results.json, native-127-combined-strict.log.
- native-127-scroll-key-ownership: Reused lists retain independently owned viewport records and keyed virtualizer lifetimes, save the departed cache key, and cancel delayed sampling without contaminating incoming or unkeyed lists. 3 regression cases added. Scoped qualification passed: 82 tests; evidence: native-127-final-owner-index.json, native-127-combined-manifest.json, native-127-combined-qualification.json, native-127-combined-test-results.json, native-127-combined-strict.log.

Canonical source and changelog hashes are recorded. 231 unique source findings are staged across 715 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native127 passes82 FE cases across12 exact required test files with no skips and strict4 changed owners. Real Virtuoso/browser route restoration, all existing-owner types/strict tests and full capability-refresh/socket/browser/HA qualification remain required.
- Complete Gancio shared dependency refresh: inspected Autoprefixer10.5.4/PostCSS8.5.26/esbuild0.28.1 trail peer10.6.0/8.5.28/0.28.2 owners; do not force ESLint10 while React plugin peers exclude it. Compare the full nested local graph and current advisories in consolidated qualification.
- Continue the recovered Wanderer305-block release aggregate from selected workflow evidence. Ten blocks are read, not the whole release; compare full UTC-day filtering, path/body authority, file-field validation and private list-share behavior with native owners before dispositions.
- Apply exact expected-registration and mandatory-skip policies to the full matrix/page qualification inventory; the twelve-file native127 focused manifest is not proof of those global inventories.
- Searched native feeds still use server-indexed refresh instead of client text matching. Qualify streamed search invalidation separately; this repair does not claim WebSocket coverage for indexed search views.
- Native126 public-plus-viewer subscriptions, scoped edit/delete membership, boost metadata and ownership pass62 FE cases with strict13 owners; separate BE socket receivers prove audience paths in79 cases. Full existing-owner types/strict tests, foreign socket wire, HA behavior, protocol/concurrency/migration qualification, dependencies/security and page soaks remain required.
- Before HA rollout, inspect live native index sizes/free space and qualify query plans and the additive typed migration on a representative data set. Retire superseded sparse native indexes only after both nodes use v2 and the bounded rollback window has ended; do not retain duplicate indexes indefinitely.
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Resolve the retained PostCSS generated-declaration source-provenance warning. Vite vite-url-rewrite warns on missing declaration.source.input.file even for URL-free declarations. Trace the producing plugin and preserve real imported asset origins rather than disabling or filtering the diagnostic.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.

## Native API/UI pass: native-api-ui-128

Checkpoint UTC: 2026-10-06T20:34:19.845Z. Original 1,250: 874 closed/consolidated, 376 retained. Entire ledger: 1412 rows, 993 closed and 419 open (283 assessment, 136 qualification).

Implemented forced profile refresh, identity-owned profile scroll state, truthful per-account serialized private-note autosave with dirty-draft preservation and explicit retry, and direct-message confidentiality wording. Compatible Autoprefixer/PostCSS/esbuild refresh reused the dependency tree.106 focused FE cases in17 exact files and11 strict owners pass;24 new cases. Both changelogs updated. Full release qualification, retained native comparisons, security/vendor/protocol/migration/cache/browser gates and HA deployment remain incomplete.

- native-128-compatible-css-toolchain-refresh: Refresh compatible shared CSS/build dependencies without forcing incompatible ESLint plugin majors. 0 regression cases added. Scoped qualification passed: 106 tests; evidence: native-128-scoped-qualification.json, native-128-qualification-manifest.json, native-128-fixed1-workflow-test-results.json, native-128-fixed1-workflow-strict.log, native-128-final-owner-index.json, native-128-notes-scoped-qualification.json, native-128-notes-manifest.json, native-128-notes-test-results.json, native-128-notes-strict.log, native-128-notes-final-owner-index.json, native-128-dependency-smoke.json.
- native-128-profile-force-refresh-ownership: Explicit profile refresh updates cached account, selected posts and applicable pins independently, reports partial failures and owns profile viewport/late feedback by identity. 9 regression cases added. Scoped qualification passed: 106 tests; evidence: native-128-scoped-qualification.json, native-128-qualification-manifest.json, native-128-fixed1-workflow-test-results.json, native-128-fixed1-workflow-strict.log, native-128-final-owner-index.json, native-128-notes-scoped-qualification.json, native-128-notes-manifest.json, native-128-notes-test-results.json, native-128-notes-strict.log, native-128-notes-final-owner-index.json.
- native-128-direct-message-confidentiality: Native direct messages explain server-readable, non-end-to-end-encrypted storage without asserting every bridged wire transport is unencrypted. 1 regression cases added. Scoped qualification passed: 106 tests; evidence: native-128-scoped-qualification.json, native-128-qualification-manifest.json, native-128-fixed1-workflow-test-results.json, native-128-fixed1-workflow-strict.log, native-128-final-owner-index.json, native-128-notes-scoped-qualification.json, native-128-notes-manifest.json, native-128-notes-test-results.json, native-128-notes-strict.log, native-128-notes-final-owner-index.json.
- native-128-private-note-dirty-save-contract: Per-account serialized autosave preserves dirty notes during refresh, flushes pending edits, returns truthful write outcomes and supports explicit retry without automatic chatter. 14 regression cases added. Scoped qualification passed: 106 tests; evidence: native-128-scoped-qualification.json, native-128-qualification-manifest.json, native-128-fixed1-workflow-test-results.json, native-128-fixed1-workflow-strict.log, native-128-final-owner-index.json, native-128-notes-scoped-qualification.json, native-128-notes-manifest.json, native-128-notes-test-results.json, native-128-notes-strict.log, native-128-notes-final-owner-index.json.

Canonical source and changelog hashes are recorded. 235 unique source findings are staged across 727 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native127 passes82 FE cases across12 exact required test files with no skips and strict4 changed owners. Real Virtuoso/browser route restoration, all existing-owner types/strict tests and full capability-refresh/socket/browser/HA qualification remain required.
- Continue the recovered Wanderer305-block release aggregate from selected workflow evidence. Ten blocks are read, not the whole release; compare full UTC-day filtering, path/body authority, file-field validation and private list-share behavior with native owners before dispositions.
- Apply exact expected-registration and mandatory-skip policies to the full matrix/page qualification inventory; the twelve-file native127 focused manifest is not proof of those global inventories.
- Searched native feeds still use server-indexed refresh instead of client text matching. Qualify streamed search invalidation separately; this repair does not claim WebSocket coverage for indexed search views.
- Native126 public-plus-viewer subscriptions, scoped edit/delete membership, boost metadata and ownership pass62 FE cases with strict13 owners; separate BE socket receivers prove audience paths in79 cases. Full existing-owner types/strict tests, foreign socket wire, HA behavior, protocol/concurrency/migration qualification, dependencies/security and page soaks remain required.
- Before HA rollout, inspect live native index sizes/free space and qualify query plans and the additive typed migration on a representative data set. Retire superseded sparse native indexes only after both nodes use v2 and the bounded rollback window has ended; do not retain duplicate indexes indefinitely.
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Resolve the retained PostCSS generated-declaration source-provenance warning. Vite vite-url-rewrite warns on missing declaration.source.input.file even for URL-free declarations. Trace the producing plugin and preserve real imported asset origins rather than disabling or filtering the diagnostic.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.
- Compatible Gancio-shared Autoprefixer10.6.1/PostCSS8.5.29/esbuild0.28.2 owners are refreshed. Complete full nested owner/current-advisory and production CSS/Vite provenance qualification; preserve ESLint React plugin peer constraints.
- Native128 passes106 cases in17 exact FE files with24 new cases and11 changed strict owners. Complete actual profile/relationship transport, note navigation/failure feedback, browser viewport and full existing-owner type/release qualification.
- Complete Mastodon private-message notification-policy wording comparison; the scoped direct-message confidentiality notice is not the whole upstream workflow.
- Complete WordPress ActivityPub generated lockfile/shared transitive owner comparison; the authored build-tool hunk is read, not the whole generated dependency patch.

## Native API/UI pass: native-api-ui-129

Checkpoint UTC: 2026-10-06T20:53:53.634Z. Original 1,250: 874 closed/consolidated, 376 retained. Entire ledger: 1412 rows, 993 closed and 419 open (283 assessment, 136 qualification).

Reproduced13 source-less native keyframe declarations in the installed development CSS pipeline and moved all9 bodies into parsed CSS without changing animation timing references. Added imported-relative-asset, no-warning/origin and animation regressions. Fixed Settings MFA initialization after a late capability grant.8 new cases in2 exact files pass, strict4 JS/TS and2 CSS owners pass. Source/changelogs updated; full release qualification, retained native comparisons and deployment remain incomplete.

- native-129-animation-source-provenance: Native keyframe bodies now have parsed CSS origins in development and production; preserve actual imported relative-asset meaning without inventing origins or suppressing Vite warnings. 5 regression cases added. Scoped qualification passed: 8 tests; evidence: native-129-real-css-trace.json, native-129-scoped-qualification.json, native-129-style-fixed1-manifest.json, native-129-style-fixed1-test-results.json, native-129-initial-strict.log, native-129-initial-strict-execution.json, native-129-style-fixed1-styles.log, native-129-final-owner-index.json.
- native-129-settings-security-capability-lifecycle: Settings loads MFA when backend security capability arrives late, does not repeat on stable rerenders, and respects revoke/regrant transitions. 3 regression cases added. Scoped qualification passed: 8 tests; evidence: native-129-real-css-trace.json, native-129-scoped-qualification.json, native-129-style-fixed1-manifest.json, native-129-style-fixed1-test-results.json, native-129-initial-strict.log, native-129-initial-strict-execution.json, native-129-style-fixed1-styles.log, native-129-final-owner-index.json.

Canonical source and changelog hashes are recorded. 237 unique source findings are staged across 735 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native127 passes82 FE cases across12 exact required test files with no skips and strict4 changed owners. Real Virtuoso/browser route restoration, all existing-owner types/strict tests and full capability-refresh/socket/browser/HA qualification remain required.
- Continue the recovered Wanderer305-block release aggregate from selected workflow evidence. Ten blocks are read, not the whole release; compare full UTC-day filtering, path/body authority, file-field validation and private list-share behavior with native owners before dispositions.
- Apply exact expected-registration and mandatory-skip policies to the full matrix/page qualification inventory; the twelve-file native127 focused manifest is not proof of those global inventories.
- Searched native feeds still use server-indexed refresh instead of client text matching. Qualify streamed search invalidation separately; this repair does not claim WebSocket coverage for indexed search views.
- Native126 public-plus-viewer subscriptions, scoped edit/delete membership, boost metadata and ownership pass62 FE cases with strict13 owners; separate BE socket receivers prove audience paths in79 cases. Full existing-owner types/strict tests, foreign socket wire, HA behavior, protocol/concurrency/migration qualification, dependencies/security and page soaks remain required.
- Before HA rollout, inspect live native index sizes/free space and qualify query plans and the additive typed migration on a representative data set. Retire superseded sparse native indexes only after both nodes use v2 and the bounded rollback window has ended; do not retain duplicate indexes indefinitely.
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.
- Compatible Gancio-shared Autoprefixer10.6.1/PostCSS8.5.29/esbuild0.28.2 owners are refreshed. Complete full nested owner/current-advisory and production CSS/Vite provenance qualification; preserve ESLint React plugin peer constraints.
- Native128 passes106 cases in17 exact FE files with24 new cases and11 changed strict owners. Complete actual profile/relationship transport, note navigation/failure feedback, browser viewport and full existing-owner type/release qualification.
- Complete Mastodon private-message notification-policy wording comparison; the scoped direct-message confidentiality notice is not the whole upstream workflow.
- Complete WordPress ActivityPub generated lockfile/shared transitive owner comparison; the authored build-tool hunk is read, not the whole generated dependency patch.
- Native129 repairs the actual CSS declaration-origin producer and passes8 new scoped tests with strict4 JS/TS and2 CSS owners. Full Vite app startup/build, native animation/browser geometry and imported-asset/browser requests still require consolidated release qualification.
- Settings metadata-only MFA capability lifecycle is fixed; qualify actual authenticated MFA endpoints and settings presentation across supported backends in the final page/browser gates.

## Native API/UI pass: native-api-ui-130

Checkpoint UTC: 2026-10-06T21:20:32.902Z. Original 1,250: 874 closed/consolidated, 376 retained. Entire ledger: 1412 rows, 993 closed and 419 open (283 assessment, 136 qualification).

Compared six additional Wanderer aggregate blocks with native GPX and editor owners. Implemented format-aware GPX roots/namespaces/structure, inert-literal versus real-declaration handling, safe bounded Unicode titles and finite numeric/elevation output. Route/account keyed edit sessions refresh on opening, preserve dirty drafts, discard canceled edits, retain timing precision/current audience/media, coalesce saves and distinguish mutation from refresh failure.52 scoped FE cases pass,33 new, strict4 owners. Both changelogs updated.16 selected aggregate blocks of305 examined; aggregate, global qualification and deployment remain open.

- native-130-gpx-format-and-literal-boundaries: Recognize real GPX roots, namespace and structural geometry, preserve inert XML text while rejecting actual declarations, and bound Unicode titles/numeric/elevation metadata safely. 17 regression cases added. Scoped qualification passed: 52 tests; evidence: native-130-wanderer-primary-selected.json, native-130-wanderer-review-coverage.json, native-130-route-scoped-qualification.json, native-130-initial-manifest.json, native-130-initial-test-results.json, native-130-initial-strict.log, native-130-route-final-owner-index.json.
- native-130-route-editor-owned-draft-save-workflow: Own drafts by route/account, refresh on open, discard canceled values, preserve timing/current audience/media, require actual cached ownership, coalesce pending writes, and distinguish API failures from view refresh failures. 16 regression cases added. Scoped qualification passed: 52 tests; evidence: native-130-wanderer-primary-selected.json, native-130-wanderer-review-coverage.json, native-130-route-scoped-qualification.json, native-130-initial-manifest.json, native-130-initial-test-results.json, native-130-initial-strict.log, native-130-route-final-owner-index.json.

Canonical source and changelog hashes are recorded. 239 unique source findings are staged across 740 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native127 passes82 FE cases across12 exact required test files with no skips and strict4 changed owners. Real Virtuoso/browser route restoration, all existing-owner types/strict tests and full capability-refresh/socket/browser/HA qualification remain required.
- Continue the recovered Wanderer305-block release aggregate from selected workflow evidence. Ten blocks are read, not the whole release; compare full UTC-day filtering, path/body authority, file-field validation and private list-share behavior with native owners before dispositions.
- Apply exact expected-registration and mandatory-skip policies to the full matrix/page qualification inventory; the twelve-file native127 focused manifest is not proof of those global inventories.
- Searched native feeds still use server-indexed refresh instead of client text matching. Qualify streamed search invalidation separately; this repair does not claim WebSocket coverage for indexed search views.
- Native126 public-plus-viewer subscriptions, scoped edit/delete membership, boost metadata and ownership pass62 FE cases with strict13 owners; separate BE socket receivers prove audience paths in79 cases. Full existing-owner types/strict tests, foreign socket wire, HA behavior, protocol/concurrency/migration qualification, dependencies/security and page soaks remain required.
- Before HA rollout, inspect live native index sizes/free space and qualify query plans and the additive typed migration on a representative data set. Retire superseded sparse native indexes only after both nodes use v2 and the bounded rollback window has ended; do not retain duplicate indexes indefinitely.
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.
- Compatible Gancio-shared Autoprefixer10.6.1/PostCSS8.5.29/esbuild0.28.2 owners are refreshed. Complete full nested owner/current-advisory and production CSS/Vite provenance qualification; preserve ESLint React plugin peer constraints.
- Native128 passes106 cases in17 exact FE files with24 new cases and11 changed strict owners. Complete actual profile/relationship transport, note navigation/failure feedback, browser viewport and full existing-owner type/release qualification.
- Complete Mastodon private-message notification-policy wording comparison; the scoped direct-message confidentiality notice is not the whole upstream workflow.
- Complete WordPress ActivityPub generated lockfile/shared transitive owner comparison; the authored build-tool hunk is read, not the whole generated dependency patch.
- Native129 repairs the actual CSS declaration-origin producer and passes8 new scoped tests with strict4 JS/TS and2 CSS owners. Full Vite app startup/build, native animation/browser geometry and imported-asset/browser requests still require consolidated release qualification.
- Settings metadata-only MFA capability lifecycle is fixed; qualify actual authenticated MFA endpoints and settings presentation across supported backends in the final page/browser gates.
- Native130 route import/editor passes52 cases across3 exact files with33 new cases and strict4 changed owners. Qualify actual route/account/group-root callsites, browser file imports/maps/edit navigation, native server authorization and update concurrency, and foreign route workflows in consolidated gates.
- Continue Wanderer aggregate review from explicit16-of305 selected-block coverage; six new GPX/form/upload/share/remote-sync blocks are read, not the whole release. Compare UTC date filtering, private sharing immutability, hydrated/authority-bound degraded cache fallback and remaining runtime blocks.
- Do not copy the peer plain same-ID local fallback after actor resolution failure or blanket private cross-instance restriction. Prove native canonical authority, completed content, audience/recipient visibility and terminal forbidden/blocked/deleted behavior at the server boundary.

## Native API/UI pass: native-api-ui-131

Checkpoint UTC: 2026-10-06T21:42:16.826Z. Original 1,250: 874 closed/consolidated, 376 retained. Entire ledger: 1412 rows, 993 closed and 419 open (283 assessment, 136 qualification).

Examined seven more complete Wanderer date/remote-cache blocks,23 selected of305. Implemented object-authoritative received trail audiences and pre-pagination discovery opt-outs, timezone-stable date-only labels, and actual editor-panel refresh error propagation.43 new focused cases pass:27 FE in2 files and16 BE against isolated PostgreSQL, strict4 FE owners and warning-clean/formatted BE owners. Both changelogs updated; consolidated release/deployment and the remaining282 aggregate blocks remain open.

- native-131-route-object-audience-and-discovery-authority: Public legacy envelopes no longer override explicit cached object audiences; boolean discovery opt-outs are enforced before pagination. 16 regression cases added. Scoped qualification passed: 43 tests; evidence: native-131-wanderer-primary-selected.json, native-131-wanderer-review-coverage.json, native-131-fe-scoped-qualification.json, native-131-provider-fixed-manifest.json, native-131-provider-fixed-test-results.json, native-131-provider-fixed-strict.log, native-131-fe-final-owner-index.json, native-131-be-scoped-qualification.json, native-131-be-required-manifest.json, native-131-be-final-owner-index.json.
- native-131-route-calendar-day-presentation: Date-only route values retain their day across viewer timezones, reject invalid calendar rollovers and use the frontend locale. 21 regression cases added. Scoped qualification passed: 43 tests; evidence: native-131-wanderer-primary-selected.json, native-131-wanderer-review-coverage.json, native-131-fe-scoped-qualification.json, native-131-provider-fixed-manifest.json, native-131-provider-fixed-test-results.json, native-131-provider-fixed-strict.log, native-131-fe-final-owner-index.json, native-131-be-scoped-qualification.json, native-131-be-required-manifest.json, native-131-be-final-owner-index.json.
- native-131-route-panel-committed-save-refetch: The actual panel awaits rejecting refetch outcomes so its editor can distinguish a committed update from a failed refresh. 6 regression cases added. Scoped qualification passed: 43 tests; evidence: native-131-wanderer-primary-selected.json, native-131-wanderer-review-coverage.json, native-131-fe-scoped-qualification.json, native-131-provider-fixed-manifest.json, native-131-provider-fixed-test-results.json, native-131-provider-fixed-strict.log, native-131-fe-final-owner-index.json, native-131-be-scoped-qualification.json, native-131-be-required-manifest.json, native-131-be-final-owner-index.json.

Canonical source and changelog hashes are recorded. 242 unique source findings are staged across 747 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native127 passes82 FE cases across12 exact required test files with no skips and strict4 changed owners. Real Virtuoso/browser route restoration, all existing-owner types/strict tests and full capability-refresh/socket/browser/HA qualification remain required.
- Continue the recovered Wanderer305-block release aggregate from selected workflow evidence. Ten blocks are read, not the whole release; compare full UTC-day filtering, path/body authority, file-field validation and private list-share behavior with native owners before dispositions.
- Apply exact expected-registration and mandatory-skip policies to the full matrix/page qualification inventory; the twelve-file native127 focused manifest is not proof of those global inventories.
- Searched native feeds still use server-indexed refresh instead of client text matching. Qualify streamed search invalidation separately; this repair does not claim WebSocket coverage for indexed search views.
- Native126 public-plus-viewer subscriptions, scoped edit/delete membership, boost metadata and ownership pass62 FE cases with strict13 owners; separate BE socket receivers prove audience paths in79 cases. Full existing-owner types/strict tests, foreign socket wire, HA behavior, protocol/concurrency/migration qualification, dependencies/security and page soaks remain required.
- Before HA rollout, inspect live native index sizes/free space and qualify query plans and the additive typed migration on a representative data set. Retire superseded sparse native indexes only after both nodes use v2 and the bounded rollback window has ended; do not retain duplicate indexes indefinitely.
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.
- Compatible Gancio-shared Autoprefixer10.6.1/PostCSS8.5.29/esbuild0.28.2 owners are refreshed. Complete full nested owner/current-advisory and production CSS/Vite provenance qualification; preserve ESLint React plugin peer constraints.
- Native128 passes106 cases in17 exact FE files with24 new cases and11 changed strict owners. Complete actual profile/relationship transport, note navigation/failure feedback, browser viewport and full existing-owner type/release qualification.
- Complete Mastodon private-message notification-policy wording comparison; the scoped direct-message confidentiality notice is not the whole upstream workflow.
- Complete WordPress ActivityPub generated lockfile/shared transitive owner comparison; the authored build-tool hunk is read, not the whole generated dependency patch.
- Native129 repairs the actual CSS declaration-origin producer and passes8 new scoped tests with strict4 JS/TS and2 CSS owners. Full Vite app startup/build, native animation/browser geometry and imported-asset/browser requests still require consolidated release qualification.
- Settings metadata-only MFA capability lifecycle is fixed; qualify actual authenticated MFA endpoints and settings presentation across supported backends in the final page/browser gates.
- Native130 route import/editor passes52 cases across3 exact files with33 new cases and strict4 changed owners. Qualify actual route/account/group-root callsites, browser file imports/maps/edit navigation, native server authorization and update concurrency, and foreign route workflows in consolidated gates.
- Continue Wanderer aggregate review from explicit16-of305 selected-block coverage; six new GPX/form/upload/share/remote-sync blocks are read, not the whole release. Compare UTC date filtering, private sharing immutability, hydrated/authority-bound degraded cache fallback and remaining runtime blocks.
- Do not copy the peer plain same-ID local fallback after actor resolution failure or blanket private cross-instance restriction. Prove native canonical authority, completed content, audience/recipient visibility and terminal forbidden/blocked/deleted behavior at the server boundary.
- Native131 passes43 new scoped cases,27 FE and16 real PostgreSQL BE, with strict4 FE owners and warning-clean/formatted BE owners. Full route editor/panel browser and API authorization/concurrency remain for consolidated qualification.
- Wanderer explicit selected-block coverage is now23 of305, not a complete aggregate. Continue282 remaining blocks and the UTC-day query/filter, immutable private sharing, actor-bound hydrated degraded cache and deleted/forbidden boundaries.

## Native API/UI pass: native-api-ui-132

Checkpoint UTC: 2026-10-06T22:20:53.353Z. Original 1,250: 874 closed/consolidated, 376 retained. Entire ledger: 1412 rows, 993 closed and 419 open (283 assessment, 136 qualification).

Compared ten more complete Wanderer runtime/sharing blocks, now33 of305. Preserved explicit private object audiences and exact collection ownership through inbox preparation; repaired real standard Image update persistence.69 scoped cases pass across3 files,37 new, with warning-clean compilation and6 formatted owners. Both changelogs updated. No new full source/dependency/build/database trees, no production content mutations or deployment.272 aggregate blocks and consolidated qualification remain open.

- native-132-explicit-object-audience-before-inbox-splice: Explicit private object addressing no longer inherits a public transport envelope; original private cc survives inbox preparation and public delivery collection inference uses exact producer/context or cached advertised follower paths. 35 regression cases added. Scoped qualification passed: 69 tests; evidence: native-132-wanderer-primary-selected.json, native-132-wanderer-review-coverage.json, native-132-be-required-manifest.json, native-132-be-expected-registration-proof.json, native-132-be-scoped-qualification.json, native-132-be-final-owner-index.json, native-132-resource-continuity.json.
- native-132-standard-image-update-persistence-parity: Standard Image Updates now pass the status validator and known-object fetch selector and enter the shared updatable side-effect path; authorized image content/attachment changes persist and different same-host actors remain unauthorized. 2 regression cases added. Scoped qualification passed: 69 tests; evidence: native-132-wanderer-primary-selected.json, native-132-wanderer-review-coverage.json, native-132-be-required-manifest.json, native-132-be-expected-registration-proof.json, native-132-be-scoped-qualification.json, native-132-be-final-owner-index.json, native-132-resource-continuity.json.

Canonical source and changelog hashes are recorded. 244 unique source findings are staged across 754 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native127 passes82 FE cases across12 exact required test files with no skips and strict4 changed owners. Real Virtuoso/browser route restoration, all existing-owner types/strict tests and full capability-refresh/socket/browser/HA qualification remain required.
- Apply exact expected-registration and mandatory-skip policies to the full matrix/page qualification inventory; the twelve-file native127 focused manifest is not proof of those global inventories.
- Searched native feeds still use server-indexed refresh instead of client text matching. Qualify streamed search invalidation separately; this repair does not claim WebSocket coverage for indexed search views.
- Native126 public-plus-viewer subscriptions, scoped edit/delete membership, boost metadata and ownership pass62 FE cases with strict13 owners; separate BE socket receivers prove audience paths in79 cases. Full existing-owner types/strict tests, foreign socket wire, HA behavior, protocol/concurrency/migration qualification, dependencies/security and page soaks remain required.
- Before HA rollout, inspect live native index sizes/free space and qualify query plans and the additive typed migration on a representative data set. Retire superseded sparse native indexes only after both nodes use v2 and the bounded rollback window has ended; do not retain duplicate indexes indefinitely.
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.
- Compatible Gancio-shared Autoprefixer10.6.1/PostCSS8.5.29/esbuild0.28.2 owners are refreshed. Complete full nested owner/current-advisory and production CSS/Vite provenance qualification; preserve ESLint React plugin peer constraints.
- Native128 passes106 cases in17 exact FE files with24 new cases and11 changed strict owners. Complete actual profile/relationship transport, note navigation/failure feedback, browser viewport and full existing-owner type/release qualification.
- Complete Mastodon private-message notification-policy wording comparison; the scoped direct-message confidentiality notice is not the whole upstream workflow.
- Complete WordPress ActivityPub generated lockfile/shared transitive owner comparison; the authored build-tool hunk is read, not the whole generated dependency patch.
- Native129 repairs the actual CSS declaration-origin producer and passes8 new scoped tests with strict4 JS/TS and2 CSS owners. Full Vite app startup/build, native animation/browser geometry and imported-asset/browser requests still require consolidated release qualification.
- Settings metadata-only MFA capability lifecycle is fixed; qualify actual authenticated MFA endpoints and settings presentation across supported backends in the final page/browser gates.
- Native130 route import/editor passes52 cases across3 exact files with33 new cases and strict4 changed owners. Qualify actual route/account/group-root callsites, browser file imports/maps/edit navigation, native server authorization and update concurrency, and foreign route workflows in consolidated gates.
- Do not copy the peer plain same-ID local fallback after actor resolution failure or blanket private cross-instance restriction. Prove native canonical authority, completed content, audience/recipient visibility and terminal forbidden/blocked/deleted behavior at the server boundary.
- Native131 passes43 new scoped cases,27 FE and16 real PostgreSQL BE, with strict4 FE owners and warning-clean/formatted BE owners. Full route editor/panel browser and API authorization/concurrency remain for consolidated qualification.
- Wanderer explicit selected-block coverage is now33 of305;272 blocks remain. Continue full UTC-day filtering, immutable private share/recipient changes, authority-bound hydrated degraded cache, withdrawal delivery to prior holders and deleted/forbidden boundaries. Do not copy the peer blanket private cross-instance restriction or infer actor ownership from a shared hostname.
- Native132 passes69 scoped BE cases across3 exact required files,37 new, with warning-clean compilation and6 formatted owners. Full existing-owner release tests, live protocol/matrix/concurrency/cache/migration qualification, dependencies/security, rolling HA deployment and every-page browser/backend soaks remain required.
- Reuse the existing native132-base-owned SHA manifest for the next private QA overlay. Compare bytes before installation, preserve unchanged owner timestamps, retain the5 GiB free-space guard and two-scheduler cap, and never clone or back up full source/dependency/build/database trees per batch. The future install guard refinement was not retested or deployed as runtime source.

## Native API/UI pass: native-api-ui-133

Checkpoint UTC: 2026-10-06T22:54:29.074Z. Original 1,250: 874 closed/consolidated, 376 retained. Entire ledger: 1412 rows, 993 closed and 419 open (282 assessment, 137 qualification).

Compared retained Discourse and Forgejo sign-in workflows against actual FE and BE OAuth owners. Repaired callback state/expiry/replay, bracketed provider parameters, nested promise propagation, malformed explicit URL handling, error recovery, capability-ready authentication and one-shot Nostr modal effects.63 scoped cases across6 exact files pass,59 new, with13 strict owners. Both changelogs and BE comparison documentation updated. No full source/dependency/build/backup trees or production content mutations. Full provider wire, types/release/matrix/HA/page gates remain open.

- native-133-bound-external-oauth-session: External callbacks require expiring cryptographic per-tab state and consume it before token I/O; wrong/missing/malformed/replayed requests fail before redemption. New requests no longer persist shared legacy credentials. Exact registered callback and account verification order retained. 0 regression cases added. Scoped qualification remains pending.
- native-133-provider-map-and-request-recovery: Provider authorization now uses the backend nested map; nested discovery/app-registration rejection reaches callers. Malformed explicit URLs fail instead of being reinterpreted as a default-scheme hostname. Failed/canceled requests recover the form and duplicate callbacks/provider requests are guarded. 0 regression cases added. Scoped qualification remains pending.
- native-133-capability-ready-authentication: Login and registration wait for backend readiness. Nostr modals use one-shot effects rather than render timers; password choices and pending MFA remain available. Stable provider keys and accessible labels retained. 0 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 244 unique source findings are staged across 768 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native127 passes82 FE cases across12 exact required test files with no skips and strict4 changed owners. Real Virtuoso/browser route restoration, all existing-owner types/strict tests and full capability-refresh/socket/browser/HA qualification remain required.
- Apply exact expected-registration and mandatory-skip policies to the full matrix/page qualification inventory; the twelve-file native127 focused manifest is not proof of those global inventories.
- Searched native feeds still use server-indexed refresh instead of client text matching. Qualify streamed search invalidation separately; this repair does not claim WebSocket coverage for indexed search views.
- Native126 public-plus-viewer subscriptions, scoped edit/delete membership, boost metadata and ownership pass62 FE cases with strict13 owners; separate BE socket receivers prove audience paths in79 cases. Full existing-owner types/strict tests, foreign socket wire, HA behavior, protocol/concurrency/migration qualification, dependencies/security and page soaks remain required.
- Before HA rollout, inspect live native index sizes/free space and qualify query plans and the additive typed migration on a representative data set. Retire superseded sparse native indexes only after both nodes use v2 and the bounded rollback window has ended; do not retain duplicate indexes indefinitely.
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.
- Compatible Gancio-shared Autoprefixer10.6.1/PostCSS8.5.29/esbuild0.28.2 owners are refreshed. Complete full nested owner/current-advisory and production CSS/Vite provenance qualification; preserve ESLint React plugin peer constraints.
- Native128 passes106 cases in17 exact FE files with24 new cases and11 changed strict owners. Complete actual profile/relationship transport, note navigation/failure feedback, browser viewport and full existing-owner type/release qualification.
- Complete Mastodon private-message notification-policy wording comparison; the scoped direct-message confidentiality notice is not the whole upstream workflow.
- Complete WordPress ActivityPub generated lockfile/shared transitive owner comparison; the authored build-tool hunk is read, not the whole generated dependency patch.
- Native129 repairs the actual CSS declaration-origin producer and passes8 new scoped tests with strict4 JS/TS and2 CSS owners. Full Vite app startup/build, native animation/browser geometry and imported-asset/browser requests still require consolidated release qualification.
- Settings metadata-only MFA capability lifecycle is fixed; qualify actual authenticated MFA endpoints and settings presentation across supported backends in the final page/browser gates.
- Native130 route import/editor passes52 cases across3 exact files with33 new cases and strict4 changed owners. Qualify actual route/account/group-root callsites, browser file imports/maps/edit navigation, native server authorization and update concurrency, and foreign route workflows in consolidated gates.
- Do not copy the peer plain same-ID local fallback after actor resolution failure or blanket private cross-instance restriction. Prove native canonical authority, completed content, audience/recipient visibility and terminal forbidden/blocked/deleted behavior at the server boundary.
- Native131 passes43 new scoped cases,27 FE and16 real PostgreSQL BE, with strict4 FE owners and warning-clean/formatted BE owners. Full route editor/panel browser and API authorization/concurrency remain for consolidated qualification.
- Wanderer explicit selected-block coverage is now33 of305;272 blocks remain. Continue full UTC-day filtering, immutable private share/recipient changes, authority-bound hydrated degraded cache, withdrawal delivery to prior holders and deleted/forbidden boundaries. Do not copy the peer blanket private cross-instance restriction or infer actor ownership from a shared hostname.
- Native132 passes69 scoped BE cases across3 exact required files,37 new, with warning-clean compilation and6 formatted owners. Full existing-owner release tests, live protocol/matrix/concurrency/cache/migration qualification, dependencies/security, rolling HA deployment and every-page browser/backend soaks remain required.
- Reuse the existing native132-base-owned SHA manifest for the next private QA overlay. Compare bytes before installation, preserve unchanged owner timestamps, retain the5 GiB free-space guard and two-scheduler cap, and never clone or back up full source/dependency/build/database trees per batch. The future install guard refinement was not retested or deployed as runtime source.
- Native133 passes63 scoped FE cases across6 exact required files,59 new, and strict13 owners. Qualify actual foreign provider authorization, new-account registration callbacks, callback state through the backend, full types/release/browser/HA behavior and old persistent credential-key cleanup before claiming full authentication qualification.
- Complete Discourse inactive-signup response/submission comparison beyond the existing policy-metadata branch; native133 only qualifies readiness and existing registration controls.

## Native API/UI pass: native-api-ui-134

Checkpoint UTC: 2026-10-06T23:26:42.052Z. Original 1,250: 875 closed/consolidated, 375 retained. Entire ledger: 1412 rows, 994 closed and 418 open (279 assessment, 139 qualification).

Compared Discourse inactive signup and two Pixelfed native workflow fixes. Repaired explicit no-token signup outcomes, false onboarding, persistent completion, duplicate creation, safe optional return paths and three password-protected client ownership races.154 exact cases pass across11 files,91 new, with11 strict owners. Native per-account quota display is absent; the Pixelfed quota calculation is platform-local. Corrected three prior missing staged/scoped receipt statuses without inventing new repairs and hardened recorder input validation. Both changelogs updated. No new full source/dependency/build/backup trees, production content mutations or deployment; all full release gates remain open.

- native-133-bound-external-oauth-session: External callbacks require expiring cryptographic per-tab state and consume it before token I/O; wrong/missing/malformed/replayed requests fail before redemption. New requests no longer persist shared legacy credentials. Exact registered callback and account verification order retained. 36 regression cases added. Scoped qualification passed: 154 tests; evidence: native-133-auth-comparison-evidence.json, native-133-fixed-host-and-harness-manifest.json, native-133-fixed-host-and-harness-test-results.json, native-133-fe-scoped-qualification.json, native-133-fe-final-owner-index.json, native-133-resource-continuity.json, native-134-comparison-evidence.json, native-134-fixed-storage-and-harness-manifest.json, native-134-fixed-storage-and-harness-test-results.json, native-134-fe-scoped-qualification.json, native-134-fe-final-owner-index.json, native-134-resource-continuity.json, native-134-recorder-guard-proof.json.
- native-133-provider-map-and-request-recovery: Provider authorization now uses the backend nested map; nested discovery/app-registration rejection reaches callers. Malformed explicit URLs fail instead of being reinterpreted as a default-scheme hostname. Failed/canceled requests recover the form and duplicate callbacks/provider requests are guarded. 14 regression cases added. Scoped qualification passed: 154 tests; evidence: native-133-auth-comparison-evidence.json, native-133-fixed-host-and-harness-manifest.json, native-133-fixed-host-and-harness-test-results.json, native-133-fe-scoped-qualification.json, native-133-fe-final-owner-index.json, native-133-resource-continuity.json, native-134-comparison-evidence.json, native-134-fixed-storage-and-harness-manifest.json, native-134-fixed-storage-and-harness-test-results.json, native-134-fe-scoped-qualification.json, native-134-fe-final-owner-index.json, native-134-resource-continuity.json, native-134-recorder-guard-proof.json.
- native-133-capability-ready-authentication: Login and registration wait for backend readiness. Nostr modals use one-shot effects rather than render timers; password choices and pending MFA remain available. Stable provider keys and accessible labels retained. 9 regression cases added. Scoped qualification passed: 154 tests; evidence: native-133-auth-comparison-evidence.json, native-133-fixed-host-and-harness-manifest.json, native-133-fixed-host-and-harness-test-results.json, native-133-fe-scoped-qualification.json, native-133-fe-final-owner-index.json, native-133-resource-continuity.json, native-134-comparison-evidence.json, native-134-fixed-storage-and-harness-manifest.json, native-134-fixed-storage-and-harness-test-results.json, native-134-fe-scoped-qualification.json, native-134-fe-final-owner-index.json, native-134-resource-continuity.json, native-134-recorder-guard-proof.json.
- native-134-registration-outcome-and-verified-onboarding: Accepted no-token confirmation/approval/manual outcomes no longer become login tokens. Concrete server responses outrank stale policy, token receipt is distinct from verification, pending instructions remain visible, duplicate creations are guarded and onboarding waits for a verified account. 49 regression cases added. Scoped qualification passed: 154 tests; evidence: native-134-comparison-evidence.json, native-134-fixed-storage-and-harness-manifest.json, native-134-fixed-storage-and-harness-test-results.json, native-134-fe-scoped-qualification.json, native-134-fe-final-owner-index.json, native-134-resource-continuity.json, native-134-recorder-guard-proof.json.
- native-134-safe-consumed-local-return-paths: Optional cached sign-in destinations are bounded, same-origin, non-ambiguous and consumed before decoding. Malformed encoding/storage denial cannot poison sign-in; local queries/fragments survive. Failure mocks prove interception of actual storage operations, not an unrelated prototype. 33 regression cases added. Scoped qualification passed: 154 tests; evidence: native-134-comparison-evidence.json, native-134-fixed-storage-and-harness-manifest.json, native-134-fixed-storage-and-harness-test-results.json, native-134-fe-scoped-qualification.json, native-134-fe-final-owner-index.json, native-134-resource-continuity.json, native-134-recorder-guard-proof.json.
- native-134-sensitive-request-client-ownership: Email/password/move request clients bind their original owner before synchronous REQUEST subscribers can switch accounts. Password payloads and HTTP200 error contracts remain unchanged. This is not complete asynchronous UI/result ownership qualification. 9 regression cases added. Scoped qualification passed: 154 tests; evidence: native-134-comparison-evidence.json, native-134-fixed-storage-and-harness-manifest.json, native-134-fixed-storage-and-harness-test-results.json, native-134-fe-scoped-qualification.json, native-134-fe-final-owner-index.json, native-134-resource-continuity.json, native-134-recorder-guard-proof.json.

Canonical source and changelog hashes are recorded. 250 unique source findings are staged across 778 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native127 passes82 FE cases across12 exact required test files with no skips and strict4 changed owners. Real Virtuoso/browser route restoration, all existing-owner types/strict tests and full capability-refresh/socket/browser/HA qualification remain required.
- Apply exact expected-registration and mandatory-skip policies to the full matrix/page qualification inventory; the twelve-file native127 focused manifest is not proof of those global inventories.
- Searched native feeds still use server-indexed refresh instead of client text matching. Qualify streamed search invalidation separately; this repair does not claim WebSocket coverage for indexed search views.
- Native126 public-plus-viewer subscriptions, scoped edit/delete membership, boost metadata and ownership pass62 FE cases with strict13 owners; separate BE socket receivers prove audience paths in79 cases. Full existing-owner types/strict tests, foreign socket wire, HA behavior, protocol/concurrency/migration qualification, dependencies/security and page soaks remain required.
- Before HA rollout, inspect live native index sizes/free space and qualify query plans and the additive typed migration on a representative data set. Retire superseded sparse native indexes only after both nodes use v2 and the bounded rollback window has ended; do not retain duplicate indexes indefinitely.
- Correct the component fixture HTML template/optimizer integration before treating its server diagnostics as clean: the second run renders nineteen successful observations but also reports parse5 on the unused production index template. Production startup/CSP and full page routes were not exercised by this isolated component fixture.
- Complete full foreign private-client interoperability, including real encrypted inbox history, ephemeral kind21059 transports, consent changes and third-party clients. Native121 proves real loopback WebSocket AUTH/REQ/EVENT/EOSE lifecycle, not the entire private wire/client workflow.
- Review the unbounded RelayDelivery acknowledgement decoder and rejection payload size. Transport already waits for matching acknowledgements; do not replace that accurate behavior claim with a speculative enqueue-only claim.
- Review the actual RelayDelivery transport and private gift-wrap write authentication separately. Do not reveal a message sender by automatically authenticating their personal key merely to satisfy a relay write policy.
- Qualify end-to-end consent refresh, foreign authenticated inboxes, per-relay acknowledgements and partial delivery failures. Source120 corrects enqueue error propagation but does not prove the full remote transport.
- Complete private Nostr wire/client qualification, including NIP42 authentication to foreign recipient relays and end-to-end live kind21059 transport. Scoped import tests are not full private-client interoperability.
- Review pre-fix cancelled/discarded private-ingest jobs and unmapped stored envelopes for bounded, policy-aware recovery. Do not inspect plaintext broadly or replay production test messages.
- Qualify stable rumor projection across independent SQL connections and application nodes, including post-commit mapping failure, deletion and notification/stream idempotency.
- Complete durable Nostr community metadata publication failure handling; this existing109 signal is not a newly counted finding.
- Run full existing-owner strict checks and full relay wire/client/browser qualification; strict118 proof covers only the three newly introduced files.
- Qualify existing Identity-wide strict diagnostics and standard frontend profile-field presentation in the consolidated release/browser gates; scoped strict analysis covers only the new parser and its test suite.
- Finish all retained native matrix comparisons, including full private block-sync policy/authority/endpoint/reconciliation/lifecycle assessment and implementation.
- Complete consolidated BE/FE tests, strict lint/types/builds, compatible dependency and vendored security checks, full matrix and retained migration/cache/protocol gates.
- Deploy the accumulated qualified BE and immutable FE artifact B before A, then complete every accessible authenticated/anonymous page ten-minute browser/backend soak.
- Retain cross-node cache/concurrent-follow proof and earlier required historical repairs; this scoped User suite does not close them.
- Compatible Gancio-shared Autoprefixer10.6.1/PostCSS8.5.29/esbuild0.28.2 owners are refreshed. Complete full nested owner/current-advisory and production CSS/Vite provenance qualification; preserve ESLint React plugin peer constraints.
- Native128 passes106 cases in17 exact FE files with24 new cases and11 changed strict owners. Complete actual profile/relationship transport, note navigation/failure feedback, browser viewport and full existing-owner type/release qualification.
- Complete Mastodon private-message notification-policy wording comparison; the scoped direct-message confidentiality notice is not the whole upstream workflow.
- Complete WordPress ActivityPub generated lockfile/shared transitive owner comparison; the authored build-tool hunk is read, not the whole generated dependency patch.
- Native129 repairs the actual CSS declaration-origin producer and passes8 new scoped tests with strict4 JS/TS and2 CSS owners. Full Vite app startup/build, native animation/browser geometry and imported-asset/browser requests still require consolidated release qualification.
- Settings metadata-only MFA capability lifecycle is fixed; qualify actual authenticated MFA endpoints and settings presentation across supported backends in the final page/browser gates.
- Native130 route import/editor passes52 cases across3 exact files with33 new cases and strict4 changed owners. Qualify actual route/account/group-root callsites, browser file imports/maps/edit navigation, native server authorization and update concurrency, and foreign route workflows in consolidated gates.
- Do not copy the peer plain same-ID local fallback after actor resolution failure or blanket private cross-instance restriction. Prove native canonical authority, completed content, audience/recipient visibility and terminal forbidden/blocked/deleted behavior at the server boundary.
- Native131 passes43 new scoped cases,27 FE and16 real PostgreSQL BE, with strict4 FE owners and warning-clean/formatted BE owners. Full route editor/panel browser and API authorization/concurrency remain for consolidated qualification.
- Wanderer explicit selected-block coverage is now33 of305;272 blocks remain. Continue full UTC-day filtering, immutable private share/recipient changes, authority-bound hydrated degraded cache, withdrawal delivery to prior holders and deleted/forbidden boundaries. Do not copy the peer blanket private cross-instance restriction or infer actor ownership from a shared hostname.
- Native132 passes69 scoped BE cases across3 exact required files,37 new, with warning-clean compilation and6 formatted owners. Full existing-owner release tests, live protocol/matrix/concurrency/cache/migration qualification, dependencies/security, rolling HA deployment and every-page browser/backend soaks remain required.
- Reuse the existing native132-base-owned SHA manifest for the next private QA overlay. Compare bytes before installation, preserve unchanged owner timestamps, retain the5 GiB free-space guard and two-scheduler cap, and never clone or back up full source/dependency/build/database trees per batch. The future install guard refinement was not retested or deployed as runtime source.
- Native133 passes63 scoped FE cases across6 exact required files,59 new, and strict13 owners. Qualify actual foreign provider authorization, new-account registration callbacks, callback state through the backend, full types/release/browser/HA behavior and old persistent credential-key cleanup before claiming full authentication qualification.
- Native134 passes154 cases across11 exact required files,91 new, with11 strict owners. Complete full type/release/dependency/vendor-security/matrix qualification, real foreign/provider/registration flows, HA deployment and every accessible page browser/backend soaks.
- Qualify asynchronous account-switch UI/toast/result ownership for sensitive actions. Native134 proves request-client binding before REQUEST dispatch, not every cache/reducer/UI completion path.
- The historical native133 fact input omitted finding State/scoped fields. Latest native134 receipt corrects those existing IDs and the recorder now rejects incomplete staged metadata before authoritative writes; do not recount the same three repairs as newly implemented.

## Native API/UI pass: native-api-ui-135

Checkpoint UTC: 2026-10-07T01:10:09.397Z. Original 1,250: 875 closed/consolidated, 375 retained. Entire ledger: 1412 rows, 994 closed and 418 open (277 assessment, 141 qualification).

Compared retained Forgejo credential-dependent deletion and Sharkey incoming boost-mute migration. Repaired direct worker local credential revocation, concurrent destination preference overwrites and destination self-mutes.23 exact PostgreSQL-backed cases pass across3 files,19 new, with warning-as-error compilation and4 formatted owners. Token-dependent push subscription cleanup is covered. Corrected our stale-hash/separator audit mistake without reverting source. Both changelogs and native comparison documentation updated. No full trees/backups/database copies or production mutations; full release/deployment gates remain open.

- native-135-account-move-preference-integrity: Preserve active destination reblog-mute preferences with SQL conflict predicates, revive expired rows without replacing identity, and skip destination self-mutes instead of aborting migration. 11 regression cases added. Scoped qualification passed: 23 tests; evidence: native-135-comparison-evidence.json, native-135-scoped-qualification.json, native-135-be-final-required-manifest.json, native-135-be-final-owner-index.json, native-135-resource-continuity.json, native-135-identity-reconciliation.json.
- native-135-direct-deletion-credential-revocation: Revoke local OAuth authorizations/tokens and close streams before direct deletion-worker cleanup, preserving retries and credential ownership while token-dependent push subscriptions cascade away. 8 regression cases added. Scoped qualification passed: 23 tests; evidence: native-135-comparison-evidence.json, native-135-scoped-qualification.json, native-135-be-final-required-manifest.json, native-135-be-final-owner-index.json, native-135-resource-continuity.json, native-135-identity-reconciliation.json.

Canonical source and changelog hashes are recorded. 252 unique source findings are staged across 781 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native135 passes23 exact PostgreSQL-backed cases across3 files,19 new, with4 formatted owners and warning-as-error compilation. Complete authorized incoming Move, independent-connection preference races, bridge credential/dependent-row teardown, full BE/FE release/dependency/vendor-security/matrix qualification, rolling HA deployment and every accessible page browser/backend soak. Reuse native-135-child-base-owned.sha256; no new build/source/database trees.

## Native API/UI pass: native-api-ui-136

Checkpoint UTC: 2026-10-07T01:33:20.180Z. Original 1,250: 876 closed/consolidated, 374 retained. Entire ledger: 1412 rows, 995 closed and 417 open (274 assessment, 143 qualification).

Compared two Misskey SQL-hardening patches and PieFed private community collection guards. Native array/JSON values are already bound; no foreign manual SQL escaper was added. Found and repaired two quote-counter query result/cache paths.21 exact new PostgreSQL/HTTP cases pass across2 files with warning-as-error compilation and3 formatted owners. Existing group visibility was preserved and proven for outbox, featured, private replies and private context GET/HEAD paths; local fixture authentication is not signed-peer proof. Both changelogs and native documentation updated. No full trees/backups/database copies, production mutations or deployment; full release gates remain open.

- native-136-quote-counter-returned-row-and-cache: Select the actual quote-counter mutation result for both increment and decrement so committed updates return success and refresh cached objects; retain zero-floor and missing-object behavior. Added opaque-value and group visibility regression coverage without recounting pre-existing protections. 21 regression cases added. Scoped qualification passed: 21 tests; evidence: native-136-comparison-evidence.json, native-136-scoped-qualification.json, native-136-be-required-manifest.json, native-136-be-final-owner-index.json, native-136-resource-continuity.json, native-136-controller-readonly-current-index.json, native-136-stats-chat-readonly-index.json.

Canonical source and changelog hashes are recorded. 253 unique source findings are staged across 784 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native136 passes21 exact PostgreSQL/HTTP cases across2 files with3 formatted owners and warning-as-error compilation. Complete real signed group collection/peer authority, full caller and poll/profile workflows, cross-node counter/cache races and malformed/overflowing historical aggregates before full release/dependency/vendor-security/matrix/migration/HA deployment and every-page browser/backend soak. Reuse native-136-base-owned.sha256 and existing build/private DB trees.

## Native API/UI pass: native-api-ui-137

Checkpoint UTC: 2026-10-07T01:55:44.132Z. Original 1,250: 876 closed/consolidated, 374 retained. Entire ledger: 1412 rows, 995 closed and 417 open (273 assessment, 144 qualification).

Compared Bonfire join-request classification against native workflows; repaired role/ban preservation, accepted-versus-pending state and frontend result/error feedback.28 exact scoped cases pass; canonical BE/FE and changelogs updated without deployment claims.

- native-137-group-membership-policy-lifecycle: Preserve manager roles and bans through local membership requests; prevent accepted membership from remaining requested; return join persistence errors normally. 13 regression cases added. Scoped qualification passed: 13 tests; evidence: native-137-scoped-qualification.json, native-137-fe-scoped-qualification.json, native-137-comparison-evidence.json, native-137-resource-continuity.json.
- native-137-group-action-result-and-error-feedback: Prefer accepted membership, display actual returned join state and delegate join/leave/cancellation failures to the current shared API error handler. 5 regression cases added. Scoped qualification passed: 15 tests; evidence: native-137-scoped-qualification.json, native-137-fe-scoped-qualification.json, native-137-comparison-evidence.json, native-137-resource-continuity.json.

Canonical source and changelog hashes are recorded. 255 unique source findings are staged across 790 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native137 passes13 real local membership/approval/cancellation/ban/authority PostgreSQL cases and15 FE cases (18 new regressions overall), warning-as-error compilation and strict scoped FE lint. Complete group request notifications, signed-peer delivery, concurrent promotion/ban synchronization and full release/types/dependency/vendor-security/matrix/migration/HA deployment plus every-page browser/backend soak. Reuse native-137-child-base-owned.sha256; no full source/build/database copies.

## Native API/UI pass: native-api-ui-138

Checkpoint UTC: 2026-10-07T02:36:09.290Z. Original 1,250: 876 closed/consolidated, 374 retained. Entire ledger: 1412 rows, 995 closed and 417 open (271 assessment, 146 qualification).

Compared two Pixelfed primaries against native account and hashtag owners. Repaired unordered account pages, a silently ignored is_active filter and opposing hashtag batch lock ordering.20 exact scoped cases pass, including independent PostgreSQL writers; BE source and both changelogs updated. No FE runtime change or deployment claim.

- native-138-stable-account-offset-pagination: Order otherwise unordered account pages by descending ID without replacing intentional caller sorts. 9 regression cases added. Scoped qualification passed: 12 tests; evidence: native-138-scoped-qualification.json, native-138-comparison-evidence.json, native-138-resource-continuity.json.
- native-138-active-account-selection-filter: Apply the requested boolean is_active condition without silently adding approval or confirmation policy. 3 regression cases added. Scoped qualification passed: 12 tests; evidence: native-138-scoped-qualification.json, native-138-comparison-evidence.json, native-138-resource-continuity.json.
- native-138-canonical-hashtag-batch-lock-order: Sort normalized hashtag names before batch insertion to avoid opposing unique-index lock acquisition order. 8 regression cases added. Scoped qualification passed: 8 tests; evidence: native-138-scoped-qualification.json, native-138-comparison-evidence.json, native-138-resource-continuity.json.

Canonical source and changelog hashes are recorded. 258 unique source findings are staged across 793 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native138 passes12 account-query and8 hashtag cases (20 new regressions), warning-as-error compilation and four-owner formatting. The initial inactive-follower failure was real and preserved, then fixed rather than hidden. Complete hashtag create/association-versus-pruning atomicity, native contact/DM workflow and concurrent offset-page coverage plus consolidated tests/types/lint/dependency/vendor security/matrix/migration/HA deployment and every-page browser/backend soak. Reuse native-138-child-base-owned.sha256; no full source/build/database copies. Bonfire config-cache and Discourse theme-cache bodies were read but their native comparisons remain pending.

## Native API/UI pass: native-api-ui-139

Checkpoint UTC: 2026-10-07T02:45:05.456Z. Original 1,250: 876 closed/consolidated, 374 retained. Entire ledger: 1412 rows, 995 closed and 417 open (271 assessment, 146 qualification).

The retained hashtag follow-up exposed a separate object parser defect: malformed optional names raised before batch validation. Binary guards now preserve valid posts, tags and original metadata;12 exact parser/changeset/persistence cases pass with warning-as-error compilation. Canonical BE and both changelogs updated. No additional primary read, broader race proof or deployment claim.

- native-139-malformed-optional-object-hashtag-names: Reject malformed optional names at tag extraction rather than raising and rejecting the entire federated post. 12 regression cases added. Scoped qualification passed: 12 tests; evidence: native-139-scoped-qualification.json, native-139-comparison-evidence.json, native-139-resource-continuity.json.

Canonical source and changelog hashes are recorded. 259 unique source findings are staged across 795 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native139 passes12 exact optional-tag extraction/changeset/persistence cases, warning-as-error compilation and two-owner formatting. No FE runtime change was needed. Retain create/association-versus-pruning atomicity, signed-peer, consolidated tests/types/lint/dependency/vendor-security/matrix/migration/HA deployment and every-page browser/backend soak. Reuse native-139-base-owned.sha256 without copying build trees. Config/theme cache primaries remain assessment items; pre-change theme snapshots and config-context proof are not current full asset/HA evidence.

## Native API/UI pass: native-api-ui-140

Checkpoint UTC: 2026-10-07T03:16:30.895Z. Original 1,250: 878 closed/consolidated, 372 retained. Entire ledger: 1412 rows, 997 closed and 415 open (267 assessment, 148 qualification).

Completed four full account/public-operation primary comparisons. Preserved configured nickname and mixed-auth signup policy instead of transplanting foreign restrictions. Added five source repairs across three runtime owners;32 exact database/counter cases pass, including independent provider races and forced binding rollback. Both changelogs updated; full release and deployment remain incomplete.

- native-140-conflict-safe-provider-discovery: Resolve concurrent first-contact callbacks to the committed provider/UID registration instead of an uninserted conflict struct. 5 regression cases added. Scoped qualification passed: 16 tests; evidence: native-140-scoped-qualification.json, native-140-comparison-evidence.json, native-140-resource-continuity.json.
- native-140-atomic-provider-account-provisioning: Lock the current provider registration and commit user insertion with binding; retries return the established account and binding failures roll back the new account. 10 regression cases added. Scoped qualification passed: 16 tests; evidence: native-140-scoped-qualification.json, native-140-comparison-evidence.json, native-140-resource-continuity.json.
- native-140-provider-form-value-validation: Let structured optional form values produce ordinary changeset errors rather than String.Chars exceptions before validation. 1 regression cases added. Scoped qualification passed: 16 tests; evidence: native-140-scoped-qualification.json, native-140-comparison-evidence.json, native-140-resource-continuity.json.
- native-140-bounded-scheduled-status-lookup: Return not found for malformed, structured, nonpositive and out-of-bigint-range scheduled status IDs while preserving owner-scoped lookup. 9 regression cases added. Scoped qualification passed: 9 tests; evidence: native-140-scoped-qualification.json, native-140-comparison-evidence.json, native-140-resource-continuity.json.
- native-140-ip-independent-parameter-buckets: Keep normalized parameter-only counter protection active without computing an unused or absent client IP. 7 regression cases added. Scoped qualification passed: 7 tests; evidence: native-140-scoped-qualification.json, native-140-comparison-evidence.json, native-140-resource-continuity.json.

Canonical source and changelog hashes are recorded. 264 unique source findings are staged across 802 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native140 passes16 provider,9 scheduled-boundary and7 parameter-counter cases (32 distinct new cases), warning-as-error compilation and six-owner formatting. Two provider races use different committed PostgreSQL connections; a test-only constraint proves actual account rollback when binding fails. Finish real provider callbacks/session authentication, concurrent account deletion, public scheduled routes/dispatch/quota races, distributed HA rate budgets and consider non-enumerating recovery target budgets. Preserve every previous consolidated tests/types/lint/dependency/vendor-security/matrix/migration/HA deployment and ten-minute every-page browser/backend soak requirement. Reuse native-140-scheduled-base-owned.sha256; no full build/source/database copies.

## Native API/UI pass: native-api-ui-141

Checkpoint UTC: 2026-10-07T03:29:33.250Z. Original 1,250: 878 closed/consolidated, 372 retained. Entire ledger: 1412 rows, 997 closed and 415 open (267 assessment, 148 qualification).

Reproduced four exact old-runtime pruning/association/atomicity defects, then passed all nine new cases after three persistence repairs across two runtime owners. Tests prove distinct SQL connections, actual blocking, committed transaction identity and real constraint rollback. Existing hot tag rows are not rewritten. Both changelogs updated; full release and deployment remain incomplete.

- native-141-pruning-association-locks: Hold tag KEY SHARE locks in stable janitor-compatible order until post associations commit, without rewriting existing hot tag rows. 3 regression cases added. Scoped qualification passed: 9 tests; evidence: native-141-scoped-qualification.json, native-141-comparison-evidence.json, native-141-resource-continuity.json.
- native-141-pruned-name-lookup-retry: Recreate requested names deleted between conflict-safe insertion and locking lookup; bound retries and never return a successful partial set. 2 regression cases added. Scoped qualification passed: 9 tests; evidence: native-141-scoped-qualification.json, native-141-comparison-evidence.json, native-141-resource-continuity.json.
- native-141-atomic-tag-post-creation: Keep tag and object/link insertion in one transaction, including idless objects, and roll back tag metadata when object insertion fails. 4 regression cases added. Scoped qualification passed: 9 tests; evidence: native-141-scoped-qualification.json, native-141-comparison-evidence.json, native-141-resource-continuity.json.

Canonical source and changelog hashes are recorded. 267 unique source findings are staged across 804 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native141 passes9 new pruning/association cases and warning-as-error compilation/three-owner formatting; four selected cases fail against the preceding runtime for the intended lock/atomicity assertions. No new primary comparison or closure is counted. Retain direct changeset caller transaction coverage, signed ingestion, global worker contention/deadlock tests, consolidated tests/types/lint/dependency/vendor-security/matrix/migration/HA deployment and every-page ten-minute browser/backend soak. Reuse native-141-base-owned.sha256; no copied builds or databases.

## Native API/UI pass: native-api-ui-142

Checkpoint UTC: 2026-10-07T04:05:11.575Z. Original 1,250: 879 closed/consolidated, 371 retained. Entire ledger: 1412 rows, 998 closed and 414 open (265 assessment, 149 qualification).

Completed two native config/capability comparisons, closing the typed-value boundary and retaining HA/MIME/restart qualification for runtime capabilities. Six FE source repairs pass18 hook/action cases; five BE cases prove actual HTTP freshness and typed ConfigDB transfer/defaults. Source and both changelogs updated; no full release/deployment claim.

- native-142-instance-request-origin: Use the requested metadata backend as the HTTP destination instead of only its query/cache namespace, preserving the existing cross-origin credential guard. 3 regression cases added. Scoped qualification passed: 23 tests; evidence: native-142-scoped-qualification.json, native-142-comparison-evidence.json, native-142-resource-continuity.json.
- native-142-bounded-capability-freshness: Replace the aggregate hook infinite default with bounded mount/focus/reconnect freshness while retaining explicit pinning and shared query deduplication. 5 regression cases added. Scoped qualification passed: 23 tests; evidence: native-142-scoped-qualification.json, native-142-comparison-evidence.json, native-142-resource-continuity.json.
- native-142-metadata-snapshot-validation: Reject future/malformed local cache timestamps and memoize snapshot parsing per cache key instead of reparsing on every render. 3 regression cases added. Scoped qualification passed: 23 tests; evidence: native-142-scoped-qualification.json, native-142-comparison-evidence.json, native-142-resource-continuity.json.
- native-142-cancelled-metadata-publication: Forward query abort signals and prohibit a late cancelled response from publishing a persistent metadata snapshot. 3 regression cases added. Scoped qualification passed: 23 tests; evidence: native-142-scoped-qualification.json, native-142-comparison-evidence.json, native-142-resource-continuity.json.
- native-142-withdrawn-v2-support: Ignore old v2 cache data when current v1 metadata withdraws that API capability instead of merging unsupported stale fields. 1 regression cases added. Scoped qualification passed: 23 tests; evidence: native-142-scoped-qualification.json, native-142-comparison-evidence.json, native-142-resource-continuity.json.
- native-142-config-save-metadata-invalidation: Refresh both metadata versions only for the accepting backend after config save success, retaining the request origin across later selection changes. 3 regression cases added. Scoped qualification passed: 23 tests; evidence: native-142-scoped-qualification.json, native-142-comparison-evidence.json, native-142-resource-continuity.json.

Canonical source and changelog hashes are recorded. 273 unique source findings are staged across 811 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native142 passes18 FE and5 BE cases (23 distinct), scoped zero-warning FE lint and warning-as-error BE compilation/test formatting. Initial16/17 FE result is preserved; its only failure spied on native Storage while the harness uses a mock. Corrected the spy, added late-cancelled cache publication protection and reran15 hook cases while preserving three unchanged admin passes. Finish ConfigDB HA propagation, restart-required capabilities and MIME/limits correspondence. Repair admin config failed-save promise swallowing and session-owner checks together with their caller/error workflows. Preserve all prior consolidated tests/types/lint/dependency/vendor-security/matrix/migration/HA deployment and every-page ten-minute browser/backend soak gates. Reuse native-142-base-owned.sha256; no cloned source/build/database trees.

## Native API/UI pass: native-api-ui-143

Checkpoint UTC: 2026-10-07T04:31:34.601Z. Original 1,250: 879 closed/consolidated, 371 retained. Entire ledger: 1412 rows, 998 closed and 414 open (265 assessment, 149 qualification).

Finished the retained admin-config failed-save/session-owner/caller workflow repair from native142. Five source improvements,61 new cases and18 retained metadata cases pass (79 total), with zero-warning scoped lint. No new peer row review/closure or backend runtime change counted; both canonical changelogs updated. Full release qualification/deployment remain pending.

- native-143-truthful-config-results: Reject failed and malformed configuration responses while retaining older responses without optional reboot flags; no false successful save or policy write. 14 regression cases added. Scoped qualification passed: 79 tests; evidence: native-143-scoped-qualification.json, native-143-comparison-evidence.json, native-143-resource-continuity.json.
- native-143-private-config-session-boundary: Bind config requests to staff identity, actor URL, credential and backend admin scopes before dispatch; discard late success and failure as session cancellations. 20 regression cases added. Scoped qualification passed: 79 tests; evidence: native-143-scoped-qualification.json, native-143-comparison-evidence.json, native-143-resource-continuity.json.
- native-143-acknowledged-policy-composition: Merge the acknowledged config response and recheck the original session between read and write rather than using shared cached private config. 3 regression cases added. Scoped qualification passed: 79 tests; evidence: native-143-scoped-qualification.json, native-143-comparison-evidence.json, native-143-resource-continuity.json.
- native-143-config-failure-feedback: Present HTTP, unavailable-endpoint, transport and validation failures through a shared caller-owned path without duplicate alarms or stale-session alerts. 7 regression cases added. Scoped qualification passed: 79 tests; evidence: native-143-scoped-qualification.json, native-143-comparison-evidence.json, native-143-resource-continuity.json.
- native-143-settings-save-retry-workflows: Make five settings screens preserve failed drafts, release pending controls and prevent overlapping saves; block cleanup defaults before read success and close policy editors only after acknowledgement. 17 regression cases added. Scoped qualification passed: 79 tests; evidence: native-143-scoped-qualification.json, native-143-comparison-evidence.json, native-143-resource-continuity.json.

Canonical source and changelog hashes are recorded. 278 unique source findings are staged across 821 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native143 replaces only the failed-save/session/caller portion of the native142 obligation:79 exact FE cases and scoped zero-warning lint pass; initial four promise lint errors are preserved. Finish ConfigDB HA propagation, restart-required capabilities and MIME/limit correspondence; maintain all prior consolidated types/tests/strict lint/build/dependency/vendor-security/protocol/concurrency/migration/cache gates, B-before-A BE deployment, immutable FE deployment to both nodes and every accessible auth/anon page ten-minute browser/backend soak. No production content writes. Reuse native-142-base-owned.sha256 and existing dependencies; no copied source/build/database trees.

## Native API/UI pass: native-api-ui-144

Checkpoint UTC: 2026-10-07T05:21:00.378Z. Original 1,250: 879 closed/consolidated, 371 retained. Entire ledger: 1412 rows, 998 closed and 414 open (265 assessment, 149 qualification).

Implemented four native media-command improvements inspired by the full Discourse isolation patch:35 distinct cases pass, with two original preview behavior failures demonstrated and real OS watchdog termination checked. Both canonical changelogs updated. Pixelfed HA migration and broader codec isolation remain open; no peer row closed or production deployment claimed.

- native-144-media-command-lifetime: Bound external media commands by one wall-clock deadline, output ceiling and independent OS watchdog instead of renewing an inactivity timer or assuming port close kills a process. 16 regression cases added. Scoped qualification passed: 35 tests; evidence: native-144-scoped-qualification.json, native-144-comparison-evidence.json, native-144-resource-continuity.json.
- native-144-preview-response-input-boundary: Reject unsuccessful HTTP bodies before decoding and exclusively create private temporary input with deterministic cleanup and retained negative caching. 5 regression cases added. Scoped qualification passed: 35 tests; evidence: native-144-scoped-qualification.json, native-144-comparison-evidence.json, native-144-resource-continuity.json.
- native-144-first-video-stream-metadata: Select the first video stream, validate positive integer JSON dimensions and provide contextual optional metadata failures while retaining the existing missing-probe fallback. 10 regression cases added. Scoped qualification passed: 35 tests; evidence: native-144-scoped-qualification.json, native-144-comparison-evidence.json, native-144-resource-continuity.json.
- native-144-audio-fallback-command-bounds: Use the bounded runner for audio probing and command-based blurhash fallbacks without changing audio duration, bitrate or local-size fallback representation. 4 regression cases added. Scoped qualification passed: 35 tests; evidence: native-144-scoped-qualification.json, native-144-comparison-evidence.json, native-144-resource-continuity.json.

Canonical source and changelog hashes are recorded. 282 unique source findings are staged across 828 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native144 passes35 exact BE cases, warning-as-error compilation and scoped formatting, with two actual original preview failures and silent TERM-ignoring OS process termination proven. Complete isolated codec child/filesystem/network/resource policy, process-group escape handling, primary Mogrify/eblurhash paths and binary stderr separation; finish Pixelfed HA migration versus required node-local replica scheduling. Retain all prior consolidated tests/types/strict lint/build/dependency/vendor-security/protocol/concurrency/migration/cache gates, B-before-A BE deployment, immutable FE deployment to both nodes and every accessible auth/anon page ten-minute browser/backend soak. No production content writes. Reuse native-144-recovery-base-owned.sha256 and existing private source/dependencies/build/database; no full copied trees or backups.

## Native API/UI pass: native-api-ui-145

Checkpoint UTC: 2026-10-07T06:16:32.419Z. Original 1,250: 880 closed/consolidated, 370 retained. Entire ledger: 1412 rows, 999 closed and 413 open (264 assessment, 149 qualification).

Implemented three media-replica safeguards; 86 BE and nine actual Syncthing scanner cases pass, including two original behavior failures. Applied private-file exclusions to both live replicas and verified their compiled daemon rules without media deletion or full rescans. Closed the Fedify nullable-storage comparison without inventing a Cachex defect; global cloud-migration coordination remains open. Both changelogs updated. No application rollout or full-release completion claimed.

- native-145-media-replica-control-boundary: Protect replica control/version/temporary namespaces from publication, deletion and migration while retaining completed ordinary media. 4 regression cases added. Scoped qualification passed: 95 tests; evidence: native-145-scoped-qualification.json, native-145-comparison-evidence.json, native-145-resource-continuity.json, native-145-live-media-exclusion-receipt.json.
- native-145-replicated-source-delete-acknowledgement: Require a separate acknowledgement for destructive migration from default-marked replicated media roots; copy-only and unreplicated workflows retain their existing behavior. 7 regression cases added. Scoped qualification passed: 95 tests; evidence: native-145-scoped-qualification.json, native-145-comparison-evidence.json, native-145-resource-continuity.json, native-145-live-media-exclusion-receipt.json.
- native-145-private-media-replica-exclusions: Install bounded atomic private-work exclusions ahead of broad operator allow rules, preserving existing rules/mode and retained recovery data. Actual scanner and both live daemon rule receipts verified. 9 regression cases added. Scoped qualification passed: 95 tests; evidence: native-145-scoped-qualification.json, native-145-comparison-evidence.json, native-145-resource-continuity.json, native-145-live-media-exclusion-receipt.json.

Canonical source and changelog hashes are recorded. 285 unique source findings are staged across 832 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native145 passes 86 BE cases plus nine actual Syncthing scanner cases, with two original native behavior failures proven. Private exclusions are applied on social-b and social-a, but application source changes remain staged. Complete shared destructive migration coordination/custom marker handling and retain all prior media isolation, consolidated tests/types/strict lint/build/latest-dependency/vendor-security, protocol/matrix/concurrency/migration/cache gates, B-before-A BE and one immutable FE rollout, and every accessible auth/anon page ten-minute browser/backend soak. No production content writes. Reuse native-145-child-base-owned.sha256 and the existing source/dependencies/build/private database; do not create new full copies.

## Native API/UI pass: native-api-ui-146

Checkpoint UTC: 2026-10-07T07:10:11.446Z. Original 1,250: 880 closed/consolidated, 370 retained. Entire ledger: 1412 rows, 999 closed and 413 open (264 assessment, 149 qualification).

Implemented three native cache/commit improvements;65 distinct cases pass, including37 new contracts and28 retained cases. Original object source fails two actual data-value controls for uncommitted publication and stale rewarm. Fixed an executed-Multi test fixture without altering runtime behavior. Both canonical changelogs updated; actor/Worlds/cross-node and durable invalidation remain open. No application rollout, full release or newly reviewed unique primary commit claimed.

- native-146-object-cache-outer-commit: Defer/coalesce object cache and local-warning HTML effects until the outermost successful SQL commit; discard effects on rollback/Multi failure and keep uncommitted reads out of shared caches. 22 regression cases added. Scoped qualification passed: 65 tests; evidence: native-146-scoped-qualification.json, native-146-comparison-evidence.json, native-146-resource-continuity.json.
- native-146-object-cache-refill-current-row: Serialize local cold fills and invalidations, reload the latest persisted row rather than delayed mutation snapshots, evict changed identifiers and release locks after reentrancy, exceptions and owner death. 11 regression cases added. Scoped qualification passed: 65 tests; evidence: native-146-scoped-qualification.json, native-146-comparison-evidence.json, native-146-resource-continuity.json.
- native-146-object-cache-safe-read-fallback: Return authoritative DB results on cache read/write failure or malformed cache entries, retain bounded diagnostics without logging private cached contents, and treat invalid optional IDs as ordinary misses. 4 regression cases added. Scoped qualification passed: 65 tests; evidence: native-146-scoped-qualification.json, native-146-comparison-evidence.json, native-146-resource-continuity.json.

Canonical source and changelog hashes are recorded. 288 unique source findings are staged across 837 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native146 passes65 cases (37 new/28 retained), scoped warnings-as-errors compilation and formatting, with two actual original object value failures proved. Complete actor/relationship/Worlds and place-like cache owners, HA invalidation and publisher-death durability after SQL commit; the local journal is not an event outbox. Retain all prior isolated codec/private-media coordination, consolidated BE/FE tests/types/strict lint/build/latest compatible and vendored dependency security, protocol/matrix/concurrency/migration gates, B-before-A BE rollout, one immutable FE rollout to both nodes and every accessible auth/anon page ten-minute browser/backend soak. No production content writes. Reuse native-146-child-base-owned.sha256 and the existing source/deps/build/private DB; no new full copies.

## Native API/UI pass: native-api-ui-147

Checkpoint UTC: 2026-10-07T07:36:31.332Z. Original 1,250: 880 closed/consolidated, 370 retained. Entire ledger: 1412 rows, 999 closed and 413 open (264 assessment, 149 qualification).

Implemented three native actor-cache improvements;305 distinct cases pass, including25 new account-cache contracts,215 retained account cases and65 retained object/repository/lock cases. Original User fails both real value controls for uncommitted publication and stale rewarm. Canonical BE source/tests/documentation and both changelogs updated. Relationship/Worlds/HA/durable effects remain open; no full release or application rollout claimed.

- native-147-actor-cache-outer-commit: Defer identity cache publication/invalidation until the outer successful SQL commit, bypass shared profiles inside transactions and discard effects on rollback. 12 regression cases added. Scoped qualification passed: 305 tests; evidence: native-147-scoped-qualification.json, native-147-comparison-evidence.json, native-147-resource-continuity.json.
- native-147-actor-cache-current-row-refill: Serialize cold actor/ID/nickname fills against mutations, reload persisted profiles before cache publication, protect renamed/deleted identities and reject wrong ID mappings. 6 regression cases added. Scoped qualification passed: 305 tests; evidence: native-147-scoped-qualification.json, native-147-comparison-evidence.json, native-147-resource-continuity.json.
- native-147-actor-cache-safe-lookup: Preserve nickname discovery and existing local handles, return DB results on cache failure, bound diagnostics without private cache bodies and handle missing optional identity inputs. 7 regression cases added. Scoped qualification passed: 305 tests; evidence: native-147-scoped-qualification.json, native-147-comparison-evidence.json, native-147-resource-continuity.json.

Canonical source and changelog hashes are recorded. 291 unique source findings are staged across 839 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native147 passes305 cases (25 new/215 retained account/65 retained object-repository-lock), scoped warnings-as-errors compilation and formatting; both original User value failures are proved. Complete independent relationship/following/Worlds projections, HA invalidation, publisher-death durability and mutation-eviction failure injection/self-repair. Retain every inherited media/codec coordination, consolidated full BE/FE tests/types/strict lint/build/newest compatible and vendored dependency security, protocol/matrix/concurrency/migration gate, B-before-A BE rollout, one immutable FE rollout to both and every accessible auth/anon page ten-minute browser/backend soak. No production content writes. Reuse native-147-base-owned.sha256 and the existing source/deps/build/private DB; no new full copies.

## Native API/UI pass: native-api-ui-148

Checkpoint UTC: 2026-10-07T08:07:58.158Z. Original 1,250: 880 closed/consolidated, 370 retained. Entire ledger: 1412 rows, 999 closed and 413 open (264 assessment, 149 qualification).

Implemented four native relationship-cache improvements and passed358 distinct cases with no skips/exclusions, including36 new cases. Four original actual-value failures prove missed direct block/mute invalidation, transaction-local following staleness and a pending uncached refill surviving cascade cleanup. Fixed one reserved test-generator attribute before controls executed; runtime owners required no qualification correction. Both changelogs updated. Cross-node/durable/Worlds/stream and target-address comparisons plus full rollout remain open; no newly reviewed unique primary or application deployment claimed.

- native-148-policy-cache-sql-owner-commit: Invalidate policy at actual block/mute SQL owners including direct imports, reconciliation and successful no-op deletion; use transaction-local reads, preserve rollback and deadline/coalescing semantics. 17 regression cases added. Scoped qualification passed: 358 tests; evidence: native-148-scoped-qualification.json, native-148-comparison-evidence.json, native-148-resource-continuity.json.
- native-148-policy-cold-refill-cascade-barrier: Exclude cold policy/friend fills against physical target cleanup before taking account locks, retaining bounded scans, rollback boundaries and cache-error retry results. 4 regression cases added. Scoped qualification passed: 358 tests; evidence: native-148-scoped-qualification.json, native-148-comparison-evidence.json, native-148-resource-continuity.json.
- native-148-following-namespace-and-lazy-friends: Invalidate the actual following namespace, rebuild from current persisted profile visibility, retain configured TTL and make friends lazy/transaction-local. 8 regression cases added. Scoped qualification passed: 358 tests; evidence: native-148-scoped-qualification.json, native-148-comparison-evidence.json, native-148-resource-continuity.json.
- native-148-cache-eviction-diagnostic-retention: Return authoritative projection reads on cache failure, log malformed values without private bodies and retain eviction failures even when later writes succeed without falsifying SQL rollback. 7 regression cases added. Scoped qualification passed: 358 tests; evidence: native-148-scoped-qualification.json, native-148-comparison-evidence.json, native-148-resource-continuity.json.

Canonical source and changelog hashes are recorded. 295 unique source findings are staged across 842 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native148 passes358 cases (36new/322retained), scoped WAE compile/format and four actual original value failures. Complete cross-node invalidation and durable eviction/publisher-death recovery, Worlds/place projections, follow_relationship streaming before outer commit, and target-following-address cleanup after physical deletion/refresh. Keep every inherited media/codec coordination, full BE/FE tests/types/strict lint/build/newest compatible and vendored dependency security, protocol/matrix/concurrency/migration gate, B-before-A BE rollout, one immutable FE on both nodes and every accessible auth/anon page ten-minute browser/backend soak. No production content writes. Reuse native-148-child-base-owned.sha256 and the existing source/deps/build/private DB; no new full copies.

## Native API/UI pass: native-api-ui-149

Checkpoint UTC: 2026-10-07T08:49:16.307Z. Original 1,250: 880 closed/consolidated, 370 retained. Entire ledger: 1412 rows, 999 closed and 413 open (264 assessment, 149 qualification).

Implemented three native follow-stream/counter improvements and passed453 distinct scoped cases with no skips/exclusions, including30 new cases. Five original actual-value failures prove premature stream publication, false accepted state/discovery and stale follower/following counter writes. Preserved the initial448/450 result, repaired the real counter bug and corrected an uncommitted-pending wire expectation with an added locked-account pending case. Both changelogs updated. Broader durable/HA/Worlds and consolidated release/deployment gates remain open; no newly reviewed unique primary or application deployment claimed.

- native-149-best-effort-stream-commit-effects: Keep keyed local/cluster WebSocket effects separate from cache callbacks, flush after cache effects at outer commit, coalesce final effects, discard rollback effects and retain bounded failure diagnostics without falsifying committed SQL results. 12 regression cases added. Scoped qualification passed: 453 tests; evidence: native-149-scoped-qualification.json, native-149-comparison-evidence.json, native-149-resource-continuity.json.
- native-149-follow-final-projection: Publish current persisted follow state and profiles only after commit, preserve hidden-counter rendering, suppress deleted-actor events and false accepted-peer discovery, retain legitimate committed pending requests for locked actors. 16 regression cases added. Scoped qualification passed: 453 tests; evidence: native-149-scoped-qualification.json, native-149-comparison-evidence.json, native-149-resource-continuity.json.
- native-149-follow-counter-stale-snapshot-writes: Force only the computed follow-counter field through Ecto when a reused stale profile would otherwise suppress a restored SQL value; retain existing remote-synchronization policy and profile fields. 2 regression cases added. Scoped qualification passed: 453 tests; evidence: native-149-scoped-qualification.json, native-149-comparison-evidence.json, native-149-resource-continuity.json.

Canonical source and changelog hashes are recorded. 298 unique source findings are staged across 845 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native149 passes453 distinct scoped cases (30new/423retained), warnings-as-errors compilation and six-owner formatting, with five original actual-value controls. Local follow streams now wait for outer commit, coalesce to current SQL state and retain legitimate locked-account pending updates; stale counter snapshots no longer suppress restored SQL counts. This replaces only the local follow-stream component of Native148. Complete cross-node invalidation, durable eviction/publisher-death recovery, Worlds/place projections, physical-target following-address cleanup and foreign signed/matrix/concurrency qualification. Preserve every inherited media/codec/shared-maintenance coordination, consolidated full BE/FE tests/types/strict lint/build/latest compatible dependencies and vendored security, protocol/matrix/concurrency/migration/cache gate, B-before-A BE rollout, one immutable FE artifact on both nodes and every accessible auth/anon page ten-minute browser/backend soak. No production content writes. Reuse native-149-child-base-owned.sha256 and the existing source/deps/build/private DB; no new full copies.

## Native API/UI pass: native-api-ui-150

Checkpoint UTC: 2026-10-07T09:59:59.545Z. Original 1,250: 880 closed/consolidated, 370 retained. Entire ledger: 1412 rows, 999 closed and 413 open (264 assessment, 149 qualification).

Completed the retained actor-dependent following-address owner/consumer comparison and repaired unconditional no-op follow-counter writes exposed by retained qualification. Internal dependency metadata now protects cached following addresses across target deletion and canonical address refresh without changing public list shapes or visibility policy.485 distinct scoped cases pass (32new/453retained), with five original actual-value failures preserved. Both previously failing real stream cases deliver their required payloads under an explicitly bounded1000ms private-QA deadline. No additional unique primary patch was read or counted. Full release, HA and deployment qualification remain incomplete.

- native-150-following-target-dependencies: Keep target actor-URI dependencies alongside cached following addresses, evict affected followers on physical deletion or canonical address refresh, preserve current public/visibility behavior, recover legacy entries and retain cleanup retry errors. 28 regression cases added. Scoped qualification passed: 485 tests; evidence: native-150-scoped-qualification.json, native-150-comparison-evidence.json, native-150-resource-continuity.json.
- native-150-follow-counter-no-op-write-repair: Compare computed follow counters against persisted SQL values and write only changes, preserving correct timestamps while returning fresh profiles and ordinary stale-user errors. 4 regression cases added. Scoped qualification passed: 485 tests; evidence: native-150-scoped-qualification.json, native-150-comparison-evidence.json, native-150-resource-continuity.json.
- native-149-follow-counter-stale-snapshot-writes: Restore authoritative follow counts even when callers reuse stale profiles; native150 refines the original forced write into a conditional SQL update without changing remote-synchronization policy or untouched profile fields. 0 regression cases added. Scoped qualification passed: 485 tests; evidence: native-150-scoped-qualification.json, native-150-comparison-evidence.json, native-150-resource-continuity.json.

Canonical source and changelog hashes are recorded. 300 unique source findings are staged across 847 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native150 passes485 distinct scoped cases (32new/453retained), five-owner format checks and warnings-as-errors compilation, with five original actual-value failures preserved. Local target-dependent following-address cleanup and canonical refresh now protect current-format projections, conservatively recover legacy cache entries and preserve existing DeleteWorker retries. Unchanged SQL counters no longer rewrite user timestamps; original native149 restored-counter tests remain in the passing cohort. Both retained stream cases deliver actual payloads; only the private QA receive deadline is raised from100ms to1000ms, with measured API-to-public delivery237594us and chat-stream-to-delivery198828us. Complete cross-node invalidation, durable eviction/publication and publisher-death recovery, Worlds/place projections and foreign signed/matrix/concurrency qualification. Preserve every inherited media/codec/shared-maintenance coordination, consolidated full BE/FE tests/types/strict lint/build/latest compatible dependencies and vendored security, protocol/matrix/concurrency/migration/cache gate, B-before-A BE rollout, one immutable FE artifact on both nodes and every accessible auth/anon page ten-minute browser/backend soak. No production content writes. Reuse native-150-counter-base-owned.sha256 and the existing source/deps/build/private DB; no new full copies.

## Native API/UI pass: native-api-ui-151

Checkpoint UTC: 2026-10-07T11:36:03.099Z. Original 1,250: 883 closed/consolidated, 367 retained. Entire ledger: 1412 rows, 1002 closed and 410 open (261 assessment, 149 qualification).

Built the missing shared qualification infrastructure: source-bound resumable receipts, real two-node/independent-SQL fixture, deterministic transaction and listener barriers, node-death/restart controls, exact case inventories and guarded resource cleanup.43 distinct infrastructure cases pass (29runner/14real-node), with strict compilation, nine-owner formatting and shell checks. Three retained CI/worker/listener comparisons are complete without recounting primaries. No full application HA, durable outbox, consolidated release or deployment claim is made.

- native-151-source-bound-qualification-receipts: Add shared dependency-free source/configuration/tool-bound qualification with valid-result reuse, invalidation, ordered prerequisites, complete case/browser/backend evidence, bounded process-tree timeouts/logs and two-generation retention. Reject zero/skipped/missing/duplicate or malformed evidence; preserve diagnostics for failed checks. 29 regression cases added. Scoped qualification passed: 29 tests; evidence: native-151-scoped-qualification.json, native-151-comparison-evidence.json, native-151-resource-continuity.json.
- native-151-real-peer-transaction-and-delivery-fixture: Add guarded real BEAM peers with independent SQL pools/caches, serial owned-schema setup, before/after-commit barriers, actual worker/listener completion, controlled node loss and restart, exact ExUnit inventory and independent cleanup. Prevent exit-time autorun from overwriting completed evidence. Explicitly expose the existing transient callback durability boundary without calling it repaired. 14 regression cases added. Scoped qualification passed: 14 tests; evidence: native-151-scoped-qualification.json, native-151-comparison-evidence.json, native-151-resource-continuity.json.
- native-151-legacy-peer-and-release-safety: Retain and clean up legacy peer handles, use modern bounded peer/RPC APIs, remove warning suppression and unconditional database drops, serialize setup, and refuse production/unmarked storage. Partial release-gate runs cannot print ready to release. Strict compilation/format/shell checks pass; the complete legacy federated endpoint suite and consolidated application qualification remain pending. 0 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 303 unique source findings are staged across 865 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native151 infrastructure is scoped-qualified with43 distinct cases (29Node runner/14real peers), warnings-as-errors compilation, nine-file formatting, shell syntax and independent PostgreSQL/EPMD teardown. Use the frozen native-151-final-readonly-index.json and native-151-private-infrastructure-plan-qualified.json; reuse existing private source/deps/build/DB and the complete91-owner native-151-complete-owned.sha256 foundation. Three CI/worker/listener comparisons close; do not turn generic fixture success into application HA or durable publication qualification. Complete the legacy federated endpoint suite and apply real node/SQL/listener controls to retained cross-node invalidation, durability, migration/concurrency and stream/cache requirements. Preserve all523 inherited followups and all consolidated BE/FE/dependency/security/vendor/matrix/browser gates, B-before-A rollout, one immutable FE artifact and every accessible auth/anon page ten-minute browser/backend soak. No production content writes, .99 use, full clones or accumulating backups.

## Native API/UI pass: native-api-ui-152

Checkpoint UTC: 2026-10-07T13:03:46.510Z. Original 1,250: 884 closed/consolidated, 366 retained. Entire ledger: 1412 rows, 1003 closed and 409 open (260 assessment, 149 qualification).

Build the next shared qualification layer rather than restart commit screening: real application transactions, competing SQL decisions, private per-node caches and actual relationship streaming. The cohort exposed and repairs connected-peer cache retirement and compiled-provider isolation. Scoped proof:28 real-node cases plus134 complete single-node controls and29 still-valid Node receipt cases (191 distinct). Warnings-as-errors compilation and10 distinct changed Elixir files formatted;98 private foundation guards and independent fixture/resource cleanup pass. The first application/mock-provider failure and local manifest/transport/capability errors are preserved. Close only the concrete Pixelfed cache ownership/namespace comparison; keep HA durability, Worlds/place, full release/security/vendor/dependency qualification, deployment and browser soak requirements open. BE code and BE/FE qualification documentation are canonical; no FE UI change or live rollout is claimed.

- native-152-real-application-ha-fixtures: Extend the private two-node fixture to execute real User/FollowingRelationship transactions, acknowledge controlled commit/rollback and SQL contention, observe actual cross-node relationship JSON, retain asynchronous streamer worker failures, restart peers and clean account fixtures by owned IDs. No production data or fake cache/stream success. 14 regression cases added. Scoped qualification passed: 28 tests; evidence: native-152-scoped-qualification.json, native-152-comparison-evidence.json, native-152-resource-continuity.json.
- native-152-postcommit-peer-cache-retirement: Add bounded typed cache eviction across connected nodes before relationship stream publication. Follow/counter, target-address and physical-account cache retirement preserve transaction rollback, unrelated warm entries and membership exclusions. Release local cache locks before peer RPC; failures remain explicit. Disconnected-node durable repair remains pending. 0 regression cases added. Scoped qualification passed: 162 tests; evidence: native-152-scoped-qualification.json, native-152-comparison-evidence.json, native-152-resource-continuity.json.
- native-152-runtime-cache-provider-boundary: Select the User and account-rendering cache adapter at runtime so independent QA nodes use real Cachex while ordinary unit tests retain the existing mock-provider contract. Do not start a mock server in real-node fixtures to hide a compiled-provider defect. 0 regression cases added. Scoped qualification passed: 162 tests; evidence: native-152-scoped-qualification.json, native-152-comparison-evidence.json, native-152-resource-continuity.json.

Canonical source and changelog hashes are recorded. 306 unique source findings are staged across 871 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native152 scoped application infrastructure is qualified:28 real HA cases,134 single-node controls and29 reused receipt cases;191 distinct,14 new. Continue the149 retained qualification rows by behavior cohort on the same98-file guarded private foundation; this partial foundation is not the complete canonical release. Next priorities: durable missed-callback/disconnected-peer recovery, accepted-follow/deletion qualification and Worlds/place move/removal. Do not repeat the original1250 review or silently close their full release requirements. The old broad goal remains paused; this user-requested infrastructure batch is separate. No native146-152 live deployment is claimed; both live nodes remain on uf-peer-media-20261002 v3.8.0.

## Native API/UI pass: native-api-ui-153

Checkpoint UTC: 2026-10-07T17:32:06.950Z. Original 1,250: 885 closed/consolidated, 365 retained. Entire ledger: 1412 rows, 1004 closed and 408 open (259 assessment, 149 qualification).

Extend reusable HA qualification through actual native event creation and cache-backed JSON/calendar display. Implement partial event-edit/date preservation, locked current-row patches and banner ownership; retire connected Object/HTTP caches only after commit.37 HA and249 API/transaction cases pass against one 121-file guarded private foundation;29 unchanged receipt cases remain valid (315 distinct,32 new). Preserve actual startup/provider/parser and schema-test failures with their corrections. Close only the place-cache native comparison; keep the location row, disconnected/durable repair, complete release/security qualification, live deployment and page/backend soaks open. Broad goal remains active; no production writes or FE runtime/asset change.

- native-153-event-partial-edit-and-banner-authority: Preserve omitted event fields, parse retained dates, validate semantic edits and build patches against the locked current row. Explicit null clears only owned fields. Banner IDs use bounded parsing and existing uploaded-media owner/type authorization. Non-events and malformed edits return client errors; schema rejection stays400 and semantic rejection422. 23 regression cases added. Scoped qualification passed: 23 tests; evidence: native-153-scoped-qualification.json, native-153-comparison-evidence.json, native-153-resource-continuity.json.
- native-153-connected-object-projection-retirement: Retire connected peers' object and HTTP response caches after commit with bounded identity-only messages and no local lock held across peer RPC. Use runtime cache adapters for real event persistence/rendering. SQL remains authoritative; rollback and unrelated caches remain intact. Disconnected peers and missed callback durability are not closed. 8 regression cases added. Scoped qualification passed: 37 tests; evidence: native-153-scoped-qualification.json, native-153-comparison-evidence.json, native-153-resource-continuity.json.
- native-153-real-event-parent-and-fixture-contract: Run HA parent with ordinary private SQL connections, real Cachex and actual pipeline providers rather than unit mocks. Start renderer parser pools on independent peers; own organizer Join plus Create/Object IDs before fixture commit. TransferTask chooses Sandbox checkin from the actual pool capability, not merely Mix.env. Preserve unit Sandbox/Mox contracts. 1 regression cases added. Scoped qualification passed: 286 tests; evidence: native-153-scoped-qualification.json, native-153-comparison-evidence.json, native-153-resource-continuity.json.

Canonical source and changelog hashes are recorded. 309 unique source findings are staged across 877 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native153 source/case-bound infrastructure passes37 HA and249 API/transaction cases plus29 unchanged receipt controls (315 distinct,32 new). Continue remaining assessment and149 consolidated qualification rows using the same121-owner private foundation, not a full clone or the original1250 restart. The broader goal is active, not paused. Connected event/place projections and native partial API contracts are scoped-qualified; durable missed callbacks/disconnected peers, all inherited protocol/migration/concurrency/maintenance contracts, full BE/FE tests/types/strict lint/build/latest compatible and vendored dependency security, B-before-A BE rollout, one immutable FE artifact and every accessible auth/anon page ten-minute browser/backend soak remain required. No native146-153 live deployment; both live nodes remain on uf-peer-media-20261002 v3.8.0. No production test posts, follows, reactions, DMs, accounts or tokens.

## Native API/UI pass: native-api-ui-154

Checkpoint UTC: 2026-10-07T19:00:57.103Z. Original 1,250: 887 closed/consolidated, 363 retained. Entire ledger: 1412 rows, 1006 closed and 406 open (257 assessment, 149 qualification).

Reuse the established private source/deps/build/database, add real SQL-backed deletion/scheduler controls and bounded machine-readable failure diagnostics. Actor-bound deletion now scans stored edges in keyset batches, propagates and rolls back incomplete edge/Undo/counter work, only authors local follower Undo, retains completed progress, and has a real default retry budget. Nested worker inserts disable inner retries in their owning SQL transaction. 43 distinct scoped cases pass (27 new, 16 existing controls); preliminary/intermediate runs are not added to that count. Two retained comparisons close, two selected comparisons retain explicit missing proof. Full objective, all remaining qualification obligations, consolidated strict release tests/lint/dependency/vendor/security checks, deployment and browser/backend soak remain incomplete.

- UF-DELETE-RELATIONSHIP-DURABILITY: Make purged account follow cleanup bounded, actor-authorized and atomic per edge, retain retryable failures and completed progress, cover inactive/pending actors, and give deletion work a bounded default retry budget while retaining operator policy. 20 regression cases added. Scoped qualification passed: 36 tests; evidence: native-154-scoped-qualification.json, native-154-qualified-exunit.json.
- UF-WORKER-OUTER-TRANSACTION-ENQUEUE: Pass retry:false to nested Oban inserts so an already-aborted outer transaction is not retried internally; the real inserted job obeys its owning transaction rollback. 1 regression cases added. Scoped qualification passed: 1 tests; evidence: native-154-scoped-qualification.json, native-154-qualified-exunit.json, native-154-queue-repository-contract.json.
- UF-QUALIFICATION-CASE-FAILURE-DIAGNOSTICS: Separate the report formatter into test support and record bounded per-case failure reasons and argument-free stack locations; failed, unknown, skipped and excluded outcomes cannot become passes. 6 regression cases added. Scoped qualification passed: 6 tests; evidence: native-154-scoped-qualification.json, native-154-qualified-exunit.json.

Canonical source and changelog hashes are recorded. 312 unique source findings are staged across 881 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Resume from native-api-ui-154 with the complete remaining assessment and all 149 qualification rows. Do not restart the original corpus or count already recovered primaries again; the goal remains active and incomplete.
- Retain Discourse 00686b8f0f319b5e96e37bcef3ad7e807a7575f8 for actual provider-specific asynchronous HTTP 429 batch-gate proof, and Fedify 40d04aef4365fbe53b44384715dcd9adb2b9ceb9 for full listener init-abort, active-drain and parent SQL shutdown-order proof. Cleanup/engine tests and synchronous explicit UNLISTEN source are not substitutes.
- Native146-154 accumulated source still requires consolidated strict tests/lint/dependency/vendor/security qualification, stock-matrix coverage, B-before-A HA deployment and every accessible page ten-minute browser/backend soak. Scoped 43-case evidence is not release readiness, full group workflow proof, full producer/listener qualification or durable partition/outbox recovery.
- Preserve private source/deps/build/database, evidence and owned foundations; keep PostgreSQL/private VMs stopped after qualification and remove only the literal current-batch transport/staging targets. No production test posts, follows, reactions, messages, users, tokens, full clones or accumulating backups.

## Native API/UI pass: native-api-ui-155

Checkpoint UTC: 2026-10-07T19:39:46.951Z. Original 1,250: 887 closed/consolidated, 363 retained. Entire ledger: 1412 rows, 1006 closed and 406 open (257 assessment, 149 qualification).

Add source-owned exact coverage inventories for structured ExUnit cases, TAP, Vitest and browser routes/nodes; bind inventories and validator implementation to reusable evidence, reject required files represented only by exclusions, reject missing/non-string IDs before regex coercion, and keep CLI output compact while retaining full failures and bounded logs. 60 fresh Node controls pass (31 new,29 existing) with no skips; the standalone FE engine/inventory preflight also passes. The preliminary59 run is not added to the final60 count. Native154 real SQL/deletion/scheduler43-case evidence remains separate, not rerun or recounted. These are qualification tools, not proof of a full route inventory, stock matrix, application HA or browser soak. Close no additional comparisons merely because this new infrastructure passes; all406 open rows and149 qualification obligations, the overall objective, consolidated strict/dependency/vendor/security checks and deployment remain pending.

- UF-QUALIFICATION-SOURCE-OWNED-COVERAGE: Independently registered, exact and source-bound suite coverage cannot disappear behind a passing process; required files need selected executed cases, changed manifests invalidate affected cohorts and dependents, IDs are explicitly typed, and CLI summaries preserve failures without flooding context with log tails. 31 regression cases added. Scoped qualification passed: 60 tests; evidence: native-155-scoped-qualification.json, native-155-qualified-case-inventory.json, qualification-native155-be/latest.json, qualification-native155-fe/latest.json.

Canonical source and changelog hashes are recorded. 313 unique source findings are staged across 886 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Resume after native-api-ui-155 with all406 open comparisons (257assessment,149qualification). Reuse the new source-owned inventories and actual native154 SQL/scheduler/rollback fixtures rather than restarting primary screens or rebuilding source/deps/database copies.
- Fedify e12efd6328281ae40169d25cc63bfa0a41cdd10c remains open for complete matrix/page registration and required-skip policy proof; a generic exact-contract validator and synthetic browser reports are not that coverage. Bonfire4c7e7d8096d69ce4ad886aba9bcbd4765a05be64 remains open for the native configuration-derived compiled-artifact consumer boundary; cache-cohort fixtures are not stitched-schema proof.
- Native146-155 still needs consolidated strict tests/lint/dependency/vendor/security checks, required stock-peer coverage, B-before-A HA deployment and every accessible page ten-minute browser/backend soak. Scope passes never upgrade the global goal or deployment status.
- The private QA132-owner native154 foundation is retained, PostgreSQL/private VMs/listeners stopped and literal native154 staging/transports cleaned. Native155 changes are local Node qualification tooling; the private QA foundation has not silently been relabeled native155. No production content writes, full clones or accumulating backups.

## Native API/UI pass: native-api-ui-156

Checkpoint UTC: 2026-10-07T21:02:49.084Z. Original 1,250: 888 closed/consolidated, 362 retained. Entire ledger: 1412 rows, 1007 closed and 405 open (256 assessment, 149 qualification).

Turn catalogue comparisons into native consumer infrastructure: batch current SQL author/work references, latest indexed Create identities and creator/block/follow policy; enforce current privacy and verified handle/source domain exclusions without dropping accepted-follow exceptions. A reusable synchronous SQL telemetry probe has positive/isolation/error controls, and source-owned coverage requires all53 actual catalogue, creation/editing and OAuth cases. 53 final tests pass (18new,35old), including committed cache-to-private transitions outside sandbox transactions and a seven-query cap for a full16-item page. Correct two disclosed fixture defects and retain the failed51/53 run without adding its repeated cases. Recover the already captured exact NeoDB primary rather than rereading the corpus; close its native visibility/cache comparison, not the separate remote shelf or null-presence comparisons. Strict changed-owner formatting and warnings-as-errors compilation pass. Canonical BE runtime/tests and BE/FE qualification notes/changelogs are updated; FE runtime is unchanged. Full release gates, all149 qualification obligations, stock matrix, dependency/vendor/security audit, HA deployment and browser soak remain incomplete.

- UF-CATALOGUE-FRESH-VISIBILITY-BATCHES: Discovery and author/work references use bounded fresh SQL instead of per-record cached hydration; current viewer, creator, block expiry, follow and domain/handle policy are enforced, with cursor progress through excluded windows and unchanged read-only/owner-edit API contracts. 14 regression cases added. Scoped qualification passed: 53 tests; evidence: native-156-scoped-qualification.json, native-156-qualified-exunit.json, native-156-comparison-evidence.json, native-156-final-readonly-index.json, native-156-resource-continuity.json.
- UF-QUALIFICATION-REPOSITORY-QUERY-PROBE: Reusable correlated telemetry observes actual synchronous SQL, excludes other processes and cleans up after failures; a source-owned inventory makes committed cache/privacy and query-budget controls mandatory rather than inferring coverage from a passing process. 4 regression cases added. Scoped qualification passed: 53 tests; evidence: native-156-scoped-qualification.json, native-156-qualified-exunit.json, native-156-comparison-evidence.json, native-156-final-readonly-index.json, native-156-resource-continuity.json.

Canonical source and changelog hashes are recorded. 315 unique source findings are staged across 891 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Resume after native-api-ui-156, not the initial corpus. One native catalogue/cache comparison is closed; NeoDB431106f301752d9f9d83e4535fc0767738111048 still needs the actual remote shelf complete-snapshot/alias/pending-item workflow, and Fedifybd62586c4c80e545f142921e5db82d3ee66eb5d8 still needs its separate native nullable cache-consumer comparison. Basic ordered metadata references do not close those rows.
- Use CatalogueVisibility and RepositoryQueryProbe for appropriate native workflow cohorts. The53-case source-owned book catalogue inventory is not the full matrix or every-page inventory. Frontend continuation through empty excluded catalogue windows belongs in the registered browser workflow qualification; backend cursor tests do not prove UI behavior.
- Native146-156 still requires consolidated strict tests/lint/dependency/vendor/security checks, required stock-peer coverage, B-before-A HA deployment and every accessible page ten-minute authenticated/anonymous browser/backend soak. The original goal remains active, not achieved.
- The current private QA foundation is142 owners in native-156-complete-owned-r2.sha256, digest11a6e10a84179f292442068db4869cc0872b30fd6575683f1a841319969f4593. Independent closeout confirms private PostgreSQL/VMs/listeners stopped. Reuse its single source/deps/build/DB; do not silently relabel an older foundation. No production content writes, full clones or accumulated backups.

## Native API/UI pass: native-api-ui-157

Checkpoint UTC: 2026-10-07T22:26:30.103Z. Original 1,250: 892 closed/consolidated, 358 retained. Entire ledger: 1412 rows, 1011 closed and 401 open (251 assessment, 150 qualification).

Add a reusable native media-storage fixture and exact56-case inventory covering configured avatar storage, selected-adapter URL identity, final-filter byte/type admission, opaque local names, guarded S3 migration and immutable owner-scoped media metadata. Repair real upload URL/admission and migration dispatch defects instead of claiming new byte-replacement or digest-blocklist APIs. All56 media cases pass (33new,23baseline); all63 shared runner cases pass (3new,60baseline). The old runner fails all3 new preflight controls; those negative executions add no positive case count. Both BE/FE runners now resolve coverage contracts before tool probes or child launch while preserving independent cohorts and final mutation checks. Disclosed fixture compilation/expectation failures and the wrong-inventory parent failure remain evidence, not successful qualification or repeated case credit. Four Pixelfed native comparisons close; the actual two-node/NAS alignment comparison moves to stage5 and remains open. Correct the missing native156 catalogue/query-probe user-facing changelog entries, and update native157 BE/FE changelogs and notes. Reuse the single private QA source/deps/build/DB; independent checks verify its157-owner foundation and stopped private PostgreSQL/VMs/listeners. Full release gates, stock peers, browser soaks and deployment remain incomplete.

- UF-UPLOAD-STORAGE-POLICY: Selected-adapter URLs and final-byte admission are authoritative; S3 migration rejects lossy aliases before writes/deletion and keeps normal source errors within the uploader contract. 23 regression cases added. Scoped qualification passed: 56 tests; evidence: native-157-scoped-qualification.json, native-157-qualified-exunit.json, native-157-negative-runner-proof.json, native-157-resource-continuity.json, native-157-final-readonly-index.json, native-157-comparison-evidence.json.
- UF-QUALIFICATION-OWNED-MEDIA-FIXTURE: Reusable isolated media bytes, owner/nonowner metadata tests and current SQL references make adapter/migration/retention comparisons testable without production writes or false HA claims. 10 regression cases added. Scoped qualification passed: 56 tests; evidence: native-157-scoped-qualification.json, native-157-qualified-exunit.json, native-157-negative-runner-proof.json, native-157-resource-continuity.json, native-157-final-readonly-index.json, native-157-comparison-evidence.json.
- UF-QUALIFICATION-COVERAGE-PREFLIGHT: Both shared runners validate coverage inventories before expensive probing/execution; invalid prerequisites block dependents, not unrelated jobs. Exact new controls reject the frozen previous implementation. 3 regression cases added. Scoped qualification passed: 63 tests; evidence: native-157-scoped-qualification.json, native-157-qualified-exunit.json, native-157-negative-runner-proof.json, native-157-resource-continuity.json, native-157-final-readonly-index.json, native-157-comparison-evidence.json.

Canonical source and changelog hashes are recorded. 318 unique source findings are staged across 899 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Resume from native-api-ui-157. Four native media comparisons close; Pixelfed398a3dd3ba9008326d64256fad2d33dd66c80786 stays open at stage5 for real social-a/social-b/NAS storage policy and connected replica convergence. A marked temporary directory and mocked S3 dispatch do not prove operational HA.
- Use the reusable upload fixture, current SQL reference controls and source-owned media inventory for matching cohorts. WordPress4a8320de0e74c1d40686f731b111ea69f12d708e still needs actual remote avatar download/cache identity controls; post-filter upload checks alone do not prove its one-download/one-file cache requirement. Its complete existing primary was recovered here without new corpus credit.
- The119 distinct scoped cases (36new,83baseline) are not the full matrix, browser audit or release. Three deliberately failing old-runner controls are negative proof, not another three passed tests. Both canonical runners and inventories match; frontend UI/runtime assets are unchanged.
- Native146-157 still requires consolidated strict tests/lint/dependency/vendor/security checks, required stock peers, B-before-A HA deployment and every accessible page ten-minute authenticated/anonymous browser/backend soak. The original goal remains active, not achieved.
- The current reused private QA foundation has157 owners in native-157-complete-owned-r4.sha256, digestff0c43efa1575384a9bd6acc6172f588c41fd2df06c565c166ac870fdc93dc8b. Independent closeout verifies private PostgreSQL/VMs/listeners stopped; build growth is24KiB versus the phase baseline. No production social writes, .99 use, full clones or production backups.

## Native API/UI pass: native-api-ui-158

Checkpoint UTC: 2026-10-07T23:08:17.407Z. Original 1,250: 894 closed/consolidated, 356 retained. Entire ledger: 1412 rows, 1013 closed and 399 open (249 assessment, 150 qualification).

Add a reusable counted real-WebP/Cachex remote-media consumer fixture and independent57-case inventory. Repair two concrete defects: cached preview responses bypassed current media bans, and local-media classification accepted a hostname prefix instead of the parsed origin. All57 distinct scoped cases pass (16new,41baseline). The original source fails all8 expected controls; source restoration and a subsequent repaired-build57-case pass are separately proven, without extra case credit. Fix the production-shaped hostname control disclosed by the initial negative run rather than hiding that failure. Close native stable-preview and cache-presence consumer comparisons; retain the complete derived-resource parent policy, private media reconciliation and actual HA/NAS convergence requirements. Both canonical changelogs/docs are updated; frontend runtime assets remain unchanged. Reuse the same167-owner private QA source/deps/build/DB, independently prove all private PostgreSQL/VMs/listeners stopped and retain exact source evidence. Full release gates, stock peers, browser/backend soaks and deployment are still required.

- UF-MEDIA-PROXY-SHARED-PREVIEW-ADMISSION: Original and derived preview requests use the same current fetch/ban admission before cached output, including nil/false presence and explicit unban. 5 regression cases added. Scoped qualification passed: 57 tests; evidence: native-158-scoped-qualification.json, native-158-qualified-exunit.json, native-158-negative-r2-private-proof.json, native-158-resource-continuity.json, native-158-final-readonly-index.json, native-158-comparison-evidence.json.
- UF-MEDIA-PROXY-EXACT-LOCAL-ORIGIN: Only the parsed configured origin with matching scheme/effective port, case-insensitive host and no credentials is local; malformed and lookalike URLs cannot bypass proxy identity. 4 regression cases added. Scoped qualification passed: 57 tests; evidence: native-158-scoped-qualification.json, native-158-qualified-exunit.json, native-158-negative-r2-private-proof.json, native-158-resource-continuity.json, native-158-final-readonly-index.json, native-158-comparison-evidence.json.
- UF-QUALIFICATION-REMOTE-MEDIA-CONSUMER-FIXTURE: Counted HTTP attempts, real WebP decoding and actual Cachex state qualify stable repeated previews, failure presence and owned temporary cleanup without persistent downloads or fictitious wire/HA coverage. 7 regression cases added. Scoped qualification passed: 57 tests; evidence: native-158-scoped-qualification.json, native-158-qualified-exunit.json, native-158-negative-r2-private-proof.json, native-158-resource-continuity.json, native-158-final-readonly-index.json, native-158-comparison-evidence.json.

Canonical source and changelog hashes are recorded. 321 unique source findings are staged across 902 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Resume from native-api-ui-158 rather than re-screening the corpus. Two native media/cache consumer comparisons close; complete Discourse Worlds parent-policy and private-resource reconciliation stay open, as does actual social-a/social-b/NAS convergence.
- The reusable remote-media fixture drives actual WebP conversion and real Cachex behind counted HTTP mocks. Its57 distinct cases and8 deliberately failing old-source controls do not prove every avatar UI, public wire delivery, foreign KV/CAS, connected cache purge, private attachments or browser behavior.
- The corrected production-shaped hostname fixture has the same16 case identities, not an extra test. Original source was restored and the repaired build recompiled/requalified after the negative overlay. Frontend assets did not change.
- Native146-158 still requires consolidated strict tests/lint/dependency/vendor/security checks, required stock peers, B-before-A HA deployment and every accessible page ten-minute authenticated/anonymous browser/backend soak. The original goal remains active, not achieved.
- Reuse the current167-owner QA foundation native-158-complete-owned-r2.sha256, digestb18d8e9070ee0260e3e94be6d6a5519dfa3cf0343be3d7961ecb37b48e663b96. Independent closeout proves private PostgreSQL/VMs/listeners stopped. No production social writes, .99 use, full clones or production backups.

## Native API/UI pass: native-api-ui-159

Checkpoint UTC: 2026-10-08T00:44:33.296Z. Original 1,250: 896 closed/consolidated, 354 retained. Entire ledger: 1412 rows, 1015 closed and 397 open (247 assessment, 150 qualification).

Build a reusable independently inventoried50-case real RSA/Ed25519, SQL-actor, counted-fetch and Cachex/Courier fixture rather than repeating corpus screens. Repair early modern request admission, wrong algorithm/key-family acceptance, bounded signature/key workload and fresh explicitly declared family rotation. All50 distinct scoped checks pass (33new,17baseline); the original runtime fails21, including all16 required source-defect controls, and the restored repaired build is recompiled and passes again. Correct and preserve two harness faults instead of crediting them: the ordinary federation-disable guard and an outside-QA foundation path. Add safe private preflight line/status diagnostics, proven by two independently rejected inputs without extra case credit. Close two native comparisons; retain the fully reviewed portable transport/document-proof merge at stage4. Update both canonical changelogs/docs, with no frontend runtime asset changes. Reuse one182-owner private source/deps/build/database, independently prove PostgreSQL/VMs/listeners stopped; build grows44KiB and DB96KiB, with no new clone or production backup. Full release gates, stock peers, browser/backend soaks and HA deployment remain required.

- UF-RFC9421-EARLY-REQUEST-POLICY: Validate replay age, body-digest handoff and bounded valid authority/header metadata before any actor/key discovery. 6 regression cases added. Scoped qualification passed: 50 tests; evidence: native-159-scoped-qualification.json, native-159-qualified-exunit.json, native-159-negative-private-proof.json, native-159-private-launcher-diagnostics.json, native-159-resource-continuity.json, native-159-final-readonly-index.json, native-159-comparison-evidence.json.
- UF-RFC9421-DECLARED-ALGORITHM-KEY-FAMILY: Explicit algorithm parameters must match the actual RSA/Ed25519 key before verification; absent algorithms retain compatible key-directed checking. 6 regression cases added. Scoped qualification passed: 50 tests; evidence: native-159-scoped-qualification.json, native-159-qualified-exunit.json, native-159-negative-private-proof.json, native-159-private-launcher-diagnostics.json, native-159-resource-continuity.json, native-159-final-readonly-index.json, native-159-comparison-evidence.json.
- UF-SIGNATURE-BOUNDED-CANDIDATE-WORK: Bound modern header bytes, dictionary members, components and parameters, plus native current/historical cryptographic key candidates, without discounting unusable members. 8 regression cases added. Scoped qualification passed: 50 tests; evidence: native-159-scoped-qualification.json, native-159-qualified-exunit.json, native-159-negative-private-proof.json, native-159-private-launcher-diagnostics.json, native-159-resource-continuity.json, native-159-final-readonly-index.json, native-159-comparison-evidence.json.
- UF-SIGNATURE-BOUNDED-FAMILY-ROTATION: Recover fresh cached actors after an explicitly declared RSA/Ed25519 family rotation with an expiring per-node actor claim, actual signature verification, historical-key-first checking and one claimant under Courier concurrency. 9 regression cases added. Scoped qualification passed: 50 tests; evidence: native-159-scoped-qualification.json, native-159-qualified-exunit.json, native-159-negative-private-proof.json, native-159-private-launcher-diagnostics.json, native-159-resource-continuity.json, native-159-final-readonly-index.json, native-159-comparison-evidence.json.
- UF-QUALIFICATION-COUNTED-SIGNATURE-FIXTURE: Reusable real RSA/Ed25519 wire requests, SQL actors, counted HTTP attempts, actual Cachex state/Courier and owned teardown prove immutable native identity without mocked cryptographic success. 4 regression cases added. Scoped qualification passed: 50 tests; evidence: native-159-scoped-qualification.json, native-159-qualified-exunit.json, native-159-negative-private-proof.json, native-159-private-launcher-diagnostics.json, native-159-resource-continuity.json, native-159-final-readonly-index.json, native-159-comparison-evidence.json.
- UF-QUALIFICATION-PRIVATE-PREFLIGHT-DIAGNOSTICS: Private launcher guard errors identify line and status without dumping commands, caller values or environment secrets. Outside-root foundations and invalid scopes reject before any namespace/database/result creation. 0 regression cases added. Scoped qualification passed: 50 tests; evidence: native-159-scoped-qualification.json, native-159-qualified-exunit.json, native-159-negative-private-proof.json, native-159-private-launcher-diagnostics.json, native-159-resource-continuity.json, native-159-final-readonly-index.json, native-159-comparison-evidence.json.

Canonical source and changelog hashes are recorded. 327 unique source findings are staged across 905 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Resume from native-api-ui-159, not from the initial1250 selection. Native explicit-family rotation and bounded-work consumer comparisons close; the complete portable actor/gateway transport and verified document-proof merge remains at stage4.
- The reusable signature fixture has50 distinct controls (33new,17baseline),21 original-runtime failures with16 required actual defect checks, actual Courier concurrency and counted actor fetches. Repeated passes are not extra case credit. It does not prove raw-body middleware, public wire, portable actors or cluster-global refresh budgeting.
- Both disclosed harness faults are corrected and retained as failures, not hidden tests or exemptions. Private launcher guard diagnostics are safe line/status messages; two preflight probes reject before namespace/DB/result creation. A post-qualification documentation-only namespace/diagnostic correction leaves all six qualified runtime owners unchanged.
- Complete Discourse Worlds parent-policy/private-resource comparisons and actual social-a/social-b/NAS convergence remain open. Ordinary omitted-label and same-family signature failures retain the existing normal freshness cooldown; do not claim universal forced rotation recovery.
- Native146-159 still needs consolidated strict tests/lint/dependency/vendor/security checks, required stock peers, B-before-A HA deployment and every accessible page ten-minute authenticated/anonymous browser/backend soak. The original goal remains active, not achieved.
- Reuse the current182-owner QA foundation native-159-complete-owned-r4.sha256, digestee34f4e50609812f1c6f0312ff9595dfb60135967150a3d327e090c52be644b6. Independent closeout proves private PostgreSQL/VMs/listeners stopped. No production social writes, .99 use, full clones or production backups.

## Native API/UI pass: native-api-ui-160

Checkpoint UTC: 2026-10-08T03:01:48.947Z. Original 1,250: 898 closed/consolidated, 352 retained. Entire ledger: 1412 rows, 1017 closed and 395 open (245 assessment, 150 qualification).

Infrastructure-led implementation rather than repeated screening: owned DNS deadlines, error-preserving resolver-family/backend dispatch, typed actor/worker/cache/janitor retry policy, and bounded exact frozen-source recovery. Two retained Fedify comparisons close on 58 distinct real ExUnit cases plus 10 distinct Node controls; repeated runs are not extra test credit. The original eight runtime owners fail 28 cases including 21 required defects, then the restored repaired build passes all 58 again. Canonical BE runtime/tests/tooling and both BE/FE documentation/changelogs are updated; FE runtime and production HA deployment are unchanged. Reuse the single private QA source/deps/build/PostgreSQL installation. Consolidated release and browser qualification remain required.

- native-owned-dns-deadline-and-worker-lifetime: Give DNS validation one bounded caller deadline with owned BEAM lookup workers and cleanup on timeout, callback failure or caller death; do not claim native operating-system lookup cancellation. 10 regression cases added. Scoped qualification passed: 10 tests; evidence: native-160-scoped-qualification-proof.json, native-160-restored-exunit.json, native-160-negative-private-proof.json, native-160-negative-exunit.json, native-160-independent-resource-audit.log.
- native-complete-dns-family-error-preservation: Validate both DNS families without treating timeout or SERVFAIL as absent records, preserve configured DNS/hosts/native lookup order, avoid local search-domain substitution and keep private destinations terminal. 24 regression cases added. Scoped qualification passed: 24 tests; evidence: native-160-scoped-qualification-proof.json, native-160-restored-exunit.json, native-160-negative-private-proof.json, native-160-negative-exunit.json, native-160-independent-resource-audit.log.
- native-dns-actor-retry-cache-janitor-policy: Preserve actor DNS/private-address errors, retry temporary DNS outcomes within worker attempt budgets, use the short real failure-cache TTL and let the SQL janitor retire exhausted retries without discarding fresh or executing work. 24 regression cases added. Scoped qualification passed: 24 tests; evidence: native-160-scoped-qualification-proof.json, native-160-restored-exunit.json, native-160-negative-private-proof.json, native-160-negative-exunit.json, native-160-independent-resource-audit.log.
- native-frozen-source-exact-ownership-recovery: Recover only exact hash-pinned current source from bounded frozen evidence; reject missing, stale, corrupt or oversized owners rather than rereading the canonical tree or borrowing older bodies. 10 regression cases added. Scoped qualification passed: 10 tests; evidence: native-160-scoped-qualification-proof.json, native-160-node-tests.tap, native-160-current-locator.stdout, native-160-current-frozen-requests.json, native-160-current-frozen-owners.json.

Canonical source and changelog hashes are recorded. 331 unique source findings are staged across 918 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Use native160 real DNS/deadline/actor/retry/cache/janitor fixtures and exact frozen-source recovery for remaining capability, signed-fetch and discovery comparisons. The total redirect/HTML/Link/body/proof/visited-set budget and portable gateway/document authority remain open; DNS-only proof cannot close them.
- Native160 has 68 distinct scoped controls, 28 original-runtime failures with 21 required defect checks, repaired source/build restoration and independent private PostgreSQL/BEAM/EPMD teardown. Native OS lookup cancellation is not promised. Preserve inherited consolidated BE/FE strict tests/types/lint/build, compatible dependency/vendor-security, matrix/migration/concurrency, B-before-A rollout, immutable FE artifact and every accessible auth/anon ten-minute browser/backend soak requirements. No production social writes, retired .99, full clones or accumulating backups.
- Owned native160 local stage/archive cleanup (5,412,734 bytes) remains pending after a tool-policy rejection before PowerShell execution. No alternate deletion method was attempted. Reuse native-160-local-cleanup-plan.json; retain source proofs and the single QA source/deps/build/private database installation.

## Native API/UI pass: native-api-ui-161

Checkpoint UTC: 2026-10-08T04:47:27.085Z. Original 1,250: 901 closed/consolidated, 349 retained. Entire ledger: 1412 rows, 1020 closed and 392 open (241 assessment, 151 qualification).

Infrastructure-led source implementation: one owned ActivityPub document-discovery budget, reusable real HTTP wire/signature/cancellation controls, fail-closed capability evidence and exact DNS resolver restoration. Forty document controls and one DNS restoration regression are new; fifty-eight existing DNS/worker/cache/janitor controls are retained, with six distinct evidence-contract controls. The original five document runtime owners fail fifteen cases including seven required defects; the original DNS fixture fails its new restoration case. Full repaired-source qualification, stock peers, key/context ownership and HA rollout remain separate. Three comparisons close or consolidate and the underlying broad Fedify security owner remains open with concrete key/context obligations; no unaffected-security or release/deployment claim.

- native-shared-activitypub-document-discovery-budget: Owned private ETS state and complete HTTP discovery accounting preserve public-address checks, per-hop signatures, validated identifiers and bounded retry/cache outcomes. 40 regression cases added. Scoped qualification passed: 40 tests; evidence: native-161-scoped-qualification-proof.json, native-161-positive-exunit.json, native-161-negative-private-proof.json, native-161-restored-exunit.json.
- native-reusable-document-wire-and-capability-qualification: Reusable counted loopback HTTP peer proves real request/socket/signature behavior without public or production writes. Exact inventories reject incomplete capability evidence; physical resource and original-runtime receipts stay separate from release readiness. 0 regression cases added. Scoped qualification passed: 32 tests; evidence: native-161-scoped-qualification-proof.json, native-161-capability-evidence-proof.json, native-161-independent-resource-audit.log.
- native-exact-resolver-file-snapshot-restoration: Restore resolver-file configuration before explicit captured values because the file reload can replace nameserver/search settings. Preserve empty captured lists and test the real OTP behavior without clearing shared caches. 1 regression cases added. Scoped qualification passed: 1 tests; evidence: native-161-scoped-qualification-proof.json, native-161-dns-fixture-negative-private-proof.json, native-161-restored-exunit.json.

Canonical source and changelog hashes are recorded. 334 unique source findings are staged across 928 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Use native161 owned DNS/document/real-wire fixtures and exact inventories for retained comparisons. Underlying Fedify2659f5ae still needs explicit actor-key, JSON-LD/context, canonical HTML and portable gateway/proof authority ownership; object/collection scoped qualification does not certify those paths.
- Native161 adds forty document controls and one exact resolver restoration regression; fifty-eight existing DNS/worker/cache/janitor controls plus six distinct evidence-contract controls are retained. Original document/runtime and DNS-fixture negative controls must remain immutable and byte-pinned. Reuse the single private QA source/deps/build/PostgreSQL installation; no public/production social writes, full clones or accumulating backups.
- Consolidated BE/FE strict tests/types/lint/build, compatible dependency/vendor-security, stock matrix/migration/concurrency, B-before-A HA rollout, immutable FE artifact and every accessible auth/anon ten-minute browser/backend soak remain required before release/deployment. Native OS DNS cancellation, actual denied socket permissions, real TLS and broad portable-key trust are not claimed by these fixtures.

## Native API/UI pass: native-api-ui-162

Checkpoint UTC: 2026-10-08T06:56:46.475Z. Original 1,250: 903 closed/consolidated, 347 retained. Entire ledger: 1412 rows, 1022 closed and 390 open (238 assessment, 152 qualification).

Compared three complete Fedify primary patches, closing two native structural context comparisons while retaining two explicit security/trust owners. Added shared-key authority/budget repair, standard owned-worker caller/diagnostic context, reusable native key/proof controls and public-DNS signature fixtures. Forty-seven new and 149 retained ExUnit cases pass as one 196-case cohort; old key and worker owners fail all seven required controls. One stopped private installation is reused. No full release, stock-peer, browser, real-TLS, portable-gateway or production deployment claim is made.

- native-shared-https-key-document-delegation-authority: One shared-key/actor budget and exact consistent delegated identity/material prevent contradictory aliases, hidden controllers and key substitution without dropping valid references or rotation. 25 regression cases added. Scoped qualification passed: 25 tests; evidence: native-162-scoped-qualification-proof.json, native-162-final-readonly-index.json, native-162-restored-exunit.json, native-162-forwarded-origin-source-binding.json, native-162-key-negative-private-proof.json, native-162-worker-negative-private-proof.json.
- native-key-and-json-proof-reusable-trust-workload: Reusable independent keys, counted native peer responses and JCS/DID proof fixtures qualify immutable context lifetime, purpose isolation and repeated verification without context-loader authority or public writes. 18 regression cases added. Scoped qualification passed: 18 tests; evidence: native-162-scoped-qualification-proof.json, native-162-final-readonly-index.json, native-162-restored-exunit.json, native-162-forwarded-origin-source-binding.json, native-162-key-negative-private-proof.json, native-162-worker-negative-private-proof.json.
- native-bounded-lookup-standard-task-context: Owned lookup workers inherit PID caller ancestry and Logger metadata, but neither arbitrary process state nor authentication outcomes. They remain isolated from HTTP caller links and retain the guardian/deadline/cancellation model. 4 regression cases added. Scoped qualification passed: 4 tests; evidence: native-162-scoped-qualification-proof.json, native-162-final-readonly-index.json, native-162-restored-exunit.json, native-162-forwarded-origin-source-binding.json, native-162-key-negative-private-proof.json, native-162-worker-negative-private-proof.json.
- native-signature-fixture-owned-public-dns: Serial signature rotation/refresh fixtures use real owned DNS answers and process-local HTTP mocks; newer admission and owned-worker integration no longer make six genuine recovery controls fail before their responses. 0 regression cases added. Scoped qualification passed: 50 tests; evidence: native-162-scoped-qualification-proof.json, native-162-final-readonly-index.json, native-162-restored-exunit.json, native-162-forwarded-origin-source-binding.json, native-162-key-negative-private-proof.json, native-162-worker-negative-private-proof.json.

Canonical source and changelog hashes are recorded. 338 unique source findings are staged across 935 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Reuse native162 key/context/worker fixtures for remaining purpose-cache and portable controller/gateway comparisons. Full signature-fallback lifetime and canonical-HTML ownership remain explicit obligations for Fedify2659f5ae before security closure.

## Native API/UI pass: native-api-ui-163

Checkpoint UTC: 2026-10-08T07:55:15.022Z. Original 1,250: 904 closed/consolidated, 346 retained. Entire ledger: 1412 rows, 1023 closed and 389 open (237 assessment, 152 qualification).

Compared the complete Fedify purpose-scoped compatible-key cache patch against native transport/proof ownership. Fixed a completion-time proof expiry gap and added 15 real-wire/purpose/lifetime cases. All 211 distinct retained/new controls pass after exact old-source rejection and restoration; the old proof verifier fails both required expiry controls. One private installation is reused and retired. No full release, portable gateway, RDF, stock-peer, real-TLS, browser or HA deployment claim is made.

- native-object-proof-completion-expiry-revalidation: Signed object-proof dates are checked after actor discovery and cryptography as well as before discovery; a slow fetch cannot return success after expiry. 2 regression cases added. Scoped qualification passed: 2 tests; evidence: native-163-scoped-qualification-proof.json, native-163-final-readonly-index.json, native-163-restored-exunit.json, native-163-negative-private-proof.json, native-163-harness-recovery-proof.json.
- native-http-proof-purpose-lifetime-wire-controls: Reusable independent signed-date fixtures and real default actor-fetch paths qualify transport/proof purpose isolation, negative outcomes, assertion withdrawal/rotation and identity expiry. 13 regression cases added. Scoped qualification passed: 13 tests; evidence: native-163-scoped-qualification-proof.json, native-163-final-readonly-index.json, native-163-restored-exunit.json, native-163-negative-private-proof.json, native-163-harness-recovery-proof.json.

Canonical source and changelog hashes are recorded. 340 unique source findings are staged across 937 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native163 purpose/lifetime comparison is scoped only. Keep portable gateway/controller and complete signature-fallback/canonical-HTML obligations open; complete consolidated BE/FE release, dependency/vendor/security, stock matrix, authenticated/anonymous browser/backend soak and B-before-A HA deployment before marking the full goal complete.

## Native API/UI pass: native-api-ui-164

Checkpoint UTC: 2026-10-08T09:15:07.570Z. Original 1,250: 904 closed/consolidated, 346 retained. Entire ledger: 1412 rows, 1023 closed and 389 open (237 assessment, 152 qualification).

Private qualification startup was simplified without changing test admission: strict compile runs once, and marker validation precedes ExUnit startup in the same no-start VM. Twenty new independently registered timing/completion controls and sixty retained receipt controls pass. Historical split and optimized launchers each passed the same 211 distinct ExUnit cases; those reruns are not counted as new tests. Measured private phase time fell from 120408ms to 113497ms, a 6911ms improvement. Strict compile still consumes about 56 seconds and rebuilds the vendored Cowlib/Gun path dependencies; dependency-source/build-witness reuse remains a separate infrastructure obligation. No whole source/deps/build/database copies or full backups were created. One complete 24-file WordPress rate-limit patch was reviewed and retained for native caller/accounting/cache comparison, not closed from a generic fixture. Full BE/FE, security/vendor/dependency, stock-peer, browser/backend soak and HA deployment remain pending.

- native-private-qualification-startup-phase-contract: Require the guard marker before ExUnit in one no-start VM after strict compilation; preserve isolated source/case/teardown admission and record bounded, independently validated phase completion/status timings. 20 regression cases added. Scoped qualification passed: 20 tests; evidence: native-164-scoped-qualification-proof.json, native-164-source-phase.json, native-164-private-phase-comparison.json.

Canonical source and changelog hashes are recorded. 341 unique source findings are staged across 940 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native164 startup proof is scoped only. Preserve complete release, dependency/vendor/security, stock-peer, authenticated/anonymous ten-minute browser/backend, and B-before-A HA rollout requirements.
- Native164 timing evidence shows roughly 56-second strict compilation with repeated Cowlib/Gun path-dependency rebuilds. Add verified dependency-source/tool/build-artifact reuse rather than removing security vendoring or blindly disabling dependency checks.
- WordPress f526c581ee3bbc312dd2188f23cfe43eebcf564c has complete primary review, not native comparison or closure. Use its frozen section/requirement evidence and exact rate-limiter/router/OAuth owners; do not reread the patch.

## Native API/UI pass: native-api-ui-165

Checkpoint UTC: 2026-10-08T10:39:58.619Z. Original 1,250: 904 closed/consolidated, 346 retained. Entire ledger: 1412 rows, 1023 closed and 389 open (237 assessment, 152 qualification).

Verified private dependency build reuse is now source/artifact/tool/environment-bound, including real launchers behind asdf shims and default Mix archives. The shared QA installation is serialized and interrupted builds invalidate old witnesses. Thirty-nine real-shell controls and the same 211 retained application cases pass on both full-check and verified-reuse paths; the additional run is not new coverage. Strict compilation fell from 61841ms to 4220ms, and complete scoped job time fell from 184560ms to 124680ms (32% faster). Sixty unchanged Node receipt controls were reused from validated source-bound evidence while twenty startup controls reran. The initial 35-test fixture environment failure was corrected without relaxing runtime guards and remains recorded. No peer commit rows are closed by this infrastructure-only batch. Full BE/FE/security/vendor/dependency, stock-peer, browser/backend soak and B-before-A deployment remain pending.

- native-private-dependency-witness-and-shared-qa-lock: Admit private dependency-check reuse only with unchanged inputs/artifacts/actual toolchain/default archives/environment, an atomic recent successful-build witness and shared-QA serialization; force fresh dependency checks at release. 39 regression cases added. Scoped qualification passed: 39 tests; evidence: native-165-scoped-qualification-proof.json, native-165-source-phase-r2.json, native-165-private-comparison-raw.json.

Canonical source and changelog hashes are recorded. 342 unique source findings are staged across 943 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native165 dependency reuse is incremental private-QA infrastructure, not full release/dependency/security or deployment proof. Consolidated release jobs must set UNFATHOMABLY_QUALIFICATION_FORCE_DEPS=1.
- Reuse E:/codex-state/unfathomably-native165-infrastructure as the stable source-bound infrastructure receipt cache. Do not create a fresh cache per checkpoint or append all infrastructure controls to every unrelated application cohort.
- Continue the retained native comparisons from native-pass-routing-native-api-ui-165.json, including the fully read but still open WordPress endpoint rate-limit comparison.

## Native API/UI pass: native-api-ui-166

Checkpoint UTC: 2026-10-08T11:38:38.183Z. Original 1,250: 904 closed/consolidated, 346 retained. Entire ledger: 1412 rows, 1023 closed and 389 open (237 assessment, 152 qualification).

Added a source-owned native endpoint rate-limit contract cohort and repaired request-local accounting, caller/policy receipt binding, accepted response credit headers and malformed account-ID bucketing. Thirty focused cases passed:15 new and15 retained;three pre-existing erratic cases were explicitly excluded and are not counted. Verified dependency reuse was admitted on the same private QA installation; strict compile took13.363246seconds and scoped parent qualification took81.452seconds. Independent proof confirms private PostgreSQL stopped and zero owned BEAM/EPMD processes. Only139264bytes of source delta were transferred;temporary transfer/formatter files were cleaned without touching native160 rejected cleanup. The WordPress f526c581ee3bbc312dd2188f23cfe43eebcf564c comparison remains open until an identified refusal-header TTL snapshot consistency race is corrected. No new primary patch was read, no commit row closes, no full release qualification or deployment is claimed.

- native-request-bucket-receipts-and-private-credit-headers: Keep repeated native admission request-local and counter/policy-bound, publish cache-safe caller credit headers, and prevent malformed account IDs from acquiring authenticated counter identity. A single-snapshot refusal-header correction remains pending before comparison closeout. 15 regression cases added. Scoped qualification passed: 30 tests; evidence: native-166-first-scoped-qualification-proof.json, native-166-independent-private-proof.json, native-166-source-phase.json, native-166-transfer-cleanup.json.

Canonical source and changelog hashes are recorded. 343 unique source findings are staged across 946 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native166 refusal headers read TTL twice. User selection requested for one shared expiry snapshot plus a focused regression/rerun before closing WordPress f526c581ee3bbc312dd2188f23cfe43eebcf564c. Do not deploy or claim this comparison closed until corrected.
- Reuse the current236-owner native-166-complete-owned-formatted.sha256 QA foundation, digest c60ddd856fe38dcf3aa6a6fbc5ffdceb2bfc81eda736bca07231fb446320332a. Native165 and native166 finished commands must not be replayed;transfer archives are cleaned and qualification result paths are immutable.
- Continue retained comparisons from native-pass-routing-native-api-ui-166.json. The15 new request/endpoint controls are reusable;do not rerun the unchanged80 infrastructure controls for this unrelated cohort.

## Native API/UI pass: native-api-ui-167

Checkpoint UTC: 2026-10-08T13:07:29.358Z. Original 1,250: 905 closed/consolidated, 345 retained. Entire ledger: 1412 rows, 1024 closed and 388 open (236 assessment, 152 qualification).

Implemented reusable bounded, atomic owner snapshots with explicit CurrentSHA256 handling and interruption recovery; all20 new Node controls passed, and three real pinned owners resumed with zero canonical rereads. Added scoped peer namespaces, deterministic object/activity-order fixtures, nine hashtag cursor cases and eight collection batch/cache cases, plus the native activity-ID hashtag membership repair. Core strict compilation passed with verified dependency reuse, but the17-case backend cohort did not run because its new setup calls undefined clear_config/3. Independent proof confirms stopped private PostgreSQL and zero owned BEAM/EPMD processes. The185344-byte delta reused the existing QA installation, without repository/build/DB clones. Bonfire config-stitched dependency invalidation is disposed of from exact native manifest/lock evidence; the other three comparisons remain open pending backend qualification. No production deployment or full release qualification is claimed.

- native-immutable-owner-snapshot-recovery: Bounded source-owned snapshot tool recognizes explicit current receipt identity, rejects ambiguous/before-only identities, persists each owner atomically and recovers interrupted batches without canonical rereads. 20 regression cases added. Scoped qualification passed: 20 tests; evidence: native-167-owner-snapshot-proof.json, native-167-actual-owner-recovery-proof.json.
- native-hashtag-activity-cursor-order: Semi-join hashtag membership preserves activity-ID keyset order when remote Create delivery and object insertion diverge; reusable deterministic fixture and nine real API cursor tests added, awaiting corrected harness qualification. 9 regression cases added. Scoped qualification remains pending.
- native-cache-namespace-and-batch-barrier-contract: Opt-in per-peer identity namespaces avoid ephemeral-port cache collisions; eight real wire/SQL queue cases cover rate-limit stopping, independent transient errors, unique fanout and cooldown isolation. Newly introduced adapter setup needs correction before cases can run. 8 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 346 unique source findings are staged across 952 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Correct the newly added RemoteRepliesBatchGateTest adapter setup and rerun all17 source-owned cursor/batch cases with new run identity, case-bound report and independent teardown proof; do not replay completed prepare/stage/format operations.
- Correct the private helper display-only formatter status label when authorized; the actual formatter operation and generated hash guards passed.
- Correct native166 refusal headers to share one expiry snapshot and requalify the30-case rate-limit contract before closing WordPress f526c581ee3bbc312dd2188f23cfe43eebcf564c.
- Finish remaining native comparisons and consolidated BE/FE/latest dependency/vendor/security gates, stock matrix, every-accessible-page ten-minute browser/backend soak and B-before-A deployment/live verification.

## Native API/UI pass: native-api-ui-168

Checkpoint UTC: 2026-10-08T14:01:17.881Z. Original 1,250: 905 closed/consolidated, 345 retained. Entire ledger: 1412 rows, 1024 closed and 388 open (236 assessment, 152 qualification).

Implemented the shared BE/FE pinned qualification cohort planner: compatible independent jobs execute in one runtime, duplicate file/case requirements execute once, source/version and execution-policy conflicts refuse merging, and each original finding retains exact case attribution. Canonical BE/FE source, documentation and changelogs are updated. All40 new controls and20 retained snapshot controls passed in one real Node cohort in1068ms, without application recompilation, repository/dependency/build/database clones or production writes. The388 remaining peer rows are unchanged: infrastructure qualification does not constitute native peer comparison, full release qualification or deployment. The prior native16717-case application cohort remains unrun due to its disclosed setup defect.

- native-pinned-qualification-cohorts: Opt-in exact source-pinned qualification cohorts with compatible runtime batching, deduplicated case/file requirements, conflicting-identity refusal, source guards around evidence reuse, original-finding attribution and preserved blocked release requirements. 40 regression cases added. Scoped qualification passed: 60 tests; evidence: native-168-cohort-proof.json, native-168-tooling-jobs.json, native-168-tooling-cohort.json, native-168-cohort-qualification.stdout, native-168-cohort-source-phase.json.

Canonical source and changelog hashes are recorded. 347 unique source findings are staged across 956 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:


## Native API/UI pass: native-api-ui-169

Checkpoint UTC: 2026-10-08T16:29:03.174Z. Original 1,250: 905 closed/consolidated, 345 retained. Entire ledger: 1412 rows, 1024 closed and 388 open (236 assessment, 152 qualification).

Added a source-owned pre-boot file selector and formatter gate, staged plaintext/attribute and membership-role boundary improvements, and added exact raw-body/report lifecycle fixtures from six already-pinned security comparisons. Six read-only selector smoke checks passed.27 standalone cases all failed in reserved setup context; the shared launcher stopped before tests on unsupported Elixir options. No peer rows close, no global qualification and no production deployment.

- native-static-plaintext-emoji-boundaries: Escape plaintext display names and static notice titles while retaining sanitized rich post content; emit emoji attributes through framework escaping. 14 regression cases added. Scoped qualification remains pending.
- native-group-membership-role-boundary: Reject structured membership role parameters as client errors before group lookup or Ecto comparison, preserving the fixed public nickname ordering and legacy binary role behavior. 3 regression cases added. Scoped qualification remains pending.
- native-digest-parser-wire-bytes-fixtures: Add exact-byte DigestPlug/parser contracts for whitespace and key ordering, reserialized-body mismatches and once-only body consumption; this does not claim an inbound Ghost webhook implementation. 3 regression cases added. Scoped qualification remains pending.
- native-report-tombstone-like-state-fixtures: Add native report/deletion contracts that require report lookup and resolution not to resurrect undone likes or retained Tombstone reaction counters. 2 regression cases added. Scoped qualification remains pending.
- native-private-pinned-file-selection: Bound and hash-pin explicit standalone test selection, reject indirect filesystem paths, malformed or duplicate source owners, traversal and oversized input. Six read-only API smoke checks passed;27 registered ExUnit controls all failed in setup and do not qualify this finding. 27 regression cases added. Scoped qualification remains pending.
- native-private-formatter-preboot-gate: Move shared private runtime helpers and timing initialization before startup and add source-pinned non-writing selected-file formatting before PostgreSQL/EPMD. Launcher qualification is blocked by newly disclosed standalone Elixir option errors; the original exit-only refusal claim is invalidated. 0 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 353 unique source findings are staged across 969 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native169: correct the disclosed hostile-HTML sigil delimiters, standalone Elixir -r/-e invocation, reserved ExUnit file setup key and phase-specific refusal assertion after the user decision; then qualify32 native boundary cases plus27 selector controls and independently prove teardown.
- Native169: keep all six pinned peer security rows open; the disabled-feature direct API comparison remains incomplete.
- Native169: preserve the invalidated refusal and27 setup failures; read-only selector smoke checks are not a full suite or release receipt.

## Native API/UI pass: native-api-ui-170

Checkpoint UTC: 2026-10-08T17:16:28.352Z. Original 1,250: 905 closed/consolidated, 345 retained. Entire ledger: 1412 rows, 1024 closed and 388 open (236 assessment, 152 qualification).

Extend the existing identical BE/FE qualification runner with exact phase-aware refusal evidence, before/after source guards for unsuccessful children, failure-stage/dependency attribution and streamed bounded source hashing.60 existing tooling controls pass.32 new cases register exactly:31 pass and1 fails; one passing budget fixture is known to short-circuit before its intended assertion, so meaningful new coverage is30. Two introduced fixture corrections await the user decision. No peer row closes and no application or deployment occurs.

- native-bounded-streamed-qualification-source-identity: Stream fixed-size source hashing with per-file, aggregate byte, unique file, directory entry and depth budgets. Jobs may tighten but never raise shared limits; duplicate paths are read once. Nine meaningful budget/identity controls pass; the tenth disclosed fixture exits at an earlier empty-input check and awaits correction. 10 regression cases added. Scoped qualification remains pending.
- native-phase-aware-qualification-refusal-barriers: Allow explicit check-only nonzero controls only with exact failed-phase/order/exit and teardown postconditions. Earlier failures, later work, missing evidence, signal/timeout and mismatched postconditions are not success. Child failure still checks source identity; receipts identify failureStage and blockedBy.21 controls pass; one newly disclosed two-failure fixture awaits correction. 22 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 355 unique source findings are staged across 971 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native170: after the user decision, correct the two disclosed runner-barrier fixtures: provide a nonempty input to the raised-budget validation case, and make later phases not_run in the earlier-refusal fixture before asserting its independent rejection. Rerun all32 exact controls with fresh evidence; do not count the weak passing fixture.
- Native170: use the shared refusal check for negative private-launcher controls after correcting previously disclosed launcher defects. Copying expected postconditions into a child report is not measurement or proof.
- Native170: retain all six selected cache/pagination/catalogue/render peer comparisons open until their actual native consumers and required qualification are completed.

## Native API/UI pass: native-api-ui-171

Checkpoint UTC: 2026-10-08T19:20:33.494Z. Original 1,250: 906 closed/consolidated, 344 retained. Entire ledger: 1412 rows, 1025 closed and 387 open (235 assessment, 152 qualification).

Built reusable bounded book-type resolution wired into the actual catalogue consumer, plus a source-owned pure-module qualification lane. All18 actual pagination contracts pass with dependency-only compiler inputs, zero skips/exclusions/failures and no suppressed warnings, backend/Repo/PG startup, build copies or production mutation. The earlier all-project-beam invocation failed its warning gate; source-owned documentation still needs the demonstrated bootstrap correction. Closed only the exclusive-keyset native-equivalence comparison. The NeoDB batch lesson produced an actual source improvement, but URI-alias/unknown-member comparisons and11 new database cases remain open. No global qualification or deployment is claimed.

- native-batched-book-catalogue-type-resolution: Use one bounded database lookup for concrete Book/Work/Edition discovery types instead of up to8 individual cold-cache object lookups. Preserve type-array priority, duplicate/trimmed references, explicit nil/Tombstone/non-book rejection and configured-host fallback for unknown or legacy untyped objects. Oversized/malformed/empty inputs avoid queries. Wired into actual NativeCatalog;11 new database/integration cases are registered but not run. 11 regression cases added. Scoped qualification remains pending.
- native-pure-module-query-contract-infrastructure: Compile bounded source-owned module/test inventories without backend/Repo startup or new build/database/source copies; emit actual ExUnit case evidence and enforce warnings, source identity and exact inventory. All18 real pagination-query contracts pass using dependency-only compiler paths; no warnings are suppressed. The documentation bootstrap and further helper refusal controls remain required before full infrastructure/release qualification. 18 regression cases added. Scoped qualification passed: 18 tests; evidence: native-171-pure-dependency-only-qualification.json, native-171-pure-dependency-only-cases.json, native-171-source-phase-formatted.json.

Canonical source and changelog hashes are recorded. 357 unique source findings are staged across 978 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native171: qualify the11 new book batch/integration cases together with the12 existing book-shelf/catalogue cases in a real private database cohort. Do not infer query-count or application qualification from the18 pure pagination contracts.
- Native171: correct the source-owned pure-lane documentation/bootstrap after the user decision. Its all-project-beam example triggers the correctly fatal target-module redefinition warning; the demonstrated successful invocation excludes that path after preloading only unexecuted Repo metadata. Add actual helper refusal controls and retain all release gates.
- Native171: complete the five remaining original selected comparisons plus related Pixelfed f42abe8 boost attribution; NeoDB URI aliases and unknown-member queue behavior remain assessment work, not merely test qualification.
- Native171: investigate actual AccountView/deletion/refresh behavior for CommonAPI.get_user fallback User.error_user records with nil id before disposing of missing-account and boost comparisons. Object/Tombstone guards are not an account identity proof.

## Native API/UI pass: native-api-ui-172

Checkpoint UTC: 2026-10-08T21:09:47.389Z. Original 1,250: 906 closed/consolidated, 344 retained. Entire ledger: 1412 rows, 1025 closed and 387 open (235 assessment, 152 qualification).

Infrastructure repair, not another peer screen: restore actual -r/-e selector invocation, reserved-tag and hostile-sigil fixtures, independent formatter refusal before PostgreSQL, measured startup/teardown phases, and source compilation excluding warm project BEAM files. Source-owned standalone scopes pass 45 cases (18 pagination and 27 selection). Five local runner suites execute 155 cases:154 pass,1 newly introduced assertion fails. The69-case database cohort strictly compiles then stops at NativeCatalogTest's missing Mock import; all9 cases in that module remain unexecuted. Six independent database modules execute60 cases:58 pass,2 emoji boundary cases fail. A bounded parser-only diagnostic preserves the raw URL, distinguishing a real renderer escaping defect from a parser expectation. The runtime rate-limit refusal now shares one expiry snapshot; all15 exact accounting contracts pass. Existing source/deps/build/PG reused; no production content, full copies or deployment. All peer/security/release requirements remain open.

- native-private-qualification-source-bootstrap-and-measured-phases: Repair the private qualification selector/bootstrap and inherited fixture blockers; make pre-start formatting actually check formatted source, independently measure phase exits and teardown, and exclude warm project BEAM files after preloading only unexecuted Repo metadata. The exact standalone scope passes45 cases, and a real unformatted control refuses before PostgreSQL with measured clean teardown. This does not qualify the whole local runner suite or database cohort. 0 regression cases added. Scoped qualification passed: 45 tests; evidence: native-172-infrastructure-before-index.json, native-172-infrastructure-source-phase.json, native-172-pure-cases.json, native-172-selection-cases.json, native-172-standalone-qualification-proof.json, native-172-format-refusal-phases.json, native-172-refusal-check-proof.json, native-172-local-tooling-proof.json, native-172-private-qualification-proof.json, native-172-independent-qualification-proof.json, native-172-independent-tests.json, native-172-parser-attribute-diagnostic.json, native-172-cleanup-proof.json.
- native-rate-limit-refusal-single-expiry-snapshot: Compute the refusal expiry once and use the same snapshot for Retry-After and RateLimit-Reset so crossing a timer boundary cannot yield inconsistent refusal headers. All15 actual database-backed request accounting contracts pass, including permitted/refused/expiry/counter controls; full release and HA deployment are still required. 0 regression cases added. Scoped qualification passed: 15 tests; evidence: native-172-infrastructure-source-phase.json, native-172-independent-tests.json, native-172-independent-phases.json, native-172-independent-qualification-proof.json.

Canonical source and changelog hashes are recorded. 359 unique source findings are staged across 978 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native172: local runner evidence is154/155, not fully passing. The newly introduced raised-budget test uses an anchored regex that Node applies to 'Error: ...', rather than error.message. This was disclosed and an exact-message correction question remains unanswered. Preserve the failed evidence; correct and run all32 barrier controls before claiming that scope.
- Native172:14 BookShelfEntry contracts pass; NativeCatalogTest's missing Mock import prevents all9 catalogue cases from loading, including the2 new integration cases. Correct the fixture and qualify the complete23-case book/catalogue scope; unexecuted cases are not passes.
- Native172:58/60 independent database cases pass, with no skips. The two remaining emoji literal-URL/code cases must be resolved without weakening attribute-injection checks. Parser-only proof preserves the raw URL while the actual formatter returns escaped entities in src, confirming a renderer boundary defect; quoted-code matching remains to be repaired/qualified.
- Native172:18 source-compiled pagination and27 actual selected-file controls pass; the documented warm-BEAM bootstrap is repaired. Full helper refusal controls and the inherited six peer-security/direct disabled-API comparisons remain required. The actual pre-start formatter refusal passed with independently measured sourceUnchanged/databaseStopped/ownedProcesses postconditions.
- Native172: reuse the existing private QA source/deps/build/PostgreSQL installation on social-b. Current foundation native-172-complete-owned.sha256 has digest17e4bb89612a77b85f425383576e01aac20ed805d636c081b661170e42a09c3c. Completed native172 controllers and immutable result directories must not be replayed; the deliberately unformatted fixture, negative foundation, empty failed slot and redundant local planning artifact were removed with exact ownership guards. No full clones or production writes.
- Native172: still235 assessment rows and152 qualification rows. No new primary patches were read and no peer comparisons closed in this infrastructure batch. Continue from the latest routing checkpoint, not the original selection; all consolidated BE/FE strict tests/types/lint/build, dependency/vendor-security, stock matrix/migration/concurrency, B-before-A HA rollout and accessible auth/anon ten-minute browser/backend soak requirements remain.

## Native API/UI pass: native-api-ui-173

Checkpoint UTC: 2026-10-08T21:46:17.690Z. Original 1,250: 907 closed/consolidated, 343 retained. Entire ledger: 1412 rows, 1026 closed and 386 open (234 assessment, 152 qualification).

Repair actual emoji plaintext/attribute rendering and the NativeCatalog Mock import in one six-owner source phase, register4 new source-owned regressions, and qualify81 exact database-backed/legacy contracts (18 emoji/static,23 book/catalogue,3 exact-body parser,15 rate-limit,9 hashtag cursor,8 remote-reply and5 original formatter). Strict compilation, format of selected scope, exact shared evidence checks and independently measured source/PG/process teardown pass. The expanded86-case cohort is retained as failed before PostgreSQL because2 older report/membership fixtures are unformatted; all5 cases in those modules remain unexecuted. The previously disclosed Node assertion is untouched. Two cached peer primaries were compared to current native consumers: one shared stylesheet-cache assessment is closed; admin cursor/Link production remains assessment work. No full copies, production social writes, global qualification or deployment.

- native-static-plaintext-emoji-boundaries: Keep display-name/static-title plaintext separate from sanitized rich bodies and escape generated emoji attributes once. Use raw local struct/remote shortcode and URL values, preserving escaped shortcode matching at the correct text boundary and rejecting incomplete/non-UTF-8 metadata before URL processing. Four new controls supplement14 inherited controls; all18 exact emoji/static cases pass plus5 original formatter compatibility tests. Full release remains unqualified. 18 regression cases added. Scoped qualification passed: 18 tests; evidence: native-173-renderer-before-index.json, native-173-renderer-coverage-before.json, native-173-renderer-source-phase.json, native-173-regression-contract.json, native-173-independent-tests.json, native-173-independent-phases.json, native-173-independent-qualification-proof.json.
- native-batched-book-catalogue-type-resolution: Use one bounded fresh database lookup for actual Book/Work/Edition types while preserving type-array priority, trim/dedup, explicit nil/Tombstone/non-book rejection and configured-host legacy fallback; malformed/oversized/empty inputs avoid queries. Actual NativeCatalog integration is retained. After fixing its missing Mock import, all23 source-owned book shelf/catalogue cases pass, including11 previously registered new cases. NeoDB aliases/unknown-member workflow and release qualification remain separate. 11 regression cases added. Scoped qualification passed: 23 tests; evidence: native-173-renderer-before-index.json, native-173-renderer-coverage-before.json, native-173-renderer-source-phase.json, native-173-regression-contract.json, native-173-independent-tests.json, native-173-independent-phases.json, native-173-independent-qualification-proof.json.
- native-private-qualification-source-bootstrap-and-measured-phases: The repaired source-bound private launcher now passes an actual81-case database-backed/legacy cohort through selected-source formatting, strict compilation, guarded tests, source-after verification and parent-measured stopped PostgreSQL/zero surviving namespace processes. Earlier45 standalone controls remain separate evidence. The full86-case expansion correctly refuses2 unformatted inherited fixtures before PostgreSQL;5 unexecuted cases and the disclosed local Node assertion are not passes. 0 regression cases added. Scoped qualification passed: 81 tests; evidence: native-173-qualification-plan.json, native-173-cohort-case-contract.json, native-173-scoped-qualification-proof.json, native-173-phases.json, native-173-independent-tests.json, native-173-independent-phases.json, native-173-independent-qualification-proof.json.

Canonical source and changelog hashes are recorded. 359 unique source findings are staged across 978 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native173:81 exact affected database/legacy cases pass with0 skips;18 emoji/static,23 book/catalogue and5 original formatter cases are attributed to existing findings, not new duplicated repairs. Four regressions were added to the source-owned inventory; prior failures are preserved.
- Native173: full86-case scope remains unqualified. Normalize the2 inherited report/membership fixtures, then run all5 currently unexecuted cases and retain the failed pre-start format evidence. Do not count the81-case independent scope as86 or full release.
- Native173: preserve the unanswered own Node assertion correction decision and154/155 failed local tooling evidence; do not silently change or rerun the unchanged failing fixture.
- Native173: use existing private QA on social-b with native-173-complete-owned.sha256, digest b9c17f83c4bba307e42e33543a8e71e7f595c5ee24d8444d486d7d865b50182d. Only5 changed source owners transferred; no full copies. Completed native173 controllers/result directories must not be replayed; clean the exact-owned native173 upload fragment without deleting evidence or reusable deps/build/PG.
- Native173: complete native admin cursor/Link production comparison and hook/controller termination tests before adapting Discourse243d964. Schema-filtered displayed length cannot establish server page exhaustion. Keep all other selected cache/layout/missing-account/boost/NeoDB alias/unknown-member comparisons open.
- Native173: the one resolved configured stylesheet-cache assessment is not full frontend theme/config delivery/browser qualification. All consolidated BE/FE strict tests/types/lint/build, newest compatible dependency/vendor-security, stock matrix/migration/concurrency, B-before-A HA deployment, immutable FE artifact and accessible auth/anon ten-minute browser/backend soak requirements remain.

## Native API/UI pass: native-api-ui-174

Checkpoint UTC: 2026-10-08T22:12:54.336Z. Original 1,250: 908 closed/consolidated, 342 retained. Entire ledger: 1412 rows, 1027 closed and 385 open (233 assessment, 152 qualification).

Remove two inherited selected-file formatting blockers and register four exact native admin cursor controls in one six-owner source phase. The complete90-case private-database cohort now executes but is retained as89passed/1failed: report undo preservation asserts against the Activity object captured at creation and sees nil rather than0; its actual persisted-state boundary is not yet qualified. A separate unchanged-source88-case cohort excluding that entire two-case report module passes selected formatting, strict compilation, all exact shared evidence checks and source-after, stopped PostgreSQL and zero surviving-process guards. All three membership controls and all four new admin cursor controls pass in that independent run. One retained Discourse admin-pagination comparison is closed because the actual native backend already terminates short filtered pages via effective-limit Link production. No displayed-length FE cutoff, runtime product edit, full source/dependency/build/database copy, production social write, full release qualification or deployment.

- native-private-qualification-source-bootstrap-and-measured-phases: Extend the guarded private qualification infrastructure with four registered native admin cursor contracts and normalize two inherited fixtures that formerly stopped database startup. The full90-case run now reaches all cases but retains one report-fixture failure; a separate88-case cohort passes all measured phases and independently verified PostgreSQL/process teardown. That passing scope includes all three previously blocked membership controls and the four new native admin route controls. Existing81-case and45-standalone evidence remains historical, not additional unique passes. The report persistence fixture and local Node budget assertion remain open; no aggregate qualification or deployment is inferred. 4 regression cases added. Scoped qualification passed: 88 tests; evidence: native-174-source-phase.json, native-174-private-plan.json, native-174-cohort-case-contract.json, native-174-scoped-qualification-proof.json, native-174-tests.json, native-174-phases.json, native-174-independent-tests.json, native-174-independent-phases.json, native-174-independent-qualification-proof.json, native-174-admin-case-contract.json, native-174-native-comparison-proof.json, native-174-object-normalization-before.json.

Canonical source and changelog hashes are recorded. 359 unique source findings are staged across 979 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native174:88 exact independent database/legacy controls pass with0 skips, including4 newly registered admin cursor cases and3 membership cases. The failed full90-case run is preserved as89passed/1failed, not a90-case pass; the report module is excluded only from the separately named independent scope.
- Native174: correct the report persistence fixture by reading fresh persisted Object rows before and after report lookup/resolution while preserving the expected0/1 counters and unrelated-like control. Object.normalize(%Activity{object: %Object{}}) intentionally returns the existing preloaded snapshot; the failed fixture currently reuses Activity values created before favorite/unfavorite. Confirm persisted state and do not weaken nil-to-zero assertions or change normalization/cache semantics merely to green the fixture. The two-case report scope and full90-case cohort remain unqualified.
- Native174: private QA reuse continues at /var/tmp/unfathomably-native-qa-20261003-022 on social-b with native-174-complete-owned.sha256, digest00e8627c37b35132bf8fed1ec4c3b7f7aaf710a330ef831a055f7420d910e1b1. Five exact BE source owners transferred without full copies. Both completed native174 run directories/controllers must not be replayed. Native173 and native174 upload fragments were removed with independently stopped PostgreSQL; evidence and reusable source/deps/build/PG remain.
- Native174: the admin cursor comparison is closed with actual producer/consumer evidence and4 passing route controls, not a new product pagination implementation. Keep selected cache/layout/missing-account/boost/NeoDB alias/unknown-member and all other remaining assessments open. Do not infer server exhaustion from frontend schema-filtered displayed length.
- Native174: preserve the unanswered own Node budget-assertion correction decision and154/155 failed local tooling evidence. All consolidated BE/FE strict tests/types/lint/build, newest compatible dependency/vendor-security, stock matrix/migration/concurrency, B-before-A HA deployment, immutable FE artifact and accessible auth/anon ten-minute browser/backend soak requirements remain.

## Native API/UI pass: native-api-ui-175

Checkpoint UTC: 2026-10-08T22:57:54.203Z. Original 1,250: 909 closed/consolidated, 341 retained. Entire ledger: 1412 rows, 1028 closed and 384 open (231 assessment, 153 qualification).

Reuse the source-bound private PostgreSQL infrastructure to execute109 exact cases across15 files with0 failures/skips and strict compile/selected-source formatting. Repair NeoDB provider text normalization and cultural public-envelope/canonical-object pagination; add9 registered source-owned cases. Correct the stale report fixture with fresh persisted reads while preserving0/1 assertions. Close one inapplicable shared-rendered-cache comparison, move the SQL repair into final qualification, and retain the native atomic-creation/backfill comparison separately. BE/FE changelogs are staged; no FE runtime edit, full aggregate qualification or deployment is claimed.

- native-neodb-catalogue-provider-text-boundary: Wire the existing safe bounded legacy NeoDB text decoder into provider title/summary selection, preserve usable fallbacks and existing output limits, and carry repaired text into a side-effect-free draft without evaluating Python text or persisting catalogue objects. 4 regression cases added. Scoped qualification passed: 4 tests; evidence: native-175-source-phase.json, native-175-new-regression-contract.json, native-175-cohort-case-contract.json, native-175-scoped-qualification-proof.json, native-175-tests.json, native-175-phases.json, native-175-cleanup-proof.json.
- native-cultural-public-envelope-canonical-pagination: Require public Create-envelope recipients as well as object audience, select the latest eligible canonical-object envelope before pagination, retain activity timestamp/id ordering and prevent private duplicate envelopes from hiding public entries. Prove route exhaustion, adjacent pages and blocked-author filtering. 5 regression cases added. Scoped qualification passed: 5 tests; evidence: native-175-source-phase.json, native-175-new-regression-contract.json, native-175-cohort-case-contract.json, native-175-scoped-qualification-proof.json, native-175-tests.json, native-175-phases.json, native-175-cleanup-proof.json.
- native-report-tombstone-like-state-fixtures: Read fresh persisted Object rows around report lookup/resolution rather than the intentionally stale preloaded Activity object. Both original undone-like/Tombstone report controls pass with unchanged0/1 counters and unrelated-like expectations; no product cache or counter semantics were weakened. 2 regression cases added. Scoped qualification passed: 2 tests; evidence: native-175-source-phase.json, native-175-new-regression-contract.json, native-175-cohort-case-contract.json, native-175-scoped-qualification-proof.json, native-175-tests.json, native-175-phases.json, native-175-cleanup-proof.json.
- native-private-qualification-source-bootstrap-and-measured-phases: Extend registered private qualification to109 exact cases in15 files, including9 new cultural/provider controls, fresh persisted report checks and existing NeoDB author/Funkwhale workflows. Every measured phase, strict source compile, selected formatting, source-before/after and stopped-PostgreSQL/zero-process teardown passes. Reuse the same private source/deps/build/PG, transfer7 exact BE owners and remove6 small owned temporary files. Historical90/88-case runs are not additional unique passes. The unrelated Node assertion, aggregate qualification and deployment remain open. 4 regression cases added. Scoped qualification passed: 109 tests; evidence: native-175-source-phase.json, native-175-new-regression-contract.json, native-175-cohort-case-contract.json, native-175-scoped-qualification-proof.json, native-175-tests.json, native-175-phases.json, native-175-cleanup-proof.json.

Canonical source and changelog hashes are recorded. 361 unique source findings are staged across 981 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native175:109 unique exact private database/legacy cases pass with0 failures/skips across15 files, including9 new provider/cultural controls and both fresh-database report controls. Historical90/88/81/45 scopes are not additional unique passes. No whole-product BE/FE qualification is inferred.
- Native175: f3aa15b0b4dc7217a6229abb703e3c8f0c0272a3 remains a native creation/backfill assessment. Provider legacy text wiring is repaired. The frozen NativeObject/NativeModelActor sources show prevalidation and compensating delete after actor provision failure, not proof of atomic publication or a confirmed orphan defect. Assess object/actor failure paths and post-commit federation handoff without another broad primary review.
- Native175: cultural SQL visibility and dedup are implemented and moved to qualification, not closed as full peer API support. Prove consolidated and actual stock-peer wire/HA/concurrent pagination behavior before deployment.
- Native175: private QA at /var/tmp/unfathomably-native-qa-20261003-022 now has native-175-complete-owned.sha256, digest539e5aee541876452094c975ce3aae063f914ed39de35fb93b113dd1913b4cce. Its completed native175 run/controller must not be replayed. All6 exact upload/formatting files and the empty formatting directory were removed; reusable source/deps/build/PG and evidence remain.
- Native175: preserve the unanswered own Node budget-assertion correction and154/155 local-tooling evidence. All consolidated strict BE/FE tests/types/lint/build, latest-compatible dependency/vendor-security, stock matrix/migration/concurrency, B-before-A HA rollout, one immutable FE artifact and accessible auth/anon ten-minute browser/backend soak remain required. No production test posts/follows/reactions/accounts/tokens.

## Native API/UI pass: native-api-ui-176

Checkpoint UTC: 2026-10-08T23:49:15.338Z. Original 1,250: 909 closed/consolidated, 341 retained. Entire ledger: 1412 rows, 1028 closed and 384 open (231 assessment, 153 qualification).

Build the missing compound-native-publication failure-injection infrastructure and stage an owning SQL transaction for root posts, required Smithereen/ForgeFed requests, and model companions. Register15 exact new cases. Reuse the same private source/deps/build/PostgreSQL; transfer7 exact owners and create no full copies. Strict compile and selected formatting pass. The124-case private run FAILS:117 passed,7 failed; the prior109 all pass and8 of15 new cases pass, as subsets rather than additional runs. The seven failures expose an own integration mistake: the nested object pipeline strips the private owner before model preparation. Preserve its exact diagnosis and request correction rather than silently patching or deploying. BE/FE changelogs are staged; no FE runtime edit or aggregate qualification. Keep the creation/backfill comparison open and all release gates pending.

- native-compound-publication-transaction-boundary: Stage explicit rollback for failed root publication and required Smithereen TopicCreationRequest/ForgeFed Offer in one owning transaction. Use existing commit journals for transient stream/notification effects and reserve bridge SQL jobs inside the transaction. Five new root/required-request controls pass; the encompassing cohort still fails on model integration and is not release-qualified. 5 regression cases added. Scoped qualification remains pending.
- native-model-companion-prepublication-integration: Stage trusted local-owner model preparation before first delivery/stream and remove post-commit controller provisioning. Three remote/wire/mismatched-owner controls pass, but seven real publication/rollback tests FAIL because shared nested-pipeline completion strips native_creation_owner before the enclosing Create hook. Preserve this actual source defect, not a harness excuse; correction requested and no deployment performed. 10 regression cases added. Scoped qualification remains pending.
- native-private-qualification-source-bootstrap-and-measured-phases: Extend the source-bound private database cohort to124 unique cases across16 files with15 compound-publication failure controls. Record the actual117/7 failed run and independently stopped PostgreSQL/zero owned processes. Earlier109 passing cases and8 new passes are subsets, not separate qualifications. Reuse source/deps/build/PG, transfer7 exact owners, remove7 small hash-verified temporary files, and preserve reports rather than replaying completed controllers. No whole-product qualification or deployment. 0 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 363 unique source findings are staged across 983 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native176: the124-case private run failed117/7 across16 files. The prior109 pass and8 of15 new controls pass. These subsets are not additional passes. Strict compile and selected formatting pass, but the runtime model integration is not qualified.
- Native176: own model-companion integration correction requested. Preserve the trusted enclosing Create owner across the nested object pipeline without accepting a wire property or relaxing active local/matching-actor checks. Use frozen source-phase and nested-marker diagnosis; do not reread canonical files or replay the applied native176 source phase. Then qualify the corrected source-bound cases before deployment.
- Native176: f3aa15b0b4dc7217a6229abb703e3c8f0c0272a3 remains Stage4 open. Compound-request failure controls now exist; model integration and durable catalogue backfill are not complete. Do not close from documentation or partial tests.
- Native176: private QA remains /var/tmp/unfathomably-native-qa-20261003-022. Current foundation native-176-complete-owned.sha256 digest19512497bb1104c50361f108407ae0e595a45afd5538857802bcc3ef85582eae. Its124-case run is completed and failed; do not replay it. PostgreSQL is stopped with zero owned processes. Seven exact upload/format files and one empty directory were removed,253305 bytes; reusable QA/evidence remain.
- Native176: preserve the unanswered own Node budget-assertion correction and historical154/155 tooling result. Consolidated strict BE/FE tests/types/lint/build, latest-compatible deps/vendor security, stock peers/migrations/concurrency, B-before-A HA rollout with one immutable FE artifact, and auth/anon ten-minute browser/backend soak remain required. No unsolicited production posts/follows/reactions/accounts/tokens.

## Native API/UI pass: native-api-ui-179

Checkpoint UTC: 2026-10-09T02:44:14.736Z. Original 1,250: 909 closed/consolidated, 341 retained. Entire ledger: 1412 rows, 1028 closed and 384 open (231 assessment, 153 qualification).

Record accumulated177/179 source and changelog changes without closing unqualified corpus rows. The local native-publication124-case cohort now passes with strict compilation, selected formatting, unchanged source and stopped private database/VMs. Browser/page-plan32 and flat-TAP16 new controls pass. Broader framework is184/185, with one outdated browser fixture; the new26-case Bash selection suite did not execute because the staging generator interpreted dollar-quote replacement text. Those two exact hard-failure corrections are prepared for180, not silently applied here. Eight private release-selection controls passed earlier.168 route registrations are inventory extraction, not actual page soak. No deployment, stock-peer coverage or whole-release claim.

- native-private-qualification-source-bootstrap-and-measured-phases: The encompassing124-case publication/discovery cohort passes on the repaired source. Strict compile and selected format checks pass; source remains unchanged, private PostgreSQL is stopped and zero owned processes remain. Corrected invocation uses the launcher's actual UNFATHOMABLY_QUALIFICATION_FILES contract. Preserve prior117/7 and invocation-refusal reports, and reuse this evidence rather than rerunning the same cohort. 0 regression cases added. Scoped qualification passed: 124 tests; evidence: native-179-source-phase.json, native-179-model-recovery-qualification-proof.json, native-179-model-recovery-tests.json, native-179-model-recovery-phases.json.
- native-compound-publication-transaction-boundary: All five root/required-request rollback controls pass within the124-case encompassing cohort. Keep real-stock and broader concurrency/release obligations open; this update qualifies existing tests, not additional new registrations. 0 regression cases added. Scoped qualification passed: 5 tests; evidence: native-179-source-phase.json, native-179-model-recovery-qualification-proof.json, native-179-model-recovery-tests.json, native-179-model-recovery-phases.json.
- native-model-companion-prepublication-integration: Preserve only trusted caller native_creation_owner across the nested Create pipeline for prepublication model companions, retaining active local/matching-actor checks and final marker stripping. All ten existing model controls now pass within the124-case cohort, including the seven previously failing cases. 0 regression cases added. Scoped qualification passed: 10 tests; evidence: native-179-source-phase.json, native-179-model-recovery-qualification-proof.json, native-179-model-recovery-tests.json, native-179-model-recovery-phases.json.
- native-release-selection-full-lane-readiness: Validate explicit release selections and skip flags before builders, reject invalid selections, preserve peer failures, and distinguish subset success from full-lane release readiness. Eight private control cases pass. Their new permanent registrations are included in the26-case Bash script whose generated syntax still requires correction; no real peer or release readiness is claimed. 8 regression cases added. Scoped qualification passed: 8 tests; evidence: native-177-source-phase.json, native-177-validated-bash-tap-proof.json, native-179-source-phase.json, native-179-private-qualification-proof.json.
- native-browser-measured-dwell-and-authenticated-page-inventory: Use actual monotonic page dwell and independent route/auth/backend-node contracts; reject missing/skipped/short/error-bearing evidence, preserve query workflows and keep anonymous/user/admin plans separate. Thirty-two new synthetic evidence/planning controls pass.168 extracted route registrations do not prove the requested complete ten-minute live page audit. 32 regression cases added. Scoped qualification passed: 32 tests; evidence: native-179-source-phase.json, native-179-cohorts.json.
- native-flat-tap-complete-case-evidence: Validate complete numbered flat-TAP records against independent expected cases rather than fabricate a green Node tail. Reject skipped, duplicate, missing, unregistered and failed cases. All16 new controls pass. 16 regression cases added. Scoped qualification passed: 16 tests; evidence: native-179-source-phase.json, native-179-cohorts.json.
- native-wide-matrix-selection-before-side-effects: Require boolean skip/validation flags, at least one lane and nonempty unique known platform lists before any builders/reports/token use; --validate-plan makes no peer calls. Pure-Bash CSV handling preserves multiline validation. Eighteen additional selection registrations exist, but the26-case fixture executed zero cases after a generation defect. Correct literal replacement and qualify before deployment. 18 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 367 unique source findings are staged across 1000 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native179 supersedes all earlier unanswered permission prompts: the user approved all required corrections. Do not ask again for disclosed harness repairs, builds, qualification or deployment already requested. Preserve historical failures rather than rewriting evidence.
- Native179 model-publication cohort is124/124 actual passing cases across16 files; strict compile and selected format pass. Do not rerun these unchanged cases. New infrastructure synthetic controls are48/48, distinct from real browser or peer qualification.
- Native180 exact corrections are prepared in native-180-prepared-hard-failure-corrections.json: literal callback replacement for Bash dollar-quote source and measured dwell/events in the old browser fixture. Native179 canonical source phase is already applied; use one guarded180 phase, do not replay either failed controller.
- The current broad framework result is184/185, not historical155-case scope. Fix the one browser fixture and update wrapper expected count using the actual registered scope; qualify unchanged passing new cohorts by receipts, not rerunning them. Receipt reuse was not reached in the failed wrapper and remains unproven.
- The new permanent26-case Bash selection suite executed zero cases because of a staging-generator syntax defect. Qualify it after correction; eight earlier private release controls are retained evidence, not all26 or live-stock proof.
- Private QA remains /var/tmp/unfathomably-native-qa-20261003-022, foundation native-179-complete-owned.sha256 digest857f9649c960264ee86a9d8d1c77b333cae4a5bbc487de3d0519c820d0f175fb. Private PostgreSQL is stopped and zero owned processes remain. Reuse this single source/deps/build/DB, transfer only changed owners and clean exact temporary selection copies.
- Fedify listener shutdown40d04aef4365fbe53b44384715dcd9adb2b9ceb9 has frozen supervisor/listener/Watchman counterpart evidence, but no specifically qualified listener shutdown case; retain the comparison. Two Iceshrimp exact primary sources remain unavailable after official diff/API login redirects.
- Full remaining231 assessments and153 qualification rows, consolidated BE/FE strict tests/types/lint/build, latest compatible deps/vendor security, actual stock matrix/migration/concurrency, B-before-A HA rollout with one immutable FE artifact, and every accessible auth/anon page ten-minute browser/backend soak remain required. No unsolicited production social writes; no .99 or full source/dependency/backup copies.

## Native API/UI pass: native-api-ui-180

Checkpoint UTC: 2026-10-09T03:10:29.525Z. Original 1,250: 909 closed/consolidated, 341 retained. Entire ledger: 1412 rows, 1028 closed and 384 open (231 assessment, 153 qualification).

Correct both prepared hard-failure fixtures in one guarded two-owner source phase. The actual seven-file framework now passes185/185 with exact prior case-name registration; all three unchanged48-case cohort receipts reuse without rerunning those cases. The corrected permanent Bash selection fixture passes26/26 actual independently registered records. Only62473 bytes of four selector sources were staged and then removed; no private database/VM, peer traffic, production change, full clone or backup was needed. Preserve all earlier failures. Use the already-passing124-case source-bound database cohort to retire obsolete117/7 publication blockers from two NeoDB comparison scopes, while retaining complete collection snapshot/alias and durable-backfill assessment. No whole-release qualification, browser soak or deployment claim.

- native-browser-measured-dwell-and-authenticated-page-inventory: Align the existing browser-contract positive fixture with actual monotonic observedMs/event evidence and preserve strict negative assertions. The full existing framework passes185/185;32 previously passing browser/planning controls retain source-bound reusable receipts. No new tests are registered or recounted, and the168-route extraction is still not actual live page coverage. 0 regression cases added. Scoped qualification passed: 32 tests; evidence: native-180-source-phase.json, native-180-tooling-qualification-proof.json, native-180-framework.tap, native-180-reused-cohorts.json.
- native-wide-matrix-selection-before-side-effects: Correct the generated Bash fixture using literal source replacement, preventing dollar-quote source suffix expansion. All18 selector and8 release controls pass in the permanent26-case fixture against unchanged exact source hashes. Preserve complete, independent case registration and fail-before-builder/token/report behavior. This is selector qualification, not real stock federation. 0 regression cases added. Scoped qualification passed: 18 tests; evidence: native-180-source-phase.json, native-180-selection-qualification-proof.json, native-180-selection.tap, native-180-selection-cleanup-proof.json.
- native-release-selection-full-lane-readiness: All eight release-selector controls now pass as permanent cases inside the26-case Bash fixture, not only the earlier private draft. Invalid/empty/duplicate/glob/newline/skip selections and selected-peer failures retain exact behavior. Stub builders and peers are intentional controls and do not confer actual release readiness. 0 regression cases added. Scoped qualification passed: 8 tests; evidence: native-180-selection-qualification-proof.json, native-180-selection.tap.

Canonical source and changelog hashes are recorded. 367 unique source findings are staged across 1000 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native180: all newly disclosed fixture defects are repaired and qualified. Framework185/185, permanent selection26/26; three unchanged cohorts48 cases reuse valid source-bound receipts without reexecution. Keep179 failed reports as history, not current permission/qualification blockers. Do not repeat these unchanged tests.
- Next work is the remaining native product comparisons, not another permission round or another rerun of qualified infrastructure. NeoDB431106f needs complete collection snapshots/canonical aliases/unknown-member behavior; NeoDBf3aa15b needs bounded durable legacy-data/backfill assessment, not the already-qualified atomic publication repair.
- Native180 selector staging cleanup removed exactly four files and one directory,62473 bytes. The single reusable QA source/deps/build/PostgreSQL and reports remain; no database or private VM was started this turn. Current QA foundation remains179/857f9649c960264ee86a9d8d1c77b333cae4a5bbc487de3d0519c820d0f175fb.
- Full objective remains231 assessments plus153 qualification rows. Complete remaining beneficial implementations, consolidated BE/FE strict tests/types/lint/build, latest-compatible dependencies/vendor security, actual stock matrix/migration/concurrency, HA B-before-A deployment with one immutable FE artifact, and every accessible auth/anon page ten-minute browser/backend soak. Current synthetic/scoped evidence does not discharge any of those whole-product obligations.
- User authorization covers required repairs, qualification and deployment; no unanswered permission prompt remains. Production verification stays read-only; no test posts/follows/reactions/DMs/accounts/tokens, retired.99, full source/dependency/database copies or accumulated backups.

## Native API/UI pass: native-api-ui-181

Checkpoint UTC: 2026-10-09T04:50:27.265Z. Original 1,250: 909 closed/consolidated, 341 retained. Entire ledger: 1412 rows, 1028 closed and 384 open (231 assessment, 153 qualification).

Applied15 canonical BE/FE/changelog owners for actual cultural collection contents and bounded read-time legacy labels. Six new files register51 new cases:32 BE and19 FE. Existing metadata tests are preserved in their original file, with new cases in a separate projection test. Actual Vitest24/24 passes (19 new plus5 existing byline cases), no stderr. Strict BE compile rejects my new map-as-and guard before all50 selected tests; no BE cases ran. Strict focused ESLint finds one two-space indentation error. Both exact corrections are prepared as immutable next-pass bodies, not silently applied or called qualified. No stock/browser/deployment claims; no new whole rows closed.

- native-neodb-ordered-collection-item-workflows: Add an ordered, bounded read-only collection projection with mixed catalogue types, bidirectional leading aliases, owned public roots/first pages, private-cache concealment, retained pending references and explicit empty/partial/truncated states. Show real member rows outside collapsed catalogue details, resolve books through Books and defer saved-list queries until a user action. Nineteen new FE cases and five existing byline cases pass;16 new projection cases plus the SQL collection integration case have not run because strict compile caught my boolean guard.36 cumulative new collection regressions are registered, not all qualified. 36 regression cases added. Scoped qualification remains pending.
- native-neodb-catalogue-provider-text-boundary: Extend the existing catalogue text boundary to bounded localized-label arrays, nested Markdown text and encoded labels. Select known localized fields at provider and received-activity boundaries; keep ordinary bracketed titles, reject oversized/overdeep encoding and never evaluate Python representations or rewrite signed/cache/user-reference data. Add15 further cases (13 decoder plus provider and stored-object integration),19 cumulative with the earlier four. Current BE qualification did not reach any tests because another new module failed strict compilation; preserve earlier receipts as historical scope, not proof of these changed inputs. 19 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 368 unique source findings are staged across 1007 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native181 next: apply only native-181-next-repair-source-phase.json (explicit is_map collection guard and one indentation-only FE fix), guarded by native181 hashes. No permission question is needed. Then run the50 actual BE cases for the first time and qualify the correction; do not replay unchanged185/26/48 tooling or124 publication controls.
- Native181 actual FE proof is24/24 with empty stderr. Actual strict lint finds one indentation error; BE strict compile fails before all50 cases. Failed gates and prepared repairs remain immutable, not green or deployed. Source bodies are native-181-source-phase.json; do not reread canonical files.
- Native181 introduces51 new cases (32BE/19FE); the existing metadata four and byline five are retained controls, not newly counted. No synthetic receipt closes stock wire behavior or ten-minute browser coverage.
- NeoDB431106f retains complete incoming typed collection snapshot/Add/Remove/paged hydration and actual no-audience catalogue visibility assessment. Current projection accepts only explicitly public cached catalogue metadata and exposes honest pending references otherwise; do not assert full stock shelf import.
- NeoDBf3aa15b read-time label repair must preserve signed objects and all user/library references. Do not copy peer-specific unbounded orphan scans or destructive backfills without matching local schema/reference evidence.
- Complete remaining native assessments and beneficial implementations, consolidated strict BE/FE tests/types/lint/build, latest-compatible dependencies/vendor-security, actual stock matrix/migration/concurrency, HA B-before-A rollout with one immutable FE artifact and every accessible auth/anon ten-minute browser/backend soak. Goal stays active; scoped proofs do not discharge whole-release obligations.
- No production posts/follows/reactions/DMs/accounts/tokens, retired.99, full source/dependency/build/database copies or accumulated backups. QA is the single retained installation at /var/tmp/unfathomably-native-qa-20261003-022, now pinned to native181/fba952724be102b66980df812225184d96e7a7c4275ec18c47cf3d50d89a2621; private PostgreSQL stopped, source unchanged and zero owned processes after the failed compile.

## Native API/UI pass: native-api-ui-182

Checkpoint UTC: 2026-10-09T05:16:44.180Z. Original 1,250: 909 closed/consolidated, 341 retained. Entire ledger: 1412 rows, 1028 closed and 384 open (231 assessment, 153 qualification).

Applied exactly2 recorded corrections to canonical BE/FE. Strict backend compile now passes; all50 actual cultural cases executed and49 passed. SQL insertion evidence proves the sole failure comes from Note-factory author injection into a public cached page. All28 relevant text/provider/stored-cache cases pass as an explicit subset; no whole failed gate is called green. Actual FE24/24 passes with empty stderr. Strict canonical FE lint still fails1 react/jsx-indent after the previous indentation correction exposed conflicting rules. Prepared a conventional multiline JSX body that passes actual strict stdin lint, plus exact wire fixtures and3 new owner/origin cases. Neither prepared repair is applied. No new finding inflated for correcting our own mistakes, no whole rows closed, no deployment or browser-soak claim.

- native-neodb-ordered-collection-item-workflows: Corrected the product boolean guard and passed strict backend compilation. Actual50-case cohort passed49; the sole failure is proven to be a Note factory injecting an unrelated author into a collection-page wire fixture, not a reason to relax visibility checks. Actual24 FE cases pass, including19 member/normalization cases. Current panel lint exposes an indentation-rule conflict; the conventional multiline replacement passes strict draft lint but is not yet canonical. Exact wire fixtures and3 additional owner/origin controls are prepared. Collection scope remains pending until the corrected cases and canonical lint pass. 0 regression cases added. Scoped qualification remains pending.
- native-neodb-catalogue-provider-text-boundary: Actual isolated SQL qualification passed all28 relevant metadata/provider/stored-cache cases with unchanged source, stopped private PostgreSQL and zero owned processes. This proves the bounded read-time normalization and legacy cache recovery subset, not the entire50-case cohort (49 passed; one unrelated page fixture failed). Preserve signed raw objects and references. NeoDB-specific durable retention/backfill applicability remains explicitly open; do not claim stock migration coverage. 0 regression cases added. Scoped qualification passed: 28 tests; evidence: native-182-source-phase.json, native-182-product-qualification-proof.json, native-182-product-tests.json, native-182-fe-qualification-proof.json, native-182-fe-eslint-proof.json, native-182-failed-fixture-log-evidence.json, native-182-next-repair-source-phase.json, native-182-next-panel-eslint-proof.json, native-182-metadata-scope-proof.json.

Canonical source and changelog hashes are recorded. 368 unique source findings are staged across 1007 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native182 next: apply exactly native-182-next-repair-source-phase.json once in183. It replaces Note-factory-injected data with exact cached wire records, adds3 explicit owner/origin controls and normalizes the JSX action nesting. The prepared panel passes strict stdin lint. User already authorizes correction; no permission prompt. Then run53 BE cases, canonical strict FE lint and source-bound24 FE cases.
- Native182 actual BE50 executed/49 passed, strict compile passed, one fixture failure proven by the SQL insert log. Actual FE24/24 passes; canonical strict lint1 react/jsx-indent failure. Only28 metadata-related BE cases are separately qualified; do not declare the whole cultural batch qualified or deployed.
- QA is the single retained installation at /var/tmp/unfathomably-native-qa-20261003-022, now pinned to native-182-complete-owned.sha256/656d71d349e9f21e149080d2576bec2da58e43e24ed6d5d9ae12ea9e42587b6e. One source file/10517bytes transferred; no source/dependency/build/database copies. Independent teardown proves source unchanged, PG stopped and zero owned processes. No182 remote staging directory was created.
- NeoDB431106f retains complete incoming typed collection snapshot/Add/Remove/paged hydration and actual no-audience catalogue visibility assessment. Current projection accepts only explicitly public cached catalogue metadata and exposes honest pending references otherwise; do not assert full stock shelf import.
- NeoDBf3aa15b read-time label repair must preserve signed objects and all user/library references. Do not copy peer-specific unbounded orphan scans or destructive backfills without matching local schema/reference evidence.
- Complete remaining native assessments and beneficial implementations, consolidated strict BE/FE tests/types/lint/build, latest-compatible dependencies/vendor-security, actual stock matrix/migration/concurrency, HA B-before-A rollout with one immutable FE artifact and every accessible auth/anon ten-minute browser/backend soak. Goal stays active; scoped proofs do not discharge whole-release obligations.
- After these corrections, continue remaining native assessments without replaying unchanged185/26/48 tooling or124 atomic-publication controls. Overall goal remains active; no live publication tests or retired.99 access.

## Native API/UI pass: native-api-ui-183

Checkpoint UTC: 2026-10-09T05:39:11.910Z. Original 1,250: 910 closed/consolidated, 340 retained. Entire ledger: 1412 rows, 1029 closed and 383 open (230 assessment, 153 qualification).

Applied2 canonical corrections and3 new backend controls. Actual recovered private operation passes53/53 BE cases with strict compile/selected-test format/source guards and independent teardown. Actual FE24/24 and canonical strict lint pass. Local collection scope39 and metadata scope28 are qualified as explicit subsets. A preflight-only wrapper mistake reused an old run ID; authoritative no-mutation evidence preceded correction and the successful unique run, with no test environment restart or copy. Actual successful-test log reveals one unused Factory import, prepared for next cleanup rather than suppressing warnings. Reused two complete peer patches for next assessments; close only the NeoDB local-journal template comparison because it intentionally leaves the wire content warning unchanged, while native inputs already separate title/warning. No new patch/finding counted from correcting our own staging mistakes. No full release, stock, browser or deployment claim.

- native-neodb-ordered-collection-item-workflows: Actual private qualification passes all53 backend and24 frontend cases. The exact collection subset is20 BE cases (19 projection plus1 SQL discovery) and19 FE member/normalization cases,39 total. Added3 explicit owner/origin controls and exact cached wire fixtures instead of factory authors. Canonical multiline panel passes strict lint; backend strict compile/selected-test formatting/source guards/independent teardown pass. One unused test import remains as an explicitly recorded warning cleanup, not a product visibility relaxation. Full incoming/paged/stock wire behavior and release/browser/deployment obligations are not inferred from the local projection scope. 39 regression cases added. Scoped qualification passed: 39 tests; evidence: native-183-source-phase.json, native-183-recovery-product-qualification-proof.json, native-183-recovery-product-tests.json, native-183-fe-qualification-proof.json, native-183-fe-vitest.json, native-183-fe-eslint-proof.json, native-183-cultural-scope-proof.json, native-183-warning-inspection.json.
- native-neodb-catalogue-provider-text-boundary: All28 relevant metadata, provider and stored-cache cases pass within the actual successful53-case backend cohort. Source guards and independent teardown pass. The bounded read-time repair remains non-mutating and preserves signed cached objects. NeoDB-specific durable/library retention and migration applicability remain separate assessment; do not adopt unsafe orphan deletion or count this as a full peer migration proof. 0 regression cases added. Scoped qualification passed: 28 tests; evidence: native-183-source-phase.json, native-183-recovery-product-qualification-proof.json, native-183-recovery-product-tests.json, native-183-fe-qualification-proof.json, native-183-fe-vitest.json, native-183-fe-eslint-proof.json, native-183-cultural-scope-proof.json, native-183-warning-inspection.json.

Canonical source and changelog hashes are recorded. 368 unique source findings are staged across 1007 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native183 next: apply native-183-next-repair-source-phase.json once to remove the unused Pleroma.Factory test import, with current183 guard. No product semantics or registered case changes. Combine it with the next actual product assessment batch; do not ask permission, replay old run IDs or rebuild/copy the retained QA.
- Native183 source-bound53 BE cases,24 FE cases and canonical strict FE lint pass. Current successful53-case test log has one unused test import warning; zero-warning test-log/release qualification is not complete. Relevant39 collection and28 metadata cases are qualified without closing remaining stock/wire/library scopes.
- Single retained QA /var/tmp/unfathomably-native-qa-20261003-022 is now pinned to native-183-complete-owned.sha256/a37e81d8d889fe640ab9a647af9aef38b4a5c3973bbf2e373dd7fb8b271e699a. One BE test file/11148bytes transferred. No full source/dependency/build/database copies or runtime staging directory. Source unchanged/privatePG stopped/owned processes0.
- Qualification wrapper lesson: run IDs do not share the hyphenated native-183 filename namespace. Set the unique run explicitly and check its guard before invocation; never rely on global checkpoint-token replacement. Initial183 failed before source transfer, then the corrected native183-cultural-cohort executed exactly53 cases. Keep both failure and successful evidence; do not overwrite or replay either.
- Next label/title dossier is native-183-next-label-title-evidence.json, with current-owner map native-183-label-title-owner-map.json. NeoDB9ae4308 is closed as local-template-only/no safe wire warning reinterpretation. Dokieli07565d short annotation labels/introduction remains open; no RDF registry/signature participation claim. Frozen current NativeObject source is native-176-source-phase.json; some older renderer owner snapshots were not recovered by the source-phase index scan, so do not fabricate their contents or reread canonical owners without a genuine recovery need.
- NeoDB431106f retains complete incoming typed collection snapshot/Add/Remove/paged hydration and actual no-audience catalogue visibility assessment. Current projection accepts only explicitly public cached catalogue metadata and exposes honest pending references otherwise; do not assert full stock shelf import.
- NeoDBf3aa15b read-time label repair must preserve signed objects and all user/library references. Do not copy peer-specific unbounded orphan scans or destructive backfills without matching local schema/reference evidence.
- Complete remaining native assessments and beneficial implementations, consolidated strict BE/FE tests/types/lint/build, latest-compatible dependencies/vendor-security, actual stock matrix/migration/concurrency, HA B-before-A rollout with one immutable FE artifact and every accessible auth/anon ten-minute browser/backend soak. Goal stays active; scoped proofs do not discharge whole-release obligations.
- Continue all remaining beneficial native assessments, then consolidated strict BE/FE suites/types/lint/build, compatible latest dependencies/vendor security, real stock/migrations/concurrency, B-before-A rollout with one immutable FE artifact, all accessible auth/anon ten-minute browser/backend soak. User authorizes correction/qualification/deployment; no permission prompts or production write probes. Goal remains active.

## Native API/UI pass: native-api-ui-184

Checkpoint UTC: 2026-10-09T06:14:51.176Z. Original 1,250: 910 closed/consolidated, 340 retained. Entire ledger: 1412 rows, 1029 closed and 383 open (230 assessment, 153 qualification).

Implemented the peer-derived OAuth registered-text storage boundary in canonical BE, documented its input lengths, added15 regression cases and removed the disclosed unused collection-test import. Actual retained private QA executes exactly55 cases:54 pass,1 new test assumes HTTP422 for a request-schema rejection that correctly returns HTTP400. All9 new direct model/database checks,5 other new API checks and19 collection cases pass. Strict compile and selected format pass without compiler warnings; source unchanged/privatePG stopped/owned processes0. Prepared exact test expectation and OpenAPI HTTP400 documentation corrections for the next single source phase. No production writes, deployment, full release or closure of remaining remote-ID/unsigned-JSON assessments. Two unexecuted setup errors were caught before source writes and corrected; small draft staging was removed. Reused primary evidence and examined three additional small workflow patch dossiers without claiming native comparison closure.

- native-oauth-registered-text-storage-boundaries: Prevent client-controlled OAuth metadata and joined callbacks from reaching PostgreSQL with overlong code-point counts, NUL or invalid UTF-8. Reject rather than truncate. Actual9 model/storage controls and5 of6 API controls pass; one new API assertion requires the existing schema HTTP400 contract. No full qualification or deployment claim. 15 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 369 unique source findings are staged across 1009 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native184 next: apply exactly native-184-next-repair-source-phase.json once. It changes only the failed overlong-metadata test from422 to400 and documents request-schema HTTP400 next to changeset HTTP422. All other rejection semantics remain intact. User authorizes corrections and qualification; do not ask permission or reread canonical owners. Use current native-184-source-phase.json hashes, explicit new run ID and native-184-complete-owned.sha256 foundation.
- Actual native184 private cohort55 executed/54 passed. The1 remaining failure is the new API assertion, not a database exception or product relaxation. All9 direct storage cases,5 other API cases,21 previous OAuth cases and19 collection cases pass. Strict library compile/selected-test formatting pass without compiler warnings. Source unchanged/privatePG stopped/owned processes0. No global qualification, full stock, browser or deployment proof.
- Single retained QA /var/tmp/unfathomably-native-qa-20261003-022 is pinned to native-184-complete-owned.sha256/75ea94ed338fcc3ea3380d1ea5ec58c95df51c732aba0246e964fd0d4bab924c. Five tiny BE source/test deltas total48372bytes; no full source/dependency/build/database copies. The unique small formatting directory was removed after output capture. No deployment was performed.
- Native184 setup lesson: check LASTEXITCODE only after a native process, never after PowerShell Set-Content; scope a changelog anchor to Unreleased rather than a repeated historical heading. Both failed invocations stopped before canonical writes. Primary output guards must not abort independent correction preparation; save correction evidence first and omit generated minified build sections from manual authored-patch display.
- Next small workflow dossiers are native-184-next-workflow-primary-evidence.json: Discourse provider-rate-limit batch gating, Pixelfed actual join-row pagination timestamps, WordPress inspector selection/state transitions and ownership of the theme surface. No native comparison closure or stock/browser proof is inferred merely from those peer changes.
- Complete remaining native assessments and beneficial implementations, consolidated strict BE/FE tests/types/lint/build, compatible latest dependencies/vendor security, actual stock matrix/migrations/concurrency, HA B-before-A deployment with one immutable FE artifact, and every accessible auth/anon ten-minute browser/backend soak. Whole goal stays active; never publish production test content.

## Native API/UI pass: native-api-ui-185

Checkpoint UTC: 2026-10-09T06:55:09.662Z. Original 1,250: 911 closed/consolidated, 339 retained. Entire ledger: 1412 rows, 1030 closed and 382 open (229 assessment, 153 qualification).

Completed the two disclosed OAuth expectation/schema corrections and implemented a useful peer-derived provider refusal gate, with27 new regressions. Actual single retained private QA passes all92 source-bound cases:36 OAuth,37 shared Retry-After/provider admission/discovery contracts,19 collection cases. Strict compile and selected format pass without warnings; source unchanged/privatePG stopped/owned processes0.9 deltas/124793bytes transferred, no source/dependency/build/database copies or production writes. One generator escaping error was detected and corrected in the unexecuted formatting draft before the single canonical phase. Close the Discourse provider-refusal lesson as locally implemented and scoped-qualified, not a stock Discourse/AI or whole-release claim. Native-object JSON storage and typed-field conversions are retained as the next concrete source signal, not an invented observed failure. Full remaining native/release/browser/HA obligations stay active.

- native-oauth-registered-text-storage-boundaries: Actual36 OAuth application and API cases pass after aligning the new overlong-metadata test with the existing HTTP400 schema path and documenting it next to changeset HTTP422. Inputs with NUL/invalid UTF-8/overlong code-point counts are rejected without credential rows; valid multibyte and combined-callback boundaries are preserved. Full release and deployment remain pending. 15 regression cases added. Scoped qualification passed: 36 tests; evidence: native-185-source-phase.json, native-185-application.json, native-185-product-qualification-proof.json, native-185-product-tests.json, native-185-product-phases.json, native-185-product-case-contract.json, native-185-actual-scopes.json, native-185-provider-refusal-comparison.json.
- native-discovery-provider-refusal-cooldown: Gate subsequent approved discovery requests after provider HTTP429 without blocking ordinary errors, authentication refusals, unrelated indexes or legacy compatibility. Share the existing bounded Retry-After parser with Web Push. Node-local refusal state survives search-task exit, bounds origins, retains longer concurrent deadlines, preserves full responses and reopens on expiry. Actual37 relevant shared-parser/gate/discovery cases pass, including27 new regressions. No universal transport, stock AI or release/deployment claim. 27 regression cases added. Scoped qualification passed: 37 tests; evidence: native-185-source-phase.json, native-185-application.json, native-185-product-qualification-proof.json, native-185-product-tests.json, native-185-product-phases.json, native-185-product-case-contract.json, native-185-actual-scopes.json, native-185-provider-refusal-comparison.json.

Canonical source and changelog hashes are recorded. 370 unique source findings are staged across 1013 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native185 actual92/92 cases pass:36 OAuth,37 shared Retry-After/gate/discovery,19 collection. Strict compile and selected format/source guard/independent teardown pass without compiler warnings. No more HTTP400 expectation or unused test-import correction remains. Do not replay resolved native184 failures or old run IDs.
- Single retained QA /var/tmp/unfathomably-native-qa-20261003-022 is pinned to native-185-complete-owned.sha256/10e2a08d411b0f91bdb3c93074a07efd223492554c72fd912886dc0bc090bb64.9 source/test deltas/124793bytes, no full copies; tiny formatter staging removed. Actual source unchanged/privatePG stopped/owned processes0.
- Next concrete source signal: native-185-next-native-input-owner-evidence.json. Current NativeObject source is frozen in native-176-source-phase.json with SHA5a1383cd3ee683f1d9e3a3e229bd90a355439f3c0b2eb40e08f426d68a94652f. Compare create/edit JSONB/NUL validation and unguarded typed-field to_string conversions against actual caller/API guards and non-production malformed-input tests, then repair useful defects. Do not invent a production crash or normalize signed remote identifiers.
- Provider cooldown intentionally preserves existing FE ready/unavailable envelopes. It covers four NativeDiscovery HTTP request paths, not every specialized adapter or all outbound federation. Already-started requests can finish; first-free-slot deferral protects active refusals at128-origin capacity. No stock Discourse embedding execution is claimed.
- Generator lesson: use String.raw for Elixir default-argument templates. The185 escaping defect was caught by isolated formatting before canonical writes, corrected under existing authorization, and the removed tiny staging directory was recreated only for the successful draft. No product rollback or extra source application was needed.
- Continue all remaining native assessments and beneficial changes, then consolidated strict BE/FE suites/types/lint/build, compatible latest dependencies/vendor security, actual stock/migrations/concurrency, B-before-A deployment with one immutable FE artifact, and every accessible auth/anon ten-minute browser/backend soak. Goal remains active; scoped92-case proof is not complete release or live deployment.

## Native API/UI pass: native-api-ui-186

Checkpoint UTC: 2026-10-09T07:29:58.291Z. Original 1,250: 911 closed/consolidated, 339 retained. Entire ledger: 1412 rows, 1030 closed and 382 open (229 assessment, 153 qualification).

Implement and scope-qualify native Worlds create/edit storage and shape boundaries using the existing decoded-JSON helper. Actual56 cases pass, including41 new authoring regressions and15 unchanged publication transactions. Keep complete remote input/storage comparison, stock matrix, release/browser and HA obligations open.

- native-worlds-local-authoring-input-boundaries: Three baseline validation crashes reproduced without starting a database or application; an enum array also crossed the scalar boundary. Reject malformed scalar shapes, invalid UTF-8, NUL text/keys/references and oversized numeric text before publication. Preserve valid numbers, half-stars, international text and omitted optional fields. Same helpers protect author-owned edits. Actual41 new authoring and15 existing transaction tests pass; full release qualification and deployment remain incomplete. 41 regression cases added. Scoped qualification passed: 56 tests; evidence: native-186-source-phase.json, native-186-application.json, native-186-input-probe-proof.json, native-186-product-qualification-proof.json, native-186-product-tests.json, native-186-product-phases.json, native-186-product-case-contract.json, native-186-actual-scopes.json, native-186-authoring-input-comparison.json.

Canonical source and changelog hashes are recorded. 371 unique source findings are staged across 1014 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Native186: actual56/56 authoring and transaction cases pass with strict compile, formatting, exact case IDs and guarded teardown. This supersedes the unqualified NativeObject shape/storage suspicion; no production failure is inferred from the baseline private probe.
- Native186: reuse the same private QA with native-186-complete-owned.sha256, digest b468537a029f4c867c0d0546d441d6bfa3dcec6842b9902b3e2ab0954fca81cc. Database is stopped and owned process count is0. Only2 source owners transferred; no full clones, dependency copies or database copies. Completed native186 controllers and run directories must not be replayed.
- Native186: malformed field rejection now covers local native create/edit only. Continue required/optional remote URI/index budgets and signed remote JSON decoding/scraped-catalogue durable paths before closing NeoDB61cc6d7 or ab72b65.
- Native186: frozen source has an internal NUL hash delimiter; string-search presence is not proof of input safety. Keep scope-aware call-path evidence instead of using raw marker presence as a guard.
- Native186: avoid PowerShell backtick escapes inside a JavaScript raw-template wrapper; use an explicit char10 for written LF. Function-header anchors must be unique and whitespace-tolerant. Both rejected staging attempts happened before product writes.
- Native186: partition actual qualification cases through the pinned case-ID/file contract, not optional reporter file fields. The scope-mapping guard was corrected without rerunning or weakening the56 passing cases.
- Full release/stock/browser/HA qualification remains incomplete. Complete remaining meaningful assessments, consolidated strict BE/FE gates, dependency/vendor/security review, authenticated/anonymous ten-minute page/backend soaks, and qualified B-before-A deployment before declaring the complete goal achieved.

## Native API/UI pass: native-api-ui-187

Checkpoint UTC: 2026-10-09T09:49:47.124Z. Original 1,250: 911 closed/consolidated, 339 retained. Entire ledger: 1412 rows, 1030 closed and 382 open (229 assessment, 153 qualification).

Native decoded storage: all84 actual cases passed (69 new storage regressions and15 existing publication transactions), seven guarded phases passed, source unchanged and private database stopped. Preserve exact signed identities, enforce actual SQL/index limits and cancel deterministic wrapped changesets. Withdraw the undeployed index-rebuilding migration; remaining peer scopes and full release gates remain open.

- native-federation-decoded-storage-boundaries: Reject unsafe UTF-8/NUL decoded storage and query inputs, validate remote actor reference code points against the actual varchar(255) schema and index byte budget, preserve typed timestamps/citext/legacy reads, and classify deterministic direct/persist-wrapped changesets without suppressing transient retries. 69 regression cases added. Scoped qualification passed: 84 tests; evidence: E:\codex-state\unfathomably-matrix-tiered-20261002\native-187-decoded-storage-comparison.json, E:\codex-state\unfathomably-matrix-tiered-20261002\native-187-actual-scopes.json, E:\codex-state\unfathomably-matrix-tiered-20261002\native-187-r4-product-qualification-proof.json, E:\codex-state\unfathomably-matrix-tiered-20261002\native-187-r4-product-tests.json, E:\codex-state\unfathomably-matrix-tiered-20261002\native-187-r4-product-case-contract.json, E:\codex-state\unfathomably-matrix-tiered-20261002\native-187-r4-product-phases.json, E:\codex-state\unfathomably-matrix-tiered-20261002\native-187-r3-schema-proof.json.

Canonical source and changelog hashes are recorded. 372 unique source findings are staged across 1016 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Continue61cc optional URI/preview metadata and mention portions andab72 unsigned catalogue/scraped storage and recursion/size budget assessment; do not re-review the already recorded primary patches.
- Use native-187-r4-complete-owned.sha256 as the latest single private QA foundation; transfer only changed owners and do not copy databases/dependencies or repeat the withdrawn migration.
- Run consolidated BE/FE strict qualification, dependency/vendor security checks, stock matrix and browser/backend soaks before B-before-A HA deployment; scoped84/84 is not full release qualification.

## Native API/UI pass: native-api-ui-188

Checkpoint UTC: 2026-10-09T10:34:22.455Z. Original 1,250: 911 closed/consolidated, 339 retained. Entire ledger: 1412 rows, 1030 closed and 382 open (229 assessment, 153 qualification).

All166 actual backend cases passed, including32 new nesting/input regressions,69 storage cases,15 publication cases and50 parameterized preview cases; seven source/compile/teardown phases passed. All12 compiled-inventory helper tests passed. Recover the inventory-only mismatch without rerunning passing backend tests. Retain extended URI/catalogue assessment and all release/deployment gates.

- native-decoded-storage-nesting-and-preview-inputs: Bound decoded nesting without limiting shallow geographic width or rewriting signed data; reject improper lists and unsupported preview containers, and validate preview read/backfill/delete inputs before parsing and queued JSONB writes. Preserve typed Ecto fields, good cached cards and exact long preview URLs. 32 regression cases added. Scoped qualification passed: 166 tests; evidence: native-188-storage-and-preview-comparison.json, native-188-actual-scopes.json, native-188-compiled-inventory-qualification-proof.json, native-188-r1-product-tests.json, native-188-r1-product-phases.json, native-188-compiled-case-contract.json.
- native-source-bound-compiled-test-contracts: Replace literal-title counting with bounded source-bound pre-run ExUnit registration, explicit per-file counts and fail-closed scope/digest/owner/exclusion checks. Test outcomes cannot define their own required scope; twelve actual Node tests pass and the real166-case parameterized backend report is independently checked. 12 regression cases added. Scoped qualification passed: 12 tests; evidence: native-188-inventory-qualification-proof.json, native-188-inventory-tests.tap, native-188-compiled-case-contract.json, native-188-compiled-inventory-qualification-proof.json.
- UF-PREVIEW-DECODED-PERSISTENCE: Current33 preview-field and17 preview-persistence cases pass in the actual166-case cohort, preserving signed/encoded URLs, permitted display cleanup, integer/numeric boundaries, cache-before-stream publication, valid/malformed TTL behavior and transient retry semantics.32 new nesting/input cases supplement rather than replace this earlier scope; full release qualification remains open. 0 regression cases added. Scoped qualification passed: 50 tests; evidence: native-188-storage-and-preview-comparison.json, native-188-actual-scopes.json, native-188-compiled-inventory-qualification-proof.json, native-188-r1-product-tests.json, native-188-compiled-case-contract.json.

Canonical source and changelog hashes are recorded. 374 unique source findings are staged across 1019 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Continue61cc extended indexed reference/mention storage mapping andab72 unsigned catalogue/scraped/API budget mapping using actual native schemas and owner snapshots, without re-reviewing the primary patches.
- Future parameterized backend cohorts must use build_scripts/qualification-case-contract.cjs with source-bound compiled registration and explicit file counts, not a literal test-title regex or outcome-derived scope.
- Use native-188-r1-complete-owned.sha256 as the current single QA foundation; explicitly adopt every selected test owner before the selector, transfer only deltas and retain private database teardown.
- Run consolidated BE/FE strict release qualification, dependency/vendor security review, stock matrix and browser/backend soaks, then B-before-A HA deployment.166 backend plus12 infrastructure cases are focused evidence, not a released product.

## Native API/UI pass: native-api-ui-190

Checkpoint UTC: 2026-10-09T11:40:17.082Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (223 assessment, 157 qualification).

Resume concrete source work after the user correction, without new infrastructure or repeated focused tests. Implement current-row atomic MFA settings changes, FE MFA credential/result/submission ownership, and SQL-single-use/current-account/rollback-safe OAuth grants. Add46 unexecuted regressions across five test owners; update both canonical changelogs. Complete six bounded source comparisons; two require no native modification and four move to explicit qualification. Retain portable transport, all other assessments and global release/deployment gates.

- native-mfa-current-row-verified-mutations: Serialize factor proof and settings changes on the current SQL user row, refusing stale recovery-set reuse and stale-disabled-factor bypass while preserving explicit administrator recovery and disabled-method idempotence. 15 regression cases added. Scoped qualification remains pending.
- native-fe-mfa-session-and-submission-ownership: Capture MFA API credentials before REQUEST dispatch, discard replaced-session results, propagate recovery-code failures, omit submitted proof codes from Redux actions, and prevent duplicate/unmounted authenticator-removal outcomes. 11 regression cases added. Scoped qualification remains pending.
- native-oauth-current-authority-single-use-grants: Claim current application/owner-bound unexpired codes with SQL CAS, use current account status under a consistent user-before-authorization lock order, revalidate claimed-row redirect/PKCE proof, and roll back consumption on failed token issuance while preserving app-only credentials. 20 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 377 unique source findings are staged across 1028 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Continue remaining retained source comparisons in larger bounded subsystem batches from checkpoint190; do not re-review these six source decisions or the old primary patches.
- The46 new190 regressions are authored only. Qualify them with inherited MFA/OAuth/controller/parser suites in the consolidated source batch, including genuinely independent SQL sessions and HA stream/token revocation. Do not claim runtime success or production deployment.
- Keep native189 extended indexed references/catalogue budgets and the portable FEP-ef61 transport/controller rows retained; no absent native feature has been invented or counted as supported.
- Reuse the single stopped188r1 QA foundation and transfer source deltas only. Do not create another full QA/dependency/build/database copy or accumulate backups.
- Complete consolidated BE/FE strict tests/types/lint/build, dependency/vendor security, stock matrix and ten-minute browser/backend qualification, followed by B-before-A HA rollout and read-only verification.

## Native API/UI pass: native-api-ui-191

Checkpoint UTC: 2026-10-09T12:10:04.899Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (221 assessment, 159 qualification).

Continue actual source repairs without another inventory/harness/SQL loop. Harden public actor-key ownership/representation/purpose, contain and safely report real webhook delivery failures, and keep external OAuth provider failures opaque in browser flashes/logs. Add59 authored/unexecuted cases across four new test owners (32key,11webhook,8provider,8invite). Update BE changelog. Complete provider-callback and existing atomic-invite native comparisons into qualification; keep broader job diagnostics and DPoP EC shape retained. No tests/builds/deployment/new full QA copies.

- native-public-actor-key-purpose-and-authority: Reject contradictory controller/owner or method IDs, ambiguous/private encodings and non-verification JWK purposes/algorithm classes while retaining canonical coordinate, padded coordinate, historical owner and RFC9864 Ed25519 compatibility. 32 regression cases added. Scoped qualification remains pending.
- native-webhook-secret-free-delivery-failure-boundary: Preserve finite observable failure reasons/HTTP statuses while preventing detached delivery tasks from logging signed requests, secret-bearing URLs, report/account data or opaque transport exceptions. 11 regression cases added. Scoped qualification remains pending.
- native-oauth-provider-opaque-browser-failures: Do not interpolate arbitrary provider strategy errors into browser flashes or native logs; keep a fixed user-facing error and finite diagnostic without weakening redirect validation. 8 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 380 unique source findings are staged across 1033 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Continue remaining source comparisons from191 without repeating these owner reads or primary patches. Use native-191-source-phase.json for the nine modified/current owners; other191 first-read owners are frozen separately.
- The59 new191 cases and46 new190 cases are authored only. Run their real BE/FE/controller suites, strict format/lint/type/build and independent SQL/HA/security qualification in the consolidated source batch. No new runtime success or deployment has been claimed.
- Keep broader queue/admin diagnostic ownership, DPoP EC key shape, portable transport and extended indexed references retained until their actual native comparisons are finished.
- Reuse the single stopped188r1 QA foundation, transfer deltas only, and retain the B-before-A deployment and authenticated/anonymous ten-minute browser/backend gates.

## Native API/UI pass: native-api-ui-192

Checkpoint UTC: 2026-10-09T12:54:19.084Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (221 assessment, 159 qualification).

Implement two actual collection projection repairs: bounded batched received page chains, and audience-aware stock typed catalogue metadata visibility. Preserve ordering and unknown refs, detect cycles/missing/foreign/private pages, distinguish count mismatch from authoritative empty, and reject private inherited audience. Add23 authored cases; keep complete incoming snapshot/Add/Remove and durable remote hydration assessments open. No broad audit restart, full QA copy, production activity, qualification or deployment.

- native-neodb-received-page-chain-projection: Read up to four received page batches shared across the discovery page; preserve valid prefix and item ordering with one global40-member budget, owner/origin/partOf checks, cycle detection and honest completeness. 16 regression cases added. Scoped qualification remains pending.
- native-neodb-typed-unaudienced-catalogue-projection: Display stock typed catalogue metadata when delivery fields are absent or empty while refusing explicitly private audiences and noncatalogue posts; prevent private embedded page audiences from inheriting public delivery. 7 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 382 unique source findings are staged across 1034 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Continue source comparisons from192 using existing frozen owners, not another original-corpus screen. Complete real incoming cultural collection snapshot/Add/Remove authority and persistence assessment before closing NeoDB431106f.
- Consolidate qualification for the46 authored190 cases,59 authored191 cases and23 authored192 cases, preserving actual SQL/controller and frontend coverage. These cases have not run.
- Reuse the single188r1 private QA, transfer deltas only, and retain global dependency/vendor/security and B-before-A deployment/browser soak gates. No pending qualification or production work is complete.
- Keep broader queue/admin diagnostic ownership, DPoP EC key shape, portable transport and extended indexed references retained until their actual native comparisons are finished.

## Native API/UI pass: native-api-ui-193

Checkpoint UTC: 2026-10-09T13:01:04.580Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (221 assessment, 159 qualification).

Repair staging receipt admission for the two already-implemented191 owners keys.ex and webhook/notify.ex using exact frozen pre-edit provenance and matching canonical/current snapshots. This is ownership bookkeeping, not two new repairs, not another audit, and not qualification or deployment.



Canonical source and changelog hashes are recorded. 382 unique source findings are staged across 1036 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- ChangedExistingFiles must refer to existing receipt entries; use ChangedFiles with exact before-source provenance when a touched pre-existing file is not yet admitted. The191 keys and webhook owners are now explicit guarded deployment inputs.
- Continue source comparisons from192 using existing frozen owners, not another original-corpus screen. Complete real incoming cultural collection snapshot/Add/Remove authority and persistence assessment before closing NeoDB431106f.
- Consolidate qualification for the46 authored190 cases,59 authored191 cases and23 authored192 cases, preserving actual SQL/controller and frontend coverage. These cases have not run.
- Reuse the single188r1 private QA, transfer deltas only, and retain global dependency/vendor/security and B-before-A deployment/browser soak gates. No pending qualification or production work is complete.
- Keep broader queue/admin diagnostic ownership, DPoP EC key shape, portable transport and extended indexed references retained until their actual native comparisons are finished.

## Native API/UI pass: native-api-ui-194

Checkpoint UTC: 2026-10-09T13:06:13.674Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (221 assessment, 159 qualification).

The consolidated137-case private qualification admitted17 guarded source owners (122710bytes, zero full copies) and stopped only at strict formatting before DB/compile/tests. Apply the exact five formatter-only test corrections while preserving scope, original failed proof and stopped private resources. Product behavior changes and new findings:0. Tests and deployment remain unproved.



Canonical source and changelog hashes are recorded. 382 unique source findings are staged across 1036 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Run the same137-case compiled-registration cohort against the formatter-corrected canonical owners. Preserve native-193-pending-proof.json; it proves no tests ran and private DB/process teardown succeeded.
- ChangedExistingFiles must refer to existing receipt entries; use ChangedFiles with exact before-source provenance when a touched pre-existing file is not yet admitted. The191 keys and webhook owners are now explicit guarded deployment inputs.
- Continue source comparisons from192 using existing frozen owners, not another original-corpus screen. Complete real incoming cultural collection snapshot/Add/Remove authority and persistence assessment before closing NeoDB431106f.
- Consolidate qualification for the46 authored190 cases,59 authored191 cases and23 authored192 cases, preserving actual SQL/controller and frontend coverage. These cases have not run.
- Reuse the single188r1 private QA, transfer deltas only, and retain global dependency/vendor/security and B-before-A deployment/browser soak gates. No pending qualification or production work is complete.
- Keep broader queue/admin diagnostic ownership, DPoP EC key shape, portable transport and extended indexed references retained until their actual native comparisons are finished.

## Native API/UI pass: native-api-ui-195

Checkpoint UTC: 2026-10-09T13:17:14.742Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (221 assessment, 159 qualification).

Strict private formatting and compilation passed;133 of136 actual backend cases passed and8 of11 frontend cases passed. Repair the real page-depth exhaustion reporting defect; make OAuth insertion and invitation accounting fixtures exercise actual rollback paths, and render MFA inputs inside the real Redux provider rather than suppressing locale errors. Correct the saved existing projection count to its19 pre-run registered cases. Preserve all failed proofs; no qualification rerun or production change is claimed by this record.



Canonical source and changelog hashes are recorded. 382 unique source findings are staged across 1036 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Finish the same136-case BE and11-case FE pending cohorts. Preserve native-194-pending-proof.json and native-194-fe-mfa-tests.json; these are failed qualification attempts, not release evidence.
- Run the same137-case compiled-registration cohort against the formatter-corrected canonical owners. Preserve native-193-pending-proof.json; it proves no tests ran and private DB/process teardown succeeded.
- ChangedExistingFiles must refer to existing receipt entries; use ChangedFiles with exact before-source provenance when a touched pre-existing file is not yet admitted. The191 keys and webhook owners are now explicit guarded deployment inputs.
- Continue source comparisons from192 using existing frozen owners, not another original-corpus screen. Complete real incoming cultural collection snapshot/Add/Remove authority and persistence assessment before closing NeoDB431106f.
- Consolidate qualification for the46 authored190 cases,59 authored191 cases and23 authored192 cases, preserving actual SQL/controller and frontend coverage. These cases have not run.
- Reuse the single188r1 private QA, transfer deltas only, and retain global dependency/vendor/security and B-before-A deployment/browser soak gates. No pending qualification or production work is complete.
- Keep broader queue/admin diagnostic ownership, DPoP EC key shape, portable transport and extended indexed references retained until their actual native comparisons are finished.

## Native API/UI pass: native-api-ui-196

Checkpoint UTC: 2026-10-09T13:24:02.720Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (221 assessment, 159 qualification).

Real strict-format and warnings-as-errors backend compilation pass. All136 source-bound registered BE cases and11 FE cases pass, including117 new BE and11 new FE regressions from190-192 plus19 existing projection controls. Exact rollback/limit/Redux failures are repaired; no errors suppressed. Reuse the single QA, transfer only scoped deltas, stop its database and owned processes. Update eight existing finding records with scoped evidence, not eight new repairs. Remaining source comparisons, independent SQL/HA/vendor/security/full release qualification and production deployment stay open.

- native-mfa-current-row-verified-mutations: Serialize factor proof and settings changes on the current SQL user row, refusing stale recovery-set reuse and stale-disabled-factor bypass while preserving explicit administrator recovery and disabled-method idempotence. 15 regression cases added. Scoped qualification passed: 15 tests; evidence: native-195-pending-proof.json, native-195-pending-case-contract.json.
- native-fe-mfa-session-and-submission-ownership: Capture MFA API credentials before REQUEST dispatch, discard replaced-session results, propagate recovery-code failures, omit submitted proof codes from Redux actions, and prevent duplicate/unmounted authenticator-removal outcomes. 11 regression cases added. Scoped qualification passed: 11 tests; evidence: native-195-fe-mfa-proof.json, native-195-fe-mfa-tests.json.
- native-oauth-current-authority-single-use-grants: Claim current application/owner-bound unexpired codes with SQL CAS, use current account status under a consistent user-before-authorization lock order, revalidate claimed-row redirect/PKCE proof, and roll back consumption on failed token issuance while preserving app-only credentials. 20 regression cases added. Scoped qualification passed: 20 tests; evidence: native-195-pending-proof.json, native-195-pending-case-contract.json.
- native-public-actor-key-purpose-and-authority: Reject contradictory controller/owner or method IDs, ambiguous/private encodings and non-verification JWK purposes/algorithm classes while retaining canonical coordinate, padded coordinate, historical owner and RFC9864 Ed25519 compatibility. 32 regression cases added. Scoped qualification passed: 32 tests; evidence: native-195-pending-proof.json, native-195-pending-case-contract.json.
- native-webhook-secret-free-delivery-failure-boundary: Preserve finite observable failure reasons/HTTP statuses while preventing detached delivery tasks from logging signed requests, secret-bearing URLs, report/account data or opaque transport exceptions. 11 regression cases added. Scoped qualification passed: 11 tests; evidence: native-195-pending-proof.json, native-195-pending-case-contract.json.
- native-oauth-provider-opaque-browser-failures: Do not interpolate arbitrary provider strategy errors into browser flashes or native logs; keep a fixed user-facing error and finite diagnostic without weakening redirect validation. 8 regression cases added. Scoped qualification passed: 8 tests; evidence: native-195-pending-proof.json, native-195-pending-case-contract.json.
- native-neodb-received-page-chain-projection: Read up to four received page batches shared across the discovery page; preserve valid prefix and item ordering with one global40-member budget, owner/origin/partOf checks, cycle detection and honest completeness. 16 regression cases added. Scoped qualification passed: 16 tests; evidence: native-195-pending-proof.json, native-195-pending-case-contract.json.
- native-neodb-typed-unaudienced-catalogue-projection: Display stock typed catalogue metadata when delivery fields are absent or empty while refusing explicitly private audiences and noncatalogue posts; prevent private embedded page audiences from inheriting public delivery. 7 regression cases added. Scoped qualification passed: 7 tests; evidence: native-195-pending-proof.json, native-195-pending-case-contract.json.

Canonical source and changelog hashes are recorded. 382 unique source findings are staged across 1036 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current single private QA foundation is native-195-pending-complete-owned.sha256, SHA2562c9b57e79f1303ad1d7927de9944a5140995b83ff77d10bd5c8ef3f8e94fb26e, at /var/tmp/unfathomably-native-qa-20261003-022 on social-b. Its136 BE and11 local FE cases are now actual scoped passes; do not replay them for bookkeeping or copy a new QA.
- Continue the221 retained source assessments from native-pass-routing-native-api-ui-196.json using frozen owner/evidence snapshots. The159 qualification rows and overall goal remain incomplete; scoped case success does not confer release qualification.
- Before deployment, finish required independent SQL/HA coverage, canonical whole-source strict BE/FE gates, dependency/vendor/security and stock-matrix qualification, then B-before-A deployment and authenticated/anonymous browser/backend soak. Do not infer these from the focused147-case cohort.
- Treat SourcePhase snapshots and current receipt as separate evidence: every changed pre-existing file must already be admitted or be explicitly added with its before-source provenance. The recorder now rejects silent omissions; native-195-owner-admission-proof.json proves it fails before state writes.

## Native API/UI pass: native-api-ui-198

Checkpoint UTC: 2026-10-09T13:47:06.724Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (220 assessment, 160 qualification).

Implemented the remaining native DPoP key-shape comparison from the already-reviewed Forgejo patch. Stored ES256 keys now require canonical full-width P-256 coordinates/scalars, a valid scalar range, a matching derived public point and compatible signing purpose. Public proof headers use an explicit public-only projection. Added focused regression cases and the BE changelog entry; qualification and deployment are still pending.

- native-atproto-dpop-canonical-key-pair-boundary: Reject invalid or purpose-conflicting stored DPoP keys before HTTP delivery; validate P-256 coordinate widths and private/public consistency and project only public key fields into proof headers. 50 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 383 unique source findings are staged across 1038 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify only the new DPoP scope on the single stopped private QA at /var/tmp/unfathomably-native-qa-20261003-022, using current foundation native-195-pending-complete-owned.sha256 (2c9b57e79f1303ad1d7927de9944a5140995b83ff77d10bd5c8ef3f8e94fb26e). Transfer only changed source/test files, not a fresh source/dependency/database copy.
- Continue remaining source comparisons rather than replaying the 136 BE and 11 FE already-passed scoped cases. The global qualification gates and B-before-A deployment are not complete.

## Native API/UI pass: native-api-ui-199

Checkpoint UTC: 2026-10-09T14:02:06.201Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (220 assessment, 160 qualification).

The actual registered DPoP contract passed 50 of 50 cases after formatter-generated source normalization, with strict format preflight, warnings-as-errors compile, source pins before/after and independently verified PostgreSQL/process teardown. Reused one private QA and transferred only the 16600-byte two-file delta. Production is unchanged and full release qualification is not claimed.

- native-atproto-dpop-canonical-key-pair-boundary: Reject invalid or purpose-conflicting stored DPoP keys before HTTP delivery; validate P-256 coordinate widths and private/public consistency and project only public key fields into proof headers. 50 regression cases added. Scoped qualification passed: 50 tests; evidence: native-199-dpop-proof.json, native-199-dpop-tests.json, native-199-dpop-phases.json, native-199-dpop-complete-owned.sha256.

Canonical source and changelog hashes are recorded. 383 unique source findings are staged across 1038 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- The current single private QA foundation is now native-199-dpop-complete-owned.sha256, digest bf55e4f1a55d10cded1099de91cc12c90397de6518324d26b534aad6a23a9875. The private PostgreSQL is stopped and owned processes are zero. Do not use the superseded 195 manifest for the next staging preflight.
- Continue the remaining source comparisons. Do not replay the 50 new DPoP cases or the previous 136 BE/11 FE cases for bookkeeping; all have actual scoped pass evidence. Full release gates and B-before-A deployment remain outstanding.

## Native API/UI pass: native-api-ui-200

Checkpoint UTC: 2026-10-09T14:16:15.090Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (219 assessment, 161 qualification).

Implemented the native algorithm/key-family lesson from the already-reviewed Forgejo patch at shared Joken sign/verify hooks. Native mail-link JWTs retain configured-algorithm pinning, reject incompatible key families and recognizable public/asymmetric material used as HMAC secrets, and preserve valid symmetric/asymmetric algorithms. Added 33 focused cases and the BE changelog entry. Actual locked-library inspection confirmed missing signers already failed closed; no unsigned-token vulnerability is claimed.

- native-jwt-configured-algorithm-key-family-boundary: Enforce algorithm/key-family compatibility on every native mail-link sign/verify entry point through Joken hooks, reject recognizable public PEM/certificate/SSH material as HMAC secrets, and preserve valid configured algorithms. 33 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 384 unique source findings are staged across 1040 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify the new 33-case JWT scope on the existing stopped private QA, using current native-199-dpop-complete-owned.sha256 foundation bf55e4f1a55d10cded1099de91cc12c90397de6518324d26b534aad6a23a9875. Transfer only the JWT runtime/test delta and do not replay completed DPoP or previous cohort cases.
- Continue remaining source comparisons with reusable delta qualification rather than creating another full QA or repeating the completed scope reviews. Full release qualification and B-before-A production deployment remain pending.

## Native API/UI pass: native-api-ui-201

Checkpoint UTC: 2026-10-09T14:20:44.429Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (219 assessment, 161 qualification).

The native JWT policy passed all 33 actual registered cases, including genuine HMAC/RSA/PSS/EC/EdDSA round trips, configured-algorithm pinning, wrong-family rejection and preservation of unsubscribe claims. Strict format, warnings-as-errors compile, source identities and independent private teardown passed. Reused one private QA with only a 9674-byte two-file delta; production remains unchanged. A reusable small-delta launcher now replaces per-scope staging-controller duplication.

- native-jwt-configured-algorithm-key-family-boundary: Enforce algorithm/key-family compatibility on every native mail-link sign/verify entry point through Joken hooks, reject recognizable public PEM/certificate/SSH material as HMAC secrets, and preserve valid configured algorithms. 33 regression cases added. Scoped qualification passed: 33 tests; evidence: native-201-jwt-proof.json, native-201-jwt-tests.json, native-201-jwt-phases.json, native-201-jwt-complete-owned.sha256.

Canonical source and changelog hashes are recorded. 384 unique source findings are staged across 1040 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- The current single private QA foundation is /var/tmp/unfathomably-native-qa-20261003-022/native-native201-jwt-complete-owned.sha256, digest 9937045bdaf50da612ba142f30347eaf9b851c50dc01e34d8ccd07d4647a64da. Private PostgreSQL is stopped and owned processes are zero. Do not use superseded 195/199 manifests for the next staging preflight.
- Reuse qualify-native-delta.cjs and qualify-native-delta.sh with a new immutable JSON run config for subsequent lib/test cohorts; do not duplicate large launchers, create a fresh QA, or replay the 50 DPoP, 33 JWT, 136 previous BE and 11 previous FE cases merely to recover status. The launcher checks the actual source-bound registered inventory, formats only the delta and removes current-run remote payloads after success.
- Continue remaining source comparisons. There are 219 assessment rows and 161 qualification rows still open; these scoped passes do not establish full release qualification or production deployment.

## Native API/UI pass: native-api-ui-203

Checkpoint UTC: 2026-10-09T14:36:55.273Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (218 assessment, 162 qualification).

Completed the native WordPress consent/client comparison using current frozen app/controller owners and a first read of the actual consent templates. Found and repaired a false force-login branch that skipped the current-token/client check. Native consent templates have no client website anchor to sanitize; existing raw loopback callback matching already preserves non-port components. Added 11 real controller/SQL regressions and the BE changelog entry; qualification/deployment pending.

- native-oauth-false-force-login-client-authority: Route false force-login OAuth requests through the existing current-token/client authority check instead of unconditionally taking the existing authorization shortcut. 11 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 385 unique source findings are staged across 1041 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Qualify only the new 11-case consent scope using reusable qualify-native-delta.cjs on the existing stopped QA, with native-native201-jwt-complete-owned.sha256 foundation 9937045bdaf50da612ba142f30347eaf9b851c50dc01e34d8ccd07d4647a64da. Do not replay the completed crypto and prior mutation cohorts.
- Continue the remaining native source comparisons using the already-read primary patches and pinned source snapshots. Full release gates and B-before-A deployment are still incomplete.

## Native API/UI pass: native-api-ui-205

Checkpoint UTC: 2026-10-09T14:47:24.929Z. Original 1,250: 913 closed/consolidated, 337 retained. Entire ledger: 1412 rows, 1032 closed and 380 open (218 assessment, 162 qualification).

The actual consent/client-authority scope passed all 11 registered controller/SQL cases after correcting the test-only reserved @callback attribute. Strict format, warnings-as-errors compile, source identity and private database/process teardown passed. This continuation implemented and scope-tested three concrete native source repairs with 94 new passing cases; it did not replay earlier cohorts, create a new QA, change production or complete the overall audit.

- native-oauth-false-force-login-client-authority: Route false force-login OAuth requests through the existing current-token/client authority check instead of unconditionally taking the existing authorization shortcut. 11 regression cases added. Scoped qualification passed: 11 tests; evidence: native-205-consent-proof.json, native-205-consent-tests.json, native-205-consent-phases.json, native-205-consent-complete-owned.sha256.

Canonical source and changelog hashes are recorded. 385 unique source findings are staged across 1041 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- The current stopped private QA foundation is /var/tmp/unfathomably-native-qa-20261003-022/native-native205-consent-complete-owned.sha256, SHA256 bde16951487f7e0f19932f525c53adc0115a62c36552a796b7a77185d187b6db. Database is stopped, owned processes are zero and source pins are unchanged after tests. Do not use the superseded 195/199/201/204 manifests for another staging preflight.
- This continuation completed three source comparisons and actual focused tests: DPoP key shape/purpose/public projection 50, native mail JWT algorithm/key-family policy 33, and false force-login client/token authority 11. Do not replay those 94 cases or the earlier 136 BE/11 FE cohort merely for status. Full release qualification and B-before-A production deployment remain outstanding.
- Resume the remaining seven rows of native-197-security-selection.json rather than restarting primary patch review: handled fetch diagnostics, other-job secret diagnostics, inbox failure hooks, verification-loader diagnostic scopes, ConfigDB secret storage, admin diagnostic metrics scope, and portable-ID diagnostics. All primary patches were already read. Three crypto/consent rows have moved to release qualification; 218 source assessments and 162 qualification rows remain open overall.
- Reuse qualify-native-delta.cjs/sh with a new immutable JSON run config for the next changed lib/test cohort. Native205 required only the 29242-byte two-file delta and reused the same source/dependencies/build/database. The failed native204 evidence is preserved; native-204-consent-teardown.json independently confirms safe teardown, and no cases ran before its test-module compiler failure.
- Avoid reserved Elixir module attributes for data constants: @callback declares a typespec, so URL fixtures must use a name such as @callback_url. Older frozen source-phase JSON schemas vary; native-202-consent-owner-recovery.cjs demonstrates bounded current-SHA text recovery without rereading canonical owners or assuming every old snapshot has an Owners array.

## Native API/UI pass: native-api-ui-208

Checkpoint UTC: 2026-10-09T16:06:36.957Z. Original 1,250: 916 closed/consolidated, 334 retained. Entire ledger: 1412 rows, 1035 closed and 377 open (211 assessment, 166 qualification).

Completed seven already-primary-reviewed native comparisons: four concrete BE repairs, seventy source-bound passing regression cases and three narrowly inapplicable/already-covered peer boundaries. Reused sixty unaffected passing cases and reran only the corrected ten-case cache scope. No new full QA/source/dependency/database copy, FE runtime change or production deployment. Overall goal remains incomplete.

- native-remote-fetch-callback-failure-preservation: Fetcher cached_fetch_object_from_id previously retried the entire ingestion after any exception/throw/exit. The repair distinguishes cache infrastructure failure from captured Courier callback failure and re-raises the latter outside recovery, preserving its original stacktrace. Existing classified fetch diagnostics, negative caching and ordinary tuple outcomes remain intact. 10 regression cases added. Scoped qualification passed: 10 tests; evidence: native-208-combined-diagnostics-proof.json, native-207-diagnostics-storage-tests.json, native-207-diagnostics-storage-phases.json, native-208-cache-adapter-proof.json, native-208-cache-adapter-tests.json, native-208-cache-adapter-phases.json, native-208-cache-adapter-complete-owned.sha256.
- native-relayed-create-fetch-acknowledgement: The normal verified inbox and failed-signature inbox already check durable enqueue results and return 503 with Retry-After on insertion failure. ReceiverWorker preserves unknown error tuples. A distinct legacy relayed Create path ignored the origin fetch result; it now acknowledges only an ingested Object and returns explicit terminal or retryable failures, with safe origin/category diagnostics. 16 regression cases added. Scoped qualification passed: 16 tests; evidence: native-208-combined-diagnostics-proof.json, native-207-diagnostics-storage-tests.json, native-207-diagnostics-storage-phases.json, native-208-cache-adapter-proof.json, native-208-cache-adapter-tests.json, native-208-cache-adapter-phases.json, native-208-cache-adapter-complete-owned.sha256.
- native-configdb-authenticated-storage-and-ha-key-bootstrap: The actual ConfigDB BinaryValue field stored ETF in PostgreSQL bytea. Added purpose-separated Plug.Crypto authenticated envelopes, external canonical 32-byte keys, reader-first HA activation, a bounded previous-key ring and transactional row rewrites. The master key never comes from encrypted ConfigDB. Corrupt/unknown ciphertext fails closed, legacy rows remain compatible, and compressed ETF expansion is bounded before decoding. This is source-complete opt-in infrastructure, not a claim that live SQL values are already encrypted. 20 regression cases added. Scoped qualification passed: 20 tests; evidence: native-208-combined-diagnostics-proof.json, native-207-diagnostics-storage-tests.json, native-207-diagnostics-storage-phases.json, native-208-cache-adapter-proof.json, native-208-cache-adapter-tests.json, native-208-cache-adapter-phases.json, native-208-cache-adapter-complete-owned.sha256.
- native-admin-log-date-scope-and-stable-pagination: There is no native MCP dashboard/rate/latency interface to transplant. ModerationLog already uses one filtered base query for both count and paginated rows. Fixed its concrete bang-match on malformed ISO dates, reject reversed intervals before SQL, accept cleared controls, normalize offsets to UTC and stabilize equal-timestamp ordering with id. Admin API maps invalid scopes to 400 instead of 500. 24 regression cases added. Scoped qualification passed: 24 tests; evidence: native-208-combined-diagnostics-proof.json, native-207-diagnostics-storage-tests.json, native-207-diagnostics-storage-phases.json, native-208-cache-adapter-proof.json, native-208-cache-adapter-tests.json, native-208-cache-adapter-phases.json, native-208-cache-adapter-complete-owned.sha256.

Canonical source and changelog hashes are recorded. 389 unique source findings are staged across 1052 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current stopped private QA foundation: /var/tmp/unfathomably-native-qa-20261003-022/native-native208-cache-adapter-complete-owned.sha256; SHA256 a297da167381a27d08323e446cb910ae45a113b48785af71c07f0b9ec3167995. Database stopped, owned processes zero and source pins unchanged. Superseded 205/206/207 manifests must not be reused for staging.
- This cohort completed all seven remaining native-197 security comparisons, four BE repairs and seventy source-bound regression cases. The sixty unaffected cases were not rerun. Do not restart native-197 or repeat the earlier 94 and 136 BE/11 FE cohorts for status.
- Canonical BE runtime/tests contain the qualified formatter output; BE changelog and ConfigDB operator guide are updated. No FE runtime change was required. Production social-a/social-b remain at the earlier qualified uf-peer-media-20261002 identity; never claim the staged audit is deployed.
- Continue the next remaining source-comparison cohort from current routing, then consolidated full-tree strict/dependency/vendor/security/matrix qualification, B-before-A rollout and browser/backend soak. Never mark the overall goal complete merely because a cohort passed.
- ConfigDB encrypted storage is opt-in and has not been enabled on live nodes. Reader-first shared external-key activation and backup/key recovery must precede encrypted writes; ordinary source deployment does not encrypt existing production rows.
- Keep failed native206/native207 evidence. Native207 actual report is 68/70, not the original wrapper zero-case summary; only the ten-case cache-provider fixture changed before native208. The launcher now captures real failed-run case totals automatically.

## Native API/UI pass: native-api-ui-212

Checkpoint UTC: 2026-10-09T17:28:58.603Z. Original 1,250: 917 closed/consolidated, 333 retained. Entire ledger: 1412 rows, 1036 closed and 376 open (203 assessment, 173 qualification).

Finish the fourteen already-selected visibility comparisons without reopening earlier reviews: eight native comparisons completed (one already-present lesson closed, seven moved to release qualification), six broader comparisons explicitly remain partial. Six BE source repairs and ninety new cases are implemented. The first 60-case cohort passed. Shared renderer qualification initially passed 46/47; correcting only the missing controller render option in one timeline test then passed all 30 cases in that file. Exact source manifests prove that production source did not change; the 17 earlier admin/boost successes were not repeated. No new QA/source/dependency/database copy, FE runtime edit or production mutation was made. Full consolidated release qualification, HA deployment and browser/backend soak remain incomplete.

- native-cached-envelope-object-audience: Resolve stored Create/Announce targets without network fetching before authorization, so an unloaded public or self-authored envelope cannot grant another author's private object. Accepted, pending, explicit-recipient, local and pinned cases retain their intended audience semantics. 21 regression cases added. Scoped qualification passed: 21 tests; evidence: native-210-visibility-proof.json, native-210-visibility-tests.json, native-210-visibility-phases.json, native-210-visibility-complete-owned.sha256, native-213-runtime-invariance.json.
- native-context-root-before-hydration: Require visible stored roots on context, ancestor and descendant endpoints before remote/Nostr reply hydration; rejected roots return ordinary not-found results without side effects. 12 regression cases added. Scoped qualification passed: 12 tests; evidence: native-210-visibility-proof.json, native-210-visibility-tests.json, native-210-visibility-phases.json, native-210-visibility-complete-owned.sha256, native-213-runtime-invariance.json.
- native-boost-original-author-mute-parity: Exclude muted original authors from SQL boost timelines before pagination, matching the existing live-stream rule while preserving sharer mutes and deliberate with_muted requests. 11 regression cases added. Scoped qualification passed: 11 tests; evidence: native-211-shared-status-proof.json, native-211-shared-status-tests.json, native-211-shared-status-phases.json, native-211-shared-status-complete-owned.sha256, native-213-runtime-invariance.json.
- native-follow-collection-stable-owner: Compare private follower/following collection ownership by non-null user ID, not mutable full user structs; cached owner snapshots retain access without granting it to strangers. 10 regression cases added. Scoped qualification passed: 10 tests; evidence: native-210-visibility-proof.json, native-210-visibility-tests.json, native-210-visibility-phases.json, native-210-visibility-complete-owned.sha256, native-213-runtime-invariance.json.
- native-admin-unavailable-status-boundary: Preserve nil renders for missing/deleted statuses during admin account enrichment and return ordinary not-found responses. Keep intentional inspection of ordinary private posts explicit and available. 6 regression cases added. Scoped qualification passed: 6 tests; evidence: native-211-shared-status-proof.json, native-211-shared-status-tests.json, native-211-shared-status-phases.json, native-211-shared-status-complete-owned.sha256, native-213-runtime-invariance.json.
- native-shared-status-audience-and-author-boundary: Recheck cached object and envelope audiences before normal HTTP/socket status rendering and index preview work. Reject malformed authors without swallowing rendering errors, retain valid unresolved-actor placeholders, and use an explicit authorized moderation entry point instead of a propagated visibility-bypass flag. 30 regression cases added. Scoped qualification passed: 30 tests; evidence: native-213-shared-status-proof.json, native-213-shared-status-tests.json, native-213-shared-status-phases.json, native-213-shared-status-complete-owned.sha256, native-213-runtime-invariance.json.

Canonical source and changelog hashes are recorded. 395 unique source findings are staged across 1062 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current stopped private QA foundation: /var/tmp/unfathomably-native-qa-20261003-022/native-native213-shared-status-complete-owned.sha256; SHA256 ddcfaec95c0e5f541a44f856b4be332ae9244494a88c0fb6998b6666c19bc5f2. Database stopped, owned processes zero and source pins unchanged. Use this foundation rather than 208/209/210/211.
- Eight of the fourteen visibility comparisons are complete; six named mixed/inactive/profile/media/invalidation/orphan scopes remain open. Continue those scopes or the next remaining owners, not the fourteen primary patches already reviewed.
- Canonical BE holds the qualified 210/213 formatter output and updated changelog. No FE runtime change was needed for the native repost identity lesson. Production social-a/social-b have not received this staged cohort; do not claim deployment.
- Do not repeat the 60-case, initial 47-case or corrected 30-case cohorts for bookkeeping. Full-tree consolidated strict tests/lint, current dependency/vendor/security/matrix qualification, B-before-A HA rollout and browser/backend soak remain required for release.
- The native media privacy boundary, inactive-author all-surface policy and durable public metadata invalidation are not proved by ordinary status audience tests.

## Native API/UI pass: native-api-ui-224

Checkpoint UTC: 2026-10-09T19:10:08.553Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (199 assessment, 174 qualification).

Finish the previously unexecuted publication/admin/native-response batch rather than reopen primary patches. Four native runtime repairs are now implemented in five runtime files, with fifty distinct new regression cases passing across the changed publication/API, persisted-identity and admin-response scopes. Initial fixture failures are preserved; real null-status resolution and nil-ID relationship rendering defects discovered by those failures are repaired, not hidden. Three already-present or foreign-option comparisons are closed, the inactive-publication lesson moves to consolidated release qualification, and collection object/envelope authority remains explicitly open. The single existing QA/source/deps/build/database was reused; no production changes or full copies were made.

- native-publication-author-activation-boundary: Recheck current stored author activation for both Create/Announce authors across the shared publication renderer; preserve stable-ID owner and configured local moderation inspection, catalogue metadata and cleanup activities. 29 regression cases added. Scoped qualification passed: 29 tests; evidence: native-219-resolver-contract-proof.json, native-219-resolver-contract-tests.json, native-224-scope-invariance.json.
- native-admin-status-edit-response-contract: Normalize only declared atom/string status edit keys, retain explicit false values and return an intentionally authorized moderation status instead of null after editing another author private post; pass the actual admin through show/index. 7 regression cases added. Scoped qualification passed: 7 tests; evidence: native-223-admin-response-proof.json, native-223-admin-response-tests.json, native-224-scope-invariance.json.
- native-unavailable-status-api-response-contract: Return ordinary not-found responses instead of serializing unavailable/deleted/inactive statuses as null in native create/update and the separate resolver branch; preserve resolver status/resource response shapes. 6 regression cases added. Scoped qualification passed: 6 tests; evidence: native-219-resolver-contract-proof.json, native-219-resolver-contract-tests.json, native-224-scope-invariance.json.
- native-hydrating-identity-relationship-boundary: Keep valid temporary actor identities with no persisted row ID out of SQL and preloaded relationship lookups, preventing an authenticated status-rendering crash without discarding its content or bypassing thread-muted state. 8 regression cases added. Scoped qualification passed: 8 tests; evidence: native-218-identity-guard-proof.json, native-218-identity-guard-tests.json, native-224-scope-invariance.json.

Canonical source and changelog hashes are recorded. 399 unique source findings are staged across 1065 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current stopped private QA foundation: /var/tmp/unfathomably-native-qa-20261003-022/native-native223-admin-response-complete-owned.sha256; SHA256 00dc02bf350ca496ba748448f25fb8a74941121125d8883d85008b40b291096d. PostgreSQL stopped, owned processes zero. Superseded 213/216/218/219 foundations must not be used for the next staging preflight.
- Fifty distinct cases now pass for this batch: 35 publication/native API, 8 persisted identity, 7 admin response. Identity source invariance is recorded. Do not repeat these cohorts for bookkeeping; use native-224-current-owners.json for the changed canonical bodies.
- Eleven of the fourteen earlier visibility comparisons are complete. Mixed relay/chat/socket scopes, public-by-possession media privacy and durable HA metadata invalidation remain open. The additional native collection object/envelope authority and deactivation bridge-credential scopes also remain open.
- Canonical BE and its changelog include four new runtime repairs. No FE runtime edit was necessary for the already-correct original-status interaction representation; canonical FE remains unchanged. Live social-a/social-b remain at uf-peer-media-20261002, not the staged audit source.
- Complete the remaining native assessment scopes, then consolidate strict BE/FE tests, lint, current dependency/vendor/security and matrix qualification once before B-to-A HA rollout and the requested browser/backend soaks. Do not mark the overall goal complete before those obligations finish.

## Native API/UI pass: native-api-ui-233

Checkpoint UTC: 2026-10-09T19:56:44.008Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (197 assessment, 176 qualification).

Implement the unfinished native collection authority and scheduled-publication findings instead of reopening primary patches. Three runtime files now contain an early stable-ID object/envelope ownership check and an atomic, current-owner, current-timer scheduled publisher with rollback, bounded retries, immutable rescheduling generations and self-excluding quotas. Thirty-six distinct new cases pass, plus eight existing scheduling checks. The native edit harness namespace error and the failed superseded-foundation preflight remain disclosed in their receipts; five passed workspace cases were not repeated. The same private source/dependencies/build/database was reused, with no full copies, production content or deployments. Whole-matrix assessment, consolidated qualification, HA deployment and browser/backend soaks remain outstanding.

- native-object-envelope-stable-edit-authority: Require the Create envelope and stored object author to resolve to the same persisted editor ID before building a native edit. Retain confirmed actor aliases without admitting missing, malformed, unresolved or copied actor identities. Five additional existing workspace ownership/publicity controls are proven without claiming a new workspace runtime defect. 15 regression cases added. Scoped qualification passed: 15 tests; evidence: native-226-update-authority-tests.json, native-229-update-authority-proof.json, native-229-update-authority-tests.json.
- native-scheduled-publication-claim-owner-generation: Serialize scheduled publication on the saved draft and current active local owner. Recheck the immutable timer generation and actual due time, return ordinary retriable errors and roll back partial posts, deletion failures and live effects. Rescheduling reads the current locked draft, replaces only pending timers, preserves executing generations for safe cancellation and does not count the same draft against its own quotas. 21 regression cases added. Scoped qualification passed: 29 tests; evidence: native-232-scheduled-publication-proof.json, native-232-scheduled-publication-tests.json.

Canonical source and changelog hashes are recorded. 401 unique source findings are staged across 1070 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current stopped private QA foundation: /var/tmp/unfathomably-native-qa-20261003-022/native-native232-scheduled-publication-complete-owned.sha256; SHA256 e5038f34fcb0accbd32e592fb5dc697cfea2f2b7f5da91ac16f64c72722a80e0. Database stopped, owned processes zero, source pins unchanged. A failed test run may still leave a newer source manifest: use its actual source-bound receipt rather than a superseded last-passing foundation.
- Thirty-six distinct new cases pass in this continuation: ten native edit authority, five existing workspace ownership/publicity controls and twenty-one scheduled publication cases. Eight existing scheduling cases also pass. Preserve the failed native226 and native228 receipts, and do not repeat the passed cohorts for bookkeeping.
- Collection publication authorship and scheduled lifecycle comparisons now await consolidated release qualification. Mixed relay/chat/socket scopes, public-by-possession media privacy, durable HA public metadata invalidation and deactivation bridge-credential comparison remain open. The status-transition and moderation-expiry comparisons have not been disposed by this scheduler repair.
- Canonical BE and CHANGELOG.md contain the completed three-runtime-file batch. No FE runtime repair was required for these backend contracts, so canonical FE is preserved. Live social-a/social-b still run uf-peer-media-20261002 v3.8.0, not this staged audit source.
- Continue the remaining native assessments without reopening already-reviewed primary patches, then run consolidated strict BE/FE tests/lint/build, latest compatible and vendored dependency/security checks, real matrix qualification, B-before-A HA rollout and every accessible auth/anon page's requested browser/backend soak. Do not mark the overall goal complete before those obligations finish. No production test posts, follows, reactions, DMs, accounts, tokens, full clones or accumulating backups.

## Native API/UI pass: native-api-ui-242

Checkpoint UTC: 2026-10-09T20:36:02.555Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (196 assessment, 177 qualification).

Complete the local ActivityPub Update write-authorization repair rather than treating the legacy object read helper as edit permission. One runtime file now checks the current active local persisted author, stable alias identities, stored and supplied ownership, Tombstones, legitimate Note/Question poll transitions and unchanged protected destination shape. Thirty-two distinct new contract tests pass, including real C2S controller denials; failed harness receipts are retained. The existing private source/dependency/build/database was reused with no full copies or production changes. Only the covered protected-transition comparison advances to release qualification; the broader shared-actor Add/Remove/Delete/Undo comparison remains open.

- native-local-update-write-owner-and-destination-shape: Separate legacy object read access from local mutation authority. Require a current active local persisted author for generic Update, reject unknown or transferred authors and Tombstone resurrection, preserve confirmed aliases and partial edits, permit Note/Question poll transitions, and require explicit audience, library and native family/kind fields to retain their stored identities. Remote Update validation and legacy reads remain unchanged. 32 regression cases added. Scoped qualification passed: 32 tests; evidence: native-241-local-update-proof.json, native-241-local-update-tests.json.

Canonical source and changelog hashes are recorded. 402 unique source findings are staged across 1071 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current stopped private QA foundation: /var/tmp/unfathomably-native-qa-20261003-022/native-native241-local-update-complete-owned.sha256; SHA256 32b1a4f9d9db921b1ff29fb8105a34ab161a95cc398c6941101b9e1d068e1351. All seven phases pass, 32 of 32 cases pass, database stopped, owned processes zero, source unchanged. Do not replay this cohort or a superseded foundation for bookkeeping.
- Frozen credential owners in native-234-authority-lifecycle-owners.json, native-235-credential-owner-context.json and native-238-link-and-bearer-context.json show the remaining deactivation comparison: local bearer SQL already joins current active users; ATProto linking/session/refresh and in-flight OAuth callbacks need current-owner checks, and bridge publication must distinguish new work from authorized deletion/unfollow cleanup. Do not delete encrypted keys needed for cleanup or claim that a superficial callback entry check makes concurrent revocation atomic.
- The WordPress shared-actor C2S comparison remains open because this cohort covers Update and personal-outbox identity, not its complete Add/Remove/Delete/Undo action set. Root/destination moves, status transitions, moderation expiry, relay/chat/socket scopes, media privacy and durable HA metadata invalidation remain open.
- Canonical BE and CHANGELOG.md contain this one-runtime-file repair. No FE runtime change was required, so canonical FE is preserved. Live social-a/social-b still run the previously qualified uf-peer-media-20261002 v3.8.0, not the staged audit source.
- Whole-matrix native assessments, consolidated strict BE/FE tests/lint/build, compatible and vendored dependency/security checks, real matrix qualification, B-before-A HA rollout and the requested authenticated/anonymous browser plus backend soaks remain outstanding. Overall goal remains active. No production test posts, follows, reactions, DMs, accounts, tokens, full clones or accumulating backups.

## Native API/UI pass: native-api-ui-257

Checkpoint UTC: 2026-10-09T21:11:21.306Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (196 assessment, 177 qualification).

Implement the remaining AT Protocol account-authority defects in four runtime files. OAuth callback state now rotates to a revocable private completion ticket, linking commits under current SQL owner authority, sign-out revokes in-flight callbacks, and current owner/session/repository identity gates prevent stale publication or replacement-DID retries. Owned Delete/Undo cleanup remains possible for inactive local owners without destroying provider credentials. Forty-one distinct new cases, twenty-nine existing OAuth cases and five existing PDS linking cases pass on identical runtime inputs. Harness import and Activity-column omissions were corrected; five PDS-only actors use unique fixture URIs. Failed receipts remain retained and passed OAuth/authority cohorts were not rerun for bookkeeping. Broader protocol, release, matrix, deployment and browser qualification remain open.

- native-atproto-oauth-inflight-revocation-commit-authority: Use current active local SQL authority before starting and committing account links. Rotate callback state into a server-only completion ticket retained through code exchange; serialize final consumption and link installation with sign-out under the owner row lock. Revocation, reactivation, superseding authorization, expiry, managed-identity replacement and uniqueness failures cannot silently install stale credentials. No database migration or provider-secret destruction is required. 22 regression cases added. Scoped qualification passed: 75 tests; evidence: native-257-atproto-cohort-proof.json, native-247-atproto-authority-tests.json, native-251-atproto-authority-tests.json, native-255-atproto-authority-proof.json, native-255-atproto-authority-tests.json.
- native-atproto-current-session-owner-and-retry-identity: Check current persisted local owner authority before using provider credentials. A failed accepted request cannot refresh after deactivation, and reconnecting the same link row to a different DID cannot replay an old operation under the replacement identity. Keep an explicit cleanup-only session path for authorized owned removals and preserve the existing global-sign-out return contract. 10 regression cases added. Scoped qualification passed: 75 tests; evidence: native-257-atproto-cohort-proof.json, native-247-atproto-authority-tests.json, native-251-atproto-authority-tests.json, native-255-atproto-authority-proof.json, native-255-atproto-authority-tests.json.
- native-atproto-publication-current-owner-owned-record-cleanup: Queued AT Protocol publication reloads the current owner and skips ordinary work for inactive users, while authorized Delete/Undo paths can still remove previously exported owned records. Updates and removals require the mapping author DID to match the linked repository; denials preserve local mappings as well as remote records. 9 regression cases added. Scoped qualification passed: 75 tests; evidence: native-257-atproto-cohort-proof.json, native-247-atproto-authority-tests.json, native-251-atproto-authority-tests.json, native-255-atproto-authority-proof.json, native-255-atproto-authority-tests.json.

Canonical source and changelog hashes are recorded. 405 unique source findings are staged across 1075 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current stopped private QA foundation: /var/tmp/unfathomably-native-qa-20261003-022/native-native255-atproto-authority-complete-owned.sha256; SHA256 a4ef0683f05492fa3952e9e15e15ee48fb799d6643434b1db1a04a2145709f1d. All phases pass, five final linking cases pass, source unchanged, database stopped and owned processes zero. The combined receipt proves seventy-five distinct passing cases with unchanged runtime inputs; do not rerun the earlier forty-one authority or twenty-nine OAuth cases for bookkeeping.
- Continue the cross-protocol deactivation comparison from frozen native-234-authority-lifecycle-owners.json, native-235-credential-owner-context.json, native-249-nostr-policy-owners.json and native-253-protocol-publish-owners.json. Nostr deliberately supports remote ActivityPub projection reconciliation, so do not impose a blind local-only guard. Ordinary publishing and profile/private messages need current SQL activation checks; inactive Delete/Undo/unfollow cleanup must retain derived keys and existing identities without advertising fresh metadata. NIP-29 leave kind 9022 and group/contact list removals require explicit cleanup provenance. publish_contacts currently discards publication errors; do not preserve false-success delivery reporting.
- Nostr private_messages.publish_chat_message and publish_relay_list lack current SQL sender activation checks. Nostr keys are deterministic stateless derivations, not encrypted per-user key rows. Diaspora publication needs current local SQL authority and owned retraction/contact cleanup. The broader deactivation peer row remains assessment-open until these paths are addressed and qualified.
- Canonical BE, its changelog and the scoped tests contain this four-runtime-file batch. FE runtime was not changed. Live social-a/social-b remain at the previously qualified uf-peer-media-20261002 v3.8.0; no deployment or production content mutation occurred.
- All remaining assessments, consolidated strict BE/FE tests/lint/build, dependency/vendor/security checks, actual matrix qualification, B-before-A HA deployment and requested browser/backend soaks remain outstanding. Keep the overall goal active and do not confuse this scoped evidence with release readiness. Reuse the single private QA, avoid full copies and accumulating backups, and never create production test content.

## Native API/UI pass: native-api-ui-265

Checkpoint UTC: 2026-10-09T21:48:17.294Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (195 assessment, 178 qualification).

Completed the remaining Nostr/diaspora account-deactivation publication comparison in four runtime files. Reload SQL account authority before new Nostr events, profiles, identities, private messages and diaspora exports. Retain explicit inactive Delete/Undo/contact/group-leave cleanup without new Nostr metadata or identity creation. Propagate contact/group queue errors instead of false success, while preserving active remote ActivityPub projection. Thirty-six new regressions pass, including positive active-account, encrypted gift-wrap and withdrawal controls. Corrected staging escaping/anchor errors and four fixture defects; neither runtime assertions nor database constraints were disabled. Canonical BE and changelog updated; FE unchanged. Release-wide qualification and HA deployment remain required.

- native-nostr-current-actor-explicit-cleanup: New public/profile/private Nostr publication and identity creation require current active SQL authority. Explicit deletion and contact/group removal retain existing identities and keys without fresh metadata. Cached local/active flags cannot authorize private messages; active remote ActivityPub projection remains supported. 25 regression cases added. Scoped qualification passed: 36 tests; evidence: native-264-protocol-actor-proof.json, native-264-protocol-actor-tests.json, native-264-protocol-actor-source-phase.json.
- native-nostr-contact-publication-result-propagation: Return durable relay enqueue failures to the owning worker; invalidate subscriptions only after successful contact publication and preserve group-list failures after NIP-29 leave events. 1 regression cases added. Scoped qualification passed: 36 tests; evidence: native-264-protocol-actor-proof.json, native-264-protocol-actor-tests.json, native-264-protocol-actor-source-phase.json.
- native-diaspora-current-actor-cleanup-boundary: Queued diaspora publication reloads the persisted local owner and refuses ordinary work for inactive owners. Inactive owned post deletion and contact withdrawal retain existing keys. Deleted owners and forged cached local flags cannot export or withdraw using stale worker structs. This does not prove arbitrary retraction/root delegation authorization. 10 regression cases added. Scoped qualification passed: 36 tests; evidence: native-264-protocol-actor-proof.json, native-264-protocol-actor-tests.json, native-264-protocol-actor-source-phase.json.

Canonical source and changelog hashes are recorded. 408 unique source findings are staged across 1077 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current stopped private QA foundation: /var/tmp/unfathomably-native-qa-20261003-022/native-native264-protocol-actor-complete-owned.sha256; SHA256 ced6419bf2497fc229314f8611c6e139a296f76abe140ccfda0923c3b175b94d. All seven phases pass, 36 lifecycle cases pass, source unchanged, database stopped and owned processes zero. Reuse this foundation and preserve earlier receipts; do not replay completed cohorts merely to recover bookkeeping.
- Nostr/diaspora lifecycle implementation is finished and scoped-qualified in canonical BE. FE runtime is unchanged. The diaspora envelope transport was mocked while SQL persistence and Nostr signing/gift-wrap paths were real; this is not full wire/matrix proof or arbitrary retraction-authority proof.
- Proceed to the next exact remaining native comparison without reopening disposed commits. Accumulated changes still require a consolidated strict BE/FE unit/lint/build, dependency/vendor/security and matrix gate, then a B-before-A HA checkpoint rollout and requested browser/backend soaks. Production remains on the earlier qualified artifact.

## Native API/UI pass: native-api-ui-272

Checkpoint UTC: 2026-10-09T22:22:46.808Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (193 assessment, 180 qualification).

Implemented two related native root/C2S authorization comparisons in three runtime files. Sharing the local hostname no longer authorizes editing another account's featured collection or locking a foreign root. Reload the persisted actor before checking explicit local group roles and moderator privileges, and authorize the stored root rather than a child or request audience. Local denied collection/Lock operations now have a typed rejection which rolls back the already-persisted activity before federation or post-commit effects; the C2S controller returns 403 instead of false 201 success. C2S Delete reuses the existing central object/group moderation policy, and Undo authorizes the original saved activity without requiring renewed target visibility. Thirty new real-SQL/controller/pipeline cases pass, including owner/moderator positives, denied-write activity/job counts, revoked/banned roles, root-versus-reply controls and unchanged remote compatibility controls. Canonical BE/changelog updated; FE unchanged. Full release gates and deployment remain pending.

- native-local-root-collection-and-c2s-mutation-authority: Separate explicit local object/collection authority from legacy remote-origin compatibility. Current persisted account privileges and active SQL group roles govern local moderation. Permission denial rolls back the local C2S envelope and jobs instead of committing a nominally successful ignored action. Central delete capabilities remain authoritative and users can withdraw their own saved activities without acquiring permission over someone else's root. 30 regression cases added. Scoped qualification passed: 30 tests; evidence: native-271-local-root-proof.json, native-271-local-root-tests.json, native-271-local-root-source-phase.json, native-268-root-side-effect-owners.json, native-267-c2s-authority-owners.json, native-270-source-phase.json.

Canonical source and changelog hashes are recorded. 409 unique source findings are staged across 1078 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current stopped private QA foundation: /var/tmp/unfathomably-native-qa-20261003-022/native-native271-local-root-complete-owned.sha256; SHA256 61a5302a09e2c32bacabdb6735b3cfd6ab2f88d38bec06fd86f84100bc739082. All seven phases pass, 30 root/C2S cases pass, source unchanged, database stopped and owned processes zero. This supersedes the native264 transport foundation, not its passing evidence.
- This continuation completed seven runtime-file repairs and sixty-six new passing regression cases across lifecycle and local root/C2S authority. Canonical BE and changelog are updated, FE runtime unchanged, and production has not been changed. Do not re-open disposed peer patches or rerun completed focused cohorts merely for bookkeeping.
- The remote-only same-origin compatibility policy was deliberately retained and tested as unchanged, not declared proven secure for every peer or protocol mirror. Topic/destination moves, committed status/expiry transitions, relay/chat/socket and durable HA invalidation comparisons remain separate open work.
- A consolidated checkpoint must still qualify canonical BE/FE, strict full tests/lint/build, dependency/vendor/security and matrix inputs before B-before-A HA deployment and the requested browser/backend soaks. Overall goal stays active and partial scoped proof must not be called whole-release completion.

## Native API/UI pass: native-api-ui-291

Checkpoint UTC: 2026-10-09T23:16:45.248Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (193 assessment, 180 qualification).

Completed sixteen guarded qualification/MFA/strict-style source repairs and regenerated the two English catalogue artifacts. Added two ownership/cleanup regressions. Infrastructure tests and FE strict lint/styles/catalogue checks pass. Full BE compile passes; full BE format/Credo, FE types and BE dependency lock/freshness remain failed. Backend cohort one has 482 passing and 11 failing cases; eighteen cohorts remain unexecuted. No production deployment or full release qualification is claimed.

- native-qualification-cleanup-preserves-failure-and-lease-ownership: Preserve the primary exception when cleanup also fails, refuse deletion of another owner's qualification lease, and invalidate release readiness on lost lease or failed cleanup. Keep mirrored BE/FE qualification tools and inventories aligned. Preserve route validation and use an explicit monotonic Node clock without disabling lint rules. 2 regression cases added. Scoped qualification passed: 2 tests; evidence: native-281-infrastructure/latest.json, native-282-fe-strict.log, native-285-frontend-result.json, native-283-backend-command.log, native-284-dependency-retry.log.

Canonical source and changelog hashes are recorded. 410 unique source findings are staged across 1080 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current stopped private QA foundation: /var/tmp/unfathomably-native-qa-20261003-022/native-native283-backend-checkpoint-complete-owned.sha256; SHA256 969ab03adead8cc7f20e16eb77a00395f6dfd7f2cf5af75c54d86ea77b99b62c. Source unchanged, private database stopped and owned processes zero. Full compile passes; failed format/Credo and first unit cohort must be repaired. This supersedes native271 transport ownership, not its passing regression evidence.
- Full release remains unqualified and undeployed. FE types expose a first-render sidebar TDZ, unsafe unmeasured carousel geometry, DOM report typing and stale fixture types. Backend dependencies pass hex audit and unused checks but fail lock/freshness. Inspect the eleven failed first-cohort cases, then run the eighteen unexecuted cohorts. Preserve passed infrastructure, lint/style and catalogue evidence rather than replaying it for bookkeeping.

## Native API/UI pass: native-api-ui-316

Checkpoint UTC: 2026-10-10T00:06:59.964Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (193 assessment, 180 qualification).

Applied nine FE runtime owners, bounded CLI input repair, guarded private fixture reset, strict naming/style repairs, typed real-reducer fixtures and four supported BE dependency updates. No additional primary patches screened. Full release gates are running; nothing deployed.

- native-fe-first-render-account-and-finite-carousel: Initialize sidebar account before world navigation; keep carousel geometry finite before measurement, on narrow screens and after collection/viewport changes. Browser qualification remains pending. 12 regression cases added. Scoped qualification passed: 12 tests; evidence: native-297-cohort-tests.log.
- native-fe-optional-status-extension-and-media-contract: Normalize absent/malformed optional extension maps before consumer mutation, preserve valid native metadata and use narrow embedded media-policy contracts instead of incompatible recursive schema assertions. 6 regression cases added. Scoped qualification passed: 6 tests; evidence: native-307-repaired-tests.log.
- native-fe-stable-expiring-case-insensitive-filters: Keep keyword matching case-insensitive and filter selector inputs stable across identical immutable lists, while respecting real expiry, backward clocks, edits and malformed expiry values; retain diagnostics. 10 regression cases added. Scoped qualification passed: 10 tests; evidence: native-307-repaired-tests.log.
- native-fe-dom-ref-and-real-store-test-contracts: Use sanitized DOM fragments and explicit ref initialization; replace invalid status/dispatch fixtures with real reducers and complete root state while preserving request-owner identity assertions and authorless hydration cases. 1 regression cases added. Scoped qualification passed: 1 tests; evidence: native-297-cohort-tests.log, native-312-report-tests.log.
- native-cli-bounded-byte-io-prompt-compatibility: A pure current-toolchain probe proved IO.binread crashes StringIO on its empty-atom prompt. Send a real byte-oriented chardata request, retain allocation and encoding guards, and test CRLF, UTF-8, EOF and rejection boundaries. 6 regression cases added. Scoped qualification passed: 6 tests; evidence: native-308-stdin-probe.exs, native-310-backend-stage.sh.
- native-private-unit-fixture-baseline-identity-guard: Reset only the marked private unit database before application startup, verifying namespace, direct loopback endpoint, actual data directory and writable role; bound tables and SQL timeouts, exclude migrations/extensions, never CASCADE or reset HA data. 6 regression cases added. Scoped qualification remains pending.
- native-release-format-naming-and-supported-transport-locks: Repair alias order, source formatting, pure qualification namespaces and narrow ActivityPub/PeerTube naming rules with regressions. Resolve supported h2/hackney/quic/webtransport updates and coalesce compatible PostCSS types without disabling checks. 3 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 417 unique source findings are staged across 1102 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current private QA source foundation: /var/tmp/unfathomably-native-qa-20261003-022/native-native311-complete-owned.sha256; SHA256 e10e01851c0c77cf8bacaacab9282eaa0f3b631860f338a83c50982832774118. Strict compile/gates and nineteen unit cohorts are running on social-b. Do not concurrently mutate its source or start another QA.
- Release remains undeployed. FE full types, strict ESLint, styles and repaired report ownership pass; full FE unit/dependency/build gates are running in native312. BE lock updates and formatting are promoted to canonical. Preserve earlier passing infrastructure/native regression evidence; repair newly failing cases without weakening assertions, then deploy B before A and run the required browser/backend audit.

## Native API/UI pass: native-api-ui-322

Checkpoint UTC: 2026-10-10T00:27:35.480Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (193 assessment, 180 qualification).

Worlds navigation harness now passes all nine existing cases with real query context, deterministic observer cleanup and exact viewer/filter stream arguments. Full backend forced warning-as-error compile passed; incremental compile and full format pass after a non-idempotent formatting boundary recovery. Strict Credo and whole FE threaded tests remain running.

- native-worlds-navigation-query-and-viewer-stream-harness: Use real query provider context, destroy route observers before cancelling/clearing their owned queries, and assert exact viewer-qualified namespace plus filter parameters. Preserve URL/back navigation, group handoff, feed disable and refresh assertions. 0 regression cases added. Scoped qualification passed: 9 tests; evidence: native-321-worlds-tests.log, native-321-frontend-result.json.

Canonical source and changelog hashes are recorded. 418 unique source findings are staged across 1103 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Current private QA source foundation: /var/tmp/unfathomably-native-qa-20261003-022/native-native320-complete-owned.sha256; SHA256 6dbfe81d46f6d6ad64b181019de3c383d76dd19c6539525cf1cbc7f87d0c4afe. Strict compile and format pass; Credo and remaining gates/cohorts are running. Reuse this one QA and its compiled dependencies, never concurrently mutate owned source.
- The full FE fork-based run was stopped after observed failures and prolonged lack of results; native317 records the failed/incomplete evidence. Native321 uses two threaded workers with owned process-tree timeout cleanup and verbose results; full typecheck passes and the whole suite is making progress. Whole-suite success, security audit, build, deployment and browser/backend soak are still required.

## Native API/UI pass: native-api-ui-340

Checkpoint UTC: 2026-10-10T01:07:43.736Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (193 assessment, 180 qualification).

Implemented and focused-tested three shared FE lifecycle owners, repaired the admin configuration fixture without weakening identity assertions, and preserved registered backend metadata while fixing strict warning diagnostics. No primary commit screening or row closures were claimed. Complete FE qualification is running; final-lock BE unit cohorts, release qualification, deployment and browser soak remain pending.

- native340-loading-session-lifetime: Keep overlapping promise bookkeeping inside the mounted loading session, preserve original results/rejections, and invalidate StrictMode probe work. 4 regression cases added. Scoped qualification passed: 4 tests; evidence: native-334-focused-tests.log, native-334-frontend-result.json.
- native340-entity-request-lifetime: Prevent stale responses, late JSON and failures from importing or updating abandoned entity/lookups; refetch changed IDs and settle cached/disabled requests. 11 regression cases added. Scoped qualification passed: 11 tests; evidence: native-334-focused-tests.log, native-334-frontend-result.json.
- native340-logger-events-registration: Register bounded Nostr metadata event counts with console and syslog, and preserve structured request metadata assertions and symlink safety checks while eliminating real warning diagnostics. 1 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 421 unique source findings are staged across 1108 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Complete native334 full FE unit/dependency/build qualification.
- Complete native339 final-lock backend unit cohorts and retain the full Credo design/refactoring report as unresolved advisory debt.
- Promote the checked compatible lock, qualify and deploy identical artifacts to social-b then social-a, and run read-only browser/backend checks.

## Native API/UI pass: native-api-ui-354

Checkpoint UTC: 2026-10-10T01:34:59.438Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (193 assessment, 180 qualification).

Complete FE native334 unit qualification passed 2822 tests before the security refresh. Resolved newly disclosed selector/source-map advisories, applied a persistent fingerprinted braces recursion/parent-chain patch with 20 passing regressions, and qualified ESLint 10 using its supported legacy-rule adapter with zero source warnings. Promoted 16 compatible Hex upgrades after checked lock, advisory, freshness and compile gates. Fixed the diagnosed private fixture dependency startup. Current final-dependency unit/build and backend cohorts are running; no deployment, browser soak or primary row closures are claimed.

- native354-fe-disclosed-dependency-dos: Resolve selector/source-map CPU exhaustion through fixed packages and reject braces recursion/parent-cycle exhaustion through a reviewed persistent security patch. Check exact installed bytes before classifying its still-visible raw registry advisory; unrelated findings remain fatal. 20 regression cases added. Scoped qualification passed: 20 tests; evidence: native-352-patch-regressions.log, native-352-raw-dependency-audit.log, native-352-verified-dependency-audit.log.
- native354-supported-eslint10: Replace the unsupported lint release and adapt maintained legacy plugins through the official context compatibility layer while preserving the entire rule set. Source lint and style checks pass with zero warnings; legacy peer-range notices remain documented. 0 regression cases added. Scoped qualification remains pending.
- native354-compatible-hex-refresh: Resolve 16 compatible registry upgrades and remove obsolete Hex locks for existing reviewed Gun/cowlib path overrides. Native downloads precede isolated application compilation; no vendored security work is replaced. 0 regression cases added. Scoped qualification remains pending.
- native354-private-reset-otp-startup: Start Postgrex dependencies before the private connection used by pre-application fixture reset; retain every private namespace, endpoint, server identity, table bound and non-CASCADE guard. 0 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 425 unique source findings are staged across 1113 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Finish native352 final-dependency FE unit/build gates and native350 backend cohorts.
- Run peer/wire and read-only browser qualification for applicable staged repairs, then deploy identical qualified BE/FE artifacts to B before A.
- Retain all full Credo design/refactoring debt and documented ESLint plugin peer-range notices; neither is represented as warning-free full-tree proof.

## Native API/UI pass: native-api-ui-375

Checkpoint UTC: 2026-10-10T02:36:22.799Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (193 assessment, 180 qualification).

Final FE qualification passed all 2822 tests, strict lint, types, security regressions and production build. BE cohorts 1-3 passed 1450 tests. Corrected private PostgreSQL identity normalization, obsolete DNS mocks, the private real-WebSocket listener and Nostr socket lifecycle setup. Remaining BE cohorts are running. Six older live test versions were fully reviewed without replacing unknown runtime work. No new primary rows are closed and no deployment is claimed.

- native354-private-reset-otp-startup: Keep Postgrex startup and all private database guards; normalize the server identity with PostgreSQL host() so an inet netmask does not reject the owned loopback connection. 0 regression cases added. Scoped qualification remains pending.
- native375-private-wire-lifecycle: Exercise DNS-family policy with owned A/AAAA wire responses, start a namespace-only loopback endpoint for selected real WebSocket tests, and initialize Nostr subscriptions with a test-owned socket registry and real connection lifecycle. No assertions or tests are disabled. 0 regression cases added. Scoped qualification remains pending.

Canonical source and changelog hashes are recorded. 426 unique source findings are staged across 1117 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Finish BE cohorts 4-19; retain passing cohorts 1-3 and final FE proof without redundant reruns.
- Perform required peer/wire and read-only browser qualification, then roll the same BE/FE release to B before A.
- The overall commit audit remains active; qualification progress is not additional primary commit review.

## Native API/UI pass: native-api-ui-383

Checkpoint UTC: 2026-10-10T03:14:47.299Z. Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (193 assessment, 180 qualification).

FE remains qualified with 2822 passing tests and its single immutable artifact. Five BE cohorts have passed 2471 tests. Cohort five now passes all 580 cases with no skips, including new real-wire canonical redirect, impersonation rejection and independently verified request signatures. Corrected old fetch mocks to respect worker-owned budgets and middleware lists, rejected missing Nostr advertisement identities, and replaced an empty skipped password test with real assertions. Remaining cohorts are running; no deployment or additional primary audit closure is claimed.

- native375-private-wire-lifecycle: Retain owned DNS responses and real private streaming lifecycle. Fetch fixtures now model the actual worker-owned redirect budget and complete signing middleware chain. Independent local HTTP-wire tests verify canonical redirects, reject old-origin impersonation and cryptographically bind signed custom-port queries, including an empty query. 3 regression cases added. Scoped qualification passed: 580 tests; evidence: native-366-backend-results-bounded.log, native-373-backend-controller.log, native-381-backend-controller.log.
- native383-nostr-advertisement-missing-identity: Do not pass an absent actor ID into an Ecto equality query or advertise private-message relay metadata without a stored local identity. Positive metadata coverage now uses a persisted active actor. 1 regression cases added. Scoped qualification passed: 2 tests; evidence: native-381-backend-controller.log.
- native383-password-placeholder-regression: Replace an empty explicitly skipped password test with generated-hash verification and wrong-password rejection using the maintained local implementation, retaining historical fixture compatibility tests. 0 regression cases added. Scoped qualification passed: 3 tests; evidence: native-381-backend-controller.log.

Canonical source and changelog hashes are recorded. 428 unique source findings are staged across 1121 guarded files. Consolidated release qualification, deployment and browser soak remain incomplete; scoped evidence above is not a full release claim.

Retained followups:
- Finish cohorts 6-19; if another assertion cohort fails, use native-384-qualify-backend.sh to collect remaining independent failures while retaining fatal safety stops.
- Finish strict BE and peer/wire qualification, then stage the updated source delta and roll identical BE/FE artifacts to B before A.
- The existing native-376 BE archive is stale after these repairs and must not be deployed. Reuse the unchanged qualified FE artifact.
- Finish the required read-only browser soak after deployment. No production test posts, follows, reactions, accounts or tokens.
