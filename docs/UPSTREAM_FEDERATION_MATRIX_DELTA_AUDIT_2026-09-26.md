# Upstream federation matrix delta audit, 2026-09-26

## Scope

This checkpoint continues the September 19 review. The 53 matrix source heads
were compared again, but head comparison is not patch-level review. The rows
below record only commits inspected against current Unfathomably source. Other
new commits and unresolved rows remain in scope for the continuing audit.

Source heads alone do not establish qualification or deployment. Each change
must be qualified and deployed through its own BE or FE release path.

## Current status, 2026-09-28

### 2026-09-28 Fedify separate-key ownership lesson

Fedify 2.3.8 rejects key documents that claim an actor as owner without the
actor document linking back to the key. Unfathomably's legacy shared-key path
already restricted the key and claimed actor to one HTTPS origin, but did not
require that reciprocal actor reference. The path now fetches the bounded
canonical actor document and accepts the key only when its `publicKey`,
`verificationMethod`, or `assertionMethod` names the key URL. This is an
adaptation of the trust-boundary lesson, not a claim that Unfathomably uses
Fedify or had the same cross-origin CVE.

The later rollout records supersede historical "source-only" and "not yet
deployed" wording below. The NodeBB actor-document Accept lookup and its
regression tests were qualified (13 focused tests and a warning-clean production
compile) and deployed to both social nodes. The live BE trees matched the
canonical source at that checkpoint. No additional lookup repair is recorded as
pending in the continuity ledger.

On 2026-09-28, the focused actor-document Accept suite passed 6/6 in the
isolated qualification tree. The canonical implementation and test files are
byte-identical on social-a and social-b. No further lookup repair or BE
deployment was needed for this item.

### 2026-09-28 Fedify signed-fetch redirect policy

Fedify's CVE-2026-77632 showed how a signed document fetch can reach a private
address through a redirect when only the initial URL is checked. Unfathomably's
Gun/Finch HTTP path already applies its public-address middleware on redirect
hops. The federation and rich-media pools now force that policy on rather than
accepting an inherited `public_only: false` override. The HTTP regression test
uses a public-to-loopback redirect and fails if the private adapter call occurs.
This is a defense-in-depth adaptation, not a claim that Unfathomably uses
Fedify or had the same CVE.

### 2026-09-28 Hollo generic-media thumbnail adaptation

Hollo 0.9.2 recovers usable media that remote servers label as an octet stream.
Unfathomably already sniffs generic types on signed media-proxy GET requests,
but preview selection starts with a HEAD response and therefore had no bytes
to sniff. Supported image and video filename types now select the existing
bounded thumbnail decoders when HEAD reports a generic type. Unknown and
unsupported types still use the existing signed-media fallback.

### 2026-09-28 BookWyrm shelf workflow adaptation

BookWyrm's shelf view offers sorting by bibliographic and reading dates.
Unfathomably already had quiet shelf storage, filtering, search, and bounded
rendering, but no reader-controlled ordering. FE Books libraries now sort the
complete returned shelf set by title, author, update time, start date, or
finish date. No BE schema or shelf mutation is involved.

Official source heads are reachable for 51 of the 53 matrix units. Funkwhale
and FediGroups still need authoritative head access. This is head screening,
not a completed patch-level review. In the September 21-28 window, the
PeerTube head had no commits; BookWyrm had 19, Ghost ActivityPub 8, Lemmy 2,
and Fedify 76 commit metadata entries. Selected patches were reviewed, not
all 105 changed-commit diffs.

Recent Fedify security changes prompted a local boundary check. The BE
already limits WebFinger discovery responses to 1 MiB, limits inbound request
bodies through Plug's 16 MB parser cap, and sends outbound ActivityPub posts
with public-only destination checks and redirects disabled. Actor-inline
verification methods are checked against their actor's controller or owner.
These observations do not close the separate-key-document ownership audit;
the complete key-resolution path and a forged-owner regression still need
proof before claiming parity with Fedify's fix. BookWyrm's retry-safe Follow
decision lesson is already reflected in deterministic local Accept/Reject
activity IDs. None of these covered paths required a new source change or
deployment in this checkpoint.

Mastodon `6511e595ec` surfaced a notification-page discovery gap. The FE
already held pending follow requests in its account list, but notifications
did not link to them and refreshed that list only for locked accounts during
startup. The FE now refreshes requests on entering notifications and shows a
compact shortcut only when requests are present. It does not present the
loaded page length as a precise total. Qualification and rollout belong to
the FE release checkpoint, not to the head-screening count above.

NeoDB `ab72b65210` exposed PostgreSQL-rejected JSON values in fetched remote
metadata. Our ActivityPub fetch decoder already rejects NUL-containing trees
before persistence, and the signed inbox rejects them before queueing. The
remote-fetch worker did not classify the resulting `:invalid_json_value` as
terminal, so it retried the same object. That worker now cancels this
deterministic result; its regression test does not require a live peer.

## Commit dispositions

### BookWyrm, September 20-28

The official repository returned 22 commits in this window. All titles were
screened, and five selected diffs were inspected. The Open Library search URL
correction in [`93a6eb9`](https://github.com/bookwyrm-social/bookwyrm/commit/93a6eb99f7)
and its data migration in [`59ddf85`](https://github.com/bookwyrm-social/bookwyrm/commit/59ddf85130)
are already covered by `NativeCatalog.fetch_open_library/1`, which requests
`https://openlibrary.org/search.json` directly rather than storing a connector
URL. No source change is needed for that endpoint correction.

Book creation [`53f663a`](https://github.com/bookwyrm-social/bookwyrm/commit/53f663aa03),
stale follow-request deletion [`7c86c75`](https://github.com/bookwyrm-social/bookwyrm/commit/7c86c75bba),
and the admin data-problems view [`ac756ce`](https://github.com/bookwyrm-social/bookwyrm/commit/ac756ce277)
remain open for workflow-level comparison. Their patches fix BookWyrm-specific
form state, redirect handling, and relational ISBN/merge administration; the
local book create, follow-request, and catalogue-quality paths have not yet
been proven equivalent by this review.

| Source commit | Disposition | Local evidence or follow-up |
| --- | --- | --- |
| [Mastodon `0d41325`](https://github.com/mastodon/mastodon/commit/0d41325719), normalize submitted email addresses in rate limits | Adapted, qualified, and deployed on 2026-09-28. | The confirmation-resend target limiter now case-folds the cast email and nickname parameters only while choosing its bucket, then restores the original values before account lookup. The focused controller suite passed 20/20, the production compile was warning-clean, and both social nodes returned ready after rollout. The existing per-IP limiter remains in place. |
| [Mastodon `f109aef`](https://github.com/mastodon/mastodon/commit/f109aef701), block API signup in SSO-only mode | No direct code port from the inspected route. | `MastodonAPI.AccountController.create/2` calls `TwitterAPI.register_user/2`, which checks `:registrations_open` and otherwise requires a valid invite. Mastodon's `SSO_ACCOUNT_SIGN_UP` policy is not a known local route setting; if an SSO-only mode is added, its gate must also cover this API route. |
| [Mastodon `bf9bd1d`](https://github.com/mastodon/mastodon/commit/bf9bd1dc7a), remove deleted accounts from featured collections | No matching join table in the inspected local schema. | Local pinned objects are stored on the user record; the Mastodon `collection_items` deletion path has no direct equivalent. This does not prove every group-featured edge case is covered. |
| [Mastodon `3e5c4f1`](https://github.com/mastodon/mastodon/commit/3e5c4f1640), delete preview-card status joins on account deletion | No matching join table in the inspected local schema. | Local `rich_media_card` rows are keyed by URL hash rather than linked through `PreviewCardsStatus`; user deletion runs through `DeleteWorker` and `User.perform(:delete, user)`. Rich-media cache retention remains a separate janitor audit, not proven by this comparison. |
| [Mastodon `b6b52b9`](https://github.com/mastodon/mastodon/commit/b6b52b92c7), clear profile image descriptions on account deletion | The exact storage gap is absent; an adjacent local purge gap was fixed in source. | Avatar and banner descriptions are nested in attachment maps that `User.purge_user_changeset/1` already empties. The same changeset still retained birthday, location, identity proofs, and actor-extension metadata, so those fields are now cleared. The full user test module passed 215/215, formatting and production compilation were clean, and both social nodes returned ready after the 2026-09-28 rollout. |
| [WordPress ActivityPub `9b0615f`](https://github.com/Automattic/wordpress-activitypub/commit/9b0615f181046497885bc374e59d8f9e0eab600d), quote-consent handshake | Mostly already present; adopted a stricter authorization-origin check. | `QuoteRequestValidator` binds the request actor to the quoting object, and `QuoteAuthorization` checks Accept/Reject actors and verifies remote grants. `QuotePolicy.same_origin?/2` now also compares schemes and rejects URI userinfo. |
| [WordPress ActivityPub `4f8babf`](https://github.com/Automattic/wordpress-activitypub/commit/4f8babf2bf29799d86c4304aab3a125c9e518331), federated quote block | Backend protocol and per-post FE controls exist; request discovery and quote-retarget lifecycle remain open. | `QuoteAuthorization` handles requests and grants, while `quote-authorization-controls.tsx` provides approve, reject, and revoke actions on the quote status. The FE detail view now validates quote fallback and backend local-reference links instead of rendering a raw remote-provided href. Approval must stay bound to the quoted URL; a full retarget edit still needs a separate ledger and grant transition design. |
| [Pixelfed `13ea2e6`](https://github.com/pixelfed/pixelfed/commit/13ea2e6486573474396ee2c1b536cb9aae800dc2), atomic reply counts | Already covered. | `Object.increase_replies_count/1` and `decrease_replies_count/1` update the JSONB counter in SQL rather than saving a stale object snapshot. |
| [Pixelfed `75a85ea`](https://github.com/pixelfed/pixelfed/commit/75a85ea47522b3279b84b868f7d00570ca96a4fc), private follow backfill | Adapted an explicit accepted-follow guard; downstream visibility remains open. | `ActorOutboxBackfillWorker.perform/1` now requires `FollowingRelationship` state `:follow_accept` before scheduling remote fetches. Confirm that the normal fetch and visibility path cannot expose private outbox items to other users. |
| [Pixelfed `063631a`](https://github.com/pixelfed/pixelfed/commit/063631a4e0a72049dbc0cb9f3958b29bb611d8fe), preserve crawlable opt-out | Already covered. | `AccountController` uses `Maps.put_if_present` independently for `locked`, `discoverable`, and `indexable`; an omitted setting is not reset. |
| [Pixelfed `626db15`](https://github.com/pixelfed/pixelfed/commit/626db158a4304b91482cd51d5f1078f53bc3061a), hashtag-follow cap | Adapted. | `User.HashtagFollow.new/2` now serializes admission per user, permits existing follows, and caps new follows at 200. `TagController.follow/2` returns a client error at the cap. |
| [Pixelfed `2b9f0e4`](https://github.com/pixelfed/pixelfed/commit/2b9f0e438cbcda736bbb882b0a377ae0e82c48e4), disabled account search | Already covered. | `User.Search` applies `filter_deactivated_users/1` to the assembled search query. |
| [Discourse `7796f96`](https://github.com/discourse/discourse/commit/7796f96049848d6ebc3c35d16c1df0780356af5), category authorization on post edit | The corresponding edit path is covered. | `CommonAPI.make_update_data/3` overwrites client-supplied visibility, group IDs, and reply parent with values from the stored object. |
| [Discourse `49ef283`](https://github.com/discourse/discourse/commit/49ef283b6d0ffb1c65dabcf70481b65d05b74e5d), queued-reply review scope | No direct Discourse-style queued category review has been identified; leave open until group moderation queue paths are inspected. | `ActivityDraft` derives replied-to group IDs from the stored parent, but this alone does not prove every moderation queue uses the parent group as its authority. |
| [NeoDB `2992a85`](https://github.com/neodb-social/neodb/commit/2992a85d26d03472a402e391fd5716991f3222dc), four-digit catalogue year | Upstream index-format issue, not a local integer overflow. | `NativeDiscovery.fetch_neodb_catalog/4` forwards the search query to NeoDB rather than multiplying a year into a local date index. Older NeoDB providers may still fail on malformed year input. |

## Additional patch-level dispositions

| Upstream commit | Disposition | Local evidence |
| --- | --- | --- |
| [NeoDB `8d46ae8`](https://github.com/neodb-social/neodb/commit/8d46ae83f84ab41ea4de646cb05cdd3a3b0e8b09) | Adapted in FE source, not yet qualified or deployed. | The BE default scrubber already permits lists, blockquotes, and code blocks. FE `Markup` now uses a block-safe container, and timeline code wraps rather than breaking every character. |
| [NeoDB `b72ea1c`](https://github.com/neodb-social/neodb/commit/b72ea1c82f11f44f7f10d1545c3859a598be1154) and [`a1335c2`](https://github.com/neodb-social/neodb/commit/a1335c2ed0d65e2c46963eefd262fbae1f3031da) | Not directly portable. | These repair NeoDB's separate Takahe identity and NeoDB mirror tables. Unfathomably has no corresponding mirror pair; merging users by a reused handle would risk assigning data to the wrong actor. |
| [NodeBB `62a7c61`](https://github.com/NodeBB/NodeBB/commit/62a7c611da6f684bb71d8b49e2799516977244c1) | No equivalent listener to repair. | The FE has no document-level `selectionchange` quote-tooltip listener that can survive a route change. Its selection reads are confined to the compose editor. |
| [Pixelfed `52762e6`](https://github.com/pixelfed/pixelfed/commit/52762e6bdc636866d3d32a428c7f6a6cceeb3bf8) | Already covered. | `FollowingRelationship.after_update/3` invalidates both actor caches and refreshes both counters after a follow request becomes accepted. |
| [Pixelfed `6fb6496`](https://github.com/pixelfed/pixelfed/commit/6fb64968fb6eb25df3e5759e0159fb5f5acf56fb) | No existing-media reimport path to patch. | `StealEmojiWorker` skips installed shortcodes and writes a new file through a temporary path; it does not delete the old media before fetching a replacement. Its shortcode key is global, not `(shortcode, domain)`. |
| [WordPress ActivityPub `286cd48`](https://github.com/Automattic/wordpress-activitypub/commit/286cd4855fa6b8a364567110e146e80c241dbd2a) | Partial adaptation in BE source; seek support remains open. | Outbox pagination now ignores unknown query keys, malformed follower/following page values return client errors, and relationship pages fetch only their SQL slice. The SWICG seek endpoint is not implemented. |
| [Discourse `b3b4111`](https://github.com/discourse/discourse/commit/b3b4111b252c898ab64b017db3cfdcb8f48169c0) | Adapted for Worlds object URLs in BE source; not yet qualified or deployed. | Successful contained fetches now bind a bounded same-host human URL to the canonical stored object for seven days. Alias lookups still pass through status visibility or public-resource checks. General embedded-comment lookup remains outside this adaptation. |

## Collection seek and quote-grant follow-up

- WordPress ActivityPub `286cd4855fa6b8a364567110e146e80c241dbd2a` adds
  `seekItem` discovery and a temporary redirect to the page containing an item.
  It only redirects after the collection's own membership and visibility query
  accepts that item; missing and unauthorized membership both return 404.
  Unfathomably's collection endpoints use several pagination shapes, so this
  needs a per-collection implementation with matching ordering and access
  rules, not a generic lookup of an object's URL. No seek endpoint is claimed
  or deployed by this audit.
- Pixelfed `97d212685a435562314fc50b4a9faec36026f307` keeps revoked quote
  grants as deny records and sends `Delete{QuoteAuthorization}` when a quoted
  post is deleted, including to a quoter who does not follow the quoted actor.
  Unfathomably has persisted revoked states and explicit per-quote revocation,
  but target-post deletion fanout needs a separate lifecycle audit before we
  can claim this case. The same Pixelfed patch compares origin hosts without
  case sensitivity; check that boundary in our quote-request validation.

## September matrix comparisons: deletion, signatures, model ownership, and fetches

- Pixelfed `fbd5726d40a3ce3a906438b1b5de8b96162b8984` fixes account
  deletion that skipped rows under offset pagination. Unfathomably's
  `User.delete_user_activities/1` uses `Repo.chunk_stream/3`, whose next batch
  is selected by increasing activity ID, so this failure mode is covered.
- XWiki ActivityPub `e1d2ae3ad7417feaa2650069e04c8d4b9f48ce99` signs with
  the actor's advertised public-key ID. Unfathomably advertises `#main-key`
  and uses that same ID in its legacy and RFC 9421 outbound signers.
- Manyfold `34695692` and `5fe347a2` restrict assignment of uploaded models
  to creators and collections the user may edit. Our current local model
  publisher derives its model actor and attributed creator from the
  authenticated owner; it exposes no client-provided creator or collection
  association, so there is no equivalent assignment to tighten yet.
- Mbin `565a8db91b6849734ea1d5a656b2e1793a08b848` restricts user-content
  HTTP fetches from private networks. Our rich-media helper requests
  `public_only: true`, and the HTTP wrapper enforces it for both federation
  and rich-media pools. Other nonstandard fetch paths remain a separate audit
  surface; this note does not claim a universal SSRF audit.
- NodeBB `2ceb292f7da089996d040a503dce27c79aba7bd0` uses HTTP 401 status
  instead of translated error text for reauthentication. Our FE `HTTPError`
  preserves the response status and its Redux error middleware already checks
  `401` numerically. The same client review found and repaired XHR upload
  transport-failure handling in the FE source.

## Qualified security checks
### Fedify NodeInfo SSRF advisory (CVE-2026-62857)

- Source: https://github.com/fedify-dev/fedify/discussions/954
- Finding: remote instance metadata refresh fetched both the well-known
  document and its advertised NodeInfo URL without opting into the existing
  public-address HTTP policy.
- Implemented: both requests now require `public_only`, which checks each
  redirect hop and pins Gun connections to validated addresses. Added focused
  tests for a private advertised URL and a private redirect. The full instance
  metadata test module passed 22/22 on 2026-09-28. Canonical source and test
  hashes match both live social nodes; no redeployment was needed in this pass.

## Next checks

- Hollo issue #498 / 0.9.2 media-proxy repair: upstream encountered valid
  media labeled `application/octet-stream` or `binary/octet-stream`. The local
  reverse proxy already sniffs the former; extended the same bounded image
  detector to the latter and added a PNG regression case. Source-only; live
  behavior and qualification remain unverified.

- Hollo 0.10.0 attachment-order and 0.9.6 alt-text findings: confirmed the
  CommonAPI create helper iterates `media_ids` in request order. Found and
  repaired an adjacent descriptions-input defect that could raise on malformed
  JSON or erase uploaded alt text when a partial map omits an ID. Focused
  regression cases added; source-only, not yet qualified or deployed.

- BookWyrm PR #4134 (2026-09-07): reviewed the series URL regex, unauthenticated
  series page, and Django error-status repairs. These are BookWyrm-specific
  routes and views, not an observed defect in Unfathomably's generic native
  object routing; no source change copied.
- WordPress ActivityPub PR #3621 (2026-08-05): reviewed Public-only shared-inbox
  Deletes. Unfathomably's signed shared inbox enqueues the document directly
  through Federator and ReceiverWorker, without a recipient loop gating Delete
  dispatch; the WordPress failure mode is not present in that path.
- WordPress ActivityPub PR #3618 (2026-08-05): reviewed its per-actor avatar
  cache-directory move race. The repair targets WordPress's filesystem cache
  lifecycle; no equivalent actor-directory move was identified in this pass.
- WordPress ActivityPub PR #3643 (2026-08-11): reviewed the saved-versus-edited
  WordPress post date used by its editor visibility default. Its editor state
  and age-based non-federation rule are not Unfathomably behavior.
- WordPress's wrapped-activity authentication pattern prompted a source trace:
  GroupActivityVerifier fetches an inner activity authored by another actor
  from its canonical ID and checks exact ID, actor, type, and origin before
  dispatch. No unverified cross-actor inline mutation was found in that path.

- NeoDB `7bbd815`: implemented a narrow XRD fallback for JSON-labeled
  WebFinger responses and added a regression case. Source-only; qualification
  and deployment remain pending.

1. Qualify downstream visibility for fetched private outbox items and inspect
   the authority used for queued group moderation.
2. Add a discoverable pending-quote workflow for quoted authors. Existing
   per-post approval controls do not by themselves surface new requests.
3. Continue patch-level review of the remaining changed matrix sources. The
   53-source head comparison does not complete that work.

## Late September continuation: Manyfold, Ghost, and key ownership

- An earlier pass screened 101 Manyfold commits dated September 1-25. A
  September 26 API inventory now contains 372 commits for September 1-26;
  their non-merge, non-bump titles were screened, not all 372 diffs. The selected
  [file-conversion authorization fix](https://github.com/manyfold3d/manyfold/commit/31e2b7f733e5),
  [iframe sandbox fix](https://github.com/manyfold3d/manyfold/commit/a5f64a61629a),
  and creator/collection ownership fixes do not map directly to our read-only,
  explicit-action model viewer. Manyfold's current model-file controller still
  serves a format-specific file response from its model-file page route, so the
  local preview resolver's format suffix is not rejected on that basis. The
  comparison did uncover a local URL-boundary gap: the resolver accepted
  credential-bearing URLs with the same scheme, host, and port. It now rejects
  userinfo in both actor IDs and file links; a focused regression case was
  added. These changes have not been qualified or deployed.
- Screened the 42 Ghost ActivityPub commits dated September 1-24. Its only
  application behavior change in that range, future-dated feed exclusion
  `76bc77e`, was already dispositioned above. Recent Fedify dependency bumps
  warrant their own security review rather than a Ghost-specific code port.
- [Fedify 2.3.8](https://fedify.dev/changelog) fixed accepting a signing key's
  self-asserted owner without verifying that the claimed actor links back to
  the key. The local request plug checks the verified signer against the
  activity actor, and tests cover cross-origin actor hints and actor-controlled
  Ed25519 methods. Those tests are not a complete proof for every separate-key
  document and shared-key path. Key-owner binding remains an open security
  audit item; no broad signature acceptance change is claimed here. Fedify's
  decompressed document-size limits also call for a separate review of our
  nonstandard document loaders.
- [WordPress ActivityPub `b3c559f`](https://github.com/Automattic/wordpress-activitypub/commit/b3c559ff4318)
  verifies move targets before publishing. Our inbound handler already checks
  the destination's `alsoKnownAs` link. It now also rejects a self-targeting
  Move even if an actor lists itself as an alias; a regression case was added.
  Outbound move queuing and follower fanout still need a separate review.
- [NeoDB `9ae4308`](https://github.com/neodb-social/neodb/commit/9ae4308c1755)
  treats a Note summary as a title in its own UI. The local NeoDB activity
  discovery response now prefers Note content over that title as its summary;
  generic status rendering remains a separate FE follow-up. Source-only, not
  qualified or deployed.

### 2026-09-26 continuation: recent peer commits

- PeerTube `Chocobozzz/PeerTube`: the GitHub API returned 52 commits for `since=2026-09-08T00:00:00Z`; all returned titles were screened. Recent non-translation changes centered on release work and Redis/BullMQ resilience. No directly portable federation patch was established in this pass.
- Lemmy `LemmyNet/lemmy`: the GitHub API returned 17 commits for the same cutoff. Reviewed the follower/outbox/inbox origin check (`646f5a0`), Markdown-image IP validation (`99ed9f4`), invite-expiry correction (`e2f8121`), and public-feed rate limit (`ff2103d`). Local invite expiry is correctly oriented, RSS/Atom controllers already use the `:feed` limiter, and the media proxy checks public destinations and uses a public-only outbound fetch. A blanket same-origin collection rule was not copied because this project deliberately supports compatible actors with externally hosted collections. Further signed collection-fetch review remains open.
- NodeBB `NodeBB/NodeBB`: fetched two full 100-commit API pages for the same cutoff; only the first 80 filtered non-chore titles were screened, so this is NOT complete NodeBB coverage. Compared Follow/Undo ID continuity (`7bfcb7c` in Pixelfed), NodeBB's verified-keyId/author-authorization repair (`fc28231`), malformed category-ID moderation bypass (`2be4c5c`), restricted-resource 404 rule (`b5fb06a`), non-array actor tags (`770037e`), and stale selection tooltip (`62a7c61`). Local Follow Undo embeds the stored Follow activity; inspected signature verification and identity mapping use the same request parser and reject duplicate legacy parameters. Remaining NodeBB security candidates require more endpoint-level review. Do not claim broad parity from this narrow comparison.
- Pixelfed `710bdb8` led to a source-only nested-reblog visibility guard in `lib/pleroma/web/mastodon_api/views/status_view.ex` in the preceding turn. It is not tested or deployed.
- GoToSocial, snac2, and Forgejo are Codeberg-hosted. GitHub 404s and browser robots denials are not zero-commit findings. Their current official commit windows remain unreviewed.
- No tests, builds, lint, or deployments were run in this continuation. The matrix audit goal remains active.

### 2026-09-26 continuation: BookWyrm, Manyfold, and qualification

- BookWyrm's GitHub API returned 114 commits for September 1-26. All commit
  titles were screened and four selected diffs were inspected, including
  work-versus-edition forms, book creation, status-interaction visibility,
  and follow-request cleanup. The local reading display already labels the
  book type, but this does not prove equivalent editing workflows. The
  `CommonAPI` favourite/reblog visibility path still needs an end-to-end
  check before claiming parity with BookWyrm's interaction repair.
- Manyfold's September 1-26 API inventory returned 372 commits across four
  pages. Its recent iframe sandbox repair does not map to the local model
  viewer, which parses bounded STL/OBJ geometry after an explicit click and
  does not embed remote files. Its cross-model conversion authorization bug
  has no local conversion endpoint. The local OAuth scope plug already denies
  empty scope requirements and defaults unclassified writes to a write scope.
  These are selected patch dispositions, not a patch-level review of all 372.
- Ghost's future-publication guard does not directly apply to the main local
  timeline, which paginates by local activity ID. The same lesson exposed a
  source-only RSS/Atom ingestion guard: entries with parseable future
  publication dates are skipped until a later poll. This has not been tested.
- The first FE qualification gate stopped on a TypeScript error in
  `status-media.tsx`: an attachment variant without `meta` reaches a preview
  expression that assumes `meta` exists. The FE build did not run, and neither
  social node was changed. Do not deploy the accumulated batch until the
  regression is repaired and qualification resumes.

### 2026-09-27 continuation: NeoDB and recipient shape

- [Mbin `cf95b04`](https://github.com/MbinOrg/mbin/commit/cf95b04400ffa32a17586ee9e2cdc62151d8e4c1)
  repairs PHP's conversion of sparse integer-keyed recipient arrays into JSON
  dictionaries. Elixir recipient lists remain lists after deduplication; no
  equivalent local bug was found from this patch.
- [NeoDB `f3aa15b`](https://github.com/neodb-social/neodb/commit/f3aa15b0b4)
  exposed rich-text maps and legacy encoded descriptions in catalogue metadata.
  Local Worlds cultural discovery now extracts their plain text at the display
  boundary. Focused regression cases were added and the change was qualified
  and deployed, as recorded in the rollout section below.
- Default-branch heads checked since 2026-09-26 for Pleroma, Akkoma,
  Hubzilla, Mbin, snac2, Forgejo, and Mobilizon. The running head screen is
  30 of 53 sources; this does not mean every new commit was patch-reviewed.

### 2026-09-27 NeoDB metadata lookup qualification and rollout

- NeoDB commit [f3aa15b](https://github.com/neodb-social/neodb/commit/f3aa15b0b4) exposed legacy catalogue descriptions stored as rich-text maps or Python-repr strings. Unfathomably now extracts bounded plain text for catalogue discovery while preserving ordinary string descriptions and fallbacks.
- The isolated `NeoDBMetadataText` test passed all four cases on Linux. The production source compiled with `--warnings-as-errors` before deployment and on each node during rollout. No database migration or frontend change was needed.
- The pre-rollout three-way manifest covered 2,459 canonical BE source/test/migration/lock/changelog files. Both live nodes had exactly four intended differences: `CHANGELOG.md`, the new helper and test, and `neo_db_activity_discovery.ex`; there were no unexplained live-only files in that scope.
- The same four-file batch was rolled social-b then social-a with planned drains and scoped backups under `/var/backups/unfathomably/20260927-neo-metadata-social-b` and `/var/backups/unfathomably/20260927-neo-metadata-social-a`. Both services rejoined at `connected_nodes: 2`; public `/`, `/api/v1/instance`, and `/healthz` returned 200; PostgreSQL replication remained streaming with zero replay lag; and both post-restart warning-level service journals were empty.
- This closes only the NeoDB metadata item. The broader 53-source matrix audit remains open: 34 source heads have been screened against the 2026-09-26 boundary, while patch-level review and the remaining 19 heads still require work. Forgejo's seven new commits were title-screened, not patch-reviewed; the authoritative Funkwhale and microblog.pub logs remain inaccessible through the available endpoints. Do not count those as zero-change sources.

### 2026-09-27 continued matrix heads and Forgejo patches

- Head screening against the 2026-09-26 UTC boundary now covers 51 of 53 sources. New zero-commit heads checked: Loops, ActivityRelay, Vervis, FediGroups, Mitra, Postmarks, Lotide, Iceshrimp.NET, Wafrn, ActivityPods, dokieli, ZenPub, mutual-aid.app, Castling.club, Ibis, and Sharkey. Smithereen had two new README-only commits, both patch-reviewed and not applicable to BE or FE behavior.
- Forgejo's `forgejo` branch has eight new commits as of this pass. All eight patches were inspected through Codeberg's `.patch` endpoint. The CodeMirror update, flaky auth test, relative-time TypeScript migration, code suggestions, metadata icon consistency, watcher-count typography, and single-provider OAuth shortcut are forge-specific or lack an equivalent defect in Unfathomably. Commit `295531aa` identified a directly applicable code-block wrapping problem in FE; `src/components/markup.css` now keeps code columns intact and uses its existing horizontal overflow behavior.
- Funkwhale's authoritative GitLab history and microblog.pub's authoritative SourceHut history remain inaccessible through the available endpoints. Neither is counted as a zero-commit source. Head screening is not a claim that every newly found commit in the earlier 34 sources has received patch-level review; the overall matrix audit remains open.

### 2026-09-27 Pixelfed privacy and maintenance pass

- Pixelfed's `29ec0e8739` fanout fix exposed a missing timeline-query guard here: a remote Announce can omit the original author from its audience, so the existing audience-only blocked-boost condition is insufficient. Unfathomably now also checks the joined original object's actor, with a regression shaped like such a remote Announce. This is a source change pending qualification and deployment.
- Pixelfed's accepted-follow backfill guard is already represented by `ActorOutboxBackfillWorker.accepted_follow?/2`; the worker rechecks it before any outbox fetch. Anonymous boost rendering already checks both Announce and original visibility. The recursive import-directory cleanup bug has no matching upload cleanup in the BE source paths inspected here.
- Fedify's ActivityStreams-profile `Accept` update is already present in Unfathomably's ActivityPub accept constants and shared-key fetch header. Its FEP-ef61 portable-actor series is a larger proof-verified identity feature, not a safe header-only backport. The review remains open for that series and the other new source commits.

### 2026-09-27 late NodeBB security comparisons

- [NodeBB `f93507a`](https://github.com/NodeBB/NodeBB/commit/f93507a) checks
  incoming Create/Update object attribution against the sending actor's origin.
  Ordinary status validators here normalize and require a single actor identity;
  custom objects require exact actor authority. Events retain a deliberate
  same-host Group attribution exception for Mobilizon-style service actors.
  No hostname-only check was copied over those stronger or specialized rules.
- [NodeBB `e44d909`](https://github.com/NodeBB/NodeBB/commit/e44d909)
  removes Cookie before queuing a browser request. Our failed-signature retry
  path already removes Cookie and other credential headers and retains only
  HTTP Signature Authorization values. No analogous moderation-queue request
  copy was found in the inspected backend path.
- [NodeBB `2be4c5c`](https://github.com/NodeBB/NodeBB/commit/2be4c5c)
  closes a JavaScript array-as-truthy moderator check. That type coercion is not
  a direct Elixir port; this comparison does not certify every group moderation
  endpoint against malformed identifiers.
- [NodeBB `b5fb06a`](https://github.com/NodeBB/NodeBB/commit/b5fb06a)
  makes restricted resources indistinguishable from missing ones. Status
  history/source and ActivityPub object reads already return not-found on failed
  visibility checks. The static post fallback did expose a cached private
  remote post by redirecting or rendering the app shell; a visibility guard and
  two-route regression case were qualified and deployed on both HA nodes.
  This is not a claim that every read endpoint has been audited.
- WordPress ActivityPub quote retargeting remains open. The current implicit
  update reconciliation only handles an unchanged `quoteUrl`; a complete
  repair must move the authorization record, revoke or invalidate the old
  grant, adjust both target counts, and request or verify permission for the
  new target without publishing an intermediate unauthorized quote.

### 2026-09-27 NeoDB storage boundary and nearby dispositions

- [NeoDB `ab72b6521`](https://github.com/neodb-social/neodb/commit/ab72b6521)
  identified remote JSON containing characters PostgreSQL cannot store. The
  ActivityPub inbox previously queued decoded payloads directly in Oban JSONB;
  signed and failed-signature deliveries could therefore raise before reaching
  a worker. A recursive NUL check now rejects such inbox payloads without
  rewriting signed content. Fetched ActivityPub objects and collections use
  the same check and return an ordinary fetch error. The focused inbox and
  Federator suite passed 131/131 tests, and the isolated production compile
  passed with warnings as errors. One checksum-verified artifact was deployed
  social-b first and then social-a with per-node source backups. Both nodes
  returned healthy, their eight touched files matched, the BEAM cluster link
  re-established, and the public health endpoint returned 200. No warning-level
  service entries appeared in the post-restart check.
- [Pixelfed `2cc3c9b84`](https://github.com/pixelfed/pixelfed/commit/2cc3c9b84)
  fixes NULL reply counters. Local reply increments and decrements already
  coalesce missing counts, so no duplicate patch was made. PostgreSQL's
  `GREATEST` behavior also keeps the local quote decrement safe when its stored
  count is absent.
- [NodeBB `6c82eec27`](https://github.com/NodeBB/NodeBB/commit/6c82eec27)
  handles an upload transform suffix in NodeBB's own path parser. No matching
  local upload-path parser defect was established in this pass.
- The selected head screen is still not a patch-level review of all 53 peers.
  Funkwhale and microblog.pub authoritative commit history remain unresolved.

### 2026-09-27 Pixelfed, quote edits, and NeoDB index cleanup

- [Pixelfed `48ba7e537`](https://github.com/pixelfed/pixelfed/commit/48ba7e537)
  prevents mention notifications from actors blocked by their targets. The
  local shared notification-creation path already rejects those recipients,
  including hidden unread rows, and has corresponding regression coverage.
- WordPress ActivityPub's new federated Quote block was reviewed against
  FEP-044f. The open quote-retarget item is a compatibility limitation, not
  a stale-grant corruption path: local edits reject a changed target and the
  ordinary remote Update field allowlist does not persist one. A complete
  retarget workflow would need fresh consent and count reconciliation; no
  partial grant migration was made here.
- [NeoDB `386c79a68`](https://github.com/neodb-social/neodb/commit/386c79a68)
  removes search documents after their source catalogue row is deleted or
  merged. The analogous local Meilisearch delete job previously cancelled
  when its object row had already been pruned. The backend now supports
  deletion by queued document ID, and non-2xx delete responses no longer
  silently count as success. The focused search and malformed-job suite passed
  17/17 tests, and the isolated production compile passed with warnings as
  errors. A single checksum-verified artifact was deployed social-b first and
  then social-a with per-node source backups. Both nodes returned healthy,
  their seven touched files matched, the BEAM cluster link re-established,
  and the public health endpoint returned 200. Neither service produced a
  warning-level journal entry in the post-restart check.

## microblog.pub source-head reconciliation (2026-09-28; updated 2026-10-18)

On 2026-09-28, the SourceHut web UI returned HTTP 418 and the active `v2`
branch was matched to the maintainer's GitHub mirror at
`9c8693ea555d6363c8e56798df640489fa6b4f44`. On 2026-10-18, the authoritative
SourceHut public commit log and patch endpoints were retrieved directly, so
the mirror is no longer the basis for this source-head disposition. The
authoritative `v2` head remains `9c8693ea555d6363c8e56798df640489fa6b4f44`,
committed 2023-07-14. No 2026 commit is present on that branch; this resolves
head access, not review of the project's full historical commit history.

The head patch changes retry exhaustion from `tries == MAX_RETRIES` to
`tries >= MAX_RETRIES` in incoming and outgoing activity retry helpers, so a
stored retry count above a configured cap cannot escape exhaustion handling.
The analogous local Nostr profile-backfill selection and guard already use
`attempts < max_unhydrated_attempts`; values above the cap are excluded too,
so this patch does not justify a runtime change here.

This advances the source-head census from 51/53 to 52/53. FediGroups remains
the sole source with an unverified repository mapping. The 53-project matrix
inventory is unchanged, and this head-resolution update does not imply that all
52 resolved projects have received patch-level review.

## 2026-09-28 authoritative-host follow-up

- Pleroma: the authoritative [Forgejo develop history](https://git.pleroma.social/pleroma/pleroma/commits/branch/develop) is at `5a4cffbb62b5` (2026-09-24). There is no 2026-09-25 through 2026-09-28 code delta in that branch. The GitHub API 404 was a repository-location mistake, not an audit result.
- Akkoma: the authoritative [Forgejo develop history](https://akkoma.dev/AkkomaGang/akkoma/commits/branch/develop) is at `84a1064549bf` (2026-09-27). The three new commits are release-base-image maintenance, release preparation, and `ba160dc795bc` updating Mint. Akkoma's post-change lockfile resolves Mint `1.10.1`, the same version already in Unfathomably BE's `mix.lock`; no dependency change is needed for this slice.
- GoToSocial: the authoritative [Codeberg history](https://codeberg.org/superseriousbusiness/gotosocial/commits/branch/main) is at `d008c30ca574` (2026-09-17). There is no new commit in the 2026-09-25 through 2026-09-28 slice. The former GitHub URL is not its authoritative repository.
- The Forgejo commit-list APIs did not honor the requested `since` cutoff consistently; these dispositions compare the returned head dates and messages instead of treating the unfiltered result count as a dated count.

## 2026-09-28 BookWyrm and edition identity follow-up

- BookWyrm's recent work-versus-edition editing distinction prompted a check
  of the Open Library metadata lookup used by Worlds books. Open Library's
  search response contains a work and a preferred edition, but that edition
  need not be the one identified by an exact ISBN query. The local lookup now
  uses a matching edition when present, otherwise links to the work, and
  discards results without the requested ISBN. It also rejects malformed
  UTF-8 before trimming the query. Focused regression cases cover both paths.
- This is a selected patch-level disposition, not a full review of BookWyrm's
  September history or the 53-platform matrix. Qualification and deployment
  evidence are tracked separately from this source finding.

<!-- end of UPSTREAM_FEDERATION_MATRIX_DELTA_AUDIT_2026-09-26.md -->

### 2026-09-28 Funkwhale and FediGroups delta review

- Funkwhale's authoritative `develop` repository is GitLab project 17 at
  https://dev.funkwhale.audio/funkwhale/funkwhale. Its 2026-09-20 through
  2026-09-28 window contains 11 commits. Eight non-translation diffs were
  inspected; three Weblate translation subjects were screened only.
- `d7a1e727` limits Funkwhale's own Service actor privacy level. Our actor
  and permission model is different, so copying that branch would not secure
  a corresponding Unfathomably path.
- `685695b5` changes a Python Requests user agent to avoid remote 403s.
  `Pleroma.HTTP.RequestBuilder` already sends the application's own user agent
  unless a caller supplies one. No generic `python-requests` identity is sent.
- `8b439c88` accepts NodeInfo 2.1 discovery links. Our instance discovery
  already recognizes both HTTP and HTTPS schema 2.1 links before 2.0 links.
- `38d3679a` adds Docker's DNS resolver to Funkwhale's nginx S3 proxy;
  social-a/social-b use Caddy and local replicated media, so it does not port.
- `3d2c8aa8`, `64dde65a`, `37f90ae7`, and `be4264bf` change Funkwhale's
  about-page presentation, button radii, and copy. They do not establish an
  Unfathomably defect or a better fit for the configured FE theme.
- The FediGroups harness targets MightyPork's Mastodon-API `group-actor` bot,
  not Guysoft's separate `fedigroup` project. Its `master` head is
  `131a59b3b3` from 2025-06-15, so this delta window has zero new commits.
  Source: https://git.ondrovo.com/MightyPork/group-actor/commits/branch/master.
- This batch changes audit evidence only. It neither qualifies nor deploys
  runtime source; the broader matrix patch review remains in progress.

### 2026-10-18 current-head pass continuation

- Inventory reconciliation: 53 matrix rows, 52 source heads resolved, with
  FediGroups still lacking a verified source mapping. This delta pass screened
  11 of those 52 resolved heads; nine patches were reviewed, while Flohmarkt
  and Forgejo still need authoritative patch retrieval.
- Bonfire commit 7bea2f70f9430e47cd79398591573a703ca319b9 was a
  bonfire_valueflows lockfile revision only; no portable runtime change was
  identified.
- BookWyrm commit 1c11bb8d2360e90b6a1d8d8b99261b2a89e427e8 adds rating to a
  test expectation. The existing FE and BE already handle BookWyrm Rating
  objects; no port was needed.
- Castling.club commit 9425d14be5c78941fbb4d5efecda6ee4dff34eb9 adds a
  one-week package release-age gate among dependency/toolchain updates. FE Yarn
  now applies the equivalent npmMinimalAgeGate: 1w policy.
- Discourse ActivityPub commit 8fb01513a5a427d538aafa6841d494bca98b86de
  changes generated schema ordering and tests, with no runtime behavior
  suitable to port.
- dokieli commit 5ad2cfd6c347f29403cf5f454ac91f12b637f34e adds new-tab links
  without opener isolation. Rather than copying that unsafe pattern, FE links
  now use noopener noreferrer; ESLint enforces the rule, and this pass fixed
  the 26 remaining lint-reported anchors after the initial 13-link repair.
- Friendica commit ec809e9222fd0420b99a86e0f90a6285efa48de1 was test/API
  coverage work without an identified runtime fix to port.
- Gancio commit 79765258b1bd7989a701944a6c8df2b283e2c74f moves application
  actor identifiers from module-load constants to runtime functions. BE actor
  URLs are already computed through runtime endpoint functions; no change was
  needed.
- Funkwhale commit 5a324385ba0007e262ee982b742004908f68d4b0 changes Persian
  locale text only; no backend behavior change was identified.
- microblog.pub commit 9c8693ea555d6363c8e56798df640489fa6b4f44 changes the
  retry-limit comparison from equality to a threshold. Existing Nostr backfill
  bounds already use strict less-than checks, so no duplicate fix was needed.
- Flohmarkt Codeberg head 87ac2c47de3eb2152b48bad1cb87e8b259c3d446 is
  resolved, but patch retrieval timed out; retain it as patch-pending, not as a
  negative review. Forgejo's Codeberg dependency-update head likewise needs its
  exact SHA and patch retrieved before disposition.
- FE qualification: both focused test files passed (24 tests), changed-file
  ESLint passed, and the full strict ESLint gate passed before the final
  one-line propagation fix; changed-file ESLint passed again afterward. No
  build or production deployment was performed. Production deployment remains
  outside this batch while the protected migration handoff is pending.

### 2026-10-18 current-head pass continuation

- The 52 behavior-lane denominator remains intact. The last recorded pass had
  screened 11 of 52 resolved source heads; this continuation additionally
  enumerated recent Fedify and Ghost ActivityPub commits. Commit enumeration is
  not patch-level review, and the incomplete source census is not closed.
- Fedify's recent WebFinger changes reject HTTP 200 JSON values that are not
  JRD objects. The BE parser already returns `:invalid_webfinger` for null,
  arrays, numbers, and strings; added a remote-resolution regression covering
  those shapes rather than duplicating the parser guard.
- Fedify's FEP-7aa9 authentication work confirms that a valid signature alone
  does not authorize a request. Local handling already fetches the collection
  by its ID, checks the returned canonical ID, and requires exactly one
  matching `attributedTo` owner. The actorless path did not bind the request
  activity ID to the verified HTTP signer; it now requires matching HTTP(S)
  origins before inserting the signer as the missing actor, with a signed
  inbox regression for a cross-origin ID.
- Fedify's request-scoped JSON-LD context snapshots, queue replayability,
  queue-size fallback, and worker idempotency changes remain a separate
  patch-level comparison. The merge patch was large and its captured diff was
  truncated; no context-snapshot port or full review is claimed.
- Wanderer commit `13df1839a6614390360cacc9410a0460f115172c` prompted public
  Nominatim pacing and bounded `Retry-After` handling. The local default uses
  the public Nominatim host; its provider change and focused tests are staged,
  unqualified, and not deployed. The lock coordinates requests across Erlang-
  connected nodes; independent BEAM partitions do not share that lock.
- Ghost ActivityPub's recent commit list includes outbound ActivityPub Move
  support, which remains pending patch-level comparison. Mobilizon and Takahē
  API requests in this pass returned no commit rows due unresolved repository
  endpoints; neither is counted as screened.
- The actorless FeatureRequest, Nominatim, and remote WebFinger changes above
  are canonical-source work only. No FE edit, test run, strict lint, build, or
  deployment is claimed in this pass.

### 2026-10-18 continued: exact patch dispositions and inventory reconciliation

- Keep the matrix counts separate: 52 behavior lanes, 51 smoke-script files,
  53 source rows, and 52 resolved source heads. FediGroups remains the one
  unresolved source mapping; it is not a missing behavior lane. The current
  head-screening count remains 11 of 52 resolved heads, with 41 resolved heads
  still unscreened.
- Flohmarkt commits `66d6025ecfdc92292cfd31e486185fee9087241c` and
  `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` are now patch-reviewed. The first
  uses the updated item when generating an edit notification; the second keeps
  the tag-cloud element available when an item has no tags yet. These are
  Flohmarkt's own listing-editing UI details. Our current marketplace surface
  discovers listings and supports contact, but does not edit remote listing
  tags, so neither change has a corresponding local behavior to port.
- Wanderer's current head, `298d3369354862d96bd1f769880a047ca90e2b2e`, removes
  a PocketBase month filter that incorrectly hid notifications for part of the
  year. Our notification storage and query path do not use PocketBase or this
  filter; no change was applicable.
- Forgejo's current head, `0475ce4868b9110dd69c7e4a4f24d37ff5fd1e10`, moves
  its Toastify module and callers from JavaScript to TypeScript and adds typed
  options. The FE already exposes a typed toast contract in `src/toast.tsx`, so
  no port was needed.
- The earlier Wanderer Nominatim commit
  `13df1839a6614390360cacc9410a0460f115172c` is now adapted in canonical BE:
  retain the cluster-wide public-service lock and request timeout, accept
  bounded HTTP-date as well as numeric `Retry-After`, and retry transient
  transport failures within the existing two-retry limit. Focused regression
  cases were added. Together with the prior nine-patch checkpoint, the three
  patch reviews in the intervening continuation, and these four reviews, the
  selected patch-review count is 16; this is not a claim that all commits or
  all 52 heads have been reviewed.
- The focused Mix test command has not reached test execution. The initial
  Windows invocation lacked `uname`; a temporary path alias corrected the
  repository-with-spaces issue, but the available Cygwin compiler cannot link
  the installed Windows OTP `ei.lib`. WSL is not installed. Temporary drive
  mappings were removed, and no dependency or machine configuration was
  changed. Treat the Nominatim change as implemented but unqualified.
- Canonical BE source, regression tests, changelog, and this audit record were
  updated. FE was unchanged. No strict lint, production build, deployment, or
  protected migration/guardian operation is claimed.

## 2026-10-18 FediGroups source-mapping reconciliation
- The 52 behavior-lane denominator remains unchanged. A public candidate repository exists at `guysoft/fedigroup`, but its link to the hosted `fedigroups.social` service is not established; keep the hosted source mapping unverified and do not count the candidate as a resolved hosted head.
- Reviewed candidate head `dffaa991170b2d20929f6a58a6c1898fa351f303` (2023-08-07). It catches `AttributeError` while resolving an individual member inbox so one malformed member does not abort group fanout. No direct patch selected: our publisher handles one inbox per delivery job and cancels malformed inboxes independently. Candidate patch review is not proof of the hosted deployment revision.
- Historical Owncast mismatch resolved 2026-10-20: the earlier comparison found stale 0.2.5 limitation wording in the legacy `pleroma/` copy, but that copy has since been reconciled. The canonical BE and active `pleroma/` smoke scripts now have identical SHA-256 `CE1029A430EF46C6223C3F96ADDCC1DFB4C349CFD0B6E0DABA9EF18C45B29C1C`; their browser drivers also match at `779EC1372F02A72633DF078915356F91E9E2430330714D72B49677AE7B9FADCF`. Both pin the official `owncast/owncast:0.3.0` image and apply the same featured-stream boundary checks. See `docs/UPSTREAM_OWNCAST_RECONCILIATION_2026-10-19.md` for the single canonical decision and release evidence.
- No runtime BE/FE changes, tests, or deployment in this documentation batch. The Ghost Move reliability review remains pending implementation/qualification.

## 2026-10-18 Misskey archive patch applied to user backup export
- Reviewed Misskey commit `6deef71938573db9f3747ad67fc44fbd83865586` (2026-10-17), which consolidates ZIP writing/extraction and adds archive entry-name checks, regular-file checks, no-follow opens, and sequential bounded-memory output.
- Canonical BE already had `Pleroma.SafeZip` with safe-relative-path and file-type checks, but `Pleroma.User.Backup.export/2` bypassed it with direct `:zip.create/3`. Backup exports now use `Pleroma.SafeZip.zip/4`; existing backup export coverage checks the archive contents and SafeZip tests cover unsafe names. This does not claim Misskey's `O_NOFOLLOW` race protection, which the BE wrapper does not currently provide.
- Focused tests were not run in this batch; Windows OTP/Cygwin linker incompatibility is an existing environment blocker. No FE or live-node change.


## Validation correction - Misskey SafeZip integration
- The focused backup/SafeZip test command was invoked but did not reach ExUnit: dependency compilation stopped at erlang.mk because uname is unavailable in this Windows shell. Formatter check passed. No tests or database mutations occurred.

### GoToSocial MFA bypass comparison (2026-10-18 21:38:25 UTC)
- Reviewed GoToSocial v0.22.2 patch b2bf1330c355f19c6f3614d7434c56f8d55aeaf, which closes password-only OAuth token issuance when 2FA is required.
- Local OAuth uses an MFA.Token challenge and calls Token.exchange_token/2 only after a valid TOTP or recovery code. Added an explicit test assertion that the password-grant MFA response has no ccess_token; this is defense-in-depth coverage, not evidence that the prior implementation was vulnerable.
- Focused formatter check passed. The BE test suite was not run: its known Windows dependency build blocker (erlang.mk cannot run uname) is unchanged, and no source test execution is claimed.
- No live deployment, database change, or protected migration/guardian/supervisor operation.

### Evidence-depth correction (2026-10-18 21:38:46 UTC)
- Correction: GoToSocial's 2FA bypass was identified from v0.22.2 release notes and the commit SHA, not from a source diff. The upstream patch remains release-note-reviewed, not patch-reviewed. Local MFA source/test comparison indicates the same bypass is already prevented, and the new test assertion is defense-in-depth only.

### Diaspora latest-head review (2026-10-18 21:40:39 UTC)
- Official diaspora/diaspora head 96527862dc1ba2e5b95c4196efb0d1f0cc4b6e5 (2026-07-28) merges the Zeitwerk migration. Relevant controller, model, and worker hunks rename exception/worker namespaces and remove manual requires; no new Diaspora wire behavior was found in the reviewed federation-facing hunks. No Elixir-side port is justified.
- Official diaspora/diaspora_federation head d05b8f5ee1c1399895fd142e14b85e44934deca1 (2026-04-06) releases v1.2.0 with Ruby/Rails support-floor changes and lockfile/version updates only. No protocol code changed.
- The library changelog still records PR #128 (1.1.0) disabling redirects for federation message delivery. Keep this as a separate outbound-redirect policy candidate; current local HTTP/publisher semantics must be compared before deciding whether behavior is already covered or requires a safe change.
- Evidence depth: main app commit filtered to federation-facing paths; gem release commit files reviewed. No source change, tests, deployment, or changelog update for these no-port dispositions.

### 2026-10-18 continuation
- Diaspora current-head review found no current wire-behavior patch to port. Its known federation rule not to follow inbox redirects is already enforced for both signed delivery formats in Unfathomably; added publisher regression coverage for a 307 redirect.
- Smithereen current HEAD is documentation-only. Its friend-request extension uses a distinct Offer containing Follow; Unfathomably's Offer validator and side effects are ForgeFed-specific, and the Smithereen smoke lane does not exercise friend-request decisions. Deferred rather than weakening generic Offer validation without a complete local decision workflow.

### 2026-10-18 current-head batch
- Bonfire's latest hierarchy change adds the SKOS `narrower` JSON-LD term. No `narrower`/`broader` semantics exist in our group source/API model; deferred pending a real hierarchical group/topic workflow rather than retaining opaque values.
- Ghost's latest reviewed changes cover Docker digests, update-host testing, and the HTTP upgrade adapter, not ActivityPub delivery or shared federation behavior; no port selected.
- Snac2's own-post quoting is already permitted by QuotePolicy. Added a focused policy test so this existing user-facing behavior stays available even with external quoting closed.

### 2026-10-18 Funkwhale OAuth scope audit
- Reviewed Funkwhale's `cf59a66` scope-validation commit. Its migration deletes existing over-scoped apps; that destructive migration was not ported. The transferable rule is to bind administrative OAuth authority to the current staff role.
- Unfathomably already limits authorization requests to app-registered scopes and gates the admin API by active staff role, so no direct privilege escalation was identified. Added an explicit active-admin/moderator scope check at authorization creation and again after locking the current user during token issuance, including client-credentials tokens; added focused regression cases. No database change is required.

## 2026-10-18 matrix commit audit continuation

- Funkwhale commit `cf59a66aec5071d6fbc7a2fd379792f84e3b8b62` rejects OAuth administrative scopes for accounts lacking the corresponding staff role. Unfathomably now applies equivalent role checks both during interactive authorization and in the lock-protected central token-issuance path. Added focused role and token-issuance regression coverage. No historical-scope deletion migration was copied. Tests have not yet been run.
- PeerTube commit `44f27cb2dbf24db618cbcddc89fd18346b766243` expands its secondary-process topology around object storage, selective job roles, and HTTP 421 replay for primary-only routes. This is not directly portable to our full active-active BE nodes. PeerTube CVE-2026-73090 describes unauthorized remote Update of another origin's Video. Existing shared Update validation already rejects actors that do not own stored objects, including same-host non-owners; added a Video-shaped regression test to the side-effect test module. No runtime authorization change was needed. [Advisory](https://github.com/Chocobozzz/PeerTube/security/advisories/GHSA-g9p4-f7h8-hc86)
- Lemmy commit `75c14a94fe4a` marks personalized front-page, notification, and moderation-log RSS responses private-cache while keeping public feeds cacheable. Unfathomably exposes public tag feeds and public/unlisted posts from visible local profiles, but has no corresponding personalized RSS endpoints; no matching code change was warranted.
- Mastodon commit `4b4594923341` makes unavailable quote cards non-clickable and corrects the default status presentation variant. The FE quote component already returns no card for an unavailable quote and prevents button/control interactions from triggering parent navigation; no FE change was warranted.
- GoToSocial commit `15c856abd268` distinguishes authenticated sessions from sessions awaiting second-factor authentication. Unfathomably's OAuth MFA flow uses a scoped MFA token tied to its authorization rather than promoting a pending-auth browser session; no matching session-state flaw was found. Its broad FTS rewrite is not a direct fit for our PostgreSQL and optional Meilisearch search stack.
- BookWyrm PR #4222 adds last-editor metadata to shared catalogue edit forms. That assumes a collaborative Work/Edition/Series catalogue and does not map to our personal reading-library model; deferred rather than showing misleading attribution.
- At this checkpoint Owncast compatibility allowlist reconciliation remained open. It was closed on 2026-10-19; see [the final Owncast decision](UPSTREAM_OWNCAST_RECONCILIATION_2026-10-19.md).

### AT Protocol and Bluesky current-head screening

- AT Protocol commit `9354e5d9b12e` caps generic external-record XRPC batches at 100, fails the whole batch rather than returning partial results, and adds external-view traversal metrics. Unfathomably's selective bridge currently consumes bounded author-feed/thread projections and does not use the generic external-record hydration endpoint; there is no matching batch path to port.
- Bluesky app commit `1bfe894ae261` preserves a React Navigation Home stack while deep links open above it. Unfathomably FE uses React Router route components; retaining its Home route in the background would change stream lifetime and resource use, and the current commit is specific to the native navigation stack. No FE change was made.

### WordPress ActivityPub outbox privacy screening

- WordPress PR #3188 fixed anonymous access to a blog actor's private `Accept` entries when both the anonymous user ID and blog actor ID were `0`; a later follow-up found the same equality hazard on individual outbox activity permalinks. Unfathomably does not use a zero-ID actor. Its public outbox query selects only `Create`/`Announce` and passes a nil reader into visibility filtering; anonymous outbox tests already exclude local-only posts. Its individual ActivityPub activity endpoint restricts results to local activities and applies `Visibility.visible_for_user?/2`, while the HTML permalink redirects only public activities. No code change was needed.

### 2026-10-18 WordPress ActivityPub WebFinger normalization
- Reviewed `1092ffbf5538d8aa3ac76a7dcadc1b406ad08b76` and `901b67e0444f260333205d8e916f2d4941082536`. The first adds Unicode WebFinger handles, RFC 7565 userpart/host canonicalization, and IDN-aware lookup; the second strips path/query/fragment suffixes before extracting a handle host for domain blocking.
- Unfathomably's WebFinger serializer and parser already encode Unicode nicknames and IDN domains, and `web_finger_resource_shape_test.exs` covers U-label/A-label inputs including `renée@café.example`. A gap remained downstream: shared MRF domain matching compared raw host strings, so equivalent Unicode and punycode spellings could miss a block. Domain matching now normalizes both configured host patterns and candidate hosts with the existing `:idna` encoder, preserves leading wildcard semantics, and leaves non-IDNA patterns unchanged. Handle host extraction now discards path/query/fragment suffixes before domain evaluation.
- Added regression coverage for both U-label/A-label block directions and a path-suffixed handle. FE is unchanged. Tests and deployment remain pending qualification.

### 2026-10-18 Mobilizon federation-path review
- Patch-reviewed Mobilizon commits `1bf5107a027066fddb4117c60fd5850c643ae2fb`, `b00757c22341e829270de39673cc4df52e7b1c20`, and `ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4` from the official repository. The first changes dependency/validation setup and removes unavailable media URLs from a test actor fixture; it contains no portable ActivityPub runtime change. The third keeps Mobilizon's `todos_url` actor field when dropping its local todos tables; Unfathomably has no equivalent todos schema or actor endpoint.
- The media downloader commit raises timeouts and retries failed downloads up to five times. This is not copied as a blanket policy: blindly multiplying remote media retries can amplify load when a peer is slow or unavailable, and no local queue/load evidence justifies that change. Any retry adjustment should remain bounded and be based on our own media-worker behavior.

## 2026-10-18 review continuation: Wanderer and NeoDB

- Reviewed Wanderer commit 0f29311ce049079284965f72432aaf3b25ff08b7. It preserves singleton outbound attachments as JSON arrays while accepting both bare attachment objects and arrays on import. The local Transmogrifier already wraps an inbound attachment map and runs the ordinary attachment normalizer; added a focused regression for that singleton input shape. This does not establish a separate wire-level guarantee for every outgoing attachment producer.
- Reviewed Wanderer commit 4414f7948c67690b5a60fef7cc71e56c2f3f530d. It preserves multi-leg route boundaries in GPX while joining track segments for storage/export. This is tied to Wanderer's route editor and GPX model, so it is deferred as a product workflow review rather than copied into the generic ActivityPub adapter.
- Reviewed NeoDB commit a945c3fa09b6a69e20daceb345d2de36700987b0. Its actor refresh uses a signed GET for migration alias discovery. Unfathomably's shared object-fetch path has signed fetching enabled by default, so no parallel signing implementation is warranted. A direct actor-refresh regression for a signature-required peer returning 401 has not been demonstrated here and remains a test-coverage candidate, not a claimed verified behavior.
- The recent Manyfold sample contained dependency and maintenance changes but no federation behavior change selected for porting in this batch.


## 2026-10-18 patch applicability checkpoint

Scope: ten recent patch candidates across Flohmarkt, Streams, snac2, Hubzilla, and Forgejo, plus a Takahē head check. This is a focused continuation, not completion of the full federation-matrix audit.

- Flohmarkt `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` keeps the empty tag container available to the listing-page tag editor. The current Unfathomably marketplace discovery workflow has no corresponding remote-listing tag editor, so this template-specific change is not portable.
- Flohmarkt `66d6025ecfdc92292cfd31e486185fee9087241c` makes listing-update notifications use the updated item. Useful invariant for an editable marketplace, but no equivalent local notification/update path was identified in this focused pass; defer until that workflow is mapped.
- Streams `cde71321d9d7e8c37a333286a5aefa5300773d21` avoids HTML-escaping arbitrary non-content ActivityPub values. No direct port: Unfathomably validates/sanitizes rendered content at object boundaries and must preserve non-content protocol metadata. Broadly changing sanitization would cross a security boundary without a reproduced local data-loss case.
- snac2 `8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e` infers self-quotes from an `RE:` body convention. Unfathomably already supports explicit `quoteUrl`, `quoteUri`, and `_misskey_quote`; do not infer quote semantics from ordinary body text.
- snac2 `f4d4718b3533ef28b7570d1299f3eb4dd55a9df3` converts a string poll choice to an integer for snac2's local voting path. This is not an ActivityPub interoperability change and does not map to our poll representation.
- Hubzilla `a0f6f8a33ff5bc4cd996c37b3950d56f68f93a40` accepts actor icon links using `href`. Already covered locally: `activity_pub_test.exs` supplies `icon: {type: Link, href: ...}` and asserts the stored avatar URL.
- Hubzilla `90abe130676baba73e34c8c3bccd082e9b688a5a`, `0dee932e053a3e6486929caca0ac1d2a3a1e9644`, and `d6052cb12b261666b9f27aaa652704871e25a214` optimize Hubzilla's channel-item query. The schema and root-item predicate differ from our Activity/ Object timeline queries; no safe SQL substitution is indicated.
- Forgejo `c85bf03a5306d5762a3a1942f310dde63fcc579a` broadens HTTP media-type matching for `PARAM+` in Forgejo's API router. It is not an ActivityPub wire-format change and no equivalent local API-router defect was found in this review.
- Takahē's checked repository history had no commit newer than 2024-08-28 in the current snapshot; no new patch candidate was available for this interval.

Disposition: no new production change from these candidates. The existing Hubzilla icon handling is regression-covered. Owncast allowlist reconciliation was still open at this historical checkpoint and was later closed on 2026-10-19; see [the final Owncast decision](UPSTREAM_OWNCAST_RECONCILIATION_2026-10-19.md). Matrix-wide review remains in progress.

## 2026-10-18 BookWyrm and WordPress ActivityPub permission pass

- BookWyrm PR #4057 (`9028703`) removes inactive accounts from follower/following lists. Local follower and following queries already exclude inactive accounts, and `query_pagination_integrity_test.exs` covers inactive and pending relationships.
- BookWyrm PR #4148 (`f0aa568`) adds authorization checks around boost/favourite, status editing, federation administration, and session logout. Local boost/favourite paths check status visibility, status editing rejects an activity not authored by the caller, and corresponding controller/query tests already exist. The WordPress-style session and federation-admin routes do not map directly to this BE.
- BookWyrm PR #4134 (`7962f57`) fixes Django regex routes where `.json` treated the dot as a wildcard, plus Series route and custom error-view behavior. These are framework- and Series-endpoint-specific; local book catalogue DTOs expose series name/number metadata but do not implement the same Django routes or full SeriesBook actor workflow.
- BookWyrm head `67adbe9d5a98f271975753a6f38fdc6624cda7bb` adds `last_edited_by` provenance to book/series editing. Screened as a possible catalogue UX improvement; defer until the local catalogue's shared-edit workflow is mapped.
- WordPress ActivityPub `b9ba47b1b02981ab885d4e9994ae502637523cbe` requires both fetched collection identity and owner to match before approving FeatureRequest, and leaves failed collection fetches unanswered. The BE already enforces exact `collection.id == instrument` and a sole `attributedTo` matching the signer, and already rejects cross-owner requests. Added a focused regression case where an alias URI resolves to an actor-owned canonical collection; it must be rejected and must not create FeatureAuthorization.
- WordPress current head `6e1a605267cfd108d68dc2f8714668386dd3f234` and additional recent commits `901b67e0444f260333205d8e916f2d4941082536` and `1092ffbf5538d8aa3ac76a7dcadc1b406ad08b76` are screened but remain for patch-level review. Manyfold and Bonfire heads were also refreshed; their candidate diffs remain in the next audit slice.

No production BE/FE behavior changed in this pass. One BE regression test was added; no changelog entry is warranted until a behavior change is made. Full matrix review remains in progress.
### 2026-10-18 continuation: WordPress ActivityPub and Manyfold

- WordPress ActivityPub #3899 exposed ambiguous path/query/fragment suffixes on acct-style handle hosts. Hardened the shared remote target WebFinger parser to reject malformed hosts before requesting remote endpoints; added source-search regression coverage and an Unreleased security note.
- WordPress ActivityPub #3902's `.well-known` rewrite fix is framework-specific. Unfathomably uses explicit Phoenix routes for WebFinger, NodeInfo, AT Protocol DID, and NIP-05 endpoints, so no equivalent rewrite collision was found.
- WordPress ActivityPub #3882's internationalized-handle work overlaps existing Unicode nickname parsing, percent-encoded nickname handling, and IDNA-domain support. Its broader UTS #46 canonicalization and multi-surface mention changes remain a distinct review item; no blind port was made.
- Manyfold's Markdown/plain-text renderer and iframe exclusion are not a direct fit for the current FE media-preview path, which uses isolated embeds for video previews and strips iframe markup from post/chat content. No code change was warranted from this commit alone.
- Owncast allowlist reconciliation was held at this checkpoint and closed on 2026-10-19; no allowlist change was needed. See [the final Owncast decision](UPSTREAM_OWNCAST_RECONCILIATION_2026-10-19.md).

### 2026-10-18 continuation: Bonfire hierarchy

- Bonfire's ActivityPub dependency adds `skos:narrower` as an `@id`-typed predicate for a group's child topics/subgroups. W3C SKOS defines `narrower` as the inverse hierarchical relation to `broader`; this is not equivalent to a decorative JSON-LD term.
- Unfathomably currently has no first-class group-parent/child relation or discovery workflow. Adding the alias alone would imply semantics the local model cannot expose or let users navigate, so defer implementation until the group hierarchy and UI/API contract are designed together.
- Bonfire's `stop_grace_period: 42s` is a Docker Compose deployment tuning, not a direct application behavior change; no local shutdown configuration was changed.
- Bonfire's flavour-only test-matrix toggles and lockfile snapshot updates were not carried over.
