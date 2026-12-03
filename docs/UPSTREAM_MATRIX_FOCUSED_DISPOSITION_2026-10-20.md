# Upstream Matrix Focused Disposition - 2026-10-20

## Remaining-work baseline

The last reconciled matrix has 52 execution lanes: 51 source-backed projects
and one hosted behavior-only FediGroups lane. Four of the 51 source-backed
lanes had a complete patch-level disposition at that checkpoint; 47 remained
incomplete (3 subject-only, 1 rate-limited, and 43 not reached). The BookWyrm
work since that checkpoint reviewed five selected patches and implemented two
VIAF improvements, but it did not complete that project's full lane.

Separate queues must not be added to that lane count:

- The 2026-09-22 through 2026-09-30 queue contains 1,412 commits across 33
  projects; per-commit dispositions have not been fully counted.
- The separate Mastodon queue contains 119 commits, with 6 patch-reviewed and
  113 still needing patch-level dispositions.
- The 2025 historical audit denominator and cursor remain unreconciled.
- Owncast is closed at v0.3.0 by the user's direction and is excluded from
  further review.

These are last-reconciled counts, not a claim that the overlapping queues are
disjoint.

## Focused source window: 2026-10-13 through 2026-10-20

### NeoDB

The upstream API returned five commits in the window. All five received a
disposition:

- `7c834971285b`: dismissed-item and source-filter recommendation APIs are
  NeoDB application workflows, not ActivityPub wire behavior; no direct local
  equivalent exists to backport.
- `dc8ea89b88e4`: adds a bulk mark-conversations-read workflow and message-list
  presentation changes. This is application UI/API behavior, not a federation
  compatibility fix.
- `46d9c4251f98`: parses a podcast episode date cursor before using it as an
  ORM filter, avoiding a malformed-input 500. Unfathomably has no corresponding
  date-cursor podcast fragment; its federated source pagination uses different
  cursor semantics, so no mechanical port is justified.
- `5a6fd10bd628`: translation catalog updates only.
- `0f942e94ae9d`: Python dependency and lockfile maintenance; not transferable
  to the Elixir/TypeScript dependency graphs.

No NeoDB commit in this window requires a direct protocol change here.

### Pixelfed

The date-bounded GitHub API request filled its 100-commit page, so that count is
only a lower bound and this lane is not closed. The selected timeline commits
include `5cebcd0569be`, which addresses same-second Redis sorted-set cursors
and large numeric IDs rounded by JavaScript, and `a844a763c430`, which reverts
the broad timeline rebuild, warm-cache, pagination, feed-recovery, unfollow,
and network-reconcile series the same day. The selected change depends on
Pixelfed's Redis rank/score model and has no direct analogue in Unfathomably's
database keyset pagination. Do not port the reverted bundle. The remaining
Pixelfed page(s) still need disposition.

### Bonfire

The date-bounded API returned 31 commits. Commit `3d163dda4185` adds JSON-LD
context aliases for LitePub group-join capability and SKOS topic relations.
Unfathomably already embeds the LitePub namespace and maps
`capabilities.acceptsJoins` for local groups. It lacked the standard SKOS
`broader` and `inScheme` aliases, so the outbound context now maps those
properties to their W3C IRIs with `@type: @id`. This preserves their linked-data
meaning if present without inventing topic data or changing join semantics.
The referenced FEP-9b2b type was not imported: its cited source path was
unavailable during this review, and term support alone does not establish a
published or interoperable type contract. The other 30 commits remain outside
this focused patch review.

### Other sampled lanes

- Manyfold returned 98 commits for the window; the first page was dominated by
  dependency automation. This is not a full patch audit.
- PeerTube returned 32 commits; the first page included translation updates.
  This is not a full patch audit.
- Mobilizon returned no commits for the same date window in the earlier
  official repository query. No time was spent rechecking Owncast.

The commit-page counts above overlap the project-lane counts and must not be
summed into a single progress percentage.

## Source change

`Pleroma.Web.ActivityPub.JSONLDContext` now maps SKOS `broader` and `inScheme`
as IRI-valued properties, alongside the existing `narrower` mapping. No
project test or build was run for this focused change.
## Superseding accounting correction - 2026-10-20

- Use 52 for execution behavior lanes and 51 for source-backed repositories. FediGroups is the hosted behavior-only lane; its source attribution is unverified.
- Any statement that 4/51 is the current patch-review numerator or that 47 lanes currently remain is superseded. That count is a dated 04:53 UTC snapshot and later receipts overlap.
- The September 22-30 bounded source corpus has 1,412 commit rows across 33 project/repository/branch combinations; row-level dispositions are not reconciled.
- The separate Mastodon October 12-20 screen has 119 subjects, six patch-reviewed, and 113 remaining for patch-level review. The 2025 corpus has no reconciled denominator/cursor.
- The API/UI revalidation view is summarized in `UPSTREAM_MATRIX_AUDIT_STATUS_2026-10-20.md`: 1,206 of 1,412 rows dispositioned and 206 open/revalidation in the same window CSV. Reconcile through each row's repository, full SHA and accumulated evidence; this is not an additive queue or a confirmed defect count.
- NIP-01 commit 37db639582d8 is already satisfied by the local matcher and existing empty-selector regression coverage; no source patch or test run is claimed.

## PeerTube dispositions added 2026-10-20

- Local plugin-path reinstall update (`6acc565`): not portable to our BE/FE package architecture.
- Scheduled-live discovery and `EXISTS`-based de-duplication (`5a49790`): useful PeerTube behavior; no matching scheduled-live representation or query has been demonstrated in our code.
- Per-user video preferences (`172d446`, partial): categories, languages, live/VOD selection, settings persistence, API validation, and import/export. Preserve as a future Worlds UX pattern; do not map fields without validating the local data model.
- Plugin-exposed user deletion (`38ac383`): do not port as a shortcut; local account deletion must preserve existing authorization, federation Delete, and cleanup semantics.
- Podcast audio-storage clarification (`9cee7f9`): PeerTube-specific documentation only.
- API validation error documentation (`31c9b9c`): PeerTube error vocabulary only; no behavior change to import.
- Whisper engine version update (`49caff0`): unrelated optional Python transcription engine.
- Stereo-3D transcode preservation (`341818e`, partial): FFmpeg-specific upload/transcoding behavior; our media pipeline does not have the same transcoding contract.
- View-threshold display (`9ff61e9`): improves PeerTube stats wording; no equivalent local video view counter contract identified.
- Comment-feed `isLocal` filter (`4384b9f`): distinguishes local comment authors from comments on local videos; no equivalent federated comment-feed endpoint identified.
- Plugin reinstall guide (`5456074`): upstream plugin-development documentation only.
- Audit-log disable switch (`e911c75`, partial): default remains enabled; optional disabling plus fail-closed audit endpoint is not aligned with our accountability/retention posture. The same patch also adjusts PeerTube channel-card sorting; assess separately before any UX borrowing.
- Three partials remain queued: `172d446`, `341818e`, `e911c75`.
## Mastodon lane started, 2026-10-20

- GitHub committer-date search for 2026-10-13 through 2026-10-20 returns 103 Mastodon commits.
- Six commits have patch-level review so far: `17a3b279` (batch viewer-state SQL), `4c724894` (ML-DSA-44 signature verification), `f6c74a2a` (account-timeline visibility), `f65db5bf` (home timeline pagination parameters), `ee952646` (search results rendering condition), and `8b6f338d` (remove legacy account private-key column). 97 remain patch-unreviewed in this lane.
- No direct code change was selected: local status rendering uses relationship preloads; `exclude_direct` has no demonstrated local equivalent; the home-feed `since_id`/`min_id` change overlaps existing integer-keyset work but exact route compatibility remains to compare; the exact search condition was not found in FE; ML-DSA support needs a separately qualified crypto implementation; and the private-key column removal requires a key-storage migration, not a field deletion.
- Treat private-key separation as a security architecture candidate, not as proof that the current key model is vulnerable or as authorization to remove stored keys.
## Mastodon moderation-sync review delta, 2026-10-20

- Reviewed commit `23068bd741dbd960590ea51609ae946c75f2b81a` at subsystem-scope: a 68-file moderation-subscription/advisory/suggestion workflow. Initial guardrails observed: sync errors do not overwrite the last good list; auto-application defaults off; manual severity changes detach a domain block from its subscription; subscriptions have priority and preserve-relationship controls; suggestions can be applied, dismissed, or retracted.
- This is a partial review, not a completed port decision. Remaining inspection must cover the full sync parser, precedence/retraction state transitions, authorization, and scheduled-worker lifecycle. Do not copy it as a simple remote blocklist importer.
- Mastodon lane count is now 103 total commits: 6 patch-reviewed to disposition, 1 large moderation-sync patch partially reviewed, and 96 not yet patch-inspected.
- The reviewed visibility, query, crypto, key-storage, pagination, and search changes did not yield a safe direct source patch in this pass.
