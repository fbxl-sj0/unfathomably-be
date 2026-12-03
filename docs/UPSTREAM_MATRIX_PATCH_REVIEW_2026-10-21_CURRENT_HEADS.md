# Current-Head Patch Review, 2026-10-21

This receipt records the latest matrix ref refresh and the patch-level review
of every branch head that differed from its saved exact baseline. It does not
claim that every historical commit or every matrix behavior has been reviewed
or qualified. Short SHA values in the table are for readability; the full
branch-head SHAs are recorded in `UPSTREAM_MATRIX_HEADS_2026-10-21.csv`.

## Measured workload

- Ref refresh: 53 branch refs across 52 inventory projects; 53 resolved and 0
  unresolved. One project contributes two branch refs.
- Exact baseline comparison: 22 refs had a saved baseline. Fifteen matched it;
  seven had advanced and now have a patch disposition below.
- Baseline gap: 31 refs have no saved exact prior-head receipt. Their current
  heads are captured in `UPSTREAM_MATRIX_HEADS_2026-10-21.csv`. This is an
  identity/review-receipt reconciliation queue, not proof that 31 patches are
  new or unreviewed.
- Historical commit ledger: 1,412 unique repository/SHA identities across 33
  projects: 806 explicitly closed, 96 open, 271 pending, 0 partial, and 239
  other nonblank dispositions. The 606 not explicitly closed are not 606
  confirmed defects or code changes.
- Historical reference index: 8 exact repository/SHA joins and 1,404 misses.
  These misses are not presumed unreviewed. This index is separate from the
  current-head baseline gap above; the two queues must not be added together.

## Advanced refs reviewed

| Project | Current SHA | Patch finding and disposition |
| --- | --- | --- |
| Forgejo | `203e5bc6ef6f8fcdb9e279a5c8249a48a3493340` | Dependency-only `xstrings` patch. No federation behavior to port. |
| Gancio | `60c738fba3a5191ca515fc4b8128d9ae7b34e411` | ORM inverse-association and foreign-key mapping correction. The local event path uses ActivityPub objects rather than the corresponding Sequelize association model; no direct port identified. |
| PieFed | `51adbcb55f8d321faaf7d8c178ee6311acb20c99` | WebAuthn dependency and asset update. The local account flow has no passkey/WebAuthn implementation to update; no dependency transplant. |
| snac2 | `b987757ecfdba0346a4f3b80c6f19175ead8d916` | Reverts a generic `video/mp4` attachment-Link fallback. The local reviewed path selects typed `Video.url` representations and is not that fallback; no change indicated. |
| XWiki | `24dcbee4221fd11da1bc7a828ac70cff8b0687db` | Protects a mutable singleton UI-extension cache from cross-request state mixing. The bounded local comparison found request-isolated Elixir processing and explicitly keyed shared caches, with no equivalent singleton state to patch. |
| Vervis | `08ce4d8018a88d85618cde70a524dc5a2b3bb567` | Current `main` patch removes obsolete mirror links from a revision widget and updates copyright text; no federation behavior. |
| Iceshrimp.NET | `6ec06d40161368f358826e81621e5398a87aa09f` | Adds CA certificates to an Alpine runtime image. The local Ubuntu runtime already installs `ca-certificates`; no change required. |

## Additional current heads without an earlier exact-SHA mention

| Project | Current SHA | Patch finding and disposition |
| --- | --- | --- |
| Bonfire | `83910578d155566bd6f57689cbe4c0bd0b29ae9b` | Seven `.po` localization files only; no runtime behavior. |
| Discourse | `171205c371a981eea39f68f75c7ee8d98e0e8480` | Translation catalog update across 204 locale files; no runtime behavior. |
| dokieli | `7a593d73cd4c78a72c8c89f809a9f62ea0ccc97e` | Adds a workflow to save completed questionnaire answers as an HTML survey. Unfathomably has no matching questionnaire workflow or interoperable ActivityPub operation to improve; no port selected. |
| FediGroups | `131a59b3b365bc037d7a6eeadc0d3fb6ba542ee0` | Dependency/toolchain merge. Its `elefren` fork moves from `b10e5935ae32f4756b19e9ca58b78a5382f865d1` to `8aa32c060eddb825e46f777661a93ff6f745659d`; the 15-file fork delta is dependency compatibility and code cleanup, with no portable ActivityPub behavior change identified. |
| Iceshrimp JS | `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` | Release metadata for v2026.5.5, documenting an initialization typo fix in the prior release work. This release commit changes no runtime code. |
| Lemmy | `c863b1605468662a3aaeae966e57447f9c90c35a` | Removes a custom verifier that accepted any PostgreSQL certificate and uses root certificates. Local BE uses Postgrex 0.22.4; its installed source enables peer and hostname verification by default when SSL is enabled. No source fix needed. |
| Manyfold | `16887d2bc5c0a6eabe43aeaa17cc7a879f54b197` | One `Gemfile.lock` nanoid version update; no corresponding Ruby dependency or feature in BE/FE. |
| Mastodon | `4f6c5afd1d7e71437ba50a3e4ef2c620987acc0d` | Changes large-post line height from the normal to tight design token. This is a Mastodon-specific visual choice, not a federation correctness fix; no transplant selected. |
| WordPress ActivityPub | `4fd6e735e6c7d9ccac03573d391a9056d48abdab` | Bumps `markdown-it` 14.3.2 to 14.3.3 in its package lock. The canonical FE manifests contain no `markdown-it` entry; no local dependency to update. |
| Ghost ActivityPub | `4d92806ad617c98cad79e14f9ab33c7fb49c111e` | Updates an nginx image digest in the development container. Our service proxy is Caddy and this image is not used; no port. |

## Result and next queue

- This receipt now gives exact-SHA dispositions for seven baseline advances
  and ten additional heads. Five of the advances and all ten additional heads
  had no earlier exact-SHA mention in the matrix documents; two advances had
  already appeared in prior records.
- The other 38 current SHAs appear in earlier matrix documents, but some hits
  are only crosswalk, index, or work-queue mentions. They must be matched to
  explicit patch-review evidence before they count as reviewed.
- No BE or FE product-code change was warranted by these seven patches. The
  refresh helper and dated ref snapshot are audit infrastructure; they do not
  constitute application qualification or deployment.
- Next, reconcile the 31 current refs without exact prior-head receipts against
  existing per-project review records, using repository, branch, and full SHA.
  Review only heads whose exact patch is not already dispositioned.
- Then continue the 606 historical rows not explicitly closed, first resolving
  the 96 open, 271 pending, and 239 other dispositions into actionable,
  superseded, already-covered, platform-specific, or evidence-needed outcomes.
  Do not infer source changes from a status label alone.
- Keep the 52 behavior-lane qualification work and the separately tracked
  Mastodon/API-UI queues distinct from commit review. They overlap and must not
  be summed into a single backlog number.
- No tests, build, lint, app-source changes, or deployment were performed as
  part of this documentation-only receipt. The previous focused Windows test
  attempt stopped during native `gun` compilation because `uname` is not
  available in that runner; it did not reach test assertions.

## Remaining exact current heads reviewed

| Project | Current SHA | Patch disposition | Local action |
|---|---|---|---|
| Friendica addons | `ce153ff6fe43bd21f08972acdd25e504bb6e2959` | Fixes the WebDAV storage form that displayed the username in the password field and preserves the saved password when the submitted field is blank. This is a credential-disclosure and accidental-clear repair in that add-on. | No matching WebDAV storage settings feature exists in this BE/FE product path; do not port an unrelated adapter. |
| Mitra | `94f86de087ed287cdca364af8e24fadcd8010dc5` | Documentation-only update: records automatic local Authorizations for FEP-044f quotes, moves FEP-7502 out of the future-support list, and adds other FEP entries. | No implementation delta in this commit to port. Keep the listed FEPs as discovery signals for a separate capability audit, not as evidence of local support. |
| Pixelfed | `9cd849592c585b4e174e2acb2ad53c0731edef15` | Merge changes `composer.lock` plus Hungarian translations and generated locale JSON; no federation protocol behavior changes. | No matching PHP Composer dependency or Hungarian locale change applies to this Elixir/TypeScript product. |
| Postmarks | `3437b8ee99cccd5f508f444d454540272efb368d` | One-file session-auth lint cleanup (6 additions, 2 deletions); formats the error path and destructures the destination value. | No intended semantic change to port. The related redirect review exposed no local bypass: cached values are decoded once, then same-origin/path checked; malformed values fall back to `/`. Existing redirect tests cover malformed encodings and off-site destinations. |
| ZenPub | `52b22b120cdb8e60ad27c3f29188bbf144edd6f2` | Docker build image moves from Elixir 1.10.4 to 1.11; no product behavior change. | Not a relevant upgrade for this project, which uses a much newer toolchain. |

The current-head pass is now dispositioned for all 53 refs across 52 project entries. No BE/FE source change was justified by these five patches, so this audit batch does not warrant a product changelog entry.
## 2026-10-21 NIP-01 empty-selector disposition

Reviewed the empty-list behavior noted against Nostr NIPs commit `0b5532c0355ab27f447e071a93c09cf3a2b4aad5`. No missing behavior was found:

- `Pleroma.Nostr.Protocol.matches?/2` treats explicit empty `ids`, `authors`, `kinds`, and tag selectors as no-match.
- `Pleroma.Nostr.RelayConnection` rejects relay subscription filters that would broaden from empty selector lists and rejects one-shot requests when every selector is empty.
- `Pleroma.Nostr.Bridge.chunk_filter/2` emits no filter for an empty source list.
- Existing regressions cover both protocol matching and relay-subscription narrowing in `test/pleroma/nostr/protocol_test.exs` and `test/pleroma/nostr/relay_connection_test.exs`.

Disposition: already implemented and regression-covered; no redundant source change. This closes only this behavior review and does not alter the 1,412-row historical commit ledger without an exact repository/SHA join.

Accounting correction: the 53 fetched branch refs across 52 projects are an inventory/retrieval count, not proof of 53 completed exact-head dispositions. Any earlier `53/53 complete` wording is withdrawn. The current-head review denominator remains under SHA-level reconciliation; do not infer closure from filename or text matches.

## 2026-10-21 exact-head reconciliation: Loops and WriteFreely

- Loops `6e3657f2f3452e1d242b4ca9191d7ea225250f65` merges PR #1625 and only
  raises `markdown-it` from 15.0.2 to 15.0.3 in `package.json` and
  `package-lock.json`. The canonical FE has no `markdown-it` entry in its
  package manifest or Yarn lockfile, so there is no dependency or behavior to
  port. [Exact upstream patch](https://github.com/joinloops/loops-server/commit/6e3657f2f3452e1d242b4ca9191d7ea225250f65).
- WriteFreely `5d1bc057e86aafb6888bf301376b46ea5e0620e7` hardens federation
  HTTP against private IPv4 destinations encoded in IPv6 transition addresses
  and validates the connected destination through redirects. The local BE
  `Pleroma.HTTP.PublicAddress` rejects IPv4-mapped/translated, IPv4-compatible,
  NAT64, 6to4, and Teredo private or special destinations; `Pleroma.Gun.Conn`
  pins the resolved public destination, and public-only HTTP policy covers
  untrusted federation/media pools. Existing tests include transition-address
  rejection, transition-address redirects, and DNS rebinding. This is already
  covered; do not duplicate the guard. Backend tests were inspected but not
  executed in this reconciliation. [Exact upstream patch](https://github.com/writefreely/writefreely/commit/5d1bc057e86aafb6888bf301376b46ea5e0620e7).
- These dispositions reconcile two of the 31 heads that lacked saved
  predecessor receipts. The predecessor-baseline count remains 31; 29 heads
  still lack an explicit exact-patch disposition in this receipt.

## 2026-10-21 exact-head reconciliation: Wanderer, ActivityPods, and NeoDB

- Wanderer `298d3369354862d96bd1f769880a047ca90e2b2e` removes a PocketBase
  `created<=@month` constraint that hid notifications for seven months of the
  year. The canonical FE notification request has no month cutoff; its filters
  are notification-type and recipient/state filters. No analogous fix is
  needed. [Exact upstream patch](https://github.com/open-wanderer/wanderer/commit/298d3369354862d96bd1f769880a047ca90e2b2e).
- ActivityPods `447325b127c7325b0be1d0a9dbc2783ca0c436e9` compresses profile
  pictures before upload. The canonical FE already preprocesses profile/group
  avatars against a 400x400 pixel and 200 KiB budget. ActivityPods' new helper
  converts to JPEG on an opaque white canvas, so it is not copied over the
  existing alpha-aware upload path. [Exact upstream patch](https://github.com/activitypods/activitypods/commit/447325b127c7325b0be1d0a9dbc2783ca0c436e9.patch).
- NeoDB `7c834971285b2cd243ae68ef6ccda018e267289b` adds account-owned
  recommendation source filters and dismissal history, plus pagination
  accounting for its requested page size. Our Worlds catalog performs explicit
  provider/category searches and has no personal recommendation engine; its
  category is selected before the provider request. No direct API or state
  transplant is justified. [Exact upstream patch](https://github.com/neodb-social/neodb/commit/7c834971285b2cd243ae68ef6ccda018e267289b.patch).
- Together with the Loops and WriteFreely dispositions above, five of the 31
  baseline-gap heads now have explicit exact-patch dispositions. Twenty-six
  heads remain to reconcile; all 31 still lack saved predecessor baselines.

## Mutual-aid image upload compression (`4071d5de07a7919fe61b39eea823df98f9793ee7`)

- Upstream adds pre-upload image compression for advertisement photos. The FE already had a shared optimizer and enforced the backend-advertised image byte limit, but byte-target reduction only applied to JPEG/WebP; oversized PNGs were rejected unchanged.
- Extended the shared optimizer to attempt PNG-to-JPEG only after checking the resized canvas is fully opaque. It keeps the original if alpha is present, canvas readback or encoding fails, or the candidate is not smaller. GIF animation and SVG remain untouched. Temporary object URLs are now revoked after image load/error.
- Focused Vitest: `resize-image.test.ts` and `media-upload-size.test.ts`, 8/8 passed. Focused ESLint was invoked but did not return a captured exit status within the 30-second command window; lint is not claimed.
- Canonical FE source and changelog updated. BE runtime, deployment, and live service unchanged.
## Follow-up reviewed 2026-10-21

- Ghost ActivityPub head `4d92806ad617c98cad79e14f9ab33c7fb49c111e` is current in the head snapshot. Reviewed `ac4c9df2dbacd126de147fa3d0ee8f2fb738d9a3` (empty response body for failed post deletion): no matching leak in our Mastodon status-delete action, which maps failure to the ordinary not-found result. No change needed.
- Ghost ActivityPub `b08ea7105bbb3b9760923f1ee2aa1c931a4439e1` drops account Deletes to avoid repeated actor fetches in its multi-tenant hosted service. Not portable: Unfathomably deactivates remote accounts and has coverage for both valid and spoofed account Deletes. Preserve that behavior.
- Ghost ActivityPub `05a21de1c3ac57dcf1af3556a308fd1842dede78` resolves `www` and bare-host sibling site registrations. Not applicable to the single-instance Pleroma-derived host model.
- Mastodon `caef1b44416e6ae0ffd91cff10b3d37359178402` tracks initial composer text to suppress false unsaved-edit prompts. Already implemented in FE and covered by `compose.test.ts`.
- Mastodon `ff9c250ca6fa7acdf73330f8824c4f9b35d89582` changes media-hotkey lookup for the redesigned status store. Our regular status and pure-status paths intentionally use distinct normalized Immutable and array representations; no matching crash demonstrated, so no speculative port.
- Mastodon `043b0cca5689467626c07d3da2b2a5866d862f21`, despite its title, changes menu mouse-event forwarding to keep Shift-click from opening the boost menu. It does not change hashtag parsing; no direct port identified.- Mastodon `9390d7d2f285926260c3c5c0b4fd06c726aebc70` adds horizontal overflow clipping to its media viewer. Ported the equivalent `overflow-x-hidden` boundary to Unfathomably FE with a modal contract assertion; focused Vitest result: 1 file, 6 tests passed.
## 2026-10-24 Discourse current-head security review (partial)

- Refreshed the official Discourse main head: `eafa0d1225af9f7a1f1d077a807d055c86ce8b9d` at 2026-10-23 22:06 UTC. Reviewed selected security/visibility commits from the latest 15; this is not a disposition of the full 15-commit slice or the whole matrix.
- `ceae9f3694b78a8055257a78e8818c33c3e3eaad` restricts `chatable_type` to supported types before dynamic lookup, preventing private-topic existence probing. No request-driven `constantize` was found in the local BE web layer; the video-discovery map helper uses fixed internal key names. No analogous patch identified.
- `c6e1e8fdbc40b2310dad3aa3e73c7a0777dff8bb` rejects API-key access to Discourse's interactive admin OAuth start/callback state mutations. Local ATProto linking starts via an authenticated POST and uses a user-scoped OAuth flow; this comparison did not identify a matching shared-credential GET mutation. It does not constitute a complete ATProto OAuth security audit.
- `7a5682410c255d3335a2049281a4ea14d51ed3df` escapes provider-controlled video titles. Local preview titles and provider names are rendered as React text; remote embed markup is reduced by `sanitizeOEmbedHTML` to one public HTTP(S) iframe and placed in a `sandbox="allow-scripts"` frame. No patch identified.
- `6f7a16d338d2e16f8347aad12d5f6bbc0b5fa368` fixes a Discourse staff-log template accidentally treating a predicate function as truthy HTML approval. No corresponding staff-action-log context view was found in the local FE search. No patch identified.
- Discourse's test-only filter restoration change `01ef0bc60bc905c45eac0f3369d0290dddcc43cc` has no equivalent push-filter registry in local BE. No patch identified.

No product source change or changelog entry resulted from this sample. Keep Discourse and current-head coverage open until the remaining commits are reviewed and exact-ref receipts are joined.
