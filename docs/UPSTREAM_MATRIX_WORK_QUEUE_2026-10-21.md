# Federation Matrix Work Queue

Snapshot date: 2026-10-21

This is a progress snapshot, not a claim that the matrix audit is complete.
Counts below describe different, overlapping inventories and must not be
added together.

## Current-head and behavior-lane scope

- The matrix contains 52 behavior lanes: 51 with a source repository and one
  behavior-only lane.
- The last recorded head refresh acquired all 51 source-backed heads. That is
  not equivalent to reviewing their patches.
- The unique exact-SHA patch-review numerator is not reconciled. Do not publish
  a current-head review percentage until repository and full-SHA receipts are
  joined.

## Historical commit window

The saved 2026-10-01 window contains 1,412 unique repository/SHA identities
across 33 projects. It has no duplicate identities, missing identity fields,
blank dispositions, or conflicting disposition values.

The ledger's literal terminal-suffix counts are:

| Recorded suffix | Identities | Interpretation |
| --- | ---: | --- |
| `_closed` | 806 | Explicitly recorded closed |
| `_open` | 96 | Explicitly recorded open |
| `_pending` | 271 | Explicitly recorded pending |
| `_partial` | 0 | Explicitly recorded partial |
| Other | 239 | Needs label-level reconciliation; not assumed open or closed |

The SHA reference index contains 221 unique rows. Only 11 include repository
identity, 29 lack a review-document reference, and only 8 match a window entry
by both repository and full SHA. The other 1,404 window identities have no
exact index join. Missing joins do not prove that those commits were never
reviewed; they do prevent an auditable completion count.

## Recent commit screening

The seven-day metadata windows queried for six projects contained 289 commits:

| Project | Commits in window |
| --- | ---: |
| Mastodon | 110 |
| BookWyrm | 40 |
| Bonfire | 31 |
| Manyfold | 84 |
| NeoDB | 5 |
| WordPress ActivityPub | 19 |

These are commit counts, not patch-review counts, and they do not represent all
52 matrix lanes. In the Manyfold window, 16 commit subjects matched federation,
file, model, or security terms; two exact alternate-link commits received
patch-level comparison in this batch. The other screened subjects remain
unclassified until their patches are selected and reviewed.

## Separate stale or unreconciled queues

- Mastodon 2026: the last saved source snapshot has 122 upstream commits while
  the review ledger has 103 rows. The difference of 19 is a reconciliation
  gap, not a count of open patches.
- Mastodon 2025: the last saved review has 113 of 119 candidates open; that
  snapshot is stale and needs an exact-source refresh before it is used as a
  current completion count.
- Native API/UI: the status report records 206 open/revalidation owners in
  the same `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv` ledger. This view is stale
  and overlaps the federation commit corpus; it is not a separate 206-row file.

## Work order

1. Reconcile current-head receipts using canonical repository identity and
   full SHA, preserving unknown matches as unknown.
2. Join the 1,404 historical window identities missing from the reference
   index, without treating absence as evidence of non-review.
3. Classify the 239 non-terminal disposition labels from their recorded
   evidence; separately resolve the 271 pending and 96 open records.
4. Refresh the Mastodon 2026 and 2025 snapshots and the Native API/UI queue
   before reporting current totals.
5. Continue patch review across the 52 lanes, prioritizing concrete security,
   data-integrity, federation-delivery, and user-workflow changes. Implement
   only behavior with a verified Unfathomably gap.
6. Qualify coherent BE/FE implementation batches before synchronizing or
   deploying them.

## Material source progress already qualified

The latest FE hardening batch fixed null media metadata handling and rejects
unsafe attachment URL schemes and embedded credentials. Its focused Vitest run
passed 25 tests across two files. This is verified FE work, not a reduction in
the matrix lane count.

## Current-head update, 2026-10-21

This dated update supersedes the earlier head-acquisition counts above; it
does not replace those earlier review receipts or claim the overall audit is
complete.

- Latest ref receipt: 53 branch refs across 52 inventory projects; all 53
  resolved. Of the 22 refs with exact saved baselines, 15 were unchanged and 7
  advanced. All seven advanced patches now have dispositions in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_CURRENT_HEADS.md`.
- Thirty-one refs still lack an exact prior-head receipt. Treat this as a
  repo/branch/full-SHA reconciliation queue, not 31 proven new or unreviewed
  patches. Review records already exist for many matrix projects; join those
  before selecting more patches.
- Follow-up exact-SHA search found 15 current heads absent from all earlier
  matrix documents: five of the seven advances and ten heads without a saved
  baseline. All 15 now have patch dispositions. The other 38 SHAs appear in
  earlier records, but an index/crosswalk/work-queue mention alone is not a
  patch disposition; match those SHAs to explicit review evidence.
- The historical window remains 1,412 unique repo/SHA identities: 806 closed,
  96 open, 271 pending, 0 partial, and 239 other. The 606 not explicitly
  closed are not 606 confirmed code changes. The index has 8 exact historical
  repo/SHA joins and 1,404 misses; missing joins are not presumed unreviewed.
- These current-head, historical-ledger, 52 behavior-lane, Mastodon 2025/2026,
  and Native API/UI queues overlap. Do not add them into one backlog total.

### Next bounded work

1. Join the 38 current refs that appeared in prior documents to explicit
   patch-review evidence. Mark only SHA matches without a real disposition for
   patch inspection. Do not equate this 38-ref receipt audit with the 31 refs
   that lacked an exact saved baseline.
2. Resolve historical dispositions by evidence, starting with the 96 open,
   271 pending, and 239 other labels; distinguish actual defects from covered,
   superseded, platform-specific, and evidence-needed entries.
3. Refresh/reconcile the separate Mastodon snapshots and Native API/UI owner
   list before reporting current counts for those queues.
4. Continue implementation only where a reviewed patch exposes a verified
   Unfathomably gap, then qualify the bounded BE/FE change before delivery.

<!-- end of UPSTREAM_MATRIX_WORK_QUEUE_2026-10-21.md -->

## 2026-10-21 exact-head follow-up: Misskey streaming

- Reviewed the complete official `misskey-dev/misskey` commit
  `8802b29c1336a29c39dfcdd98a1045b9bdef36e6` (streaming performance and
  resource bounds), rather than relying on its summary or an older head.
- Local streaming already disables compression and sets a Cowboy maximum
  inbound frame size. The backend also has per-frame and mailbox-count bounds.
  The current BE change extends the byte budget to include the event being
  handled as well as queued mailbox events. It is an application-side bound,
  not a measurement of Cowboy or kernel TCP send-buffer occupancy; its focused
  regression tests remain unrun.
- The same upstream commit deduplicates last-active updates across a user's
  simultaneous connections, reuses a muted-instance set, and sends already-
  packed notes to antenna streams. These are recorded for local-path comparison
  before disposition; no architectural equivalence is assumed from names alone.
- The bounded current-head count is **49/50 reviewed, 1 remaining** after the
  microblog.pub exact-SHA reconciliation below. Three source qualifications
  remain open: two BE items and one FE integration item. Current scoped total:
  **4 actions**, without adding historical/API candidate queues.

## 2026-10-21 source-head receipt reconciliation: microblog.pub

- The current-head batch marked microblog.pub commit
  `9c8693ea555d6363c8e56798df640489fa6b4f44` unresolved. The dedicated
  SourceHut receipt `UPSTREAM_MATRIX_SOURCE_REFRESH_2026-10-20_MICROBLOG-PUB-RETRY.md`
  records retrieval of that exact commit through the official Git upload-pack
  and reviews its retry-exhaustion change against the local `>=` guard.
- The receipts therefore join on project and full SHA: this is a closed patch
  review, not a SourceHut access blocker. The later unresolved label is stale.
- This closes one of the four outstanding current-head reviews. The active
  set remains 50 repositories after excluding behavior-only FediGroups and
  the user-excluded Owncast lane. Three current-head dispositions still need
  exact repository/SHA identification; do not guess their identities.
- Misskey `8802b29c1336a29c39dfcdd98a1045b9bdef36e6` remains a reviewed exact
  head. Its mailbox-plus-active-event byte-budget helper tests passed 6/6 in a
  direct ExUnit run. Full application/build and Cowboy/kernel send-buffer
  behavior remain unqualified; active-user and note-packing subchanges still
  require local-path disposition.
## 2026-10-21 continued reconciliation

- Current-head diff review remains **21/50 reviewed, 29 untouched**. This pass
  closed focused follow-up questions on previously reviewed lanes, so it does
  not inflate the current-head count. The matrix has 52 behavior lanes (51
  repository lanes and one behavior-only lane); the current-head denominator is
  the 50 repositories with refreshed heads.
- Focused follow-up comparisons are now **3 open**: Ghost failure-response
  handling, NeoDB discovery fit, and Misskey backend mailbox-budget
  qualification. Fedify's inbox authentication/context-queue comparison is
  closed as already covered by the current implementation.
- Fedify disposition: the verified request signer is mapped to and compared
  with the declared actor before the inbox queues the decoded activity;
  signature-retry jobs revalidate the signature and actor relationship; and
  FEP-7aa9's actorless FeatureRequest path binds the request ID to the signer
  origin. The bounded Data Integrity Proof verifier uses local JCS processing
  and does not dereference remote JSON-LD contexts. No queue-context snapshot
  port is justified by this commit.
- Lemmy vote-settings reconciliation: the prior note claiming the UI, actor
  serialization, moderator update path, or local enforcement were missing is
  stale. Current BE and FE already provide those paths. Local Like and Dislike
  calls use the common ActivityPub pipeline where `GroupVotePolicy` enforces
  settings. Added API-path regression tests for rejecting a non-member's Like
  under `subscribed` mode and preserving Undo after moderators disable new
  votes.

## 2026-10-21 focused follow-up closure

- Ghost ActivityPub head `ac4c9df2dbacd126de147fa3d0ee8f2fb738d9a3` reviewed. Its post-delete failure response now omits serialized exception data. Applied the same privacy lesson to BE account-migration restart failures: expected errors remain actionable, unexpected failures return generic HTTP 500 and log only the reason type.
- NeoDB head `7c834971285b2cd243ae68ef6ccda018e267289b` reviewed. Authenticated personal recommendations, dismissal history, and source selection are NeoDB product APIs, not interoperable ActivityPub behavior; no-port. Its request-sized pagination calculation has no direct matching endpoint in our current controller surface; no-port.
- Two focused follow-ups closed; Misskey mailbox-budget qualification remains the one open focused comparison. Repository-head audit remains 21/50 reviewed, 29 untouched. These comparisons are not new repository-head reviews.

## 2026-10-21 continuation: Castling.club and Discourse ActivityPub

- Castling.club current head `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` (2026-06-09) is dependency/toolchain maintenance. Its seven-day npm age gate is already present in FE Yarn configuration as `npmMinimalAgeGate: "1w"`; Node 26 is also already the FE baseline. No additional change.
- Discourse ActivityPub current head `d89d1b0131bbce4dc4102b1409f797be39b41961` (2026-10-19) updates French translation catalogs only. No source behavior to port.
- Current-head diff review is 23/50; 27 refreshed repository diffs remain. Two source qualifications are pending: Misskey mailbox byte budget and Ghost-inspired account-migration error sanitization. Total remaining actions: 29 (27 diffs plus 2 qualifications).

## 2026-10-21 continuation: dokieli and qualification environment

- dokieli current head `c7d44232164bbd1b9ffde58028473de04f69c404` (2026-10-21) only gives its questionnaire-copy dialog location-specific translated labels. There is no analogous FE workflow here; no port.
- Midcom SSH to `192.168.250.158` timed out after pinned identity preflight. No remote command ran; no retry planned in this batch.
- Current-head diff review is now 24/50, with 26 untouched. Two focused qualifications remain, so 28 actions total: Misskey mailbox byte budget, and Ghost-inspired account-migration error sanitization.

## Current-head batch - 2026-10-21

- Flohmarkt `87ac2c47de3eb2152b48bad1cb87e8b259c3d446`: keeps an empty tag container mounted for its server-rendered tag editor; no direct React implementation to port.
- Forgejo `ea9ae1e174ac290febcd92f57e7a28ccb58262d0`: Git LFS diff/file-view rendering; no matching product surface.
- Friendica `c0333d2a8776dd3287a0487723e15f0c9a12b687`: canonical add-ons clone URL changed to git.friendi.ca; no runtime change. Official add-ons head `ce153ff6fe43bd21f08972acdd25e504bb6e2959` updates WebDAV password form handling; no WebDAV analogue here.
- Friendica add-ons `d8d774098c61af126df4d29564555033b6749a23`: non-string PubCrawl recipients are skipped; our common recipient normalization recursively flattens lists and extracts string ids.
- Funkwhale `09016b286c5ef876d1615b403783d4a8f7afa963`: Persian locale only. Hubzilla core `95a57660bf2a51077140b067067ac32973dee9c9`: version bump only.
- Refreshed head review: 31/50; 19 untouched. Two qualifications remain (Misskey mailbox byte budget and account-migration error sanitization); total 21 actions.

## 2026-10-21 resumed checkpoint (supersedes earlier tally)

Current status: 42 of 50 repository heads reviewed. Eight head reviews remain. Three code qualifications remain, for 11 total actions. Owncast remains closed and is not part of this queue. The Iceshrimp.JS head `1aac2e5b620e188ee86ed1d090a390f55b06c82c` remains unreviewed at patch level because the official Forgejo commit/API endpoints returned sign-in HTML from this environment.

### Heads reviewed in this continuation

- Ibis `4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5`: documentation relocation and help-link updates; no runtime change to port.
- Mbin `9597a5d3685e0e79e538a61fb0b69816da9c852a`: shared Twig layout helpers and notification tests; no matching component model for a safe direct port.
- Mobilizon `f2590486f6ee056f01fa05412a16f9a08c65357e`: release-candidate version metadata only.
- NeoDB `7c834971285b2cd243ae68ef6ccda018e267289b`: recommendation source/dismissal APIs plus dynamic pagination-size math; our discovery endpoints do not share that recommendation model or overrideable page-size defect.
- PeerTube `1e499b13d1ef16d1be2b2707b3e09f750764c43f`: translation updates only.
- Pixelfed `9cd849592c585b4e174e2acb2ad53c0731edef15`: translation updates and a dependency patch only.
- WordPress ActivityPub `64be4face5610b4535f4eb38fe0536779af85182`: excludes replies to remote posts from WordPress comment feeds/widgets; no equivalent local comments-feed behavior.
- Bonfire app `cafbb23cffbe4dcbf40a391afff658e312c536a1`: release version and localization metadata only.
- Bonfire ActivityPub adapter `48c9460c33b39ecd12016ba4fff281517e85b115`: checks runtime module enablement before dispatch; our active MRF policy list has no equivalent stale extension registry.
- snac2 `0c4f33b24c41fe38a5fb8ace5f72faac36577590`: release notes only.
- Streams `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e`: preserves ActivityStreams values during signature preparation. The audit found a related local issue: native-object `name` values were HTML-escaped before federation. The BE now preserves the plain-text title and has a regression input containing an ampersand; this change is unqualified and not deployed.

### Remaining qualifications

- Misskey mailbox byte-budget change: needs focused qualification.
- Ghost-inspired account-migration error sanitization: needs focused qualification.
- Native ActivityStreams plain-text `name` preservation: source, regression input, and BE changelog are updated; needs focused qualification.

No test or deployment was performed in this continuation. WSL has no installed distro, Docker is unavailable, the workspace drive has about 11.6 GiB free, and the previously attempted Midcom SSH path timed out. Do not retry a Windows Mix test in the space-containing source path or deploy the unqualified changes.
## Matrix continuation 2026-10-21 (current checkpoint)

- Current-head review pass: 46/50 reviewed (42 at the previous checkpoint plus four distinct heads in this pass); four head reviews remain. The four reviewed heads are BookWyrm `158bfdb9cc7222475631ca25c72616fbde3f6961` (existing FE behavior already covers the delete redirect), Manyfold `7a5411e5aa209aa5af19017f48a43edc7bfd5d8c` (CI/fixture-only), Takahē `d45f22c9c2f5e4feec9f9692c36b8385d51ec981` (packaging/ignore-only; 2024 head), and Wanderer `298d3369354862d96bd1f769880a047ca90e2b2e` (removes a PocketBase notification month-cutoff bug; no matching local predicate).
- Concrete work queue: four current-head reviews remain and four code qualifications remain (Misskey mailbox byte budget, Ghost migration error sanitization, ActivityPub plain-text `name` preservation, and the new native-world delete return path). Eight scoped actions total in this pass; do not add these to the separate historical/API candidate counts.
- Added the FE native activity return-path helper and regression cases. It routes by validated explicit family/platform/object type and canonical ActivityPub ID, preserves the book-specific linked-item path, rejects credential-bearing/non-HTTP IDs, and never infers family from hostname. FE tests were not run; this change remains unqualified.
- Attempted the focused BE native-object test. It stopped before test execution because the Windows dependency Makefile requires `uname`; no assertion ran. Do not repeat this Windows Mix invocation. Find a supported Linux runner before qualifying BE changes.
- The Iceshrimp.JS endpoint review remains open: upstream web retrieval was unavailable, so it is not counted as a completed head review.
- Broader backlog remains separately tracked from the current 50-head pass: prior snapshot has 52 behavior lanes, 50 concrete source results against 51 source-backed records, 1,412 historical rows without a complete SHA-to-patch receipt join, an unresolved Mastodon 2026 receipt discrepancy (7/103 vs 14/103 plus six newer SHAs), 113/119 Mastodon 2025 candidates open, and 206 Native API/UI candidates open. These scopes overlap and are not additive; refresh/reconcile them after the current bounded pass.

## Matrix continuation 2026-10-21 (qualification and source-resolution update)

- The FE native-world return-path helper's focused Vitest suite passed: 1 file, 4 tests. This proves helper classification/URL behavior; the status-action-bar deletion wiring has no focused component test, so retain the feature as partially qualified rather than closing its qualification item.
- The first FE test invocation used missing `pnpm`; invoking the repository-installed Vitest binary directly succeeded. This is an execution-path note, not a source defect.
- The canonical source catalog has 53 rows and includes microblog.pub as `~tsileo/microblog.pub`, branch `v2`, provenance verified. Direct access to SourceHut's log endpoint returned HTTP 418; the accessible mirror reported a last sync of 2026-10-09 and is too stale to prove the Oct-21 head. Thus the identity is known, but exact current-head acquisition is still unverified. Do not claim the head is reviewed from the mirror alone.
- Current scoped patch-review progress remains 46/50 (four reviews open) and is not the same measure as the older catalog's 50 concrete source-head results against 51 source-backed lanes. The source-to-lane/current-head join remains unreconciled.
- Three backend qualifications remain: Misskey mailbox byte-budget, Ghost-inspired migration error sanitization, and ActivityPub plain-text `name` preservation. The focused BE test attempt failed during dependency build before assertions because the Windows toolchain lacks `uname`; no BE test result is claimed. Use a supported Linux runner rather than repeating that invocation.
- Total current scoped work remains four head reviews plus four code qualification items, with the FE item now partially unit-tested. No BE or production deployment occurred in this update.

## Matrix continuation 2026-10-21 (FE qualification evidence)

- Targeted ESLint completed with exit code 0 for `native-activity-resolution-path.ts`, `native-activity-resolution-path.test.ts`, and `status-action-bar.tsx`.
- Focused Vitest remains 1 file / 4 passing tests. Together these qualify the helper's validation/classification logic and the edited source's lint. No mounted status-action-bar or browser interaction test was run, so the delete-navigation wiring remains an integration check.
- Matrix head review counts did not change in this verification batch. Do not subtract an upstream review or claim broad matrix completion from FE qualification evidence.

## Operator-facing work queue reconciliation - 2026-10-21

Use this section as the current planning snapshot. Earlier counts in this file
describe historical checkpoints and must not be summed.

### Bounded current-head pass

- Latest reconciled count: **49/50 current-head patches reviewed; 1 remains**.
- The four recent peer samples in this continuation (WordPress ActivityPub,
  Mastodon, PeerTube, and GoToSocial) match existing receipt coverage. They add
  no new distinct repository/SHA to the numerator.
- Iceshrimp JS head `feee759dc4e8b54c96917a82da654589f490c5cb` and Iceshrimp.NET
  head `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9` both have complete exact-diff
  receipts; their old patch-view blocker labels are stale. microblog.pub's
  exact SourceHut SHA is also dispositioned from its official upload-pack
  receipt. One current-head identity remains to be joined by canonical
  repository and full SHA.
- Owncast is excluded from the queue. Reopen it only if a newly identified
  source commit changes the evidence, not to reconfirm the same closed version.

### Source qualifications

- **3 scoped items remain:** 2 BE qualifications (migration failure
  sanitization and ActivityStreams plain-text `name` preservation) plus 1 FE
  integration qualification (native-world deletion return navigation).
- The WebSocket mailbox-plus-active-event byte-budget helper tests passed 6/6
  in a dependency-free ExUnit run. The full BE application build and live
  transport queue behavior remain unqualified.
- The FE return-path helper has 4 passing focused tests and targeted ESLint
  coverage. The mounted delete-navigation integration is still unverified.
- Do not rerun the Windows BE Mix build: it fails before project compilation
  because native `majic` needs POSIX `arpa/inet.h`. Qualify the two remaining
  BE changes on a supported Linux runner before source promotion or deployment.

### Separate, overlapping reconciliation queues

- Historical window: **1,412** unique project/SHA identities; recorded
  dispositions are 806 closed, 96 open, 271 pending, and 239 other. Only 8
  currently match the partial SHA index; **1,404 are unjoined**, not proven
  unreviewed.
- Mastodon rolling week: latest query 122 commits versus 103 ledger rows. The
  19-row difference is not an unmatched-SHA count. Join full SHAs before
  reporting remaining review work.
- Mastodon 2025: 113/119 were marked open in a stale snapshot; refresh and join
  receipts before using that as a current backlog.
- Native API/UI: 206 stale candidates, not confirmed defects; refresh them
  independently and close only with direct source evidence.
- These queues overlap the current-head pass and one another. There is no
  defensible additive total or single completion percentage yet.

### Work completed in this continuation

- Rechecked recent WordPress ActivityPub, Mastodon, PeerTube, and GoToSocial
  findings against the saved matrix evidence. The actionable behaviors were
  already covered or had no compatible local surface, so no speculative
  product patch was selected.
- The direct patch endpoints for the remaining Iceshrimp and GoToSocial
  candidates were unavailable from this environment. Stop retrying the same
  blocked URLs; use a verified alternate primary-source mirror or record the
  exact item as blocked.
- Wanderer's exact head `298d3369354862d96bd1f769880a047ca90e2b2e` removes
  `created<=@month` because PocketBase compares ISO timestamp text with a
  numeric month. Its two regression tests preserve recipient and seen filters
  without the month predicate. The FE source has no `@month` predicate, so this
  is not a transferable local fix; this corrects the stale "missing date
  filter" label above.
- GoToSocial search commit `49d891062d746a17654f364b3b914b72bd393104` is now
  fully dispositioned in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_GOTOSOCIAL_FTS.md`.
  Existing local indexed search covers the portable status-field operators;
  date and account-field operators are not copied without correct
  publication-time/index and ranking/pagination semantics.
- The microblog.pub reconciliation and the two exact Iceshrimp receipts close
  three current-head reviews. Misskey's focused queue-budget suite passes 6/6.
- Diaspora `develop` head `f96527862dc1ba2e5b95c4196efb0d1f0cc4b6e5` is now
  patch-reviewed through all 208 files in merged PR 8481. Its cleanup-batching
  lesson is adapted in attachment cleanup without changing federation policy.
- The current-head refresh pass is **50/50 reviewed; 0 head reviews remain**.
  Four code qualifications remain: two existing BE changes (migration error
  sanitization and plain-text ActivityStreams `name`), the FE native-world
  deletion return integration, and the new attachment-cleanup query/test.
  Separate historical and API/UI ledgers remain non-additive.
- The BE attachment-cleanup source, regression test, changelog, and this receipt
  are updated. The focused test was not run on this Windows environment. No
  deployment occurred.

### Next actions

1. Qualify the three BE changes on a supported Linux runner and add/run the FE
   deletion integration test; only then decide whether a source promotion is
   warranted.
2. Reconcile the historical, Mastodon-week, Mastodon-2025, and Native API/UI
   queues as separate workstreams, starting with exact identity joins.

## Qualification and scope update - 2026-10-21

- ActivityPods avatar optimization is now qualified at the FE request boundary:
  the create, update, and shared avatar-preparation suites passed 6/6 tests;
  ESLint over `src/api/hooks/groups` exited cleanly. This closes the focused
  qualification that was pending for commit
  `447325b127c7325b0be1d0a9dbc2783ca0c436e9`. No full FE build or deployment
  was performed.
- The current-head denominator is the active review set, not the raw catalog
  row count: 52 behavior lanes consist of 51 source-backed lanes plus the
  behavior-only FediGroups lane. Owncast is a source-backed lane whose review
  is already closed; it is excluded from active re-review. The bounded active
  current-head patch pass is 50/50, with no active head review left. Do not
  reopen Owncast absent new source evidence.
- Four focused code qualifications remain: account-migration failure
  sanitization (BE), ActivityStreams plain-text `name` preservation (BE),
  attachment-cleanup subquery/regression (BE), and native-world delete return
  navigation (FE integration). Misskey's byte-budget helper passed 6/6 tests,
  but its full BE application build and live transport queue behavior remain a
  separate unqualified end-to-end check.
- Historical corpus: 1,412 distinct repository/SHA identities across 33
  projects; 806 carry explicit `closed`, 96 `open`, 271 `pending`, and 239
  other dispositions. The exact reference-index join covers 8 identities and
  leaves 1,404 without an exact index match. These are unlinked records, not
  1,404 confirmed unreviewed commits; join by canonical repository and full
  SHA before selecting further patches.
- Separate stale queues remain non-additive: Mastodon Oct 13-20 has 122
  observed commits versus 103 ledger rows; Mastodon 2025 has 113/119 entries
  marked open in a stale snapshot; and the native API/UI inventory has 206
  stale candidates. Reconcile identities and refresh evidence before treating
  any of these as remaining defects.

Next: continue the exact historical repository/SHA-to-receipt join, then
qualify the four focused changes and the separate Misskey end-to-end behavior.
Do not use the 1,404 unlinked count as a review workload or add overlapping
queues into a single total.

### Lemmy community vote settings follow-up - 2026-10-21

- The implementation already spans BE persistence, ActivityPub actor
  serialization, vote-pipeline enforcement, the group editor, and remote mode
  parsing. The earlier note that this feature was absent is stale.
- Found and fixed one wire-normalization bypass: inbound ActivityPub `Dislike`
  becomes `EmojiReact` with thumbs-down content before group vote policy runs.
  The policy now routes both the normalized form and Unfathomably's marked
  downvote reaction through the configured downvote rule.
- Added a DataCase regression for a remote voter's normalized thumbs-down
  against a local group with downvotes disabled. This BE test has not run on a
  supported Linux runner yet; do not count the fix as qualified until it does.
- Exact upstream source: Lemmy `f4ad406226c27ed16bcd98c9b6408934c9f00f00`,
  PR #6603. This is an additional actionable finding, not a reopened head
  review or an Owncast check.

## Remaining work and priority snapshot (2026-10-21)

- The current-head source pass is 50/50 active heads. The matrix has 52
  behavior lanes: 51 source-backed and one FediGroups behavior-only lane.
  Owncast v0.3.0 is closed and excluded; do not reopen it.
- The historical window has 1,412 repository/SHA identities: 806 closed,
  96 open, 271 pending, and 239 in other recorded classifications. Therefore
  606 are not marked closed, but this is an audit/disposition count, not 606
  confirmed defects. Exact source-to-review reference links exist for 8;
  1,404 missing links are a receipt gap, not proof those commits were never
  reviewed.
- Separate overlapping queues: Mastodon 2026 has 122 observed commits versus
  103 ledger rows (reconcile the 19-row aggregate delta by SHA; prior receipts
  also disagree at 7/103 versus 14/103 and list six later SHAs); Mastodon 2025
  has 113/119 candidates still open; the Native API/UI list has 206 candidates
  still open. Do not sum these with the historical row count.

### Next work, in order

1. Reconcile the Mastodon 2026 observation/receipt difference by exact repo and
   SHA, then close the six later-SHA receipts without repeating closed reviews.
2. Patch-review the 96 historical `open` entries, then resolve the 271 `pending`
   entries; classify the 239 `other` entries once their recorded disposition
   semantics are clear.
3. Continue the separate Mastodon 2025 (113/119) and Native API/UI (206)
   candidate queues, deduplicating by repo/SHA or stable candidate ID.
4. Qualify the group vote-policy regression on a Linux-capable BE test runner.

### Material progress in this batch

- Fixed the inbound Lemmy-compatible downvote-policy bypass: ActivityPub
  `Dislike` is normalized to a thumbs-down `EmojiReact` before the group policy
  stage, so normalized reactions now receive the same restriction check.
- Added a regression case for a remote thumbs-down against a group with
  downvotes disabled, and recorded the fix in the BE changelog.
- Ran the scoped Elixir formatter on the policy module and integration test.
  The focused BE test remains unrun here because this Windows environment lacks
  the POSIX headers required by the `majic` dependency; the change is not yet
  test-qualified or deployed.
## 2026-10-21 latest-head and rolling-window reconciliation

- Current-head patch review is now 49/50. Iceshrimp.NET `6ec06d40161368f358826e81621e5398a87aa09f` is reviewed and already covered by the runtime image's CA bundle. Iceshrimp-JS `1aac2e5b620e188ee86ed1d090a390f55b06c82c` is still patch-unreviewed because Forgejo serves sign-in HTML for patch/compare requests; its v2026.5.4 release notes were screened and led to the local bounded image-metadata improvement.
- The independent Mastodon rolling window 2026-10-14..21 is 110 commits: 38 have exact-SHA dispositions and 72 remain receipt-unmatched. These are not confirmed unreviewed. The older 122-observed/103-ledger count belongs to a different snapshot; reconcile the actual SHA sets before giving one Mastodon total.
- Image metadata resource guard is implemented in canonical BE and covered by 2/2 focused Python tests. The full driver suite is 8/10 on Windows due two POSIX/privilege assumptions; the BE Mix suite remains blocked before tests by the Windows `majic` native-header dependency.
- Next work: obtain an accessible exact Iceshrimp-JS source diff, reconcile the 72 Mastodon SHAs against existing receipts, and provide a Linux-capable BE qualification path. Continue the historical 96 open, 271 pending, and 239 other rows as distinct dispositions; do not count missing reference links as unreviewed commits.

## Remaining-work reconciliation and material repair - 2026-10-21

- Exact current-head patch review is 49/50; one Iceshrimp-JS code diff remains
  inaccessible. The separate 50/50 head-disposition count is not an exact-diff
  review receipt. Keep the blocked diff visible without reopening closed lanes.
- Four current-head code qualifications remain: account-migration failure
  sanitization, plain-text ActivityStreams `name`, attachment-cleanup query
  coverage, and FE native-world deletion navigation. Add the unqualified Lemmy
  downvote-policy regression as a fifth focused qualification. Misskey's
  queue/transport behavior remains a separate end-to-end qualification.
- The historical scope has 1,412 identities: 806 closed, 96 open, 271 pending,
  and 239 other. The 1,404 missing exact joins are not confirmed unreviewed
  work. Treat 96, 271, and 239 as distinct review/disposition queues.
- Mastodon rolling-week scope: 110 observed, 38 exact-SHA dispositions, 72
  unmatched receipts. A different snapshot reports 122 observed/103 ledger;
  reconcile by SHA. Separate stale queues are Mastodon 2025 (113/119 marked
  open) and Native API/UI (206 candidates). These overlap and must not be
  summed into one backlog total.
- Implemented a concrete security repair: moderator credential-reset links,
  edits, and batch resets now share target authorization; all batch targets
  are checked before any jobs are enqueued. Three focused regression tests and
  the BE changelog entry are added. The tests have not yet run.

### Next actions

1. Run the focused admin controller tests on a supported Linux BE runner.
2. Qualify the five focused code changes and Misskey end-to-end behavior.
3. Reconcile exact SHAs for the Mastodon week, then resume historical `open`
   and `pending` dispositions without conflating them with stale candidate
   inventories.

## 2026-10-21 current-head closure and remaining-work counts

- Current matrix snapshot: 53 branch refs across 52 project entries; all refs resolved.
- Exact current-head patch dispositions: 53/53 complete. The five heads without an earlier patch-review receipt are now recorded in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_CURRENT_HEADS.md`; no product code port was justified by those patches.
- Separate historical cross-project commit ledger: 1,412 unique project/SHA identities: 806 explicitly closed, 96 open, 271 pending, 0 partial, and 239 in other dispositions. Therefore 606 identities are not explicitly closed (96 open + 271 pending + 239 other); this is a review/disposition count, not 606 confirmed defects or fixes.
- Next historical-audit work should start with the 96 open rows, then resolve the 271 pending rows, and classify/reconcile the 239 other rows. Keep these counts separate from current-head refs and from the API/UI and behavior-lane audits; do not sum overlapping ledgers into a fabricated total.
- Current-head audit result: zero unresolved refs. Broader project audit remains active; the historical row ledger is the next quantified queue, while separate API/UI and behavior-lane queues still require their own denominators.
## 2026-10-21 remaining-work count and correction

The historical window contains 1,412 commit rows across 33 projects: 806 closed, 96 open, 271 pending, and 239 classified as `other`. That leaves 606 rows not explicitly closed; it is an audit workload count, not a count of known defects or planned code changes. The categories are mutually exclusive within this historical ledger.

Keep the current-head and feature/API behavior audits separate from that historical denominator. The retrieved 53 branch refs across 52 projects are inventory evidence only. Earlier `53/53 complete` wording is withdrawn because ref retrieval and narrative mentions do not prove exact-SHA review. Current-head coverage needs a single repository-plus-SHA disposition ledger before a completion percentage is reported.

Progress recorded: the NIP-01 empty-selector behavior was checked against the local matcher, relay subscription validation, bridge filter builder, and focused existing regressions. It is already covered, so no redundant source patch was made. This does not claim progress against the 96 historical `open` rows.

Next order: normalize the 239 `other` dispositions and reconcile exact-SHA evidence; then work the 96 `open` rows in patch-review order; then assess the 271 `pending` rows. The separate feature/API queues overlap these commits and must not be added to the 1,412 total.

## API/UI ledger owner revalidation - 2026-10-21

- The 206 open/revalidation count is a view over
  `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`, as summarized in
  `UPSTREAM_MATRIX_AUDIT_STATUS_2026-10-20.md`; it is not a separate row file.
  The raw terminal-suffix buckets do not identify those owners.
- Revalidated Mastodon SHA
  `6511e595ecf36205a1745965de4563aaea67f9b6` against native pass 101 and the
  current source. The current selector test passed 9/9 and the current
  navigation workflow test passed 10/10. Its status is scoped-qualified with
  release pending. FE markdown and text changelogs were updated; production
  build, browser audit and rollout remain open.
- Revalidated Discourse SHA
  `49ef283b6d0ffb1c65dabcf70481b65d05b74e5d`. The old native-078 manifest's
  activity-draft and regression-file hashes differ from current canonical
  files, which include later same-module changes. The old 80-test receipt does
  not qualify the current full BE source. Its BE markdown and text changelogs
  were updated; BE qualification remains open.
- The 206 remains the Oct 20 status snapshot; this batch does not recalculate
  the aggregate. Canonical BE/FE trees still contain broad concurrent changes,
  so no immutable release artifact or HA deployment was produced.


## 2026-10-21 exact current-head closeout: Iceshrimp.JS

- Resolved the remaining Iceshrimp.JS review against official branch ref - dev, full SHA 2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9, parent f279120128f7d58f18de9b887e92db584512d6ce. The commit changes root package.json and CHANGELOG.md only; it is a version/release-note commit, not a runtime patch. See UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_ICESHRIMP_JS_RELEASE.md.
- The 2026-10-21 snapshot's current-head patch-review queue moves from 49/50 to 50/50 dispositions. This does not close the 31 refs without exact predecessor baselines, the 38-ref evidence join, or the 1,412-row historical review ledger.
- Remaining separately counted work: 1,412 historical identities (806 closed, 96 open, 271 pending, 239 other); stale Mastodon 2026/2025 windows; 206 Native API/UI candidates; and focused source qualifications. These sets overlap and are not a combined total.
- The NodeBB redirect-policy source change from this continuation remains unqualified: the focused BE suite cannot compile the Unix-only majic dependency on the Windows compiler because arpa/inet.h is unavailable. Also corrected its existing signed-redirect test expectation to include the opt-in federation-policy callback argument. No deployment.


- Qualification follow-up: updated the signed object-fetch redirect assertion for the new opt-in policy callback. `mix format --check-formatted` exited 0 on all six touched BE Elixir files. Focused ExUnit still stops before app compilation in `majic`: the available MSYS2 MinGW compiler does not provide the required POSIX `arpa/inet.h`; no assertions ran and no deployment occurred.

### Native API/UI queue update - 2026-10-21

The 206 figure is the original open/revalidation count over the 1,412-row window ledger, not a standalone 206-row file. After the previously recorded Mastodon closure and the exact Pixelfed NodeInfo cooldown closure, the current reconciled view is 1,208 dispositioned and 204 open/revalidation. Continue with exact owner evidence against `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`; raw disposition suffixes alone do not select the remaining owners. The completed row and evidence are recorded in `UPSTREAM_MATRIX_AUDIT_STATUS_2026-10-20.md`.

## Native API/UI revalidation: Sharkey clock, input, and select

The exact Sharkey row remains in qualification-open status. The select and relative-timestamp public source maps match canonical FE, while the local input bundle returns public HTTP 404 and the saved native-084 receipt remains globally unqualified and undeployed. Consolidated FE qualification and an immutable artifact rollout containing the input fix are still required. No code, changelog, or live node changed in this pass; the last reconciled API/UI view stays at 1,208 / 204 / 1,412.
## Native API/UI queue update - Bonfire generated changelog pointer

The exact Bonfire row is closed as generated changelog metadata only. Its 223 new component pointers remain separate references; 12 already join to current ledger identities whose dispositions were not changed, and 211 have no exact identity in this window. The API/UI view is now 1,209 / 203 / 1,412. No product source, changelog, or runtime deployment changed.
## Native API/UI queue update - Bonfire dependency refresh

Closed the exact Bonfire dependency-refresh row as no local change selected. All 18 component pin updates were reviewed; shared BE package versions are equal to or newer than the candidate, and feature edits are Bonfire-specific or already represented by local audience/ValueFlows behavior. The upstream clone loop masks failed pulls and was not adopted. The API/UI view is now 1,210 / 202 / 1,412. No source, changelog, or live node changed.

### Lemmy vote-settings interpretation correction - 2026-10-21
The prior global-purge interpretation is superseded: merged PR #6603 clears only the requesting user's existing vote when that user's new vote direction is disallowed; explicit removal remains allowed. It does not purge all stored votes when settings change. See docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_LEMMY_VOTE_SETTINGS.md. Local behavior parity remains open; no product patch is claimed.


### GoToSocial current-head disposition - 2026-10-21
GoToSocial main `311cecaeb6e302509c847d20e21185a7ec41d28d` and adjacent PRs #5069, #5062, #5061, #5060, and #5066 were patch-reviewed. No direct source port was selected: existing local origin/identifier checks cover the safe core while a blanket URI-host check breaks cross-host group attribution and canonical/profile URLs; the remaining changes are Go/admin-UI, deployment-owned ACME, migration logging, or Go/Alpine-specific. Search/FTS #5038 is already implemented and separately receipted. Full historical GoToSocial range and overall matrix remain open. See `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_ADDITIONAL_CURRENT_HEADS.md`.

## Current-head source fix: Friendica duplicate group envelopes

Applied the Friendica #16363 pagination-ID lesson to the local group timeline:
raw fetched activity rows now define Link cursors, while object-level duplicate
envelopes are removed only from the rendered response. A regression covers the
raw-row `max_id` and next-page continuation. Test execution and deployment remain
outstanding. This current-head change does not alter the 1,412-row commit window
or its overlapping 206 open/revalidation view.
