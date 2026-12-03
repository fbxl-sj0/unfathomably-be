# Recent federation-matrix commit pass: 2026-09-30

This is a focused pass over official commits dated 2026-09-23 through
2026-09-30, not a claim that every commit in every repository has been
reviewed. Large repositories and projects hosted outside GitHub remain in
the wider matrix queue.

## Applied

- [Mastodon malformed WebFinger subject handling](https://github.com/mastodon/mastodon/commit/caf0908077b1ba07e6ec3416d8c9ecdd33af234a): our validator also accepted blank account parts, and could pass an error tuple to URL comparison. It now returns an ordinary invalid-subject error, with regression coverage for missing and invalid domains and a missing username.
- [WordPress ActivityPub rate-limit consolidation](https://github.com/Automattic/wordpress-activitypub/commit/f526c581ee): throttled responses now report the remaining Cachex window in `Retry-After` and are non-cacheable. We did not copy the older draft's three quota headers onto successful Pleroma responses: the current IETF draft uses a different field shape, and our rate-limited public feeds can be cacheable.
- [Mastodon composer submit feedback](https://github.com/mastodon/mastodon/commit/6e951993f30f4a95d125e94d728a81aac508bebf): FE now explains empty and over-limit submit attempts instead of silently disabling Publish; qualified and deployed to both social nodes.
- [NodeBB legacy Signature parameter whitespace](https://github.com/NodeBB/NodeBB/commit/038cc5a): the BE legacy verifier also parsed `keyId` differently when another parameter preceded it with a space. The HTTP-signature plug now normalizes separator whitespace before verification and actor lookup. Focused signature tests passed, and the BE change is deployed on both social nodes.

## Already covered or platform-specific

- [WordPress FEP-044f quote consent](https://github.com/Automattic/wordpress-activitypub/commit/9b0615f181046497885bc374e59d8f9e0eab600d) and [quote withdrawal](https://github.com/Automattic/wordpress-activitypub/commit/d41c85520bc7066e220c3a51bf77bb4236bd4f84): Unfathomably already stores QuoteRequest state, validates authorization documents, handles Accept/Reject and revocation, and retires authorization after quote withdrawal.
- [BookWyrm invalid ISBN data quality](https://github.com/bookwyrm-social/bookwyrm/commit/3c92253d7fba4537f56529171d1f980594de0eac): local shelf and catalog metadata already use ISBN-10/13 checksum validation. BookWyrm's duplicate-merge controls are specific to its bibliographic database; a comparable admin repair workflow remains a separate product question.
- [BookWyrm work and edition editing](https://github.com/bookwyrm-social/bookwyrm/commit/56950560): our discovery UI and shelf controls already distinguish a work from a shelvable edition. Full federated catalog editing is not claimed.
- [NodeBB status-based reauthentication](https://github.com/NodeBB/NodeBB/commit/2ceb292f7da089996d040a503dce27c79aba7bd0): frontend authorization checks already use HTTP status instead of translated message text.
- [NodeBB group-room membership cleanup](https://github.com/NodeBB/NodeBB/commit/6cdb54b9b2501be663afd8a076bcc3a0fed0127c): no equivalent group-restricted chat-room membership model was found in the backend; this is not evidence that ordinary direct chats need the same repair.
- [NodeBB legacy object conversion indexes](https://github.com/NodeBB/NodeBB/commit/2cd36780b8fd4faa96a926e42b727dc97216a467) and [legacy avatar paths](https://github.com/NodeBB/NodeBB/commit/043e173df6181f7918211a251c55bd1b1a97b8a1): these target NodeBB's own legacy table and upload URL layouts, not our schemas or paths.
- [Bonfire group-request lifecycle](https://github.com/bonfire-networks/bonfire_social/commit/c44c3a4247): Bonfire had to delete one request activity by ID so it would not remove a sibling request with the same actor and target. Our local group membership mirrors ActivityPub Follow state and does not perform that broad request-activity deletion; the patch has no direct analogue here.
- [Ghost background editor refetch](https://github.com/TryGhost/Ghost/commit/6e0ff77e5e64f15dd6c7b1901774602d415dc919): FE drafts are persisted locally and nonempty compose state is not overwritten by draft hydration; the React editor does not unmount on a failed background refetch.

## Still to assess

- [Mastodon's account-reach filter](https://github.com/mastodon/mastodon/commit/7f1c83c4f6b4d7edd948879d282ac34bf298f156) could reduce broad account-delete fanout, but only if our publisher can preserve delivery to every server that may have received the account. It needs a separate safety and storage review.
- Ghost navigation guards and browser-local revision history, plus remaining Bonfire, Manyfold, PeerTube, Lemmy, and non-GitHub platform commits, are not disposed by this note.

<!-- end of UPSTREAM_MATRIX_DELTA_2026-09-30.md -->

## Adjacent timeline catch-up (2026-09-30)

[Bonfire's feed-newer repair](https://github.com/bonfire-networks/bonfire_social/commit/456788e1de7b668f34b0c8a8d4953888aa1f232c) showed how a limited reverse-direction query can return the newest page instead of the page adjacent to a cursor. Our FE likewise refreshed with `since_id`, which can skip intermediate posts after a long absence. Its new `min_id` catch-up uses the last complete HTTP cursor, not a potentially newer streamed post, and fetches at most three adjacent pages per refresh. A focused, isolated home-timeline regression passed against the current BE and confirmed that `min_id` returns adjacent pages in order. No BE query change was needed; the FE change is qualified but not yet deployed at this checkpoint.

[BookWyrm's data-problems view](https://github.com/bookwyrm-social/bookwyrm/commit/ac756ce2775a) is an operator workflow for invalid ISBNs and blocked duplicate merges in BookWyrm's own bibliographic database. It is a candidate for a later native-library health screen, not evidence that our distributed book records can be merged the same way. The two recent Lemmy commits concern a migration's redundant person indexes and OAuth error wording, not a federation behavior change. Manyfold's 118 recent commit subjects were screened; its Duet upload flow still needs patch-level review. These reviews do not close the wider matrix.

## Wrapped custom process activity provenance (2026-09-30)

The [WordPress ActivityPub security audit](https://github.com/Automattic/wordpress-activitypub/blob/trunk/.claude/agents/security-audit.md) warned that an outer Announce signature does not authenticate an embedded activity's author. Unfathomably already applied this rule to ordinary group-wrapped Create, Update, Delete, Undo, and moderation activities through GroupActivityVerifier, but its separate CustomActivity branch unwrapped Edit/Offer/Grant-style process activities without that check. The branch now canonicalizes before ingestion. The Ibis regression test proves that an inline tampering attempt is replaced by the author-origin document, and a forged cross-origin attribution is rejected.

## Pixelfed and NodeBB security follow-up (2026-09-30)

- [Pixelfed's TOTP setup repair](https://github.com/pixelfed/pixelfed/commit/74b17e9a2640) and [factor-required removal](https://github.com/pixelfed/pixelfed/commit/ab688aa11731) are already covered by the BE MFA controller and its tests: setup returns only a pending secret, confirmation returns newly generated recovery codes, and disabling an active factor requires a current authenticator or recovery code. The FE uses the POST confirmation and recovery-code endpoints.
- [Pixelfed's private reblog rendering guard](https://github.com/pixelfed/pixelfed/commit/710bdb899a3f), [blocked-mention suppression](https://github.com/pixelfed/pixelfed/commit/48ba7e537026), and [original-author boost filtering](https://github.com/pixelfed/pixelfed/commit/29ec0e873908) have corresponding BE checks in StatusView, Notification, and Streamer. This is a source-path comparison, not a new end-to-end privacy audit.
- [Pixelfed's stale follower-cache repair](https://github.com/pixelfed/pixelfed/commit/dba24e9caf1e) does not transfer directly: our accepted-follow authorization reads the database and the normal unfollow path invalidates both user and following caches. [Pixelfed's followed-tag Link direction fix](https://github.com/pixelfed/pixelfed/commit/c806f4e177fb) is already covered by our first-page `rel="next"` regression.
- [NodeBB's image-query upload-path fix](https://github.com/NodeBB/NodeBB/commit/03e0e4495b0e) changes its post-upload reference parser, not an equivalent Unfathomably file-reference parser. Its new TLS dispatcher opt-out was not copied; accepting invalid peer certificates is not a general federation improvement.
- [Pixelfed's account-disable token revocation](https://github.com/pixelfed/pixelfed/commit/464fbc821827) is already covered: `User.set_activation/2` calls `global_sign_out/1` when disabling an account, and the OAuth regression test confirms that the old token and authorization remain deleted after reactivation. Pixelfed's new BlockSync protocol still needs a privacy and interoperability review before any opt-in adoption.




## GoToSocial recent-commit slice (2026-09-23 through 2026-09-30)

Screened 50 commit subjects on the official Codeberg repository and patch-reviewed the old-status surfacing, expired-poll, incomplete-emoji media, report filtering, follower removal, thumbnail content length, single-address CIDR/IPv6, status stubbing, HTML status-code, and undeliverable-instance-query fixes. The report-filter patch exposed a concrete gap: Unfathomably's Mastodon admin reports endpoint did not accept `unresolved=true` or combine it with `resolved=true`. The controller, OpenAPI query schema, and regression coverage now implement this without changing the existing no-filter behavior.

Existing `QuestionValidator` maps remote `endTime` to `closed` before poll rendering; `InetHelper.parse_cidr/1` already uses /32 for IPv4 and /128 for IPv6 single addresses; and `/api/v1/accounts/:id/remove_from_followers` already exists. Those peer changes need no duplicate port. The old-status surfacing and media-processing patches require separate behavior review before adaptation; commit-title screening alone is not proof that they are fixed or transferable. This matrix audit remains open.
## GoToSocial media cleanup follow-up

Patch-reviewed GoToSocial's remote-media cleanup index change (f54638159578), timeline-cache clearing (9ab4bfddfad0), poll-close zero-time guard (fc2edbbeec1c), and disabled-directory navigation (02747a13a747). The GoToSocial index targets its dedicated media tables, so it is not a direct migration for Unfathomably's JSONB attachment objects. The FE directory link and route are already capability-gated, and the BE normalizes remote poll endTime to closed.

The media-cleanup comparison did reveal a local safety defect: AttachmentsCleanupWorker selected the first object with a matching URL before checking actor/name ownership. The worker now only selects matching owned attachment objects for deletion; an object belonging to another actor is left intact even if a deleted post embeds its URL. A regression test covers that borrowed-media case. The large-object-table query itself still merits a separate measured index/query review rather than a blind port of GoToSocial's table-specific index.

## Late-September Ghost, Misskey, and Bonfire slice

Screened 29 Ghost ActivityPub, 12 Misskey, and 14 Bonfire Social commit subjects
from September 26-30. This is title screening, not patch-level disposition of
every changed file. The Manyfold API returned a full 100-commit first page in
this window and still requires paginated review.

[Misskey's request-target query fix](https://github.com/misskey-dev/misskey/commit/7c9c38c04a85)
prompted an outgoing-signature comparison. Object fetches and follower
synchronization already sign the query, but the ActivityPub publisher signed
only its path argument for query-bearing inboxes. The publisher now includes
the query in the signed target and has a regression case. Qualification and HA
deployment remain pending at this checkpoint.

A later edge-case comparison found that object fetches dropped an explicitly
empty query delimiter (`/object?`) from the signed request target. The fetch
helper now preserves it, matching the already-correct publisher path, with a
focused regression test. The legacy inbound path-only signature fallback is
retained for peers that require it.

[Ghost's actor Update ownership guard](https://github.com/TryGhost/ActivityPub/commit/7291ab1bbaef)
is already represented in the remote Update validator: actor-profile updates
require the Update actor to match the stored actor AP ID. Ghost's custom
WebFinger handle discovery commit also introduces dual-domain block semantics;
that larger identity and moderation change remains open rather than being
treated as a safe rename of existing actor-host identities.

[WordPress's blog-actor outbox fix](https://github.com/Automattic/wordpress-activitypub/pull/3188)
addresses its PHP user-ID-zero collision. Our outbox controller passes a user
struct or nil to the visibility-aware fetch, so that exact bypass does not
transfer. A broader anonymous-outbox privacy regression remains worthwhile;
this comparison alone is not a complete disclosure audit.

### Request-target qualification and rollout

The query-bearing inbox regression passed in an isolated checkout against the
writable `pleroma_discovery_test` database. The complete publisher test file
passed 53 tests, and both changed Elixir files passed `mix format
--check-formatted`. The publisher source was compiled and rolled from social-b
to social-a with one node drained at a time; both nodes and the public route
were ready afterward. The original publisher source is backed up on each node
as `/opt/pleroma/.codex-backups/publisher-20260930-query-signature.ex`.

### September 30 continuation: Manyfold and quote authorization

- Manyfold: screened all 105 Sep 26-30 commits. Patch-reviewed db0b003a7f3b (Ruby ActiveJob uniqueness dependency replacement); no direct Oban port. c6e8f1e82c21 is WSL documentation. Earlier Manyfold history remains outside this bounded pass.
- WordPress quote lifecycle: the existing remote grant worker could validate a quote against an earlier target and then accept it after the object changed. The BE transition now checks the live quote-target binding under its ledger lock and treats a missing ledger row as stale. Regression cases cover both conditions.
- Full quote retargeting, including count transfer, a new request, and revocation of an old local grant, remains open. Do not mark WordPress quote editing complete from this safety patch.

### WordPress ActivityPub September 26-30 follow-up

- Screened all 24 commits in this five-day window. Patch-reviewed d41c85520bc7 (withdrawn quote handshake), 4a8320de0e74 (WebP avatar cache naming), f526c581ee3b (unified rate-limit responses), and d7ea1855344f (feed route preloading).
- The WebP duplicate-download defect does not directly map to this BE: remote images use the signed reverse proxy rather than a renamed local avatar cache, and local upload filters finish before publication. No synthetic avatar-cache fix was added.
- Ported the safe response subset of f526c581ee3b: 429 responses now include RateLimit-Limit, RateLimit-Remaining, and RateLimit-Reset alongside Retry-After and private no-store. Successful public feeds do not gain per-caller headers because doing so would remove their shared-cache benefit.
- WordPress d41c85520bc7 confirms that removing a quote and later re-adding the same target must initiate a fresh handshake. Local quote withdrawal currently clears mirrored state but retains its unique ledger row; full reset/re-request handling remains open. Feed route preloading was reviewed but not ported without a matching FE route-state contract.

## Pixelfed follow-up, September 24-30, 2026

- Screened 304 commits in the bounded Pixelfed window. Patch-reviewed the private-follow backfill guard (75a85ea47522), original-author block filtering on boosts (29ec0e873908), pinned-status visibility guard (0be36f758f5d), blocked-mention suppression (48ba7e537026), delivery success memo refresh (1975cba5fc34), and separation of NodeInfo cooldown from delivery backoff (85076062473b). The corresponding local outbox backfill checks for an accepted follow, while pinned items use the shared visibility query and blocked mentions are filtered before notification insertion.
- The cooldown separation exposed a related local defect: a failed RSS document fetch recorded a generic host failure and could affect ActivityPub delivery to other actors on the same host. The RSS fetch path now leaves host delivery health unchanged while returning the feed error to its logging ingest worker. Source: https://github.com/pixelfed/pixelfed/commit/85076062473b.

## GoToSocial and Mastodon, September 24-30, 2026

- GoToSocial's Codeberg API ignored date filters. Checking the commit dates
  narrowed this window to one Go dependency update (`34ba880e64be`), with no
  direct Elixir or TypeScript port. The July outbox recency change is a later
  targeted candidate, not a commit from this window.
- Mastodon: title-screened 90 commits and patch-reviewed 14. The FE already
  prevents post navigation during text selection and explains invalid compose
  submissions. Its malformed WebFinger subject fix prompted an additional
  local guard against invalid remote subject authorities and ports.
- Ported the Safari tooltip click-dismissal behavior while preserving the
  wrapped control's action. The lazy hashtag-action lookup was already present.
- Did not port Bloom-filter account-Delete recipient pruning: its safe behavior
  depends on signed actor discovery and complete reach tracking. Mastodon's
  reported-status soft deletion also differs from our delete-worker/report
  representation. Its SSO-only API-signup guard has no equivalent configured
  registration mode here; our shared registration path checks whether ordinary
  registration is open.
- Do not equate title screening with patch-level review of all 90 commits.

## WordPress ActivityPub follow-up, September 24-30, 2026

- Title-screened 35 commits. The September 24 inbox/outbox patch identified
  two separate concerns: our ActivityPub read and delivery views already omit
  nested `bto` and `bcc`, with a collection regression test; a malformed
  per-inbox Oban payload still deserved explicit terminal cancellation before
  delivery, which this batch adds.
- Patch-reviewed the September 25 read-scope change (`1f5ebab6c230`): the
  ActivityPub client-scopes plug already requires `read` on authenticated GET
  paths and marks owner responses `private, no-store`; the response-cache plug
  also bypasses shared caching for signed or authenticated fetches.
- Patch-reviewed the September 25 outbox-write change (`24b06ea28bbe`): its
  WordPress blog-actor capability rules do not map directly to our actor model.
  A separate per-action C2S authorization comparison remains open; a title or
  platform-level similarity is not evidence that every action is covered.
- Patch-reviewed the September 25 quote-consent change (`9b0615f18104`): our
  QuoteRequest validator binds actor, quote, target, and recipient, while the
  quote-authorization worker verifies the grant issuer, origin, target, and
  interacting object before acceptance. Existing quote state tests cover
  target changes and withdrawal. No transplant was warranted from that patch.
- Patch-reviewed the September 25 OAuth consent change (`d5c4a2198245`): our
  loopback callback matcher already limits port variation to literal loopback
  addresses and preserves path and query. Follow-up comparison found that
  public app registration accepted dangerous callback schemes and Phoenix's
  external redirect does not filter them. App changesets and redirect matching
  now reject those schemes without excluding native-app callbacks. The legacy
  token shortcut and registered-URI error fallbacks also guard their redirect
  destinations; focused tests cover new and previously stored app records.

## BookWyrm and Ghost follow-up, September 23-30, 2026

- Title-screened 12 BookWyrm commits and patch-reviewed the data-quality
  (`#4194`) and work/edition (`#4169`) changes. Our ISBN helper already checks
  length and check digits, reading discovery suppresses malformed ISBNs as
  identifiers, and its UI links an edition to its parent work while keeping
  shelf controls off bare works. BookWyrm's new administrator data-problems
  view remains a separate product idea, not a completed local feature.
- Title-screened 34 Ghost ActivityPub commits and patch-reviewed custom-handle
  discovery (`a13451005deb`), actor-owned profile Updates (`7291ab1bbaef`),
  and Ghost identity-token key rotation (`45bb68e91567`). Our Update validator
  already rejects an actor editing another actor's profile, including a
  same-domain regression test. Ghost's signing-key change is for its own JWT
  identity-token boundary, not ActivityPub HTTP signatures.
- Ghost's custom WebFinger host patch is a candidate for a separate source
  comparison: it verifies a claimed alternate handle with a second WebFinger
  lookup against the claimed domain and avoids replacing a verified stored
  handle on transient lookup failure. Do not display or persist an alternate
  handle based only on an actor's self-asserted subject.

## BookWyrm and NodeBB, September 24-30, 2026

- Screened all 4 BookWyrm commits in this bounded window. Patch-reviewed the data-quality split (3c92253d7fba), work-versus-edition editor (56950560c994), and the empty-action guard (3988c8767b84). The local ISBN module already validates ISBN-10/13 check digits, the shelf entry sanitizes invalid identifiers, and the review composer works with existing books rather than editing work/edition catalogue records. No direct port was justified. Sources: https://github.com/bookwyrm-social/bookwyrm/commit/3c92253d7fba4537f56529171d1f980594de0eac and https://github.com/bookwyrm-social/bookwyrm/commit/56950560c9942efc139879fa90a32c82de809353.
- Screened all 27 NodeBB commits in this bounded window. Patch-reviewed stale chat-member push cache invalidation (3e53f1ae0f2a), removal of members after room-access changes (6cdb54b9b250), quote-tooltip privilege gating (62a7c611da6f), HTTP-status-based reauthentication (2ceb292f7da0), old avatar paths (043e173df618), missing attachments (85a9892c937a), moderator ID type normalization (87f90bb374e6), and TLS-dispatcher selection (1976827b1ad3). The FE already retains response.status in HTTPError and uses that status for login redirection; NodeBB's room cache and category queue mechanisms are not shared by this codebase. No direct port was justified. Sources: https://github.com/NodeBB/NodeBB/commit/2ceb292f7da0 and https://github.com/NodeBB/NodeBB/commit/3e53f1ae0f2a.
- The previously implemented rate-limit response-header patch passed 12 focused tests (3 tagged exclusions), passed format checking, and was deployed to both social-a and social-b using drain, compile, restart, readiness, and source-hash checks. This is a deployment disposition, not a new finding from the BookWyrm/NodeBB slice.
