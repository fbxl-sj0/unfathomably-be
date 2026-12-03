# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

<!-- CHANGELOG.md is canonical; release builds derive changelog.txt for legacy clients. -->

## [Unreleased]

### Added

- Let staff account search match biography text and Website profile fields.
- Allow account owners to set and read the email language preference.
- Retry direct Gun connections over IPv6 after a hostname has no IPv4 address.
- Add per-user rate limits to ActivityPub client posts and emoji reactions, with an additional per-status reaction limit.
- Identify the session currently used to read the account's OAuth token list.
- Offer bounded responsive previews for proxied image attachments.
- Add opt-in AVIF encoding for smaller JPEG previews, with a JPEG fallback.
- Report approximate last activity for authenticated user sessions.

### Changed

- Report Unfathomably FE 3.9.0 in instance metadata to match the deployed frontend release.
- Require the provider to advertise the exact FASP capability version before an operator activation can authorize its use.
- Limit account and status search depth to the first 1,000 results. Deeper requests return empty results before reaching PostgreSQL or Meilisearch.
- Suppress repeated outbound ActivityPub delivery to sustained-failure hosts. Use one cross-node half-open probe and revive a failed host after authenticated inbound activity.
- Use a bounded activity window for Home timelines with large recipient
  lists. The complete query still handles sparse pages and followed hashtags.
- Store a digest for newly registered OAuth client secrets. Save the
  issued secret from the registration response or CLI output.
- Limit Web Push to 20 subscriptions per account. Existing subscriptions
  remain manageable. For accounts already above the limit, new notifications
  are queued for the 20 newest registrations.
- Include uploaded or proxied event images as links in calendar downloads.
- Include event hashtags as categories in iCalendar downloads.
- Refresh vendored Cowboy to 2.21.0, Cowlib to 2.22.0, Gun to 2.8.0 and
  Hackney to 4.12.5. Keep upstream backpressure, header validation, SOCKS
  shutdown, connection cancellation and pooled keepalive fixes. Preserve
  Hackney's IPv6 wire encoding and CONNECT authority patches, update its h2,
  QUIC and WebTransport dependencies, and keep Gun's Mix-managed build.
  Allow Linkify to use IDNA 8.
- Refresh the Hex dependency lock to ecto_sql 3.15.0, ex_aws 2.8.3,
  ex_aws_s3 2.6.1, ex_doc 0.40.5, mdex 0.15.0, Phoenix 1.8.17,
  Phoenix LiveView 1.2.15, Postgrex 0.23.0 and Swoosh 1.30.0, plus compatible
  transitive dependencies. Keep Timex 3 for iCalendar compatibility.

### Fixed

- Keep rich-media card images and thumbnail fallbacks, audio, and video on the same-origin proxy under strict CSP, including for whitelisted hosts.
- Extract hashtag searches from URLs when the HTTP scheme uses mixed-case letters (adapted from Mastodon #42017).
- Accept ActivityStreams timestamps that omit seconds, including fractional seconds after minutes, and normalize them before storing in UTC.
- Format Mastodon marker timestamps with the standard UTC date string.
- Accept incoming emoji reactions whose `tag` is a single JSON object.
- Accept signed Follow activities delivered to the target personal inbox when the activity addresses only Public.
- Include local-only replies in a local user's ActivityPub thread context.
- Drop unexpected query parameters through bounded repeated validation when permissive API validation is enabled.
- Pause public HTTP requests per origin after remote 429 and 503 responses,
  with bounded `Retry-After` and `X-RateLimit-Reset` timing.
- Strip GPS location data from WebP, HEIC/HEIF, and AVIF uploads when the location filter is enabled.
- Keep the initial peer statistics refresh independent from endpoint startup order.
- Exclude this instance's own host from the public peer list and domain count.
- Document nullable admin user emails and the 404 response for deletion
  requests that include an unknown nickname.
- Preserve `replace_params: false` during the first successful API parameter
  cast when strict validation is disabled.
- Match configured MRF domain names literally while preserving leading
  wildcard rules.
- Fetch remote search results only when resolution is requested for the first
  page and the instance's local-content policy permits it.
- Deliver ActivityPub blind-to recipients using their personal inbox, omit
  blind addressing from the outgoing copy, and keep blind deliveries off
  shared inboxes when a personal inbox rejects them.
- Replay successful status submissions when an authenticated retry reaches a
  connected application node.
- Honor no-store responses in the idempotency cache and scope replays to the
  authenticated OAuth credential.
- Require all word prefixes for plain account searches, and recognize stored
  accounts from conventional profile links.
- Infer missing ActivityPub attachment MIME types from safe media extensions
  or object types, and carry the attachment type to URL alternatives.
- Show Gancio event cancellations and postponements in discovery. Apply the
  existing event result limit to Gancio home collections.
- Index the live English content expression for status search on RUM installs.
- Restore link previews from JSON oEmbed providers. Apply the preview URL
  policy to discovered endpoints and use YouTube's oEmbed service for
  supported video links when the oEmbed parser is enabled.
- Resolve indexed hashtag readiness from the shared migration record on
  each node and check tag membership without materializing a grouped set.
- Require security scopes to list or revoke OAuth sessions.
- Apply the configured certificate trust policy to implicit SMTP TLS and
  STARTTLS through the Swoosh SMTP adapter.
- Reject domain blocks that cover the server's own hostname.
- Reject local authors at the ActivityPub inbox processing boundary.
- Keep remote actor inboxes, collections and key identifiers on the actor's
  host; reject object refetches that change an object's identifier or author.
- Strip the original HTTP signature and digest on cross-origin redirects.
- Apply one deadline and redirect history across NodeInfo discovery and its
  advertised document.
- Report the organizer's event status consistently in discovery, status details, and calendars.
- Preserve queued federation documents that already carry an integrity proof or legacy signature.
- Apply event lifecycle changes from ActivityPub updates and retain them across content-only edits.
- Skip reminders for cancelled or postponed events, including reminders already queued.
- Reject ambiguous notification read requests and publish bulk read markers after commit.
- Apply one deadline to WebFinger discovery and delegated handle verification.
- Warn with the configured deadline when WebFinger discovery times out.
- Bound signed ActivityPub delivery, signature fallback, and one closed-connection
  retry to a shared 30-second deadline. Preserve the received status if the
  response body stalls.
- Keep events with a private Create audience out of public event discovery.
- Suppress mention notifications when the recipient cannot view the post.
- Apply active SimplePolicy accept and reject lists to outbound federation,
  queued deliveries and authorized signed fetches.
- Keep older requests from moving the notification read marker backward.
- Keep animated WebP previews animated through the signed media proxy.
  Requests for a static preview receive a JPEG of the first frame.
- Render ActivityPub Link attachments as media when their declared MIME type
  is image, audio or video. Plain links remain preview cards.
- Keep unblocks local when outgoing block federation is disabled.
- Treat a cleared outbound proxy setting as no proxy.
- Refresh a cached remote account-migration destination once when its stored
  profile does not yet advertise the source account as an alias.
- Preserve the original audience when the object age policy delists an old post.
- Discard incomplete HTTP response bytes when a peer closes the connection early.

- Accept notification filters from clients that request types this server
  does not store. Supported types still filter the results.
- Stop an automatic actor refresh when the peer returns a mismatched actor
  identity. Keep the stored profile and wait six hours before another
  automatic attempt, even if the cancelled job has been pruned. A direct
  fetch can still refresh the profile.
- Defer automatic actor refresh after HTTP 502 or 503 exhausts the existing
  retries. Direct fetches can still check whether the peer has recovered.
- Load bookmark and conversation mute state for timeline and notification pages together.
- Load scheduled deadlines for a reader's own posts in a timeline or notification page together.
- Share author lookups across timeline and notification pages, including stored
  posts whose authors are missing.
- Stop retrying a remote follower count when the collection identifies a
  different origin. Keep the warning and existing counts.
- Expire failed featured-collection lookups after 15 minutes and bound the
  cache so peers can recover from transient failures.
- Keep every large outbox count advance within the smaller cursor batch.
  The existing statement and transaction deadlines still bound the count.
  Late advances can use a shorter statement timeout when they fit the remaining
  transaction window and leave time for cleanup.
- Resolve stale public Note references through the canonical post after
  verifying its origin, author, and audience.
- Defer orphan activity cleanup when a writer holds an activity or visibility
  counter row. Retry the page without advancing its cursor.
- Skip RUM text indexing when retention bookkeeping updates only timestamps.
- Let featured collections retry after an existing peer rate-limit pause.
  Keep their failed-collection timer for requests that actually reached the
  peer and failed.
- Distinguish cached federation cooldowns from fresh HTTP 429 responses.
  Keep the original peer retry timing and avoid a new per-object timer for a
  request that never reached the peer.
- Release pooled Gun requests within the document deadline when response headers
  or a buffered body stall. Close an HTTP/1 socket with an unread response
  when its lease is cancelled.
- Give dormant federation peers a week between scheduled recovery probes
  after a failed probe if they have no recorded successful contact.
  Recently unreachable peers keep their existing schedule.
- Defer automatic actor refresh after a peer certificate fails validation, even
  after the cancelled job is pruned. Keep recording the failed TLS check.
- Request the single profiled ActivityPub media type first for remote object and
  collection reads. Keep legacy negotiation within the same request limits.
- Keep both profiles when an actor refresh resolves to an ActivityPub ID already
  owned by another account. End the refresh job without retrying that collision.
- Stop retrying an inbox signature job when the peer certificate fails TLS validation.
- Stop inbox signature retries when the required ActivityPub document has an unsupported content type.
- Retry a buffered ActivityPub document read once when Gun reports an orderly
  close or a closed socket before sending response headers.
- Match Longform refreshes to the stored ActivityPub IDs in the native lookup
  before loading object bodies.
- Limit each followed source before merging small feed timelines. Apply
  reader filters and cursors before taking each source page.
- Skip domain-block lookups for readers with no blocked domains. Their
  timeline queries no longer send the list of followed actors for those filters.
- Resolve public HTTP hostnames as absolute DNS names so a missing hostname
  cannot be replaced by a local search-domain alias.
- Resolve a stale public ActivityPub Update reference by fetching the original
  same-origin Article and verifying its identity and author.
- Retry a buffered image once when its upstream HTTP/2 stream closes before
  delivery. Use the existing image fallback if recovery fails.
- Count large public ActivityPub outboxes in bounded batches while preserving
  the reader-visible total and the existing time allowance for early work.
  Split the first advance to handle scattered object reads within the same
  total deadline. Use smaller advances near that deadline when time permits.
- Update retention scan timestamps in small batches so each write releases its
  row locks promptly. A later timeout leaves completed batches in place.
- Buffer known-size images served as generic binary data after detecting their
  type so an interrupted upstream read can return a complete fallback.
- Pass the original TLS failure to requests waiting for a pooled connection
  so federation applies the correct retry policy.
- Preserve certificate errors when Gun exits before a pooled worker can
  report startup failure. Actor refresh cancels the job and logs the TLS warning.
- Leave pooled socket leases untouched when a waiting request ends before
  checkout. Live requests can still reuse the connection.
- Pause automatic refreshes for a remote actor for six hours after its retries
  end in a transport failure. A direct fetch can still refresh the actor.
- Use the confirmed DNS absence lifetime for federation lookups, capped at
  five minutes, so repeated requests avoid resolving the same missing host.
- Use bounded buffering for more known-size proxied images so an interrupted
  upstream read can return a complete fallback before sending response headers.
- Share brief pre-response media request timeouts between nodes so queued
  requests for the same media do not open another connection immediately.
- Batch-load group IDs for relationship lists while preserving request order
  and existing federation lookups for other identifiers.
- Spread background actor refresh retries after a shared outage while preserving
  the existing minimum retry delays and maximum backoff.

- Close a new outbound media connection when its requesting process exits during
  connection setup. Waiting requests can retry on a fresh pool worker.
- Allow Erlang TLS to try alternate paths to trusted roots when validating
  media and federation peers. Invalid certificates still fail verification.
- Resolve a reply's group and quote context once when filtering timeline mentions.
- Use the native family index for profile Worlds pages instead of checking
  native metadata on each activity in the profile.
- Read profile Worlds object IDs from a compact lookup maintained with object changes.
- Use the compact native object lookup for family-filtered public Worlds and
  signed-in refreshes.
- Read the newest eligible Worlds items from the compact lookup in order, so
  busy families such as Longform can stop as soon as the page fills.
- Use the indexed object references to narrow Audio and Video refreshes
  before applying the existing activity cursor and audience filters.
- Use the existing partial native indexes when searching received Video
  objects, avoiding a full objects-table scan during Video Worlds discovery.
- Select discoverable marketplace objects before joining their Create
  activities so public listing searches use the sparse marketplace index.
- Index discoverable objects by family and recency for Worlds searches and
  community suggestions that include material outside the public feed.
- Use a partial index for received Wanderer trails and lists before joining
  their activities, preserving audience and pagination rules in Routes search.
- Return HTTP 400 for malformed ActivityPub outbox cursors before querying activities.
- Index remote-instance Create timelines by actor host and activity ID to
  avoid scanning unrelated activities when loading a page.
- Fix media proxy redirect loops for filenames with both escaped and literal characters.
- Share the short HTTP 502 cooldown across proxy nodes for the same media request.
- Check cache recovery after the database readiness probe and allow a short
  wait for an in-progress repair. An active repair or drain still excludes
  the node from traffic.
- Let PostgreSQL parallelize exact outbox totals without changing which
  activities count for each reader.
- Resolve incoming boosts through the canonical object fetch once per attempt,
  preserving the worker's retry budget when the peer fails to respond.
- Stream successful HTTP 203 media responses through the usual size and image checks.
- Show the unavailable-image placeholder if a media origin returns an HTML challenge.
- Honor the remote media origin's Retry-After on the first refusal and resume
  the original media request when that cooldown expires.
- Share media origin retry deadlines between application nodes and retain
  the longer deadline when overlapping origin requests are refused.
- Reuse an expired remote media certificate failure across application nodes
  for the same request, so the second node can avoid a duplicate handshake.
- Reuse link preview lookups when rendering status lists, including uncached previews.
- Render repeated status authors once per timeline response.
- Back off repeated ActivityPub actor fetches briefly after DNS failures.
- Reject legacy federation requests missing signed host or request-target
  coverage before looking up actor keys.
- Allow a connected peer with cold caches to acknowledge an eviction during
  application restart. Keep recovery active when projections remain in memory.
- Reconstruct the signed request target before refreshing an actor key for a
  queued legacy ActivityPub delivery.
- Resolve native AT Protocol references before queuing thread context and
  interactions, so incoming federation can apply the target without waiting.
- Retry an HTTPS read once over HTTP/1.1 when a peer sends a forbidden
  Upgrade response header over HTTP/2 and the request allows HTTP/1.1.
- Reuse recent DNS absence across requests to the same host and record
  fresh actor lookup failures against the host that actually failed.

## [3.9.0] - 2026-11-14

### Federation limitations

- Bonfire `v1.1.0-rc.9` cannot complete the ValueFlows workflow. A clean boot
  fails the TimeSpan migration before the ValueFlows views are created. The
  stock receiver also lacks the native paths exercised by the patched
  private Intent and Proposal Update controls.
- MBin `1.11.1` can leave a federated reply visible after receiving its
  Delete. The independent subscriber processed the relayed Delete and stored
  a Tombstone while the reply remained visible in MBin. This is tracked in
  [MBin issue #2078](https://github.com/MbinOrg/mbin/issues/2078).

See [the federation qualification notes](FEDERATION_TESTING.md#390-release-disposition)
for the stock and patched evidence and the 52-case accounting.

### Fixed
- Show the offer or request action for an imported ValueFlows Proposal when
  its single Intent identifies the organizer as the provider or receiver.
- Serve the canonical ActivityPub Delete for a deleted status when the
  requester can see both the activity and the Tombstone. This lets a group
  follower verify an author's relayed deletion against its original server.
- Assign a local Create activity ID when importing a standalone custom ActivityPub
  status. Preserve authored recipient fields when delivering a custom Create
  through a personal inbox.
- Allow deleting replies with no conversation context, including replies to
  imported Bonfire EconomicEvents.
- Fixed post-follow outbox backfill to skip advertised control activities and known Announce/Create/Update/Add wrappers with explicitly null objects, including Discourse Announce/Undo/Like chains with deleted targets, so they do not consume the recent-post budget or generate pointless fetch retries. Unknown or specialized objects, absent object fields, and opaque references retain normal contained fetch validation.
- Added bounded retained-fixture log cursors so federation reruns can distinguish
  historical errors from new failures without clearing logs, and fail closed on
  missing, rotated, truncated, changed-boundary or oversized captures.
- Route direct author Updates for cached public group posts to accepted group
  followers without requiring a separate author follow, while retaining saved
  authorship, public visibility, signature and pipeline authorization checks.
- Made repeated remote group joins reuse accepted or pending subscriptions
  instead of publishing duplicate Follow activities that strict peers can reject
  and thereby undo an existing membership. Rejected joins remain retryable.
- Corrected isolated Discourse launcher tests to supply the shared bootstrap's
  public/private mode and scheduler state, and added a public-mode regression
  that rejects accidental private-network or custom-CA launch arguments.
- Added an owned public-HTTPS mode to the Discourse federation fixture, keeping
  public DNS and system TLS trust intact instead of inheriting private fixture
  CA, hostname-alias and internal-address exceptions.
- Use verified private HTTPS for isolated NodeBB federation fixtures, preserving
  native key validation and enabling outbound delivery without the CI flag.
  Initialize exact fixture-host allowances in sender workers as well as the app,
  with worker-thread and unrelated-private-address regression coverage.
- Bound NodeBB browser authoring checks to the actual request, authenticated
  streamed status and visible content instead of transient DevTools response
  bodies, retaining HTTP, author, category, parent, and browser-error checks.
- Removed the sender-disabling CI flag from private NodeBB fixtures as well as
  public fixtures, with explicit-configuration and setup regressions.
- Applied an explicit, overridable Erlang scheduler budget to disposable smoke
  compile, migration, user-creation and server commands to avoid allocating
  host-sized scheduler pools in containerized matrix runs.
- Reconcile reused remote Like identifiers against bounded, anonymous public
  native vote state when a retained Undo makes their ordering ambiguous, without
  discarding Undo history or relaxing normal activity authentication. Preserve
  conservative replay handling when the exact actor and target cannot be proven.
- Added candidate-bound NodeBB public companion evidence validation for the
  measured stock protocol, browser, edit, retry/recovery, concurrent delivery,
  follow/unfollow, and public-audit phases, without weakening PeerTube checks.
- Replaced stale NodeBB stock-limitation assumptions with measured category
  follow/unfollow and local Group delivery checks, preserving NodeBB's native
  remote-category identity and requiring inbox delivery before thread lookups.
- Accepted bounded idless moderator collections and inline actor IDs from a
  remote group's own advertised same-origin endpoint, while rejecting conflicting
  collection IDs, foreign endpoints, malformed members, and oversized lists.
  Routed those reads through the existing contained collection fetcher without
  relaxing ordinary object-identifier validation.
- Fixed forwarded fragment-addressed group Deletes to reach the existing
  canonical-object and verified-moderator proof instead of rejecting an object
  response before those checks. Kept fallback opt-in and added ownership,
  audience, fragment-binding, and current-moderator regressions.
- Corrected NodeBB smoke deletes to use its normal user-facing state action
  instead of permanent purge, and require the remote topic deletion to arrive.
- Strengthened NodeBB federation qualification to require an accepted category
  follow and inbox-delivered posts before cached-only lookup, and to publish
  into the followed remote category rather than an unrelated local group.
  Added shell regressions for missing deliveries and database failures.
- Enabled the real media proxy in public federation fixtures so browser
  workflows exercise protected remote images without disabling browser
  resource-policy checks or modifying stock peer response headers.
- Accepted fragment-addressed group Create relays when dereferencing the
  activity returns its canonical object, using the existing opt-in canonical
  object and author checks rather than trusting forwarded content.
- Corrected public NodeBB qualification to omit CI completely and start its
  stock loader with an explicit configuration, allowing genuine outbound
  federation without runtime dependency reinstalls. Corrected the browser
  composer selector for the avatar's accessible-name contribution.
- Added RFC 9421 derived authority verification for peers such as NodeBB,
  preserving full-target and body-digest requirements while normalizing host
  case/default ports and rejecting spoofed authority fields.
  Verified with nine new regression cases, the stock NodeBB signer, and a
  public Follow handshake that no longer requires legacy signature fallback.
- Reused one fixture-owned NodeBB dependency volume across setup, helpers and
  the server, read-only during public qualification, to avoid repeatedly
  copying the stock image's large dependency tree and exhausting QA storage.
- Added a browser workflow check for publishing into a followed NodeBB
  category and replying in its discussion, including actual composer context
  and authenticated-stream assertions instead of relying on remote imports.
- Made the NodeBB test bootstrap create caller-selected work directories
  before opening its log, with regression coverage for that failure path.
- Separated NodeBB public HTTPS qualification from private-network transport
  shims, requiring verified TLS and a pinned stock image. Added an explicit
  authenticated single-backend bootstrap so peer-specific tests do not repeat
  the full pair baseline, and repaired Python comprehension scope in harness
  assertions. Protocol-only checks do not claim native/public lane acceptance.
- Reconciled duplicate-delivery tests with lazy object loading while retaining
  full stored-envelope and canonical-object checks. Aligned the poll round-trip
  test with the existing literal-plaintext Question/Answer label contract.
  Shared label tests now supply a known voter and visible parent poll so full
  Answer authorization remains exercised instead of bypassed.
- Preserve PeerTube numeric video comment policies and advertise an explicit
  enabled policy for local videos with comments enabled, so stock PeerTube
  does not silently import them with comments disabled. Honor disabled policies
  in local reply controls and received-video discovery without reopening
  approval-required or locked discussions.
  Verified against unmodified stock PeerTube with comments and comment Deletes
  on locally authored videos, plus the complete native/public lifecycle.
- Added target- and candidate-bound public matrix companion evidence so a
  controlled stock peer's verified reverse workflows can complete the matching
  public lane without granting credit to unrelated curated instances. Added
  PeerTube comments and comment deletion against locally authored videos.
  The owned public PeerTube lane now passes strict full-matrix accounting
  without partial mode; unrelated public instances receive no borrowed credit.
- Recognize the followed local actor inside a matching Undo Follow when peers
  such as PeerTube deliver it to that actor's inbox without an explicit outer
  recipient. Stored references remain local-only and must match the sender.
  Qualified with 59 focused tests and the complete owned public-HTTPS PeerTube
  browser/federation lifecycle, including verified follower removal.
- Fixed PeerTube smoke JSON predicates so nested comprehensions can read the
  same data and explicit helpers as flat assertions, and retained evaluator
  diagnostics instead of reporting a valid audit as a relationship failure.
- Added a public-HTTPS PeerTube qualification mode that keeps advertised DNS
  separate from Docker aliases, retains stock fetch protections and browser
  certificate verification, and can audit the owned channel while its video is
  live. Extended reverse Like/Undo and follower-removal assertions.
- Fixed live federation audit cleanup so existing and pending follows remain
  intact, audit-created follows are checked and removed even after later
  failures, and failed favourite requests cannot trigger an unfavourite.
  Preserving a relationship is no longer reported as tested unfollow coverage.
- Fixed federation matrix exit accounting so a successful public discovery
  process cannot hide rejected or incomplete capability results. Native gates
  now reject untested required dimensions and missing or nonzero browser-warning
  and WebSocket-error counters, while retaining explicit stock limitations.
- Qualified the full stock Mutual Aid browser and federation lifecycle after
  the coordination discovery locator repair, including silent saving, private
  requests, streamed state transitions, contextual replies, and native cleanup.
- Allowed native federation browser workflows to reuse an explicitly prepared,
  version-checked Playwright runtime read-only instead of reinstalling the same
  packages for every workflow action. Stale or incomplete runtimes fail before
  starting a browser; isolated per-run installation remains the fallback.
- Made internal signing-actor creation conflict-aware and reloaded the persisted
  winner before caching it, preventing duplicate-nickname races from emitting
  database uniqueness errors or publishing an uninserted actor's keys. Preserve
  caller transactions and hidden-alias repair without claiming another account.
- Updated stock MBin smoke discovery to the current actor-aware search API,
  provisioned push keys through its native idempotent command before signup,
  and checked messenger queue health instead of probing its absent web server.
  Allow explicit trusted-proxy configuration behind the HTTPS QA gateway.
- Preserve MBin smoke environment and volume arguments with NUL-delimited
  arrays, including Mercure settings and paths containing spaces, instead of
  allowing shell word splitting to turn an option value into an image name.
- Replaced MBin's peer-source-rewriting fixture with an unmodified official
  image digest and explicit public HTTPS origins. Keep Docker names private,
  validate origins before cleanup or service startup, use native actor search,
  and configure Mercure through its supported environment setting.
- Corrected PieFed compatibility reporting after the full unmodified HTTPS
  lane passed downvote reversal in both directions; historical private-HTTP
  fixture failures are no longer described as confirmed current peer defects.
- Replaced PieFed's private-HTTP source-rewrite fixture with a pinned,
  unmodified HTTPS peer lane, separate public origins and private Docker
  aliases, and side-effect-free origin preflight before fixture cleanup.
- Recover missing group-wrapped vote activities only through a matching
  canonical Announce fetched from the voter's own origin. Keep other-origin
  voters, authentication failures, mismatched targets and unverified copies
  outside this fallback, without selecting behavior by peer software name.
- Made the stock PieFed fixture initializer restart-safe: verify its native
  site and local administrator before reuse, preserve keys and stored wire
  evidence, and refuse destructive initialization of a mismatched database.
- Include a canonical Group Mention on explicitly addressed opening posts so
  forum relays can recognize their publication destination. Keep reply and
  cc-only suppression, and do not turn protocol Group addressing into visible
  account mentions in client responses.
- Make the stock Smithereen smoke fixture restart-safe by replacing only its
  owned Java test-CA alias and refusing startup if CA setup or import fails.
- Added ordinary-browser Smithereen album and board-topic lifecycle coverage
  with authenticated stream checks and bounded request-initiator diagnostics;
  run it inside the stock lane before membership cleanup, compare against
  stock-peer persistence, and reuse one source- and asset-pinned frontend.
- Keep newly created discussion topics in independent thread contexts rather
  than combining every topic in a community into one conversation. Preserve
  the community destination separately for native edits and delivery.
- Preserve native discussion-opening metadata for clients and keep Smithereen
  photo-album descriptions separate from explicit author content warnings in
  status, history, and source responses, including after native edits.
- Expose remote discussion-board capabilities from advertised collections and
  open-board state, allowing clients to offer native topic creation without
  guessing from software names or granting additional posting permissions.
- Render thread contexts as ordered ActivityPub collections and pages, keeping
  the existing keyset order and legacy items alias so Discourse and other peers
  can store thread contexts without rejecting an unordered remote collection.
- Verify group-forwarded moderation Deletes against the group's current
  moderator collection when the original activity cannot be fetched. Require
  matching cached and freshly fetched object ownership and group audiences;
  share the bounded authority checks with ordinary Delete validation rather
  than treating deleted-looking content or a shared host as permission.
- Handle same-origin group-forwarded Deletes with undereferenceable activity
  URLs only after checking cached author/group ownership and confirming the
  object is gone at its author origin; retain rejection for live objects,
  transient fetch failures, unrelated groups, and mismatched authors.
- Fixed public listening delivery for audio posts with nested, uncached Track
  IDs by retaining the already-authorized source object's publisher as a
  recipient, without adding recipients to private listens.
- Admit Funkwhale's Follow-derived Accept IDs only for directly verified
  responses to an exact stored local Follow; retain ordinary origin checks for
  unsigned, unrelated, and mismatched activities.
- Fixed native audio delivery and library pages for Funkwhale's first-URL
  parser while retaining browser-first post URLs for microblogging peers.
- Fixed publishing audio into followed music libraries by keeping blind delivery
  recipients consistent between the stored activity and object, refreshing them
  on edits, and omitting blind object recipients from outgoing federation JSON.

- Retry an ActivityPub delivery once when its HTTP connection closes before a
  response, preserving its activity identity and normal signature negotiation
  before applying remote-host backoff to a repeated failure.
- Check for eligible local administrator recipients before provisioning the
  hidden alert sender, avoiding unnecessary service-account writes during
  admin-less startup and undeliverable alert jobs.

- Fixed empty status creation dates for linked-data objects by using their
  Dublin Core creation metadata before falling back to persisted receipt
  timestamps, preventing "Invalid Date" in native Offer and Project displays.
- Updated private coordination browser qualification to use the current
  creation confirmation and open the resulting local conversation while
  retaining direct-visibility, public-timeline exclusion and stream checks.
- Fixed composite matrix result accounting so mutual-aid's ActivityPods
  prerequisite is validated separately instead of being counted as duplicate
  mutual-aid results. Missing, duplicate, failed, or mismatched prerequisite
  evidence still fails qualification, including browser and stream failures.
- Fixed Hubzilla matrix observations to require the addressed author/forum
  channel rather than accepting a system-cache copy, verify per-channel
  Pubcrawl installation, and recognize physical removal of an observed item
  as successful deletion alongside the retained deleted-row form.
- Fixed ActivityPods and mutual-aid smoke outbox requests to use the standard
  ActivityStreams JSON media type. The stock SemApps parser rejected the old
  profiled JSON-LD header and recursively cloned a request stream before any
  remote delivery; new offline coverage exercises the actual peer parser.
- Kept Loops federation runs on the shared source/dependency/build cache and
  added explicit nested-QA namespace support for its real media uploads,
  retaining the configured upload filters and decoder sandbox.
- Fixed the Vervis matrix adapter to honor retained-diagnostic mode and the
  shared smoke prefix, preserving failed stock-peer state for investigation
  without changing normal disposable-container and volume cleanup.

- Buffered real video-edit replies before browser fulfillment so concurrent
  editor tests retain their exact conflict payload across navigation, and
  completed the secondary editor's browser-error and draft-recovery audit.
- Added explicit nested-container namespace support and a real media-sandbox
  preflight to the PeerTube smoke lane so native file uploads can exercise the
  confined decoder instead of disabling upload filters. Removed its stale TLS
  verification bypass in favor of the existing trusted smoke CA.
- Classified Friendica's retained group-owned remote copies only after checking
  the exact object, owner, author, and completed outbound Delete delivery; group
  replies also require a delivered Undo Announce. Unrelated deletion failures
  still fail the federation lane instead of being reported as stock limits.
- Retracted local group announcements before object deletion removes their
  database rows, preserving the existing transaction and actor checks so
  group followers can receive the missing Undo activities.
- Fixed Friendica smoke reply discovery when its context API returns a group
  boost around the reply, checking the underlying status and parent identity
  instead of misreporting a successfully delivered reply as missing.
- Bounded Friendica smoke API requests so a stalled request cannot bypass the
  worker and polling deadlines.
- Removed anonymous volumes with disposable federation smoke containers so
  repeated matrix runs do not leak PostgreSQL data volumes and exhaust QA disk;
  retained-container mode and shared named caches remain unchanged.
- Fixed the XWiki federation smoke proxy startup by selecting the shared
  900-second read timeout instead of emitting a duplicate nginx directive.
- Kept the Takahe media federation smoke runnable in nested QA containers by
  selecting the existing test-only upload-transform bypass; production upload
  filters and the default federation harness remain unchanged.
- Defaulted Hackney requests to HTTP/1.1 while preserving explicit per-request
  protocol settings.
- Rejected buffered outbound responses when their declared or delivered size
  exceeds the configured maximum.
- Released reverse-proxy response leases on bodyless, completed-buffer, and
  stream-error paths without double-closing pooled Hackney responses.
- Gave stock ActivityPods and Mutual Aid signup a bounded 180-second smoke-proxy
  response window while retaining the existing one-minute default for other
  federation lanes, so cold Pod provisioning is not misclassified as a peer
  federation failure.
- Preloaded Create objects during Worlds exact-URL resolution so locally authored native statuses reopen by their ActivityPub object URL instead of returning a false 404.
- Wrote the stock Gancio smoke's resource moderation settings while its app is stopped, preventing cached first-start defaults from overwriting the checked SQLite transaction.
- Embedded the FEP-844e capability term in local actor JSON-LD so strict peers can import actors without depending on the remotely served context's content type.
- Made the stock Iceshrimp.NET smoke trust both public certificate roots and its local test CA, restoring full bidirectional account and post coverage without disabling TLS verification.
- Allowed isolated wide-matrix runs to choose a validated Docker prefix, avoiding collisions between concurrent QA adapters while preserving the release gate's default names.
- Added the exact isolated peer hostname to the Misskey-family smoke
  configuration's private-address allowlist so Sharkey/Misskey federation
  tests exercise their intended local peer without weakening production
  outbound-address policy.
- Fixed Mastodon v2 account search so the wire-level `resolve=true` query
  parameter triggers remote account resolution like the v1 search endpoint.
- Excluded cached remote actor pointers without account handles from
  account search so an exact URL can still resolve to its post.
- Fixed isolated Pleroma federation tests so only the explicitly configured
  private HTTP peer origin is exempted from public-address filtering in dev/test.

- Fixed Friendica local federation tests so the explicit private-peer test
  allowlist covers Group discovery, collection refresh, and Follow delivery;
  production and non-allowlisted federation requests remain public-only.
- Preserved Friendica smoke-user setup output on failure so test-only Mix command
  errors are diagnosable instead of being swallowed by `/dev/null` redirection.
- Hardened native lifecycle state handling against older streamed snapshots, and
  made the ForgeFed browser workflow wait for the acknowledged issue state
  before testing its reopen action.
- Corrected Forgejo matrix accounting so a measured stock software-allowlist
  rejection is recorded as unsupported, not as a harness failure; local authoring
  and lifecycle evidence remain separate from blocked cross-software behavior.
- Fixed the Wanderer smoke harness to follow the visible route-start map link
  instead of looking for the obsolete "Open trail" label in a duplicated
  status-card scope.
- Fixed Owncast smoke directory fixture permissions so the unprivileged nginx
  peer can serve live-stream discovery data under restrictive runner umasks.
- Bounded Iceshrimp smoke HTTP requests and remote-account resolution waits so
  a stalled peer search cannot hold the federation-matrix runner indefinitely.
- Fixed the isolated Iceshrimp federation lane by allowlisting only its
  validated Docker peer hostname through the existing private-address policy;
  production SSRF protections remain unchanged.
- Extended the Iceshrimp smoke readiness wait for cold BE compilation, with a
  validated timeout override and a 600-second default.
- Preloaded the source object for repeat and unrepeat target resolution,
  avoiding a redundant lazy-normalization lookup and debug backtrace during
  relay publishing.
- Avoided resolving remote post objects while checking notification content
  filters when the recipient has no active content filter, removing an
  unnecessary cache/database lookup and its misleading debug stack trace.
- Fixed Ghost federation smoke cleanup to allow validated per-run prefixes,
  including the wide-matrix runner, while retaining canonical-path and symlink
  guards.
- Made the Ghost smoke harness capture signup mail with Mailpit and retain its
  6 GiB free-space guard for source frontend builds, preventing avoidable SMTP
  errors and build exhaustion while allowing verified pinned FE artifacts to
  bypass a build-only space check.
- Honored remote `Retry-After` hints on ActivityPub HTTP 429 delivery responses
  by snoozing publisher jobs for the bounded peer-provided delay instead of
  applying the generic retry schedule.

- Fixed the Ghost federation smoke setup so refreshed candidates include its
  tracked MySQL multi-database initializer, and so the Ghost-specific temporary
  directory passes the existing guarded cleanup checks.
- Made shared federation smoke polling accept both structured URL/token calls
  and legacy request-helper calls using safe argument parsing, preventing
  unset-message failures without evaluating shell text.
- Fixed Wanderer federation smoke assertions to pass URL, token, expression,
  and diagnostic as separate arguments to the shared polling helper, and to
  URL-encode relationship identifiers.
- Fixed Vervis smoke dependency setup so each run bootstraps Hex and Rebar,
  resolves locked BE dependencies before migration, preserves the lane-local
  Mix/Hex home across BE containers, and trusts both public and smoke TLS CAs.
- Improved the Vervis federation smoke harness diagnostics so one-shot BE and
  Vervis startup failures retain their logs, while missing long-running
  containers no longer obscure the original failure.
- Fixed Castling smoke setup to fall back to the pinned FEP-844e JSON-LD
  source when the canonical resolver's Codeberg raw host is unavailable,
  while preserving strict context validation.
- Fixed NeoDB smoke-test cleanup so it removes its isolated Docker network,
  preventing fixed-subnet conflicts on subsequent matrix runs.
- Fixed native workflow FE smoke builds on Node 26 by installing pinned
  Corepack before the immutable Yarn install.
- Fixed smoke-image freshness checks so Dockerfile changes or missing media
  tools cannot be hidden by an unchanged OTP/Elixir runtime label.
- Fixed ActivityPods smoke polling to pass allowlisted fetch functions and
  arguments separately, avoiding unbound positional parameters and shell eval.
- Preserved bounded ActivityPods, federation-proxy, and peer-service logs on
  failed smoke runs before teardown, with bearer values redacted, so peer-side
  protocol failures remain diagnosable after cleanup.
- Made federation smoke backend readiness waits wall-clock bounded and fail
  fast when the BE container exits, so repeated proxy failures cannot hold a
  matrix lane indefinitely.
- Extended the NeoDB smoke readiness window for bounded cold backend compiles, with an override for slower QA hosts.
- Fixed NeoDB federation smoke polling calls to pass the URL, token, assertion,
  and failure message separately to the shared assertion helper.

- Fixed the Manyfold smoke harness to pass the shared JSON poller its URL and
  token separately, preventing an unbound-argument failure during native model
  Update coverage.
- Fixed BookWyrm smoke assertions to pass the shared JSON poller a URL and token
  separately, matching its helper contract and preventing unbound positional
  parameter failures.
- Grouped `event_location/2` clauses together so warning-as-error builds pass
  without changing the fallback for events without a geospatial address.
- Hardened federation smoke startup so interrupted or path-relocated Lexbor
  builds discard incomplete object, archive, and worker artifacts before retrying.
- Fixed the Loops federation smoke harness so it uses the inherited
  `base_write_proxy_configs` implementation instead of aliasing its wrapper
  recursively until Bash exhausts the stack.
- Made shared GoToSocial-based smoke lanes wait up to a configurable 420
  seconds for a cold BE compile before reporting endpoint startup failure.
- Fixed inbound Accept activities that embed an already-stored pending Follow,
  so the relationship transitions to accepted while signer and actor matching
  remain enforced.
- Hardened the shared two-instance federation smoke build against stale Lexbor
  CMake cache paths by clearing only generated `fast_html` CMake metadata
  before compilation.
- Removed shell `eval` from shared GoToSocial/Takahe smoke polling and encoded
  relationship IDs as URL parameters, so opaque peer IDs cannot corrupt or
  inject into the harness's API command.

- Added an exact `sharkey-ref.test` private-peer exception to the disposable
  Sharkey/Misskey smoke configuration, preserving the production network
  address protections while allowing its local peer fixture to connect.
- Preserved backend source timestamps when staging federation smoke lanes so
  repeated isolated runs can reuse the shared Mix dependency and build caches.
- Classified explicitly unsupported native federation workflows as measured
  platform limits instead of lane failures, while retaining missing evidence
  and failed outcomes as failures.
- Aligned native-workflow frontend builds with the FE's `>=26.12.1` Node requirement by using Node 26.13.0.
- Moved Lexbor cache-path cleanup before `mix deps.get` in Misskey, Loops, and shared two-instance smoke containers, preventing dependency setup from compiling `fast_html` against stale `/workspace` CMake metadata.
- Patch the pinned Takahe smoke image's Debian Dockerfile to install the concrete `netcat-openbsd` provider instead of the unavailable `netcat` virtual package.
- Fixed the Bonfire ValueFlows Group fixture by supplying the required actor username.
- Fixed Mobilizon event-edit browser verification to wait for the revised title in rendered page text instead of a hidden duplicate locator.
- Replaced Takahe's `eval`-based copying of shared GoToSocial shell functions with named base helpers, keeping heredoc-heavy smoke functions parseable.
- Omit null optional Place identifiers and URLs from Gancio-only Event delivery
  payloads while preserving structured address and coordinate data and leaving
  the locally stored Event unchanged.
- Fixed federated event locations from Nominatim by emitting a valid
  OpenStreetMap Place identifier instead of `id: null`, allowing Gancio to
  accept browser-created events with selected locations.
- Native-object discovery now returns `not_found` for ActivityStreams Tombstones,
  so a deleted native post cannot be reopened through its resolver URL.

- Moved remote follower/following metadata refreshes off actor hydration and
  follow-request paths into a delayed, deduplicated background job with bounded
  retries, reducing rate-limit bursts while preserving eventual counter sync
  and collection-failure diagnostics without a compile-time worker cycle.
- Fixed the Mastodon federation smoke frontend build with Node 26 images that
  no longer include Corepack by bootstrapping pinned Corepack 0.36.0 before
  running the frontend's declared Yarn package manager.
- Replaced the Loops smoke fixture's unavailable MinIO images with RustFS and
  the AWS CLI while preserving its public S3 media-read policy coverage.
- Fixed Loops matrix reporting by emitting capability lines in the structured
  format required by the wide-adapter result collector.
- Fixed Ghost's long-form browser smoke selector so it targets the Article
  textbox instead of ambiguously matching both the fieldset and textarea.
- Fixed the ForgeFed project workflow check so it re-resolves both project and
  issue objects after deletion instead of counting the live-object reads needed
  to open their action menus as deletion evidence.
- Made the ForgeFed browser smoke await and parse each post-delete resolver
  response after navigation, preserving a bounded body summary when a result is
  unexpected so browser timing can be distinguished from backend state.
- Made the BookWyrm smoke lane pull its pinned upstream v0.9.3 image when absent
  and collect failure logs only from containers that actually started, avoiding
  source-checkout prerequisites and misleading cleanup noise.
- Fixed the Loops federation smoke fixture so it uses the pinned smoke image's
  ffmpeg when the test host does not have ffmpeg installed.
- Fixed the Wafrn smoke configuration to generate the base64-encoded random
  JWT key material required by stock Wafrn.
- Corrected the Postmarks smoke expectation after confirming that stock
  Postmarks removes an Unfathomably-originated comment on Delete.
- Reused the already-loaded object throughout ActivityPub timeline creation
  side effects, avoiding repeated object lookups during notification and
  RichMedia processing.
- Added the required ActivityStreams context and actor to the ActivityPods
  Person Follow smoke request so the stock peer is tested with a valid
  ActivityPub activity.
- Narrowed ZenPub's reverse Group Follow limitation check to its known
  moderators-collection resolution failures and preserved peer/backend output
  for all unexpected responses.
- Updated the ZenPub Resource smoke expectation to retain its native `open`
  and `download` controls in the bounded status presentation.
- Added a same-origin Group Announce fallback for peers that cannot dereference
  embedded Create activity IDs: it fetches the canonical object, verifies its
  ID, type, and author attribution, and never trusts the forwarded body or ID.
- Updated the Ibis 0.3.3 smoke lane to distinguish its internal Comment and
  Article removals from unresolvable Group-wrapped Delete activities; the
  harness reports those stock limitations without weakening Unfathomably's
  author verification or claiming bidirectional Deletes pass.
- Fixed legacy HTTP Signature verification for actors that publish multiple
  current keys under an actor-URI key ID by checking the bounded key set rather
  than only its first key.
- Corrected the ActivityPods browser workflow to submit issues through the
  visible, form-scoped `File issue` control instead of an unscoped stale label.
- Improved ActivityPods lifecycle failure diagnostics to include the HTTP
  status and authoritative state/revision returned by the transition endpoint.
- Accepted ActivityPub actor-URI HTTP signature key IDs only when they resolve
  unambiguously to that actor's sole current RSA PEM, preserving exact named-key
  matching and rejecting ambiguous multi-key caches.
- Fixed the Bonfire reference-image cache key to include the pinned GraphQL and ValueFlows schema commits, preventing smoke tests from silently reusing an image that predates the schema packaging fix.
- Prevented remote object-fetch HTTP 5xx responses from marking the entire
  remote host unreachable, which could defer unrelated outbound federation for
  an hour after an otherwise reachable peer returned an object-specific error.
- Fixed the Bonfire ValueFlows smoke image to pass the pinned release
  Dockerfile's `CLONES_PATH_TO_COPY` argument, so its checked-out GraphQL
  schema extension is included in the reference image rather than silently
  leaving native ValueFlows serializers unavailable.

- Prevented the Bonfire ValueFlows matrix smoke image from compiling all 131
  CLDR locales in production-mode builds; the pinned smoke build generated
  five configured or discovered locales without changing production.
- Corrected the ForgeFed project-deletion browser smoke to assert the native
  resolver's typed `not_found` response instead of expecting HTTP and browser
  errors for valid lookups of deleted objects.
- Corrected the Owncast smoke's featured-server boundary assertion to recognize
  its exact foreign-software `success: false` response across HTTP 200, 400, or
  422, while still verifying that the server is not retained.
- Raised the Phoenix.HTML minimum to the patched 4.4 release train and added a
  minimum `ssl_verify_fun` 1.1.8 dependency to block the affected releases
  identified by the isolated runtime advisory check.
- Corrected ActivityPods federation smoke sequencing so local Follow acceptance
  is checked before the peer's `following` collection, matching ActivityPub
  Accept semantics and exposing inbox-auth failures at the correct boundary.
- Added a source- and asset-hash-verified FE candidate path for browser matrix
  tests, with a per-run opt-in that keeps unqualified builds distinct from
  release-qualified frontend artifacts.

- Updated MBin smoke post, article, and comment lookups to use the actual ActivityPub `id` returned by the HTTPS object document instead of MBin's `/ -` convenience route, without relaxing backend identifier validation.
- Allowed the MBin smoke harness to reuse a persistent TLS directory so repeated isolated runs keep the already-trusted fixture CA and avoid needless backend restarts.
- Ensured MBin smoke fixture changes are reflected on reruns by checking Docker's layer cache instead of silently reusing an existing image tag.
- Fixed MBin smoke readiness checks to monitor the container serving the probed URL, so backend CA refreshes no longer fail because the MBin container has not started yet.
- Fixed MBin smoke OAuth redirect parsing to recognize capitalized `Location:` headers with portable `awk`, and lengthened the isolated Mercure test key to avoid weak-key warnings.
- Fixed the dev-only private-peer exception for the isolated MBin fixture, allowing only its named `mbin-smoke.test` HTTPS endpoint on the default port or 443 while keeping production remote-fetch protections unchanged.
- Hardened the MBin smoke adapter with a direct ActivityPub actor-document probe and canonical-ID check, distinguishing actor URL mismatches from backend group discovery failures.
- Added a short-lived, CA-signed HTTPS endpoint to the isolated MBin smoke fixture so its canonical ActivityPub actor URL is fetchable without weakening TLS checks or changing production configuration.
- Patched only the disposable MBin smoke image to permit requests to the exact configured smoke peers over HTTP port 4000, preserving MBin's private-network guard for all other hosts and ports.
- Added an MBin-only rerun mode that reuses a qualified backend pair and generates unique group and magazine names, avoiding repeated backend migrations and duplicate test actors during diagnosis.
- Fixed the MBin smoke fixture to serve its HTTPS PHP front controller directly, preserve canonical actor and inbox URLs, and update the host-side source of the isolated backend's read-only CA-bundle mount instead of writing inside the container.
- Configured the MBin smoke fixture's Symfony router default URI as HTTPS so asynchronous Messenger jobs generate canonical ActivityPub IDs outside HTTP request context.

- Made Discourse, Lemmy, MBin, NodeBB, and PieFed smoke adapters resolve the
  shared two-instance bootstrap beside their own scripts, so matrix runs work
  regardless of the caller's current directory.
- Kept outbound private-address protections active in two-instance smoke tests
  while explicitly allowlisting only the two configured smoke peers and the
  fixed local peer aliases used by adapter fixtures, allowing group discovery
  to exercise federation without weakening production fetch protections.
- Improved Discourse smoke diagnostics by enabling development ActivityPub
  object logging and retaining a bounded log tail on failure, so parser errors
  can be traced to their exact wire payload without changing production code.
- Fixed the MBin smoke image's bundled Mercure configuration for current Caddy
  and made HTTP readiness fail promptly with the stopped app's logs when its
  container exits, avoiding a six-minute wait that hid the startup cause.
- Resolved already-cached ActivityPub Group actors before applying the remote
  URL safety guard, while keeping uncached private-network fetches blocked;
  the isolated two-instance smoke opts in only for its exact Docker peers.
- Started `Pleroma.CacheRecovery` in the Mix maintenance-task supervisor so
  cache-backed user administration works with the same safety barrier as the
  full application.
- Corrected Flohmarkt connector smoke coverage to use a dedicated staff account
  and trusted CLI-created OAuth app for `admin:write`, reading its generated
  credentials from the private smoke log while preserving the public
  app-registration guard and ordinary user credentials.
- Scoped Docker privileged mode to the disposable Flohmarkt smoke backend so
  Bubblewrap's nested user and PID namespaces can exercise the existing image
  privacy transforms inside the unprivileged LXC QA runner; production and
  other matrix lanes retain their normal security profiles.
- Updated Wanderer's native-route smoke to search received trails, expand
  catalogue details, distinguish local `View here` from remote `Open original`,
  and exercise the hydrated Soapbox status and its local permalink.
- Extended the Wanderer smoke to verify saved route-library entries retain
  human-readable metadata instead of falling back to ActivityPub object URLs.
- Made pinned frontend-artifact reuse work across filesystem boundaries by
  retaining hard links on the same filesystem and copying verified assets
  otherwise.
- Run the Manyfold model workflow browser lane with ANGLE/SwiftShader so host
  GPU-driver diagnostics do not masquerade as application console warnings;
  WebGL remains enabled and application warnings stay fatal.
- Hardened the Castling.club federation smoke harness to select its marked
  redelivery JSON result instead of mistaking trailing backend log output for
  the report.
- Added credential-free browser request and visible-form diagnostics for failed
  ForgeFed project authoring, aligned the issue selector with the visible FE
  action, observed response waits concurrently with their clicks to avoid
  unhandled timeout exits, and classified the two distinct post-delete resolver
  404s as expected only when both object lookups confirm deletion; only those
  two entries are removed from failure diagnostics after the strict count and
  path checks pass. Other browser and HTTP errors remain fatal, and a bounded BE
  log tail is preserved before the disposable smoke stack is removed.

- Preserved safe field-level diagnostics for nested ActivityPub validation
  failures without logging rejected values, so federation logs identify the
  failing fields instead of reporting only `:validate`.
- Corrected the NeoDB native-workflow browser smoke selector to match the FE's
  visible `Write review` action, avoiding a false timeout.
- Fixed BookWyrm HTTP signature identity resolution when its key ID adds a
  trailing slash absent from the declared key owner and Follow actor; fallback
  is limited to a same-origin single-slash alias whose actor advertises the
  exact signing key.
- Fixed federation smoke OAuth clients by removing the unsupported legacy `admin` scope from ordinary test-user registrations.
- Expanded BookWyrm smoke diagnostics to retain both peers' proxy logs, report pending/accepted Follow IDs and local relationship flags, and capture request bodies only on the isolated synthetic inbox paths in both directions; reduced Django-shell poll frequency without extending the bounded delivery wait.
- Improved disposable federation-smoke diagnostics so failed Rebar dependency
  builds preserve crash details in the report before temporary containers exit.
- Staged the vendored Hackney source into the writable smoke cache because
  Rebar persists its compile DAG beside the dependency; the maintained vendor
  checkout remains read-only during federation tests.
- Fixed the federation safety smoke harness so its FE check runs only the two
  intended test files instead of invoking the full `test:run` script with file
  paths appended to the unrelated Node test command.
- Guarded the GoToSocial smoke cleanup trap when an early prerequisite failure
  occurs before cache-permission helpers are defined.
- Corrected the group-pin visibility test limit so it permits both public and
  private pinned examples without changing the instance default.
- Made the BookWyrm smoke checkout root configurable instead of binding the
  default to one developer's home directory.

- Ordered profile favorites by Like activity time and keyed pagination to the
  favorite activity, backed by a concurrent partial lookup index.
- Enforced a 16 MiB transport-level cap on buffered federation responses across
  supported HTTP adapters, checking both declared and delivered bytes while
  preserving smaller caller limits and keeping oversized responses terminal.
- Released reverse-proxy response leases on bodyless, completed-buffer and
  stream-error paths, including Hackney pooled bodyless responses.
- Kept geospatial timezone updates aligned with the configured DETS backend
  after newer `tz_world` releases changed the updater's default output, and
  restored the previous Logger level when an update fails.

- Preserve literal poll-option text when building ActivityStreams Question
  names instead of stripping tag-shaped text; clients render these plain-text
  values as text rather than treating them as HTML.

- Prefer an ActivityStreams attachment URL whose MIME family matches the
  declared media type, so HTML landing links do not replace playable media in
  the status timeline.
- Fixed ActivityPub poll option names so markup-looking characters remain plain text instead of being rejected or interpreted as HTML.
- Bound redirected HTTP credentials to a canonical full origin (scheme, IDNA-normalized host, and effective port), preserving safe same-origin redirects while stripping credentials across origin changes.
- Serialize local poll option labels as plain ActivityStreams text so HTML
  entered in a choice is not sent as markup to remote peers.
- Routed supported forwarded FEP-8b32 ML-DSA proofs through cryptographic
  verification and the existing canonical-origin checks, matching the EdDSA
  forwarding path.
- Fixed notification race recovery so only the named user/activity unique
  constraint is treated as a duplicate; unrelated insert constraint failures
  remain visible instead of being hidden by an existing notification row.
- Fixed admin MediaProxy purge handling so invalidation failures return a
  generic 503, preserve detailed diagnostics in server logs, and do not ban
  URLs whose cache purge did not succeed.
- Ignore malformed remote `EmojiReact` tags and reject non-HTTP(S) icon URLs,
  while preserving valid remote CDN URLs and local emoji paths.
- Improved Flohmarkt FEP-0837 proposals with stable primary/reciprocal Intent
  identifiers, the specified `one` quantity unit, and support for explicit
  global HTTP(S) currency identifiers alongside known currency codes.
- Normalize sparse numeric-key ActivityPub recipient objects into ordered
  lists before MRF policy evaluation, so malformed `to`, `cc`, `bcc`, or
  `audience` fields from peers do not silently lose recipients.

- Convert remote JPEG XL media to bounded JPEG previews when FFmpeg provides
  the `libjxl` decoder; malformed files and unsupported hosts keep the signed
  media proxy fallback.
- Deliver public group discussion Updates directly to remote group followers as
  well as through the group Announce, without exposing follower actor IDs in
  visible recipients. Event and Video capability-specific delivery is
  unchanged.
- Hardened remote-instance favicon scraping with public-only destination validation so remote HTML cannot direct the metadata fetch to private network addresses.

- Federated public ActivityPub Updates to active remote actors known to have
  interacted with the object, so non-following peers can refresh cached copies;
  private Updates keep their existing recipient boundary.
- Added a bounded Meilisearch repair sweep that compares public, indexable
  objects with indexed documents and restores missing or outdated entries only
  after asynchronous task confirmation. It shares the HA maintenance lock with
  stale-document cleanup and never rebuilds the whole index.

- Made the AnalyzeMetadata upload filter reject images beyond existing bounded
  pixel-area and per-axis limits before optional raster processing, while
  leaving unrelated metadata failures non-fatal.

- Coalesced ActivityPub poll-count Updates after accepted votes so remote peers
  receive refreshed Question totals without an Update fanout for every vote.

- Kept body-bearing ActivityPub replies to polls as comments instead of
  coercing them into votes; WAFRN's Note-based poll vote envelope is contentless.
- Recognize plus signs in custom emoji shortcodes used by WAFRN Bluemoji,
  keeping remote emoji reactions valid.
- Render validated WAFRN Bluemoji facets from ATProto posts as per-status
  emoji metadata, using only the author's public HTTPS PDS and leaving blob
  retrieval to the existing media path.

- Added an account-ID tie-breaker to active-directory ordering so users with
  identical last-status timestamps do not drift between offset-paginated pages.

- Fixed Mastodon marker timestamps to include their UTC timezone in RFC3339 responses.
- Preserve ActivityStreams multi-value and embedded-object actor references while enforcing the JSONB index byte budget, avoiding false rejection of valid federation shapes.
- Fixed the matrix ledger audit so optional blank repository identities remain
  SHA-only candidates instead of aborting exact current-head matching.
- Remote interaction URLs now open resolved posts in the frontend's public
  `/posts/:statusId` route. Uncached native-item URLs can fall back through the
  visibility-checked resolver without turning display-only resources into
  follow targets.
- Federated poll votes now use the ActivityStreams `Create`/`Note` wire form
  required by Mastodon and WAFRN while retaining the local `Answer` form for
  poll storage and accounting.
- Normalize IDNA hostnames before applying ActivityPub same-host validation,
  so Unicode and punycode spellings of the same domain are treated
  consistently without weakening the existing host-match rule.
- Normalize IDNA hostnames in remote-object origin checks, so canonical
  redirects between Unicode and punycode spellings remain same-origin while
  scheme and effective-port checks stay enforced.
- Clarified ActivityPub inbox rejection details to name the full web origin and
  added regression coverage for same-host scheme and port mismatches.

- Fixed image metadata and blurhash previews for EXIF-rotated uploads, deriving display dimensions from orientation metadata and applying auto-orientation only to the private scratch thumbnail.
- Fixed federated group timeline cursors so duplicate ActivityPub envelopes
  are removed from rendered results without changing the raw-row pagination
  boundary, preventing repeated or skipped posts on subsequent pages.
- Fixed media URLs wrapped by multiple Lemmy-compatible image proxies by
  unwrapping a bounded chain before signing the fetch target.
- Reject oversized outbound HTTP response chunks before concatenating them
  with buffered body data, avoiding a transient allocation beyond the limit.

- Serialized concurrent first-time updates and removals of the same user's
  Worlds object state with a transaction-scoped advisory lock.

- Accept singleton-array ActivityStreams `object` values during validation,
  without discarding multi-object payloads.

- Prevented incoming poll Answers for unknown options from increasing voter counts.
- Corrected matrix ref refresh coverage so Owncast is included and XWiki ActivityPub resolves its own repository instead of the unrelated XWiki platform monorepo.

- Bound followed-hashtag object candidates to the requested activity ID cursor
  during home-timeline pagination, avoiding unbounded tag-object enumeration
  outside the current page window.

- Extended eMudhra compromised-intermediate TLS key checks to outbound Mua mail
  delivery while preserving configured CA bundles and custom verification.
- Restricted media-description updates to the owning actor and media object
  types, including actorless legacy records and arbitrary object IDs.

- Prevented local media paths containing symlink components from serving files
  outside the configured upload tree.

- Fixed NeoDB catalogue pagination to calculate the remote page using the
  requested page size, preventing duplicate results when clients use a limit
  other than the default page size.
- Bound password-reset links to the account password hash at issuance and lock
  the token and freshly-read user rows during redemption, so password changes
  invalidate outstanding links across stale node-local caches and concurrent
  redemption attempts cannot race past the one-use check.
  The migration retires pre-upgrade reset links; users can request a fresh one.
- Fixed ActivityPub origin comparisons to IDNA-normalize Unicode hosts before
  strict URI parsing, allowing equivalent punycode spellings without relaxing
  path, scheme, or effective-port validation.

- Reapplied local federation allow/block policy to the original host and every
  redirect destination during ActivityPub document retrieval, preventing a
  permitted peer from redirecting fetches to a defederated domain while
  preserving redirects for public discovery providers.

- Removed the compromised emSign ECC Root CA - G3 certificate from the
  default outbound Hackney CA bundle by exact SHA-256 fingerprint, while
  preserving unaffected roots and explicit request-level CA overrides.
- Added an explicit CA certificate bundle to the backend Docker build stage so
  Hex and Rebar fetches use the image's maintained trust store.
- Added client-IP rate limits to password-reset completion and email-confirmation
  links, using separate buckets under the existing limiter policies.
- Skipped optional blurhash decoding for images above 16,384 pixels per axis or
  40 megapixels, while preserving the upload and its extracted dimensions.
- Resolve reply targets through their persisted parent ID before applying
  visibility and group authorization, preventing cached caller data from
  substituting another reply scope.

- Prevented shared caches from storing ActivityPub responses while
  authorized-fetch mode is enabled, including responses to signed remote
  requests that have no local user assigned.
- Escaped XML text and attribute values in generated documents so user-controlled
  WebFinger content cannot produce malformed markup or inject elements.
- Prevented new ActivityPub notifications from being stored or streamed when
  the sender explicitly blocked the recipient, while retaining moderator report
  notifications and existing recipient-side block filtering.
- Fixed CSP-blocked ActivityPub embed resizing by moving child-frame sizing to
  an external script, removing the inline sensitive-media handler, and accepting
  resize messages only from the associated iframe with a valid height.
- Short-circuited blank Mastodon v1/v2 search queries to the normal empty
  result arrays after trimming, avoiding unnecessary resource search calls.
- Fixed anonymous status translation so it honors global visibility
  restrictions and GoToSocial public/unlisted web-visibility preferences
  before sending post text to a translation provider.
- Federated a Delete to the pre-change audience when an administrator tightens
  a local public or unlisted post to a restricted visibility, while preserving
  the post locally and queuing the scope change atomically.
- Corrected a malformed ActivityPub attachment validator tuple pattern that
  prevented the backend from compiling.
- Supplied the missing bound value in native video discovery category and
  language filtering, fixing the Ecto fragment arity error.
- Fixed paginated hidden-follower collections by leaving visibility filtering to
  the view, preserving count-only pages without an invalid controller binding.
- Read remote Lemmy group vote policy from persisted actor extensions instead of
  the nonexistent `User.data` field, and aligned its fixtures with the schema.
- Fixed websocket backlog enforcement to call the namespaced queue-limit
  validator rather than an undefined module.
- Returned non-success remote WebFinger HTTP statuses as errors rather than
  successful response tuples, and kept remote response bodies out of debug logs.
- Prevented moderators from retrieving reset links for peer moderators or
  changing their credentials, and made batch password resets authorize every
  target before enqueueing any reset jobs.
- Enforced local group downvote policies for ActivityPub `Dislike` activities
  after inbound normalization to thumbs-down `EmojiReact` objects.

- Kept attachment cleanup's local-actor alias lookup inside PostgreSQL instead
  of materializing every local actor ID in BE memory, preserving local media
  references while keeping cleanup memory bounded as the account count grows.
- Kept native ActivityPub object names as plain text instead of HTML-escaping
  titles before federation, preserving punctuation such as ampersands for
  remote clients.
- Hardened account-migration restart failures so internal error details are
  logged by reason type and returned as a generic server error, while expected
  invalid-target and remote-account cases retain actionable client responses.
- Sanitized failures from initial account-move requests instead of returning
  arbitrary internal reasons to the client; self-moves and missing target
  aliases now return specific validation responses.

- Bounded pending WebSocket mailbox payloads and the event being processed to
  an estimated 8 MiB per connection, in addition to the existing message-count
  and per-frame limits, so a slow client cannot retain an arbitrarily large
  burst of stream data before it is handed to the transport.

- Honored Lemmy per-community post and comment vote settings from remote Group
  actors, defaulting absent fields to `All` and rejecting unknown modes. Local
  group moderators can now update the four settings through the existing group
  API; responses and ActivityPub Group actors expose the configured values.

- Updated the RUM indexing installation guidance so it no longer directs
  operators to the end-of-life Debian Buster and Ubuntu 19.04 package path.
- Rejected malformed remote WebFinger account subjects before they can be
  used as nicknames during ActivityPub actor hydration.
- Added Mastodon-compatible `exclude_direct` filtering to account status
  timelines while preserving followers-only posts visible to the requesting
  account.

- Preserve FEP-8967 ActivityPub `Link` attachments in their root `href` form
  instead of rewriting them as media URL alternatives, and keep valid link
  attachments clickable when bounded remote-attachment overflow is rendered.

- Converted NodeInfo and PWA manifest instance descriptions to plain text,
  removing markup and non-content blocks while preserving rich Mastodon API
  descriptions.
- Aligned default-English database status search with its per-field GIN indexes,
  reusing the existing content index and adding a concurrent partial summary
  index. Custom text-search configurations and the optional RUM path retain
  their existing query behavior.
- Bounded each serialized outgoing WebSocket event to 8 MiB so a single
  unusually large federated object cannot monopolize a streaming client's
  transport buffer; oversized events are dropped with a warning while the
  existing queued-message limit continues to handle event bursts.
- Ranked database-backed post search by full-text relevance, using recency and
  activity ID as deterministic tie-breakers.
- Normalized bare-string remote ActivityPub attachment URLs through the existing
  HTTP(S) validator so peers that emit URL-valued attachments do not silently
  lose media.
- Bounded queued Mastodon WebSocket stream messages and close a slow connection
  once its pending handler mailbox exceeds the limit, avoiding unbounded
  fanout backlog growth while allowing the client to reconnect.
- Made account confirmation links idempotent after their first successful use,
  so mail scanners and double-clicks do not leave users with a misleading
  invalid-link error.

- Refresh the authenticated Books catalogue stream when a public BookWyrm
  Series object changes, without publishing shelf or catalogue mutations as
  user timeline notifications.
- Ensure outgoing Like activities reference the canonical ActivityPub object ID
  when it is available, so peers with distinct web permalinks resolve both the
  Like and its embedded Undo(Like) against the same object.

- Cleaned remote-derived metadata text with the existing content-aware HTML
  conversion so script/style and presentation-only markup do not pollute link
  previews.
- Applied the same non-content filtering to remote book-catalogue descriptions,
  preserving authored prose without surfacing embedded script/style text.
- Exposed validated, already-cached BookWyrm SeriesBook relationships in local
  reading discovery, preserving legacy series metadata and avoiding remote
  fetches during search.

- Fixed followed-tag home timelines so posts matching multiple followed hashtags occupy one result instead of duplicating and consuming page slots.
- Improved opt-in media-preview thumbnail resizing by scaling in linear RGB
  and converting back to sRGB before encoding, preserving brightness and
  tonal detail in resized images.

- Returned a controlled `400 Bad Request` for OAuth MFA pages requested without
  a temporary challenge token instead of raising a controller function-clause
  error.
- Routed the optional FediBuzz event stream through the guarded HTTP streaming
  client so destination validation, DNS pinning, and redirect policy also apply
  to this long-lived federation connection.
- Fixed FediBuzz stream chunk consumption so updates are parsed instead of
  crashing the reducer, applied the configured receive timeout, and removed the
  now-unused dedicated Finch pool.
- Preserved otherwise valid federated Events when an optional attachment uses
  an unsupported or malformed shape, while retaining attachments the renderer
  understands.
- Prevented moderators with credential-management privileges from changing
  administrator passwords or account details, while preserving moderator
  management of ordinary accounts.
- Prevented moderators from viewing, updating, or deleting administrator-owned
  OAuth applications through item-specific admin API requests.
- Enabled Oban's weekly Reindexer plugin, matching upstream Pleroma's
  maintenance for reducing `oban_jobs` index bloat.
- Canonicalized internationalized WebFinger hosts to IDNA A-labels in both
  fetch URLs and `acct:` resources, while rejecting invalid IDN labels.
- Hardened ZIP creation against cross-platform path tricks and static symlinked
  source or destination paths, with focused regression coverage.
- Normalized ActivityPub actor icons supplied as arrays, including Hubzilla-style
  `href` links, so valid remote avatars are not discarded.
- Returned privacy-preserving ActivityPub pages for hidden follower lists,
  retaining only the configured total and never exposing account identities
  or empty-page navigation links.
- Owner-authorized local Group deletion now publishes the signed ActivityPub
  actor Delete to its followers before local account cleanup, using the native
  actor deletion path rather than silently purging the Group. Follower cleanup,
  Delete persistence, and local purge now roll back together if delivery cannot
  be durably enqueued.
- Advertised LitePub `capabilities.acceptsJoins` on local Group actors, allowing
  clients such as Smithereen to expose their native Join workflow; inbound
  Group Join already supports both immediate and pending membership.
- Corrected the native actor deletion failure warning so Group Delete failures
  are not mislabeled as 3D model actor failures.
- Prevented a correlated ActivityPub `Reject` for an unmodeled request type from raising in the inbox side-effect pipeline; it is now safely acknowledged without mutating unrelated state.
- Fixed transactional plaintext emails so HTML entities are readable and
  invitation, confirmation, password-reset, and backup action URLs remain
  available to non-HTML mail clients.
- Added regression coverage for actorless BookWyrm Series resources, ensuring
  shared catalogue collections are retained without timeline-post side effects.
- Kept GPX track segments and routes as separate route-preview paths so map
  previews no longer draw invented connector lines between independent
  segments. Preserved the legacy first-path response fields for older clients.
- Added cross-adapter wire regression coverage ensuring public-only HTTP
  requests reject redirects to IPv6 transition addresses.

- Hardened frontend archive installation by applying ZIP path/type and expanded-size limits, extracting to a staging directory, and preserving the previous bundle if validation fails.
- Preserved quote context in status edit history using cached, viewer-authorized
  quote targets only; private or unresolved quotes are omitted without remote
  fetches.
- Moved account and report webhook delivery to the persistent background queue,
  so enclosing database transactions commit before external delivery begins;
  webhook failures remain bounded and secret-safe.

- Fixed reply-status search SQL so PostgreSQL receives a parenthesized boolean
  expression instead of an invalid chained comparison.
- Logged database-search exceptions without including user search text before
  returning the existing safe fallback result.
- Added an OpenAPI response schema for the trending-status endpoint so clients
  and schema-backed tests receive the documented Status array shape.
- Fixed catalogue identifier validation so an invalid BNF identifier cannot be
  hidden by a valid optional LibraryThing key.
- Fixed status-filter-only searches to take the empty-query ordering branch
  before selecting the PostgreSQL text-search index strategy.
- Fixed `/api/v1/trends/statuses` routing to resolve its controller once within
  the Mastodon API scope.
- Preserved authenticated viewer context on `/api/v1/trends/statuses` by
  enforcing `read:statuses` while keeping anonymous or insufficient-scope
  requests empty.
- Corrected remote actor restoration after Undo(Delete) to check the current
  `User.is_active` state instead of the removed `deactivated` struct field.
- Fixed compile-time JSON-LD context construction so `displayEndTime` is added
  to the inline context map without treating the standard context array as a map.
- Bounded remote ActivityPub attachment normalization to 100 candidates so oversized federated attachment arrays cannot monopolize inbox processing.
- Filter inactive accounts from follower and following user lists, matching
  BookWyrm's privacy-safe handling of disabled relationship endpoints.
- Accepted ActivityStreams Places without display names when meaningful
  location details are present, preventing compatible remote events from
  failing validation.
- Hardened OAuth scope matching so malformed non-string scope values are
  rejected cleanly instead of raising during hierarchical scope checks.
- Accepted singleton ActivityPub attachment objects when projecting native book
  covers, matching the attachment-shape tolerance used by Wanderer and other
  interoperable peers.
- Fixed Content-Digest validation for multi-chunk request-body reads by incrementally hashing all chunks without retaining extra body copies.
- Queued a canonical-origin refresh after a validated Undo(Delete) of an inactive remote actor, without reactivating the account from the Undo payload.
- Fixed remote link-post edits so ActivityPub Updates can clear a previously stored external URL.
- Fixed federation reachability recovery to trust only the verified HTTP-signature actor, not the claimed actor on the unsigned internal-fetch inbox.
- Fixed the wide federation runner so Smithereen's native wall, album, and board workflows are required in the same qualification gate as the other native-object peers.
- Hardened remote collection member trust so cross-origin embedded objects are
  resolved from their own IDs before their fields are accepted; embedded
  snapshots retain those members as ID-only references without network fetches.
- Added regression coverage ensuring a public reply context never renders an
  inaccessible private ancestor.
- Accepted reciprocal `rel="me"` links to legacy `/{nickname}` frontend
  profile URLs, alongside actor IDs, profile URIs, and modern `/@nickname`
  profile URLs.
- Enforced moderator-only posting for inbound ActivityPub Create activities
  targeting local restricted groups, matching the local posting permission
  instead of allowing remote authors to bypass it through `cc`, `audience`, or
  group-valued `attributedTo` fields.
- Sanitized stored post markup at the digest-email HTML output boundary so
  legacy or otherwise untrusted content cannot execute through the raw template
  slot.
- Correlated incoming Accept activities containing a reconstructed Follow IRI
  only when the IRI is unclaimed and the embedded actor, target, signer, and
  local pending relationship all agree.
- Enforced NIP-01 empty selector semantics at the Nostr relay client boundary:
  unsatisfiable `ids`, `authors`, `kinds`, and tag filters are discarded
  instead of risking a broad query against relays that treat empty arrays as
  omitted selectors.
- Fixed incoming ActivityPub posts with a single-object `attachment` field so
  the attachment is normalized and validated instead of silently dropped.
- Resolved path-suffixed ActivityPub handles against their validated bare host
  while preserving the complete `acct:` resource sent to WebFinger.
- Required current visibility before undoing a boost, matching the existing
  visibility checks on repeat, favourite, and unfavourite paths.
- Preserved native review/post language through `ActivityDraft` and kept book
  edition language separate from the text language in ActivityPub metadata.
- Preserved Mobilizon `OrganizersCollection` entries in event discovery, with bounded actor normalization and local account hydration.
- Fixed ActivityPub content negotiation so media-type parameters in `Accept` values do not prevent clients from receiving ActivityPub actor or object representations.

- Routed user backup ZIP creation through `Pleroma.SafeZip` so its archive
  member paths and input file types are checked before packaging.
- Cross-check QuoteRequest instrument authorship against the requesting actor.
  Reject contradictory `actor`/`attributedTo` claims while retaining
  multi-author quote objects.
- Prevent user-controlled RSS content from closing its CDATA section and
  injecting additional feed items.
- Handle ActivityStreams actor icons represented as `Link` objects with an
  `href`, preserving avatar discovery on Hubzilla-compatible actor profiles.
- Media-proxy warming now handles single ActivityPub attachment objects as well
  as attachment arrays, matching valid peer wire representations.
- Public Nominatim requests are serialized through the Erlang global lock and
  honor bounded numeric or HTTP-date `Retry-After` values on `429` responses,
  with at most two retries; transient transport failures receive the same
  bounded retry budget, while custom geocoder endpoints keep their existing
  request behavior.
- Bound actorless FEP-7aa9 `FeatureRequest` IDs to the verified HTTP-signature
  actor's origin before synthesizing the missing actor field.
- Added remote WebFinger regressions for HTTP 200 responses whose valid JSON
  bodies are `null`, arrays, numbers, or strings instead of JRD objects.
- Rejected new incoming follows to locally moved accounts so stale peers cannot
  recreate follower relationships on the old actor.
- Improved account search ranking so an exact cached federated handle is
  prioritized over fuzzy display-name matches without removing broader search
  candidates or bypassing existing visibility filters.
- Tightened FEP-7aa9 feature-request authorization to reject featured collections whose `attributedTo` field identifies multiple owners.

- Native object resolution now prefers a recognized ActivityPub object type
  over a server-level NodeInfo software label, while retaining software hints
  for generic objects.
- Canonicalized WebFinger `acct:` subjects for internationalized nicknames and
  domains, and accepted their percent-encoded username and IDNA domain forms
  during local account resolution.
- Hardened poll choice validation so negative indices cannot select the last
  option and malformed values return a normal validation error instead of
  raising during integer conversion.


- Preserve IANA timezones through local event creation and updates, and include
  them in outgoing ActivityPub `Event` objects for interoperable local-time
  display.

- Hardened FEP-7aa9 actorless `FeatureRequest` handling so a verified signer
  supplies the requester only when the activity ID shares its full HTTP(S)
  origin. Inbox activity IDs are also checked against the declared actor host.

- Reworked compatibility statistics into bounded per-actor activity scans with
  adaptive query-page sizing, single-flight refreshes, stale-value fallback,
  and failure backoff. Native instance totals now exclude Nostr, ATProto, and
  Diaspora mirror accounts, while weekly and discovery projections share the
  same complete scan.

- Added an authenticated trending-status endpoint that ranks bounded, locally
  cached public posts by recent likes and boosts, while excluding replies,
  sensitive content, undiscoverable authors, and posts hidden from the viewer.
  Anonymous requests remain empty and the endpoint never fetches remote data.
- Stream bounded media-transform output directly into the leased atomic stage,
  avoiding Base64 expansion and duplicate full-image buffering in the backend.
- Prevent follower and following collection pages from advertising a phantom
  next page when the final page is short but contains multiple results.

- Fixed scheduled-status rescheduling with mixed OpenAPI atom/string fields so unsupported request keys cannot trigger an Ecto cast exception or replace stored post parameters.

- Made scheduled-post quota admission atomic per user across concurrent creates and reschedules, with validation inside the owning transaction. Scheduled-status cancellation now returns the documented empty JSON object rather than the deleted draft.

- Fixed OAuth credential-source confusion so malformed or duplicate Authorization headers cannot fall back to another browser identity. Bounded token/code inputs now fail normally instead of raising, and token responses forbid caching while private-instance machine OAuth remains usable.

- Separated external OAuth provider CSRF nonces from bounded native app context in signed sessions, rejected malformed callback inputs, and contained strategy exceptions without logging credentials. Existing native client-secret requirements remain unchanged.

- Made attachment cleanup converge after partial failures by attempting every eligible file, preserving retry metadata, decoding owned storage URLs safely, and accepting already-missing local files only beneath an available media root.
- Fixed canonical local-media ban lookups, which previously duplicated the media path and could miss an explicit ban; documented and tested the public-by-possession media boundary across post visibility changes.
- Made feature-authorization documents self-contained for strict JSON-LD peers,
  included the issuing actor, and corrected the FEP-7aa9 vocabulary mappings.
- Prevented caching from retaining withdrawn feature consent and returned 404
  for malformed or oversized feature-authorization IDs instead of database errors.
- Protected native-object edits against stale drafts and concurrent updates by
  rechecking ownership and revision under a row lock before publishing. Content
  revisions now advance precisely, including after a backwards clock adjustment.

- Batched remote featured-object availability lookups while preserving cached
  URI aliases and transaction-local reads without publishing uncommitted data.
- Protected remote featured pins from truncated collection snapshots and
  concurrent actor changes, while preserving original pin timestamps and
  honoring complete empty collections.
- Strengthened batched hashtag regression coverage for object creation and
  editing, canonical identity reuse, malformed optional metadata, and concurrent
  writers and janitor pruning.
- Restored native source audio, video and image previews for ActivityStreams
  document attachments, preserving signed media links and metadata while
  rejecting malformed or credential-bearing attachment destinations.
- Revalidated queued stream statuses against their persisted activity and
  object before rendering, so a deleted post cannot reappear from an older
  loaded snapshot and current edits are not replaced by stale object data.
- Cancelled slow optional ActivityPub outbox counts on the PostgreSQL side
  before the client deadline, preserving pooled connections and restoring
  caller statement budgets without weakening visibility or inventing totals.
- Explained pending approval during external-provider registration and sign-in
  instead of reporting invalid credentials, without issuing an OAuth grant or
  redirecting an unapproved account into its application.
- Kept internal service-actor conflict recovery inside a savepoint so relay
  publication transactions remain usable after raced or stale identities, and
  refused nickname repair against visible or remotely owned accounts.
- Stamped Undo publication times and Update envelope revision times in UTC,
  independently of wrapped activity and object history, including updates that
  change quote authorization without editing content.
- Cancelled malformed queued publication source IDs before Flake-ID parsing,
  preventing corrupt jobs from crashing and retrying indefinitely while retaining
  legitimate actor-deletion snapshots after account cleanup.
- Removed atom-keyed as well as string-keyed blind recipients from recursive
  ActivityPub output copies, without changing stored delivery audiences.
- Rejected path, query, fragment, credential and invalid-port values in local
  WebFinger authority detection while preserving explicit ports and IPv6 hosts.
- Released intermediate remote media responses before following redirects,
  preventing redirect chains from retaining abandoned HTTP client streams while
  leaving the final response available to the caller.
- Added combined signer, envelope and object-authority regression coverage,
  retaining separate-key-document support while rejecting same-host author
  impersonation and foreign-origin object identifiers.
- Added real loopback HTTP-origin and local-file media length regression coverage
  for encoded bodies, HEAD, partial responses, truncated downloads and fresh
  metadata after file replacement.
- Checked streamed media bodies against validated origin Content-Length,
  rejecting short and overlong representations instead of reporting successful
  completion. Kept unknown-length, encoded, HEAD and bodyless responses distinct,
  and rejected signed or excessively long length fields before integer parsing.
- Preserved participation notifications when their original request or event
  has been removed, including grouped notification rendering, without remote
  fetches or dereferencing missing activities.
- Required the configured second factor before linking an external identity or
  returning an OAuth grant, with browser continuations bound to the original
  account and authorization and conflict-safe identity binding.
- Honored configured email activation for external-provider signups, including
  user-edited email addresses, and queued confirmation mail atomically with the
  new account and provider binding. Retries do not enqueue duplicate mail.
- Rejected malformed provider identities and kept structured provider metadata
  out of registration form fields without introducing email-based account linking.
- Preserved direct-parent visibility when a group reply omits visibility,
  without relaxing rejection of explicitly public direct-message replies.
- Added nested Mastodon posting preferences for privacy, sensitivity and
  language with serialized partial updates, explicit false/null handling,
  private metadata rendering, and defaults for posts that omit those fields.
- Accepted regional posting language variants while rejecting malformed
  complete language tokens before selecting their base language.
- Deferred marker stream updates until the outer transaction commits,
  suppressing rollback events and coalescing repeated saves per account.
- Honored explicit boolean ActivityPub poll closure even when a future
  scheduled end is supplied, retaining date-based rendering and preventing
  votes against legacy cached objects marked closed.
- Made API marker saves and notification acknowledgements atomic, accepted
  nested string or atom keys, rejected malformed notification cursors as client
  errors, and implemented the already-advertised home timeline marker.
- Added an authenticated, read-scoped catalogue invalidation stream for public
  book records, queued after commit without status or notification fanout.
- Started the recovery barrier after its caches so boot-time peer requests
  cannot attempt to clear caches that have not yet started.
- Fixed origin containment for BookWyrm Undo identifiers with nested fragments,
  retaining strict scheme, host, port, userinfo and full-input control checks.
- Fixed vendored Cowlib/Gun build-manager selection so generated Rebar config
  cannot make fresh builds take a different path from warmed production builds.
- Kept Gun's Make build from fetching a second Cowlib copy outside the reviewed
  vendored dependency selected by Mix.
- Made vendored Cowlib/Gun builds incremental instead of cleaning on every Mix
  invocation, preserving BSD Make selection and dependency-owned build behavior.
- Skipped Gun's standalone Rebar metadata generation when Mix owns dependencies,
  avoiding probes of deliberately absent nested dependency checkouts.
- Isolated Cowlib/Gun in small, digest-guarded smoke build workspaces so native
  Make-generated files do not require making the source checkout writable.
- Added backend compile preflight before BookWyrm peer startup and included
  the local restarter dependency in read-only smoke source mounts.
- Added hash-verified frontend artifact reuse for native federation browser
  lanes, with source/asset checks and zero-copy hard links instead of repeated
  checkout copies and builds; per-lane builds now require explicit opt-in.
- Changed shared federation-smoke backend staging to bind maintained source
  read-only, copying only small Mix/config metadata instead of whole checkouts.
- Extended the BookWyrm smoke harness with real stock catalogue resolution,
  co-author, edition-parent, cover-download, explicit-refresh and quiet-authoring
  checks, reported separately from untested unsolicited inbox propagation.
- Corrected catalogue smoke assertions to compare BookWyrm's preserved source
  identities rather than its locally assigned book and author URLs.
- Hardened smoke staging against recursive in-checkout work directories and
  excluded media/operator data; large dependency/build cache seeding is opt-in.

- Added real fanout integration coverage for frozen publication payloads,
  retry-safe inbox scheduling, blind-recipient privacy, and queued delivery
  refusal after a public grant is withdrawn.
- Preserved queued Create objects and Update envelopes before federation fanout
  so delayed jobs do not substitute later edits, while refusing deleted or
  withdrawn source objects and snapshots with a different activity identity.
- Cancelled queued fanout with remote signing actors before downstream
  publishers refuse it, avoiding futile retries of undeliverable work.
- Preserved provider-assisted account-search ranking across pages with bounded,
  viewer-bound encrypted continuations, while rechecking current account
  visibility and retaining legacy offset-only search compatibility.
- Kept failed ActivityPub outbox count loaders from triggering another full
  database count for every waiting request, returning a temporary 503 with
  Retry-After instead of inventing an empty collection. Count-only lookups
  preserve reader visibility and no longer fetch an unused activity page;
  brief failure caching also bounds immediate retries after a failed query.
- Retried failed local cache recovery autonomously with one coalesced timer,
  keeping new loaders behind the failed barrier until caches are actually
  cleared instead of leaving readiness unhealthy until a peer reconnects.
- Kept transient indexing lookup failures retryable instead of canceling valid
  jobs or treating unavailable object rows as permission to delete search data.
  Loaded configured search adapters before checking optional delete-by-ID
  support, preserving valid legacy cleanup keys while keeping malformed
  identifiers terminal without backend writes.
- Kept search-cleanup restoration work durable until external documents match
  current native content and visibility, retrying failed asynchronous repairs
  and handling pruned task receipts without losing remembered document IDs.
  Older search APIs use bounded confirmation reads instead of unbounded scans.
- Used Cachex's supported per-entry expiration option for catalogue, chess,
  source-preview and emoji-pack caches instead of silently inheriting defaults,
  preserving explicitly bounded freshness and stale-fallback lifetimes.
- Preferred canonical actor references during discovery diversification and
  scoped opaque account/channel IDs to their source, avoiding both accidental
  creator collapse and cross-server identity collisions.
- Applied reader blocks before cultural discovery pagination so blocked reviews
  no longer consume page slots or create phantom next pages, while retaining
  the final status-reference visibility check as a second guard.
- Returned catalogue-unavailable responses for failed connected NeoDB lookups
  instead of reporting successful empty results, allowing the existing frontend
  error state to distinguish failed discovery from genuinely missing matches,
  while preserving usable results when only some providers are unavailable.
- Preserved suspended reachability jobs during recovery scheduling instead of
  creating duplicate probes for hosts that already have pending recovery work.
- Made reachability probe results conditional on their original stored health
  observation so late responses cannot erase newer delivery failures or undo
  recovery, preserving missing and null metadata distinctions and rejecting
  first-contact insert races without overwriting the winning host record.
- Rebuilt ATProto profile refreshes from locked current account and identity
  rows so a stale discovery snapshot cannot erase newer account extensions
  or identity metadata while retaining the same DID and account keys.
- Extracted the rendered HTML from diaspora biography formatting instead of
  attempting to store the formatter's tuple in a string field.
- Preserved signed diaspora profile fields during hCard refreshes and rebuilt
  both profile update paths from locked current rows to avoid lost metadata.
- Preserved the Nostr subscription-refresh no-op when its manager is disabled,
  without requiring an already-started repository.
- Deferred Nostr subscription refreshes until the owning outer transaction
  commits, coalescing repeated requests and discarding rolled-back identity
  and follow changes without altering outbound event delivery.
- Returned ordinary diaspora mirror-allocation errors for user actor and
  nickname collisions instead of raising database uniqueness exceptions,
  while retaining atomic user/mapping creation and rollback.
- Rebuilt like, boost, emoji and participation list changes from the locked
  current object so stale callers cannot erase other interactions or newer
  post metadata while adding or removing their own interaction.
- Made follow relationship removal atomic so concurrent unfollows do not raise
  stale-row errors or refresh counters for a relationship already removed.
- Made bookmark removal atomic and idempotent so repeated unbookmark requests
  return the visible status instead of raising on a missing relationship.
- Excluded unchanged frontend entrypoints and source maps from deployment
  rollback inventories while retaining changed preimages and immutable guards.
- Returned integer zero visibility totals from administrative statistics when
  no counters exist, rather than exposing SQL NULL sums to clients.
- Rendered group follow and join-request notifications with their actual group
  target, including grouped notification account references, so clients can
  distinguish group management requests from personal follow requests.
- Preserved group bans and ownership when an account leaves a group, preventing
  self-leave from erasing a ban while retaining ordinary and moderator self-leave.
- Made federated unfollow cleanup recheck the membership role and state at
  deletion, preserving bans and manager roles committed during a concurrent
  update instead of deleting a policy row based on a stale earlier read.
- Made federated follow and directory membership synchronization preserve
  concurrently inserted bans and manager roles under a locked policy check,
  retained accepted membership against delayed pending follows, and stopped
  stale follow rows from presenting banned accounts as group members.
- Qualified the single parser-owned request-body digest through exact-byte
  JSON parsing, size-limit handling and deferred legacy/RFC 9421 inbox delivery,
  without introducing a second body consumer or claiming Ghost webhook support.
- Excluded remote AT Protocol and diaspora identities from local status,
  weekly activity, registration and compatibility counts, matching the shared
  local-account policy already used for Nostr mirrors and the user directory.
- Qualified private report-notification delivery over real authenticated
  WebSockets, including stale-session rejection after staff-role, runtime
  privilege, or account-state revocation, alongside cross-node callback tests.
- Added authenticated two-node report notification transport regressions for
  queued role/privilege revocation and deactivation, using native rendering
  callbacks and separately qualified push policy without production traffic.
- Added real two-node coverage for physical actor cleanup of warmed block/mute
  policies across local and remote sources/targets, preserving unrelated cache
  entries and soft-deactivated actor policy while excluding in-flight refills.
- Added bounded node-local cache recovery on peer rejoin and failed eviction,
  draining in-flight loaders before clearing rebuildable projections and
  holding readiness while recovery is pending. Repairs coalesce without a
  database retry job for every changed post.
- Added reversible private two-node partition diagnostics to distinguish a
  successful cluster rejoin from recovery of missed cache invalidations. The
  warmed-profile stale-cache reproduction remains an explicit repair finding,
  not a claim that disconnected-node cache coherence has been fixed.
- Rechecked the complete remote-profile cleanup policy under an actor-row lock
  so profiles refreshed, followed or made local after candidate selection keep
  their current presentation data instead of being stripped by a stale scan.
- Added historical event-calendar regressions preserving the last known dates
  and timezone offsets after expiry or cancellation without inventing dates
  or advertising unsupported recurrence scheduling.
- Bounded visible conversation projections to the user's own conversation
  contexts with lateral latest-message lookups, avoiding a global activity scan
  for unread counts and inbox pages on large federation-heavy databases.
- Aligned conversation pagination, unread badges and WebSocket delivery with
  current message visibility, excluding empty or hidden threads before paging
  and batching latest-message lookups without suppressing service-alarm DMs.
- Added real scheduled-publication policy regressions proving rejected posts
  preserve drafts, timestamps and pending work while normal publication completes.
- Coalesced per-node compatibility-stat refreshes, retained the last accurate
  projection during refresh failures, and briefly cached failures so repeated
  discovery requests cannot amplify an expensive failed aggregate.
- Added immutable release dependency fetching that preserves the approved Hex
  versions and lock bytes, bounds replacement paths, and checks registry
  checksums against the lock before installing missing or mismatched packages.
- Kept private schema qualification code in test support rather than production
  compile paths, preventing deployments from failing on its test-only safety
  dependency without weakening private database guards.
- Fixed typed native discovery migration performance by preserving ordinary
  scalar JSON values, normalizing classifier inputs once, and resuming failed
  concurrent builds without dropping valid completed indexes or inheriting
  request-time query deadlines.
- Preserved RSA key arrays during remote actor import and retained named
  signing-key history even when only the key ID changes.
- Recovered missing RSA key names in older mixed-method actor caches through
  a single-flight, cooldown-bound refresh instead of weakening verification.
- Enforced complete HTTP origin checks for federated object creation, pinning
  and mutation, rejecting cross-scheme, cross-port, credential-bearing and
  malformed identifiers while preserving default-port aliases, same-origin
  compatibility and explicit local moderation.
- Coalesced concurrent shared ActivityPub signing-key lookups and limited
  invalid-signature forced refreshes, preserving delegated key rotation and
  normal cache expiry without repeated failures amplifying remote fetches.
- Removed the redundant failed-data-migration unique index only when it exactly
  matches the retained composite primary key, with concurrent migration and
  data-preservation regression coverage.
- Prepared pending schema migrations inside the guarded private qualification
  environment before application boot, preserving the normal migration boot
  requirement and avoiding repeated startup failures in schema test batches.

- Fixed concurrent index migration checkout deadlines and retry recovery so
  large media-reference builds can use their configured SQL time budget,
  interrupted owned indexes are rebuilt, and unrelated definitions stay protected.
- Kept immutable staff-report snapshots out of status-ID database lookups
  and ordinary post rendering, preserving the reported actor after account deletion.
- Passed the authenticated reviewer through report-notification rendering so
  staff notifications retain their evidence without exposing it to other users.
- Corrected private release qualification to normalize PostgreSQL server
  addresses, exercise DNS-family policy with owned wire responses, start a
  namespace-confined loopback listener for real streaming tests, and initialize
  Nostr subscription tests through the actual connection lifecycle.
- Refreshed compatible Hex dependencies after the extended audit, including
  Cowboy, Phoenix, Oban, MDEx, Swoosh and timezone data. Removed historical Hex
  lock rows for the reviewed Gun/cowlib path overrides without replacing their
  vendored security fixes.
- Started Postgrex's dependency supervision before private fixture-reset
  connections, so isolated unit cohorts can initialize before the application
  starts while retaining namespace, endpoint and SQL server identity guards.
- Preserved primary qualification failures when lock cleanup also fails,
  rejected release readiness after a lost lock, and kept the mirrored release
  tools aligned under strict lint without disabling diagnostics.
- Fixed local collection and thread-lock authorization so a shared hostname
  no longer grants control of another account's pins or root discussion.
- Rolled back denied C2S collection/lock mutations and returned client errors
  instead of storing and acknowledging rejected activities as successful.
- Aligned C2S deletion with the central object/group moderation policy and
  authorized Undo using the original activity rather than renewed target access.
- Rechecked current SQL account activation at Nostr and diaspora publication
  boundaries, including Nostr identity creation and private-message/profile
  jobs, while preserving active remote ActivityPub projection support.
- Preserved explicit Nostr and diaspora withdrawal/deletion cleanup for inactive
  accounts without advertising fresh Nostr profiles or relay metadata, and
  propagated contact/group-list publication failures instead of false success.
- Rechecked current local account authority before AT Protocol linking, session
  use, refresh, and queued publishing; retained explicit owned-record cleanup for
  deactivated users and prevented retries from switching to a replacement DID.
- Made in-flight AT Protocol OAuth callbacks revocable until link installation
  commits, without adding a database column; sign-out now removes both public
  callback states and private completion tickets while retaining cleanup keys.
- Made scheduled publication claim the saved draft and current active local
  owner under database locks, preserve drafts on failures, and retry transient
  failures without swallowing database errors.
- Made rescheduling replace obsolete timer generations atomically, preserve
  executing jobs for safe cancellation, and exclude the same draft from its
  own scheduling quotas.
- Fixed status rendering while remote author profiles are still hydrating by
  keeping temporary identities out of SQL and cached relationship lookups.
- Keep administrative private-status edits on the explicit moderation
  rendering path and accept either validated request-key representation,
  preserving false sensitivity values instead of returning a null status.
- Return not-found results for unavailable native status resolutions instead
  of successful null bodies, without hiding retained catalogue metadata.
- Check thread access before scheduling remote reply or Nostr hydration,
  and apply the same root visibility checks to paged thread endpoints.
- Check cached object permissions when ActivityPub status envelopes have not
  been preloaded, preventing public or self-authored wrappers from granting
  access to another author's restricted post without performing a remote fetch.
- Filter muted original authors out of repost timelines before pagination,
  matching the existing live-stream mute behavior.
- Preserve private follower and following collection access for the owner
  when the authenticated and cached user records have different profile fields.
- Return unavailable admin statuses cleanly instead of merging a nil deleted
  or missing-object render into an account map and raising a server error.
- Fixed relayed ActivityPub Creates that acknowledged failed origin fetches.
  Transient failures now request a retry, while terminal failures retain explicit
  client responses and credential-safe diagnostics.
- Fixed remote object cache recovery that could replay an ingestion exception,
  throw, or exit instead of preserving the original failure and stacktrace.
- Fixed malformed and reversed administrator log date filters returning server
  errors, and made same-timestamp moderation history pagination deterministic.
- Added externally keyed authenticated ConfigDB encryption, reader-first HA
  activation, bounded key rotation, and an atomic existing-value rewrite task.
  Encryption is opt-in and legacy serialized settings remain supported.
- Made OAuth authorization-code claims single-use in SQL, bound token issuance
  to current account status under a row lock, and rolled back code consumption
  when issuance fails without changing app-only client-credentials support.
- Serialized verified MFA removal and recovery-code replacement against the
  current SQL account row so stale or overlapping requests cannot reuse a
  replaced recovery set or remove a newly enrolled factor without its proof.
- Fixed private qualification case inventories to use source-bound compiled
  registration for parameterized ExUnit tests, with explicit per-file coverage
  and fail-closed scope, ownership, digest, and resource-budget checks.
- Bounded decoded storage nesting before PostgreSQL writes while preserving
  wide geographic/model metadata and valid typed actor fields, and rejected
  unsupported preview containers without encoder or Enumerable failures.
- Fixed preview lookup, backfill, and delete input checks so malformed decoded
  values do not reach host parsing or queued JSONB writes, while retained good
  cards, unsigned display cleanup, and canonical preview URLs stay intact.
- Validate remote actor and collection references against actual SQL
  code-point limits and native indexed-byte budgets. Reject NUL and invalid
  UTF-8 before object locks, text lookups, and JSONB writes; preserve typed
  timestamps, case-insensitive nicknames, and legacy cached ID lookup without
  rewriting identities or requiring disruptive index rebuilds.
- Cancel direct and persistence-wrapped remote validation failures instead of
  retrying immutable invalid payloads. Retain bounded diagnostics, duplicate
  race recovery, and retryable transport and serialization failures.
- Reject malformed Worlds authoring field shapes, invalid UTF-8, and NUL
  text before formatting or JSONB storage. Preserve scalar number and
  international text support, bound numeric parsing, and apply the same
  rejection boundary to create and edit requests without partial publication.
- Respect discovery-provider HTTP 429 refusals across fallback endpoints and
  subsequent search terms, reusing bounded Retry-After parsing for JSON, HTML,
  playlist, and GraphQL requests. Preserve other providers, legacy APIs, and
  existing frontend error envelopes; expired cooldowns recover automatically.
- Reject OAuth application names, websites, and normalized callback lists that
  exceed their actual PostgreSQL text limits or contain unstoreable characters,
  returning client validation errors instead of database exceptions. Preserve
  valid multibyte names and exact callback identities without silent truncation.
- Fixed native model creation so its trusted local owner survives the nested
  object pipeline until companion preparation, without accepting wire owners
  or publishing incomplete model metadata.
- Added source-bound, reusable audit-infrastructure cohorts and portable TAP
  validation so actual registered shell cases can qualify without fabricated
  Node summary counters.
- Hardened wide federation plan validation before builders or public calls,
  rejecting zero lanes, unknown or duplicate peers and lost multiline CSV
  members, with permanent selection regression coverage.
- Hardened browser qualification with measured post-readiness dwell for each
  page, duplicate-safe route and backend-node coverage checks, clean backend
  window validation, and explicit scoped route selections. Anonymous defaults
  no longer traverse signed-in pages, and privileged defaults require an
  administrator account with declared admin-read scope.
- Hardened release-gate federation selection so empty or duplicate lists and
  wildcard-expanded requests cannot produce false release readiness, invalid
  plans fail before image builds, and custom subsets remain scoped checks.
- Made native object publication atomic across its root post, Manyfold model
  actor, Smithereen topic request, ForgeFed offer, counters, and queued jobs.
  Failed preparation or delivery rolls back instead of leaving a partial post.
- Held nested ActivityPub pipeline live effects for the owning outer commit,
  and prepared model actor links before status streaming and federation.
- Normalized native policy refusals into client errors and added fifteen
  private database, cache, outbound-job, and streaming regression controls.
- Reused the bounded NeoDB metadata decoder at catalogue discovery so legacy
  title and description maps reach usable drafts instead of being discarded.
- Required public Create envelopes for received cultural discovery and selected
  one latest eligible envelope per object before pagination, preventing duplicate
  entries and phantom next pages while retaining activity ordering.
- Strengthened report workflow regressions to read persisted objects before and
  after moderation, and registered nine catalogue/discovery boundary controls.
- Repaired shared qualification launchers and regression fixtures, added
  measured pre-start failure/cleanup receipts, and made pure-module checks use
  current source rather than stale project BEAMs without copying builds.
- Fixed rate-limit refusals so Retry-After and RateLimit-Reset use the same
  expiry snapshot when a bucket crosses a second boundary.

- Normalized the native report and membership security fixtures so strict
  formatting no longer prevents their runtime qualification. Added source-owned
  admin pagination regressions for short, full and empty pages, including filter
  retention and the necessary probe after an exactly full final page.
- Fixed emoji rendering to escape raw local and remote metadata exactly once,
  preserving quoted shortcodes and media URLs without weakening HTML attribute
  protection. Kept plaintext names separate from rich HTML and ignored malformed
  emoji entries before URL processing.
- Restored catalogue integration test setup so book work/edition and tombstone
  behavior can be qualified alongside the other native discovery contracts.
- Batch concrete book-type resolution for discovery candidates in one bounded
  lookup, preserving Work/Edition identity and refusing deleted or unrelated
  objects even on explicitly configured BookWyrm hosts.
- Added source-bound pure-module qualification for bounded native query and
  normalization contracts without booting the backend or copying its build,
  with exact executed-case evidence and compilation/source-identity gates.
- Make qualification refusal checks phase-specific, retain failure-stage and
  source-identity evidence after unsuccessful children, and bound source hashing
  without repository or build copies.
- Keep static profile names, post titles and content warnings as plaintext,
  while retaining rich post bodies and emoji. Escape generated emoji attributes
  with the framework instead of interpolating untrusted codes or URLs.
- Reject structured group membership roles as client errors before database
  casting. Added native contracts for private-field sort invariance, exact
  parser-byte integrity and removed-interaction stability during report actions.
- Added pinned qualification cohorts that deduplicate compatible checks in one
  test runtime while retaining exact finding attribution and required release
  gates; incompatible execution policies and source versions cannot be merged.
- Fixed hashtag timeline pagination after out-of-order federation by keeping
  membership filtering separate from activity-ID cursor ordering.
- Added deterministic cursor fixtures, cache-isolated native peer identities,
  and wire/queue checks for rate-limited collection batch stopping.
- Added bounded, atomic per-owner source snapshots so interrupted audit reads
  can resume without repeatedly reading canonical source files.
- Charge a rate-limit bucket only once per server request, bind admission
  receipts to caller, target and policy, expose private non-storable credit
  headers on accepted requests, and keep malformed account IDs out of
  authenticated buckets. Added reusable native endpoint contract controls.
- Removed a redundant private qualification VM and compile check by loading
  the guard marker before ExUnit in one no-start VM, while retaining strict
  compilation, isolation, exact inventories and independent teardown. Added
  bounded phase timing evidence and negative completion/status controls.
- Recheck ActivityPub object-proof dates after actor resolution and signature
  verification, preventing slow key discovery from accepting an expired proof.
  Added real-wire and callback expiry regressions plus transport/object-proof
  key-purpose, rotation and cached identity-presentation controls.
- Preserved the standard Task caller chain and diagnostic metadata in owned
  lookup workers without linking them to HTTP callers, so process-local clients
  and actor-refresh fixtures work without global HTTP mocks.
- Made native signature actor-refresh and rotation fixtures use owned DNS
  answers while retaining public-address validation and no live network access.
- Bound shared signing-key and actor delegation downloads to one owned
  document lifetime, and reject conflicting identity aliases, foreign
  controller claims, misleading media types and contradictory embedded keys.
- Added reusable real-wire key-authority and JCS context fixtures, including
  exact actor fetches, shared-key rotation, cache isolation and socket cleanup.

- Corrected native DNS fixture restoration so reloading the resolver file
  cannot overwrite captured options, with coverage for empty nameserver lists.
- Added one owned ActivityPub document-discovery budget across redirects, HTTP
  Link/HTML alternates, Accept negotiation and confirmed signer retries, with
  finite hop/request/body limits, caller-death cleanup and unchanged identity
  and public-address checks. Deterministic exhaustion cancels queued fetches.
- Added reusable loopback HTTP wire fixtures and exact document-budget controls
  for difficult retained federation comparisons; focused qualification is not
  a claim of stock-peer or release readiness.

- Preserved resolver backend failures instead of treating SERVFAIL or native
  retry failures as missing records, retaining configured hosts/native lookup
  while preventing DNS search-domain substitution of URL authorities.
- Bounded outbound DNS validation under one shared A/AAAA caller deadline and
  stopped accepting a public answer when the other family timed out or failed.
- Kept temporary DNS failures retryable in incoming, outgoing and hydration
  workers; shortened their fetch-failure cache to 15 seconds and aligned the
  janitor with the receiver's three-attempt budget without touching live work.
- Preserved remote actor fetch errors through cache-miss resolution so DNS
  outages can retry and private-address refusals remain explicit instead of
  being misreported as missing accounts. Cached actors remain usable.
- Added a real loopback-DNS workload fixture, owned lookup cancellation tests,
  and bounded frozen-source recovery tooling for retained federation audits.
- Fixed RFC 9421 verification so explicit algorithm labels must match the
  actual RSA or Ed25519 key family; omitted labels retain key-directed checking.
- Rejected stale, malformed, bad-digest and invalid-authority modern signature
  requests before remote actor discovery, avoiding unnecessary fetch work.
- Bounded signature headers, dictionary members, components, parameters and
  current/historical key candidates before parsing or cryptographic work.
- Fixed fresh cached actor keys blocking explicitly declared RSA/Ed25519
  rotation, using expiring per-node refresh claims that cannot multiply network
  work across concurrent waiters and preserve valid historical-key verification.
- Added a reusable real-signature, SQL-actor, counted-fetch and Cachex fixture
  with 50 independent controls, including 33 new regression cases and
  original-source failure proof; this is not portable-actor or HA qualification.
- Improved private qualification guard failures with safe line/status diagnostics
  rather than silently failing before the tests begin.

- Apply current media admission to original and preview routes before cached
  thumbnails are served, preventing banned images from remaining visible.
- Compare parsed scheme, hostname and port for local media URLs instead of
  accepting remote hostname lookalikes through a string-prefix match.
- Build upload URLs from the selected storage adapter, including explicit
  local/S3 overrides and S3 media-proxy URLs, instead of the global default.
- Recheck actual file type and byte limits after upload filters so converted
  files publish correct metadata and cannot bypass avatar or size limits.
- Reject lossy legacy S3 migration names before cloud writes or local deletion;
  preserve complete local replicas and reject malformed/private S3 keys.
- Validate source-bound coverage contracts before probing tools or launching
  expensive tests, without blocking unrelated qualification cohorts.
- Use bounded fresh SQL for book catalogue references and current reader
  visibility policy instead of stale per-item cached hydration.
- Bind expected qualification inventories to their owning source, reject
  required files represented only by excluded tests, invalidate affected
  cached cohorts, and keep CLI diagnostics concise without hiding failures.
- Give deletion workers a bounded retry default, preserve configured queue
  overrides, and stop nested Oban inserts from retrying an aborted transaction.
- Keep account follow cleanup bounded and retryable, including inactive and
  pending actors. Roll back failed edge/Undo/counter updates together instead
  of silently completing deletion, and author Undo only for local followers.
- Preserve omitted fields during partial event edits, validate date changes
  against retained dates, and keep concurrent unrelated edits from overwriting
  each other by constructing updates against the locked current object.
- Authorize event banners through the existing uploaded-media ownership/type
  checks, reject invalid banner IDs cleanly, and reject non-events on the event
  edit endpoint instead of turning client mistakes into server errors.
- Retire committed object and cached HTTP response projections on connected
  backend nodes, without publishing uncommitted data or transferring bodies.

- Fixed committed user and relationship cache retirement across connected HA
  nodes so affected peer entries are evicted before relationship updates stream.
- Fixed runtime cache provider selection in user and account rendering paths
  so independent qualification nodes use real caches instead of retaining a
  compiled single-node mock provider.
- Avoided redundant follow-counter database writes when the stored count is
  already correct, preserving profile timestamps while still repairing counts
  supplied through stale account snapshots.
- Fixed cached following addresses after actor deletion or collection URI
  changes, including retry cleanup and concurrent cold cache fills.
- Fixed follow counter refreshes that reuse stale profiles, so restoring an
  original count still updates SQL instead of retaining intermediate counters.
- Deferred follow-relationship WebSocket events until the outer SQL commit,
  after cache effects, and coalesced intermediate changes within one transaction.
  Events reload current account and relationship state instead of stale profiles.
- Stopped duplicate no-op follow inserts from advertising acceptance or probing
  a peer as accepted when the persisted relationship is still pending.
- Made direct block/mute relationship writes invalidate policy projections at
  the outer commit, kept transaction-local policy reads on their own SQL
  connection, and serialized cold refills against physical-target cleanup.
- Fixed following-address invalidation to use its actual cache namespace and
  current profile visibility, retained expiration/TTL handling, and made friend
  projections lazy instead of querying them during every profile refresh.
- Preserved diagnostics for failed cache evictions even when later cache writes
  succeed, without misreporting already committed SQL changes as rolled back.
- Aligned account identity cache writes and invalidations with the outer SQL
  commit, reloaded persisted profiles before publication, and serialized cold
  refills against mutation so rollback and delayed writers cannot leak stale
  account state. Transaction-local identity reads bypass shared snapshots.
- Preserved remote nickname discovery and local qualified handles while
  protecting renamed/deleted identities and logging bounded cache failures
  without exposing malformed private profile entries.
- Deferred object-cache publication and local-warning HTML invalidation until
  the outer database transaction commits, discarding effects on rollback.
- Serialized cold object-cache refills against invalidation, reloaded committed
  rows instead of delayed writer snapshots, and kept transaction-local reads
  out of shared caches. Cache failures now retain useful database responses and
  bounded diagnostics instead of raising from unmatched result tuples.
- Protected media replica control files and private Syncthing namespaces from
  uploader and migration actions, and added idempotent per-replica exclusions
  for incomplete upload stages and retained migration recovery.
- Required a separate acknowledgement for destructive migration from default
  Syncthing roots; ordinary copy-only migration and unreplicated cleanup remain
  available without changing cloud destinations or acquiring a false HA lock.
- Added wall-clock and captured-output bounds for media commands, including an
  independent GNU timeout/gtimeout watchdog so closing a BE port cannot leave
  a silent decoder running indefinitely. Missing watchdogs fail safely.
- Kept temporary preview inputs worker-private and removed them after success
  or failure. Failed HTTP response bodies no longer reach preview decoders.
- Fixed optional video metadata extraction to select the first video stream,
  validate JSON dimensions and return a normal metadata miss for missing tools,
  malformed results or decoder failures instead of raising from tuple/map access.
- Applied bounded command handling to ffprobe and fallback blurhash processing,
  preserving audio duration/bitrate formats and validating fallback dimensions.
- Aligned the companion frontend's configuration workflows with the backend's
  `admin:read` and `admin:write` scopes. Failed saves no longer appear successful;
  session changes discard private responses, and federation-policy edits merge
  the acknowledged configuration instead of another request's cached settings.
- Added companion frontend regression coverage for configuration failures,
  session ownership, metadata invalidation and five settings-page save/retry
  workflows without production writes or additional backend build trees.
- Added regression coverage for live instance metadata, capability flags and
  ConfigDB typed branding/default transfer, alongside frontend metadata refresh
  repairs without introducing another backend configuration cache.
- Protected post/tag association from concurrent hashtag pruning, retried
  names deleted before lookup, and made object creation roll back orphan tag
  metadata on insertion failure, including idless objects.
- Made external-provider discovery conflict-safe and account provisioning
  atomic and repeat-safe, preventing orphan accounts or replacement bindings
  during concurrent callbacks; invalid form values return validation errors.
- Bounded scheduled-status lookup IDs before query encoding so malformed or
  overflowing route values return not found while ownership remains enforced.
- Removed the unused IP dependency from parameter-only rate-limit buckets so
  normalized identity protection survives absent forwarded address metadata.
- Fixed malformed optional ActivityPub hashtag names so null, numeric or
  structured names cannot reject otherwise valid posts before hashtag
  persistence; valid tags, content and original metadata remain intact.
- Made offset-based account, following, follower and familiar-follower pages
  use a deterministic descending ID order when callers have not chosen a sort,
  while preserving explicit sorts and their tie-breakers.
- Fixed the account query builder silently ignoring `is_active` criteria, which
  let inactive accounts appear in follower queries that explicitly excluded
  them. Kept active-state selection separate from approval/confirmation policy.
- Added hashtag identity regressions covering names that external sluggers
  collapse and genuinely independent PostgreSQL writers, without introducing
  slug-based identity or an unnecessary manual escaping layer.
- Ordered normalized hashtag batches consistently before insertion so workers
  receiving overlapping names in opposite orders do not take unique-index locks
  in opposing orders.
- Preserved local group owner/moderator roles when joining or approving a
  membership, and protected manager roles and bans when cancelling an old
  follow request. Accepted membership now takes precedence over stale pending
  state, with regression coverage for the complete local request lifecycle.
- Fixed group action feedback in the frontend to follow returned membership
  state and use the current API error handler instead of a removed JSON method.
- Corrected the frontend handling of backend signup confirmation, approval, and
  manual-login results, which intentionally contain no user access token.
  Added verified-account onboarding, persistent completion instructions, safe
  local sign-in return paths, and ownership-bound sensitive request coverage.
- Aligned frontend external-provider sign-in with the backend's nested OAuth
  authorization parameters and preserved callback state through the existing
  provider flow. Added frontend single-use callback validation, failure recovery,
  and capability-ready authentication workflow regression coverage.
- Preserved explicit private ActivityPub object audiences during inbox
  preparation, retained original object `cc` recipients, and replaced broad
  same-host collection guesses with exact or actor-advertised delivery paths.
- Fixed incoming standard `Image` updates across validation, known-object
  fetching, and persistence so authorized photograph edits no longer leave
  the original content and attachment unchanged.
- Fixed received trail discovery so explicit object recipients cannot be
  overridden by a public legacy Create envelope, and discovery opt-outs are
  respected before pagination.
- Fixed route calendar-day labels so western timezones do not move manually
  entered days backwards, and propagated editor refresh failures separately
  from already-saved route changes.
- Improved the frontend counterpart's route editing with identity-owned drafts,
  fresh opening/cancel behavior, exact untouched timing, preserved audience and
  attachments, duplicate-save protection, and truthful failure feedback.
- Improved frontend GPX import namespace/structure validation, preserved inert
  XML text without allowing declarations, and bounded derived route metadata.

- Fixed the frontend counterpart's source-less animation declarations that
  triggered Vite asset-rewriter warnings, with imported-asset origin coverage.
- Fixed frontend settings MFA initialization for asynchronously loaded backend
  security capabilities.

- Improved frontend profile refresh and account-specific scroll state, and
  prevented refreshed account notes from replacing unsaved drafts.
- Isolated and serialized private account-note saves, exposed failed saves and
  explicit retries, and clarified direct-message confidentiality in the frontend.

- Fixed paired frontend streaming capability changes so anonymous public and
  local streams react to explicit permission grants and revocations without
  requiring a new URL or OAuth token.
- Fixed reused list viewport ownership so route changes save and restore the
  correct scroll key, remount the incoming viewport, and cancel the departing
  list's pending measurements instead of contaminating another page's cache.
- Kept rendered native media-kind metadata consistent with the indexed feed
  filters, including MIME precedence and malformed attachment handling. Ordinary
  text/html Notes and text/markdown Articles are not classified as file media.
- Preserved publisher discovery opt-outs, Tombstone exclusion, bare-Audio
  eligibility and coordination namespaces in typed native discovery.
- Bound nested native SQL classifier references to their schema so concurrent
  index builds work under PostgreSQL's restricted index-builder search path.
- Aligned release notes with frontend pagination and capability-aware mobile
  navigation repairs. Existing group/source APIs remain unchanged; no new
  server endpoints, authentication permissions or background polling are added.
- Added recipient-bound NIP-42 authentication for known private Nostr inbox
  subscriptions on approved external relays, with matching acknowledgement
  checks before replaying requests and support for multiple local recipients.
- Hardened private relay authentication against stale challenges, subscription
  cancellation, recipient suspension and repeated signing/replay loops, while
  keeping public queries and ordinary policy refusals unauthenticated.
- Fixed native Nostr private-message readiness and delivery to honor only the
  recipient's advertised kind10050 inboxes, including consent withdrawal,
  instead of falling back to ordinary public or discovery relays.
- Fixed omitted native-ingest chat options so normal Nostr chat requests do
  not raise a strict-boolean exception before validating the recipient.
- Kept failed Nostr private-inbox metadata persistence retryable rather than
  acknowledging a preference update that was not saved.
- Fixed signed Nostr publishing so delivery-job insertion failures propagate
  to callers and local relay announcements wait for durable enqueueing.
- Fixed native Nostr private-message admission and receive filters to use the
  active local recipient rather than the gift wrap's random signing identity,
  while accepting standard recipient relay hints and expiration metadata.
- Kept operational private-message key, identity, storage and projection
  failures retryable instead of silently acknowledging or cancelling them;
  failed queue work releases its temporary ingest-dedup entry.
- Made repeated or rewrapped verified Nostr private messages reuse their
  committed chat object and activity, with strict sender and recipient checks
  instead of generating duplicate chats or trusting a mismatched stored row.
- Made account block cleanup transactional so failed block storage, follow
  rejection, subscription removal, counter updates or read acknowledgements
  cannot commit a partial moderation decision; evict account caches on exit.
- Fixed incoming ActivityPub Block and Undo failure handling and missing cached
  block targets so failures return explicit errors instead of success, nil or
  function-clause exceptions.
- Made follower snapshot repair conditional on the current relationship ID and
  state, so cancelled requests cannot be recreated or replacement rows removed.
  Recently changed accepted follows now have a ten-minute reconciliation grace
  window while old stale relationships can still be cleaned up. Protected work
  retries automatically and stays unique for its full pending lifetime.
- Preserved parser-produced body digest context through deferred ActivityPub verification, fixing legacy Content-Digest signature retries without storing another request body or trusting activity-supplied digest flags.

- Bound personal ActivityPub inboxes to URL-selected active local actors, kept recipient identity through signature retries, and rechecked delayed delivery ownership and addressing. Shared inboxes no longer interpret a body nickname as routing authority.
- Hardened cached remote actor redirects against malformed ports and credential-bearing URLs, and added personal signing identity regression coverage.

- Fixed ordered public-access withdrawal on authorized ActivityPub object
  updates, including canonical Create recipients, cached rendered content,
  pending delivery cancellation and late publisher audience revalidation.
- Bound follower synchronization coverage to the selected HTTP signature instead
  of borrowing unverified dictionary members or another signature format.
- Hardened synchronization header/URL parsing so malformed ports, line breaks
  and oversized values return ordinary invalid-input results rather than raises.
- Restored legacy follower synchronization by accepting the signature library
  decoded header-name list instead of incorrectly requiring a text value.

- Added configurable, per-owner serialized admission for local group creation,
  with atomic ownership, accepted follow, counters and post-commit setup handoff.
  Capacity and configuration failures now return explicit client responses.
- Moved group cache refresh and initial metadata work into a bounded,
  retryable post-commit worker without recreating an intentionally removed follow.

- Enforced status audience permissions at the final websocket rendering boundary,
  including loaded private objects inside public envelopes and follower access
  removed after subscription. Thread-containment opt-outs do not bypass it.
- Documented the hashtag-follow cap response in the Mastodon API contract and
  covered cap, repeat-follow and unfollow recovery behavior.
- Kept the direct-conversation deletion regression in normal test runs by
  waiting for asynchronous render workers and checking both event payloads
  without assuming an ordering the transport does not promise.

- Fixed quote deletion counters so visible quotes decrement their actual
  target URI instead of passing a boolean; hidden quote states stay uncounted.
- Refactored shared federation side effects into explicit collection,
  creation, update, announcement and chat boundaries without weakening
  collection ownership, permission checks or deferred streaming.
- Preserved revoked quote grants against repeat requests and stale approvals,
  while keeping distinct quotes independent.
- Fixed quote Accept/Reject error propagation and durable verification
  handoffs so failed consent work is not silently acknowledged, and rolled back
  failed quote-response effects so redelivery can retry the missing work.
- Bound quote revocations to the current authorization stamp under the
  ledger lock, preventing old stamp deletes from revoking replacement grants.
- Fixed native AT Protocol quote reconciliation for JSON-LD scalar references,
  legacy aliases and quote Link tags. Optional missing targets no longer reject
  the enclosing post, and canonical quotes or explicit withdrawals prevent
  unnecessary resolution of shadowed references. Mandatory reference and actor
  identity validation remain unchanged.

- Fixed incoming ActivityPub acknowledgement when the durable inbox job cannot
  be inserted: shared, addressed and signature-retry inboxes now return a
  retryable 503 instead of losing delivery behind a successful response, and
  follower synchronization waits for the main handoff to succeed.

- Strengthened native browser workflow gates to reject console warnings and
  WebSocket errors, prevent recursive source/output copies, exclude Git
  metadata, and surface cleanup or ownership-restoration failures.
- Applied the peer modal hit-testing lesson to the paired frontend while
  preserving captcha enforcement and unfinished-post discard confirmation.

- Kept pending follow requests visible in desktop, mobile and browser attention
  indicators without counting their notifications twice, guarded follow-request
  fetches by credentials and session ownership, and made server announcements
  reachable from the notification toolbar.
- Fixed account-switcher list keys on the returned links instead of only their
  nested buttons, preventing React warnings when the switcher is opened.
- Aligned companion frontend notification workflows with acknowledged marker
  boundaries, exact large-ID ordering, legacy read fallback and owner-bound
  fetch/read/clear responses. Credential hydration and filtered views no longer
  strand loading or hide applicable mailbox actions; home marker replies do not
  reset notification read state.
- Exposed cached NeoDB review and collection author handles through the existing
  batched lookup without remote fetches or guessed identities. Companion frontend
  notification banners now distinguish actors with identical display names and
  show human-facing addresses for protocol mirror accounts.
- Aligned companion frontend upload workflows with explicit draft cancellation,
  settled processing/error callbacks and bounded video metadata probes. Discarded
  drafts cannot regain obsolete uploads, and probe blob URLs are released.
- Aligned the companion frontend's media visibility with boosted originals and
  same-ID edits: changed sensitivity, warnings, review visibility or user media
  preferences reset stale reveals, while unrelated body edits preserve them.
- Hardened native discovery status association so private, blocked, inactive,
  invisible, and deleted publications cannot survive as fallback cards. Verified
  local IDs replace untrusted provider IDs, missing authors do not create broken
  status links, and malformed identifiers cannot reach PostgreSQL or JSON output.
- Aligned the companion frontend with the partial-status discovery audit:
  incomplete boosts now wait for their original author, and modern Mastodon
  server filter matches survive rendering without changing backend access
  controls or requiring social accounts for standalone catalogue records.
- Preserved playable RSS and Atom podcast enclosures and optional episode
  duration through native feed parsing and object persistence. Existing feed
  items gain or correct media metadata in place without duplicate Create
  activities; malformed timing and unsafe enclosure URLs do not discard entries.

- Hardened decoded rich-media metadata before JSONB persistence, preserved
  preview URL identity, normalized optional dimensions, warmed previews before
  streaming updates, and kept transient backfill failures retryable.
- Added bounded, HA-safe historical search-index reconciliation with durable
  checkpoints, asynchronous deletion recovery, current-visibility rechecks,
  capped ID pages, and protection against pending-job queue amplification.
- Preserved remote profile presentation while stored activities or live resource
  authority still reference the actor, including group and object-only previews,
  with indexed candidate selection and a late reference recheck before cleanup.
- Fixed stale Meilisearch documents when previously indexed posts become private,
  deleted, empty, or explicitly non-indexable; failed removals remain retryable.
- Fixed local-to-remote media migration so every UUID, flat, and sharded file is
  transferred independently, failed or changed sources are retained, and cleanup
  never recursively deletes sibling media. Migration now reports failures honestly
  and leaves backend selection unchanged.
- Made verified local upload duplicates reuse the existing file without writing
  another full-sized staging copy, while retaining actual-byte collision checks.
- Added secret-free OAuth metadata, authorization, token and callback failure
  stages for Bluesky linking, while preserving generic browser failures and
  existing third-party-login privacy controls. Malformed token claims now reject
  normally instead of raising, and credentials must fit encrypted-store limits.
- Made OAuth callback state consumption atomic under concurrent callbacks and
  honored short positive PAR expiries instead of extending them to a minute.
- Reported imported ISBNs stored in the wrong ISBN-10/ISBN-13 field and excluded
  those malformed fields from book-library duplicate matching, while preserving
  peer metadata and valid independent identifiers for administrator review.
- Added administrator review and explicit correction of local book-library
  display metadata, with fresh authority checks, bounded inputs and full-state
  revisions that reject stale saves even within one timestamp tick. Corrections
  preserve shelves, reading progress, dates and remote catalogue objects and
  do not create posts, notifications or federation jobs. Equal ISBNs remain
  review hints rather than an automatic catalogue-merge shortcut.
- Validated book override limits against PostgreSQL's stored JSONB text size,
  preventing compact-JSON spacing differences from making a saved entry
  unreadable; rejected NUL metadata as invalid input rather than a database error.
- Rechecked existing Likes after acquiring the object mutation lock, preventing
  concurrent deliveries with different activity IDs from duplicating the Like
  or its notifications while preserving independent actors' reactions.
- Added downstream Gancio-style action and public Note/Event contracts for
  ownership, state preservation, repeat delivery and the incoming Unfollow path.
- Separated listing-ownership checks, reserved account deletion and publisher
  result handling into focused pipeline helpers without changing their policy.
- Documented native select and split-control workflow comparisons with
  browser geometry qualification rather than treating peer UI fixes as irrelevant.
- Added real signed-POST regression coverage for Create, Update, Delete, Follow
  and Undo signer-to-actor binding, embedded actors and tampered request bodies.

- Made remote-fetch intentions durable within parent transactions and deferred
  target locking until after commit, preventing opposite-order quote/reply
  scheduling from deadlocking while preserving rollback and retry behavior.

- Added a bounded, resumable operator book-library quality audit for malformed
  ISBN metadata and same-reader duplicate candidates without remote hydration,
  destructive merges, reading-state changes, posts, or notifications.

- Documented the Sharkey native layout/clock comparison and accompanying frontend lifecycle repairs; this batch does not change backend federation behavior.

- Preserved immediate outbound connection and private-address rejection errors
  across pool worker startup races instead of returning an uninformative
  `:noproc`, flushed completed startup monitors, and removed failed opening
  routes before publishing the result so rapid retries do not reuse them.
- Preserved explicit destination HTTP-version preferences through HTTP CONNECT
  and SOCKS tunnels while keeping proxy-hop negotiation and verified TLS separate.
- Fixed public-only direct HTTP address pinning to honor an explicitly requested
  IPv4 or IPv6 socket family after validating every DNS answer, without allowing
  mixed public/private answers or silently falling back to another family.
- Fixed optional ForceMention configuration so parent and quoted-author
  switches are honored independently, including explicit false values,
  without losing the enabled-policy defaults.
- Fixed quiet quotes turning quoted-author delivery into visible mentions in
  outgoing ActivityPub tags and Mastodon API responses. Explicit typed mentions
  and configured ForceMention tags still work; identical tags are deduplicated.
- Preserved exact-object local content warnings across remote edits, native
  representation upgrades, and stale refetch writers without blocking author
  content changes or forcing posts public. Clearing a warning releases the
  override; a targeted migration recovers only the latest explicit staff
  decision across Create aliases, never profile-wide or withdrawn warnings.
- Kept content-warning persistence and object-deletion races as normal service
  errors instead of raising while an administrator updates a status.
- Fixed local replies from protocol adapters that supply cached Activity structs
  by resolving the persisted parent and applying the normal visibility, type,
  reply-policy, and inherited group checks before building the reply.
- Bound staff report-note mutations to their actual report, rejected missing
  or non-report targets before changing notes, and made missing, overflowing,
  and concurrently deleted note IDs return normal client errors.
- Fixed attachment cleanup after local-storage path hardening by passing
  relative storage keys to uploaders and rejecting foreign or lookalike URL
  prefixes before deletion. Failed storage operations retain upload metadata.
- Scheduled related quote/reply, featured-pin, outbox and reply-collection
  fetches as atomic, lock-ordered batches so opposite remote item orders do not
  deadlock concurrent incoming transactions. Transient enqueue failures remain
  retryable instead of silently completing incomplete backfills.
- Fixed remote quote, pin, outbox, imported-thread, reply and FediBuzz fetch
  scheduling so old terminal jobs do not permanently block recovery. Pending
  work stays unique, terminal outcomes have a bounded cooldown, and quote
  diagnostics identify jobs without exposing private target URLs.
- Routed public event object/activity browser links to the dedicated event
  workflow on Unfathomably/Soapbox frontends while keeping legacy routes for
  other frontends and preserving private-event visibility checks.
- Hardened vendored geospatial providers so logs do not expose address queries
  or provider credentials. Encoded Nominatim parameters, preserved OSM object
  namespaces, and made missing or unavailable selected venues explicit API
  errors instead of silently creating or updating locationless events.
- Fixed legacy HTTP-signature key URL normalization so `/publickey` and
  `/main-key` remove only the final endpoint suffix, preserving earlier actor
  path components, queries, and repeated names instead of resolving the wrong
  actor. Added regression coverage for these compatibility forms.

- Added authenticated, local-only author/work/edition catalogue discovery with
  bounded keyset pages, literal title search, private-audience filtering and
  editor DTOs that do not turn bibliographic records into timeline statuses.
- Stopped book catalogue Create and Update maintenance from generating mention
  notifications, while retaining normal social-post notification delivery.
- Preserved uploaded book-cover MIME metadata and rejected missing or
  unowned selected covers instead of silently dropping them on catalogue saves.
- Kept locally authored book catalogue maintenance off public, home and
  ordinary status streams, while preserving social posts and native entries.
- Added distinct local book-catalogue Author, Work, and Edition authoring
  templates with typed cached references, optional uploaded image covers,
  checksum-valid edition identifiers, and same-type owner-only edits. Catalogue
  API responses expose resource identities rather than fake social statuses;
  the dedicated frontend creation/editing workflow remains in qualification.
- Rechecked notification recipients against the shared database at push enqueue/send and stream dispatch/render boundaries, preventing stale staff roles, account switches, or deactivation from authorizing delayed deliveries; removed the redundant queued-user preload without expanding supported push alerts.
- Unified report staff-policy checks across HTTP authorization, recipient queries, notification reads/counts, direct creation, and dispatch; malformed role lists fail closed, revoked privileges hide retained report history, and remote actors bypass local-only activity tracking.
- Added an explicit plaintext staff report comment extension while retaining the legacy sanitized comment field for rolling frontend compatibility, and handled malformed comment values without render failures.
- Made local media publication atomic, rejecting conflicting or unsafe paths
  instead of exposing partial copies or silently accepting corrupted files.
- Bounded websocket subscriptions, tracked ping timer cleanup, and kept OAuth
  tokens and raw client payloads out of streaming failure diagnostics.
- Fixed frontend still-image fallbacks so canvas failures do not hide valid
  images, and preserved accessible account names in failed-avatar placeholders.
- Improved companion frontend audio discovery with optional-duration handling,
  readable media clocks, validated links and publisher handles, and independent
  accessible column-title return-to-top controls.
- Improved the companion frontend's configured-color button contrast and
  discovery search lifecycle, including shared query state, obsolete timer
  cancellation, visible signed-in search, and route-owned tab/filter state.
- Preserved old and escaped media-proxy ban-cache keys during rolling upgrades,
  including preview aliases and symmetric removal, so cosmetic filename
  encoding changes cannot bypass existing moderation decisions.
- Check inline-image tempfile allocation and writes, close storage descriptors
  before handing files to uploaders, and apply the same inclusive byte limit
  to inline and multipart uploads.
- Escape Unicode and reserved characters in media proxy filename hints while
  preserving existing percent escapes and the original signed remote URL.
- Stage and validate emoji pack imports before publication, coordinate local
  pack readers and writers, and recover interrupted replacements from private
  ownership-checked journals without deleting historical or operator assets.
- Retire deleted emoji cache entries during reload and rotate bounded pack
  recovery passes so conflicting journals cannot starve later packs.
- Calculate emoji pack download metadata before paginating its file list so
  count-only and partial pages cannot poison the shared archive cache.

- Hardened local emoji pack manifest loading so corrupt JSON, invalid inventories,
  and malformed names return explicit errors without modifying operator files or
  crashing the pack catalogue.
- Fixed fallback emoji pack metadata updates for both string-keyed and
  OpenAPI-cast bodies, validating HTTP status, response bytes, URL safety, and
  declared archive members before saving a checksum; failed remote downloads
  return a documented gateway error and preserve existing metadata.
- Made direct emoji pack imports reject invalid URLs and response bodies before
  directory creation, and refuse to overwrite packs created during a download.
- Continued the tiered peer audit with ten compact primary-patch reviews and
  recorded harder comparisons for scheduled work, account moderation, immutable
  delivery payloads, bounded alternate discovery, and test-harness success
  criteria. This checkpoint does not claim backend runtime repairs or deployment.

Peer-audit status: reviewed another 20 authored peer patches in the staged
small-patch pass. Frontend notification and tooltip repairs are recorded in the
FE changelog. Protocol, security, and reconciliation findings remain explicitly
open for harder native comparisons; qualification and deployment are pending.

- Hardened remote emoji pack downloads against malformed checksums, metadata,
  file inventories, unsafe local aliases, missing archive entries, and failed
  HTTP responses without rejecting valid refreshes, lowercase checksums, or
  separately hosted fallback archives.
- Preserved fallback pack metadata and returned file counts, encoded pack
  names as query values, and distinguished client mistakes and remote gateway
  failures from genuine local storage failures in pack API responses and
  their OpenAPI descriptions.
- Fixed remote emoji installation races by publishing complete files without
  overwriting a concurrent winner, rechecking late shortcode arrivals, and
  using exclusively owned random staging files instead of VM-local names.
- Rejected malformed queued emoji URLs and empty successful responses before
  they can crash the worker or permanently install a blank image, while
  preserving CDN hosting, actor-host admission, size limits, and retryable
  transport failures.
- Preserved cached posts and activity envelopes still required by local book
  libraries or scheduled replies and quotes during automatic and manual pruning,
  including duplicate envelopes and supported parent-ID aliases. Bounded
  reference snapshots defer cleanup rather than silently dropping protections.
- Protected scheduled attachment snapshots and legacy upload IDs, retained
  book-library presentation metadata, and reported inline images from cleanup
  after their original post is removed, with indexed workflow references.
- Extended media cleanup protection to profile images, book covers, model
  files, nested specialized-object fields, and inline article images through
  indexed URI projections instead of attachment-only checks.
- Protected uploaded media still referenced by live posts or retained edit
  history from attachment cleanup, kept failed storage deletions retryable
  without discarding upload metadata, and replaced full-table upload scans
  with indexed, bounded cleanup lookups.
- Prevented stale object writers and specialist representation updates from
  restoring deleted content or edit history, using the current PostgreSQL row
  under one deletion-aware write lock through cache updates.
- Reduced attachment cleanup jobs to ownership and media metadata instead of
  retaining deleted post bodies and revisions, and stopped queueing cleanup
  jobs for objects without attachments.
- Fixed warm block and mute projections after physical account deletion while
  preserving moderation policy for soft-purged remote actors. Queued deletions
  retain the actor URI so interrupted cache cleanup can retry after the account
  row has already been removed.
- Fixed account deletion cleanup so failed purges and refused activity deletes
  remain visible to retrying workers instead of reporting successful deletion
  while content remains. Deletion workers now use authoritative database rows
  and no longer cancel jobs merely because actor caches miss or database
  lookups fail. Remote ownership checks and staff-only report evidence remain
  intact, with focused regression coverage for both.
- Rebuilt account caches from authoritative database rows after updates so
  follow acceptance cannot restore stale counters, profile data or activation
  state. Unchanged updates reload without forcing writes, and missing accounts
  return a stale changeset instead of repopulating a deleted identity.
- Restored operator-configured local NSFW classifier access without relaxing
  federation destination checks. Classifier requests now encode media URLs,
  refuse redirects and failed HTTP responses, and validate numeric scores.
- Corrected group-wrapped Like regression fixtures to provide the required
  origin corroboration rather than bypassing cross-actor verification.
- Added the missing archive-approver foreign-key lookup index for account
  cleanup, using concurrent creation, bounded session-local DDL settings,
  definition checks and safe retries of incomplete index builds.
- Reserved federated account Delete delivery before destructive local effects,
  so queue rejection cannot silently purge an account. Later effect failures
  roll back the reserved job and deletion, and invalidate rolled-back identity
  caches instead of leaving the account apparently deleted.
- Stabilized repository keyset streams for janitors, account cleanup and exports
  by replacing incompatible query ordering, including zero and negative IDs in
  the first batch, and rejecting invalid batch sizes or grouping modes.
- Kept account deletion and message deletion privileges separate, and fixed
  admin account deletion responses so rejected operations cannot report success.
  Batch failures stop later removals and retain moderation records for accounts
  actually removed; unknown targets return not found instead of raising.
- Serialized instance health updates across backend nodes so concurrent delivery
  failures retain their counters and endpoint history, and slow NodeInfo probes
  cannot restore stale failure state or erase a newer recovery.
- Preserved remote actors' supplied followers collection URLs when they omit
  a following collection, so discovery retains the correct URI and oversized
  or malformed values reach normal validation instead of being overwritten.
- Fixed urgent cleanup of obsolete account backups when a delayed deletion
  already exists, reusing and activating scheduled work without restarting
  executing or suspended jobs or reviving completed work.
- Corrected the actor-profile Update identity validator's module reference so
  profile updates use the existing ActivityPub object-ID validation path.
- Made Worlds curation ordering deterministic when staff-defined positions and timestamps tie, while preserving sparse manual positions after deletion.
- Fixed health checks on active-active deployments to measure the node-local
  Ecto connection pool rather than all connections to the shared database, and
  return unhealthy reports for bounded database-probe failures without
  interpolating configured database names into SQL.
- Continued native peer-commit comparisons with a frontend composer lifecycle
  repair and focused regression coverage. Backend filter identity, PostgreSQL
  repository, library ordering, and test-cache boundaries were reviewed without
  copying incompatible foreign implementation details.
- Stopped printing supplied account-creation passwords in CLI confirmation
  output and added bounded `--password-stdin` input without changing the
  default generated-password/reset-link workflow.
- Hardened translation input and cache handling so malformed values return
  client errors, anonymous language fallback is safe, cached results respect
  provider enablement, and cache keys preserve provider and language identity.
- Reject standard ActivityStreams actor-profile Updates whose object identity
  differs from the updating actor, without imposing actor identity on owned
  content objects.
- Return clean MFA confirmation errors for missing setup state and malformed
  codes before generating recovery codes or changing security settings.
- Return HTTP client errors for unsupported request Digest algorithms while
  retaining SHA-256 validation and parser body-size handling.
- Kept notification content filters safe for specialized objects with missing
  or malformed optional content, while preserving normal text matching.
- Normalized and deduplicated bulk hashtag names before persistence, preserved
  valid names alongside malformed optional entries, and skipped empty batches.
- Made expired web-push endpoint retirement idempotent and credential-aware so
  concurrent responses cannot delete replacement subscriptions, and bounded
  parent, child, and notification delivery age to prevent stale backlog fanout.

- Preserved Web Push subscriptions on payload, authorization and rate-limit
  failures; only missing or expired endpoints retire the subscription. Added
  independent per-subscription delivery jobs, bounded Retry-After handling,
  fanout deduplication, and stale-delivery expiry without queuing payload secrets.
- Hardened the final Web Push transport boundary for legacy endpoints and made
  transient notification database failures retry instead of cancelling delivery.
- Fixed About-page locale navigation and stale response handling, and made both
  frontend reply-participant controls keyboard-accessible.
- Made per-application settings reads authoritative and serialized recursive
  patches against the current database row, preventing stale cached users from
  overwriting settings across successive requests or HA nodes. Unchanged patches
  avoid redundant user writes.
- Added account-search continuation links, validated offset bounds, and stable
  ordering for equal search ranks so clients can page account results.
- Improved event detail wrapping on narrow screens, restored map access at zero
  latitude or longitude, and removed nested link/button navigation.
- Recheck both activity and object visibility when listing bookmarks so a
  historic bookmark cannot retain access after unfollowing or audience changes,
  while pagination continues past entries that are no longer accessible.
- Preserve an event's existing place when an unrelated edit omits location,
  while explicit null location IDs still clear it and resolved replacements
  remain authoritative, with location-edit regression coverage.
- Fixed bounded Nostr relay metadata truncation so Unicode relay names,
  software URLs and versions remain valid UTF-8 and safe to render as JSON,
  with regression coverage for split characters and exact byte boundaries.
- Fixed missing ActivityPub collection actors so follower, following,
  outbox, audio-library, featured and moderator requests return 404 rather
  than an internal error, including paginated requests.
- Kept contradictory legacy direct-message pins out of public featured
  collections by using the same visibility predicates as object fetches.
- Hardened OAuth provider failure diagnostics so raw credentials and
  connection assignments are never dumped, while useful failure categories
  remain visible; application inspection now omits client secrets.
- Rejected malformed OAuth token parameters and session values before
  database lookup, preventing credential-shape errors from raising.
- Hardened registered OAuth callbacks against browser-normalized control
  characters and backslashes without dropping native callback support.
- Expanded the peer-commit audit with bounded shared frontend dependency
  refreshes and primary-backed security/workflow follow-ups, distinguishing
  implemented changes from remaining qualification and source comparisons.
- Advanced the matrix's shared-dependency pass by checking current official
  package metadata, preserving incompatible major upgrades for explicit review,
  and strengthening the frontend's browser-fixture and async-test foundations.
- Kept valid remote WebFinger actor and subscription links when later links in
  the same discovery document contain blank or malformed values, with
  regression coverage for both ActivityPub self-link media types.
- Completed fixed-SHA primary capture and full-corpus structural triage for the
  remaining 1,250 matrix commits, separating evidence-backed exclusions from
  pending federation, workflow, dependency and security lessons.
- Bound profile-verification Link headers to the fetched resource's context,
  preserving same-context anchors and resolving relative targets against the
  final response URL without trusting another page's asserted backlink.
- Added incoming emoji-reaction regression coverage for empty selections,
  JSON null, blank content and non-string values, following the snac2 audit.
- Improved the paired frontend's native route imports so missing KML altitude
  stays unknown, oversized tracks cannot supply partial statistics, and sampled
  disconnected map previews obey their global point budget. Recorded the
  bounded Wanderer adaptation without closing its unfinished release review.
- Updated the native captcha dependency to 1.0.4, carrying its upstream BSD
  compiler fix with native image-generation regression coverage on Linux.
- Updated shared installation requirements and OpenBSD runtime guidance,
  including rebuilding login-class capabilities and using the pinned toolchain
  instead of outdated package-version assumptions.
- Normalized whitespace before legacy HTTP Signature parameter names so
  signatures with `algorithm` before `keyId` use the same key during
  verification and actor lookup, matching peers such as NodeBB.

- Match fully qualified local account handles against the entire literal host,
  preventing suffixes and look-alike domains from resolving to local accounts
  while preserving exact remote lookups and leading-`@` handle syntax.
- Fixed public inbox forwarding so explicit direct-message markers on either
  the activity or its object override Public addressing, including fragment
  Updates, and added regression coverage for canonical-document hand-off.
- Improved event calendar downloads with canonical identifiers, creation and
  update timestamps, cancellation status, usable physical/online venues, and
  UTF-8-safe line folding and text escaping.
- Fixed malformed cached event dates and private/non-event calendar links so
  they return normal client errors instead of server failures, and validated
  federated event endpoint ordering without rejecting equal instants.
- Added bounded cryptographic verification of forwarded `eddsa-jcs-2022`
  ActivityPub proofs, with exact actor-authorized assertion-key selection,
  published interoperability vectors and tamper/replay regression coverage.
  Canonical-origin, author and visibility checks remain mandatory; invalid
  proofs cancel explicitly while transient key fetches remain retryable.
- Fixed followed-tag cleanup and concurrent follow/prune races by preserving
  subscriptions, locking tag candidates before rechecking references, and
  returning normal errors for tags pruned before a follow can be inserted.
- Made the scheduled hashtag janitor reuse conflict-safe pruning and limit
  each cleanup batch to 1,000 candidates, with real two-connection regression
  coverage for both follow/prune orders and the scheduled cleanup path.
- Hardened RFC 9421 signature expiry derivation for malformed creation times
  and corrected replay-window test units, following the Gancio peer review.
- Accepted exact same-host, standard-port HTTP-to-HTTPS fetch upgrades for
  legacy ActivityPub identifiers without changing document or actor identity
  checks. Host, custom-port, path, query and credential changes remain outside
  this exception, as do HTTPS downgrades.
- Restricted moderation report assignments to active local staff with the
  same configured report privileges required to open the report API. Missing
  assignees now return a client error instead of a controller failure.
- Fixed frontend avatar recovery when hydration or a profile edit replaces a
  previously failed image URL, while preserving the caller's failure callback.
- Kept stale follow-request approval and rejection actions from changing an
  already-decided relationship or publishing another response, using a
  transactional pending-state claim before persistence. Explicit follower
  removal remains supported, and approval of legacy requests without a stored
  Follow activity returns a client error instead of a controller failure.
- Hardened the paired frontend's catalogue lookup against stale account, server
  and selection results, without changing canonical book identities or turning
  quiet library updates into timeline posts.
- Switched event/location timezone lookup to the supported spatial-index
  backend, with concurrent-lookup and failed-reload regression coverage;
  documented boundary-data installation instead of relying on an absent cache.
- Made public-status recounts lock the current account row before counting,
  include all supported timeline object types, and exclude private posts,
  catalogue records, and Tombstones without overwriting concurrent updates.
- Fixed duplicate Delete effects against stale HA object caches so an already
  deleted post cannot decrement its author's status count again.
- Fixed local counter janitor rotation so unchanged accounts also advance the
  maintenance batch instead of repeatedly starving later accounts.
- Protected native actors, quiet book libraries, and owned native resources
  from abandoned-registration cleanup, with a shared candidate/recheck policy.
- Fixed block request cleanup to honor the configured reverse-unfollow policy
  while still rejecting pending requests and retiring stored outgoing Follow
  envelopes after their relationship rows have been removed.
- Corrected native captcha image data URLs to advertise GIF, matching the
  generator's actual bytes instead of incorrectly claiming PNG.
- Recognized successfully resolved forwarded clients even when their configured
  address equals the socket peer, while preserving explicit proxy trust and
  rejection of forged headers from direct clients.
- Fixed paired frontend account, location, username and composer lookup races:
  obsolete results cannot replace newer searches, cleared inputs and unmounted
  pages cancel their queued work, and separate composers no longer share requests.
- Accepted bounded sparse-index recipient objects emitted by older Mbin/PHP
  senders, normalizing them to ordinary recipient arrays while rejecting
  malformed keys, invalid identifiers, and oversized objects.
- Kept duplicate verified identity statements from consuming the bounded
  distinct-identity capacity before later valid statements can be considered.
- Preserved ActivityPub Delete delivery receipts across failed or partial
  inbox-job scheduling so retries still reach non-followers who fetched the
  object, and clear those receipts only after direct and relay jobs are queued.
- Preserved bounded public audio playback alternatives in received Audio and
  Funkwhale discovery, including track-level listen URLs when upload details
  are absent and an MP3 fallback only for approved Funkwhale listen endpoints.
- Fixed repeated signer discovery between HTTP signature verification and
  identity mapping by reusing the verified request identity while retaining
  payload-actor checks.
- Fixed malformed optional quote references so invalid URLs, JSON-LD values,
  legacy aliases, and quote Link tags no longer reject otherwise valid posts;
  preserved explicit quote withdrawal.
- Added a functional HTML-selector startup and deployment check so incomplete
  generated Floki dependencies are caught before a node accepts traffic.
- Retried streaming delivery once when its registry is replaced during an
  application restart, instead of re-raising the already-recovered registry
  teardown error.
- Accepted independently confirmed cross-domain WebFinger handles without
  allowing third-domain delegation or treating missing actor links as proof.
- Applied account domain blocks to both custom-handle and actor hosts across
  timelines, streaming, notifications, and search, preserving followed-account
  exceptions where those already apply.
- Refreshed cached reply counts after atomic object updates by returning the
  updated row from PostgreSQL, so new replies and deletions reach timelines.
- Preserved an explicitly empty query delimiter in signed ActivityPub object
  fetch request targets for peers that verify the exact URL path and query.
- Cancel unreadable per-inbox ActivityPub publisher payloads instead of sending
  malformed JSON or retrying a permanently bad queued delivery.
- Rejected malformed remote WebFinger subject authorities, including invalid
  ports, before attempting canonical-account refetches.
- Prevented a delayed remote quote grant from authorizing a different quoted
  target after an edit, and made a removed quote ledger row fail cleanly.
- Added per-caller allowance and reset headers to throttled API responses while
  keeping those responses uncached and preserving public-feed cacheability.

- Signed the full path and query of query-bearing ActivityPub inbox URLs so
  peers verifying `(request-target)` can accept outbound deliveries.
- Prevented attachment cleanup from deleting another actor's upload when a
  deleted post reused its media URL.
- Accepted Mastodon-compatible `unresolved` filtering for admin reports and
  allowed `resolved=true&unresolved=true` to retrieve both report states while
  preserving the endpoint's existing default.
- Kept reported-post snapshots attributed to the reported account, rather
  than the reporter, when the original activity has already been deleted.
- Strip NUL bytes from fetched rich-media HTML and oEmbed text before preview
  cards reach PostgreSQL JSONB storage, avoiding repeatable failures on
  malformed remote metadata.
- Accepted JSON-LD IRI-shaped remote quote URLs while ignoring malformed
  optional quote references instead of rejecting an otherwise valid post.
- Hid malformed remote BookWyrm ISBNs from reading discovery instead of
  presenting them as valid edition identifiers.
- Rejected overlong ActivityPub object and activity IDs before PostgreSQL
  B-tree indexes can raise permanent insertion errors during federation.

- Made the Meilisearch rebuild task stop on rejected, malformed, or network-failed
  document batches instead of reporting a successful run with missing documents;
  accept both current `taskUid` and legacy `uid` enqueue receipts.
- Kept healthcheck memory reporting available when Recon is not present in a
  production build, using Erlang's built-in memory total as the fallback.

- Added a bounded `Retry-After` interval to rate-limit refusals using the
  remaining bucket lifetime, and kept those per-caller 429 responses out of
  shared caches.
- Kept duplicate Create envelopes for one event from consuming public event-discovery pagination slots and hiding distinct upcoming events.
- Rejected malformed remote WebFinger subjects with blank or invalid account parts before URL comparison, preventing remote discovery crashes.
- Hardened Meilisearch search and indexing calls so proxy error pages, non-2xx
  responses, and malformed search payloads return bounded errors instead of
  raising while rendering a search page or processing an index job.

- Kept Meilisearch rebuilds moving past malformed remote Notes by falling back
  to the stored insertion time for missing or invalid publication dates and
  skipping unindexable content without crashing the stream or retrying its job.
- Kept owner-signed Accept and Reject responses for federated Library actors
  attached to the original Library Follow, rather than changing a relationship
  with the owner's personal account.
- Required an anonymous public fetch before displaying unaddressed Worlds
  resources, preventing signed-fetch-only route or catalog details from leaking
  through direct URL resolution while retaining public unaddressed resources.
- Prevented Hackney from following redirects inside the adapter for
  public-only federation and media fetches, so every redirect destination
  passes the existing public-address policy before a request is sent.
- Selected actual model or archive files rather than cover images as the
  downloadable resource for locally published Manyfold-compatible models, and
  rejected image-only model submissions without a canonical reference.

- Distinguished federated works from editions in the native book catalogue
  so the frontend can identify the publication a reader is selecting.
- Retired malformed outbound federation jobs and actor Deletes whose signing
  account no longer exists instead of repeatedly crashing the publisher.
- Kept malformed structured request parameters in a shared rate-limit bucket
  instead of raising while deriving parameter-based limiter keys.
- Published a human post URL before the playable media URL for public native
  Audio objects, so Mastodon-style peers link to the post without losing audio
  playback; non-public Audio keeps its direct media URL first.
- Made invite-backed registration atomic so failed signups do not consume
  invitations and concurrent signups cannot exceed an invite's use limit.
- Rejected malformed image data URIs as normal invalid-image errors instead of
  raising during profile or media upload preparation.
- Allowed OAuth native-app loopback callbacks to use an ephemeral port while
  keeping the registered IP literal, path, and query exact; all other redirect
  URIs still require an exact match.
- Generated thumbnails for supported image and video URLs whose remote HEAD
  response reports a generic octet-stream type, rather than discarding the
  preview before the signed media GET can decode the content.
- Kept public-address validation mandatory for federation and rich-media HTTP
  pools, including redirected signed-document fetches, even when inherited
  request options contain `public_only: false`.
- Cleared birthday, location, identity proofs, and actor-extension metadata
  when purging deleted accounts, without changing the existing preserved
  account identifiers used by federation deletion cleanup.
- Kept ActivityPub fetch tracking active when credentialed or deliberately uncached reads bypass the response cache.
- Normalized case variants in account-confirmation resend rate-limit buckets
  without changing the original values passed to account lookup.

- Kept authenticated and signed ActivityPub reads out of the shared URL-only
  response cache, with private no-store headers and a cache-hit bypass for
  routes that explicitly set `skip_cache`.

- Require public network destinations for outbound ActivityPub inbox delivery,
  including inbox URLs supplied by remote actor documents.

- Retired quote grants and counts when an explicit ActivityPub Update removes a
  quote, and prevented late quote approvals from restoring a withdrawn quote.
- Made follow-request rejection idempotent and cleared pending relationships
  that have lost their stored Follow activity instead of failing the API action.
- Kept federated reading-shelf members visible when an empty cached collection
  snapshot precedes later signed membership updates.
- Kept private ActivityPub Create deliveries out of public music-catalog browse
  and search results, even if their embedded objects claim a public audience.
- Kept private ActivityPub Create deliveries out of public audio-object browse
  and search results, even when their embedded Audio objects claim a public audience.
- Refused local repeat requests for statuses the requesting actor cannot view,
  matching the visibility protection already used for favourites.
- Trusted forwarded client IPs only from explicitly configured reverse-proxy
  peers, preventing direct LAN clients from spoofing IP-based limits or blocks;
  removed the site-specific LAN client range from shared defaults.

- Rejected ActivityPub Updates that attempt to change an existing post's quote
  target, rather than silently accepting a wire object that disagrees with the
  stored target and its quote-authorization ledger. Explicit null withdrawals
  now remove the old quote and authorization without treating partial Updates
  that omit the quote field as withdrawals.
- Validated remote actor identifiers and relationship collection URLs against
  their PostgreSQL column limits, preventing permanent overlong federation
  inputs from becoming repeated database errors.
- Shared ISBN checksum validation between book discovery and shelf metadata,
  rejecting malformed shelf ISBNs and cleaning older bad values on shelf moves.
- Kept exact-ISBN catalog searches on the matching edition or its work instead
  of linking to a different edition, and rejected malformed UTF-8 queries cleanly.
- Forgejo repository discovery now preserves issue-tracker capability, hiding issue counts and actions when a repository has disabled issues.

- Cancelled remote object fetch jobs when decoded peer JSON contains values
  PostgreSQL cannot store, instead of retrying the same deterministic failure.
- Accepted relay-style ActivityPub follow responses that contain the local
  actor document instead of the Follow activity, but only when an outstanding
  local Follow to the accepting actor identifies the request.
- Cleared stale quote-authorization URIs from the ledger and mirrored quote
  object when an accepted grant is revoked or rejected.
- Kept Meilisearch delete jobs effective after janitor pruning removes their
  source object row, and made failed Meilisearch HTTP deletes retry instead of
  silently reporting success.
- Rejected ActivityPub JSON containing NUL before it reaches PostgreSQL JSONB
  inbox jobs or fetched-object storage, returning a client error for inbox
  deliveries instead of a database exception.
- Returned not-found for private cached remote posts on static notice and
  frontend fallback routes instead of redirecting to their canonical URLs or
  rendering the app shell to unauthenticated visitors.
- Rejected empty or malformed login credentials before LDAP authentication so
  an LDAP server's successful unauthenticated bind cannot advance an OAuth or
  browser login to the MFA step.
- Required the known author of an ordinary post or actor to sign its incoming
  Delete, instead of treating another account on the same host as its owner;
  explicit local and remote group moderation remains supported.
- Rate-limited both browser and API MFA code checks at the backend so requests
  cannot bypass login throttling by moving directly to an MFA endpoint.
- Preserved local viewers' active reblog mutes when an account moves, including
  viewers who did not follow the old account, without overwriting existing mutes
  or duplicating them when the move job is retried.

- Kept stale remote group and source actors discoverable while retained posts
  addressed to them still exist, preventing janitor cleanup from hiding active
  communities whose posts are authored by their members.
- Kept quoted private objects out of Mastodon status embeds and local quote IDs
  even when a remote Create envelope advertises a broader audience.
- Limited password-reset requests by normalized target as well as client IP,
  preventing case variants and distributed clients from flooding one inbox.
- Send FEP-044f quote-authorization revocations to remote quoters when a local
  quoted post is deleted, using bounded background batches so deletion does not
  wait for federation delivery.

- Stopped blocked actors' mentions from creating hidden unread notification
  rows that could inflate counts or reappear after an unblock, applying the
  same guard to local and federated Create activities.
- Keep boosts of blocked authors out of timelines even when a remote Announce
  addresses only Public or followers rather than naming the original author.
- Preserved NeoDB catalogue descriptions supplied as rich-text maps or legacy
  encoded text in the local Worlds cultural discovery results.
- Kept pending TOTP setup stable across page refreshes and prevented the setup
  endpoint from replacing an already-confirmed authenticator.
- Restricted group/source WebFinger lookups to public network addresses and
  the federation pool, including XML discovery fallbacks.
- Resolved XML WebFinger group and source handles through the hardened shared
  resolver while retaining compatibility with JSON-only peers that omit a
  Content-Type header.
- Kept unrelated query parameters out of ActivityPub outbox pagination links,
  following the collection-link hardening found in WordPress ActivityPub.
- Required the current second factor to disable MFA or regenerate recovery
  codes, cleared old recovery hashes on removal, and stopped the legacy GET
  endpoint from issuing new codes while MFA is active.
- Ignored malformed non-object entries in legacy ActivityPub attachment lists
  when rendering status media, instead of allowing them to break status views.

- Protected deployed frontend packs, local recovery files, generated vendor
  builds, and secret-file backups from backend source-promotion cleanup, and
  stopped recursively changing ownership of live uploads during promotion.
- Federated a local quote Update after FEP-044f approval so peers that saw the
  pending quote receive its authorization without a duplicate local stream event.
- Stopped persisting full verified inbox headers in incoming jobs and removed
  bearer, cookie, proxy, and common API-token credentials from signature retry
  jobs while retaining HTTP Signature authorization for compatible peers.
- Render non-sensitive NeoDB note summaries as bounded native titles rather
  than leaving their titles only in Mastodon-compatible spoiler metadata.
- Validated submitted native-book ISBNs with the catalogue's ISBN-10/ISBN-13
  checksum rules and normalized hyphenated values before publishing them.
- Kept reply counters valid when removing a reply from a legacy object whose
  `repliesCount` field is absent or null, instead of leaving the count null.

- Accepted exact `rel=me` profile backlinks in HTTP `Link` headers while
  ignoring misleading links embedded in quoted header parameters.
- Accepted NeoDB's `/~neodb~/` catalog-item aliases in the culture workflow
  without relaxing catalog shape, origin, or received-item checks.
- Kept remote-post cleanup moving across protected historical objects by
  persisting a bounded scan cursor, resuming between janitor runs, and resetting
  after a complete sweep; batch boundaries no longer skip unexamined posts.
- Revalidated EventSource stream sessions after connection, including during
  busy streams, so revoked or expired credentials cannot keep receiving
  protected events indefinitely.
- Required status-read scope for list streaming, matching the permissions for
  the statuses delivered by the stream rather than list-management scope alone.

- Preserved legacy `acct:` HTTP Signature key IDs through validated WebFinger
  discovery while rejecting malformed and credential-bearing key IDs.
- Sampled long Wanderer GPX tracks across their full traversal for bounded
  route previews, preserving both the start and destination instead of showing
  only the first 2,000 points.
- Kept OpenTranslate source-language discovery out of instance metadata, so
  page loads do not wait for an unavailable translation service while the
  English target and automatic source detection remain available.

- Made the expected upload struct shape explicit after image validation so
  future upload changes cannot silently pass a non-upload value downstream.
- Restored Mastodon-compatible OAuth app registration by passing scopes to the
  public registration API, retaining fresh credentials for every request.
- Fixed followed-tag limit responses to use a static Gettext message key with
  a variable, restoring clean compilation with Gettext 1.x.
- Accept ActivityStreams-profiled `application/ld+json` self links in remote
  XRD WebFinger responses, matching the existing JRD handling.
- Ignored unrecognized query parameters on authenticated ActivityPub inbox pages instead of raising while converting them to existing atoms.
- Rejected incoming ActivityPub activities whose ID names a different host from their actor before queueing them, while preserving idless legacy deliveries and case-insensitive DNS host matching.
- Skipped RSS and Atom items dated in the future until a later source poll,
  preventing prematurely published entries from appearing in local timelines.
- Bounded Worlds discovery responses during HTTP receive, rather than only
  rejecting oversized bodies after download, and applied public-address checks
  to Open Library catalog redirects.
- Included the Mastodon-compatible `requested_by` relationship flag for
  incoming pending follow requests without adding per-account follow queries
  to preloaded relationship lists.
- Bounded allowlisted remote emoji downloads while reading the HTTP response, retained the save-time size check for other adapters, and stopped retrying oversized emoji jobs.
- Added registered algorithm identifiers to outbound RFC 9421 HTTP signatures so peers that require an explicit `alg` parameter can verify our RSA and Ed25519 requests and responses.
- Preserved existing remote media when an edited post supplies a non-empty
  attachment replacement that normalizes to no usable attachments, while
  retaining explicit empty-list removal behavior.
- Normalized remote actor follower and following collection references through
  the same URI extractor used for outboxes and featured collections, accepting
  embedded collection objects without weakening cross-host interoperability.
- Kept account-move follower migration behind successful federation queueing
  and rejected attempts to move an actor to itself.
- Choose a representative video poster from a bounded frame window instead of
  trusting a potentially black frame at one second.

- Serialized concurrent first-time shelf additions for the same user and book
  so an absent-row race cannot turn an idempotent library action into a unique
  constraint error.
- Made bounded remote outbox backfill require an explicitly accepted local
  follow relationship, not merely the presence of a follow request.
- Bounded followed hashtags per account in the shared insert path, with a
  per-user lock so concurrent follows cannot bypass the limit; repeat follows
  and unfollows remain available at the limit.
- Matched the URL scheme as well as host and port when verifying the origin of
  remote FEP-044f quote authorization documents.
- Published measured attachment width and height on the ActivityPub media
  object as well as its URL link, improving layout hints for Sharkey and other
  peers that read dimensions from the attachment itself.
- Verified the detected MIME type of local avatar, banner, and background
  uploads before storing them as ActivityPub images, rejecting non-image files
  even when an upload header claims they are images.
- Bounded remote WebFinger, host-meta, and NodeInfo discovery responses before
  parsing; oversized reachability probes now fall back to WebFinger rather than
  incorrectly marking the remote host unreachable.
- Limited remote ActivityPub object and canonical-HTML response bodies while
  Gun reads them, before JSON or HTML parsing can retain an oversized response.
- Captured video previews after the common black opening frame and rejected
  empty framegrab output instead of serving a blank image as a poster.
- Kept blind ActivityPub recipients out of rendered outbox collection items
  and supplied the stored UTC activity time when a legacy item has no
  `published` date, without changing already-published timestamps.
- Required group Announce IDs to belong to the signed wrapper actor's origin,
  and origin-refetched nested activities attributed to another account even
  when that account shares the group's host, preventing same-host actor spoofing.
- Retried temporary fetch failures for embedded remote content Updates instead
  of discarding them as stale, and accepted uploader-signed PeerTube edits to
  public channel videos only when the current origin confirms both actors.
- Preserved Mobilizon events with `joinMode: external` and kept their
  registration at the originating site instead of rejecting the event or
  recording an inaccurate local RSVP.
- Accepted remote community moderator Deletes of cross-instance posts only
  when the stored post addresses that community and its same-origin advertised
  moderator collection confirms the deleting actor; unlisted actors and
  unrelated posts remain unauthorized.
- Retried fresh same-origin Announce object misses a bounded number of times,
  allowing remote posts that become fetchable shortly after delivery to be
  imported without retrying old or unrelated missing objects, while keeping
  the recoverable misses out of terminal HTTP-404 janitor cleanup.
- Recorded remote ActivityPub HTTP 5xx fetch failures in host reachability
  state, so health probes and backoff reflect broken gateways as well as
  transport timeouts without treating missing objects as host outages.
- Stopped optional media-cache warming from probing ActivityPub link and
  explicitly non-media attachments as thumbnails, preserving warming for
  genuine images, audio, video, and unlabeled peer media.
- Balanced ordinary short HTTP requests independently of long-lived streaming
  connections in the HA proxy, avoiding a persistent inbox workload skew.
- Kept transient, unconfigured BEAM audit nodes out of cluster peer state and
  left brief configured-peer disconnects as informational transitions; the
  separate health monitor still raises sustained outage alarms.
- Kept actor refresh jobs unique throughout their normal retry window and
  taught the Oban janitor to cancel historical duplicate queued refreshes
  without interrupting executing work or resetting the retained retry's backoff.
- Accepted Hubzilla conversation `Add(Collection, Update)` envelopes through
  the existing group-owned conversation and wrapped-Update validation path,
  including when the inner Update was delivered separately first.
- Fixed on-demand Mostr reply and reaction hydration for signed Nostr posts by
  using exact-ID thread authorization instead of requiring the author to be a
  pre-known relay writer; unknown groups and unrelated relay events remain
  restricted.
- Accepted distinct, authenticated remote group Announce envelopes for an
  already-announced public post without lifting duplicate-boost protection for
  local groups or ordinary accounts, and without streaming a duplicate post.
- Recognized ordinary HTML description metadata when a page omits Open Graph
  and Twitter tags, while keeping social-tag precedence and rejecting
  title-only rich cards.
- Deferred cryptographically valid legacy inbox signatures from peers whose
  clocks run slightly fast until their signed Date enters the normal admission
  window, without widening signature freshness limits or accepting invalid
  signatures.
- Retried public-only ActivityPub object fetches once with the existing relay
  actor when a peer explicitly reports HTTP signature authentication failure,
  while keeping generic HTTP 401 and all HTTP 403 denials terminal and
  preserving origin-containment checks.
- Extended remote actor refresh retries across a bounded outage window so
  temporary upstream gateway failures do not discard refresh work after only
  a few minutes.
- Stopped media-preview warming from following expected redirects into full
  attachments, avoiding unnecessary downloads and canceled large-media streams.
- Added bounded Oban timeout diagnostics with activity identity but no post
  content, preserving actionable context after short-lived job rows are pruned.
- Kept non-media ActivityStreams Link attachments pointed at their original
  destinations instead of sending article pages through the media proxy.
- Accepted public inbox-forwarded Likes and Announces only after signed
  transport and exact canonical-origin verification, including cross-origin
  target objects, while refusing stale, private, or changed activities.
- Prevented detached streaming workers from raising when the streamer registry
  is removed during an application restart, without hiding unrelated errors.
- Made planned HA draining call the running node and wait for its peer monitor
  before shutdown, avoiding false administrator outage alarms during rollouts.
- Exported public ATProto replies to unmapped remote ActivityPub posts with
  their parent URL as context instead of retrying and discarding the export,
  while still waiting for local parent mappings before publishing a thread.
- Promoted the previously unsynchronized Smithereen actor and photo handling,
  relay publication serialization, guarded recipient lookup, native Photo
  classification, and remote Photo cleanup to both HA backend nodes after a
  three-way source comparison.
- Kept failed HA health checks visible while suppressing successful
  `/healthz` and `/readyz` request logs that obscured federation diagnostics.
- Scheduled ATProto follower refreshes at the next half-hour boundary rather
  than relying on a five-minute queue job to execute during an exact clock
  minute, so delayed jobs cannot silently skip follower synchronization.
- Restored bounded Bluesky follower refreshes on sites with an older ConfigDB
  Oban override by driving them from the existing ATProto scheduler, and added
  a checkpointed scan of exported posts that imports visible Bluesky likes and
  unlikes through non-federating local reactions and normal notifications.
- Delayed Keepalived startup until local Caddy health is ready, with a bounded
  fallback that still reports real failures, so proxy reboots do not send
  misleading fault DMs or consume the administrator alarm cooldown.
- Added independent administrator-chat monitoring for the third Caddy node:
  the current VIP holder reports a persistent caddy-c outage even when the
  spare guest cannot deliver its own Keepalived callback, without chattering
  during brief health-check failures.
- Delivered administrator alarm chat notifications explicitly for the hidden
  internal sender, with retry-safe uniqueness so critical DMs are visible in
  notification feeds without duplicate pushes.
- Persisted undelivered Keepalived state alerts on each proxy and added a
  minute timer so a temporary outage of both BE endpoints does not lose an
  unexpected VIP transition alarm.

- Deferred transactional boost streaming through a durable, duplicate-safe
  job so nested group Announces cannot reach either HA node before their
  parent post commits; rolled-back posts no longer leak pending broadcasts.
- Isolated native Nostr lookups from other subscriptions in the same worker
  mailbox, and distinguished disconnected, timed-out, or rejected lookups
  from completed empty relay responses without relaxing signature validation.
- Simplified missing-status WebSocket delivery guards and consolidated
  identical test/production socket registration paths.
- Fixed deleted or missing boost targets crashing WebSocket connections and
  timeline rendering; unrenderable status updates no longer emit JSON-null or
  empty boost payloads, and subsequent live updates keep flowing.
- Accepted origin-authenticated public Mastodon edits whose Update identifiers
  are object URL fragments, using only the freshly fetched object's content,
  author and audience rather than trusting the forwarded body.
- Accepted Hubzilla forwarding markers that identify the actor URL itself as
  their creator, while preserving canonical-origin authentication.
- Preserved specific forwarded-activity rejection reasons in worker outcomes
  and logs instead of mislabelling every rejection as an actor mismatch.
- Prevented tags containing the ActivityStreams Public URI from making private
  forwarded activities pass the public-audience check.
- Added idempotent follow notifications for Bluesky and Nostr followers,
  including a bounded repair worker that backfills missed notifications without
  publishing synthetic follows to ActivityPub or replaying duplicates.
- Added bounded Bluesky follower reconciliation for managed local identities,
  including local follower projections, safe unfollow cleanup, and persistent
  relationship ownership without firehose ingestion, fake ActivityPub Follow
  delivery, or notification replay.
- Fixed an active-active startup race where two nodes could simultaneously
  claim a globally registered background migrator and the losing node would
  abort its application supervisor instead of attaching to the winner.
- Fixed managed Bluesky account provisioning on PDS installations that reject
  a user's email domain by retrying the exact policy failure with a unique
  operator-owned recovery alias, while retaining bounded failure handling for
  other rejections.
- Fixed protected remote reply chains arriving before an unavailable parent by
  retaining same-origin remote children without weakening local or cross-origin
  parent authorization checks.
- Fixed wildcard AT Protocol handle routing so fallback 404 responses cannot
  outrank DID proof requests, and updated the nginx templates to resolve
  managed handles through the HA backend rather than the PDS.
- Added dynamic HTTPS handle proofs for managed local AT Protocol identities so
  public resolvers can verify provisioned Bluesky handles and publication does
  not stall with `unverified_handle` after account creation.
- Fixed HA startup stream crashes when ConfigDB briefly restarts Cachex by
  falling back to the database for actor lookups, and disabled Swoosh's
  globally named development mailbox in production clusters.
- Fixed guarded PostgreSQL repacks so their expected long-lived control
  transaction is exempt from the site's idle transaction timeout and cannot
  kill application backends while waiting for the final table swap.
- Fixed Bluesky base-post delivery for managed local accounts by automatically
  recovering revoked PDS sessions, accepting empty PDS password-reset
  responses, normalizing blob-upload authorization, publishing bounded linked
  excerpts and native media, enforcing public-post visibility, and repairing a
  small recent backlog of unmapped top-level posts every five minutes.
- Fixed Nostr live relay delivery across active-active backend nodes by
  forwarding accepted events over the existing clustered PubSub layer while
  preserving exactly-once delivery to sockets connected to the local node.
- Added progressive restart backoff to the ATProto PDS service so sustained
  database outages self-recover without a five-second restart and log loop.
- Preserved the original sensitive flag and content warning on flattened
  boost envelopes as well as nested status responses.
- Enabled Oban's weekly Reindexer plugin to reduce bloat in the job-table indexes.
- Advertised LitePub `capabilities.acceptsJoins` on local Group actors so
  compatible clients can present their native group-join workflow.
- Enforced NIP-01 empty-selector semantics at the Nostr relay client boundary,
  preventing empty ids, authors, kinds, or tag filters from broadening requests.
- Synchronized the ActivityRelay and Smithereen federation smoke lanes and
  expanded wide federation runner with canonical Unfathomably BE.
- Aligned the working-tree HTTP address policy with canonical BE by rejecting
  deprecated IPv4-compatible IPv6 destinations even when they encode public
  IPv4 addresses; added regression coverage.
- Updated the stock Owncast federation smoke lane to 0.3.0 and verify its
  documented Owncast-only featured-stream target restriction rather than
  treating the older 0.2.5 missing-route response as coverage.

### Testing
- Qualified conflict-aware signing-actor creation with 239 passing user,
  independent-session race, deferred-counter and group-vote tests, plus
  formatter and warnings-as-errors gates; retained reaction fetch visibility.
- Verify signing-actor races through empty SQL-read barriers, independent
  sessions and PostgreSQL lock ownership rather than self-mocking. Follow-count
  synchronization tests now execute the scheduled refresh and retain their
  original expected counts instead of assuming network reads happen inline.
- Accepted the complete clean stock PieFed HTTPS lifecycle through the current
  matrix result parser: eight passed capability checks, no failed markers, and
  an explicit remote-defederation signaling limitation. Retained the runner's
  actual per-platform browser requirements without claiming an unrun UI pass.
- Stage vendored Cowboy in the account-family launcher's small writable native
  project cache, avoiding Rebar metadata failures while maintained sources stay
  read-only. Include its maintained application descriptor, not compiled BEAM
  files. Test mount ordering, cache reuse, missing metadata and changed sources.
- Give Vervis smoke certificates explicit CA and server key usages so strict
  X.509 clients can verify the fixture without disabling TLS checks. Exercise
  the actual generators with valid-chain, wrong-host and wrong-authority tests.
- Use Hubzilla's current public and group channel roles rather than the retired
  social role, which left contact permissions at zero and made valid signed
  posts, replies and reactions appear to be stock federation limitations.
- Allow frozen Hubzilla QA candidates to reuse an explicitly supplied,
  lock-matched BE build cache without copying it. Pass complete core, addon
  and theme revision pins through the stock launcher's supported environment.
- Include the parent author's resolved native identity in Wafrn reply fixtures,
  matching its composer/API requirement instead of sending incomplete replies.
- Correct Discourse Delete qualification to use its supported immediate-deletion
  setting, inspect only the exact author's newly generated object Delete, and
  check both reply and top-level removal at the receiving backend. Do not
  hide serialization errors or pending author-deletion stubs as stock limits.
  Wait for the peer's actual follower removal before declaring cleanup complete.
  Report the stock tombstoned-object scope defect only with exact actor/object,
  hidden-association and non-publishable-state proof plus receiver observations;
  still fail malformed payloads, unrelated objects and receiver errors.
- Give each Discourse web launch a fresh container-local Puma PID path, so a
  retained stock source tree cannot mistake an old container's PID file for a
  running server. Assert stock HTTPS ActivityPub origins without rewriting
  persisted actor or post identifiers.
- Separate advertised smoke actor origins from private Docker aliases and
  make LAN publication an explicit, validated opt-in, allowing stock peers
  with strict private-address checks to use operator-owned HTTPS QA gateways.
- Allow account-family fixtures such as Wafrn to keep a private proxy alias
  for a public actor hostname while retaining loopback API access.
- Share exact HTTP/HTTPS private QA origin admission between actor lookup and
  federation transport, and pass those origins into both Discourse test
  backends. Keep production private-address restrictions, HTTPS verification,
  media restrictions, and redirect origin checks intact.
- Correct the PeerTube channel-owner Delete fixture to pass ActivityPub object
  data directly to Object.create/1 and assert its stored ID before testing
  deletion authority.
- Own Discourse's development-container entrypoint explicitly, preflight its
  runtime before bootstrapping the BE pair, and fail immediately if it exits
  instead of waiting for PostgreSQL in a stopped container.
- Preflight Pixelfed's real media decoder before fixture startup and support
  the explicit nested-QA container profile already used by PeerTube, keeping
  the decoder sandbox enabled instead of failing photo uploads late in the
  browser workflow.
- Enable the Corepack pnpm shim before Discourse dependency installation so
  nested lifecycle scripts use the pinned version rather than an older global
  executable in the development image.
- Prepare Discourse and its official ActivityPub plugin from pinned source
  archives, verify reused source provenance, preserve frozen Ruby/JavaScript
  locks through Corepack, and use a private test network with its explicit
  internal-host allowlist rather than borrowed public address space.
- Initialize current PieFed through its stock terminal-based CLI, fail fast
  when the web process exits, and probe Celery workers with task pings rather
  than inheriting the image's unrelated web-server healthcheck.
- Keep Pixelfed qualification on an RFC1918 network and use its upstream
  private-peer allowlist for the exact disposable backend proxy, rather than
  borrowing unrelated public address space or disabling fetch validation.
- Build PieFed from its pinned upstream source archive and current Dockerfile
  instead of generating an obsolete Alpine recipe; share bounded source-archive
  admission with Pixelfed and verify cached image provenance before reuse.
- Document MBin's open received-comment deletion failure and terminal stale
  notification races separately from diagnostic mistakes; retain the failing
  stock-behavior result rather than repairing the peer to obtain a pass.
- Preserve an owner-only, atomically written MBin OAuth receipt for diagnostic
  continuations instead of attempting to recover hashed client secrets or
  repeatedly registering clients; give the fixture Dockerfile a valid base ARG.
- Removed MBin peer-side persistence and deletion repairs from the compatibility
  fixture so they cannot conceal real federation failures; use a new image tag
  to prevent reuse of the previously modified peer behavior.
- Passed the Lemmy 0.19.18 group-federation lane for bidirectional follows,
  posts, replies, reactions, deletions, and unfollows; keep its missing remote
  downvote Undo separately identified as a stock-peer limitation.
- Passed the complete stock Funkwhale wire, browser, native authoring, and
  lifecycle lane, including bidirectional listens and concurrent edit recovery;
  record stock-peer limitations separately from supported workflows.
- Corrected audio and publisher regression fixtures to inspect actual Update
  recipients, match follow results, preserve loaded chat objects, and count
  transport retries across HTTP middleware processes. All 238 focused tests pass.
- Bound Funkwhale Listen-state polling to one management process rather than
  repeatedly starting the application while waiting for delivery.
- Corrected concurrent audio-edit qualification to require a winner and explicit
  stale-revision conflict, visibly review/retry the losing draft without page
  reload, and finish both browser tabs' error audits.
- Require a working decoder namespace/capability probe before the Funkwhale
  audio workflow, with an explicit nested-Docker QA option instead of silently
  continuing without upload metadata.
- Preserve NodeBB's exact-host QA allowlist across stock request initialization
  by returning an independent Set, and configure its normal single-label actor
  support while retaining private-address rejection for unrelated targets.
- Give cold two-instance smoke servers a configurable, bounded startup budget
  rather than failing after three minutes of compilation, cap each readiness
  request, and remove disposable anonymous volumes during pair cleanup.
- Wait for coordination search completion and result attachment before opening
  native details, including regression coverage for asynchronously arriving
  results and non-hydrated fallback articles.
- Updated coordination workflow qualification to discover hydrated Worlds
  results through their normal post identity and to open specialized controls
  through the visible details summary, with browser DOM regression coverage.

### Added
- Added bounded ATProto reply discovery through the optional Constellation
  backlink index. It checks only public locally exported posts, limits lookups
  to one per post every six hours, validates each candidate reply against its
  actual parent before ingestion, and never treats index omissions as deletes.
- Added worker-level regression coverage ensuring followers-only and no-longer-
  linked local posts do not trigger ATProto backlink index requests.
- Added regression coverage confirming that unrelated partial event edits keep
  an existing uploaded banner unless the client explicitly clears it.
- Added regression coverage ensuring redirect credentials survive equivalent
  case-, trailing-dot-, and punycode-normalized hostnames without relaxing the
  existing cross-origin credential stripping.

- Preserve safe semantic highlighting and definition-list markup from remote
  posts, while continuing to strip unapproved attributes.

- Pinned federated post HTML in digest emails to the strict default scrubber so
  a permissive instance-wide markup policy cannot weaken email sanitization.
- Added regression coverage that keeps federated emoji-reaction collections
  hidden when their parent object is not visible to the requester.
- Added a bounded matrix ref refresh script that records current peer branch
  heads without cloning upstream histories.

- Added local API regression coverage for Lemmy-compatible group vote policies,
  ensuring restricted likes are rejected and existing votes remain undoable
  after moderators change the policy.
- Added regression coverage ensuring Nostr profile backfill does not retry when
  its persisted attempt counter is at or above the configured limit.

- Added the Lemmy-compatible per-group vote-policy evaluator for independent
  post/comment upvote/downvote modes (`all`, `local`, `subscribed`, and
  `disabled`). Missing settings preserve existing behavior; unknown modes fail
  closed. Incoming ActivityPub Like/Dislike enforcement now applies these
  settings; moderator controls, Group settings serialization, and frontend
  controls remain in progress.

- Added a read-only matrix reference-index report that distinguishes missing
  repository identities and duplicate SHAs from unmatched commit-review work.
- Added database-backed local group vote policy settings for post/comment
  upvotes and downvotes, defaulting to the existing permissive behavior.

- Advertised the `search_relationship_filters` capability so clients can
  distinguish servers that support the GoToSocial-compatible
  `relation:following` and `relation:followers` search operators.

- Added `relation:following` and `relation:followers` status-search filters.
  They use accepted local relationship rows and the PostgreSQL search path;
  no remote profile hydration or search-index schema change is required.

- Added the `from:` status-search operator for already-known local and remote
  account handles. Unknown handles return no results without triggering remote
  actor discovery, and Meilisearch requests use the database filter so author
  scoping occurs before pagination.
- Added regression coverage for nested and malformed ActivityPub recipient
  values reported by Hubzilla federation, preserving valid actor IRIs while
  safely ignoring invalid recipient members.
- Added backend regression coverage for projecting a cached BookWyrm
  `SeriesBook` relationship onto its referenced Work during reading discovery.

- Added category, language, and live-broadcast/VOD filters to received-video
  discovery. Filters run in the bounded database query before pagination and
  accept scalar or ActivityStreams identifier-shaped metadata.
- Added `build_scripts/unfathomably-matrix-ledger-audit.ps1` to reconcile
  federation-matrix commit identities and patch-review references without
  mistaking free-text dispositions for completed reviews.
- Extended the matrix-ledger audit to report which window SHAs have patch-review
  references, which indexed SHAs lack them, and which window SHAs have no index
  entry.
- Added `is:local` and `is:remote` status-search operators so users can narrow
  public search results by whether a post originated locally or remotely.

- Added `has:image`, `has:video`, and `has:audio` status-search filters. These
  work against both single-object and collection-shaped ActivityPub attachments
  and use database search when Meilisearch is configured, avoiding incomplete
  pages from filtering a limited Meilisearch result window.

- Added a followed-accounts filter to NeoDB cultural activity discovery. The
  backend applies accepted local follow relationships before pagination and
  exposes available source choices only to an active local account.
- Added regression coverage for accepted inbound remote account Moves to local
  targets, preserving each local follower's move preference.

- Added BookWyrm-compatible VIAF authority identifiers to public book
  catalogue records, with bounded numeric validation and safe authority links.
- Added SKOS `broader` and `inScheme` JSON-LD aliases to outbound ActivityPub
  contexts, complementing `narrower` so group/topic relationships stay typed as
  IRIs when those properties are present.
- Added regression coverage that incoming joins to non-indexable, members-only
  groups remain pending and do not create active membership.

- Added regression coverage for ActivityPub Emoji tags represented as one object,
  ensuring custom emoji metadata survives normalization just as it does when
  tags arrive as an array.
- Added an RSS endpoint regression test proving a post containing a CDATA
  terminator cannot inject a forged feed item.
- Added group-moderation recipient-boundary coverage proving community bans
  and unbans are not addressed to the human moderator's personal followers,
  while their group Announces remain addressed to community followers.
- Added the W3C SKOS `narrower` term to the shared outbound JSON-LD context as an
  IRI-valued property for topic-hierarchy interoperability. No parent/child
  relationships are synthesized because the local group model does not store
  them.
- Added capability-gated verification of Mastodon's `mldsa44-jcs-2024` object
  integrity proofs, with bounded Multibase decoding and its suite-specific
  document-context transformation.

- Emit NIP-92 `imeta` metadata for local Nostr profile pictures and banners,
  preserving validated MIME type, alt text, and dimensions when they match the
  profile's published image URLs.
- Return safe last-editor references for public book-catalogue records, omitting
  uncached, inactive, blocked, and domain-blocked editor accounts.

- Added quote-aware status-search filters for replies, sensitivity, media, and
  polls across PostgreSQL and Meilisearch. Rebuild the Meilisearch index with
  mix pleroma.search.meilisearch index to populate the new filter fields.
- Updated the Owncast federation lane to stock 0.3.0 and verify its documented
  Owncast-only featured-stream target restriction instead of relying on the
  obsolete 0.2.5 missing-route behavior.
- Added a Mobilizon-oriented regression test proving an unknown ActivityPub
  Event extension property does not prevent recognized event details from
  validating and being retained.
- Added public Wanderer list discovery alongside trail discovery, while keeping
  trail-only GPX, place, and distance requirements scoped to trail objects.
- Added server-side Reviews and Ratings filters to local reading-activity discovery, preserving correct pagination for BookWyrm-style feeds.
- Added bounded BnF and LibraryThing identifiers to native book Work/Edition records, preserving them through federation, catalogue discovery, and local editing.

- Exposed explicit ActivityPub reposting-account declarations separately from
  the bot flag, without guessing from software names or posting patterns.

- Added reusable private two-node application qualification for follow
  commit/rollback, competing pending requests, relationship streaming, peer
  restarts, cache ownership, and failed stream workers, with 14 new cases.
- Added source-bound resumable qualification receipts and a guarded two-node test fixture with independent SQL connections, commit barriers, real PubSub delivery and restart controls. Legacy federation tests no longer drop databases or suppress warnings, and scoped release checks cannot report full release readiness.

- Fixed quote-counter mutations so successful SQL updates return the changed
  object and refresh its cache instead of reporting a false missing-object error.
- Added regressions for bound SQL/JSON/array values and group collection privacy
  across outbox, featured, replies and context reads.
- Preserved destination boost-mute preferences during account migration with
  conflict-conditional inserts, expired-row revival and self-mute exclusion.
- Revoked local OAuth credentials and streams before direct deletion-worker
  cleanup, including cleanup failures that require a retry.

- Added native streaming regression coverage for discovery outside the follow
  graph, addressed private posts, dual public/user delivery, original edit
  identities, and authenticated-only public subscriptions.
- Added typed native discovery classifiers and concurrent sparse indexes for
  Worlds feeds, catalogs and profile participation. Media, books and reviews
  can use ActivityStreams type arrays or IRIs without losing their identity;
  rolling upgrades keep the old indexed classifiers intact.
- Added bounded include/exclude media-kind and hashtag filters for native
  Worlds timeline queries, using declared object and attachment data rather
  than host names. Pagination preserves every facet and viewer authorization.

- Documented the native Funkwhale instance-information workflow comparison
  and its frontend public-policy/limits presentation, with regression
  coverage for audio credits, release links and playable entry cards.
- Added a scoped administrator book-library quality API with bounded read-only batches, precision-safe IDs and cursors, private cache handling, and no shelf mutation, remote fetching, merging, posts, or notifications.
- Added cluster-safe critical instance alerts that privately notify active local
  administrators through a hidden service actor, with an explicit safe alarm
  allowlist, persistent per-node 24-hour rate limits, idempotent retry delivery,
  recovery notices, and bounded queue retries after temporary database outages.
- Added drain-aware application-peer alarms, persistent PostgreSQL writer
  authority monitoring, and authenticated Keepalived VIP transition reports so
  unexpected HA failovers privately notify administrators without treating
  normal active-active request balancing or planned maintenance as failures.
- Added a guarded online PostgreSQL repack task and systemd timer that repair
  severe high-churn table bloat only on the writable primary, with streaming
  replica, transaction-age, free-space, and measured-bloat safety gates.

### Changed
- Made `CHANGELOG.md` the sole maintained backend changelog. Release builds derive
  the legacy `changelog.txt` artifact from `[Unreleased]` so older clients retain
  compatibility without a separately edited history.
- Improved Iceshrimp smoke diagnostics by reporting direct WebFinger and actor
  responses plus filtered proxy route/status lines after remote search fails,
  without treating cached lookup as a substitute for federation discovery.

- Added an opt-in, source-scoped Mix/Hex cache for Docker-backed federation
  safety runs, avoiding repeated cold dependency builds while keeping the
  default cache ephemeral and outside the backend source tree.
- Installed pinned Corepack in the Node 26 federation safety container so its
  FE contract can run with the frontend's declared Yarn package manager.
- Updated the ForgeFed smoke peer from discontinued Forgejo 16.0.3 to
  supported 17.0.1; the stock software-name allowlist rejection remains
  explicitly reported rather than bypassed by misidentifying Unfathomably.

- Recorded separate legacy-ledger and current-head matrix reviews for Ghost
  ActivityPub, WAFRN, and Iceshrimp.NET. The actionable browser dependency
  security update and age-gated residual findings are documented in the FE
  changelog and dependency-audit receipt; no BE runtime port was warranted.

- Remove the three unused PostgreSQL ID sequences left behind after users,
  activities, and chats switched to Flake IDs; the migration is safe when a
  sequence is already absent.

- Removed the obsolete activities, chats, and users serial-ID sequences left
  behind by the FlakeId migrations. The cleanup does not alter stored rows and
  uses PostgreSQL's default dependency restriction rather than `CASCADE`.

- Reduced synchronized remote collection refresh retries with bounded jitter,
  preserving the existing five-minute maximum backoff.

- Recorded the 2026-10-21 application-matrix latest-head refresh and separated
  branch-head discovery from patch-level review, with explicit counts and
  dispositions in `docs/UPSTREAM_MATRIX_AUDIT_2026-10-21.md`.

- Made the federation-matrix ledger report concise by default, with explicit
  terminal-status counts and an opt-in flag for the full per-disposition map.
- Added field-scoped `content:` and `content_warning:` status-search operators;
  Meilisearch delegates them to PostgreSQL so the filters apply before paging.

- Clarified the distinction between 52 federation execution lanes and 51
  smoke-script files, and distinguished the public FediGroups candidate
  repository from the still-unverified source mapping for the hosted service.

- Split fetch, signature fallback, blind-delivery scheduling and resource
  projection into smaller functions; share bounded discovery input parsing.
- Unified ActivityPub document fetches, inbox delivery and Worlds provider
  requests behind shared bounded transport and peer rate-limit handling.
- Shared incoming ActivityPub compatibility and duplicate dispatch between
  inbox processing and fetched objects, preserving origin and actor validation.
- Kept peer cooldown capacity from delaying unrelated healthy destinations.

- Added a source-owned private qualification file selector and a non-writing formatter preflight before database startup, rejecting unpinned files, path escapes, symlinks, duplicate owners and oversized inputs.
- Added content-verified private dependency build reuse with toolchain and
  artifact binding, interrupted-build invalidation, daily full-check expiry,
  39 real-shell regression controls, and a lock on the shared QA installation.
  Strict release qualification continues to force full dependency checks.

- Add a counted real-WebP and Cachex fixture with an exact 57-case remote
  preview inventory, stable identity controls and original-source proof.
- Add reusable marked media-storage fixtures and exact source-owned case
  inventories for admission, ownership, migration and SQL retention tests.
- Add a synchronous repository-query probe for catalogue freshness and
  bounded-query regressions, including committed privacy transitions.
- Preserve bounded assertion and stack-location diagnostics in machine-readable
  qualification reports without hiding failed, skipped or excluded cases.
- Extended reusable private HA qualification with ID-owned native event
  fixtures, JSON/calendar assertions, rollback, removal and restart coverage.
  Connected-node passes remain distinct from partition and release qualification.

- Updated the frontend counterpart's compatible Autoprefixer, PostCSS, and
  esbuild dependencies without forcing incompatible ESLint plugin upgrades.

- Added connection-bound NIP-42 relay authentication with bounded multi-key
  sessions, exact relay authority checks, and fresh signed challenge proofs.
  Authentication does not grant write permissions or group membership.
- Restricted Nostr relay history, counts, and live delivery to authenticated
  recipients for private envelopes, and enforced relay-scoped private/hidden
  group reads without requiring authentication for public group traffic.
  Authentication proofs, bare seals, and rumors cannot leak through relay reads.
- Validated NIP-59 ephemeral gift wraps as recipient-bound live transport,
  preserving routing metadata without storing them as offline chat messages.
- Expanded Nostr NIP-39 profile claims with Bluesky and Discord support and
  safe proof links for all six recognized providers. Claims remain unverified,
  cannot link accounts or grant permissions, and do not create feed activity.
- Refactored core account cache, lookup, profile-field, bulk-result, pinning
  and query helpers to resolve 44 strict Credo diagnostics while preserving
  existing contracts; 278 focused account and federation-side-effect tests pass.
- Recorded the companion frontend account-deletion identity and session-lifetime repair; backend password validation and remote Delete authorization remain unchanged.
- Continued the tiered peer-commit dependency audit with frontend HTML-owner
  replacement and a paired 3D model-viewer runtime/types update. Qualification
  and HA deployment remain separate from these staged source changes.
- Split status rendering, remote actor preparation, signature retry classification,
  and native Nostr compatibility helpers into smaller policy-preserving functions
  to complete strict lint cleanup for the September 22 federation repairs.
- Added a hidden-node HA queue administration helper so temporary maintenance
  connections do not register as application peers or trigger peer-loss alarms.

#### Federation tests

- Correct the Gancio native Event browser smoke expectation to verify the
  Ottawa place selected by its event fixture instead of expecting a missing
  location.
- Isolate each wide federation smoke run in a fresh report directory by default
  and refuse non-empty explicit report destinations, preventing stale lane logs
  from being mistaken for current results.
- Fixed the shared event browser workflow to select address suggestions from the document-level autosuggest portal while keeping the saved-event location assertion.
- Fixed the NeoDB browser smoke audit so its deliberate simultaneous native-state `409` is allowlisted exactly once while unrelated console errors and unexpected HTTP failures remain fatal.
- Pin the stock WordPress smoke site's home, site, and install URLs to HTTPS
  behind its trusted TLS proxy, preventing HTTP and HTTPS requests from
  producing distinct ActivityPub actor IDs for the same blog.
- Treat the stock WordPress blog as its remote `Person` actor through account
  follows, accepting both scalar `actor_type` and array `actor_types` API
  representations instead of requiring an unsupported `Group` classification.
- Updated the pinned Takahe smoke build to use its upstream Dockerfile's
  configurable Python 3.11 Debian Trixie base instead of Bullseye, whose
  security package URLs returned 404 during the matrix build.
- Let the stock Ghost smoke use its allowlisted `/var/tmp` workspace on NVMe,
  with resolved-path and symlink checks before cleanup, avoiding tmpfs pressure
  without broadening deletion beyond the harness-owned directory.
- Updated the stock Hubzilla smoke to report an accepted but unapplied remote
  Undo Like as a Hubzilla limitation and continue testing, rather than
  misclassifying the peer behavior as a failed Unfathomably delivery.
- Updated the Vervis smoke result contract so stock Vervis 0.1's missing
  `Create-self` activity is recorded as an explicit unsupported/not-tested
  limitation instead of malformed or missing native-workflow evidence; the
  incomplete lane remains unqualified.
- Extended the Gancio browser workflow to select a real geocoded event location
  through the visible location picker and require that both Unfathomably's event
  response and Gancio's stored event retain it.
- Corrected stock WordPress blog actor discovery in its federation smoke: resolve
  the configured WebFinger handle instead of assuming the optional `/@blog`
  actor-ID permalink, and require the result to be a remote Person account.
- Disabled the admin-alert notifier only in the disposable Vervis smoke
  configuration, avoiding startup errors when that isolated test instance has
  no configured local administrator.
- Tightened the ForgeFed browser deletion check to resolve the exact issue and
  project status IDs to their canonical ActivityPub object URIs before using
  the visible delete controls, then require both URIs to become `not_found`.
- Corrected the federation testing guide to keep Vervis in the default
  52-lane selection, matching the release-gate inventory, and classify its
  stock `Create-self` provisioning gap as unqualified rather than opt-in.
- Corrected the native workflow contract audit summary so runtime-gated
  origination contracts are not mislabeled as all having `not_tested` stock
  evidence; static contract checks are now clearly distinguished from adapter
  runtime qualification.

#### Federation testing

- Added failing-line diagnostics to the Gancio federation smoke so an early
  assertion failure is distinguishable from a missing end-of-run receipt.
- Fixed the Owncast browser smoke selector to target the live-stream card title
  instead of ambiguously matching the page-level search heading.
- Updated the Mastodon smoke harness to allow only its exact private Docker
  peer through the backend's private-address guard, so actor hydration tests
  exercise federation without weakening production network protections.
- Hardened Hubzilla smoke provisioning by waiting for the stock Pubcrawl addon
  files and verifying global addon enablement; Hubzilla's installer can return
  success without enabling an addon that is not yet available.
- Configured the Hubzilla smoke's exact private Docker peer at both target and
  outbound HTTP policy layers; the exception remains confined to isolated
  dev/test configuration, while production private-address protections remain
  intact.

#### Improved

- Kept federation result-accounting tests runnable in minimal Windows
  environments by resolving Bash and Python explicitly while retaining the
  isolated child-process PATH.
- Made the shared federation safety gate provision a loopback-only disposable
  PostgreSQL service and retain Hex advisory output in safety and GoToSocial
  smoke logs, so isolated matrix runs no longer depend on a host database or
  hide dependency-security details.
- Added regression coverage for Markdown link destinations that attempt to
  inject HTML event-handler attributes.
- Added regression coverage ensuring streamed boosts are filtered when the
  viewer blocks the original post author, matching the timeline visibility
  contract.
- Use a signed FEP-070c digest to suppress redundant block-collection fetches
  only after a complete, fully resolved reconciliation, while retaining
  periodic rechecks and never treating the hint as removal authority.
- Search saved-world libraries on the backend before applying the bounded
  response limit, so books outside the first returned page can still be found
  by title, author, ISBN, and other saved presentation metadata.
- Render validated ActivityPub language on account and tag RSS items as escaped
  Dublin Core metadata, omitting missing or invalid values.

- Extended federated book discovery with bounded OCLC, ASIN/AASIN, and ISFDB
  identifiers so reading workflows can find and distinguish editions beyond
  title, author, format, and ISBN.
- Reduced the optional image blurhash decode budget to account for simultaneous
  source and destination rasters while preserving dimensions for larger images.
- Extended default outgoing federation retries to 21 bounded, jittered attempts
  and aligned persistent-server-error cleanup with that budget, allowing queued
  deliveries to survive multi-day peer outages without unbounded retries.

- BookWyrm Series resolution now projects a bounded set of already-cached
  public SeriesBook records into titled Work links, without fetching remote
  objects.

#### Federation

- Added regression coverage for actorless BookWyrm Series catalogue objects,
  accepting them only when fetched from their canonical URI.
- Added regression coverage for successful WebFinger JSON responses whose
  top-level value is an array or `null`; the resolver already rejects these
  non-object resource descriptors.
- Added inbound RFC 9421 ML-DSA-44 request verification for actor-controlled
  ActivityPub assertion keys, with exact algorithm/key/signature binding and
  retained named-key history.
- Corrected the bounded Multibase input limit so valid 1,312-byte ML-DSA-44
  public keys can be decoded without relaxing decoded-key length checks.

- Added signature-bound handling for actorless FEP-7aa9 `FeatureRequest`
  activities. The requester is inferred only from the verified HTTP signature,
  and collection consent still requires that actor to be the collection's sole
  attributed owner.
- Added FEP-8a8e `displayEndTime` support so remote event end times remain stored for federation and event logic while being omitted from user-facing event data when explicitly hidden.
- Added bounded BnF and LibraryThing identifiers to native book Work/Edition creation and editing, preserving their identifiers over ActivityPub so catalogue cards can link to those sources.
- Federated local group profile edits through the coalescing ActivityPub profile-update worker, while keeping Nostr community metadata on its dedicated publisher path.
- Prevented remote PeerTube video Updates that only advance volatile metadata or timestamps from emitting timeline events that can resurface old posts; persisted updates and substantive edits are retained.
- Added a regression for in-progress PeerTube videos whose attachment lacks `mediaType`, confirming the existing safe octet-stream fallback.

- Prevented local Updates from introducing new Group destinations through the
  envelope, recipients or target, and protected Ticket project-parent links.
  Kept Group references in edited text separate from Update fanout destinations.
- Checked every supplied local Update owner reference rather than allowing a
  matching actor to hide conflicting attribution. Rechecked active local Lock
  authority after deactivation while preserving withdrawal and remote policy.
- Kept confirmation-resend acknowledgements uniform for missing and unavailable
  accounts, restricted delivery to active local accounts, and keyed throttling
  to the selected target so ignored fields and whitespace cannot reset it.
- Avoided user-row writes and timestamp changes for empty or deletion-only
  settings patches to previously unused applications. Added independent-node
  coverage for concurrent settings merges, rollback, no-op writes and reads
  during a distribution partition.
- Added relay delivery contract coverage for matching Follow/Accept messages,
  rejected or unrelated acceptance, replay-safe delivery and unfollow cleanup.
  Both actor URI and embedded actor inputs retain native wire compatibility.
- Rejected structured WebFinger resource values with normal not-found responses
  instead of raising from account matching.
- Added real Endpoint socket regressions for delayed and fragmented JSON, forms,
  raw fallback bodies and multipart uploads, including exact digest and byte checks.
- Restricted WebFinger account responses to named local users, preventing cached
  remote actors and anonymous internal actors from being advertised as local
  accounts while preserving explicit service-actor aliases.
- Kept outbound address-policy refusals out of host reachability/backoff state,
  stopped signature-format retries after ambiguous transport failures, and
  preserved retryable RFC delivery errors after a legacy authentication refusal.
- Added bounded verification of later RFC 9421 HTTP signature candidates while
  retaining the successful member's exact request, actor and header coverage
  through inbox identity mapping and follower synchronization.

#### Friendica group audience coverage

- Added regression coverage for public Create activities that place a Group audience on the outer activity but omit it from the embedded object, while preserving the existing private-object audience boundary.

#### Administrator CAPTCHA checks

- Added an admin-only, rate-limited challenge test that works while signup CAPTCHA enforcement is disabled and never creates an account.
- Hardened KoCaptcha response handling for malformed payloads, invalid answer digests and image URLs that point at a different host.

#### Invitation ownership coverage

- Added independent SQL-session invitation contention tests for final-use capacity and rollback handoff, extending the existing native transaction and current-row signup contract without copying an unowned reservation-release mechanism.

#### Repaired block lifecycle

- Handle a remote user's fully embedded Undo Block when repair or retention left no original Block envelope, binding the actor, activity origins and local target without fabricating Block activities or notifications. Cached and scoped blocks retain their existing authorization rules.

#### Runtime artifact validation

- Refuse startup when runtime HTML scrubber compilation produces no modules, instead of reporting readiness and failing ordinary account rendering later. Added startup-failure and real sanitization regressions.

#### Signing actor recovery

- Fixed first-use federation signing actor creation outside a transaction by requesting savepoints only inside caller transactions. Added unsandboxed creation and conflict-recovery regressions alongside rollback coverage.

#### Federation synchronization foundations

- Added a reusable private stock-peer Block/Undo fault driver with isolated-network and origin guards, learned-peer repair, exact state checks and reversible proxy faults.
- Qualified dropped Block and Undo recovery in both directions against stock Pixelfed, using naturally learned peers and native periodic workers without generating posts or notifications. Full rollout remains pending.
- Added checksum-pinned stock Pixelfed archive builds with bounded extraction, image provenance checks and a separate protocol-only runtime that avoids rebuilding codecs. This prepares test infrastructure, not a completed peer exchange.
- Fixed Pixelfed smoke-token creation for current App\Models\User and legacy App\User namespaces without patching the peer.
- Added default-off, peer-consented block synchronization with private signed disclosure, destination-scoped publisher hints and authenticated inbox admission. Stock-peer acceptance and rollout remain pending.
- Added bounded signed collection pagination, own-digest validation and conservative partial snapshots, with independent disclosure and receive policy.
- Added durable periodic peer repair with bounded concurrency, expiry, saturating backoff, continuation cursors and fresh-hint wakeup; optional repair failures preserve primary inbox acceptance.
- Added transactional remote-block revision markers, recent-change guards and bounded marker retention. The additive marker migration must precede updated production hooks.
- Shared selected-signature header coverage and preserved exact actor IDs, including equivalent zero-padded origin ports, without re-exporting imported block sets.

- Hardened legacy profile preference updates and account rendering for missing settings, while preserving explicit choices and literal display names. Account settings are rendered only for their owner, even when another authenticated viewer requests the settings option.

#### Followed-tag cursor order

- Fixed adjacent newer-page navigation and previous-page links in followed tags
  by letting keyset pagination choose its own ordering, without changing the
  nonpaginated helper or generic custom-order pagination paths.
- Accept the documented since_id parameter in followed-tag API validation.

#### Hashtag pagination qualification

- Exercise indexed and legacy embedded hashtag timelines with the same real API
  cursor contracts, including out-of-order delivery and rebuilt membership rows.

#### Federation retry integrity

- Preserve retryable items in multi-object Announces when another item is rejected,
  retaining stable item identities and the configured Oban retry budget.
- Keep wrapped structured database outages retryable instead of treating them as
  validation rejection; classify cleanup from the latest error, not stale history,
  and preserve database failures for normal bounded worker handling.

#### PostgreSQL queue subscription lifecycle

- Report bounded SQLSTATE diagnostics when Oban subscription commands fail,
  preserving its synchronous cleanup and reconnect behavior without logging SQL
  or notification payloads, changing notifier choices, or adding retry loops.
- Added subscription-result and shutdown-order regression coverage inspired by
  Fedify's listener cleanup repair.

#### Reply, stream and subscription boundary coverage

- Added full-posting regression tests for persisted reply-parent moderation scope.
- Added real authenticated WebSocket tests for queued updates after unfollows,
  audience withdrawal and deletion, with ordered authorized completion barriers.
- Added independent-pool, two-node last-slot hashtag-follow qualification for
  competing tags, rollback and idempotence, observing the exact PostgreSQL lock.

#### Statistics refresh

- Calculate weekly activity in the same bounded background projection so cold
  instance activity requests cannot run a separate unbounded aggregate.
- Replace long compatibility-statistics aggregates with bounded, indexed activity
  pages and publish only complete projections; keep HTTP reads nonblocking while
  refresh runs and preserve the last good counts on failure.
- Exclude internal accounts consistently with the normal account query, retain
  native service bots and hidden authors, and use canonical activity ownership.

#### Mute expiration ownership

- Prevent delayed account mute timers from clearing renewed or permanent mutes,
  and serialize manual changes with expiry against current database deadlines.
- Bind conversation timers to their exact mute row and deadline; cancel unsafe
  unversioned legacy timers rather than unmuting a later preference.
- Commit mute policies and their expiry job atomically, and clear a previous
  notification mute when the user disables that option.

#### Committed privacy cache repair

- Retain one claim-safe pending repair job for public-audience withdrawal and
  public-object deletion, in the same transaction as the mutation. Rollbacks
  discard the repair, while process death after commit cannot lose it.
- Retry incomplete HA cache recovery without exhausting the normal retry
  budget, using a dedicated one-slot queue and identifier-free job payloads.
- Read the locked current object when replacing it with a Tombstone, preserving
  prior deletion metadata and avoiding stale caller audience snapshots.

#### IPv6 destination policy

- Corrected standard NAT64 public-destination handling while blocking embedded private IPv4 addresses, non-global IPv6 protocol allocations, dummy addresses, and SRv6 identifiers.

#### Fail-closed proxy configuration

- Reject malformed or unsupported effective proxy routes before opening a
  connection, including trusted HTTP pools and disabled redirect following,
  rather than silently sending requests directly.
- Validate legacy proxy transports, hosts and port bounds, accept valid IP
  tuple hosts, and retain explicit caller overrides and supported URL routes.
- Keep credentials out of proxy configuration warnings and return normal
  client error tuples for invalid configuration.

#### Pooled proxy redirect lifecycle

- Retire completed Gun responses declaring `Connection: close` before a
  following request can reuse their closing proxy tunnel; do not replay requests
  or retire a streaming lease before its body has been consumed.
- Disable unused Gun reconnect attempts for pooled proxy workers, which already
  retire on disconnect and cannot reuse an automatically reconnected tunnel.
  Direct pooled connections and raw Gun clients retain their retry policy.
- Add actual Gun, Hackney, and Finch redirect coverage for fresh DNS admission
  at each hop, original authority, redirect limits, and disabled following.

#### Finch destination pinning

- Pin protected direct Finch connections after middleware, separating pools by
  original origin and TLS trust policy while retaining origin headers and URLs.
- Route protected Finch proxy and Tor requests through the shared guarded proxy
  transport instead of forwarding unpinned names or bypassing configured proxies.
- Bound protected Finch pools and leases, retain leases while streaming, and
  reap idle or orphaned pools without terminating active users' streams.
- Wait for dedicated HTTP/2 pools to register before dispatching requests,
  with a bounded readiness budget and no replay of already-sent requests.
- Cover negotiated and dedicated HTTP/2, streaming lease release, and actual
  TLS origin and CA rejection with private socket regressions.

#### Hackney destination pinning

- Replace shell-based copyright maintenance with native file handling that
  preserves literal filenames, skips symlinks, and retains line endings.
- Vendor checksum-verified Hackney 4.8.5 to repair truncated SOCKS5 IPv6
  destinations and inconsistent CONNECT authority headers, with private wire
  regression coverage and the original license retained.
- Pin protected Hackney federation and media-proxy requests after request
  middleware, preserving original Host and TLS identity while separating
  protected pools and using numeric CONNECT/SOCKS destinations.
- Preserve explicit and environment proxy policy against the original host,
  rather than silently bypassing it after address pinning.

#### Transport qualification infrastructure

- Added bounded, per-family zero-TTL DNS answer sequences so real HTTP adapters
  can be tested for rebinding between URL validation and socket connection,
  without clearing shared resolver caches or using Internet origins.

#### Pinned HTTP proxy destinations

- Keep protected plain-HTTP requests pinned to their validated IP through an
  HTTP CONNECT tunnel, preventing a forward proxy from resolving the hostname
  again after validation. Preserve the origin Host and proxy authentication
  boundaries, and fail closed if the proxy refuses the tunnel.
- Preserve required IPv6 authority brackets on numeric CONNECT destinations.

#### Shared sensitive-action request budgets

- Bound password-confirming account and MFA requests across HA nodes using
  atomic database-clock account/session budgets, without revoking other sessions.
- Return private retry responses before expensive credential checks, fail closed
  if the shared counter is unavailable, and expire counters through bounded
  indexed janitor cleanup. Successful requests also consume their allowance.

#### Current-account password confirmation

- Confirm sensitive settings through the configured authenticator using current
  database state, rejecting stale passwords, inactive accounts and mismatched
  provider identities instead of trusting cached local credentials.
- Support bind-only LDAP confirmation without account provisioning, retain
  native password-hash upgrades, and preserve the local-password fallback for
  older custom authenticators through an optional confirmation callback.

#### Authorization reauthentication boundaries

- Require fresh credentials before an existing OAuth token, including one held
  in a browser cookie, can authorize another client or broader permissions.
- Make forced login show and validate real credentials, preserve its flag
  through consent, and bind explicit credential login to the entered account.
- Preserve same-client scope descendants and configured authentication backends
  without revoking unrelated sessions after failed attempts.

#### Browser authorization grant integrity

- Keep authorization-code requests on the consent/PKCE flow even when a browser
  already holds a token for that client, instead of redirecting a bearer token.
- Prevent authorization pages from being framed or cached independently of the
  general frontend security setting while preserving existing CSP restrictions.

#### Bounded cluster reconnect polling

- Keep one periodic reconnect timer after immediate peer-recovery requests, so
  disconnect bursts cannot accumulate permanent parallel polling loops.

#### Streaming bearer authentication

- Accept normal HTTP Bearer headers for WebSocket and SSE streaming using the
  shared REST credential parser, preserving explicit query/subprotocol precedence
  and rejecting ambiguous headers without changing request or session state.

#### Streaming read-scope parity

- Require status and notification consent for the combined user stream, use
  chat-read consent for chat streams, and check current token scopes before
  dispatching private notification, chat, or follow-relationship events.

#### Batched cache recovery

- Coalesce queued peer-repair requests into one fixed recovery window rather
  than repeatedly clearing all rebuildable caches. Keep readiness and loader
  fencing active until the clear completes; preserve failed-clear retry handling.

#### Registration identity conflicts

- Return a normal changeset error for duplicate LDAP email addresses, including
  case variants and collisions committed after validation. Preserve the existing
  case-insensitive database identities without rewriting names or email addresses.

#### Translation capability cache authority

- Stop advertising cached language lists or matrices after their provider is
  disabled, and isolate metadata caches by provider module rather than display
  name. Preserve separate source and target language lists.

#### Publishing discovery previews

- Render bounded plain-text publishing labels instead of remote title markup,
  exclude script/style/template text, and avoid deriving discovery titles or
  bookmark destinations from sensitive post bodies. Preserve explicit licence
  identifiers, including URL and JSON-LD identifiers, without fetching them or
  changing canonical post identity.

#### Administrator configuration safety

- Roll back allowed configuration batches when any entry fails validation,
  rather than silently keeping partial changes. Audit actual changes using the
  authenticated administrator identity without logging setting values, preserve
  runtime drift repair, and avoid restarting unchanged applications. Config
  transfer failures retain setting identity and exception class without exposing
  credentials through values or exception messages.
- Redact submitted configuration and administrator tokens from request logs,
  redact ConfigDB values in struct/changeset inspection, and omit secret-bearing
  ConfigDB write parameters from SQL debug logs while retaining semantic audit
  and failure diagnostics. Preserve already-pending restart requirements.

#### ActivityPub collection completeness

- Keep hidden following totals unknown instead of implying an empty collection,
  omit invalid negative totals, and preserve known zeroes. Offset pages use the
  complete collection length when their optional counter is unavailable or
  malformed, never the length of the current page.

#### Personal Worlds update values

- Preserve omitted workspace values without treating explicit null family or
  state values as omissions. Reject null privacy/cache containers before SQL,
  retain explicit false and zero, and allow selected cached display fields to
  be removed without losing other metadata or publishing a new status.
- Reject invalid UTF-8 and NUL text in workspace identifiers, notes and display
  caches before database lookup or storage can raise an exception.

#### Moderation-log query contracts

- Validate typed, bounded actor/search/pagination filters before querying and
  treat search punctuation literally. Restore documented timezone-free UTC
  timestamps while rejecting malformed offsets, and document the actual paged
  response and its consistently filtered total.

#### Atomic list membership

- Serialize membership changes against the current list row and apply account
  batches in one transaction, preventing concurrent edits from losing members
  or exposing intermediate batches. Deleted lists return a normal not-found
  result; unresolved API accounts remain compatible no-ops.

#### Administration resource boundaries

- Fixed featured-group administration to accept its published Flake IDs and
  enforce read/write OAuth scopes. Preserved sparse ordering and made rule
  mutations reject malformed IDs and invalid fields without server errors.

#### Protocol publication privacy

- Withdraw previously exported AT Protocol posts when their current objects
  become private, direct, local-only or otherwise lose their export grant.
  Disabled owners can finish withdrawal without authorizing new public edits.

#### Event text fallbacks

- Recheck the current object's visibility before diaspora* publication so stale
  public Create envelopes cannot export private, direct or local-only content.
- Preserve event titles, dates, places and safe links in text-only protocol,
  feed, email and API representations without duplicating native Nostr calendar
  metadata or changing publication visibility.

#### oEmbed trust boundary

- Preserve valid player frames through oEmbed discovery while discarding sibling
  HTML, scripts, source documents and unsafe frame URLs. Recheck stored cards
  with the same bounded iframe-only sanitizer and retain isolation/referrer policy.
- Accept valid link/photo oEmbed metadata that does not carry player HTML.

#### Native resource availability

- Require status-read OAuth scope before using a token's identity for private
  route previews. Tokens with unrelated scopes retain anonymous public access
  but cannot fetch their owner's private route geometry.
- Project unaddressed native actor resources from their bounded anonymous
  document, never from signed-only names or metadata. Reject failed, redirected,
  mismatched or private responses and keep the stored actor identity canonical.
- Recheck stored Worlds objects and actors in the database before projecting
  public resource metadata. Preserve committed audience withdrawals,
  Tombstones and actor deactivation even when an old public cache copy remains.

#### Decoder process isolation

- Deny fork, vfork and process-style clone in media decoders while preserving
  ordinary threads. Restrict tool-launching exceptions to the exact installed
  image/transform drivers and apply the same leaf policy before every codec.

#### Interrupted transform recovery

- Track atomic media staging with private leases and reclaim old candidates
  only after their owning worker or OS process is proved dead. Bound cleanup,
  reject symlink redirects, preserve live uploads and visit both connected
  backend nodes from the cluster-wide hourly janitor.

#### Confined image metadata

- Replace shell-based image dimension and blurhash commands with direct,
  confined argument vectors and private bounded thumbnail storage. Validate
  blurhash framing and retain dimensions when optional encoding fails.

#### Atomic upload transforms

- Preserve multi-call command invocation names through confinement and prefer
  ImageMagick 7's native converter while retaining the older `convert` path.
- Run Mogrify effects and EXIF GPS removal on confined private copies, then
  atomically replace successful uploads without changing Plug's tracked path.
  Preserve originals on codec errors, empty output, competing edits or commit
  failures. Keep diagnostics separate from binary output and bound scratch.
- Fix format conversion stranding data at a different filename and propagate
  transform failures through Mogrifun instead of reporting false success.
- Report missing media-sandbox prerequisites in preview dependency checks.

#### Confined previews

- Fixed video posters disappearing when output seeking discarded the thumbnail
  frame. Seek before decoding, select a valid JPEG pixel format, and retry
  subsecond clips from zero using the same temporary input and absolute
  operation deadline, including input preparation time.
- Run fetched image previews and video frame extraction with explicit read-only
  input grants, network denial and bounded private tmpfs caches instead of
  unconfined decoder commands. Preserve timeouts, output caps and cleanup.

#### Media process confinement

- Added a fail-closed read-only Linux metadata sandbox with bubblewrap, seccomp,
  restricted credentials/environment and resource limits. Wired audio/video
  probes and EXIF descriptions through it; other image/modifying paths remain
  separate integration work. EXIF tool failures now return absent descriptions
  rather than unhandled exit-status matches.

#### Admin API

- Corrected account response schemas to accept absent remote/group actor email
  addresses without weakening registration or staff access checks. Added HTTP
  coverage that private account fields cannot affect group-member ordering.

#### Qualification

- Hardened federation matrix result accounting so duplicate or malformed fields,
  empty capability claims, and invalid browser stream counters cannot produce a
  passing result. Added isolated process-level dispatcher regression tests.

#### Catalogue workflow

- Added bounded work-to-edition discovery by exact cached work identity, with
  parent visibility checks and no remote fetching or timeline publication.
- Added bounded catalogue co-author lists with cached public Author validation,
  legacy single-author compatibility, and safe editability for complete references.
- Honored authenticated Updates that explicitly clear an existing quote stamp,
  retiring the grant without deleting the quote or publishing a second Update,
  while preserving partial Updates that omit authorization.
- Queued proven public stamp revocations transactionally for published local
  quotes' followers, preserving the original author's wire body and refusing
  private, unpublished, unproven or relationship-bearing forwarding payloads.
- Added a concurrent accepted-grant index for author-bound stamp revocation
  lookups, including unknown stamp URIs, to avoid scanning the grant ledger.
- Recognized stamp-only quote revocations from accepted, author-bound grants
  without fetching deleted documents or deleting the quoting post, and kept
  reconstructed grant relationships out of the stored incoming wire payload.
- Minimized outgoing quote-authorization Deletes to the stamp URI, keeping
  quote and target relationships out of revocation payloads while retaining
  the validated internal document for local processing.
- Streamed committed quote-grant Updates even when only their timestamp changes,
  and aligned grant publication and decision locks with ordinary object edits.
- Initialized local quote grants and approval requests inside direct Create
  transactions before federation or streaming, so normal CommonAPI posts do
  not bypass the quote lifecycle or count pending quotes as accepted.
- Queued durable quote Updates when a local quote's approval is withdrawn,
  clearing its stamp without deleting the quote, and serialized publication
  with grant changes to prevent stale approval workers from restoring it.
- Rejected malformed explicit quote-policy rules without raising or advertising
  legacy permission, while preserving valid rules and policy-free legacy posts.
- Isolated malformed optional Note/Page media from valid siblings with a
  bounded candidate scan, preserved overflow links and omission notices, and
  kept credential-bearing URLs out of overflow previews.
- Batched viewer-bound group relationship state for cards and directory pages,
  preserving membership and request visibility without repeated per-row SQL.
- Bound chronological Nostr group cursor anchors to their original filtered
  group query, preserved combined cursor bounds, and stopped invalid anchors
  from replaying the first page.
- Kept chronological Nostr since-ID pages from being pre-filtered by ingestion
  IDs, preserving newer publications that arrived before their cursor anchor.
- Made group, source and RSS offset pages deterministic when follow or local
  membership updates share the same timestamp.
- Fixed hidden group member directories being exposed to unrelated accounts
  with read scopes, while retaining access for group owners and moderators.
- Fixed group-card member counts bypassing actor follower-count privacy, while
  preserving the account owner's ability to see its own counts.

#### Operations

- Bounded retained-object scan bookkeeping with a PostgreSQL statement budget,
  preserving reusable connections and caller timeout settings while deferring
  slow marking instead of repeatedly failing an entire janitor slice.
- Distinguished cancelled, discarded and snoozed Oban attempts from success,
  bounded monitor labels and state growth, and emitted privacy-safe native
  timeout events without retaining job payloads in the monitor mailbox.

#### Performance

- Applied a keyset stream's initial offset only once, preventing later batches
  from skipping additional records after advancing the primary-key cursor.
- Kept outbox roots and limited pages navigable while exact totals are slow
  or unavailable, preserving shared count work and reader visibility instead
  of blocking content on an aggregate or reporting a fabricated zero.
- Bounded exact outbox-count database attempts to five seconds, protecting
  federation connections from minute-long count attempts under heavy load.
- Used actor- and audience-aware PostgreSQL plans for exact outbox totals,
  avoiding generic prepared plans that can scan the large public-recipient
  index before counting one actor, without weakening visibility filters.

#### Runtime reliability

- Fixed successful staff deletion responses for posts by inactive authors so
  the API returns the authorized pre-delete status instead of `null`, without
  exposing retained content through ordinary status or history endpoints.
- Restored followed users' self-replies in following-only reply timelines using
  the cached parent's indexed identity, without fetching missing parents or
  admitting replies to unrelated users.
- Kept moderation report snapshots independent of later edits and deletions,
  with an explicit staff-only evidence renderer while normal status APIs still
  reject private snapshots and deleted content.
- Corrected oversized object ID diagnostics to identify the object rather than
  incorrectly describing it as an activity.
- Repaired qualification fixtures for durable reply-fetch plans, personal inbox
  routing, current Oban insertion signatures, upload size metadata and private
  chess rendering, and stopped admin document tests from rewriting bundled assets.
- Guarded Nostr private-message relay advertisements against actors with no
  stored identity. Strengthened remote-object qualification with real HTTP
  redirect and independent request-signature checks, corrected worker-owned
  fetch fixtures, and restored meaningful generated-password regression tests.
- Kept bounded Nostr rejection shapes in structured console/syslog metadata
  and corrected diagnostic-context test keys without dropping their assertions.
- Updated supported HTTP transport dependencies to h2 0.12.4, hackney 4.8.5,
  quic 2.1.1 and webtransport 0.4.8 through the normal dependency resolver.
- Kept bounded CLI password input byte-oriented while avoiding a StringIO
  prompt incompatibility in the current Elixir toolchain; covered CRLF, UTF-8,
  EOF, empty input, invalid encoding and oversized input with regressions.
- Gave isolated unit-test cohorts a guarded empty fixture baseline before
  application startup, verifying the namespace, endpoint and actual PostgreSQL
  data directory. Production, HA fixtures, migration history and extension
  tables are excluded, and reset SQL never uses CASCADE.
- Repaired strict source formatting and namespace/file checks while retaining
  their diagnostics and adding regression coverage for protocol naming rules.

#### Cultural collection workflows

- Continue through received cultural collection pages in bounded shared cache
  batches, retaining order and unknown members while rejecting private,
  unrelated and cyclic pages without browsing-time remote requests.
- Display typed catalogue metadata that legitimately omits delivery fields,
  while keeping explicit private audiences hidden and incomplete collection
  counts distinct from authoritative empty snapshots.
- Show ordered received NeoDB collection members, including typed books and
  films, and retain unresolved references instead of silently dropping them.
- Distinguish empty, partial and bounded collection snapshots. Public cached
  roots and first pages are projected in batches without browsing-time remote
  fetches, timeline publication or disclosure of private cached metadata.
- Open collection items locally, route books to their native Books workflow,
  and load saved-list controls only after an explicit user action.
- Recover nested/localized legacy NeoDB text at read time without rewriting
  signed objects, changing library references or deleting uncertain records.

#### Backend release qualification

- Made the BE/Pleroma smoke endpoint wait configurable and bounded, with a
  10-minute default and 30-minute maximum, so cold compilation does not cause
  false startup failures on slower QA hosts.

- Added the previously omitted specialized native-workflow smoke lanes to the
  default release gate, so runtime workflow coverage is exercised rather than
  inferred from static contracts alone.

- Aligned the ForgeFed workflow contract with its explicit stock Forgejo
  unsupported-state result, keeping that limitation visible without treating
  it as a passing interoperability lane.

- Removed a production compile warning in federated-target fetch options while
  preserving the private Docker-peer exception in development and test builds.

- Made the Vervis smoke wait for PostgreSQL TCP readiness rather than its
  initialization-only local socket, and aligned its frontend build image with
  the FE Node.js 26.12.1 minimum.

- Added bounded exponential backoff to the Vervis native-workflow Factory
  discovery loop, avoiding per-second `/new-deck` reloads while waiting for
  delayed peer ingestion.

- Matched the federation safety FE test container to the FE manifest's
  minimum Node.js version (26.12.1), so its Yarn install and targeted tests
  no longer run under unsupported Node 24.

- Kept HTTP-level ActivityPub failures, including peer-returned 500 responses,
  in endpoint delivery history without marking the whole host unreachable;
  transport failures still trigger host reachability backoff.

- Removed a BE compiler warning by grouping the outbound delivery receipt helper
  clauses together.

- Fixed outbound HTTP defaults so Gun federation requests honor the configured
  per-pool receive timeout instead of being capped by a hard-coded 5-second
  shared default.

- Corrected the XWiki federation smoke harness to assert its observed
  unsupported-Delete HTTP 500 from backend delivery logs instead of relying on
  proxy access logs, while continuing to check that the peer retains the
  original Create.

- Updated XWiki capability coverage after the pinned peer retained a direct
  Create addressed via `to`/`cc` without an existing Follow; this is supported
  delivery behavior, not a stock limitation.

- Made the XWiki post-Delete receipt check robust to actor-inbox URL
  canonicalization by matching the peer origin and independently asserting a
  new HTTP 500 publisher response.

- Updated Ecto to patched 3.14.3 for CVE-2026-118391 and refreshed the
  compatible `nimble_options` lock entry during dependency resolution.

- Resolve outbound delivery-receipt object IDs through the persisted Object
  instead of the nonexistent `Activity.object_id` field.

- Preserve Delete fanout for remote inboxes that received a directly addressed
  Create by recording one reachable delivery receipt per inbox after Create
  jobs are durably queued; Delete scheduling consumes those receipts only after
  its inbox jobs are stored.

- Corrected the XWiki Delete matrix boundary: stock XWiki acknowledges
  unsupported incoming Deletes with HTTP 200 but ignores them, so the smoke
  now waits for actual post-Delete delivery and verifies the original Create
  remains; comment Delete is marked untested when its private Create was not
  retained by XWiki.

- Classified direct recipient-targeted Create delivery to a non-following
  XWiki actor as a documented stock limitation; the smoke asserts and reports
  the unsupported `to`/`cc` boundary instead of treating it as a BE failure.

- Corrected the XWiki federation smoke to observe the peer's HTTP 500 response
  to unsupported incoming Delete activities and verify the original Create
  remains in the collection, instead of waiting for an XWiki parser log string
  that stock XWiki does not emit.

- Resolve incoming HTTP-signature actor IDs that differ only by an explicit default HTTP port; try the peer's exact declared key ID before a same-actor alias while keeping cryptographic verification strict.

- Capture bounded XWiki and proxy logs plus a longer smoke-backend log tail
  before cleanup when the XWiki federation lane fails, preserving asynchronous
  signature-rejection evidence without retaining disposable containers; report
  follow failures by observed relationship state rather than inferred peer intent.

- Preserve backend-acknowledged native issue state against older stream snapshots
  and wait for the resolved state before the ForgeFed browser test reopens it.

- Record Forgejo's measured stock software-allowlist rejection as unsupported
  rather than failing result accounting; do not count blocked cross-software
  behavior as passed.

- Bound Iceshrimp smoke HTTP requests and remote-account lookup to finite
  deadlines so a stalled peer search cannot hold the matrix runner indefinitely.

- Allow only the validated Iceshrimp peer hostname through the existing exact
  private-address allowlist in its isolated smoke BE configuration.

- Give cold Iceshrimp smoke BE compilation up to ten minutes to become ready,
  while validating any timeout override.

- Add an opt-in Mix/Hex build cache scoped to one isolated backend candidate so
  repeated federation safety runs can reuse compiled dependencies without
  writing into the source checkout; keep ephemeral behavior as the default.

- Install the pinned Corepack version in the Node 26 federation safety
  container before invoking the frontend's immutable Yarn test workflow.

- Include the tracked Ghost MySQL initialization script in the isolated
  candidate and recognize the exact Ghost smoke temporary-directory prefix in
  guarded cleanup.

- Supply the required character username when creating the native Bonfire Group in its ValueFlows lane.

- Verify Mobilizon event edits against rendered page text so hidden duplicate labels cannot cause a false browser failure.

- Expose named GoToSocial base helpers and remove Takahe's `eval`/`sed` function cloning, which failed while reparsing heredoc-heavy shell functions.

- Remove only stale `fast_html` CMake cache entries when an isolated Loops or Sharkey build has moved to a different workspace path.

- Compare Lexbor CMake cache ownership with the explicit `/work` container mount so stale `/workspace` native build state is discarded before compilation.

- Replace Debian's unavailable `netcat` virtual package with `netcat-openbsd` in the temporary pinned Takahe smoke Dockerfile before image build.

- Run the native-workflow browser FE build with Node 26.13.0, satisfying the canonical frontend's declared Node 26.12.1 minimum.

- Verify the Gancio native Event browser workflow against the Ottawa place
  selected by its fixture, not the generic missing-location placeholder.

- Omit null optional Place fields from Gancio Event delivery copies so stock
  Gancio can ingest the structured location without changing the local Event.

- Give each wide federation smoke run a fresh report directory by default and
  reject non-empty explicit destinations so stale logs cannot contaminate a
  later lane summary.

- Give Mobilizon browser events a platform-specific, unique fixture title;
  verify edit responses retain the displayed status identity and render both
  before and after the corresponding WebSocket update.

- Require Ibis smoke actor lookup to match the requested remote handle and origin, rejecting unrelated local-account search results.

- Redact secret, token, authorization, and code-verifier parameters from Phoenix request logs, including OAuth client secrets and refresh tokens.

- Align ActivityPods C2S Follow smoke negotiation with its documented client flow: send the ActivityStreams-profiled JSON-LD Content-Type, retain plain JSON-LD Accept, include the authenticated actor, and let the outbox supply its context. The pinned stock peer still returns a SemApps JSON-LD clone RangeError before federation, so this lane remains unqualified.

- Avoided fetching scalar Group `attributedTo` owner actors as moderator collections; malformed or stale moderator refresh jobs now cancel before network access.

- Kept Discourse smoke ActivityPub actor, activity, and object IDs on one HTTPS origin, matching the official plugin's HTTPS identifier generation and the harness's trusted local CA.

- Run the Discourse root-thread interoperability probe before BE-generated interaction bursts can trip stock Discourse's 10-POST/minute ActivityPub inbox limit; preserve normal BE 429 retry/backoff behavior.

- Add a database-free runner for isolated ExUnit files so pure protocol and
  response-compatibility tests do not need the full Ecto test bootstrap.

- Negotiate scalar Group actor attribution for Discourse's ActivityStreams
  JSON-LD profile, including stock configurations that omit the optional
  User-Agent, while retaining moderator-collection arrays for ordinary
  ActivityPub requests and varying caches on both negotiation headers.

- Route the Discourse Group compatibility adapter through local actor-profile
  responses, where Group actor JSON is served, rather than relying only on the
  separate ActivityPub pipeline.

- Compile configured runtime HTML scrubbers during shared Mix-task startup so
  relay and maintenance commands can hydrate remote actors without crashing
  while sanitizing profile fields.

- Return an explicit `not_found` result from native object discovery for missing,
  private, or tombstoned objects, keeping the privacy-preserving
  indistinguishability while preventing deleted links from reopening live status.

- Return the same `not_found` result for ActivityStreams Tombstones so deleted
  native objects cannot resolve back into live statuses.

- Accept a PeerTube Video Delete from the exact account explicitly attributed
  by its same-origin channel Group actor, while continuing to reject other
  same-origin accounts.

- Make the PeerTube browser lane verify successful video editing plus a visible,
  recoverable stale-editor 409 instead of incorrectly demanding that two
  concurrent writes both succeed.

- Include the ActivityPods issue-lifecycle HTTP status and authoritative
  conflict state/revision in browser-smoke failure diagnostics.

- Add Vervis to the default release-gate selection and guard the complete 46-local plus six-public federation matrix against lane omissions.

- Record stock Vervis 0.1's missing `Create-self` activity with canonical native workflow and origination receipts; retain explicit unsupported/not-tested capability states and keep the incomplete lane unqualified.

- Scope Flohmarkt browser smoke checks to visible listing cards and redact credential-bearing warning/error lines instead of dumping raw application logs on failure.

- Filter the affected emSign cross-certificate by exact DER fingerprint and reject partial-chain trust in outbound TLS.

- Release reverse-proxy response leases on bodyless, completed-buffer and stream-error paths.

- Add bounded keyset pagination to saved Worlds lists so matching private and
  public entries remain reachable beyond the first 200 rows.

- Return a generic 503 when admin MediaProxy cache invalidation fails, keep
  detailed failure data in server logs, and avoid banning URLs before purge
  succeeds.

- Added bounded JPEG XL previews through a detected FFmpeg `libjxl` decoder,
  returning JPEG output and falling back to the signed media proxy when input
  is malformed or no compatible decoder is available.

- Preserve the original sensitive flag and spoiler text on flattened boost
  envelopes and nested status responses, so a compatibility client cannot
  treat the original post as warning-free.

- Ignore incoming ActivityPub hashtag metadata whose name exceeds 2,048 bytes
  before or after lowercase normalization, protecting indexed hashtag storage
  without rejecting the containing post.

- Stabilize active-directory pagination with an account-ID tie-breaker when
  users share the same last-status timestamp.

- Allow the public Manyfold preview resolver to expose same-origin PLY files,
  retaining its existing actor, audience, path, timeout, and HTML-size checks.

- Add regression coverage that preserves bounded, unrecognized ActivityPub actor
  references such as Mobilizon's `todos_url` through actor refresh and rendering.

- Keep ActivityPub inbox acceptance tied to durable job insertion: return a retryable 503 with Retry-After when enqueue fails, and do not synchronize followers until the inbox work is accepted.

- Keep missing required schema fatal at startup while allowing only the two audited concurrent summary/Nostr index migrations to finish online. Log their pending state and retain strict checks for every other migration, including future index migrations.

- Kept authority validation on complete IDNA-aware origins, restored bounded Accept negotiation, and encoded WebFinger resources without allowing query parameters to change the target.

- Repaired followed-hashtag cursor SQL and retained authenticated owner access from stale account snapshots while denying fully hidden follower pages to other accounts. Public count-only pages remain readable without identities.

- Routed incoming quote and feature consent requests through their validators and transactional side effects, and kept private quotes out of public quote counters.

- Reconciled legacy fixtures with current scope, authority, embedded changeset and key metadata contracts. Isolated origin cooldown state between tests while retaining origin-wide HTTP 429 admission, and kept timestamp-only video refreshes from becoming apparent edits.

- Synchronized the served JSON-LD schema with the compiled outbound terms and handled invalid IDNA label exits in domain block matching.

- Kept outbox continuation cursors aligned with descending activity results so later pages do not repeat the first page.

- Confirmed the complete current search document during cleanup recovery, avoiding repeated identical repair submissions. Recognized both legacy Tesla and structured HTTP publisher errors when retiring exhausted retries.

- Documented media update authorization failures in OpenAPI and corrected controller fixtures to exercise ownership with valid request content types. Preserved remote-follow caller-IP validation, ordinary OAuth consent and anonymous search limits.

- Resolve Oban options after persisted configuration loads, and normalize saved options before drift comparison so required maintenance and media concurrency survive ConfigDB transfer without repeated restarts.

- Restored required shared-counter and block-state cleanup jobs after stale ConfigDB cron overrides, preserving custom worker schedules and an explicitly disabled crontab. Kept test-only automatic cache refresh outside bounded Sandbox suites and scoped OAuth credential fixtures to ordinary user permissions.

- Applied the existing bidirectional block policy at the shared notification persistence boundary, including direct callers, while preserving privileged report delivery. Qualified public-provider retry fixtures against the public Nominatim policy and aligned account-move tests with current reauthentication and error responses.

- Preserved implicit HTTPS ports in WebFinger account identifiers while retaining explicit ports, repairing XRD group discovery and plain remote-handle resolution.

- Corrected pending test imports and OTP API calls, and passed generated scenario parameters through ExUnit context so strict compiler checks cover all cases without constant-branch warnings.

- Preserved safe media representations when an unused href is invalid, kept GPX segments in document order, and accepted bounded Flake IDs for queued account/report webhooks. Reconciled remaining fixtures with nested recipients, hidden counts, verified same-origin video editors and Oban assertions.

- Repaired required media URL validation for Ecto embeds and removed script/style bodies from derived presentation text. Updated pending fixtures for current return contracts, search configuration, key metadata precedence and unique test groups.

- Corrected the CA bundle helper's Elixir comment syntax and resolved the CAStore dependency lock to 1.0.22 so the pending backend release can pass locked dependency validation.

- Corrected the pending NeoDB pagination change to use the provider's fixed twenty-result pages and slice at the requested offset, avoiding an undefined variable and unsupported page-size parameter.

- Grouped the uploaded-media strategy clauses so the pending symlink protection compiles with warnings treated as errors.

- Qualified pending compiler diagnostics by grouping key/group clauses, removing unreachable private branches and an unused alias, using the file API's explicit write-error result, and keeping RSS CDATA safe tuples out of plain XML interpolation. Debug logging uses the existing Logger API.

- Render validated ActivityPub language on user and tag RSS items through escaped
  Dublin Core elements, omitting missing or invalid values.

- Preserved singleton attachment warming for binary URLs and corrected a Nostr collision fixture to require the authoritative identity binding rather than reclaim an unbound actor URI.

- Serialized Nostr Mix-task tests around the VM-global shell and captured its actual process messages to remove output-capture races in the full backend suite.

- Fixed the email-sanitization fixture delimiter so the full test suite can load the intended hostile HTML input.

- Corrected the user-inspection test's comment syntax so its credential-redaction assertions are included in qualification.

- Reconciled the pending backend with strict source checks: aligned OAuth guard file paths with module names, normalized affected line endings and formatting, and corrected the group-vote fixture's CommonAPI alias.

#### Verified object URL alias privacy

- Resolve verified URL aliases from the current stored object row before visibility checks, avoiding stale node-local audience snapshots after privacy changes.

#### OpenID provider identity guidance

- Documented the Keycloak email UID trust requirement and migration impact of changing provider UID fields.

#### Scheduled publication failure recovery

- Added worker regression coverage for retaining a scheduled draft when status validation rejects publication.

#### Parameter identity rate limits

- Keep normalized parameter-only buckets active without trusted client-IP metadata and retain hashed identity keys.

#### Group reply audience protection

- Preserve the parent group's canonical audience and apply the same reply authorization when ordinary clients omit group-specific fields.

#### Persisted reply-parent moderation scope

- Resolve reply targets through the persisted parent ID before applying visibility and group authorization, so caller-supplied cached parent fields cannot substitute a different review scope.

#### ActivityPub attached link previews

- Preserved FEP-8967 Link attachment `href` values as links instead of coercing them into media URL alternatives.

- Kept valid attached links clickable when remote attachment overflow is bounded.

#### Native book catalogue identifiers

- Added validated BnF and LibraryThing identifiers to Work and Edition records, including ActivityPub output, book-editor round trips, and catalogue links.

#### Federated group profile updates

- Queue an ActivityPub Group Update after local group profile changes so remote followers receive renamed or revised group metadata. Keep group metadata on the Nostr community publisher instead of emitting a person-style profile event.

#### PeerTube video update streaming

- Persisted timestamp-only remote PeerTube Video Updates without emitting a timeline update event; substantive video edits continue to stream.

- Added coverage for in-progress PeerTube video attachments without `mediaType`, preserving the validator's safe octet-stream fallback.

#### Native object classification

- Prefer explicit ActivityPub object types over server-level NodeInfo software labels when resolving supported native-world families. Generic objects retain the existing software-hint fallback.

#### User inspection privacy

- Restricted default user-struct inspection to a small safe identity summary, excluding credentials, private keys, confirmation tokens, email addresses and account settings from ordinary diagnostics.

#### Local moderation warning authority

- Preserve staff-applied content warnings across remote and custom object updates, including stale writers. Store local authority separately from signed ActivityPub data and release it on staff clear. Recover the latest explicit per-object decision across Create aliases.

#### Account preference recovery

Unreleased - statistics refresh

- Share bounded background aggregation for weekly activity; preserve complete cached weeks without blocking HTTP requests.

- Calculate complete native projections through bounded indexed pages instead of a long SQL checkout.

- Keep cold/expired HTTP reads nonblocking and preserve the previous projection on failure.

- Match internal-account exclusion and canonical activity ownership without excluding hidden authors or native service bots.

Unreleased - mute expiration ownership

- Keep renewed/permanent account mutes safe from stale timers; serialize manual changes and expiry using current SQL deadlines.

- Bind conversation expiry to its mute-row generation and deadline. Cancel unversioned legacy conversation timers conservatively.

- Commit mute state and timer together, and honor changed notification preferences. Consumer-first rolling deployment is required.

Unreleased - committed privacy cache repair

- Persist claim-safe coalesced repair with public withdrawal/deletion; discard on rollback and retain recovery after writer death.

- Use a dedicated one-slot cache_repair queue, bounded HA recovery attempts and snoozed recovery during outages. Job payloads contain no post bodies or identities.

- Build Tombstones from the locked current object and preserve the first deletion's metadata.

Unreleased - IPv6 destination policy



Unreleased - fail-closed proxy configuration

- Reject invalid configured/effective proxy routes before connection creation across HTTP pools and redirect modes. Preserve supported routes and explicit overrides instead of silently selecting direct I/O.

- Validate proxy transport/host/port values, support valid IP tuple hosts, and keep credentials out of configuration warnings. Focused suite passes 149 cases.

Unreleased - pooled proxy redirect lifecycle

- Retire fully consumed Gun Connection:close responses before their closing route can be reused. Preserve streaming leases and never replay requests.

- Disable reconnect attempts that pooled proxy workers cannot use because they retire on disconnect. Preserve direct pooled and raw Gun retry policy.

- Add actual three-adapter redirect/DNS/authority/budget tests and proxy retry/non-replay/streaming coverage; focused suite passes 135 cases.

Unreleased - Finch destination pinning

- Pin direct Finch requests with origin/trust-isolated bounded pools; retain stream leases and reap idle/orphaned pools. Use the shared guarded transport for proxy/Tor routes, preserving real streaming and operator proxy policy.

- Bound dedicated HTTP/2 readiness before dispatch without replaying requests. Add private wire coverage for negotiated/dedicated HTTP/2, stream lease release, and TLS origin/CA rejection.

Unreleased - Hackney destination pinning

- Replace shell-based copyright maintenance with literal-path native file handling, symlink exclusion and line-ending preservation.

- Vendor verified Hackney 4.8.5 for complete SOCKS5 IPv6 encoding and consistent CONNECT target/Host authority formatting; retain package provenance and private wire regression coverage.

- Pin protected federation/media-proxy connections after middleware while retaining original Host, verified TLS identity and isolated pools. Preserve explicit/environment proxy policy, using numeric CONNECT/SOCKS destinations instead of a second origin lookup.

Unreleased - transport qualification infrastructure

- Added bounded per-family zero-TTL DNS sequences for actual adapter rebinding tests, without shared-cache resets or Internet origins. This is test infrastructure, not a claim that every adapter is now protected.

Unreleased - pinned HTTP proxy destinations

- Tunnel protected plain-HTTP requests to their validated IP instead of allowing a forward proxy to resolve the hostname again. Preserve origin Host and proxy authentication boundaries; proxy refusal fails closed.

- Preserve IPv6 authority brackets on numeric CONNECT destinations.

Unreleased - shared sensitive-action request budgets

- Bound sensitive account and MFA requests with atomic shared account/session budgets across nodes. Return private retry responses before expensive proof, fail closed on counter failure, and remove expired counters in bounded indexed janitor batches. All attempts count; unrelated sessions remain valid.

Unreleased - current-account password confirmation

- Use current database accounts and the configured confirmation backend for sensitive settings. LDAP confirmation binds without provisioning accounts; native hash upgrades and the legacy custom-authenticator local-password fallback remain available.

Unreleased - authorization reauthentication boundaries

- Require fresh credentials for another client, broader OAuth permissions or forced login, even with a token-backed browser cookie. Verify explicit credentials, preserve same-client descendant grants, and retain configured authentication backends without unrelated-session logout.

Unreleased - browser authorization grant integrity

- Preserve authorization-code and PKCE consent when the browser already has a client token. Enforce non-frameable, no-store authorization pages without replacing existing CSP restrictions.

Unreleased - bounded cluster reconnect polling

- Cancel the prior reconnect timer when scheduling the next poll, preventing disconnect bursts from multiplying permanent background polling loops.

Unreleased - streaming bearer authentication

- Support standard Bearer headers on WebSocket/SSE streams using the shared REST parser, preserving existing credential precedence and request-local state.

Unreleased - streaming read-scope parity

- Enforce combined-stream and private-event read scopes, including current token ownership, expiration and revocation, without treating an authenticated socket as blanket read consent.

Unreleased - batched cache recovery

- Batch queued peer-repair requests without extending the first deadline, keeping readers fenced until caches clear and retaining real failure diagnostics.

Unreleased - registration identity conflicts

- Handle duplicate LDAP email addresses through normal changeset errors, including case variants and late conflicts, while preserving stored identity spelling.

Unreleased - translation capability cache authority

- Honor disabled translation providers before reading cached language lists or matrices, and isolate provider metadata by module rather than display name.

Unreleased - ActivityPub collection completeness

- Omit hidden/invalid ActivityPub totals, retain explicit zero, and keep complete-collection counts distinct from page length. Preserve raw HTTP object identity without pretending to support portable DID gateways.

Unreleased - personal Worlds update values

- Validate explicit null privacy/state/cache values, preserve false/zero and nullable clears, and remove selected cached display fields without losing unrelated metadata or creating posts.

- Guard workspace identifiers, notes and cached text against invalid UTF-8 and NUL before PostgreSQL lookup or storage.

Unreleased - moderation-log query contracts

- Validate actor/search/pagination scopes before SQL, use literal case-insensitive text search, and accept documented timezone-free UTC dates without ignoring malformed offsets. Document bounded pages and the actual items/total response.

Unreleased - atomic list membership

- Serialize membership updates against the current row and commit complete account batches once, preserving concurrent unrelated changes and returning not-found for deleted lists.

Unreleased - administration resource boundaries

- Accept published featured-group Flake IDs and enforce read/write administration scopes.

- Return validation/not-found responses for invalid rule mutations without treating numeric ID ranges as built-in policy.

Unreleased - protocol publication privacy

- Withdraw AT Protocol records after loss of the current object's public export grant; allow inactive-owner cleanup while refusing late public edits.

Unreleased - Event text fallbacks

- Recheck stored object visibility before diaspora* exports so a delayed public Create cannot leak subsequently-private, direct or local-only content.

- Preserve structured event details in plain-text exports, feeds, email and API text while retaining native calendar payloads and existing publication visibility.

Unreleased - scheduled request normalization



Unreleased - scheduled quota admission



Unreleased - private-instance OAuth credential ownership



Unreleased - external OAuth provider callback safety



Unreleased - media cleanup recovery

- Attempt every eligible attachment deletion while retaining failed-batch metadata for retry.

- Treat absent files under an available root idempotently, never a missing storage root.

- Decode confined storage URLs once and fix canonical local-media ban lookups.

- Document/test that post visibility changes do not revoke public-by-possession media URLs.

Unreleased oEmbed trust boundary - 2026-10-15

- Use a dedicated iframe-only sanitizer for discovered and cached oEmbed cards, preserving valid players without sibling scripts/styles/overlays or unsafe frame URLs. Keep explicit sandbox/referrer restrictions and support link/photo responses without HTML.

Unreleased native resource availability - 2026-10-15

- Apply the normal status-read OAuth scope to private route previews. Tokens with unrelated scopes fall back to anonymous visibility instead of inheriting private geometry access.

- Verify unaddressed native actor resources anonymously and use only that public document's metadata. Never substitute signed-only fields after a denied or malformed response; retain the stored actor identity and bounded no-redirect fetching.

- Keep current database object/actor policy authoritative at the Worlds resolver, so stale public caches cannot undo private audiences, Tombstones or actor deactivation. Preserve public discovery and anonymous checks for unaddressed resources.

Unreleased decoder process isolation - 2026-10-15

- Prevent media decoders from spawning child processes without blocking ordinary threads. Trusted installed image/transform drivers apply a separate leaf filter before each codec; uploaded lookalike scripts receive no exception.

Unreleased interrupted transform recovery - 2026-10-15

- Recover registered atomic media candidates after worker/process death through a private, bounded, hourly cluster-aware lease janitor. Keep live uploads, original files and unregistered legacy data untouched.

Unreleased confined image metadata - 2026-10-15

- Replace shell-based image metadata and blurhash extraction with confined direct commands, private thumbnail scratch and validated hashes. Preserve dimensions when optional blurhash encoding fails.

Unreleased atomic upload transforms - 2026-10-15

- Preserve executable invocation names for multi-call tools such as ImageMagick identify; prefer available magick conversion and retain the older convert fallback.

- Confine modifying image/GPS tools to private copies and atomically commit only successful non-empty results. Preserve originals and clean staging on failures or competing edits. Keep mandatory privacy failures fatal and diagnostics out of image bytes.

- Keep format conversions at Plug's tracked tempfile path; retain command-prefix compatibility, propagate Mogrifun failures and report missing sandbox prerequisites.

Unreleased confined previews - 2026-10-15

- Repair representative video frame seeking and JPEG pixel-format negotiation. Retry subsecond clips from zero using the same temporary input and absolute operation deadline, including preparation time.

- Confine fetched image and video preview decoders. Keep cache writes in bounded private tmpfs instead of host storage, preserve input-file privacy and cleanup, and restrict ffmpeg to local file/pipe protocols.

Unreleased read-only metadata confinement - 2026-10-15

- Confine ffprobe metadata and EXIF description commands to their input files and trusted runtimes, without decoder network access or inherited server credentials. Preserve optional metadata behavior when confinement is unavailable.

- Bound decoder address space, CPU, files, descriptors and core dumps. Keep modifying/image pipelines explicitly pending rather than claiming complete media isolation.

- Handle EXIF command failures and invalid description bytes without raising; preserve existing user descriptions and configured limits.

Unreleased admin account response contracts - 2026-10-15

- Accept null emails in administrative account responses for actors without email addresses. Keep registration requirements and staff authorization unchanged.

- Cover private-field member sorting through HTTP, including changed hidden values and attempts to order by email, password hashes or registration reasons.

Unreleased local Update destination integrity - 2026-10-15

- Keep local edits within their existing Group destinations and Ticket project parents, including recipient-only and envelope-only destinations. Content links to groups no longer cause Update fanout through newly referenced groups.

- Preserve Person mentions, unresolved personal delivery addresses, existing Group updates, partial edits, public-audience withdrawal and the existing remote Update policy.

Unreleased local mutation authority edges - 2026-10-15

- Validate all supplied local Update ownership references, including attribution lists, against the persisted owner. Preserve partial updates, confirmed aliases and legacy nulls without allowing a matching actor to mask foreign attribution.

- Reject new Locks from deactivated local owners, including stale cached owners and local group actors. Preserve withdrawal of an existing Lock and the existing remote-origin compatibility policy.

Unreleased confirmation privacy and target throttling - 2026-10-15

- Return the same confirmation-resend acknowledgement for missing, confirmed and unavailable accounts. Only active local pending accounts can receive mail. Derive the target rate-limit identity from the actual selected email or nickname, ignoring irrelevant fields and normalizing whitespace and case.

- Added regression coverage for acknowledgements, mail queue effects, target budget bypasses and registration identity/privilege isolation. Public handle discovery and ordinary signup uniqueness responses are unchanged.

Unreleased mail-link JWT key-material hardening - 2026-10-15

- Reject recognizable BOM-prefixed PEM, SSH certificates, DSA and security-key documents when configured as mail-link HMAC secrets. Preserve valid binary symmetric and asymmetric signers, configured algorithm pinning, and unsubscribe claims. This is misconfiguration hardening, not a claim that unsigned JWTs were accepted. DPoP and ActivityPub signature algorithms are unchanged.

- Qualification: 51 focused backend cases (38 signer cases and 13 native project-discovery contracts). Five new document-prefix regressions failed before the repair. Strict warning/consistency/readability gate passed across three JWT files; full-project release gates remain separate. The served frontend is unchanged during this backend rollout; its separately qualified update follows.

Unreleased application settings coherence repair - 2026-10-15

- Empty and deletion-only patches for unseen apps no longer create unused settings buckets or rewrite account timestamps. Preserve existing buckets, nested merge semantics and commit-aligned cache eviction.

- Qualification: 21 focused backend tests, including eight real independent-node cases and two new SQL write regressions that both failed before the repair. Strict warning/consistency/readability gate passed for four changed files. Full-project qualification remains separate; frontend unchanged.

Unreleased relay delivery qualification - 2026-10-15

- Added six relay transport contract tests for follows, matching acceptance, rejection, replay-safe delivery, unfollow cleanup and both actor-reference forms. No application runtime change was required.

- Qualification: 27 distinct focused backend tests; warnings-as-errors compilation and scoped strict warning, consistency and readability checks passed across 15 files. Full-project gates remain separate. Frontend unchanged.

Unreleased request boundary repair and coverage - 2026-10-15

- Reject non-text WebFinger resources with ordinary not-found responses rather than regex argument errors. Remove the private fallback made unreachable by the public type boundary.

- Add real loopback Endpoint tests with delayed, fragmented 1 KiB and 512 KiB JSON, form, raw and multipart bodies. Verify exact parsed bytes, digests, fallback ownership and uploaded fields without authentication or publication.

- Qualification: 83 focused cases, including six malformed-resource and ten socket-body cases; six resource cases failed on the previous runtime. After a byte-equivalent fixture notation correction, retain81 unchanged passes and rerun only the two affected multipart cases. Strict warning/consistency/readability passed across15 source files; broader release gates remain separate.

Unreleased WebFinger authority repair - 2026-10-15

- Publish account discovery only for named local users. Cached remote actors, local-looking remote bridge URLs and unnamed internal actors no longer acquire local acct: subjects. Preserve explicit marketplace aliases.

- Qualification: 56 focused backend cases, including 12 new JSON/XML authority cases. Eight of the new cases failed on the previous runtime. Strict warning/consistency/readability gate passed across eight files; full-project gates remain separate.

Unreleased publisher transport repairs - 2026-10-15

- Cancel invalid or private destination policy refusals without recording a remote-host delivery failure. DNS failures remain retryable.

- Do not replay an RFC 9421 POST as legacy after an ambiguous transport failure. Preserve transport retry outcomes after a legacy authentication refusal; retain fallback for local signing failures and explicit negotiation responses.

- Qualification: 98 focused backend cases, including 16 transport-policy cases. Strict warning/consistency/readability gate passed across 14 files; full-project gates remain separate.

Unreleased federation and qualification repairs - 2026-10-15

- Verify bounded RFC 9421 signature candidates independently, accepting a valid later signature without borrowing another member's key, identity or header coverage. Preserve the verified request through inbox identity mapping and follower synchronization.

- Reject contradictory or malformed federation matrix result markers, empty supported/unsupported claims and invalid browser stream counters instead of recording false passes.

- Qualification: 86 focused signature tests, 13 new matrix accounting tests and 26 existing selection tests passed. Strict signature warning/consistency/readability gate passed; broader release gates remain separate.

Unreleased interoperability repairs - 2026-10-15

Feature consent documents include their issuing actor and inline FEP-7aa9 terms.
Consent responses are not cached after policy changes; invalid grant IDs return 404.
Explicit reposting-account metadata remains separate from bot classification.

Unfathomably communications consolidation - 2026-10-14

ActivityPub fetches, deliveries and Worlds provider requests share bounded
transport, redirect policy, body limits and peer cooldown handling.
Inbox and fetched-object ingestion share compatibility and duplicate dispatch.
Worlds discovery requests share account/backend cache ownership and cancellation.
Native-object resolution uses the same cache ownership.
Platform payload validation and existing authorization remain in their owners.

Communications lint cleanup - 2026-10-14
Simplified fetch and signature fallback, blind delivery scheduling,
resource projection and catalog normalization. Mobilizon and PeerTube
share bounded pagination parsing. Strict lint rules remain unchanged.
Administrator configuration safety: validation failures roll back the batch;
redact config request payloads, admin tokens and ConfigDB inspection/SQL values;
retain pending restart requirements and value-free restart failure categories;
audit actual changes without values; repair runtime drift without restarting
unchanged applications; exclude values and exception messages from diagnostics.

Publishing discovery: bounded readable labels; no sensitive-body teaser or
inferred bookmark link; preserve licence identifiers without dereferencing them.

Unreleased - PostgreSQL queue subscription lifecycle

- Report bounded SQLSTATE diagnostics for failed subscription commands without logging SQL or payloads.

- Preserve upstream cleanup, reconnect, alternate notifier choices and reverse shutdown ordering.

#### FEP-7aa9 collection ownership

- Require a fetched featured collection to identify exactly one owner matching the requester before accepting feature authorization.

#### Social node CPU and queue recovery

- Bound Nostr thread repair by durable snooze counts and queue age, including jobs created by older releases, while still repairing replies when their parents arrive.

- Apply indexed, positional Nostr tag predicates before candidate limits and reuse a relay-policy snapshot within each reconciliation and publish operation.

- Give optional media warming its own two-worker queue, expire previews delayed more than a day, and move existing pending warming jobs in bounded batches without deleting job or media records.


Unreleased - federated interop and native catalogue updates - 2026-10-23

- Resolve ML-DSA-44 actor keys only when the exact key is delegated through assertionMethod; require the exact algorithm label and encoded sizes during HTTP Message Signature verification.

- Preserve the ActivityPub object ID when building Like activities, so the matching Undo retains the canonical object reference when the web permalink differs.

- Expose Work-to-Series membership in BookWyrm reading discovery only through validated, cached SeriesBook relationships.

- Strip HTML from instance descriptions in NodeInfo and the PWA manifest while preserving the rich description returned by the instance API.

- Resize the opt-in media-preview proxy in linear RGB and convert back to sRGB before encoding; normal upload transforms remain unchanged.

- Redact secret-bearing values in Admin configuration responses, including serialized tuple keys, and retain saved credentials when blank secret fields are submitted.

- Remove obsolete legacy ID sequences without changing active ID defaults, and recreate their names on migration rollback.
- Consolidated ActivityPub fetches, deliveries, and Worlds provider requests
  around bounded transport, redirect policy, response-size limits, and peer
  cooldown handling. Inbox and fetched-object ingestion now share compatibility
  and duplicate-dispatch behavior; Worlds discovery and native-object resolution
  share cache ownership and cancellation.
- Simplified fetch and signature fallback, blind-delivery scheduling, resource
  projection, and catalog normalization. Mobilizon and PeerTube now share
  bounded pagination parsing.

### Security
- Vendor Cowboy 2.20.0 with its upstream HTTP/1 socket-backpressure fix for
  CVE-2026-115701 while awaiting a fixed Hex release, with package provenance
  and mocked transport regression coverage instead of advisory suppression.

- Rejected non-printable bytes when Cowlib serializes Link header parameters.
- Filtered the affected emSign cross-certificate by its DER SHA-256 fingerprint
  and rejected partial-chain trust for outbound TLS.
- Used filtered system trust roots for mail TLS while retaining peer and
  hostname verification without pinning TLS to version 1.2.
- Refused ActivityPub document alternates on a different HTTP origin before
  fetching them, preventing an HTML or Link header from redirecting a signed
  object lookup to an unrelated public host.

- Disabled Ecto SQL query logging by default so debug output cannot expose bound values such as stored ActivityPub private keys.
- Updated JOSE from 1.11.12 to 1.11.13, including upstream fixes for eight
  security advisories and strict 128-bit AEAD authentication-tag validation.

- Filter group-pinned pagination cursors through cached activity and object
  visibility so hidden pin IDs are not disclosed to other readers.
- Hardened HTML link, image, and embed URL validation to reject schemes hidden
  by tabs, newlines, or leading control characters before browsers interpret
  them, and fail closed on malformed UTF-8 URL values.
- Filter the affected emSign cross-certificate by exact DER fingerprint and
  reject partial-chain trust in outbound TLS while retaining hostname checks
  and the TLS public-key blocklist.
- Preserve federated Misskey MFM mentions by preventing Markdown's automatic
  email-link conversion from rewriting `@user@domain` mention text.

- Reject unsafe remote WebFinger subscribe templates before using them in
  redirects or exposing expanded interaction URLs to clients.
- Updated the bundled Certifi roots to 2.18.0, which removes distrusted emSign
  C1, C3, and G3 roots. The existing emSign certificate filter and compromised
  intermediate-key blocklist remain in place.

- Updated `plug_crypto` to 2.2.1 to address CVE-2026-105963
  (GHSA-ffw9-w85g-f2vh), which could expose secrets in error logs for
  malformed inputs.
- Removed four stale Hex advisory suppressions that no longer match current
  advisories, so future dependency audits report new findings without masking.
- Hardened the live federation audit client to require HTTPS for public targets,
  permit HTTP only for loopback test servers, and refuse redirects on
  bearer-token API requests.

- Restrict rich-media preview fetches to HTTP and HTTPS ports by default and
  validate redirect destinations before connection. Additional ports can be
  explicitly allowed with `:rich_media, :additional_allowed_ports`.

- Normalize encoded and internationalized link forms during ActivityPub
  keyword rejection and delisting checks, without changing the post content.
- Added a cross-account regression test for book shelf writes and removals,
  confirming that one reader cannot overwrite or delete another reader's
  progress for the same book URI.
- Redact password, token, and credential values from admin configuration
  responses, and preserve saved secrets when a redacted field is submitted
  blank.
- Reject OAuth app registrations requesting administrative scopes unless the
  registering account is active staff; authorization continues to recheck the
  consenting account's current role.
- Normalize legacy ActivityPub signing-key URLs by removing only one terminal
  key-endpoint suffix, preserving actor path components, query data, and the
  key fragment.
- Ignore incoming ActivityPub hashtag metadata when its name exceeds 2,048
  bytes before or after lowercase normalization, protecting indexed hashtag
  storage without rejecting the containing post.

- Added regression coverage proving future scheduled drafts do not enter
  published ActivityPub storage before their scheduled worker runs.
- Apply a restrictive sandbox CSP to uploaded media both through the backend
  and the optional direct-Nginx serving example, preventing active media
  documents from loading scripts or external resources.
- Sanitize remote account bio HTML with the configured scrubber before it is persisted, while validating length against the original input.

- Bound incoming ActivityPub quote and FEP-7aa9 feature-consent requests on personal inboxes to the local actor they target, while preserving shared-inbox handling.
- Added regression coverage confirming that a fetched actor document cannot delegate signing keys when its `id` differs from the requested actor URI.
- Hardened HTTP-signature key resolution so a fetched user row must retain the exact requested ActivityPub actor ID before its key can authenticate a request.

- Added a PostgreSQL-backed, per-caller-IP rate limit to remote-follow
  discovery so unauthenticated requests cannot repeatedly trigger outbound
  WebFinger and object fetches across both application nodes.
- Require both Ubuntu 22.04 Docker stages to install at least
  `ca-certificates` `20260816ubuntu0.22.04.1`, and fail the build if the
  package source cannot provide the eMudhra-remediated trust store.

- Reject outbound TLS certificate chains containing any of the eight eMudhra
  compromised public keys, while preserving hostname checks and custom CA
  configuration across Gun, Hackney, and Finch transports.

- Limited inbound Mastodon streaming frames to 1 MiB before JSON handling to
  reduce per-connection memory exposure from oversized client frames.

- Marked stored signing keys and password hashes as redacted in user inspection output to reduce accidental secret disclosure in debug logs.

- Added an explicit cross-origin regression proving group-announced Updates use canonical author-origin content rather than forged inline body data.

- Updated the stock Owncast federation lane to 0.3.0, describing accepted Create replies/mentions as operator/plugin events rather than timeline posts, and recording quote-consent and third-party Offer/Leave directory round trips as not yet tested.
- Applied public-address validation to federated Forge, Manyfold, native-platform, and catalog discovery requests while preserving trusted operator-configured local HTTP integrations.

- Prevented OAuth authorization and token issuance from granting administrative
  scopes to non-staff or inactive accounts.
- Added a PeerTube-shaped regression case proving a remote actor cannot Update
  another server's stored Video object.
- Added regression coverage ensuring an MFA-enabled password grant returns an
  MFA challenge without an access token before the second factor is verified.
- Canonicalized IDN host forms and path-suffixed custom handles in domain-block
  matching so Unicode and punycode aliases cannot evade account blocks.
- Rejected remote group and feed handles whose host component contains a path,
  query, fragment, or extra authority marker before constructing a WebFinger
  request.

- Bound asynchronous quote-authorization acceptance to the exact stamp URI
  still referenced by the quote while the quote row is locked, preventing a
  stale verification result from accepting a superseded grant.
- Added regression coverage for PeerTube video Updates so uploader authority is accepted only when the canonical remote video confirms it, and cannot be introduced by a forged Update.
- Restricted `Pleroma.User` inspection to safe identity fields so ordinary logs
  and test failures cannot print password material, private keys, tokens, email
  addresses, or private settings.
- Bound FEP-7aa9 FeatureRequest approvals to a fetched requester-owned collection
  with a matching canonical ID; unavailable collections remain unanswered.
  QuoteRequest validation now also requires the fetched quote object's canonical
  ID to match the requested instrument.

- Raised the Decimal dependency floor and lock to 3.2.0 to avoid CVE-2026-97853, and added bounded rounding-security regressions. Qualification and rollout are tracked separately.
- Extended native mail-link JWT key-material checks to reject BOM-prefixed
  PEM documents, SSH certificates, DSA and security-key public-key prefixes
  when mistakenly configured as HMAC secrets. Preserve binary symmetric
  secrets and supported RSA, elliptic-curve and EdDSA configurations.
- Refused public boost fanout and queued inbox delivery after the underlying
  status becomes private, preventing a self-boost from embedding a later
  followers-only edit while retaining group moderation Announce wrappers.
- Rejected unsigned diaspora hCard claims that change an existing handle/GUID
  identity pair instead of silently adopting another account's mapping.
- Refused Nostr mirror claims that collide with unrelated local actor URLs,
  requiring ownership of the newly inserted user row before linking a key.
- Rejected configured media migration roots that alias the filesystem root,
  preventing a symlink or bind alias from turning a media transfer into a
  whole-system scan while retaining ordinary operator-owned media symlinks.
- Unified Update validation and persistence for specialized actor profiles and
  actor type arrays, requiring exact actor identity again at the mutation
  boundary while retaining ordinary project and library content edits.
- Rejected credential-bearing and malformed ActivityPub identifiers before
  object validation, including empty credentials, invalid UTF-8, control
  characters, malformed ports and unusable authorities, without rewriting
  valid Unicode paths, IPv6 URLs, encoded octets or canonical IDs.
- Bound legacy and RFC 9421 HTTP signature verification to the exact declared
  key ID and actor/controller, including named keys retained after rotation.
- Updated the source-install Erlang runtime to OTP 29.1.1, including fixes for
  ASN.1 object-identifier resource exhaustion and TLS 1.3 client validation.

- Kept inherited private, local-only and unlisted reply audiences from being
  broadened by group-feed preferences when a client omits explicit visibility.
  Added persisted-parent regressions for atom- and string-keyed requests while
  preserving public timeline opt-in for new group posts.

- Separated local ActivityPub Update ownership from legacy read access,
  required current active local authors, and rejected generic edits that
  transfer authorship or change group, library, native family/kind, or object
  type outside ordinary Note/Question poll transitions.
- Hardened native object editing so both the stored object author and its
  Create envelope must resolve to the same persisted owner before an edit is
  built; confirmed actor aliases retain access without granting it to strangers.
- Recheck both stored publication authors after account deactivation before
  cached timeline, thread, Worlds and WebSocket rendering, while retaining
  owner/moderation inspection and allowing Delete/Undo cleanup activities.
- Check cached status and boost audiences again before shared HTTP/WebSocket
  rendering and preview work, including contradictory public envelopes around
  private objects. Keep moderation inspection on an explicit separate path.
- Fixed OAuth authorization with a false force-login flag so it still checks
  the current token's application before reusing authorization, preventing a
  different client or a revoked token from taking the existing-token shortcut.
- Enforced algorithm/key-family compatibility for native signed mail links at
  both signing and verification boundaries, including rejecting public PEM,
  certificate, or SSH key material mistakenly configured as an HMAC secret.
  Valid symmetric, RSA, elliptic-curve, and EdDSA configurations remain supported.
- Validated stored AT Protocol DPoP keys as complete, canonical P-256 signing
  key pairs before sending OAuth requests, rejecting malformed coordinates,
  mismatched public/private material, and conflicting key-purpose declarations.
  DPoP proof headers now contain only the public curve and coordinates.
- Kept external OAuth provider errors opaque in callback browser flashes and
  logs, preventing credential-bearing provider messages from being displayed
  while preserving registered redirect validation.
- Hardened public actor-key import against contradictory owner/controller IDs,
  private or ambiguous encodings, and JWK purposes or algorithms incompatible
  with Ed25519 verification, while retaining legacy and fully specified labels.
- Added secret-free webhook failure diagnostics and a detached-task failure
  boundary so unsuccessful deliveries remain visible without dumping signed
  requests, report/account payloads, or secret-bearing transport errors.

- Rejected RFC 9421 inbox requests with a body digest mismatch before optimistic
  verification, and preserved parser-produced digest proof in deferred jobs.
  Historical retries also recheck the server-computed digest so retry handling
  cannot discard the original body validation result.

- Prevented public-only outbound requests from borrowing cached connections
  opened under a trusted/private destination policy. Pool identities now keep
  those validation policies separate while preserving unset/false cache reuse.
- Preserved deleted-object audiences internally and applied ordinary visibility
  checks before ActivityPub `410 Gone` responses, including HEAD requests.
  Unauthorized readers receive 404; wire Tombstones omit recipient metadata
  and post enrichment. Legacy deletions with unknown audiences fail closed.
- Revalidated authenticated account status, password hashes and staff roles
  against PostgreSQL instead of trusting potentially stale peer-node caches.
  OAuth now resolves its account alongside the token query; password and
  common account checks reject deleted or disabled accounts and stale grants.
  Added stale-cache, password-change, approval and role regression coverage.

- Rejected blank and non-string answers in the native captcha callback while
  retaining token binding, expiry and authorization in the captcha wrapper.
- Kept authenticated and parameter-identity rate limits enforced when forwarded
  client IP resolution fails, instead of bypassing buckets that do not use an IP.
- Updated the paired frontend's DOMPurify, fast-uri, brace-expansion and Undici
  dependency lines to patched compatible releases with a clean recursive audit.
- Kept outbound address-validation and redirect middleware enabled for Hackney
  and other configured HTTP adapters in production, closing a test-only policy
  gap while preserving intentional private-peer and trusted-pool configuration.
- Enforced identity-proof creation and expiry bounds and filtered expired
  cached statements from account, actor, and identity-proof API responses
  without rewriting their signed contents or using them to authorize migration.
- Fixed HTTP signer identity binding for acct key IDs so changing WebFinger
  responses cannot authenticate a request as a different user after its
  signature has been verified.
- Reject browser-executable, local-file, malformed, and credential-bearing OAuth callback URIs during app registration and authorization, including legacy stored-app shortcuts and error redirects, while retaining native-app custom schemes and loopback callbacks.

- Kept RSS feed fetch failures from changing host-wide ActivityPub delivery
  reachability; the feed ingest worker still logs the URL-specific error.

- Reject control characters and malformed separators in verified remote actor
  aliases instead of silently normalizing them into a different WebFinger handle.

- Reauthenticated foreign-authored custom process activities inside group
  Announces by fetching their canonical actor-origin version before storage,
  preventing a relay from substituting forged ForgeFed or Ibis activity data.

- Returned 404 rather than the frontend shell for unknown `/.well-known`
  discovery endpoints, so unsupported protocols are not advertised as HTML
  success to federation clients.
- Prevented delayed remote quote-authorization fetch jobs from reviving grants
  after a quote was revoked by checking the current ledger state under lock.
- Kept ActivityPub inbox JSON requests bounded to 16 MB even when the instance
  allows larger media uploads, limiting oversized inbound federation bodies.

- Bounded remote favicon HTML before buffering and parsing it so oversized
  peer home pages cannot amplify instance metadata refreshes.

- Revoked OAuth authorizations and access/refresh tokens when deactivating an
  account so previously authorized clients cannot keep acting on it.
- Retried temporarily unavailable signing-actor lookups in the incoming
  ActivityPub signature worker without retrying malformed keys or denied actors.
- Applied the public-address policy to implicit federation and media HTTP
  requests, native catalogue discovery, and ATProto blob fetches so user-fed
  URLs cannot redirect backend requests into private networks.

- Required reciprocal key references from actor documents before accepting
  same-origin separate shared-key signatures, so a key document's claimed
  owner alone cannot authenticate as that actor.
- Rejected private targets embedded in IPv4-translated IPv6 addresses and all
  deprecated IPv4-compatible IPv6 destinations during outbound URL checks,
  including bracketed literal URLs in test-mode policy coverage.
- Checked both an ActivityPub envelope and its preloaded object for authenticated
  visibility, preventing a public wrapper from exposing a restricted post through
  a direct lookup or other caller that relies on the shared visibility helper.
- Applied the normal status visibility check after Bluesky URL resolution in
  the Worlds native resolver, so a hydrated but hidden post is not returned
  through the direct lookup path.
- Bounded the encoded legacy LD-signature marker before base64 decoding an
  inbox-forwarded activity, avoiding attacker-sized allocations even though
  canonical-origin fetch, not the embedded proof, authorizes processing.

- Stopped the legacy MFA recovery-code GET endpoint from minting or rotating
  codes before TOTP confirmation; initial codes remain available in the
  verified confirmation response, and later replacement requires POST with
  the current factor.

- Returned client errors for rejected non-image profile artwork uploads instead
  of letting the raw upload reach user persistence and cause a server error.
- Kept a malformed remote collection response from marking every actor and
  inbox on its host unreachable during source preview.
- Limited ActivityPub validation, rejection, and media-upload debug logging so
  private post bodies and rejected wire payloads are not copied into journals.
- Restricted extracted external links from ActivityPub HTML to HTTP(S) web URLs,
  skipping unsafe schemes without hiding a later valid link, and added
  post/profile scrubber regression coverage for script URL schemes.

- Reject malformed or credential-bearing HTTP Signature key IDs before actor
  discovery, while retaining GoToSocial path-based `/main-key` compatibility.
- Deny inactive administrators and moderators in staff privilege plugs even
  when a request arrives with a user already assigned, closing a second
  authorization path beyond the OAuth token active-account check.

- Required appropriate read or write OAuth scopes across ActivityPub client
  collections, item reads, outbox writes, and media uploads, while preserving
  public reads for scope-limited tokens and marking authenticated responses
  non-cacheable.
- Removed nested ActivityPub `bto`/`bcc` fields from object, activity,
  collection, and outbound wire responses after recipient selection; blind
  recipients now use personal inboxes instead of being exposed in host-level
  `cc` expansion.
- Bound FEP-8fcf follower synchronization fetches to the signing actor's
  origin and the public network, including redirects, and cap response bodies
  before loading them into memory.
- Kept stale, deleted, or non-public pinned objects out of the public
  ActivityPub featured collection, even if a pin record remains cached.
- Made public OAuth app registration issue fresh credentials rather than
  returning an existing app secret when a caller supplies the same client name.
- Protected separate ActivityPub shared-key document fetches against private
  redirect destinations, and capped the response before reading it into memory.
- Applied the outbound public-address policy to both remote NodeInfo lookup
  requests, including redirects, so an instance cannot advertise a private or
  non-HTTP metadata endpoint for the server to fetch.
- Detected valid image media labeled `binary/octet-stream` by remote hosts in
  the media proxy's bounded MIME-sniffing path, matching its existing
  `application/octet-stream` handling.
- Preserved uploaded attachment descriptions when a post supplies malformed or
  partial `descriptions` metadata, avoiding an exception or accidental alt-text
  loss while keeping the requested media order.
- Accepted XRD WebFinger answers mislabeled as JSON by caches that ignore
  `Vary: Accept`, while rejecting non-object JRD and malformed link entries.
- Fixed video preview generation for remote attachments without poster images
  by draining FFmpeg output while it runs instead of risking a FIFO deadlock.
- Persisted bounded, expiring same-host aliases for validated Worlds object URLs so a human link that resolves to a different canonical ActivityPub ID remains locally resolvable without repeated remote fetches.
- Paginated ActivityPub follower and following collections in SQL with a stable order and aggregate counts, avoiding whole-relationship loads for each ten-item page.
- Hardened ActivityPub collection pagination so unknown outbox query parameters are ignored and malformed follower/following page values return client errors instead of raising.

## [3.8.0] - 2026-09-21
### Added
- Added a documented three-member replicated-media topology for HA installs:
  each BE serves a complete local NVMe copy, the BE nodes synchronize directly
  over fixed private Syncthing links, and an isolated NAS-backed archive member
  retains versioned recovery copies without putting NFS in the web request path.
- Qualified the two-node HA design with destructive CT, PostgreSQL, Pleroma,
  AT Protocol PDS, Caddy, and Keepalived drills; documented fast rewind,
  extension parity, role-safe aliases, coherent PDS standby snapshots, and
  measured process-recovery requirements.
- Added two-node deployment readiness foundations: independent `/healthz` and
  write-authority-aware `/readyz` probes, host-local drain controls, static
  BEAM peer reconnection, cross-node WebSocket fanout, and explicit redundant
  media topology validation for active-active application nodes.
- Added a complete high-availability operations guide covering PostgreSQL
  single-writer fencing and promotion, Caddy load sharing, shared secrets,
  media choices, rolling upgrades, failure drills, monitoring, and backups.
- Added Mastodon-inspired local lifecycle reconciliation for expired OAuth
  credentials, abandoned unconfirmed registrations, and account backups whose
  delayed deletion work was lost, using bounded indexed batches that preserve
  approval-pending accounts and active user data.
- Added Lemmy-inspired derived-state reconciliation to the daily local janitor,
  rotating through local accounts to repair post and follow counters and
  correcting only local-object reply counts proven inconsistent with stored
  replies, without contacting peers or deleting remote interactions.
- Expanded Smithereen compatibility from a captured Photo fixture to native
  actor collections, privacy capabilities, albums, photos, board topics, and
  safe board creation/rename transaction classification.
- Added stock Smithereen compatibility coverage for native photo albums and
  photos, including media normalization, album metadata, interactions, and
  deletion behavior without flattening the original Smithereen vocabulary.
- Added stock ActivityRelay coverage for public relay fanout, duplicate
  suppression, public Update/Delete forwarding, private-post exclusion, and
  Undo-based unsubscribe cleanup.

### Fixed
- Fixed HA promotion prerequisites and recovery gaps found by live drills:
  promotable PostgreSQL nodes now require matching extension packages and
  rewind support, crash-only service supervision covers database and proxy
  processes, PDS restart forcibly removes stale Docker containers, PDS standby
  restore uses writable local staging, recurring snapshots are role-guarded and
  checksum-verified, and writer movement no longer aliases one physical
  application node as the other.
- Added bounded Caddy retries for social application routes so backend removal
  and a supervised primary-database restart do not leak transient 502 or 503
  responses while another backend or the writer is recovering.
- Decoupled one-time OAuth authorization-code lifetime from long-lived access
  tokens and deduplicated reconciled backup deletion jobs, closing stale grant
  and lost-scheduler retention gaps without adding destructive media cleanup.
- Completed Smithereen board interoperability by linking the Group-owned
  authoritative BoardTopic back to its local opening Note, carrying that topic
  through nested replies, delivering reply and topic deletes to the controlling
  Group, and emitting Smithereen's dedicated TopicRenameRequest for edits.
- Made native Smithereen PhotoAlbum entries editable without changing their
  ActivityPub identity, audience, target actor, or media attachments.
- Classified and worked around stock Smithereen 1.0.3's stale BoardTopic cache
  during its compatibility lane, proving first-comment topic deletion after
  peer cache recovery while keeping the immediate-delete limitation explicit.
- Forwarded public Update and Delete activities verbatim to followed
  ActivityRelay peers, preventing relay-only subscribers from retaining stale
  edits or deleted posts while keeping private traffic and interaction verbs
  outside relay amplification.
- Serialized relay publication per source activity so overlapping publisher
  jobs cannot fan duplicate Announce activities out to subscribed relays.
- Updated Mint to 1.10.1 to close three HTTP chunk/status parsing denial-of-service
  and response-smuggling advisories, together with compatible Tesla, QUIC, and
  test dependency patch releases.
- Broke direct ConfigDB and API schema compile cycles by extracting shared
  conversion and poll-schema helpers, and removed ConfigDB regex evaluation
  through `Code.eval_string/1` in favor of bounded `Regex.compile/2` parsing.
- Made RichMedia backfill cache and stream providers resolve at runtime instead
  of adding compile-time dependencies across the application graph.
- Bounded imported RSS and Atom status bodies and editable source text to safe
  excerpts with canonical article links, preventing full-feed payloads from
  consuming an entire timeline viewport or being stored twice per item while
  allowing scheduled refreshes to repair existing entries in place.
- Bounded media-preview conversion by input size, output size, concurrency,
  helper runtime, and ImageMagick resources, falling back to full proxied media
  during bursts instead of allowing parallel thumbnails to exhaust the host.
- Changed systemd shutdown semantics so BEAM can close supervised FastHtml,
  Majic, and media helper ports before systemd removes leftover child processes.
- Stopped valid signed Nostr profile events with empty metadata content from
  producing repeated projection warnings during bounded profile backfill.
- Bounded cached RSS source previews to the small item window clients request
  instead of counting and rendering deep feed history, recorded failed RSS
  fetches in instance health, and exposed the last successful source refresh.
- Added regression coverage for multi-key ActivityPub actors so signature
  validation continues through the current key set when the valid key is not
  first, protecting key rotation and actors that deliberately publish more
  than one verification key.
- Hardened WebFinger fallback discovery so a claimed domain cannot smuggle a
  path, query, fragment, or userinfo into the remote request authority.
- Bounded public RSS and Atom feed requests to 100 items and gave feed
  generation a dedicated rate limit, preventing oversized public queries from
  competing with interactive API traffic.
- Corrected RSS channel links so account and tag feeds point at their human
  pages, added an explicit tag-feed self link, and omitted enclosure lengths
  when remote media does not advertise a usable size.
- Made AT Protocol media publication preserve successfully uploaded images
  when a sibling upload fails, while retaining failed media as links and still
  retrying when every selected upload fails.
- Added conditional FEP-22cd translation metadata context emission without
  resolving or trusting embedded translator identifiers.
- Added translated poll options to Mastodon-compatible status translation
  responses while falling back to the original option if an individual
  provider request fails.
- Made the test database pool size configurable through `TEST_DB_POOL_SIZE`
  so release qualification can run safely beside a capacity-tuned production
  database.
- Removed feed-provided duplicate leading titles from imported RSS and Atom
  article bodies, while preserving the canonical article heading and any
  first paragraph that only happens to begin with the title, and invalidated
  rendered status and source-preview cache generations when scheduled feed
  refreshes correct an article.
- Prevented remote ActivityPub actors and actors without valid private keys
  from entering outbound signing paths, and marked accepted remote Deletes as
  non-federating even if later pipeline metadata is reconstructed incorrectly.
- Increased failed Nostr relay reconnect backoff to fifteen minutes so a dead
  optional relay cannot produce continuous connection churn.
- Accepted tightly scoped ActivityPub redirects between an apex host and its
  `www` alias while continuing to reject arbitrary cross-origin responses.
- Changed the systemd service template to stop the complete control group so
  media helper processes cannot survive a service failure or restart.
- Separated followed RSS subscriptions from the broader federated-source
  catalog with server-side RSS list and timeline filters, so clients can show
  a real RSS lane without mixing in bots, microblogs, libraries, and channels.
- Preserved RSS and Atom feed artwork and lead images from feed metadata,
  Media RSS, enclosures, and HTML content; existing synthetic feed actors and
  items now refresh in place without duplicate posts or notifications, and
  feed previews report the actual imported-item total through an actor-indexed
  count instead of the page size or a slow object-table join.
- Made RSS feed previews read only. Opening a feed no longer fetches and
  materializes remote items as public activities; imports remain paced through
  the follow-triggered and scheduled RSS worker.
- Made database-heavy janitors yield to external pg_repack sessions and leftover
  repack triggers, including conservative handling of failed maintenance checks.
  Added regression coverage and a safe, targeted database-repacking runbook.
- Removed the live blanket weekly repack schedule and abandoned activities
  repack bookkeeping after tracing database stalls and duplicate maintenance
  writes to that failed job; application posts and retention rules are unchanged.
- Fixed snac-style featured collections containing Create envelopes by pinning
  and fetching the enclosed post URI rather than the non-dereferenceable activity
  URI, without trusting embedded content or weakening origin checks.
- Made retained-object timestamp bookkeeping in both remote cleanup workers
  skip rows locked by active writers, so one busy object cannot stall a whole
  janitor batch. Added a cross-connection database-lock regression test.
- Fixed outbound Update delivery bookkeeping scanning all local Create
  activities by using the existing normalized object-reference index, avoiding
  long database scans for profile updates with no matching Create.
- Fixed actor discovery when a requester's signing key is unavailable by using
  the existing unsigned actor-access policy, retaining essential-mode redaction
  and strict-mode, inbox, collection, and object signature requirements.
- Fixed remote profile refreshes being cancelled immediately during DNS,
  routing, and connection timeout failures; they now use the existing bounded
  three-attempt retry budget without relaxing TLS or private-address checks.

- Acknowledged authorized quote-permission revocations for unseen or pruned
  quoting posts without fetching them or retrying indefinitely, while retaining
  author and target checks for known quotes.
- Fixed media proxy 204 and 304 responses so bodyless statuses never emit error
  bodies, enter streaming, or reject cached-representation length metadata.
- Moved media proxy warming out of federation database transactions into
  deduplicated, time- and size-bounded background jobs, preventing slow media
  downloads from aborting otherwise valid incoming activities.

- Resolve migrated ActivityPub permalinks through an independently checked
  canonical object when the final redirect origin owns that object and its
  document advertises the old URL. Keep cross-origin forgery checks and bound
  canonical redirects rather than discarding valid WordPress boosts.
- Retry one empty GET or HEAD when an HTTP/2 peer gracefully retires a connection
  before returning a response, preserving request safety options and never
  replaying writes, protocol failures, or partially delivered bodies.
- Preserve Nostr relay reconnect backoff across short-lived successful
  handshakes, resetting it only after a stable connection instead of repeatedly
  reconnecting to a flapping relay at the minimum interval.

## [3.7.0] - 2026-09-10
### Fixed
- Kept private replies addressed only to their selected permitted recipients,
  without restoring parent groups, other participants, or follower collections.
  ActivityPub normalization cannot infer a non-public group audience solely
  from a parent reference or a link in message content.
- Bound embedded group activities to their claimed actor origin and require
  canonical refetches to retain that actor, rejecting forged forwarded actor
  claims without disabling authorized group moderation of remote objects.
- Returned a normal not-linked result when a Bluesky account is disconnected
  during an expired-session retry, without refreshing the removed credentials.
- Revoked OAuth access tokens, refresh tokens, authorization codes, and their
  streaming sessions immediately on account deletion instead of waiting for
  slow account cleanup.
- Kept API validation logs useful without recording rejected request values,
  passwords, tokens, or arbitrary map keys; HTTP validation errors are unchanged.
- Corrected regression fixtures for group actor origins, rate-limit cache
  isolation, optional Nostr backfill configuration, publisher deadlines, and
  normalized terminal receiver errors.
- Materialized the followed-account exception set once in notification
  domain-block queries, retaining followed-account exceptions and host matching.
- Accepted compacted single-option ActivityPub polls and single Link objects
  in attachment URLs without weakening option or media URL validation.
- Supported Nostr live-only subscriptions with limit zero and deterministic
  event-ID ordering when history timestamps tie.
- Required active accounts in the independent admin-role plug as defense in
  depth alongside the existing OAuth inactive-account check.
- Added configurable ZIP preflight budgets for entry count, per-file expanded
  size, and total expanded size before frontend or emoji archive extraction.
- Serialized Bluesky mirror identity creation by DID so concurrent followed-feed
  and ancestry imports reuse the winning account instead of raising duplicate
  actor errors. Conflicting unrelated local accounts remain protected.
- Repaired Bluesky replies whose parents were never imported by followed-feed
  refreshes. Bounded background ancestry fetches now restore existing reply
  links without reposting statuses, crawling descendants, or deleting replies
  when a parent is unavailable, with a daily cooldown for missing ancestry.
- Added bounded, signed diaspora* history loading after following a person and
  when opening a followed profile, without crawling pods or importing unsigned
  stream JSON. Public reshares fetch and verify missing originals.
- Fixed diaspora* post fetch compatibility, hCard link preference, native GUID
  collision checks and concurrent projection, contact/delete result handling,
  and retryable receive failures without relaxing private audience boundaries.
- Accepted ordinary remote reply chains beyond the former 64-ancestor limit
  while retaining a bounded traversal, ancestor locks, and cycle protection.
  Validation now distinguishes actual locks from malformed or over-budget
  ancestry instead of reporting every rejection as a locked discussion.
- Accepted Hubzilla-style public conversation Add(Collection, Create) delivery
  through the existing verified group-Announce pipeline, checking container
  ownership and fetching cross-origin activities from their original server.
- Retried one closed HTTP/2 stream for empty GET/HEAD requests before returning
  a response, without replaying writes, retrying HTTP status failures, or
  interrupting unrelated pooled streams.
- Identified stock Bluesky PDS email-policy rejections in automatic provisioning
  diagnostics without logging email addresses, credentials, or response bodies.
- Kept My listings discovery owner-first so PostgreSQL uses the sparse
  marketplace index instead of inspecting every post on an active account,
  without changing listing ownership, visibility, or pagination checks.
- Add a concurrent owner/listing index for private and public marketplace ads
  so "My listings" does not inspect every unrelated post by the account before
  returning a page. Keep the existing ownership and visibility checks intact.
- Buffer small proxied images before committing the HTTP response so upstream
  body timeouts and truncated images can use the existing uncached placeholder
  instead of causing browser protocol errors. Preserve bounded large-media
  streaming, range responses, failure diagnostics, and request limits.

- Included native marketplace ads in received listing discovery and added
  an authenticated owner-only inventory, retaining private and closed own
  listings without exposing them publicly. Listing pages now deduplicate
  Create envelopes and advance past expired or malformed candidates.
- Added a short shared HTTP-429 cooldown for object prefetches, collection reads,
  and ingestion requests with different thread options, preventing repeated
  requests from bypassing the existing object-fetch failure cache. Successful
  content, permission checks, and normal worker retry behavior are unchanged.
- Aligned frontend link-authoring labels with the native-object API's actual
  publishing behavior so creating a federated link post is not described as
  saving a private bookmark. Backend audiences and publishing behavior are
  unchanged.
- Added project-only ForgeFed discovery for public local software projects and
  known remote projects, repositories, and trackers. Filtering and object
  deduplication happen before pagination so busy commit streams cannot hide
  projects or exhaust directory pages.
- Paired Worlds frontend delivery with bounded module preloading and corrected
  chunk-load error propagation; application errors remain visible rather than
  being turned into successful undefined imports.
- Fixed untitled BookWyrm-compatible Article and Note reading records disappearing
  after pagination. Reading discovery now uses semantic fallback titles,
  deduplicates Create envelopes before paging, and requires the current object
  audience as well as its Create envelope to remain public.
- Integrated the existing project-scoped discovery and culture category APIs
  with direct frontend issue-board navigation and visible category selection;
  frontend discovery caches no longer reuse viewer-specific results across
  accounts or servers. No backend permissions or API contracts were relaxed.
- Aligned frontend read-only sessions with the existing marker and notification
  write-scope requirements. Forbidden writes remain rejected by the backend;
  browser audits no longer advertise unsupported token permissions.
- Added bounded project/tracker-specific ticket discovery with scope metadata,
  distinct ticket pagination, and current-object audience checks. Archived and
  moved projects no longer advertise issue filing as available.
- Integrated frontend Worlds refinements for account-isolated private libraries,
  draft-preserving saved state, immediate local publication browsing, cultural
  tracking, and project issue boards. No migration or social backfill is required.

### Frontend integration
- Aligned status-backed Worlds with the existing native presentation API so
  specialized controls remain available inside ordinary federated posts.
- Updated the companion frontend's chess submission safeguards, route-label
  safety and track previews, model preview workflow, and account-scoped caches.
  These repairs use existing backend endpoints and require no migration.

- Added shared coordination-response term validation for rendering and publishing.
  Quantified requests require an explicit positive partial or full amount, retain
  their source unit, and deliver only to the organizer. Closed, malformed,
  unresolved, or multi-term exchanges remain private-discussion workflows rather
  than silently committing the responder to the first or entire request.
- Accepted explicit direct visibility for coordination commitments while retaining
  older private-visibility callers and the normal native-object visibility limits.
### Frontend integration
- Align audio editing with the existing status-source and native-object update
  APIs, preserving stored media and federation audiences during metadata edits.
- Align event creation and editing with the current APIs through fresh draft
  schedules, date validation, lossless description loading, and draft cleanup.
  These workflow fixes are implemented in Unfathomably FE; no backend migration
  or API change is required.


### Fixed
- Retried HTML-only object and collection responses once with a single
  ActivityPub Accept type for peers with narrow content negotiation, preserving
  signed redirects, SSRF protection, and object identity/origin containment.
- Kept the remote representation size in Cowboy HEAD responses instead of
  replacing it with the zero-byte metadata response body length.
- Preserved the original HEAD method through the endpoint for remote media
  metadata, and updated nginx guidance to forward Range/If-Range explicitly
  and keep HEAD cache entries separate from GET responses.
- Rejected book page-progress values outside the database integer range before
  writing shelf state, returning validation errors instead of encoding failures.
- Fixed progressive playback of large remote media by bounding byte-range
  requests to the configured response limit, allowing HEAD metadata for larger
  files, and preventing a failed full download or seek from poisoning other
  ranges. Size and HTTP rejection caches now use the configured cooldown
  instead of remaining permanent by default.
- Fixed group janitor starvation caused by checking a competing job's state
  after acquiring the cleanup lock, and let PostgreSQL cancel slow orphan
  cleanup queries before the connection checkout expires.
- Preserved quote-verification recovery cooldowns after terminal job pruning,
  without weakening quote authorization or delaying signed object updates.
- Included reply and quote counter targets in ordered mutation locks to avoid
  parent-deletion deadlocks during concurrent federation.
- Accepted bounded descriptive custom emoji names from Misskey while retaining
  Unicode, matching-tag, character-count, and byte-count validation.
- Paced rejected automatic Bluesky registrations with durable daily retries
  and prevented pending registrations from monopolizing scheduler batches.
- Kept bounded Nostr rejection evidence visible even when Logger metadata
  filters omit event context. Documented the September 5-8 log audit.
- Enabled managed Bluesky identities by default for confirmed active local
  users when a local PDS is configured, using bounded background provisioning
  that excludes synthetic, invisible, inactive, and unconfirmed accounts and
  preserves existing externally linked identities.
- Bounded periodic Nostr profile hydration attempts, avoided duplicate stored
  metadata projection passes when relays return no new metadata, and added
  privacy-safe event shape diagnostics for terminal projection failures.
- Treated secondary remote fetches that lose a concurrent Create race as
  successful when the exact requested object is already present locally.
- Reduced orphan-activity janitor page and transaction sizes so maintenance on
  large databases remains subordinate to live inbox and API traffic.
- Closed truncated HTTP/1 media-proxy streams with a normal shutdown reason so
  an upstream chunk timeout no longer produces an abnormal Ranch process error.
- Moved Nostr subscription filter queries out of WebSocket callbacks into
  coalesced supervised refresh tasks, and stopped replacing unchanged
  subscription sets so relay reconnects cannot kill database-owning socket
  processes or churn identical subscriptions.
- Hardened source promotion so incomplete deployment artifacts missing required
  runtime assets are rejected before rsync can remove the live copies, and
  restored the default static-page stylesheet on source deployments.

### Added
- Added FEP-c0e0 `emojiReactions` discovery for local Note, Question, and
  Article objects, with visibility-aware and bounded ActivityPub collection
  pages that expose existing local reactions as interoperable EmojiReact
  activities.
- Added a durable 52-project federation-matrix delta audit covering all 2,969
  upstream commits since the previous review boundary.

### Changed
- Enabled Oban's current weekly reindexer service so high-churn job indexes
  release accumulated bloat without requiring manual database maintenance.

### Fixed
- Reworked Delete federation recipient discovery into indexed direct-action and
  object-reference queries, preventing Nostr-origin Deletes from timing out
  while searching large activity and object tables for remote interactors.
- Preserved invalid, private, and unresolvable destination distinctions through
  outbound HTTP validation and made all federation worker paths cancel those
  deterministic failures instead of retrying dead DNS names.
- Unwrapped standard Lemmy-compatible image-proxy URLs before applying the
  local signed media proxy, while retaining HTTPS-only targets and the normal
  public-address check, so healthy original images are not hidden behind a
  failing peer proxy.
- Added bounded event, relay, kind, author, and tag-shape context to malformed
  signed Nostr profile-backfill diagnostics without logging event content.
- Reworked remote-post and group-discussion retention checks to use the
  trigger-maintained local-reference catalogue and addressed actor IDs instead
  of repeatedly scanning the full activity and user tables, kept catalogue
  joins on their typed primary keys, and stopped failed group-cleanup queries
  from scheduling one-minute retry loops.
- Classified HTTP 421 and private-network federation deliveries as terminal,
  cached deterministic object-containment failures for a bounded cooldown,
  and gave full outgoing fanout jobs a separate five-minute execution budget.
- Made Web Push subscription replacement a single conflict-safe upsert so
  simultaneous client registration cannot race through delete and insert.
- Rendered malformed request bodies as normal HTTP 400 client errors and kept
  common framework diagnostic probes out of the frontend fallback shell.
- Made Nostr mirror identity creation conflict-safe and projected only the
  newest stored winner for each replaceable profile or relay-list event.
- Registered the connection-pool telemetry logger with a module-qualified
  callback, removing telemetry's startup performance warning.
- Kept external Nostr relay sessions alive with protocol pings, added bounded
  jittered reconnect backoff, retained process identity across initial
  handshake failures, and surfaced sanitized disconnect reasons so overlapping
  supervisor retries, idle-timeout, process replacement, and peer-policy churn no longer stay
  invisible.
- Rejected malformed unsigned relayed Create envelopes before object lookup,
  preventing missing, non-object, and private-network object references from
  turning a compatibility fallback into a controller error or outbound probe.

### Security
- Restricted new Web Push subscriptions to resolvable public HTTPS endpoints
  and enforced the public-address policy again during delivery and redirects,
  closing a user-controlled SSRF path while retaining diverse standards-based
  push providers.
- Confirmed all Hex dependencies are current and unretired, retained explicit
  vendored Gun and Cowlib security regression coverage, and reviewed path and
  pinned Git dependencies outside the ordinary package advisory inventory.

## [3.6.0] - 2026-08-29

- Completed a 113-route authenticated Chromium release audit with every page
  held open for at least ten minutes, authenticated WebSocket verification,
  real media loading, and correlated Pleroma, PostgreSQL, and Oban monitoring.
- Routed remote book-library cover images through signed same-origin media
  proxy URLs, preserving the strict image CSP while allowing Open Library and
  other catalogue artwork to render on profile Worlds pages.
- Fixed nginx media-cache examples that could abort valid remote images and
  videos with `invalid range in slice response`. Byte-range requests now pass
  directly to the backend and bypass the whole-object cache, avoiding HTTP/2
  protocol errors and partial-response cache poisoning.
- Collapsed concurrent synchronous remote-object misses through a short Cachex
  single-flight window and briefly cached transient and remote 5xx failures,
  preventing one unavailable object from multiplying fetches and warning noise.
- Bounded accumulated OAuth credentials by teaching the recurring application
  janitor to retain only the newest configurable active sessions per user,
  closing streams and deleting older credentials above the default limit of
  100.
- Kept cached public posts available through the static frontend when their
  remote author is temporarily unavailable or no longer resolvable, using the
  existing safe placeholder identity instead of returning a false 404.
- Made WebFinger HTTP fixtures independent of unrelated test-file ordering and
  operating-system test partitioning while retaining the real Tesla Host
  header behavior in production.
- Removed release-gate dependencies on test order and kept nested source
  fixtures in deployment archives by anchoring runtime-directory exclusions
  to the repository root.
- Backported Nine Nines' Cowlib Link-header builder validation for
  CVE-2026-43971, rejecting directive smuggling through targets, relation
  values, and attribute keys, with vendored dependency regression coverage.
- Updated every resolvable Hex dependency to its current release, including
  Ecto 3.14.2, Joken 2.7.0, Oban 2.24.0, Phoenix 1.8.13, LiveView 1.2.11,
  PubSub 2.3.0, Swoosh 1.28.0, and Telemetry Metrics 1.2.0.

- Completed a live stock-peer audit of all 17 specialized workflow lanes. The
  audit proves native browser controls, remote application state, streaming,
  lifecycle, retry, delete, and concurrency behavior where supported, while
  retaining explicit failures for Bonfire defects and Forgejo's peer-software
  allowlist instead of treating those boundaries as compatibility passes.
- Hardened the stock Ghost lifecycle harness so repeated Create and Delete
  delivery resolves both database and ActivityPub identifiers, captures the
  actual redelivery result without late log races, and verifies idempotent
  terminal state without assuming a particular local activity ID format.
- Completed the stock Ghost long-form lifecycle gate by concurrently
  redelivering signed Article Creates and Deletes, requiring one active row
  before deletion and one terminal row afterward without duplication or
  resurrection. Remote Article edits remain an explicit Ghost 1.2.8 stock
  limitation instead of leaving retry and concurrency behavior untested.
- Added a stock Vervis ForgeFed lane that proves tracker discovery, visible
  issue filing, causal authenticated streaming, signed Ticket Offers, strict
  Accept.result handling, native ticket state, and the authoritative issue on
  initialized peers. Clean Vervis 0.1 registration is also measured: it can
  verify a Person without publishing the Create-self record required by its
  own Factory grant, so the lane reports that stock provisioning limitation
  rather than seeding Vervis tables or claiming a false clean-peer pass. The
  existing Forgejo allowlist failure remains a separate monitored
  incompatibility instead of being hidden or spoofed.
- Added strict same-origin shared HTTP-signature key document support for
  ForgeFed resource actors, including JSON-LD `@id`, signed actor binding,
  bounded document and key sizes, exact key identifiers, and explicit shared
  ownership checks, optional legacy Ed25519 algorithm labels, and short-lived
  verified-key reuse to avoid duplicate retrieval during one validation
  transaction, including fallback when the legacy RSA-oriented verifier raises
  on an otherwise valid Ed25519 key and identity mapping through the signed
  resource actor rather than the shared key URL.
- Completed native ForgeFed issue submission state by linking each Offer to its
  local Ticket, accepting only same-origin results from the intended tracker,
  recording rejected submissions, and exposing accepted remote issue links to
  clients.
- Fixed native ForgeFed Ticket Offers to advertise their editable source as
  Pandoc Markdown, matching stock Vervis parsing while leaving the local
  streamable status source unchanged.
- Fixed ActivityPub actor, object, collection, and authorization responses to
  emit the exact `application/activity+json` media type without Plug's automatic
  charset parameter, allowing strict ForgeFed peers such as Vervis to fetch
  signing actors during native issue delivery.
- Fixed ForgeFed resource actor discovery for trackers and repositories that
  legitimately omit `preferredUsername` by assigning a stable internal handle,
  allowing exact URL resolution and native issue workflows without weakening
  ordinary remote-account identity checks.
- Added native ForgeFed issue origination for known remote ticket trackers:
  the visible local Ticket now publishes the protocol-required idless Ticket
  inside an Offer through the normal signed ActivityPub pipeline, allowing a
  compatible forge to return its authoritative issue in `Accept.result`.
- Refined ForgeFed discovery so File issue is offered for TicketTracker actors
  and resources that advertise `ticketsTrackedBy`, rather than incorrectly
  treating a Factory actor or an arbitrary repository URL as an issue tracker.
- Fixed native Manyfold 3D model creation responses so the newly provisioned
  followable model actor is returned immediately instead of appearing only
  after the status is fetched again.
- Improved Bonfire ValueFlows participation by keeping Commitment authoritative
  while advertising Intent and Note compatibility types for Bonfire's available
  native Intent importer without claiming runtime retention when the peer cannot
  originate a Proposal. Refreshed the Bonfire audit to current source and
  toolchain pins, recorded its reproducible stock release asset and migration
  transaction blockers without promoting patched evidence, tested Proposal
  participation independently of EconomicEvent export, and stopped confusing
  the native Intent resource with the Proposal title.
- Fixed quoted-status hydration on detail views, Mastodon account search with
  `read:accounts` tokens, and dotted ActivityPub actor routes so remote content
  remains discoverable without weakening actor, scope, or path validation.
- Kept unpersisted compatibility Create payloads out of relay mirroring while
  preserving their direct inbox delivery, and made relay rejection explicit
  instead of passing a missing activity ID into the publication pipeline.
- Hardened specialized-object timelines so unlisted native objects are visible
  only to addressed viewers, preserved existing attachments across metadata-only
  audio/video updates, and kept GPX geometry in document traversal order.
- Made the shared stock federation harness exclude generated crash/runtime test
  artifacts from source staging and removed dead captures, keeping repeated
  stock-peer runs clean under strict Bash and ShellCheck validation.
- Completed the stock Castling.club workflow proof with a visible 64-square
  board, two browser users, streamed authoritative moves without reloads,
  stale-position rejection, concurrent delivery idempotence, and no typed
  notation requirement.
- Fixed locally authored Video wire payloads so stock PeerTube can import them:
  direct renditions now carry measured playback metadata, stable identity,
  timing, audience, and a real thumbnail fallback while richer Worlds metadata
  remains available under its namespace; PeerTube poll failures can no longer
  be swallowed by command substitution in the stock lane.
- Fixed local Group actor ownership metadata so channel-oriented peers such as
  PeerTube can resolve a same-host Person owner while Threadiverse peers retain
  the moderators collection, and made the stock lane verify completed follows
  instead of treating queued server-follow work as success.
- Fixed the PeerTube native workflow proxy and audit so WebSocket upgrades
  reach the backend and publishing waits for that authenticated stream, and
  multi-word titles remain intact through lifecycle polling; the lane now
  recognizes stock PeerTube's server service actor on completed server follows
  and permits only the exact diagnostic from its deliberately injected stale
  edit while proving recovery; added regression coverage proving channel videos
  stream to their author.
- Fixed valid empty ActivityPub group collections so newly-created and quiet
  PeerTube channels render an empty preview instead of returning HTTP 502.
- Corrected the PeerTube browser workflow audit to evaluate the complete
  progressive video editor after its required file upload reveals the fields.
- Completed the stock Manyfold native workflow by adapting forwarded Flags to
  Federails' actor-only moderation contract, fixing the visible model browser
  audit, and reclaiming root-owned disposable build files during cleanup.
- Fixed outbound federation health tracking so a peer's deterministic HTTP
  422 rejection cancels only that incompatible delivery instead of marking
  the healthy host unreachable and delaying later valid activities.
- Made the stock Funkwhale lane reclaim generated vendored Gun and cowlib files
  from earlier root-run matrix containers before its non-root Mix build, and
  normalize its disposable caches so native clean targets remain repeatable.
- Updated the stock Forgejo compatibility lane to recognize both validation
  and internal-error forms of its documented peer-software allowlist refusal,
  while continuing to report the boundary as unsupported interoperability.
- Fixed authenticated delete streaming for normalized embedded Tombstones so
  native projects, issues, marketplace listings, routes, and other specialized
  statuses disappear from open clients without requiring a page reload.
- Made the BookWyrm simultaneous-tab lifecycle audit expand independently
  collapsed reading-progress controls before testing conflict recovery.
- Distinguished native and compatibility embedded object types in incoming
  Create-job uniqueness, so BookWyrm's Review is not discarded when its
  compatibility Article reuses the same activity ID.
- Preserved rich native objects when specialist servers publish a slightly
  newer generic Article, Note, or Page for the same canonical item, preventing
  BookWyrm review metadata from being downgraded by its compatibility status.
- Kept local specialist-object deletions live on authenticated status streams
  by carrying the authoritative Create activity ID into the internal Delete
  event instead of depending on a second lookup after lifecycle updates.
- Kept marketplace connector delivery pending until the local and remote
  service actors have both accepted each other, matching the operator-consent
  promise instead of activating after only the outbound Follow succeeds.
- Added a visibility-checked, SSRF-safe GPX preview endpoint so federated
  Wanderer routes without redundant location coordinates still render as
  bounded local maps instead of disappearing from the human workflow.
- Fixed rapid remote object Updates from whole-second-clock producers such as
  Wanderer so timestamp inheritance is rebased inside the serialized object
  update path, preserving authenticated same-second edit order without letting
  genuinely older updates replace newer state.
- Fixed rapid post deletion after an outbound delivery had begun by treating
  the executing delivery outcome as uncertain and federating a compensating
  Delete, while still suppressing cleanup for work that never started.
- Preserved publisher jobs and both peer logs when the stock Manyfold lane
  fails, so native Comment delete delivery can be diagnosed before disposable
  application state is removed.
- Made specialist lifecycle browser audits wait for an established authenticated
  status stream before destructive actions, preventing fast issue or project
  deletes from outrunning their WebSocket subscription.
- Fixed persistent smoke cache ownership repair under rootless Docker by using
  the container-root mapping rather than creating subordinate-uid build files.
- Normalized JSON booleans in the shared federation smoke helpers so readiness
  gates cannot mistake Python `True` and `False` spellings for shell values.
- Accepted the exact trailing-slash spelling difference used between some
  BookWyrm actor references and actor documents while retaining strict origin,
  path, query, and fragment containment.
- Made persistent smoke build caches hand root-created files back to the host
  user through a marker-guarded container, preventing cross-lane permission
  failures without touching canonical source ownership.
- Added failure-time frontend, backend, proxy, worker, and database diagnostics
  to the stock Pixelfed lane so accepted-but-unmaterialized replies can be
  repaired from concrete delivery evidence instead of a terminal timeout.
- Fixed the stock PeerTube lane to actively discover a newly created channel
  before enforcing cached lookup, follow, and strict Group workflow contracts.
- Fixed the Owncast browser concurrency gate to follow the streamed Like to
  Unlike state instead of reusing a stale accessible-name locator.
- Hardened the NeoDB browser workflow gate against asynchronous catalogue
  editor rendering so a valid human review form is not reported as missing.
- Reused isolated Mix dependency and build caches at stable container paths
  across sequential stock-platform smoke lanes, substantially reducing native
  workflow matrix and repair-rerun time without writing generated files into
  canonical source.
- Seeded disposable stock-platform smoke trees from readable Mix build caches,
  preserving source isolation while avoiding full dependency recompilation for
  every specialized federation lane.
- Made stock-platform smoke cleanup remove root-owned build output only from
  marker-verified disposable BE trees, preventing successful native workflow
  lanes from being reported as failures during teardown.
- Strengthened the stock Gancio lane with an explicit Application actor and
  content-negotiation contract plus failure-time actor response and both peer
  logs, so resolution regressions can be separated from reference-image changes.
- Isolated every shared federation-family BE build and runtime in one
  disposable writable source copy, preventing root-owned generated path
  dependencies from contaminating canonical source or breaking later stock
  peer lanes according to execution order.
- Fixed the stock Flohmarkt lane to verify both automatic and explicit
  reciprocal service-actor follows against application state, and seeded a
  disposable listing so Flohmarkt 0.21.0's empty-inventory NodeInfo bug does
  not obscure marketplace interoperability results.
- Improved the stock BookWyrm federation lane's failure diagnostics so web and
  worker delivery errors are preserved before its disposable peer containers
  are removed.
- Made the frontend half of the shared federation-safety gate install and test
  from an immutable disposable source copy instead of requiring a pre-existing
  local `node_modules` state.
- Isolated the shared federation-safety build from mutable source-tree path
  dependencies, preventing root-owned generated vendor files from breaking a
  later non-root compatibility matrix run.
- Fixed the wide federation runner to invoke its smoke-image helper through
  Bash, so source archives that do not preserve executable bits can still run
  the complete local compatibility matrix.
- Corrected the Bonfire ValueFlows federation lane so its compatibility-
  rewritten Cooperation build is identified as a patched reference peer and
  can no longer promote useful browser or application-state observations as
  stock interoperability evidence.
- Fixed reply deletion against stock ActivityPods by retaining an embedded
  Tombstone identity while using the compact `as:Note` former type required by
  its collection-cleanup matcher.
- Fixed the stock Mutual Aid reply lifecycle proof to inspect ActivityPods'
  retained RDF collection when its generated replies URL returns 410, avoiding
  a false failure while still proving thread insertion and deletion cleanup.
- Fixed the coordination browser contract to prove the primary Worlds search
  before expanding the specialized tracking and current local-discussion
  workflow.
- Corrected the stock Mutual Aid lifecycle proof to follow ActivityPods' RDF
  links instead of requiring linked ValueFlows Intent nodes to be re-embedded
  in inbox JSON responses.
- Fixed native Mutual Aid and ValueFlows JSON-LD contexts so RDF-backed peers
  retain compact proposal, participant, quantity, and lifecycle fields instead
  of silently dropping them from federated Create and Update activities.
- Allowed repository-authored federation smoke assertions to use safe Python
  list/dict type checks, preventing valid native-object proofs from failing in
  the restricted JSON assertion evaluator.
- Accepted compact and fully expanded ValueFlows Commitment types when proving
  stock Mutual Aid inbox retention, matching normal JSON-LD compaction choices.
- Strengthened native coordination browser audits to compare exact authored
  status IDs instead of cached aggregate counters, proving single-create and
  no-extra-post behavior without false failures after earlier lifecycle cleanup.
### Fixed
- Made WebFinger fixture ownership independent of whole-suite file order so
  memory-bounded and CI-partitioned test runs exercise the same network mocks.
- Restored cached public profile cards when a known remote source returns an
  invalid preview body, without weakening native-object audience checks.
- Registered structured logger metadata introduced by native model and Nostr
  workflows, and aligned JSON-LD and ValueFlows filenames with their modules
  so strict source analysis remains useful and warning-free.
- Preserved the exact plain-text source for locally authored native objects so
  owner editors, including the long-form Article editor, do not have to
  reconstruct editable text from rendered HTML.
- Added a browser-driven stock Ghost long-form workflow that publishes through
  the headline/body editor, verifies canonical native `Article` state in both
  applications, proves no-reload streaming, edits under the same local object
  identity, and deletes through visible post controls; retry and concurrency
  work remains explicit.
- Updated the stock Ghost lane to ActivityPub 1.2.8, whose key-value store
  correctly distinguishes an uncached signing key from a negative cache entry,
  allowing first-contact HTTP signatures to be verified normally.
- Added bounded long-form Article updates and a stock Ghost browser proof that
  visible edits preserve the canonical object, audience, and exact editable
  source while streaming without a reload. The lane now reports Ghost
  ActivityPub 1.2.8's actor-only inbound `Update` handling as an explicit stock
  limitation instead of waiting for an unsupported remote Article revision.
- Fixed locally authored PeerTube Video imports and edits by restoring the
  playable Link array and reaction collection links required on the outgoing
  wire, and by delivering one authoritative channel Update directly to remote
  followers instead of an incompatible duplicate Group Announce.
- Defined the Event discussion workflow instrument as the complete reply form
  so browser audits account for both text entry and the visible Post action.
- Made the Event browser workflow target the semantic content-editable reply
  surface instead of a positional textbox that could resolve to global search
  after native Discussion routing was introduced.
- Made native-workflow browser audits tolerate the short asynchronous state
  propagation of real editors before declaring a visible control disabled,
  while retaining a bounded failure for controls that never become usable.
- Removed stale unreachable fallback clauses and restored contiguous
  ActivityPub handler grouping so strict current-Elixir compilation remains
  warning-free after the specialist federation repairs.
- Stopped external follower-counter refreshes from treating blank remote
  collection addresses as fetchable endpoints, and classified an absent
  collection as an expected remote capability gap rather than a warning.
- Fixed the stock Gancio event-edit smoke assertion so ordinary titles with
  spaces remain one predicate while proving concurrent browser updates.
- Fixed native Event federation to omit absent optional location and schedule
  properties instead of serializing JSON nulls that stock Gancio rejects.
- Fixed authenticated account resolution for visible remote `Application`
  actors such as stock Gancio relays, while continuing to hide local and
  invisible service actors from ordinary account search.
- Fixed the native-workflow browser gateway so HTTP-isolated compatibility
  lanes such as stock Gancio use their configured backend scheme instead of
  failing browser API requests against an HTTPS-only proxy assumption.
- Reordered the stock Flohmarkt smoke workflow so listing Update federation is
  proven before a conversation exists, avoiding Flohmarkt 0.21.0's own
  undefined-variable notification crash without dropping conversation tests.
- Fixed marketplace Delete adaptation after local object removal by recognizing
  normalized Offer Tombstones and reconstructing the same-origin Flohmarkt item
  identifier without depending on an already-deleted database row.
- Routed marketplace listing Deletes through the same active, consent-gated
  connector set as Creates and Updates, preventing withdrawn listings from
  remaining visible on connected Flohmarkt servers.
- Preserved trusted blind delivery routes through Delete construction so
  connector peers that received an object also receive its withdrawal without
  exposing their addresses in the public ActivityPub audience.
- Completed FEP-0837 marketplace currency metadata for common currencies and
  retained native Flohmarkt delivery as a safe fallback for unknown codes.
- Emitted validated marketplace coordinates as JSON numbers so stock Flohmarkt
  can apply geographic perimeter checks to received listings.
- Adapted outgoing Deletes for stock Flohmarkt's Tombstone-only conversation
  lifecycle while keeping the standard bare-object form for other peers.
- Stopped follower-counter refreshes from fetching advertised first pages for
  remote collections that already declare `totalItems: 0`, avoiding needless
  load and transient errors from peers with fragile empty-page handlers.
- Fixed reciprocal stock Flohmarkt instance follows by routing instance-actor
  `Accept` delivery through Flohmarkt's functional root inbox while preserving
  personal-inbox delivery for its users and ordinary activities, and by using
  its native audience-free Accept form to avoid its broken local-recipient
  lookup.
- Fixed ActivityPub blind-copy delivery so remote actor IDs in `bcc` are
  delivered normally while sender-owned local list IDs retain their private
  expansion behavior, allowing explicitly connected marketplace peers to
  receive opted-in listings without exposing connector recipients on the wire.
- Fixed a fast-delete race where a peer could accept a Create after the local
  delete path loaded its stale delivery marker, causing the compensating
  Delete to be suppressed even though the publisher had attempted delivery.
- Fixed federated moderation reports to stock BookWyrm by adapting its outgoing
  `Flag.to` recipient to BookWyrm's scalar actor form without changing stored
  reports or report delivery to other ActivityPub software.
- Fixed local status deletion after federation by carrying the authoritative
  Create ID as trusted pipeline metadata instead of invalid ActivityPub wire
  data, preserving exact stream deletion without rejecting non-URI database IDs.
- Fixed the standalone PeerTube smoke environment so its explicitly trusted
  Docker peer is allowlisted without weakening the production private-address
  fetch guard, allowing channel discovery to test the real group resolver.
- Fixed the NeoDB browser concurrency audit so its deliberately induced and
  independently verified `409 Conflict` remains visible test evidence without
  being misclassified as an unrelated browser-console failure.
- Fixed the Mutual Aid stock harness to reuse its inherited ActivityPods FE
  through one defined browser runner, allowing visible offer requests,
  authoring, lifecycle changes, discussion, and deletion to reach their native
  application-state assertions instead of stopping at an undefined helper.
- Strengthened the native-workflow contract audit so Bonfire ValueFlows human
  workflow and local-authoring results must remain failed until the visible
  plain-language browser workflow promotes their shared runtime gate.
- Fixed the Bonfire ValueFlows smoke contract so its human-workflow result is
  earned by the plain-language offer authoring, stale/concurrent lifecycle,
  and deletion browser workflow instead of depending on optional stock
  EconomicEvent ActivityPub exposure.
- Fixed Gun-backed HTTP calls in short-lived release and maintenance runtimes
  so intentionally absent pool supervision returns a normal error instead of
  crashing periodic clients through a missing concurrency-limiter term.
- Fixed retained stock Funkwhale smoke reruns so cleanup removes the generated
  frontend container before deleting and recreating the isolated Docker
  network.
- Made the stock Funkwhale lane distinguish its exact accepted-library
  `Library`/`Actor` past-activity task defect from unrelated worker crashes,
  but only after proving the approved follow, scan, ingestion, lifecycle, and
  live model mismatch independently.
- Updated the stock Funkwhale browser workflow to verify both direct and
  confirmation-dialog unfollows instead of mistaking the current one-click
  interface for a failed cleanup.
- Kept federated Funkwhale Listen activities in listening history and outbound
  federation without broadcasting them as invalid `null` Mastodon status
  updates, and made the stock workflow serve playable media with CORS headers
  while safely rebuilding disposable FE output in retained diagnostic runs.
- Fixed Funkwhale Track listens that referenced independently stored objects so
  streaming preloads the Track and safely handles not-yet-hydrated remote
  objects instead of returning HTTP 500 after recording the listen.
- Fixed configured Funkwhale discovery against current servers by preferring
  the v2 track API with a v1 fallback, resolving the playable ActivityPub Audio
  upload instead of its metadata-only Track, and making the stock browser lane
  prove that the exact discovered item supplies playback and interaction.
- Kept the stock Funkwhale browser workflow aligned with the current feed-first
  Audio page: a followed track can be discovered and played directly when it is
  already visible, while the received-audio search remains the fallback.
- Fixed stock Funkwhale music-library edits by giving nested Track, Album,
  ArtistCredit, and Artist resources stable dereferenceable URLs and delivering
  entity-specific Track, Artist, and Album updates instead of an invalid Audio
  replacement. The stock lifecycle gate now proves all revised metadata is
  applied through one bounded stock metadata probe and rejects any skipped
  invalid update payload.
- Fixed the stock Funkwhale lifecycle assertion so browser-authored track
  titles containing spaces or shell punctuation remain one bounded expression.
- Fixed the stock Funkwhale browser workflow audit so its deliberately injected
  stale-edit conflict permits exactly one matching Chromium diagnostic without
  hiding any unexpected browser or backend failure.
- Fixed stock Funkwhale Library scans by emitting the `items` property expected
  by `CollectionPage` without a duplicate `orderedItems` alias, required scan
  completion in the stock harness, and made browser resource errors identify
  their recent HTTP 4xx request.
- Fixed metadata-only edits of marked native Audio, Video, and Route objects so
  standard ActivityStreams types still use the extension-preserving updater,
  and retained existing playable media when no replacement upload is selected.
- Preserved Funkwhale's JSON-LD vocabulary on complete native Audio objects so
  stock peers retain Library, Track, Album, ArtistCredit, file metadata, and
  playable-link fields during both direct inbox delivery and library scans.
- Kept ActivityPub Accept/Reject actor-validation clauses grouped so the
  Library-owner delegation support compiles without clause-order warnings.
- Added real audio size, duration, and bitrate extraction and a complete
  Funkwhale-compatible Upload, Track, Album, ArtistCredit, and Artist graph for
  native Library publication, while restoring playable top-level audio Links
  after internal media normalization.
- Kept non-empty audio Library pages internally consistent during concurrent
  publication by never reporting fewer total items than the page contains.
- Fixed the stock Funkwhale workflow proxy so authenticated browser WebSocket
  upgrades remain WebSockets instead of being downgraded to long-lived SSE
  requests during native audio lifecycle validation.
- Fixed the stock Funkwhale workflow lane so browser-authored media and static
  files use paths visible inside the isolated BE container instead of
  host-only work-directory paths.
- Updated the test-only Mox dependency to 1.3.0 during the locked dependency
  refresh used for the focused ActivityPub regression suite.
- Fixed Funkwhale music-library follows so the library owner can securely sign
  follow responses on behalf of the owned Library actor without granting that
  authority to unrelated users or other actor types.
- Preserved ActivityPub and JSON profile negotiation for existing local actors
  with dotted nicknames, and made new music-library actor identifiers RFC 4122
  UUIDs so Phoenix cannot mistake part of their stable URL for a format and
  stock Funkwhale can materialize their native library identity.
  Public music-library actors now also advertise their ActivityStreams public
  audience, and their collection pages expose embedded Audio objects through
  native `items` plus the `orderedItems` compatibility alias, allowing stock
  Funkwhale to preserve visibility and scan playable library state. Automatic
  Library follow responses are authored by the owning actor so peers can
  authenticate the signer through their normal actor-key path.
- Isolated Funkwhale smoke-test Mix dependencies and build output inside its
  disposable work directory, gave unprivileged NIF downloads a disposable
  cache, and ran BE containers under the invoking user so path dependencies do
  not pollute staged source. The stock Funkwhale containers now trust both
  their public CA roots and the temporary smoke CA, preserving secure remote
  JSON-LD context resolution during local HTTPS federation tests, while the BE
  test config allowlists only the named stock Funkwhale host for private-network
  actor resolution without weakening production SSRF protection.
- Updated compatible Hex dependency locks to `quic` 1.8.1 and Tesla 1.21.2.
- Protected stock Bonfire from terminal ValueFlows Proposal updates that its
  create-only remote update path would duplicate, while preserving ordinary
  nonterminal updates and authoritative, source-verifiable deletions.
- Tightened the stock Bonfire ValueFlows lane so only its proven Proposal
  Tombstone delete-clause failure and absent GraphQL root schema are classified
  as stock limitations; unknown lifecycle results and crash classes remain
  fatal.
- Fixed the native workflow contract audit to compare the first runtime-gate
  promotion when a harness has multiple successful branches, avoiding an
  integer-comparison warning without weakening gate-order validation.
- Fixed outgoing Updates for safe native custom objects whose JSON-LD type is
  an array, allowing ValueFlows lifecycle changes and other specialized object
  edits to reach remote peers instead of failing publisher preparation.
- Fixed the Bonfire smoke lane's `KEEP_CONTAINERS=1` diagnostic mode so failed
  stock runs retain their containers and work directory for inbox forensics.
- Routed native lifecycle changes through the normal custom-object Update
  pipeline before persistence, restoring cache invalidation, federation, and
  authenticated WebSocket updates for passive tabs and other clients.
- Made native lifecycle transitions idempotent under optimistic concurrency,
  so two browser tabs requesting the same final state both succeed while stale
  requests for a different state still receive an authoritative conflict.
- Corrected the shared coordination browser contract to emulate the
  authoritative state returned by a real concurrent-update conflict and to
  distinguish that deliberate 409 from unexpected browser failures at both
  the workflow and shared console-audit layers.
- Fixed multi-vocabulary native objects such as ValueFlows proposals so the
  Mastodon API exposes one stable primary native type instead of an array that
  can make clients discard the entire specialized card and its lifecycle tools.
- Accepted Bonfire's local canonical URL for a materialized ProposedIntent join
  edge while continuing to require the remote Proposal and Intent identities,
  provider ownership, and complete native graph.
- Aligned the stock Bonfire application-state assertion with the ordinary
  coordination editor's `transfer` action instead of rejecting a valid native
  graph for not using the unrelated `use` action.
- Corrected the pinned stock Bonfire ValueFlows lane to carry the recovered
  Proposal creator into nested ProposedIntent and Intent creation, and stopped
  scalar ActivityPub metadata from being fetched as business objects.
- Corrected the pinned stock Bonfire ValueFlows remapper so an ActivityPub
  self-context reaches Proposal normalization without being fetched as a
  pre-existing scope, while external scopes retain normal resolution.
- Corrected the pinned stock Bonfire ValueFlows lane so an ActivityPub
  self-context fallback is not mistaken for a Proposal's external business
  scope, while genuine `inScopeOf` relationships remain enforced.
- Corrected the pinned stock Bonfire ValueFlows lane so JSON-LD vocabulary
  declarations pass through unchanged instead of being fetched as nested
  economic records.
- Stopped locally generated thread contexts and reply collections on top-level
  coordination proposals from being serialized as ValueFlows economic scope
  objects, while retaining stored local threading and normal audience delivery.
- Added a visible ValueFlows participant workflow to the stock Bonfire lane and
  made coordination commitments retain their native type while advertising a
  private `Note` fallback, allowing peers without an incoming Commitment
  adapter to preserve requests without leaking them into public timelines.
- Pinned the stock Bonfire GraphQL and ValueFlows UI extension revisions
  directly so its native lane remains reproducible when optional extension
  lock entries disappear or an incompatible unpinned UI revision advances.
- Disabled Bonfire's optional AI dependencies through its supported stock
  Docker build switch so the ValueFlows lane remains buildable on Alpine
  without an unavailable precompiled XLA archive.
- Corrected the Bonfire ValueFlows lane to validate its packaged native schema
  instead of requiring a stale configured GraphQL aggregate module that the
  stock Cooperation release does not contain and ActivityPub does not use.
- Fixed native Event edit federation to Group-hosted Event platforms by sending
  embedded Event Updates to capable shared inboxes while retaining the Group
  Announce path used by ordinary group federation peers.
- Fixed locked-thread authority handling so the exact ActivityPub author of an
  object can continue its own locked discussion without granting that override
  to unrelated actors.
- Fixed native workflow WebSocket audits to count delete lifecycle frames, and
  made the Mobilizon lane request an explicitly open comment policy instead of
  relying on Mobilizon's ambiguous default Event options.
- Stabilized the stock Pixelfed browser lifecycle gate on filesystems without
  native file watchers by selecting Phoenix LiveReload's portable polling
  backend, and added bounded authenticated status-response diagnostics for
  interaction-state failures while keeping its visible Like/Unlike toggle
  locator valid across both action states and accepting both immediate and
  confirmation-based profile unfollow workflows.
- Fixed native browser workflow evidence for transient editors by retaining
  real user-interaction counts in a page-scoped instrument ledger after a
  successfully submitted modal or form unmounts.
- Fixed the stock ActivityPods browser gate to open compact Worlds results
  through their local title link instead of requiring a full status-card
  `article` wrapper.
- Fixed the stock ActivityPods browser gate to discover general PAIR Projects
  through the Coordination world before switching to Development for the
  software-project and issue lifecycle.
- Fixed authenticated Worlds feeds so unlisted native objects addressed to the
  signed-in participant remain discoverable without exposing them through the
  ordinary public timeline or to unrelated accounts.
- Fixed the stock Castling concurrent-redelivery gate to execute its bounded
  Elixir probe through the source container's Mix environment with its second
  Endpoint listener disabled, instead of relying on a nonexistent release RPC
  path or competing for the running test server's port, and accept all valid
  `2xx` delivery acknowledgements rather than requiring synchronous `200`;
  the idempotence query now correctly distinguishes Activity and Object IDs.
- Fixed the stock Castling browser gate to accept its stale-move mode and
  classify stale-turn rejection as a lifecycle outcome after the already
  measured board action, allowing retry idempotence and cleanup to complete.
- Fixed native discovery status attachment for string-backed federated object
  identifiers so private chess games and other received Worlds items render
  normally instead of returning a client error during Ecto association preload.
- Fixed directly addressed Castling games so the authenticated player is part
  of the Worlds discovery visibility query and the received move carries its
  local status candidate URL, allowing the playable board to appear without
  exposing private games to anonymous or unrelated viewers.
- Fixed grouped group-follow notification retrieval so the persisted group
  types are accepted by model validation, default and v2 API filters, grouped
  by their target group, and queried without an inapplicable status-object
  join; also corrected the Castling challenge harness to require a board only
  after the challenge has created a game.
- Cleaned the shelf and world-state removal APIs so their optimistic-concurrency
  defaults compile without multi-clause default-argument warnings.
- Added regression coverage proving directly addressed chess games remain
  discoverable only to their players while public games remain anonymously
  discoverable, complementing the board-driven stock Castling workflow lane.
- Classified ForgeFed's stock Forgejo software-allowlist boundary as measured
  unsupported error, retry, and concurrency behavior rather than unfinished
  lifecycle work, while retaining the failing wire/application-state result
  and the complete local project and issue workflow evidence.
- Completed the Pixelfed photo lifecycle harness with visible caption editing,
  edited-caption delivery into stock Pixelfed, causal authenticated-tab
  streaming, recoverable reaction errors, retries, and concurrent Like
  convergence through ordinary photo and post controls.
- Fixed Mastodon Like and Unlike actions so an authenticated user's other open
  tabs receive the viewer-specific `status.update` state without exposing that
  private interaction state to anonymous or public streams, completing the
  supported Owncast reaction error, retry, concurrency, and streaming workflow.
- Strengthened native browser-workflow contracts so chess boards require all
  64 direct-manipulation squares, lazy audio and video controls must produce a
  real player surface, maps and model workspaces must expose visual surfaces,
  file workflows must include their chooser, and compound shelf, rating,
  player-selection, and lifecycle tasks must expose complete control groups.
- Made aggregate native lifecycle results honest: a lane with any explicit
  `not_tested` dimension can no longer claim lifecycle success or print a
  passing smoke summary, while a measured stock `not_supported` boundary
  remains distinct from an unfinished test.
- Completed the ActivityPods lifecycle error contract with a real two-tab
  project-issue race that requires a stale transition to return `409`, update
  the visible issue state, and succeed when retried through the same control.
- Prevented simultaneous Worlds lifecycle actions from silently overwriting
  one another by adding revision-aware project, issue, marketplace, game, and
  coordination transitions with a visible conflict-and-retry response in the
  frontend while retaining compatibility for older clients.
- Completed the Gancio author lifecycle gate through the visible event editor,
  recoverable conflict and retry, simultaneous tabs, causal streaming, stock
  Event update convergence, and deletion through the event actions menu.
- Fixed the NeoDB browser lane to operate the real catalog-state selector and
  completed its lifecycle gate with simultaneous list/rating tabs, visible
  conflict recovery, retry, and private-state convergence without feed posts.
- Fixed the Manyfold browser lane to operate the real print-state selector and
  completed its lifecycle gate with simultaneous tracker tabs, visible stale
  state recovery, retry, and private-state convergence without feed posts.
- Completed the Flohmarkt lifecycle gate with simultaneous saved-listing tabs,
  visible conflict recovery and retry, private-state convergence, and proof
  that marketplace tracking does not publish accidental feed statuses.
- Made private Worlds tracking state revision-aware so simultaneous tabs cannot
  silently overwrite saved listings, print or route progress, ratings, notes,
  or completion state, and return a clear refresh-and-retry conflict instead.
- Made private BookWyrm-style shelf updates revision-aware under a row lock so
  simultaneous reader tabs cannot silently overwrite progress, return a clear
  conflict for refresh and retry, and remain separate from public feed posts.
- Closed a native-workflow test loophole by requiring every specialized
  federation lane to publish separate streaming, edit, recoverable-error,
  retry, delete, and concurrency results, keeping unfinished application
  lifecycle work visible instead of hiding it behind an aggregate smoke pass.
- Replaced direct-API cleanup in the ForgeFed and Owncast workflow lanes with
  visible project, issue, Like, and Unlike controls, while retaining Forgejo's
  current software-allowlist rejection as an explicit monitored boundary.
- Completed the locally authored Funkwhale and PeerTube lifecycle gates through
  visible stale-edit recovery, retry, simultaneous browser-tab edits, causal
  streaming, stock-native convergence, and deletion from familiar media action
  menus instead of direct harness API cleanup.
- Completed the Mutual Aid lifecycle gate with recoverable conflicts,
  retry, simultaneous browser-tab transitions, causal streaming, installed-Pod
  Update retention, and deletion through the visible coordination actions menu.
- Replaced harness-only deletion of locally authored Bonfire and Mutual Aid
  offers with the same visible owner workflow users operate in the frontend.
- Completed the Mobilizon author lifecycle gate through visible event error
  feedback, retry, simultaneous editor tabs, causal streaming, stock calendar
  convergence, and deletion through the event actions menu.
- Completed the Bonfire ValueFlows lifecycle gate with recoverable stale-change
  feedback, simultaneous two-tab transitions, causal streaming in both tabs,
  stock-native Intent completion, and authoritative deletion evidence.
- Fixed native lifecycle controls so streamed changes from another tab or
  participant replace stale local state instead of leaving obsolete actions
  visible.
- Corrected specialized-workflow reporting so Owncast no longer counts an
  unrelated uploaded video as native live-stream authoring, while ForgeFed
  reports its working local project/issue UI separately from Forgejo's measured
  peer-software rejection.
- Added a real participant workflow for federated coordination records: users
  can offer help or request an offer with a private note, while the backend
  derives a source-bound ValueFlows Commitment and its audience from the
  visible offer or request instead of accepting protocol identifiers from the
  browser.
- Aligned the stock Owncast browser lane with the actual live-stream workflow:
  discovery now requires deliberate inline playback before contacting the
  stream player, while lifecycle dimensions explicitly retain Owncast's
  unsupported remote-edit and remote-delete boundaries instead of hiding them
  behind a broad pass result.
- Added author-safe audio metadata editing through the native track workflow,
  preserving library delivery and audience details while exposing ordinary
  track, artist, album, release, genre, and license controls to users.
- Split Funkwhale lifecycle reporting into explicit streaming, edit, error,
  retry, delete, and concurrency dimensions so create/delete transport evidence
  cannot be mistaken for complete native application behavior.
- Extended the Funkwhale native harness through the visible audio metadata
  editor, requiring a causal WebSocket update and proving stock Funkwhale
  replaces the old native Track title instead of duplicating the upload.
- Added author-safe native video editing and extended the PeerTube harness to
  require a visible metadata edit, causal WebSocket delivery, retained channel
  attribution in stock PeerTube, and honest partial lifecycle reporting.
- Corrected coordination lifecycle federation so offer/request completion uses
  the standard nested ValueFlows Intent finished flag rather than implying a
  fulfilment event that was never recorded.
- Extended the shared Bonfire and Mutual Aid browser workflow through direct
  coordination lifecycle controls, causal streaming, one-status invariants,
  stock Pod Update retention, and Bonfire-native Intent completion state.
- Extended the Mobilizon author-origin lane through the visible Manage Event
  calendar editor, requiring a causal no-reload WebSocket update and the revised
  title in stock Mobilizon before deletion; untested retry and concurrency
  dimensions now remain explicit instead of being hidden by an aggregate pass.
- Fixed Funkwhale-compatible audio-library compilation after pagination and
  shared controller helpers changed, preserving keyset/offset selection,
  public-audience item counts, collection rendering through the correct module,
  and normal validation responses without private-helper import conflicts.
- Removed a stale test-only duplicate of the production Cachex proxy so modern
  Elixir parallel compilers cannot race while defining the same module twice.
- Fixed native resource readiness so artwork, captions, and unrelated files no
  longer satisfy audio, video, photo, book, culture, model, or route authoring;
  malformed text route files now stop before upload and support a visible retry
  with a corrected GPX, TCX, or KML file.
- Began replacing the aggregate native lifecycle verdict with enforced
  streaming, edit, error, retry, delete, and concurrency dimensions; Castling
  now distinguishes tested behavior from measured immutable-game limitations.
- Replaced the Castling lane's passive duplicate-row observation with four
  concurrent signed redeliveries of one real move, requiring successful stock
  inbox requests without duplicate inbox rows, moves, or game advancement.
- Added a browser-level stale-turn race to the stock Castling lane: when the
  authoritative game advances after a player chooses a legal board move, the
  frontend must explain the conflict and send no move post.
- Replaced protocol-shaped Worlds workflow descriptions with the human tasks
  the interfaces must actually support, including opponent selection and
  click-or-drag board play for chess, private shelf and progress controls for
  books, map-first GPX routes, preview-first model uploads, and local project
  and issue management.
- Made checkpointed stream evidence mandatory for native lifecycle success in
  the wide matrix, including at least one post-action update and a zero main-
  frame navigation count.
- Applied the same post-action stream checkpoint to BookWyrm reviews,
  Flohmarkt listings, Manyfold models, NeoDB reviews, Wanderer routes, and both
  Castling move modes before their browser workflows can finish.
- Applied checkpointed no-reload streaming assertions to event, coordination,
  audio, video, photo, ActivityPods project, and ForgeFed-local project
  creation, so successful HTTP responses alone no longer prove live workflow
  lifecycle behavior.
- Added an owner-authorized native route update path and promoted Wanderer to
  the dimensioned lifecycle gate: its browser now edits route fields through a
  route-shaped form, receives the update over WebSocket, proves revised stock
  Trail state, concurrently redelivers the signed Update four times without
  duplication, and deletes the route from both applications.
- Added checkpointed native-workflow stream assertions, allowing browser lanes
  to require a post-action status frame while proving the open page did not
  navigate or reload; earlier unrelated frames cannot satisfy the gate.
- Added centralized browser streaming evidence to native workflow results;
  every run now reports WebSocket connections and update frames, and the wide
  matrix rejects lifecycle success without an authenticated connection and at
  least one streamed status update across the platform workflow.
- Wired runtime browser-task evidence into the wide federation verdict, so
  missing browser execution, zero direct manipulation, zero instrument use,
  browser errors, or backend HTTP 5xx responses cannot be hidden by a later
  static human-workflow or local-authoring success marker.
- Strengthened the shared native-workflow browser contract so editors must be
  real multi-control instruments and upload/photo/model editors must contain
  their file chooser; relabeled text fields and submit buttons no longer pass.
- Tightened NeoDB private tracking evidence so completion state, rating, and
  save actions are measured through the complete catalog state control instead
  of treating one star button as the whole tracking workflow.
- Tightened BookWyrm and NeoDB review workflows so star selection, review text,
  and publication are measured through the complete review form rather than
  counting only text entry after the rating was already chosen.
- Tightened the Pixelfed browser workflow so image selection, description,
  title, caption, and publication are measured through the complete photo
  editor instead of treating one description field as the whole workflow.
- Tightened the Flohmarkt browser workflow so photo upload, listing mode,
  description, price, location, tags, marketplace consent, and publication are
  tracked as one real marketplace editor instead of counting only the submit
  button as native interaction.
- Added explicit per-platform human-task contracts to the specialized
  federation release gate, so a lane cannot keep passing after its defining
  shelf, board, calendar, upload, issue, map, or interaction workflow drifts
  out of its browser harness.
- Made PeerTube unlike, dislike, and undo-dislike browser tasks explicit
  contracts instead of deriving their acceptance names at runtime.
- Fixed the Owncast local-video browser contract so its shared upload editor
  and publish action are recognized as an Owncast workflow, with regression
  coverage preventing source-only audits from hiding the runtime mismatch.
- Tightened the Manyfold browser workflow so model creation only passes after
  a user operates the complete upload editor and publishes the downloadable
  model; interacting with a preview canvas alone is no longer sufficient.
- Strengthened the Castling browser workflow gate so a waiting player's board
  must receive the opponent's authoritative move in a relevant authenticated
  WebSocket frame without navigating or reloading before the chess lane passes.
- Fixed the wide federation matrix so it records and enforces specialized
  local-origination evidence alongside the four remote-workflow layers;
  missing, duplicate, failed, or untested stock-state and lifecycle results can
  no longer disappear behind a successful adapter exit.
- Extended the stock Owncast lane with browser-driven local channel creation,
  video upload, playback-state verification, and deletion, while separately
  requiring Owncast's documented featured-stream server API to reject and not
  retain Unfathomably rather than confusing local video support with Owncast
  native ingestion.
- Extended the stock Bonfire lane so browser-authored offers must become one
  native Proposal, ProposedIntent, and provider-owned Intent in Bonfire, and
  authoritative deletion must remove that proposal from active stock state
  before local-origination lifecycle evidence is promoted.
- Fixed coordination authoring so plain-language offers and requests federate
  as stock Bonfire proposals with stable ProposedIntent and Intent records,
  ownership semantics, and native summary text instead of an incomplete flat
  ValueFlows relationship.
- Kept marketplace coordinates out of ordinary authoring controls, reduced
  explicitly shared locations to an approximate area at the backend boundary,
  and discarded coordinates when cross-marketplace delivery is not enabled.
### Added
- Added a browser-enforced local software-project workflow to the ForgeFed
  compatibility lane, covering project creation, issue filing, resolve/reopen
  state, exact status creation, and cleanup without disguising stock Forgejo's
  current peer-software allowlist rejection as successful federation.
- Extended the specialized-workflow release gate to local-authoring claims, so
  a lane cannot report that users can create its native object unless the
  current frontend builds and a browser manipulates its registered domain
  instrument before the result is emitted.
- Made the specialized browser-workflow standard require familiar domain
  instruments rather than protocol notation, including drag-or-click chess
  moves whose SAN serialization remains an internal Castling adapter detail.
- Closed a native-workflow gate loophole so every defining action named by a
  browser lane must carry interaction evidence from its own domain control;
  one unrelated click can no longer make text-driven tasks look complete.
- Extended the stock Gancio lane so a real browser creates an Event through
  Unfathomably's calendar editor, Gancio must store and expose it as native
  Event state, and a subsequent local Delete must remove that remote state.
- Strengthened specialized-platform browser release gates so a workflow only
  passes after an ordinary user manipulates its visible domain instrument;
  protocol-shaped text fields and decorative controls no longer count as
  chess boards, maps, media controls, ratings, libraries, or conversations.
- Made direct manipulation a release requirement for specialized federation
  workflows: browser lanes must now prove a visible, platform-appropriate
  instrument such as a chessboard, map, calendar, media player, model viewport,
  rating control, or project discussion before reporting a human-workflow pass.
- Added an executable native-workflow contract self-test so hidden, mismatched,
  or unregistered controls cannot satisfy a direct-workflow assertion.
- Strengthened that contract so a specialized browser task must produce a real
  click, input, change, drop, pointer, or keyboard interaction inside its
  visible domain instrument, and rejects protocol/storage notation exposed as
  a primary control instead of accepting a decorative workflow surface.
- Added an explicit-click STL/OBJ viewer for Manyfold-style model resources,
  including a local 3D canvas with rotate, zoom, and reset controls, bounded
  downloads, safe URL checks, and deferred geometry loading. The browser lane
  now proves that direct-manipulation workflow while continuing to fail the
  separate stock-peer layer until Manyfold imports a locally authored model.
- Added a browser-driven ActivityPods Project workflow that opens a native
  Project from Worlds by its human title, discusses it without linked-data or
  ActivityPub vocabulary, and requires the stock Project replies collection
  to retain and later remove the resulting local reply.
- Extended the Development browser gate through the complete local project
  workflow: create a project workspace, file an issue from that project, move
  the issue through resolved and reopened states with ordinary controls, and
  verify that its repository context and final state remain authoritative.
- Repaired the Bonfire ValueFlows stock lane to activate the official GraphQL
  and ValueFlows schema extensions at the revisions pinned by Cooperation,
  prove native EconomicEvent Create and Update state in both applications,
  preserve unknown agreement data, and exercise tracking and contextual
  discussion through the visible Coordination workflow. The lane remains red
  for Bonfire's measured stock EconomicEvent Delete failure.
- Replaced the generic numeric Worlds rating contract with a direct five-star
  interaction and optional half-star refinement, matching the native NeoDB
  browser gate while retaining the interoperable 1-10 stored rating.
- Tightened specialized browser acceptance so every passing run must complete
  a defining, per-ecosystem allowlisted direct-manipulation action that is also
  required by that run. Finding a card, loading a page, opening a source link,
  or submitting protocol vocabulary can no longer stand in for using a board,
  shelf, player, calendar, gallery, map, listing,
  library state, or coordination control. The release gate also inspects each
  referenced browser driver so an uncontracted script cannot claim a human
  workflow pass.
- Made the specialized federation release contract cover ActivityPods and
  classify its missing ordinary-user Project workflow as a required failure,
  instead of treating linked-data transport and read-only presentation as a
  complete native workflow.
- Tightened specialized-platform federation acceptance so native workflow
  lanes require ordinary-user direct manipulation, stock-peer application
  state, and lifecycle proof instead of accepting protocol-form submissions;
  this includes board-driven chess, guarded media playback, native event and
  marketplace actions, and unambiguous per-platform matrix results.
- Corrected Bonfire ValueFlows matrix reporting so a stock Cooperation build
  that commits but cannot serialize a native EconomicEvent is an explicit
  interoperability failure rather than a passing generic-ActivityPub lane.
- Made Bonfire ValueFlows and ForgeFed native failures return nonzero process
  status after their diagnostic reports, keeping direct harness execution
  consistent with strict wide-matrix classification.
- Clarified federation testing documentation so a four-layer result marker is
  a measured outcome rather than an implicit pass, and recorded the exact
  stock Bonfire serializer boundary that keeps ValueFlows support failed.
- Added a release-gate native-workflow contract audit that rejects missing or
  duplicate four-layer results, unexpected status drift, and contradictory
  success summaries before starting the expensive stock federation matrix;
  human and lifecycle passes must also follow current-FE browser execution and
  final application log checks.
- Added final crash-log checks to the Castling native workflow lane so its
  board-driven browser and stock-game lifecycle cannot report success while
  either application has emitted an unhandled runtime failure.
- Added a privacy-preserving native Owncast player handoff: the backend derives
  the official HTTPS embed endpoint from an approved directory origin, while
  the frontend loads the non-autoplay player only after an explicit Play action.
- Added explicit local PeerTube playback to received-video cards, with both
  backend and frontend same-origin validation for remote embed URLs and no
  iframe request until the viewer chooses Play.
- Tightened native chess workflow acceptance so Castling coverage requires a
  visible 8-by-8 board, visible pieces and legal destinations, click-to-move,
  direct challenge submission, and a streamed authoritative board update;
  notation fields and generic message-composer substitutes now fail the lane.
- Added a browser-driven Mutual Aid coordination contract that requires plain
  offer/request language, silent saving, contextual responses, and stock
  ActivityPods reply retention. The test deliberately rejects ValueFlows and
  ActivityPub vocabulary in the ordinary-user path.
- Added browser-driven Mobilizon and Gancio event task contracts covering
  title-based discovery, visible schedules and venues, calendar export,
  attendance, leave, discussion, and visible reaction controls. Stock-peer
  assertions now surround those browser actions so an API-only event test can
  no longer stand in for the ordinary-user workflow.
- Added a four-layer native federation acceptance contract covering wire
  transport, stock-peer application state, ordinary-user browser workflows,
  and lifecycle behavior. Specialized matrix lanes now fail unless all four
  are proven, and the completed chess, books, cultural catalogue, 3D model,
  marketplace, and route drivers exercise natural visual controls instead of
  treating protocol URLs, coordinates, or notation fields as a usable UI.
- Added a partial local-Create statistics index and hourly cache cadence so
  compatibility and exact peer counts do not repeatedly compete with request
  traffic on federation-heavy databases.
- Added a concurrent partial activity index for Announce parent rendering so
  Create and Update fallbacks do not repeatedly probe the multi-gigabyte
  general object-reference index during timeline and notification requests.
- Added a pinned stock Takahe federation lane covering asynchronous Person and
  Group follows, group posting, posts, replies, images, favourites, boosts,
  edits, polls, votes, deletes, and unfollows in both directions while reporting
  its HTML-only advertised follower and following collection limitation.
- Added a stock Loops federation lane using the official source and its native
  MySQL, Redis, MinIO, Horizon, video-upload, and social APIs, covering
  bidirectional follows, MP4 video posts, comments, nested replies, likes,
  unlikes, repost delivery, deletes, and unfollow cleanup while explicitly
  reporting current stock repost-route and reply-flattening limitations.
- Added a stock Ghost 6 federation lane using Ghost's official ActivityPub
  sidecar and native publication/social APIs, covering Articles, Notes,
  bidirectional follows, replies, likes, reposts, deletes, and Group behavior
  without registering disposable peers with public discovery services.
- Added a stock Hollo/Fedify Docker federation lane covering supported setup,
  OAuth, discovery, bidirectional follows, posts, replies, reactions, deletes,
  unfollows, and Group actor behavior through the shared account-peer matrix.
- Added private native-object workspace state for books, culture, audio, video,
  live streams, events, software projects, 3D models, marketplace listings,
  games, routes, and coordination records. Users can keep bounded progress,
  ratings, notes, and family-specific workflow state without publishing an
  extra status or notifying followers.
- Added OAuth-scoped workspace state APIs and optional public Worlds
  participation. Public profile queries expose only records a user explicitly
  marks public and never return their private notes; profile participation
  counts now include those opted-in records.

### Fixed
- Fixed locally authored ValueFlows proposals and commitments being presented
  as sensitive posts by keeping their semantic `summary` wire-only, so ordinary
  clients show the description and native lifecycle controls without a false
  content-warning overlay while Bonfire peers still receive the proposal note.
- Fixed the native workflow contract audit so conservatively runtime-gated
  Bonfire result markers are validated in their measured form instead of being
  rejected before the runtime-gate checks run.
- Repaired the pinned stock Bonfire ValueFlows test build's stale
  `Utils.maybe_to_map/1` calls using Bonfire Common's current `Enums` helper,
  allowing delivered Proposal and Intent graphs to reach application state.
- Updated the pinned stock Bonfire ValueFlows receiver for ProcessTree 0.3's
  keyword-default API, preventing correctly parsed nested Proposal graphs from
  crashing before application-state materialization.
- Stopped the pinned ValueFlows remapper from treating ActivityStreams audience
  fields as nested economic resources, preserving normal public/followers
  addressing without sending collection wrappers into business-object checks.
- Improved the Bonfire ValueFlows lane's failure diagnostics so missing remote
  proposal state includes recent publisher jobs and bounded logs from both
  applications instead of an unattributed polling timeout.
- Preserved recent stock Bonfire receiver logs outside failed disposable smoke
  stacks and selected diagnostics by the authored proposal title, preventing
  high-volume UI warnings from hiding the actual federation exception.
- Hardened custom-object validation for ActivityStreams type arrays by
  bounding the array, validating every member, and preserving specialist
  vocabulary alongside standard fallback types.
- Fixed ActivityStreams type-array classification so multi-typed specialist
  objects such as ValueFlows proposals reach the custom-object validator
  instead of failing local creation with `validator_not_set`.
- Preserved safe generic native-object API errors while logging bounded
  pipeline diagnostics server-side, and made the Bonfire ValueFlows browser
  lane capture those diagnostics when ordinary coordination authoring fails.
- Improved coordination browser failures to include the backend's structured
  response body, making native-object validation defects actionable instead of
  reducing them to an unexplained HTTP status.
- Fixed a race in the shared specialist browser contract so lazy-loaded Worlds
  controls are allowed to render before the harness requires one visible,
  enabled control, preventing false workflow failures on slower clean builds.
- Kept the stock Bonfire ValueFlows lane running after an outbound native-object
  limitation so supported Unfathomably authoring, stock application state,
  browser lifecycle, and cleanup are still tested, while unavailable stock
  EconomicEvent ActivityPub representation and the missing Cooperation
  GraphQL aggregate used by Proposal publication are reported instead of being
  mislabeled as successful interoperability.
- Extended the Mutual Aid local-origination lane so a stock installed Pod
  follows the browser author, requires a dual-typed ValueFlows and native
  `maid:Offer` record, retains its Create and Delete through the real inbox,
  and keeps the registered Mutual Aid application channels online before
  dynamically promoting stock state or lifecycle evidence.
- Made the native-origination contract audit recognize conservative runtime
  stock gates for Funkwhale, Mobilizon, and PeerTube, require each gate to
  begin as `not_tested` before promotion, and report runtime-gated lanes
  separately from completed or genuinely missing evidence.
- Strengthened specialized World workflow browser gates so a narrow action
  control cannot hide visible FEN, move-coordinate, actor URI, raw location,
  repository identity, or other protocol-shaped fields elsewhere in the
  primary task UI; read-only diagnostics remain available in advanced
  disclosures.
- Replaced protocol-shaped audio publication with owned local music libraries:
  users now create or choose a named library, while the backend manages the
  Funkwhale-compatible Library actor, collection, attribution, follower
  delivery, vocabulary context, Link-shaped audio resources, and Track
  metadata without exposing actor URLs in the form.
- Strengthened the stock Funkwhale lane so local origination passes only after
  a browser creates/selects a library and stock Funkwhale follows it, persists
  the authored Audio as Upload/Track state, and observes author deletion.
- Reworked local event authoring around an ordinary Hosted by selector so users
  can schedule events for groups they manage without entering ActivityPub
  identifiers, while preserving organizer context through edits, enforcing
  manager authority server-side, and emitting Mobilizon-compatible Group
  attribution. The stock Mobilizon lane now requires browser-authored group
  events to enter and leave Mobilizon's own calendar state.
- Replaced free-text video channel metadata with managed local channel actors,
  enforced owner/moderator publishing authority, restored PeerTube's native
  channel-plus-author attribution on the wire, and extended the stock PeerTube
  lane to prove imported local videos and author-originated deletion when its
  server-follow workflow accepts the channel.
- Split specialized federation reporting into interaction and origination
  evidence, so playback or discovery success cannot conceal an untested local
  authoring, stock-peer ingestion, or author-originated lifecycle path.
- Added browser-driven PeerTube-world video authoring coverage using a real
  MP4 upload, visible title, description, and channel controls, retained media
  rendering, and local deletion while keeping stock channel ingestion marked
  untested until native channel-actor semantics are implemented.
- Added browser-driven Funkwhale-world audio authoring coverage using a real
  MP3 upload, visible artist and album metadata, retained playable media, and
  local deletion while keeping stock library ingestion explicitly untested.
- Added browser-driven Mobilizon-world event authoring coverage through the
  normal calendar editor and local deletion while keeping stock ingestion
  untested until local organizer Group actors can be exercised honestly.
- Added browser-driven mutual-aid authoring coverage through plain “I can
  help” and “Give something” controls, exact single-status accounting, native
  content retention, and local deletion without exposing ValueFlows jargon.
- Added the same plain-language browser authoring proof to the Bonfire
  ValueFlows lane while keeping stock acceptance distinct from its existing
  Bonfire-originated EconomicEvent coverage.
- Made newly created Worlds objects invalidate their specialized discovery
  cache immediately, so projects, issues, listings, routes, and other native
  records appear in their working view without a forced browser reload.
- Expanded the development workflow gate to create a local project, file an
  issue against it, and resolve and reopen that issue through visible owner
  controls while preserving the project relationship in the native Ticket.
- Fixed marketplace seller contact so a direct message remains a reply to the
  listing status, allowing stock Flohmarkt to materialize it as native
  Conversation state instead of receiving an unrelated direct post that only
  happens to contain the listing URL.
- Extended the Castling browser lane to keep the first player's board open
  while a second authenticated browser plays the opponent move, requiring the
  waiting board to update through authenticated streaming without a reload or
  typed notation and verifying both moves in stock Castling application state.
- Fixed the ForgeFed issue workflow so choosing `File issue` from a project
  carries visible project context into the issue form and keeps the project URI
  as internal submission metadata instead of asking users to retype it.
- Clarified the generic game publisher as an announcement and finished-record
  workflow, keeping live chess exclusively on the click-to-move board rather
  than exposing FEN or notation as ordinary-user input.
- Fixed strict frontend compilation for the mixed eager/lazy modal registry by
  accepting both React component forms without weakening the modal map.
- Upgraded the Pixelfed lane from API-only local mutations to visible
  photographer follow, described-photo creation, gallery discovery, standard
  lightbox viewing, favourite, reply, unfavourite, and unfollow workflows,
  while stock Pixelfed continues to prove the resulting media and lifecycle
  state.
- Made the route-persistent audio player retain local status identity and emit
  one federated Listen only after meaningful user-initiated playback, and
  upgraded the Funkwhale lane to prove visible follow, search, playback,
  favourite, unfavourite, and unfollow workflows against stock application
  state.
- Replaced the PeerTube lane's API-only local actions with a real frontend
  workflow that follows the channel, finds a video by title, starts guarded
  same-origin playback, reacts, replies, and unfollows through visible controls
  while stock PeerTube proves each resulting application state.
- Fixed idle status videos so the frontend does not trigger remote MP4 proxy
  failures before playback, increased single-inbox publisher deadlines so Gun
  connections can be returned cleanly, and completed Gun SOCKS teardown for
  failed Tor negotiations.
- Prevented large orphan-activity cleanup overrides from competing continuously
  with browser and federation queries by lowering the hard batch and scan caps,
  increasing the default continuation delay, and backing off longer after
  expensive database pages.
- Kept SSRF and private-address blocking intact for signed media-proxy URLs
  while returning the local failed-image placeholder for image requests, so
  stale private-origin avatars do not become broken browser resources.
- Documented measured Ecto Repo pool sizing for federation-heavy source
  installs, including PostgreSQL connection reserve and queue-pressure limits.
- Classified ActivityPub receiver failures for blocked private-network targets
  as terminal, preserving SSRF protections without repeatedly retrying
  impossible incoming jobs.
- Gave whole-activity federation fanout workers a configurable 60-second
  deadline while preserving the 10-second single-inbox deadline, preventing
  large recipient sets from being mistaken for stuck publisher deliveries.
- Fixed rapid remote refollows from worker-driven peers such as Takahe that
  reuse a Follow activity URI after Undo. Unfathomably now reruns only the
  matching Follow side effects when the same actor has persisted that Undo and
  no relationship remains, without weakening ordinary replay protection.
- Added a one-time delayed delivery recovery for local ActivityPub follows that
  remain pending after an asynchronous peer acknowledges the request while it
  is still purging a previous relationship.
- Fixed the shared account-peer federation matrix so worker-driven follow APIs
  are judged by bounded relationship settlement instead of their stale
  immediate response, preventing false unsupported results for Takahe Person
  and Group follows.
- Added canonical URLs to outgoing local ActivityPub objects when they do not
  already advertise one, allowing Loops and similar video peers to target
  later comments at imported Unfathomably posts.
- Gave local RSA Multikey assertion methods a distinct verification-method ID
  so JSON-LD processors do not merge them with the legacy `#main-key` PEM node
  and make HTTP Signature keys unavailable.
- Tightened shared stock-peer smoke account resolution so an unrelated first
  search result cannot create a false federation pass or failure.
- Embedded the maintained LitePub JSON-LD vocabulary in outbound ActivityPub
  documents so strict peers such as Fedify can resolve actors without a nested
  fetch to an instance-specific context URL.
- Added an exact-host private-network fetch exception for isolated federation
  labs while keeping production's default SSRF rejection intact.
- Reconciled required native Nostr profile-recovery and community-discovery
  schedules after ConfigDB loading so stale Oban overrides cannot silently
  disable newly added maintenance workers.
- Fixed first-contact native Nostr replies that directly tag a local identity
  so their signed events are accepted and their authors enter the normal
  profile hydration path without broadening relay subscriptions into a
  firehose.
- Classified private-network remote fetch failures as terminal SSRF rejections
  immediately and taught the Oban janitor to retire historical retries.
- Fixed native Nostr contact hydration when kind-0 metadata was stored before
  its mirror account existed, and made blank `display_name` values fall back to
  useful profile names instead of rendering an empty account name.
- Reworked unhydrated Nostr profile recovery with batched relay lookups and
  durable 10-minute, hourly, six-hour, then daily retry backoff, allowing
  recently propagated contact metadata to appear without flooding public
  relays or waiting a full day after the first lookup miss, and moved the sweep
  to an independent Oban worker so per-profile uniqueness cannot suppress it.
- Moved optional NIP-05 proof lookups into stale-safe background jobs so dead
  well-known endpoints cannot delay names, biographies, and avatars, while
  continuing to hide every human-readable identifier until it verifies.
- Fixed imported QuoteAuthorization records that could remain pending forever
  by verifying authorization documents on first receipt and gradually
  recovering older stranded records with bounded, per-host janitor pacing,
  while retaining visibility-based compatibility for legacy servers that do
  not publish interaction policies.
- Enforced the group-cleanup query budget inside PostgreSQL while allowing a
  separate bounded pool-checkout window, so expected cold-scan cancellation no
  longer tears down healthy database connections during live traffic.
- Closed a cleanup-worker startup race with a shared non-blocking runtime lock,
  so overlapping group and orphan/cache janitors reschedule before checking out
  PostgreSQL connections instead of timing out under live page traffic.
- Stopped group detail and lookup responses from synchronously recounting every
  locally cached top-level post, keeping cold group pages responsive while
  preserving cached status totals and targeted member/moderator refreshes.
- Bounded stale group-discussion cleanup by a wall-clock work budget, made it
  coordinate symmetrically with orphan-activity cleanup, capped cold candidate
  queries, and continued unfinished scans with adaptive pacing so maintenance
  cannot starve live timeline requests on large federation databases.
- Raised the bounded media-proxy streaming ceiling from 25 MiB to 64 MiB so
  valid remote videos from modern federated servers remain playable without
  removing response-size or read-time safeguards.
- Prevented sustained orphan-activity backlog cleanup from starving live API
  and federation requests by pacing continuation jobs according to the measured
  database cost of each cleanup page.
- Fixed reply-policy traversal at its depth boundary so a legitimate cached
  root at depth 64 is inspected instead of being misclassified as a locked
  thread, while deeper or cyclic ancestry continues to fail closed.
- Preserved bounded BookWyrm series names and positions through received book
  context, catalog-seeded reviews, and locally published book objects, so work
  and edition relationships remain meaningful instead of being reduced to a
  title and publisher string.

### Fixed

- Improved Worlds discovery hydration by matching a bounded set of nested
  book, media, event, project, and resource references to their existing local
  status records, so specialized entries can reuse ordinary post interactions
  without treating arbitrary nested metadata as a status.
- Prevented blank search requests from reaching the database or external search
  backend, avoiding needless empty discovery work.
- Included translated status content warnings in Mastodon translation responses
  while preserving the original warning if the optional second translation
  request cannot be completed.
- Fixed Nostr responder identity hydration by immediately scheduling signed
  profile metadata backfills for newly projected authors and periodically
  retrying a bounded set of legacy placeholders across native and response
  relays, with a durable one-day retry cooldown for identities whose relays
  publish no kind-0 profile event.
- Fixed Nostr response ingestion for local posts by subscribing approved relays
  to events tagging local actor keys, admitting unknown responders only when
  their signed event references an exported local event, and adding a bounded
  response-relay pool so replies and reactions published through Snort, nos.lol,
  or Damus are recovered after reconnects without importing a public firehose.
- Delayed Create-activity WebSocket broadcasts until after their database
  transaction commits, preventing newly ingested Nostr posts from briefly
  appearing as actor-name-only placeholders in live timelines.
- Re-streamed Nostr projections after late thread-parent or group-address
  repair so open timelines adopt the corrected reply and group context without
  requiring a browser reload.
- Made the retention janitor self-heal after transient database timeouts and
  added a compact local-activity reference index so preserving local replies,
  reactions, and other interactions does not repeatedly probe the global
  multi-gigabyte activity index during historical cleanup; protection checks
  now stop after the first matching local reference instead of materializing
  every activity attached to a frequently referenced object. A compact,
  transactionally maintained local-reference catalog now keeps those safety
  checks fast on cold databases and is rechecked by the final delete.
- Tuned per-table and TOAST autovacuum thresholds for the large activities and
  objects caches so bounded retention work continuously makes deleted space
  reusable instead of waiting for PostgreSQL's impractical default 20 percent
  dead-row threshold.
- Added janitor backpressure while PostgreSQL vacuums either large cache table,
  allowing page reuse and statistics maintenance to finish without competing
  with user requests for database connections and storage I/O; the probe uses
  PostgreSQL's maintenance lock visible to the restricted application role and
  yields conservatively when database load prevents a definitive answer.
- Added a bounded, unique continuation lane for old remote objects, Tombstones,
  and stale actors so retention backlogs converge without waiting for one small
  hourly batch, while yielding to both the orphan-activity sweep and PostgreSQL
  maintenance.
- Fixed the hourly root retention job so it also defers old-object, Tombstone,
  and stale-actor scans while an orphan-activity sweep is active, preventing
  retrying root jobs from holding database connections until their worker
  timeout while the bounded continuation lane was making progress.
- Reworked remote-cache retention into a self-healing janitor: newly pruned
  objects now shed safely detachable remote activity envelopes, historical
  orphans are removed in restart-safe bounded batches with persistent progress,
  local bookmarks, notifications, reports, replies, quotes, and interactions
  remain protected, and old remote Tombstones expire on a longer safety window.
- Increased recurring remote-post cleanup throughput and cadence, added compact
  cursor indexes for orphan activities and Tombstones, and retained periodic
  full sweeps so one-time cleanup gaps cannot silently regrow indefinitely;
  orphan cleanup runs before expensive object-protection checks so a slow
  remote-cache query cannot starve the bounded recovery lane, and local
  reply/quote/activity protection is resolved once per indexed candidate set
  rather than repeated as a correlated scan for every historical row. Added
  the missing `quoteUri` lookup index so both quote field spellings retain the
  same protection without a full object-table scan, and kept cleanup pages
  deliberately small so cold multi-year databases self-throttle instead of
  monopolizing a database connection.
- Added the Mastodon-compatible `/api/v1/trends/statuses` fallback so clients
  receive an empty collection instead of a route-level 404 until a
  moderation-safe trending-status ranker is explicitly enabled.
- Fixed authenticated ActivityPub inbox jobs so they use the configured
  ReceiverWorker timeout instead of carrying a stale 20-second per-job
  override that could abort valid slow federation deliveries.
- Fixed static status metadata rendering for older objects with an unspecified
  sensitive flag, so valid public notice pages render previews instead of
  returning HTTP 500.
- Prevented inline ActivityPub reply collection maps from being enumerated as
  key/value tuples and inserted as malformed remote-fetch jobs.
- Improved remote-cache janitor resilience by splitting candidate queries that
  exceed their database timeout, allowing smaller safe slices to continue
  instead of abandoning the full daily cleanup pass.
- Added an ordered partial index for stale remote-actor cleanup so the janitor
  no longer sorts and spills tens of millions of temporary blocks while
  selecting its small bounded actor batch.
- Requeued missing remote quote objects when a status is rendered, so a
  previously missed or discarded quote hydration job can repair the embedded
  quote asynchronously without blocking status requests or bypassing quote
  visibility checks.
- Treated empty quote-authorization state from older or foreign ActivityPub
  implementations as ordinary public quote behavior instead of hiding the
  quote as rejected.
- Extended the Oban janitor's persistent-error boundary to incoming
  federation jobs, so repeated remote HTTP 5xx responses from peers such as
  Lemmy and snac receive the same bounded retry treatment as outbound
  deliveries instead of consuming the full retry budget indefinitely.
- Added a compiled-application artifact check to source promotion so a
  missing `pleroma.app` stops activation before systemd can enter a restart
  loop.
- Reduced source-promotion backup scope so historical backup trees, build and
  dependency caches, uploads, and server-local instance state are not copied
  into every new rollback archive.
- Restored the shipped Pleroma fallback avatar and header assets so legacy
  `/images/avi.png` and `/images/banner.png` account URLs resolve instead of
  producing browser 404s when the frontend receives them from an API payload.
- Added the Mastodon v2 `configuration.urls.streaming` field while retaining
  the existing top-level streaming URL alias, allowing current frontends to
  discover authenticated WebSocket streaming without v1 fallback assumptions.

### Security

- Audited all 47 published Mastodon CVEs and Pleroma CVE-2023-5588 against
  Unfathomably's corresponding code paths, with source-level dispositions and
  regression evidence in `docs/SECURITY_CVE_AUDIT_2023_2026.md`.
- Hardened ActivityPub, FASP, WebFinger, rich-media, and reverse-proxy requests
  against SSRF by validating all resolved addresses, rejecting special IPv4
  and IPv6 transition ranges, and pinning connections while retaining TLS
  hostname checks.
- Hardened OAuth and streaming lifecycles so expired or deleted tokens,
  destroyed applications, password resets, and inactive users cannot retain a
  live stream, and applied anonymous-federation restrictions to hashtag streams.
- Prevented LDAP options from disabling TLS verification, bounded remote polls
  and local lists, added destination confirmation throttling, and rejected
  percent-routed email addresses.
- Added a signed-release FFmpeg installer for CVE-2026-8461 so deployments can
  use fixed FFmpeg 6.1.6 while affected distribution packages remain pending.

### Added

- Advertised explicit `native_federation` and `quote_post_listing` instance
  capabilities so compatible frontends can expose specialized workflows and
  quote listings without guessing from the backend software name.
- Added a release-gated selective-protocol smoke contract covering AT Protocol,
  Nostr, Diaspora, dedicated Tor onion routing, and the corresponding frontend
  account-linking and protocol-identity presentation.
- Updated the federation smoke suite to derive its Elixir image from the
  repository's OTP 29 toolchain, rebuild stale labelled images, honor both
  supported image overrides consistently, verify BE/FE version alignment, and
  install the JSON and Python tooling required by current adapters.
- Added a consolidated optional-feature enablement guide covering AT Protocol
  and Bluesky account linking, Nostr identity and relay setup, Diaspora routes,
  Tor client-only fetching and hidden-service entrances, Worlds discovery,
  RSS sources, translation, Meilisearch, VAPID web push, FASP approvals, secret
  handling, reverse-proxy requirements, and operational verification.
- Replaced the legacy global Tor proxy and CSP-disable instructions with a
  fail-closed client-only onion adapter procedure and a separate, non-relay
  hidden-service entrance guide.
- Added opt-in Tor v3 onion-service federation through a loopback-only SOCKS5
  client, with address checksum validation, isolated bounded HTTP capacity, and
  fail-closed handling that prevents onion names from leaking to ordinary DNS.

### Fixed
- Restored live local media after an ad hoc source deployment deleted the upload
  tree, moved uploads outside the application checkout, and strengthened the
  supported source-promotion path with independent rsync receiver protection.
- Fixed extension-neutral local media such as legacy `.blob` avatars so safe
  image, audio, and video signatures receive their real MIME type while unsafe
  content remains sandboxed as generic binary data.
- Added a permanent `/favicon.ico` compatibility redirect to the configured
  PNG favicon so conventional browser and crawler requests no longer receive
  the frontend application shell.

- Documented the frontend streaming repair: initial WebSocket upgrade failures
  now fall back to authenticated EventSource delivery, while top-of-list
  timelines reconcile without requiring a manual refresh.
- Fixed media-proxy failure caching so stale URL-only and failed HEAD entries
  cannot suppress healthy GET or ranged media requests, and made failed
  thumbnail generation fall back to the full proxied media instead of showing
  an unavailable placeholder for healthy remote avatars. Temporary image
  failure placeholders are now non-cacheable so an edge proxy cannot retain
  one as an account's avatar after the remote image recovers, with matching
  no-cache guards in the maintained nginx media-proxy examples.
- Fixed outbound HTTP authority handling after public-address pinning so Gun
  connects to the validated address while retaining the URI hostname for
  HTTP/1 `Host` and HTTP/2 `:authority`, preventing widespread `421 Misdirected
  Request` responses, missing avatars, and failed federation fetches on shared
  CDNs.
- Fixed StaticFE rendering for cached posts whose remote author cannot be
  resolved, using a minimal remote-author placeholder instead of returning an
  HTTP 500 for the entire notice thread.
- Recovered stale frontend sessions whose older Vite preload runtime requested
  nested `/packs/js/packs/js/` or `/packs/js/packs/assets/` paths, allowing the
  existing content-hashed asset to load instead of triggering navigation errors.
- Fixed WebFinger discovery for actor URLs with bracketed IPv6 hosts and
  non-default ports by encoding IPv6 brackets safely inside resource queries.
- Added a strict release-engineering gate covering dependency advisories and
  freshness, warning-free compilation, formatting, strict Credo, isolated
  test batches, documentation warnings, and security regression checks.
- Made ExDoc generation warning-clean by fixing malformed local markup, giving
  the README a stable documentation route, and explicitly baselining only
  legacy deployed-guide and private/external API references.
- Stopped the configuration documentation task from booting the database and
  background workers, and made strict documentation builds clear stale output
  before rendering so old page-name collisions cannot poison a release gate.
- Updated test configuration helpers and call sites to use unambiguous per-key
  section overrides instead of the deprecated whole-section keyword form.
- Made the isolated release test matrix resumable from an exact numbered batch
  without changing its deterministic file ordering or default full-suite run.
- Fixed event-capacity API handling so full events return a useful client error
  for both direct joins and participation approvals instead of a generic error
  or controller exception.
- Hardened post-archive imports by rejecting unsafe ZIP paths before extraction
  can silently skip them and incorrectly mark the import complete.
- Preserved bounded standard oEmbed cache, version, media, and thumbnail
  dimensions, including numeric strings emitted by otherwise compatible media
  providers, while continuing to discard unknown nested metadata.
- Documented unauthenticated account-credential and alias failures as 401
  responses in OpenAPI so generated clients match the hardened OAuth pipeline.
- Made test teardown drain late-registered streamer workers before SQL sandbox
  ownership ends, removing orphaned renderer queries and database disconnect
  noise without changing streaming concurrency.
- Fixed ActivityPub advisory-lock queries that nested repository timeout
  options, and fixed outbox next-page links that were calculated from the
  rendered collection's reversed order and could repeat the first page.
- Fixed Ed25519 verification for legacy and RFC 9421-style HTTP signatures by
  passing the signed message and signature to OTP crypto in the required order.
- Normalized pinned-status timestamps before storing them in JSON-backed user
  maps so fresh writes and reloaded users expose the same stable string type.

- Fixed known remote-handle resolution so cached actors are used before an
  alias lookup or new WebFinger request, keeping mentions functional while a
  previously discovered peer is unavailable.
- Made `mix pleroma.user rm` distinguish a missing local account from a
  downstream delete-pipeline failure so operators receive an actionable error.
- Made the backend release gate run explicit test-file batches serially because
  the suite exercises shared Application configuration and process-wide caches,
  removing parallel state failures while bounding compiled-test memory.
- Strengthened the backend release gate with locked and unused dependency
  checks, vendored dependency security auditing, warning-free compilation,
  formatting, high-signal Credo checks, the full test suite, and strict ExDoc
  generation.
- Added regression coverage proving the vendored Gun and cowlib request-header,
  structured-header, and cookie injection protections covered by narrowly
  documented advisory exceptions.
- Fixed stale test assumptions around capability configuration, MRF defaults,
  push truncation, compile-time module requirements, and Oban test helpers.
- Fixed the ExDoc output collision with its reserved search page and completed
  structured logger metadata for memory and AT Protocol bridge events.
- Fixed local group Announce retries so they use the existing deterministic
  activity ID derivation instead of producing parallel federation activities.
- Restored the Mastodon v2 instance `urls` object at its required top-level
  location instead of nesting it inside `configuration`.
- Split anonymous local and federated timeline and streaming capabilities from
  the broad native-federation flag so clients follow the effective access
  policy instead of assuming that every Unfathomably instance is public.
- Fixed instance metadata to report the deployed Unfathomably FE 3.5.0 release
  instead of the stale 3.4.0 frontend version.
- Hardened frontend fallback routing so PHP, CGI, and other executable
  web-shell probes return a real 404 instead of receiving the single-page app
  shell, including nested script paths and common WordPress probe roots.
- Made Nostr mirror provisioning conflict-safe when concurrent relay events
  discover the same actor, preventing a harmless database race from retrying
  an otherwise successful ingest job.
- Scoped reverse-proxy failure caching by HTTP method so a transient failed
  media `HEAD` probe cannot suppress a valid video `GET`, and added a short
  cooldown for repeatedly failing optional actor collections.
- Fixed Lemmy-style link posts whose ActivityPub `Link` destination is nested
  under an attachment `url` array, rendering them as link-preview cards with
  their title and image instead of unknown HTML media downloads.
- Fixed Nostr projection interoperability observed in Snort: media URLs now
  accompany NIP-92 `imeta`, replies to kind-1 notes use marked NIP-10 tags,
  ActivityPub-only reply targets use NIP-22 external scopes, and nested NIP-22
  replies preserve their original root scope.
- Fixed public Nostr replies, reactions, reposts, and deletes so recipient
  relays remain preferred while configured public relays provide durable
  fallback delivery when a selective relay declines or later drops an event.
- Fixed Nostr exports of locally authored plain-text and Markdown posts so
  source whitespace around mentions and links is preserved instead of being
  reconstructed from rendered ActivityPub HTML.
- Fixed linked AT Protocol publishing after access-token expiry by sending the
  no-input `com.atproto.server.refreshSession` procedure without an empty JSON
  request body, which standards-compliant PDS implementations reject.
- Fixed native AT Protocol publishing to use deterministic, lexicon-valid TID
  record keys instead of prefixed hash keys rejected by compliant PDS
  implementations for posts, follows, reactions, and reposts.
- Fixed ordinary local status creation to enqueue AT Protocol and Diaspora
  exporters after commit, matching the existing common ActivityPub pipeline
  instead of silently queuing only Nostr publication.
- Fixed AT Protocol reaction export by mapping local emoji reactions to
  Bluesky Likes and securely recovering aged-out strong references from
  embedded ATProto provenance only when the post DID matches its projection.
- Fixed selective AT Protocol publishing so explicitly addressed Bluesky
  projection accounts become native mention facets even when the stored local
  object predates outgoing Mention-tag reconstruction, while preserving the
  authored plain-text spacing around formatter-generated mention markup.
- Kept Oban janitor uniqueness effective for suspended jobs and removed an
  unused native-discovery function default so current Elixir and Oban builds
  remain warning-clean in Unfathomably-owned source.

## [3.5.0] - 2026-08-12

### Added

- Added a bounded local-user Nostr bootstrap task that repairs missing profiles, NIP-65 relay lists, and a small sample of existing public posts without creating ActivityPub activities or exporting private content.
- Added durable BookWyrm-style reading lifecycle tracking to personal book
  shelves, including started and finished dates exposed through the book shelf
  API.
- Added public account Worlds participation and book-shelf endpoints so clients
  can show only the specialized profile tabs an account actually uses.
- Added on-demand local AT Protocol identity provisioning with standards-valid
  handles below `social.fbxl.net`, encrypted publishing sessions, and a bounded
  PDS deployment that stores only opted-in local repositories. Remote Bluesky
  reads remain selective and no relay, AppView, or full-network mirror is run.
- Advertised FEP-3b86 Follow and Create activity intents through WebFinger so
  compatible clients can open the existing remote-interaction and share
  workflows instead of requiring manual actor or object URL copying.
- Advertised tested RFC 9421 HTTP Message Signature support on local actors and
  the instance service actor through FEP-844e capability discovery.
- Added PieFed-compatible `/activitypub/externalInteraction` handling and
  advertised `web+ap:` support through the generated browser manifest, while
  recording remote `410 Gone` responses so future federation deliveries stop
  targeting deliberately retired servers.
- Marked machine-facing API and ActivityPub responses with `X-Robots-Tag:
  noindex` so search engines prefer human-facing profile and status pages over
  duplicate JSON endpoints.
- Advertised the instance ActivityPub `Application` actor from
  `/.well-known/nodeinfo` using the FEP-2677 relation so compatible event and
  relay software can discover the existing service actor without a hard-coded
  path.
- Added Mastodon-compatible About, Privacy Policy, and Terms URL fields to the
  v2 instance API, advertising only destinations the installation actually
  serves.
- Added Manyfold-compatible object-level `indexable` and `discoverable` hints
  for public locally authored 3D models while explicitly opting quieter models
  out of catalogue discovery.
- Added validated catalogue actions for received BookWyrm books, including
  Open Library, Inventaire, Finna, LibraryThing, Goodreads, Wikidata, VIAF,
  and BnF identifiers without making remote catalogue requests at render time.
- Preferred JRD JSON for outgoing WebFinger requests while retaining JSON and
  lower-priority XRD XML compatibility for legacy servers.
- Added bounded FEP-f228 reply discovery through same-origin `contextHistory`
  collections so compatible Mitra conversations can expose remote replies.
- Added OAuth 2.0 PKCE support for authorization-code grants, including bounded
  `plain` and `S256` challenges that survive login and MFA and are checked
  before one-time codes are consumed.
- Added support for GoToSocial's unauthenticated-web visibility actor hints so
  remote public and quiet-public profile posts honor explicit privacy choices
  before pagination without changing authenticated timelines.
- Added FEP-c180 Problem Details responses for ActivityPub endpoint errors while
  preserving structured metadata and `410 Gone` Tombstone representations.
- Centralized security-sensitive URL-safe token generation behind named,
  allocation-bounded entropy levels and migrated OAuth, password-reset,
  confirmation, invitation, and archive identifiers to the shared policy.
- Added a hybrid authorized-fetch mode that exposes only local actor keys and
  delivery routes to unsigned requests, allowing peers to bootstrap signed
  federation without exposing profile data, posts, or collections.
- Hardened OpenGraph and Twitter-card privacy for sensitive posts so external
  unfurlers receive only the sanitized content warning, or a neutral fallback,
  unless the operator explicitly enables NSFW unfurls.
- Added a reproducible patch-level audit ledger for the 2025 commit history of
  platforms in the wide federation matrix, plus the official Nostr NIPs,
  recording reviewed candidates, implemented lessons, explicit no-change
  dispositions, and remaining coverage in
  `docs/UPSTREAM_FEDERATION_ECOSYSTEM_AUDIT_2025.md`.
- Added bounded native metadata for BookWyrm `Series` and `SeriesBook`,
  Funkwhale `Playlist` and `PlaylistTrack`, and ActivityPods/Solid Shape Tree
  relationships so these 2025 ecosystem additions remain discoverable and
  presentable without retaining unbounded remote structures.
- Added standards-shaped RFC 9421 `Accept-Signature` negotiation for
  ActivityPub inboxes, including exact body-digest coverage and a bounded
  per-authority preference cache so cooperating peers can use the modern
  signature format directly on later deliveries.
- Added a complete 2026 commit audit across Mobilizon, Fedify, Ghost
  ActivityPub, BookWyrm, WordPress ActivityPub, Bonfire, Manyfold, NeoDB,
  Flohmarkt, Wanderer, Takahē, snac2, Hubzilla, Streams, and experimental
  Forgejo federation, with explicit upstream cursors and dispositions.
- Advertised tested RFC 9421 HTTP Message Signature support through FEP-844e
  Link capabilities on local actor generators and service actors, improving
  format discovery without relying on software-version guesses.
- Added a focused audit of GoToSocial's 2026 changes, with an explicit
  upstream cursor and dispositions for interaction authorization, remote poll,
  backfill surfacing, relay, media, and federation error-handling lessons.
- Added a focused audit of NodeBB's 2026 changes, with an explicit upstream
  cursor and dispositions for portable ActivityPub, security, retention, and
  pagination lessons.
- Added an opt-in, server-side FediBuzz discovery connector that consumes the
  public event stream, accepts only posts matching locally followed actors or
  hashtags, and routes canonical objects through the normal ActivityPub fetch,
  validation, visibility, blocking, and MRF pipeline.
- Added the publisher half of FEP-2345 `fediverse:creator` attribution for
  local status pages, including local actor `attributionDomains` authorization
  so compatible link-preview consumers can verify the claimed creator.
- Added fast Mastodon-compatible `/context/ancestors` and
  `/context/descendants` status endpoints with bounded ascending keyset
  pagination, visibility filtering, continuation Link headers, and no
  synchronous remote-reply fetch.
- Added bounded, signature-checked discovery for active NIP-29 relay groups and
  NIP-72 moderated communities, including moderator approval verification and
  safe projection of approved embedded posts.
- Added an activity-ranked Nostr community catalogue that records recent post
  counts, distinct authors, and last activity instead of treating historical
  membership totals as evidence that a group is alive.
- Added server-side NIP-17 private chats using NIP-44 encryption and NIP-59
  gift wraps, including bounded private-message relay discovery, local sent
  copies, missed-message subscriptions, safe projection into normal chat
  activities, and explicit refusal to expose unencrypted chat attachments.
- Added NIP-38 live profile statuses and NIP-58 profile badges to the native
  Nostr bridge. Public ActivityPub Listen activities now publish expiring music
  statuses, remote status and user-selected badge references appear as bounded
  account presentation data, local visible `badge:` tags publish portable badge
  definitions and selections, and remote awards never confer local roles,
  verification, or moderation authority.
- Added safe NIP-21 and NIP-27 reference interoperability so known Nostr
  profiles and events become usable local links on inbound posts, explicit
  ActivityPub mentions become portable `nostr:nprofile` references with
  matching `p` tags, mapped post links become `nostr:nevent` references, and
  private-key `nsec` identifiers remain excluded.
- Added bounded NIP-52 calendar-event and NIP-53 live-activity translation to
  the server-side Nostr bridge. Scheduled and live entries now use native
  ActivityPub Event rendering, including times, locations, banners, stream and
  recording links, accepted RSVP joins, and threaded live-chat projections,
  while unsupported meeting-space presence remains outside the advertised
  bridge behavior.
- Added bounded NIP-51 public simple-group lists, NIP-56 report translation,
  and NIP-88 polls and votes to the server-side Nostr bridge. Group membership
  changes now refresh portable relay-aware lists, locally actionable reports
  reuse the normal moderation queue without automatic enforcement, and poll
  interoperability reuses the existing ActivityPub poll limits and vote path.
- Added end-to-end Nostr compatibility for content warnings, event expiration,
  protected-event redistribution boundaries, external content identifiers, and
  outbound media metadata, and now accurately advertise the existing thread,
  long-form, custom-emoji, and external-identity behavior through NIP-11.
- Added NIP-19, NIP-24, NIP-30, NIP-39, and NIP-65 profile parity to the
  server-side Nostr bridge: local ActivityPub profile edits now publish
  portable relay-aware identities, birthdays, bot state, websites, Lightning
  addresses, and custom emoji immediately, while verified incoming events
  populate ordinary account presentation without fabricating identity-proof
  verification.
- Added a complete beginner-oriented epic, story, and acceptance catalogue for
  all 16 Worlds families, including explicit knowledge boundaries, safe source
  handoffs, non-mutating browser evidence, and implementation ownership across
  the frontend and backend.
- Added bounded, server-brokered NeoDB catalogue lookup for Culture authoring so
  users can select a federatable cultural work without contacting remote
  providers directly from the browser.
- Added authenticated Worlds object authoring for books, software tickets,
  3D models, marketplace offers, games, routes, culture, coordination, and
  publishing through fixed server-side ActivityPub templates. Locally authored
  resource and process objects can participate in the Worlds timeline without
  allowing remote objects to opt themselves into ordinary timelines.

### Changed
- Updated the ForgeFed compatibility boundary to stock Forgejo 16.0.3 and
  stopped reporting its reproducible software-allowlist rejection as a
  federation success. The lane now emits an explicit failed native-workflow
  result until repositories and issues can cross into both applications.

- Reduced federation delivery-health write pressure by persisting successful
  inbox health only when a host or endpoint actually transitions to healthy,
  while retaining first-success, recovery, and new-endpoint observations.
- Extended untouched remote-group discussion retention to two years when a
  local user follows the group, while preserving the shorter configurable
  cleanup horizon for incidental, unfollowed group traffic.
- Moved uncached quote hydration out of incoming federation requests and into
  the deduplicated remote-fetch queue, retaining the normalized quote URL while
  the original object is unavailable and reconciling quote authorization and
  counters after hydration.
- Added bounded automated-source pacing for RSS refreshes and FediBuzz
  discovery, including per-source reservations, a global discovery budget,
  and per-remote-host fetch spacing.
- Updated the remaining compatible direct dependency lines, including Oban,
  Tesla, ExMachina, libsecp256k1, and mdex_native, while retaining only
  constraints required by the current HTTP/3 and WebTransport stack.

### Fixed

- Added security-bounded HTML canonical discovery for remote object actions so
  Lemmy-family reactions referencing alternate frontends resolve to the real
  ActivityPub object, retain canonical interaction state, and still pass the
  normal URL, MRF, containment, origin, and object-validation checks.
- Fixed verified incoming ActivityPub deliveries carrying preserved HTTP
  headers being mistaken for legacy failed-signature retries and cancelled;
  legacy retry detection now requires the complete saved request envelope.
- Implemented finalized ActivityPub FEP gaps for structural quoted-object
  Links, safe RSA Multikey actor publication, deployment-gated signed follower
  collection synchronization, and owner-confirmed appendable wall collections.
- Added a concurrent partial index for confirmed appendable collection
  memberships so empty and populated walls stay responsive on large object
  tables without indexing unconfirmed remote target claims.
- Fixed unsigned follower-synchronization and unavailable appendable-collection
  requests so they return normal not-found responses instead of violating the
  Phoenix controller contract and producing HTTP 500.
- Preserved the Ibis Delete compatibility fallback because peers do not yet
  advertise an equivalent protocol capability; presentation-only platform
  classification remains separate from federation wire behavior.
- Fixed the shared `/relay` endpoint so ActivityPub actor requests reach an
  `Application` relay actor while Nostr WebSocket and NIP-11 requests retain
  their existing behavior, and normalized other internal service actors away
  from the user schema's `Person` default.
- Added finalized FEP-d556 server-actor discovery for exact server-prefix
  WebFinger requests and a FEP-67ff root federation capability manifest.
- Audited every currently finalized FEP, documenting complete, partial, and
  deferred support plus the prioritized interoperability roadmap.
- Completed FEP-7aa9 actor-feature consent by accepting directly signed
  actorless `FeatureRequest` activities, persisting idempotent collection
  authorizations, returning dereferenceable authorization documents, and
  rejecting requests when the local actor is not discoverable.
- Fixed the inbox guard activity allowlist so supported `QuoteRequest`
  activities reach the existing quote-consent pipeline instead of being
  acknowledged as unknown federation traffic.
- Audited 960 commits across the 47-target federation matrix for the seven-day
  window ending 2026-08-12, recording portable lessons and explicit
  already-covered or non-portable dispositions.
- Replaced OTP's Linux system-memory alarm, which treated reclaimable page
  cache as unavailable, with a supervised available-memory monitor whose
  configurable set and clear thresholds use hysteresis to report real pressure
  without producing a false alarm after every application start.
- Added a partial local-activity context index so conservative remote-post
  cleanup can preserve locally touched threads without repeatedly scanning the
  full federation activity table or exhausting its database checkout timeout.
- Kept valid signed Nostr text events with empty, non-media bodies in the
  native event store without repeatedly attempting an impossible ActivityPub
  status projection during profile backfills.
- Added public WebSocket fanout for `Listen` activities, including remote,
  hashtag, and media topics, so Funkwhale-style listening entries can update
  live Worlds and media views without a reload.
- Classified ActivityPub object and collection containment mismatches with
  explicit terminal reasons so deterministic identity and origin failures no
  longer retry as opaque remote-fetch errors.
- Added standards-compliant AT Protocol OAuth account linking with PKCE, PAR,
  DPoP, one-use bounded state, protected-resource and issuer rebinding, encrypted
  session secrets, and least-privilege repository and blob permissions while
  retaining app passwords as a fallback.
- Added bounded AT Protocol image and video blob uploads for explicitly
  published local attachments, with content and size validation, fallback
  links for unsupported media, and no relay or firehose ingestion.
- Hardened native AT Protocol identity resolution with DID-document binding,
  bidirectional handle verification, typed origin-only PDS discovery, strict
  blessed DID/NSID/record-key/AT-URI validation, bounded identity caching, and
  IPv4-mapped IPv6, transition-address, path-based did:web, and future-time
  rejection.
- Made selective Bluesky ingestion resilient to malformed records without
  abandoning a whole author feed, preserved retryable AppView failures,
  refreshed changed projections by CID, removed confirmed deleted projections,
  kept durable retention source/local state from being downgraded, and selected
  reassigned handles deterministically.
- Made outbound AT repository writes idempotent with deterministic record keys
  and putRecord, synchronized edits and mapping cleanup after deletes, retried
  XRPC 400 ExpiredToken/InvalidToken sessions while keeping refreshed sessions
  bound to the original DID, and stopped replies with no native parent from
  being misrepresented as unrelated root posts.
- Added standards-correct Bluesky URL and hashtag facets, boundary-safe mention
  rewriting, and ASCII-stable Unicode mention-boundary handling.
- Treated DIDs rather than mutable handles as the durable identity of linked AT
  Protocol accounts, while retaining indexed handle lookup and deterministic
  Bridgy identity-field precedence.
- Kept Diaspora and ActivityPub visibility boundaries aligned by rejecting
  non-public status messages on the public Diaspora endpoint, declining
  encrypted aspect-scoped posts until their audience can be represented
  locally, and preventing non-public ActivityPub posts from entering the
  public Diaspora publisher.
- Completed the native Diaspora bridge with actor- and root-aware delivery,
  independently retryable per-pod jobs, retryable encrypted contact delivery,
  bounded hCard key-rotation recovery, public profile synchronization, safe
  profile media handling, and no-destination record suppression.
- Replaced the web-of-trust-gated Nostr relay after it rejected otherwise valid new local identities, and added a metadata refresh mode so relay-policy changes can be announced for existing users without replaying their posts.
- Fixed Nostr profile bootstrap after relay-policy changes so a new NIP-65 relay list is fanned out to every configured discovery relay rather than only the newly added relay.
- Exported ordinary public local posts as Nostr kind-1 notes while preserving
  direct, followers-only, local-only, chat, and explicit opt-out boundaries.
- Replaced fire-and-forget Nostr WebSocket publication with one durable,
  acknowledgement-aware Oban delivery per event and relay, including bounded
  retry for temporary relay failures and terminal policy rejection handling.
- Fixed NIP-29 group event delivery so group-tagged events use configured group
  relays instead of being confined to the local relay.
- Fixed local NIP-65 relay-list events so they advertise the external relays
  where local actor events are actually published, and added conservative
  public relay.nostr.com, nostr.mom, and Primal relay defaults.
- Unified reply ancestry for ActivityPub, Nostr, ATProto, and diaspora* so
  bridge-projected comments receive the normal replied-to display and complete
  thread contexts, including NIP-22 parent tags and parents projected after
  their replies.
- Made native discovery and Meilisearch authorize the activities they return,
  preventing a matching identifier or search hit from bypassing the final
  per-user visibility decision.
- Added stable current-status and exact-revision identities to native discovery,
  selected canonical Create envelopes deterministically, and deduplicated
  repeated object envelopes from status contexts, including duplicate roots.
- Balanced merged Worlds discovery pages across distinct actors, channels, and
  source hosts, exposed bounded language/participant metadata, and honored an
  explicit preferred discovery language without displacing chronological
  relevance within each class.
- Bounded each Oban janitor mutation batch, prevented overlapping hourly cleanup
  cycles, limited historical duplicate repair work, and logged one semantic
  cleanup summary when a cycle changes rows or encounters a failed step.
- Normalized native book comments around their canonical book URL through both
  BookWyrm's `inReplyToBook` relationship and ordinary ActivityPub
  `inReplyTo`/`context`, while keeping reviews as independent posts.
- Accepted remote object updates from actors retained in both the stored and
  incoming multi-valued ownership sets, supporting PeerTube account/channel
  video ownership without allowing an incoming update to claim a new owner.
- Reported attempts to update deleted ActivityPub objects as Tombstone
  resurrection attempts instead of misleading actor-ownership failures.
- Stopped retrying local relay wrapping for public activities other than
  `Create`, which the relay actor intentionally does not implement.
- Preserved Bluesky facet mentions and signed Nostr `p`-tag account references
  as ordinary linked ActivityPub mentions, displayed them with recognizable
  native handles, and added bounded repair paths for existing projections.
- Classified locally hosted Nostr, ATProto, and diaspora* projections as
  remote in local timelines and admin account filters, including a migration
  that repairs existing projected activities.
- Clarified remote collection diagnostics so transport failures are no longer
  mislabeled as JSON decoding failures, preserving useful federation signal.
- Fixed authenticated WebSocket crashes when legacy or malformed streamed
  activities have no actor URI by safely filtering those activities.
- Fixed Mastodon poll updates whose plain-text option labels contain Unicode
  emoji, while continuing to reject actual HTML markup in poll choices.
- Collapsed synchronized ActivityPub outbox-root count requests through a
  short visibility-aware cache so discovery bursts cannot exhaust the database
  pool while collection pages remain exact and uncached.
- Fixed outbound HTTP 5xx delivery handling to record host failure backoff, so
  a failed peer snoozes queued fanout instead of making every delivery probe it.
- Added a validated native-family filter to account status timelines so profile
  Worlds tabs reuse normal local post rendering and visibility enforcement.
- Added a concurrent actor/native-family object index so complete historical
  profile Worlds participation summaries avoid full cached-object scans.
- Kept malformed RSS, Atom, and federation XML discovery candidates from
  emitting xmerl fatal-error noise after their callers had already handled the
  parse failure, and staggered remote-post cleanup away from the busy 04:00
  cron boundary after a live database checkout timeout.
- Kept Worlds book-library add, move, progress, and remove operations out of
  timelines and notifications while preserving public BookWyrm-compatible
  shelf collections and explicit review publishing.
- Updated Hackney to 4.7.2, normalized recently added federation source,
  migration, and test formatting, and registered new federation logger
  metadata keys with both configured logger backends.
- Preserved book titles, authors, covers, ISBNs, and progress when clients move
  an existing book with a partial shelf update.
- Kept successful media-proxy size-limit fallbacks at debug severity instead
  of logging an application error when oversized remote media is safely
  replaced by the local placeholder.
- Made Funkwhale actor rendering tests explicitly enable federation and updated
  unread-notification fixtures to represent distinct events under the new
  user/activity uniqueness invariant.
- Restored the identity-proof compatibility endpoint's factory-backed
  regression test so clean test compilation exercises persisted proofs.
- Removed warning-backed unreachable paths in accepted-answer validation,
  deferred collection counts, account native metadata, and status edits while
  preserving their explicit error contracts and background-refresh behavior.
- Added the missing OpenAPI contracts for moderator-reply distinguish and
  undistinguish routes so API schema generation no longer fails during clean
  compilation, and regrouped ActivityPub collection render clauses.
- Fixed migration ordering for simultaneous notification-integrity and
  federation-delivery tracking changes, completed suspended-state Oban
  uniqueness, and removed unreachable worker clauses that hid real validation
  signal under current Elixir and Oban.
- Updated remote reply and collection traversal for the contained prefetched
  object's three-element return shape, restoring context, parent, and paged
  reply discovery without bypassing canonical fetch validation.
- Restored explicit repository and constants-macro bindings in event capacity,
  interaction policy, actor rendering, validation, and ActivityPub metadata
  paths, and cleaned stale notification and account rendering bindings.
- Restored stable status-render cache keys for current content and summaries by
  deriving their chronological position from bounded object history, with a
  safe zero fallback for malformed legacy history.
- Fixed local-reference resolution under current Elixir by moving dynamic URL
  membership checks out of guards, and removed a duplicate create-status quote
  policy schema that silently replaced the documented creation default.
- Restored the ActivityPub BCC publisher's nested delivery loop and federated
  collection removal control flow so both paths compile and preserve their
  fail-fast error handling.
- Fixed a malformed poll-option default argument and cleaned warning-backed
  defects in accepted-answer publishing, aggregate Feed membership, native
  ISBN validation, quote-link recognition, and Nostr maintenance tasks.
- Updated Phoenix, Phoenix LiveView, and Postgrex to patched releases after
  Hex advisory checks identified the previous locks as vulnerable.
- Fixed remote-target curation re-enablement on current Ecto by preventing the
  imported query `update/2` macro from intercepting the curation module's own
  persistence function.
- Exposed backend-verified FEP-c390 identity statements in public Mastodon
  account metadata so profile clients do not need privileged secondary
  requests to present them.
- Prevented unverified FEP-c390 identity statements from surviving as opaque
  actor extensions, so only statements accepted by the bounded cryptographic
  verification pipeline can be stored or re-emitted.
- Added bounded FEP-c390 remote identity-proof verification using the W3C
  `eddsa-jcs-2022` algorithm, actor/DID binding checks, persistent original
  statements, ActivityPub actor re-emission, and the account identity-proofs
  API instead of its former empty stub response.
- Bound prefetched ActivityPub objects to the exact URL that passed the normal
  fetch and containment pipeline, and tightened canonical permalink aliases to
  explicit document metadata or an authoritative HTTP redirect instead of a
  permissive path-name heuristic.
- Added bounded ActivityPub request counters and latency distributions labeled
  only by code-defined route, method, and response class, avoiding actor, IP,
  host, body, query, and full-URL cardinality or adjacent-pipeline duplication.
- Added bounded, cache-only canonical link localization so known actor and
  visible object references in sanitized status HTML open through local FE
  routes without changing stored content or fetching arbitrary links.
- Added administrator-managed remote Group curation with safe actor
  resolution, duplicate-safe reversible storage, explicit ordering, and
  priority placement in ordinary Worlds community discovery.
- Made local Group Announce identifiers deterministic and propagated wrapped
  Delete and Undo creation or enqueue failures through the owning deletion
  pipeline, allowing retries to validate and requeue one canonical wrapper.
- Made automatic Follow and Join responses use deterministic local activity
  IDs, recover and requeue the exact stored response after a processing race,
  and fail the owning pipeline when durable federation insertion fails instead
  of creating duplicate Accept or Reject activities on retry.
- Unified the runtime ActivityPub disable switch across protocol routes,
  WebFinger and NodeInfo advertisements, actor and object fetch fallbacks,
  outgoing queue insertion, and queued AP workers while leaving cached remote
  content, RSS ingestion, and independently gated native bridges available.
- Made outgoing ActivityPub fanout observable and retryable by propagating
  publisher, inbox-job, relay, and forwarded-activity enqueue failures through
  the owning Oban worker, while deduplicating already-inserted delivery jobs.
- Made canonical ActivityPub actor IDs authoritative over inferred host-based
  handles, persisted verified WebFinger aliases separately with bounded
  revalidation, and prevented unverified actor documents from displacing an
  existing remote nickname.
- Made ordinary client replies inherit and reauthorize the parent post's
  canonical group audience, so remote group replies retain both object context
  and durable delivery even when the client does not submit a group-specific
  field, and copied that audience onto the outer Create envelope.
- Distinguished intentionally bounded remote collection results from incomplete
  page walks, preventing unavailable, malformed, or cross-origin continuation
  pages from publishing partial featured data or caching partial counts.
- Preserved bounded native Video attachment metadata while selecting a
  type-appropriate playable representation, retaining captions and alternate
  metadata instead of replacing the remote attachment set.
- Resolved relative HTML and Markdown source links against canonical object or
  instance URLs through parsed Floki and MDEx trees, and scrubbed outbound HTML
  source so portable federation does not preserve executable source markup.
- Added one bounded, cycle-safe remote collection reader for mixed inline and
  URL entries, and used it for featured-object and moderator-count refreshes so
  collection pages without `totalItems` no longer collapse silently to zero.
- Enforced remote moderator-only group posting restrictions before status
  creation and exposed role-aware `can_post` relationships so clients do not
  offer group composers that the destination will reject.
- Reconciled concurrent Create and Update deliveries at the object insertion
  boundary with the existing row-locking timestamp-aware updater, so a Create
  that wins insertion cannot discard a newer Update body and an older Update
  cannot overwrite newer stored content.
- Added a bounded, configurable post-follow outbox backfill worker that fetches
  only the remote actor's outbox root and first page, rechecks the active
  follow, and schedules same-origin canonical items through ordinary contained
  remote-fetch jobs with per-item spacing.
- Hardened remote media representation handling by bounding URL alternatives,
  filtering malformed and unsafe entries, selecting typed HTTP(S) media and
  page URLs, and rejecting unusable objects without `[nil]` attachment data.
- Made status edits reject quote-target mutation and incompatible poll/media
  replacements with clear client errors instead of reporting an internal
  server error.
- Allowed validated polls, media, and visible quotes to stand alone without a
  text body while continuing to reject submissions that have no meaningful
  content after poll and quote resolution.
- Added one sanitized visible fallback link to serialized local quote posts so
  peers that discard structured quote properties retain the quoted target,
  including quotes whose authored body is empty and only has a content warning.
- Made RichMedia previews fragment-aware through bounded exact-ID section
  extraction, while safely falling back to ordinary card metadata for missing,
  malformed, selector-shaped, or oversized fragments.
- Made specialized photograph discovery interaction permissions explicit and
  fail-closed when a remote object does not advertise reply, like, or announce
  support, while preserving whether each permission was actually declared.
- Fixed source-only ActivityPub posts, including private posts delivered to an
  authorized recipient, by safely formatting supported `source.content`
  representations when the peer supplies no rendered content.
- Normalized current Funkwhale artist `cover` metadata and the historical
  `attachment_cover` alias, including bounded generated cover URL maps, so
  received audio can fall back to artist artwork when track and album artwork
  are absent.
- Added authority-checked accepted-answer interoperability for question-style
  discussions, including PieFed `ChooseAnswer` and embedded Undo handling,
  one-answer-per-thread persistence, group-wrapped delivery, Mastodon API
  controls, and status metadata for native frontend presentation.
- Corrected protected API authentication semantics so absent or invalid bearer
  credentials return JSON 401 responses with a Bearer challenge, while valid
  tokens lacking required scopes continue to return 403.
- Added authority-backed Threadiverse distinguished comments: the validator
  preserves the wire property only for a known group actor or manager, the
  Mastodon status extension exposes it, and local moderators can federate
  distinction changes on their own group replies through dedicated endpoints.
- Scoped federated Flag delivery to remote community actors or explicitly known
  remote community moderators and, where needed, the reported actor's instance;
  sensitive reports now discard inherited public/follower audiences and
  deduplicate destinations by instance.
- Added an idempotent, normalized projection for PieFed-style aggregate Feed
  membership so signed Feed Add/Remove activities can curate community actors
  without creating account follows, changing pins, or trusting foreign
  collection targets, and surfaced the curated communities with Feed provenance
  through native group discovery. Feed actor refreshes now seed the projection
  from one bounded, same-origin following page in the existing background
  collection worker.
- Enforced bounded plaintext on every final Web Push title and body so remote
  group names, fallback notification types, and future formatters cannot leak
  HTML or oversized text into device notifications.
- Normalized bounded decimal and hexadecimal HTML numeric entities used by
  snac-style EmojiReact activities, but only when they decode to one valid
  Unicode emoji grapheme.
- Preserved remote attachment labels while consistently preferring nonblank
  ActivityStreams `summary` alt text in Mastodon API responses, RSS/Atom media
  descriptions, and Schema.org metadata.
- Prevented inherited Mention tags from generating irrelevant notifications on
  federated replies unless the mentioned actor is also present in the reply's
  ActivityPub audience, while retaining tag-only compatibility for top-level
  posts.
- Isolated malformed or historically orphaned ActivityPub outbox entries so
  one unrenderable item is skipped with bounded diagnostic metadata instead of
  returning a 500 for the complete collection page.
- Bounded failed-signature actor key refreshes with a durable freshness
  cooldown, preventing invalid inbox signatures from repeatedly forcing
  synchronous remote actor fetches while preserving key-rotation recovery.
- Excluded quote fallbacks, recipient affordances, and invisible URL fragments
  from generated group titles and native-object catalog text so transport
  compatibility markup is not presented as authored content.
- Rejected canonical localhost, private, link-local, documentation, multicast,
  and non-public literal addresses during federated URL and WebFinger target
  discovery, with production host resolution failing closed when no public
  address is available, including IPv4-compatible and IPv4-mapped IPv6 forms.
- Added shared page-budget and cycle state to remote reply and context
  collection traversal, preventing cyclic `first`, `current`, and `next` links
  from causing repeated network fetches while preserving mixed inline items and
  URL identifiers.
- Prevented federated target discovery from recursively probing the local
  endpoint, alternate WebFinger domain, or configured fetch-actor origin by
  comparing normalized schemes, hosts, and effective ports before network I/O.
- Hardened oEmbed ingestion so only bounded scalar card fields and reasonable
  dimensions reach storage, while hostile nested metadata is ignored without
  breaking the entire preview.
- Added flattened media width, height, and aspect metadata alongside
  `meta.original` for Mastodon-compatible attachment consumers.
- Prevented concurrent federation deliveries from persisting or streaming
  duplicate notifications for the same local user and exact activity, with a
  migration that safely merges historical duplicate rows before enforcing the
  database invariant.
- Added context-aware Mastodon filter results with exact matched text, corrected
  per-filter whole-word semantics, included content warnings in irreversible
  filtering, and reused active filters across each rendered page.
- Moved allowlisted remote emoji downloads out of incoming ActivityPub request
  processing into deduplicated background jobs that revalidate policy, retry
  transient failures, install files atomically, and refresh the emoji cache.
- Added complete Mastodon search pagination links that preserve the active
  query, resource type, account and capability filters, resolution mode, and
  offset for frontend and third-party API clients.
- Enforced local federation policy before creating replies, quotes, chats,
  likes, dislikes, reposts, and emoji reactions, preventing local interaction
  state from claiming success when either endpoint is defederated and the
  publisher would necessarily discard delivery.
- Tracked successful outbound object delivery so drafts, local-only posts, and
  failed publishes no longer emit misleading remote Deletes to peers that
  never received the object, while preserving conservative behavior for
  historical activities whose delivery state cannot be reconstructed.
- Preserved bounded attachment licensing metadata in Mastodon status responses,
  including common SPDX and license-reference shapes, alongside the existing
  media type, dimensions, description, and blurhash fields.
- Stopped the custom emoji API from returning entries with blank, malformed, or
  credential-bearing media locations, while retaining those loader records for
  operator diagnosis and reload instead of emitting broken client markup.
- Fixed Mastodon pagination links so short pages do not advertise false next
  cursors, full descending pages continue from their oldest item, empty pages
  remain header-free, and invalid limits resolve to bounded defaults.
- Centralized bounded HTTP media-type parsing for ActivityPub negotiation,
  object fetches, WebFinger, and rich media so valid lists and parameters work
  while malformed ranges and explicit `q=0` alternatives fail closed.
- Made Nostr media backfills deterministic and resumable with an indexed event
  scope, bounded batches, validated `--after-id` cursors, completion reporting,
  and exact continuation tokens for interrupted maintenance.
- Added asynchronous instance metadata discovery when a remote actor first
  establishes an accepted follow to a local account, so active new peers become
  classifiable without delaying or risking the follow transaction.
- Added regression coverage proving pending and rejected relationships cannot
  enter followed group, source, RSS refresh, or Worlds discovery surfaces.
- Enforced ActivityPub Lock across complete reply subtrees with bounded,
  cycle-safe ancestor checks, preserving local group-manager authority while
  rejecting ordinary local and remote replies and rendering descendants closed.
- Hardened HTML ActivityPub alternate discovery by resolving relative links
  against the final response URL, rejecting cross-origin, credential-bearing,
  fragment, oversized, and looping targets, and routing accepted alternates
  through the normal SSRF, redirect, MRF, and identifier-containment fetcher.
- Preserved the exact audience of followers-only and direct parents for local
  replies, and rejected incoming protected replies that widen that audience or
  reference a missing parent whose authorization cannot be established.
- Bounded local and incoming emoji reaction names by grapheme and byte length,
  normalized locally submitted poll choices to unique plain text before limits
  and storage, and rejected remote poll choices containing raw or escaped HTML.
- Centralized credential-safe URL rendering for logs and applied it to actor
  fetches, outbound federation, remote reply hydration, RSS ingestion, and rich
  media diagnostics so userinfo, signed queries, and fragments are not logged.
- Stopped internal and ActivityStreams `Application` actors from accumulating
  human follow, interaction, stream, and push notifications while preserving
  notification behavior for user-controlled `Service` bots.
- Added a bounded account-migration restart endpoint that reuses the latest
  stored Move, re-resolves and reauthorizes its destination, deduplicates
  delivery and follower-reconciliation jobs, preserves the original cooldown,
  and exposes the moved-to actor to the authenticated account owner.
- Accepted account archives with one enclosing export directory while
  rejecting path traversal, duplicate required files, and ambiguous roots;
  running imports now publish their total item count for meaningful client
  progress reporting.
- Completed the FEP-1b12 group activity authority verifier with compile-safe
  canonical type comparison, allowing cross-origin wrapped activities to be
  refetched and checked instead of leaving the verifier unavailable at runtime.
- Normalized multi-valued and embedded-ID ActivityPub `inReplyTo` values at
  ingress and during remote reply discovery, preserving threads from peers
  that publish more than one reply target representation.
- Recognized FlockXR 3D model attachments by their registered media type and
  `.flock` extension so federated model objects use the native model workflow.
- Routed server-side media preview work through the configured internal HTTP
  listener while retaining public HTTPS browser redirects, preventing local
  hairpin timeouts and persistent self-TLS connections during shutdown.
- Acknowledged remote featured-collection additions beyond the local pin
  authoring limit without mutating the bounded local view, preventing permanent
  remote pin-limit failures from retrying as generic transaction rollbacks.
- Accepted bounded NIP-31 `alt` and NIP-89 `client` metadata on NIP-17 relay
  lists, accepted bounded Unicode NIP-58 badge identifiers, and retained large
  valid remote badge selections while resolving and displaying only the first
  eight entries. Control characters and malformed badge references remain
  rejected.
- Accepted bounded large NIP-29 administrator and member lists so followed
  Nostr communities with more than 128 identities can synchronize their signed
  group state without weakening the smaller limit applied to ordinary events.
- Applied the NIP-01 lowest-event-ID tie-break to equally dated replaceable
  events during both storage and query deduplication, preventing relay arrival
  order from oscillating group membership and other replaceable state.
- Replaced quote-forwarding and post-hydration scans with the existing indexed
  JSONB quote-target lookup, preventing ordinary remote Update and Delete
  activities from exhausting database connections while preserving validation
  that a matching local Create activity exists.
- Restored GoToSocial unauthenticated-web visibility normalization in account
  status queries so remote profile timelines cannot fail when those actor
  extensions are present.
- Serialized native-object lifecycle transitions and made repeated state changes
  idempotent so concurrent or duplicate requests cannot publish redundant
  ActivityPub Update activities.
- Improved NodeInfo 2.1 interoperability by publishing the software homepage,
  advertising both legacy HTTP and current HTTPS schema relation aliases, and
  adding bounded public cache headers for discovery and metadata responses.
- Kept retried ActivityPub Follow activities idempotent at the notification
  layer without loading a user's full notification history, while still
  emitting a fresh Accept activity to repair remote relationship state.
- Honored explicit ActivityPub `indexable: false` and `discoverable: false`
  object-level preferences in full-text search indexing, extending the existing
  FEP-5feb actor and native Worlds discovery protections to ordinary posts.
- Encrypted webhook signing secrets at rest with authenticated, record-bound
  ciphertext and added safe Schema.org JSON-LD descriptions for public
  profiles, native objects, non-sensitive media, reviews, ratings, and reviewed
  catalogue items.
- Hardened WebFinger and account Move handling for legacy actors whose
  `also_known_as` value is absent, and exposed alias and last-move state to
  administrators for migration diagnosis.
- Prevented disabled admin webhooks from being selected for delivery.
- Preserved canonical and legacy quote target IDs in scheduled-status API
  responses so clients can render scheduled quotes after reloading them.
- Fixed frontend reply composition so normal and event replies cannot retain a
  stale quote target from an earlier composer action.
- Removed scheduled statuses and their linked Oban jobs before deleting an
  account, and deduplicated identical incomplete deletion jobs so stale
  schedules cannot outlive account cleanup or run concurrently twice.
- Validated Open Library ISBN metadata by checksum, including both assigned
  `978` and `979` ISBN-13 ranges, so malformed provider values do not populate
  editable book drafts when a valid candidate is available.
- Stopped expired account relationships from remaining effective while their
  cleanup job is delayed by filtering them from existence, timeline, and
  rendering queries and expiring the muted-user cache at its nearest deadline.
- Bounded per-account content filters and filter-phrase length, rejected
  unknown filter contexts, and serialized filter ID allocation so simultaneous
  clients cannot create ambiguous filter IDs or race past the configured cap.
- Rejected blank Mastodon admin account actions before moderation side effects,
  preventing an omitted action type from silently resolving an attached report.
- Preserved reporter and target ActivityPub identities in admin report
  responses after either account has been deleted, keeping historical reports
  reviewable without inventing a replacement account.
- Prevented concurrent incoming activities from downloading and writing the
  same stolen remote emoji more than once by locking and rechecking the target.
- Added route-aware crawler directives for API, authentication, and federation
  infrastructure while keeping public profiles and post pages indexable.
- Enforced federated event attendee capacity under a per-event database lock
  for direct joins and restricted-event approvals, preventing concurrent local
  requests from overbooking Mobilizon-compatible events.
- Fixed local ActivityPub outbox collection metadata so root collections and
  pages report the full visibility-aware `totalItems` count instead of omitting
  it or confusing the total with the current page size.
- Preserved WordPress ActivityPub content warnings that arrive through
  `dcterms:subject` by using them as the standard object summary when no
  explicit ActivityStreams summary is present.
- Prevented historical federation backfills from producing fresh web-push
  alerts while retaining the stored notification and websocket update.
- Made timestamped ActivityPub Update activity IDs deterministic per object and
  edit timestamp so peers can deduplicate repeated deliveries safely.
- Fixed NodeBB category addressing when forum posts identify their destination
  Group through ActivityPub `target` rather than `audience`, `to`, or `cc`.
- Bounded remote ActivityPub media arrays separately from local composer limits,
  preserved a bounded set of excess media as safe post links, and enforced the
  documented remote character limit against visible text after stripping HTML.
- Rejected ActivityPub Updates that attempt to move an existing object to a
  different `inReplyTo` parent, preserving thread, visibility, and notification
  topology across remote edits.
- Restricted private quote-authorization documents to the signed quoting or
  quoted actor while keeping fully public approvals briefly cacheable, so
  cache-control headers are no longer mistaken for access control.
- Inlined federation-ready quote objects in outgoing QuoteRequest instruments
  so peers can validate local quotes without a second fetch, and streamed status
  updates when quote authorization is accepted, rejected, or revoked.
- Verified profile-field backlinks against both canonical ActivityPub actor IDs
  and advertised human profile URLs, so remote rel-me fields do not lose
  verification when those URLs differ.
- Acknowledged unsupported ActivityPub activities from validly signed or
  already-known actors without queueing them, preventing pointless remote
  retries while retaining strict rejection for unsigned unknown first contact.
- Completed FEP-e232 quote Link handling by emitting the explicit Misskey
  quote relation on outbound tags, requiring it during inbound normalization,
  and keeping repeated policy passes idempotent.
- Added safe inbound PieFed `PollVote` compatibility by normalizing known-poll
  votes through the existing ActivityStreams Answer validation and storage
  pipeline.
- Added `Vary: Accept` to negotiated profile and object responses while
  preserving authorized-fetch variation, preventing intermediary caches from
  mixing frontend HTML and ActivityPub JSON for the same URL.
- Accepted bounded PieFed-style multi-object Announce activities by expanding
  same-group items into deterministic single-object activities before the normal
  validation, authorization, containment, and side-effect pipeline runs.
- Accepted direct `mediaType: text/markdown` Article, Note, and Page objects,
  preserving their original Markdown source while rendering safe HTML locally.
- Preserved explicitly tagged ActivityPub Group mentions with actor-type metadata
  while continuing to hide implicit group audience addresses from status mentions.
- Fixed incoming poll option and vote names containing HTML entities so remote
  poll updates match their options consistently and clients receive the
  intended text.
- Updated local Question federation so poll result Updates are delivered
  privately to all known remote voters as well as the original status
  recipients.
- Kept remote tag, emoji, and generator refreshes from fabricating post edit
  history or replacing the user-visible edit timestamp when human-authored
  content did not change.
- Stopped outbound Like and EmojiReact activities from addressing the Public
  collection while retaining their concrete author and follower recipients.
- Hardened FEP-1b12 group wrappers by using inline activities only when their
  identifiers share the Announce origin and otherwise fetching the canonical
  cross-origin activity before ingestion; also advertised Mastodon-compatible
  actor `canFeature` policies, preferred canonical ActivityStreams content
  negotiation, and exposed both standard ActivityPub alternate-link types.
- Accepted linked ActivityStreams `likes` collections on incoming notes and
  edits by dropping the remote aggregate before validating locally maintained
  reaction state.
- Rechecked remote quote authorization when an implicit object update adds a
  verification URL, while refusing target swaps and revoked-quote revival.
- Ignored malformed cross-origin shared inbox endpoints while importing remote
  actors, preserving actor compatibility without allowing signed deliveries to
  be redirected to an unrelated origin.
- Made event link previews use the event's own sanitized title and event type
  instead of presenting Mobilizon and Gancio events under the organizer name.
- Bound fetched ActivityPub documents to the single final response URL after
  redirects, rejecting cross-origin responses that claim an identifier on the
  requested host while retaining same-origin human-to-canonical redirects.
- Serialized featured-collection pin and unpin updates against the current
  user row so concurrent ActivityPub Add and Remove deliveries cannot lose a
  valid pin or restore one that was already removed.
- Serialized local unreblog requests and made already-unreblogged requests
  idempotent so concurrent clients cannot publish duplicate Undo activities.
- Deferred AT Protocol and Nostr user-cache population until after their
  identity transactions commit, preventing rolled-back identity state from
  leaking through cache entries.
- Serialized remote object edits against the current database row so a stale
  concurrent Update cannot overwrite a newer edit or emit duplicate edit
  events.
- Prevented clients from making direct or followers-only posts advertise a
  broader ActivityPub quote policy, while preserving normal quote controls for
  public and unlisted posts.
- Fixed ActivityPub follower and following collection pagination so roots
  advertise both bounds, pages include backward links, and final partial pages
  no longer point peers at a nonexistent extra page.
- Normalized NodeBB-style `Update(Tombstone)` deletion activities through the
  existing authorized Delete pipeline so remote topic removals are applied
  without introducing a weaker deletion path.
- Preserved PeerTube account and channel relationships when newer video
  objects send `attributedTo` as bare actor URLs instead of embedded actors.
- Fixed BookWyrm quotation objects so their string-valued `quote` passage is
  not mistaken for a federated quote-object URL.
- Defaulted unlisted posts to follower-only quote approval when a client omits
  an explicit policy, preventing quotes from unexpectedly promoting an
  intentionally unlisted post to unrelated users.
- Bound newly issued OAuth authorization codes to their original redirect URI,
  preventing a code created for one registered callback from being redeemed
  through another callback owned by the same client.
- Made TOTP enrollment replace recovery codes atomically when confirmation
  succeeds and return their one-time plaintext values to the enrolling client,
  preventing settings-page visits from silently invalidating saved codes.
- Prevented browsers and intermediary caches from storing dynamic error
  responses by applying `Cache-Control: private, no-store` to every HTTP 4xx
  and 5xx response, even when the optional HTTP security-header bundle is
  disabled.
- Revoked every active OAuth session after a successful password change so a
  previously stolen token cannot remain usable after the account is secured.
- Updated the default Owncast live-stream discovery endpoint from the retired
  `directory.owncast.online` host to `owncast.directory`, restoring the native
  live-stream catalogue without overriding operator-configured directories.
- Normalized inbound bare `Public` and compact `as:Public` ActivityStreams
  audience values through the standard recipient pipeline, preserving public
  visibility for NodeBB-style activities without a redundant compatibility
  pass.
- Rechecked the current MRF domain reject list when queued federation delivery
  runs, preventing jobs created before an operator block from sending after the
  block takes effect.
- Completed local `toot:indexable` support so users can independently control
  whether compatible federated services include their public posts in
  full-text search, without conflating post indexing with profile discovery.
- Queued direct ActivityPub recipient deliveries before creating relay
  Announces so relays cannot race ahead of the object they reference.
- Fixed external OAuth provider failure callbacks so browser-supplied state
  cannot redirect outside an application's registered callback URI list.
- Added a bounded per-domain `MRF.SimplePolicy` content-warning rule that
  safely prepends operator context to remote author warnings and marks matching
  Create and Update objects sensitive without discarding either warning.
- Preserved ActivityPub quote policies across unrelated status edits and
  exposed the normalized policy to clients so an edit cannot silently broaden
  quote permission back to the frontend default.
- Added the missing Ed25519 ActivityPub HTTP-signature path promised by the
  actor-key compatibility work: bounded actor-controlled JWK and Multikey
  methods are retained alongside RSA keys and verified for both legacy and
  RFC 9421 signatures without accepting malformed or foreign-controlled keys.
- Reduced incoming `Announce`/`Create` queue races by retrying an unresolved
  announcement quickly only while its referenced Create is still pending in
  the local receiver queue, without accelerating ordinary remote failures.
- Required incoming replies, quotes, reactions, boosts, answers, and event
  participation activities to target objects visible to their actors, closing
  a cross-platform authorization gap identified in Sharkey's 2025 hardening.
- Extended outgoing Delete delivery to known remote reply, quote, boost, like,
  dislike, and emoji-reaction actors even when they discovered a public object
  without receiving its original delivery from this server.
- Forwarded origin-authenticated public quote Updates and Deletes to remote
  followers of local quote authors when the original activity carries a safe
  embedded forwarding proof, while preventing origin loops and duplicate inbox
  deliveries.
- Applied keyword moderation to ActivityStreams language maps as well as scalar
  content, summary, and name fields, preventing multilingual payloads from
  bypassing reject, delist, or replacement rules.
- Honored explicit `indexable: false` and `discoverable: false` object metadata
  in native Worlds discovery and its PostgreSQL partial indexes while keeping
  direct object resolution available.
- Corrected NIP-29 group semantics so `restricted` means member-only posting
  rather than moderator-only posting, `hidden` controls local discovery, and
  private Nostr group events are retained as signed relay records without
  being projected into the public ActivityPub timeline.
- Hardened FEP-044f quote authorization documents so deleted quote or target
  objects return not found, public live documents receive only a 30-second
  shared cache lifetime, and all other authorization responses are explicitly
  non-cacheable.
- Preserved remote NIP-11 `default_limit` relay metadata, matching its
  clarified meaning for subscriptions that omit an explicit result limit.
- Rejected embedded legacy signature proofs whose `creator` conflicts with a
  second `verificationMethod`, preserving canonical-origin forwarding support
  without accepting ambiguous proof identity.
- Accepted bounded JSON-LD `type` arrays on incoming activities and embedded
  objects, preferring known concrete ActivityStreams types without discarding
  specialized vocabulary types.
- Accepted Mobilizon group Events whose authenticated organizer differs from
  `attributedTo` only when the attributed actor is a known Group on the same
  host, preserving useful group attribution without allowing cross-host claims.
- Canonicalized recognized remote public-key PEM blocks before storage so
  harmless snac-style trailing text no longer makes a valid actor key unusable.
- Preserved GoToSocial `replyAuthorization` on incoming replies, accepted the
  deprecated `approvedBy` fallback, and advertised the corresponding JSON-LD
  interaction-policy vocabulary when re-serving those objects.
- Rejected votes after a remote poll's known closing time even when its final
  closing Update has not arrived yet.
- Prevented old posts discovered through explicit object or thread fetching
  from generating fresh notifications or websocket events while retaining
  storage, search, counters, group association, and normal inbox behavior.
- Reconciled public posts that arrive before a remote Group actor's Announce so
  their cached object and Create envelopes acquire the late group context
  without changing authorship or broadening private content.
- Accepted Unicode local WebFinger account names and centralized outbound
  resource encoding so explicit `acct:` subjects are encoded exactly once.
- Explicitly addressed remote event organizers on outgoing Join activities so
  Friendica-style RSVP notifications reach the organizer without broadening
  the event audience.
- Prevented local replies and quotes from being published more broadly than
  the referenced private, unlisted, or local post.
- Rejected malformed actorless ActivityPub activities at the inbox guard
  before they can consume incoming federation queue capacity, while retaining
  embedded actor-object compatibility.
- Routed RSS and Atom source refresh requests through the shared HTTP client so
  they receive the same pooling, timeout, proxy, TLS fallback, and exception
  handling as other controlled outbound requests.
- Accepted safely origin-refetched public ActivityPub Updates and Deletes from
  authenticated inbox forwarders, handled forwarded View/Read receipts as
  state-free no-ops, and retained strict rejection when a destructive activity
  cannot be confirmed from its canonical origin.
- Fixed idless Smithereen-style featured collections by fetching them through
  the collection containment path, including collections that embed complete
  pinned objects in `orderedItems`.
- Fixed a native-Nostr ingestion race where ActivityPub reactions targeting a
  Mostr object could arrive just before the corresponding native projection;
  target resolution now performs the bounded native lookup and returns the
  existing retryable Nostr error instead of permanently losing the reaction.
- Applied Akkoma's 2026 security and correctness lessons by redacting OAuth
  bearer material from struct inspection, treating user filter phrases as
  literal text, preferring query-bound incoming HTTP signatures, signing query
  parameters on outgoing federation requests, and reapplying activity-shaped
  MRF policy to fetched object updates.
- Removed the global PostgreSQL GIN fuzzy-search cap so database fallback
  searches remain deterministic instead of silently returning an arbitrary
  subset under load.
- Applied Pixelfed's recent OAuth hardening lesson by placing token exchanges
  behind dedicated per-minute and per-hour rate limits, while retaining
  Unfathomably's existing application-scope validation.
- Applied PieFed's untitled-post interoperability lesson by removing its
  `(content in post body)` sentinel during incoming ActivityPub normalization,
  preventing the implementation detail from appearing as a user-facing title.
- Applied MBin's actor-profile compatibility lesson by considering every usable
  link in ActivityPub actor `url` arrays and selecting the shallowest canonical
  profile route instead of assuming the first entry is suitable.
- Applied Lemmy's canonical-actor routing lesson so ActivityPub requests for a
  known remote actor through a qualified local alias redirect to the actor's
  authoritative HTTP(S) identifier instead of returning a misleading local
  representation or an unhelpful 404.
- Applied PeerTube's recent actor-binding lessons by requiring unknown remote
  Updates to keep object identifiers on the signing actor's host and rejecting
  actor documents whose embedded public key explicitly names another owner.
- Deduplicated received-audio discovery by canonical ActivityPub object,
  added reliable look-ahead pagination metadata, and preserved nested track,
  album, genre, category, and podcast taxonomy supplied by audio publishers.
- Preserved safe ActivityStreams `Link` attachments as rich-card candidates
  without exposing them as broken media attachments in Mastodon API status
  responses.
- Rejected repeat ActivityPub `Create` deliveries when an already-known object
  belongs to a different actor, while retaining idempotent same-author delivery.
- Dropped null ActivityPub tag entries before object validation and capped
  remote featured collections and pin-fetch fanout at 150 items.
- Included a bounded, visibility-filtered ancestor closure on reply-inclusive
  Nostr group timeline pages so kind-9 conversations remain visibly threaded
  when pagination would otherwise return a child without its local parent.
- Kept NIP-17 gift wraps and kind-10050 private-message relay metadata off
  strict group-only relays, even when those relays are part of the broader
  configured Nostr relay set.
- Fixed bounded source previews so complete posts embedded by Mitra and similar
  ActivityPub collections become normal local status cards without restoring
  synchronous per-item network fetches.
- Fixed instance-panel preloading so only an operator-installed panel is
  advertised; packaged frontend fallbacks can no longer mask a configured
  panel or appear as instance-specific content.
- Fixed remote-instance deletion so its reachability jobs, cached state, and
  database record are removed together.
- Rejected fetched ActivityPub objects whose response body claims an
  unadvertised attachment, media, storage, or upload URL as its identity while
  retaining legitimate same-origin human-page aliases.
- Fixed incoming joins for local Group actors so open groups accept and record
  membership immediately while moderated groups retain a pending request.
- Kept Worlds discovery SQL aligned with every supported native platform and
  rejected obvious inbound actor-origin spoofing before remote actor lookup.
- Fixed NIP-C7 chat reply projection so kind-9 Nostr group messages using
  `q` parent tags render as ordinary threaded replies, hydrate bounded context,
  propagate corrected root context through nested replies, maintain parent
  reply counts, and repair automatically when a referenced parent arrives
  later.
- Fixed Mastodon context rendering for out-of-order remote imports by deriving
  ancestors from explicit ActivityPub `inReplyTo` links instead of comparing
  locally assigned activity IDs, and ordering context entries by published
  time.
- Fixed native Nostr reply threading by distinguishing NIP-10 root/reply tags
  from citation-only mentions, hydrating bounded missing-parent threads, and
  consulting explicit hints, known parent/participant NIP-65 write relays, and
  approved search/profile relays before atomically reattaching existing
  ActivityPub projections once their parent becomes available; late parent
  arrivals now wake a bounded set of directly waiting child projections, and
  stored poll/media/event roots are reprojected through normal bridge checks.
- Moved bounded Nostr thread retrieval and local projection repair onto the
  existing remote-fetch and background queues so profile backfills cannot
  starve user-requested conversation context.
- Moved bulk Nostr profile/history backfills to the slow-work queue so they no
  longer occupy every native relay-ingest slot during large synchronization
  runs.
- Fixed historical Nostr polls used as conversation roots so elapsed `endsAt`
  values remain importable with their original closed timestamp and cannot be
  reopened for local voting.
- Separated group-only Nostr relays from profile-capable relays so account
  metadata, NIP-65 lists, badges, and private-message relay lists are no longer
  sent to strict NIP-29 relays that require an `h` group tag.
- Added outbound Nostr relay acknowledgement logging so rejected events retain
  their relay, immutable event ID, and protocol reason instead of disappearing
  behind an ignored `OK` response.
- Fixed deterministic Nostr metadata validation failures so malformed relay
  lists, badge definitions, and profile badge selections cancel ingestion on
  the first attempt instead of raising a worker case error and retrying.
- Fixed Nostr profile and NIP-65 relay-list propagation so each destination
  relay receives fresh local actor metadata before posts or interactions even
  when another relay was refreshed recently, and added a background profile
  publication operation using stable actor URIs for controlled refreshes.
- Stopped the generic ActivityPub follow exporter from emitting NIP-29 join or
  leave events for NIP-72 communities, whose membership is a local subscription
  rather than a relay-managed group relationship.
- Kept active Nostr community discovery actionable by withholding relay
  catalogue entries until at least one verified post is available in their
  indexed local group timeline.
- Fixed NIP-72 clients that place the community coordinate only on the signed
  approval by accepting that moderator-authorized form without weakening
  mismatched-coordinate checks, applying the verified address only to the
  local projection, and supporting picture/video-first submissions.
- Fixed approved NIP-72 submissions that were already known as ordinary Nostr
  posts so verified community replays add the group audience and indexed
  recipient without duplicating or deleting the existing local projection.
- Fixed OAuth scope and view rendering coverage for active Nostr community
  discovery so the Worlds and group interfaces can load the ranked catalogue.
- Prevented ActivityPub ChatMessage objects from entering the public Nostr
  status exporter and avoided atomizing attacker-controlled tag names while
  decrypting native Nostr messages.
- Completed NIP-29 group detail hydration by exposing real owner accounts,
  public member cards, and root-post counts; explicit NIP-21 event links now
  resolve through balanced, bounded server-side relay requests and normal
  signature and bridge validation instead of opening missing Mastodon status
  IDs or being hidden by a long identity relay list.
- Added a second bounded Nostr profile backfill pass when NIP-65 metadata
  reveals additional approved relays, improving names, avatars, and biographies
  for members discovered through NIP-29 group directories.
- Implemented capability-aware NIP-50 profile discovery through explicitly
  configured search relays, including NIP-11 feature checks, bounded
  server-side requests, signature verification, and relevance-ranked local
  relay search results.
- Corrected NIP-65 outbox routing so followed-author events are downloaded
  from write relays, tagged-user events are delivered to read relays, and
  local actors publish their relay-list metadata alongside outgoing events.
- Kept NIP-29 group events on their authoritative host relay instead of
  leaking group interactions onto unrelated profile relays.
- Allowed explicitly approved Nostr profile-discovery relays to hydrate account
  metadata without treating those relays as general posting or group relays.
- Hydrated followed NIP-29 group directories into standard member accounts,
  roles, and metadata backfills so group posts and member lists show usable
  names, avatars, biographies, and profile links instead of public-key
  placeholders.
- Ordered native Nostr community timelines by the original event publication
  time, including timestamp-aware Mastodon cursors and canonical Create
  projections, so historical backfills do not appear in arbitrary local
  ingestion order or lose page capacity to duplicate group Announces.
- Hydrated NIP-29 administrator, member, and role snapshots for native Nostr
  community mirrors so group APIs report the relay identity, authoritative
  member and moderator counts, and native platform classification instead of
  presenting an incomplete local ActivityPub shell.
- Routed browser-rendered Worlds catalogue artwork through a same-origin media
  proxy URL even for operator-whitelisted remote hosts, preventing strict CSP
  deployments from hiding PeerTube thumbnails and other native discovery
  previews.
- Integrated Pleroma's new Gun stream-lease architecture with Unfathomably's
  custom pools, proxy handling, and RichMedia limits; added safe extensionless
  image detection, strict Content-Length handling, and hard aborts for
  truncated committed proxy responses.
- Merged the newest fedidev.fun ActivityPub normalization cases for preferred
  list-valued types, inferred tags, varied emoji icons, and safe attachment URL
  shapes while retaining the broader local actor and native-object vocabulary.
- Backported the newest applicable Pleroma fixes for stale numeric user-cache
  entries, followed-account streaming through domain blocks, multi-hashtag
  pagination, unauthenticated account-feed restrictions, grouped notification
  details, and safer RSS/Atom links and sensitive-media enclosures.
- Isolated OpenTranslate requests from the federation HTTP pool and gave the
  self-hosted provider a bounded configurable receive timeout, preventing busy
  federation traffic from turning fast local translations into HTTP 503s.
- Stopped deterministic remote ActivityPub object-validation failures, such as
  polls with blank options, from consuming every remote-fetch retry when the
  same immutable object cannot become valid on a later attempt.
- Bounded incoming federation retries when a peer still rejects the verified
  TLS 1.2 compatibility request, and taught the Oban janitor to discard older
  exhausted handshake jobs instead of retaining impossible nested context
  fetches for days.
- Added a verified TLS 1.2 compatibility retry for idempotent Gun requests
  when an otherwise reachable federation peer rejects OTP's normal TLS
  ClientHello, without weakening certificate or hostname verification.
- Fixed remote instance favicon rendering so malformed absolute favicon URLs
  are normalized and media-proxied instead of violating the frontend's strict
  image Content Security Policy.
- Stopped the native book catalog from advertising local review posts and other
  non-book objects as selectable BookWyrm books. Catalog results now pass the
  same Book, Edition, or Work trust check used when publishing reading activity.
- Closed a delete-versus-fanout race where per-inbox `Create` publisher jobs
  inserted after the deletion cleanup could still deliver an already-deleted
  local object. Each queued `Create` now verifies its persisted source before
  delivery.
- Extended failed-image proxy fallbacks to extensionless ActivityPub custom
  emoji when the browser explicitly requests an image, preventing malformed
  remote emoji URLs from surfacing as page-level HTTP errors.
- Restricted Mastodon admin pending-account listings to local registrations,
  preventing federated remote actors from entering the approval workflow and
  avoiding an unindexed full-user scan for empty waitlists.
- Fixed outgoing ActivityPub normalization for remote attachments that omit
  `mediaType`, preserving validated HTTP(S) media links without inventing a MIME
  type so boosts, group wrappers, and object re-serving do not drop the media.
- Fixed quote-policy handling for remote actors whose advertised following
  collection does not use the conventional `actor-id/following` path.

### Security

- Centralized credential-safe URL diagnostics across remote object fetches,
  WebFinger, RichMedia-adjacent federation work, reply hydration, relay output,
  and remote emoji fetches, including redaction of credentials repeated inside
  adapter errors and reviewed search or database service DSNs.
- Bound legacy HTTP signatures to a signed request time, rejected stale
  signatures, and required body-bearing federation requests to sign a verified
  digest so captured signatures cannot authorize altered or indefinitely
  replayed inbox payloads.
- Prevented password-reset links from creating local credentials for
  external-auth-only accounts that do not already have a local password.

## [3.4.0] - 2026-07-19

### Security
- Rate-limited authenticated combined group/feed target discovery so explicit
  remote handle and URL resolution cannot be used to generate abusive lookup
  traffic toward another federated server.

### Added
- Added bounded native ActivityPub support for BookWyrm catalog activity,
  ForgeFed development objects, ActivityPods projects, Manyfold models,
  Flohmarkt listings, Castling games, Wanderer routes, NeoDB catalog entries,
  Bonfire ValueFlows, Mutual Aid, and ZenPub/CommonsPub resources, including
  actor extension metadata that the frontend can present safely.
- Expanded the checked-in wide federation suite to 39 peer-specific adapters.
  The suite now runs the shared moderation and defederation contract and records
  bidirectional follow, group, post, reply, reaction, deletion, blocking, and
  moderation capabilities without treating untested behavior as success.
- Added Friendica-compatible dislike APIs and native ActivityPub Dislike
  federation for peers that expose downvotes.

### Changed
- Updated every currently resolvable Hex dependency, including security-fix
  releases for Mint, Plug, Phoenix, Phoenix LiveView, and Postgrex; kept
  Hackney at 4.6.0 because later releases currently conflict with
  WebTransport's h2 requirement.
- Made the wide federation lane build its checked-in Elixir 1.20 and OTP 28
  test image automatically before starting disposable peers.

### Fixed
- Completed the federation-status OpenAPI schema used by account responses and
  removed an unreachable duplicate federated-target renderer so clean
  production builds include the expanded federation interfaces.
- Serialized concurrent ActivityPub object mutations so Updates, Likes,
  reactions, and their Undo activities cannot overwrite each other's object
  aggregates, and made reaction aggregate failures reach the receiver retry
  path instead of returning a false success.
- Fixed native Funkwhale Track Listen rendering and scrobble metadata, Owncast
  StreamStatus public-audience classification, linked non-actor Updates and
  Answers, and client-to-server Create validation for embedded Notes.
- Accepted ActivityPub signature actor identifiers that differ only by an
  explicit default HTTP or HTTPS port, and classified XWiki actors as publishing
  sources when NodeInfo is unavailable.
- Fixed upload metadata and blurhash analysis on Windows hosts and executable
  paths containing spaces.
- Fixed thread-aware remote fetches whose successful resolver result was a bare
  object, and made federation churn classification ignore unrelated structs
  instead of attempting to enumerate them as validation error containers.
- Restored the combined group/source discovery endpoint used by the frontend,
  including authenticated mixed-result rendering, ranking, deduplication, and
  pagination through the existing federated target catalog.

## [3.3.1] - 2026-07-17

### Fixed
- Accepted ActivityPub Link attachments whose remote `mediaType` is explicitly
  null by applying the existing safe octet-stream fallback instead of rejecting
  the entire containing post.
- Stopped remote-object fetch jobs from retrying and becoming discarded when
  validation already proves that the cached remote author is deactivated.
- Treated duplicate incoming federation deliveries as idempotent receiver
  success instead of cancelled Oban failures, including duplicate Likes caught
  during object-action validation, keeping routine peer retries out of the
  actionable federation-failure signal.
- Fixed incoming reactions and likes against temporarily unavailable remote
  objects so real fetch failures reach the bounded receiver retry path instead
  of being erased and misclassified as permanent missing-object validation
  failures, and derived stable thread context for Likes wrapped by Lemmy group
  Announces whose target objects omit their own explicit context.
- Added fail-closed support for public inbox-forwarded Mastodon Create
  activities carrying legacy `RsaSignature2017` envelopes. Cross-actor HTTP
  deliveries now fetch and process the canonical HTTPS origin activity only
  after strict actor, object, audience, forwarder, freshness, and origin checks;
  destructive and private activities remain rejected.
- Fixed reverse-proxy 500 responses when remote media servers return
  nonstandard HTTP status codes by safely mapping unknown codes to 502.
- Fixed reverse-proxy transport failures so upstream timeouts return 504,
  other upstream failures return 502, and routine timeout families no longer
  emit misleading application-error logs.
- Made transient remote object, reply-collection, and actor refresh failures
  retry with bounded backoff while deterministic missing, forbidden, deleted,
  and unsupported actor refreshes cancel without becoming discarded jobs.
- Capped remote-post janitor batch and candidate-page sizes so oversized legacy
  ConfigDB values cannot hold a PostgreSQL connection until its query timeout.
- Completed Mastodon-derived follow-request pagination and stale remote-poll
  refresh support so production builds do not retain controller calls to
  missing data-layer helpers.
- Corrected the quote lifecycle integration by using the real remote-object
  fetcher, delivering authorization revocations to the quoting actor, keeping
  local lifecycle bookkeeping off the ActivityPub wire, and accepting both
  keyword and map options in FEP-7888 context pagination.
- Added the FEP-044f and GoToSocial JSON-LD vocabulary mappings used by quote
  requests, quote authorizations, and interaction policies, and documented the
  corresponding Mastodon API status fields in OpenAPI.
- Added full quote interaction-policy handling with automatic, manual, denied,
  accepted, rejected, and revoked states; federated QuoteRequest and
  QuoteAuthorization verification; count-safe lifecycle transitions; and
  authenticated approval and revocation endpoints.
- Added FEP-7888 conversation context collections for local ActivityPub posts,
  including visibility-aware URI-only pages with bounded keyset pagination.
- Reduced avoidable federation work by rejecting rich previews before fetches
  for posts that already carry media or quotes, coalescing rapid local profile
  edits into one latest-state ActivityPub Update, and bulk-scheduling only
  remote-host probes that do not already have incomplete jobs.
- Added bounded per-inbox delivery histories to federation health metadata so
  administrators can distinguish a failing shared inbox or endpoint from a
  host-wide outage while retaining existing host-level backoff behavior.
- Preserved structured HTTP-signature failures so malformed RFC 9421 requests
  return client errors while temporary remote key failures return a retryable
  service-unavailable response, and re-signed authenticated object fetches after
  redirects instead of replaying signatures bound to the previous URI.
- Hardened incoming Updates by importing recent actor-matching objects when an
  Update legitimately races ahead of its Create while rejecting stale unknown
  objects and retaining the existing newer-edit protection.
- Closed active WebSocket and EventSource streams when local accounts are
  deactivated or their OAuth tokens are revoked, and refused new authenticated
  streams for inactive accounts.
- Normalized keyword moderation matching with Unicode NFKC and case folding so
  visually equivalent text cannot bypass string-based rejection or delisting.
- Isolated Oban janitor steps and per-object cleanup so one malformed row,
  timeout, or database failure is reported without abandoning unrelated cleanup
  work in the same run.
- Serialized concurrent idempotent API requests across connected BE nodes,
  scoped replay caches by authenticated user and endpoint, and added bounded
  lock waits with process-failure cleanup.
- Added incoming RFC 9421 HTTP Message Signature verification with RFC 9530
  body digests, replay-window enforcement, actor key refresh/history fallback,
  and outgoing ActivityPub retry after legacy signature rejection.
- Rejected ambiguous duplicate parameters in legacy HTTP Signature headers
  before actor key resolution or verification, and normalized language-tagged
  descriptions on incoming ActivityStreams media attachments.
- Connected the bundled backend-maintenance AdminFE to the maintained
  Unfathomably operations dashboard, corrected its stale development-doc link,
  and made future AdminFE installs default to the official stable branch.
- Fixed list create and update requests that combine replies policy with
  OpenAPI-cast title or exclusivity fields so mixed map keys cannot reach Ecto.
- Fixed dotted remote `/users/:nickname` browser routes so domain suffixes are
  not mistaken for unsupported response formats.
- Fixed `/users/:nickname/statuses/:id` compatibility routes so StaticFE uses
  the supplied status ID instead of falling through to an action-clause error.
- Restored the federation-status service and controller to the canonical BE
  distribution so federation-policy checks and their frontend surfaces no
  longer fail with an undefined-controller HTTP 500.
- Fixed extensionless browser tag URLs so they load the frontend, and hardened
  tagged Atom and RSS feeds so titled or malformed federated objects without
  text content render safely instead of raising from feed helpers.
- Fixed Mastodon status context requests for missing statuses so they return a
  normal 404 response instead of falling through to an HTTP 500.
- Reworked remote post and group discussion janitors to scan bounded,
  index-backed stale-object windows before applying expensive preservation
  checks, preventing daily cleanup queries from timing out on large databases.
- Made incoming federation processing timeouts configurable with a longer
  default so deep but valid remote reply chains can finish atomically instead
  of repeatedly rolling back at the historical 30-second boundary.
- Rejected malformed UTF-8 request paths before routing and made empty legacy
  remote-interaction requests return a client error instead of endpoint 500s.
- Filtered remote `alsoKnownAs` values through the local ActivityPub ObjectID
  type so cross-protocol aliases cannot prevent an otherwise valid actor
  profile from refreshing.
- Included suspended Oban jobs in RichMedia uniqueness so temporarily paused
  work cannot admit duplicate preview jobs.
- Accepted Lemmy- and PeerTube-style language descriptor objects on incoming
  posts, and ignored PeerTube video likes collection URLs that are not local
  interaction-ID lists.
- Made repeated Deletes that reference an already stored Tombstone idempotent
  instead of reporting the Tombstone's intentionally absent actor as an error.
- Accepted web-push subscription payloads without an optional alert policy,
  storing an empty policy instead of returning HTTP 500.
- Deduplicated RichMedia backfills across stream variants of the same activity
  and retained terminal outcomes for the same 15-minute window as the negative
  cache, preventing paired fetches for deterministic failures.
- Kept replies out of followed group and source aggregate streams so live
  WebSocket updates match the discussion-root-only REST feeds without removing
  replies from each group or source's own stream.
- Raised the systemd file-descriptor limit for source and release installs so
  short federation or media bursts cannot exhaust Cowboy acceptors and cascade
  into database checkout timeouts.
- Reworked remote-host database lookups around a matching host-and-id index,
  including a true loose-index peer scan, so reachability probes and instance
  statistics do not repeatedly scan the full remote-user table.
- Kept expected HTTP pool client `:normal` and `:shutdown` exits at debug level
  while preserving warnings for abnormal exits and request timeouts.
- Completed the frontend list workflow by wiring exclusive lists through
  create/edit state, clarifying member management, fixing the list editor close
  action, preventing blank member searches, and making list member additions
  duplicate-safe.
- Fixed list timeline routing in the frontend so `/list/:id` uses the route id
  supplied by the app wrapper instead of opening list, timeline, and WebSocket
  requests for `undefined`.
- Fixed list creation and editing in the frontend so Mastodon lists no longer
  show or submit the unsupported emoji field that caused `/api/v1/lists` to
  reject otherwise valid list names.
- Hardened frontend fallback routing so encoded credential, key, certificate,
  and environment-file probe paths return 404 instead of the single-page app
  shell.
- Cleaned follow-collection refresh logging so expected remote private or
  missing collections are one-line debug entries instead of warning noise.
- Refreshed warning-clean backend source on the live service so startup compile
  logs no longer hide runtime signal behind stale grouping and unreachable
  clause warnings.
- Fixed followed group/source aggregate streaming so frontend group and source
  feeds connect to path-style WebSocket endpoints and the backend fans target
  updates out to local followers' aggregate streams.
- Fixed protected frontend streaming hooks so user, notification, direct, list,
  group-feed, and source-feed streams wait for an OAuth token before opening
  WebSocket connections.
- Fixed invalid Mastodon list IDs such as `undefined` so list APIs and list
  timelines return normal not-found responses instead of raising Ecto cast
  errors.
- Tuned the remote group discussion cleanup worker for large live databases by
  reducing the default cleanup batch and allowing longer candidate-query
  timeouts before a daily janitor run is skipped.
- Reduced duplicate-key federation races by making hot object, remote actor,
  and instance-host inserts conflict-aware before falling back to the existing
  winning database row.
- Fixed OpenTranslate-backed status translation for remote posts whose detected
  source language is not directly advertised by the provider by retrying those
  concrete source-code failures with provider auto-detection.
- Fixed quote hydration for publicly addressed remote posts whose reply parent
  has been deleted or is unavailable, preserving the quote and its media without
  weakening ordinary protected-reply validation.
- Added bounded field-level diagnostics for terminal remote ActivityPub
  validation failures so federation compatibility issues identify the rejected
  fields instead of collapsing into generic churn.
- Fixed Lemmy-family Create activities that carry the same recipients as their
  embedded object but partition the community differently between `to` and
  `cc`, preventing valid posts from being discarded as addressing mismatches.
- Removed duplicate network fetches during remote reply ancestry hydration by
  passing already-contained payloads through the normal object pipeline, and
  stopped an initial transport failure from being retried immediately.
- Deduplicated remote actor refreshes across completed and terminal Oban states
  for the existing cooldown window, preventing bursts of stale or unreachable
  actor events from launching several identical refreshes.
- Accepted valid empty ActivityStreams featured collection pages and
  `items`-based Collection pages without treating them as malformed remote
  responses.

## [3.3.0] - 2026-07-06
### Added
- Added `build_scripts/unfathomably-friendica-smoke.sh` for stock Friendica
  forum federation coverage, including bidirectional follows, group posts,
  replies, local reactions, deletes where stock Friendica applies them, and
  explicit stock limitation reporting.
- Added `build_scripts/unfathomably-hubzilla-smoke.sh` for stock Hubzilla
  forum/channel federation coverage, including bidirectional follows,
  Hubzilla-to-Unfathomably group posting, Unfathomably-to-Hubzilla group
  posting, local reactions, cleanup, and explicit stock limitation reporting
  for reply, reaction, delete, and CLI/API unfollow gaps.
- Added `build_scripts/unfathomably-gotosocial-smoke.sh` for stock GoToSocial
  local federation coverage, including bidirectional account follows, posts,
  replies, likes, unlikes, deletes, unfollow cleanup, and explicit stock
  Group actor probe reporting.
- Added `build_scripts/unfathomably-misskey-smoke.sh` for stock Misskey local
  federation coverage, including bidirectional account follows, posts, replies,
  favourites, emoji reactions, quote notes, profile summaries, deletes,
  unfollow cleanup, and explicit stock Group actor limitation reporting.
- Added `build_scripts/unfathomably-iceshrimp-smoke.sh` for stock Iceshrimp.NET
  local federation coverage, including bidirectional account follows, posts,
  replies, favourites, emoji reactions, quote posts, deletes, unfollow cleanup,
  profile summaries, and explicit stock Group actor probe reporting.
- Added `build_scripts/unfathomably-pixelfed-smoke.sh` for stock Pixelfed local
  federation coverage, including bidirectional account follows, media posts,
  replies, favourites, local unfavourite cleanup, Pixelfed-origin deletes,
  unfollow cleanup, remote media attachment visibility, and explicit stock
  remote-unfavourite, remote-delete, and Group actor probe reporting.
- Added `build_scripts/unfathomably-funkwhale-smoke.sh` for stock Funkwhale
  local federation coverage, including account discovery/follow, public
  library and audio-track federation, local favourite/unfavourite behavior,
  outbound inbox delivery checks, and explicit stock remote-favourite,
  audio-delete, account, and Group actor probe reporting.
- Added `build_scripts/unfathomably-discourse-smoke.sh`, a stock Discourse
  ActivityPub bidirectional group-federation harness covering follow,
  top-level posts, replies, likes, unlikes, deletes, and unfollow behavior
  insofar as Discourse category actors support each operation.
- Added `build_scripts/unfathomably-wide-federation-smoke.sh` to run the live
  compatibility audit against broad group/forum/channel platforms and record
  per-platform `tested` or `not_tested` reports without stopping at the first
  unavailable public target.
- Added `build_scripts/unfathomably-nodebb-smoke.sh` for stock NodeBB local
  federation coverage, including supported category follow, topic delivery,
  like/unlike, reply/delete, cleanup, and explicit stock limitation reporting.
- Added `build_scripts/unfathomably-peertube-smoke.sh` for stock PeerTube local
  federation coverage across HTTPS channel follow, video delivery, likes,
  comments in both directions, comment deletes, video deletes, and explicit
  non-video group limitation reporting.
- Added a combined group/feed target discovery endpoint so clients can search
  known and newly resolved groups, forums, feeds, blogs, libraries, and channel
  actors through one ranked catalog.
- Added a shared federation-safety smoke gate covering local defederation
  awareness, blocked group relationship messaging, federated group Block
  delivery, source/account follow refusal, and frontend disabled-state
  rendering before the platform peer matrix runs.
- Added `build_scripts/unfathomably-release-gate.sh`, a non-interactive
  release gate that runs the federation smoke matrix before unit tests,
  warning gates, package freshness checks, and the final `ready to release`
  confirmation.
- Fixed missing VAPID web-push configuration handling so test and local deployments report absent push keys cleanly instead of crashing instance metadata.
- Fixed incoming top-level posts from group-unaware clients that mention a local
  group as plain `@group@host` text, so Pleroma, Rebased, Mastodon, and similar
  clients can post into groups after following the group actor.
- Fixed ActivityPub follower and following collection rendering to include
  compatibility `count` and `results` aliases alongside OrderedCollection
  fields, improving compatibility with Funkwhale-style actor collection
  parsers during account and group probes.
- Fixed incoming replies from group-unaware clients so replies to known group
  posts inherit the parent group context and appear in the group timeline.
- Fixed the Pleroma/Rebased smoke harness so CLI user creation runs with a
  no-server config while the actual reference servers still boot normally.
- Fixed remote account search normalization so hyphenated domains such as `mastodon-ref.test` survive remote resolution.
- Fixed local group moderator add/remove and group ban/unban API actions so they emit federated ActivityPub moderation activities for Threadiverse peers.
- Fixed group moderation Announces so accepted remote followers receive moderator and ban activity fanout instead of seeing local-only state.
- Fixed Threadiverse group moderation fanout for MBin and PieFed by embedding the moderated activity inside the group Announce, publishing a group profile Update first, and delaying moderation Announces briefly so asynchronous peers can refresh moderator collections before applying Add, Remove, Block, or Undo Block activities.
- Fixed top-level group posts without an explicit title so they derive an ActivityPub `Page.name`, improving MBin and PieFed compatibility.
- Fixed HTTP TLS CA selection so smoke and source deployments respect
  `SSL_CERT_FILE` before falling back to the bundled CA store.
- Fixed chat read endpoints so browser JSON requests with string-key route
  parameters return normal client responses instead of falling through to a
  controller action-clause error.
- Added regression coverage for Pleroma notification mark-read requests that
  receive grouped notification keys, ensuring they fail as client errors rather
  than server errors.
- Deduplicated recent remote object fetch jobs by fetch target and mode,
  including terminal cancelled fetches during a cooldown window, and taught the
  Oban janitor to collapse pre-existing duplicate remote fetch rows so repeated
  reply refreshes cannot flood the remote fetch queue.
- Fixed a remote-fetch queue amplification path by enforcing incomplete-job
  uniqueness at insertion, increasing bounded fetch capacity, and making the
  hourly Oban janitor remove redundant historical jobs while preserving work
  already executing.
- Fixed incoming federation lookups when legacy or idless Create envelopes
  point at the same object, and made Activity inserts conflict-safe so a normal
  concurrent delivery cannot abort its surrounding database transaction.
- Fixed remote actor refreshes that adopt a nickname held by a stale actor
  alias by applying the existing collision-safe rename before updating.
- Fixed websocket status rendering when several legacy Create envelopes point
  at one object, added a cooldown for repeated terminal remote-fetch outcomes,
  and accepted collection pages that remote servers label as collection roots
  while refreshing follower and following counters.
- Fixed remote reply backfills that rapidly retried rate-limited collections,
  and replaced the recursive peer-domain stats scan with a single distinct scan
  that preserves the full peer set without timing out on large user tables.
- Fixed reactions against Tombstones so recipient normalization preserves the
  supplied audience instead of raising when the deleted object has no actor,
  and stopped incoming remote Move activities from invoking the local-account
  move cooldown updater.
- Kept remote-fetch uniqueness complete across Oban's suspended state and
  avoided misleading nickname-race logging when an actor refresh keeps the
  same nickname.
- Fixed the notification receiver fallback so unsupported or fake activities
  return the normal `{enabled, disabled}` tuple shape instead of a bare list,
  avoiding future MatchError-class crashes in notification helper callers.
- Backported and strengthened Pleroma's explicit-mention handling so outgoing
  ActivityPub `Mention` tags are generated from `to` recipients only, preventing
  cc-only delivery recipients from being advertised to remote software as
  human-visible mentions.
- Hardened Mastodon status rendering for titled Page/Article-style objects whose
  ActivityPub `url` arrives as a map, list, or malformed value, and kept nil
  content rendering as an empty string instead of risking a render failure.
- Fixed Mastodon incoming edits whose objects inline `likes` as ActivityStreams collections by dropping the wire-level collection before local object validation.
- Fixed upload metadata extraction for grayscale images so blurhash failures do not discard successfully extracted image dimensions.
- Fixed integer-ID keyset pagination by honoring `:id_type` for `min_id`, `since_id`, and `max_id`, which makes followed-tag pagination and other integer-backed paginated resources advance correctly.
- Fixed frontend archive installation on OTP 27.1+ by skipping archive entries that resolve to directories instead of trying to write them as files.
- Fixed Meilisearch index setup so ranking-rule and searchable-attribute updates use `PUT`, and removed the stale unused `meili_post/2` import from the indexing task.
- Fixed release-task lookup so dotted `pleroma_ctl` task names such as `search.meilisearch` resolve through `Code.ensure_loaded/1`, with regression coverage.
- Stopped rendering local Atom feed alternate links for remote account profile pages.
- Fixed local emoji reactions on remote statuses with no local notification
  target so the notification pipeline returns an empty notification list instead
  of raising a `MatchError` and returning HTTP 500.
- Fixed instance feature metadata so `pleroma:language_detection` is advertised when a language detector provider is configured.
- Fixed RichMedia streaming support for Tesla Finch by adding a Finch adapter helper that maps `stream: true` to Finch's `response: :stream` option.
- Fixed account relationship rendering so `following`, `followed_by`, and `requested` do not report stale follow-request state after the authenticated account already follows the viewed account.
- Fixed ActivityPub language-code validation so newline-tainted values such as `en-US\n` are rejected instead of accepted by a loose end-of-line regex.
- Fixed `GET /api/v1/statuses` compatibility by accepting Mastodon-style `id[]` while keeping the deprecated `ids[]` form.
- Fixed status translation compatibility by accepting Mastodon-style `lang` while preserving deprecated `target_language`.
- Fixed streaming follow-relationship updates so hidden follower and following counts are not leaked when the target account hides those counts.
- Fixed Gun publisher pool race handling so routine `:already_started` and `:pool_full` cases snooze briefly instead of producing noisy failures.
- Fixed remote user profile fields so over-limit remote field arrays are truncated to the configured limit instead of dropping or rejecting the whole field list.
- Fixed marker updates so setting the notifications marker also marks notifications read up to the supplied `last_read_id`.
- Fixed LDAP authentication and automatic registration on newer OTP by starting `:eldap`, accepting both LDAP search-result tuple shapes, and logging structured bind/search failures.
- Fixed queued federation publish cleanup so deletes, unlikes, unboosts, and emoji unreactions cancel undelivered outbound jobs for the affected activity after authorization succeeds.
- Fixed incoming ActivityPub Delete handling so non-validation pipeline errors return normal error tuples instead of leaking worker exceptions.
- Fixed RichMedia preview jobs so deterministic GET, HEAD, content, validation, and malformed URL failures cancel cleanly and negative-cache where appropriate instead of retrying indefinitely.
- Fixed RichMedia preview suppression so posts marked sensitive or tagged `#nsfw` do not generate or cache link previews.
- Fixed reachability cleanup so marking a host reachable can cancel outstanding reachability probe jobs instead of warning about a missing helper.
- Fixed metadata rendering for objects with no summary or content by keeping the empty-string fallback covered by regression tests.
- Fixed newer-Elixir warning noise in feed templates, OAuth/app specs, object maybe-refetch, invite revoke handling, password reset handling, and HTTPSecurity test startup warnings.
- Added `mix pleroma.config fix_mrf_policies` and documentation so stale ConfigDB MRF module entries can be repaired without manual database edits.
- Added ActivityPub alternate-link metadata tags for rendered local profiles and statuses.
- Extended Pleroma, Rebased, and Mastodon smoke coverage to prove account-style
  group follow, receive, like, unlike, reply, delete, top-level mention posting,
  and unfollow behavior for platforms without native group UI.
- Added an S3 uploader `force_media_proxy` option so operators can route stored S3 media URLs through the media proxy instead of exposing the configured public S3 endpoint directly.
- Added an OpenLDAP self-service ACL example for LDAP-backed password changes.
- Added an Oban-backed remote actor refresh worker so stale cached actors refresh asynchronously instead of blocking request and render paths.
- Backported Pleroma/Akkoma `mix pleroma.database prune_objects` options for `--keep-threads`, `--keep-non-public`, and `--prune-orphaned-activities` so large remote-data cleanup can be safer and more selective.
- Added the Mastodon-style dashed /authorize-interaction route alias alongside the existing /authorize_interaction remote interaction path.
- Added the DNSRBL MRF policy from upstream Pleroma, with fail-open resolver handling so local DNS configuration mistakes do not crash federation filtering.
- Added Pleroma's missing foreign-key index migration for relationship and activity lookup paths.
- Added Mastodon-compatible rule hints to instance and admin rule APIs, including schema rendering and a live-safe migration for existing rule tables.
- Added `followers.json` and `following.json` to backup archives, with `actor.json` linking to the archived local collections.
- Added Pleroma upstream `MRF.ForceMention`, with defaults for mentioning parent and quoted-post authors when the policy is enabled.
- Backported Mastodon-compatible followed hashtags, including tag follow/unfollow/list endpoints, home timeline inclusion for public posts with followed tags, and websocket fanout to followed-tag recipients.
- Added startup validation for configured MRF policy modules so missing or incorrectly named policies fail fast instead of silently weakening moderation policy.
- Backported Pleroma's search backend healthcheck worker so unhealthy external search backends pause indexing work until their health endpoint recovers.
- Added FEP-2c59 WebFinger metadata to local ActivityPub actors so compatible peers can discover the actor's acct URI directly from actor JSON.
- Backported Pleroma optional IPFS upload backend support, including gateway configuration metadata and regression coverage for upload, URL, and delete behavior.
- Backported Pleroma synchronized per-application settings storage at `/api/v1/pleroma/settings/:app`, using the existing `pleroma_settings_store` user field and OAuth-scoped read/write access.
- Backported Pleroma's plaintext alternatives for password-reset, invitation, account-confirmation, approval-pending, successful-registration, and account-backup emails so non-HTML mail clients and deliverability checks receive useful message bodies.
- Added a PostgreSQL-compatible remote-peer host index that matches the live
  stats query expression, avoiding repeated sequential scans over remote users
  when refreshing instance peer counts.
- Reworked remote peer stats refreshes to use the compact host index with a
  loose-index scan and slowed the default stats refresh cadence for large
  federation-heavy source installs.

### Changed
- Refreshed the fully resolvable dependency graph for the release gate,
  including castore, h2, hackney, mdex_native, Phoenix, LiveDashboard, and
  WebTransport.
- Classified FediGroups' documented stock limitations in the wide federation
  matrix so unsupported Delete, reaction, threaded-comment, follow, and
  moderation checks are not confused with untested local harness coverage.
- Expanded federation testing documentation with a broad public-platform smoke
  lane for PeerTube, NodeBB, Discourse, FediGroups, Hubzilla, and Friendica.
- Updated Hex dependencies to the newest resolvable releases in the current
  release train, including h2, hackney, hpax, mail, makeup, multipart, quic,
  Swoosh, and WebTransport.
- Relaxed the direct `mail` and optional `multipart` constraints to their
  current release trains so Swoosh adapter support no longer holds the lockfile
  behind.
- Backported Pleroma's ActivityPub actor `published` field so local actors advertise their creation timestamp.
- Backported Pleroma's permanent media-preview redirect behavior so GIF previews and too-small preview candidates return `301` redirects to the media proxy URL.
- Updated OpenBSD nginx ACME documentation to avoid conflicting server names during certificate acquisition.
- Removed the stale StatusNet preload-provider configuration suggestion and corrected the improved hashtag timeline cheatsheet section.
- Hardened translation and language-detection metadata so translated HTML is scrubbed before caching and language-detection features are advertised only when the detector is configured.
- Backported Pleroma's release VM busywait tuning so source releases do not waste CPU while idle.
- Backported Pleroma's auth-backend password-change flow so configured authenticators handle `/api/pleroma/change_password`, including LDAP password updates.
- Updated BSD installation docs to include libvips/vips where media-processing dependencies need it.
- Backported Pleroma's upload-dedupe sharding so new filesystem-backed media paths are spread across stable SHA-256 prefix directories instead of accumulating in one large upload directory.
- Updated OpenBSD service, relayd/httpd, nginx, ACME-renewal, login-class, PostgreSQL SCRAM/UTF-8 database initialization, daemon workdir, and dependency examples with the maintained Pleroma upstream fixes, including the corrected `/media/` alias pattern and permanent HTTP redirects.
- Backported Unix timestamp support for `date_to_asctime/1` so legacy OStatus/TwitterAPI date values emitted as integers or floats render correctly instead of falling back to an empty string.
- Restored the legacy `/api/statusnet/config(.json)` action and backported `site.safeDMMentionsEnabled` so older Pleroma-style clients can discover safe-DM mode.
- Backported reverse-proxy filename hardening so attachment responses parse common filename forms and safely quote the emitted filename.
- Backported HTTP adapter-safety handling in modern Tesla form so adapter exceptions, throws, and exits return ordinary error tuples instead of crashing callers.
- Made RichMedia background jobs unique across the full pending lifetime of the URL job, matching upstream's duplicate-work guard while preserving Unfathomably's richer RichMedia backfill pipeline.
- Backported compatible Pleroma Dialyzer cleanup around ActivityPub pipeline return types, object fetcher error specs, import-worker error wrapping, backup export unreachable branches, and CommonAPI pipeline error pass-through.
- Added Argon2 password-hash verification for Akkoma-style migrations and converted successful Argon2 logins into the local PBKDF2 password format, with regression coverage.
- Hardened LDAP SSL/STARTTLS handling so implicit LDAPS and STARTTLS both use verified certificates and hostname checks by default, support `LDAP_CACERTFILE` / `:cacertfile` CA bundle overrides, and do not continue to bind after a failed STARTTLS upgrade.
- Added direct Swoosh Mua adapter dependencies and exposed `Swoosh.Adapters.Mua` in mailer adapter suggestions.
- Kept Tesla timeout middleware off RichMedia streaming responses while preserving it for the non-streaming fallback fetch path.
- Changed follow/block/mute imports to enqueue one background job per target actor, while preserving backward compatibility for already-queued legacy batch import jobs.
- Exposed avatar and header descriptions under the `pleroma` account extension object while keeping the existing top-level fields as deprecated aliases for compatibility.
- Made outgoing ActivityPub publisher payloads include `cc: []` when the source activity has no carbon-copy recipients, matching upstream Pleroma's compatibility fix without taking the larger publisher job refactor.
- Added `multipart` as a direct optional dependency so Swoosh Mailgun support has the parser dependency it needs when configured.
- Backported Oban operational hardening from upstream Pleroma: removed the unused ingestion queue, raised background/slow queue capacity, moved slow user and instance deletion work into a dedicated delete worker, added bounded worker timeouts, and extended Oban pruner retention while preserving Lifeline.
- Added per-request Tesla middleware support to `Pleroma.HTTP` and used it to enforce configurable RichMedia HTTP timeouts.
- Made backup worker timeout configurable with a 30-minute default.
- Hardened ActivityPub C2S local `Update` validation so local clients can only update objects they are authorized to access, with rejected changesets returning clean 400 responses.
- Made the Mastodon and PieFed federation smoke harnesses more robust by using a local trusted smoke CA, avoiding executable-bit assumptions, and bounding PieFed queue-drain commands.
- Extended the PieFed federation smoke harness to resolve group-ban target actors before moderation checks, matching PieFed's requirement that banned users already be known locally before community-ban modlog entries can be applied.
- Extended Lemmy, MBin, and PieFed smoke coverage to prove local groups are advertised through the Lemmy-compatible community list and that Unfathomably group search can discover their remote communities before follow tests begin.
- Completed the reopened historical Pleroma upstream audit through row 15431, closing the 2022-2023 Rebased lineage window with explicit dispositions for every non-ancestor exception and keeping the native Vips media-preview branch deferred.
- Made the AntiMentionSpam account-age threshold configurable instead of hard-coding the upstream default.
- Rebalanced HTTP/Gun pool sizing for federation, media, uploads, and default traffic while keeping the dedicated rich-media pool.
- Removed unused RichMedia and MediaProxyWarming concurrent limiter processes after the upstream pool refactor.
- Advanced the reopened historical Pleroma upstream audit cursor through row 14800 with per-commit ancestry proof, including the inherited GoToSocial key-resolution fix.
- Aligned with upstream's object actor-strip revert so embedded object `actor` fields are preserved for compatibility.
- Backported Pleroma's PleromaAPI notification-read behavior so marking notifications read returns a simple `"ok"` response instead of re-rendering notification payloads.
- Enhanced request logging metadata for inbound ActivityPub inboxes and authenticated requests so federation logs include actor/type/path/user context without carrying low-value request IDs.
- Backported the PostgreSQL 11+ baseline cleanup by disabling PostgreSQL JIT in repo parameters, removing startup-time PostgreSQL version probing, and using `websearch_to_tsquery` directly for database search.
- Backported Pleroma's `CastAndValidate` `replace_params` option support so controllers can validate OpenAPI bodies without replacing Plug request params.
- Backported Pleroma's Dialyzer-oriented typespec cleanup across bookmarks, chats, reports, streaming, uploads, OAuth token queries, rich media, bare URI validation, and related helpers.
- Backported Pleroma's Finch redirect middleware handling and full Tesla response preservation for retryable publisher HTTP failures.
- Backported Pleroma's shared CIDR parsing helper for RemoteIp and authorized-fetch exception handling.
- Backported Pleroma's runtime-configurable test emoji loading so emoji fixtures are controlled by loader config instead of a compile-time environment branch.
- Backported Pleroma's runtime streamer send gate so stream delivery decisions use application configuration instead of a compile-time environment branch.
- Backported Pleroma's runtime-configurable uploader callback timeout so upload backend callbacks no longer depend on a compile-time Mix environment branch.
- Backported Pleroma's runtime-configurable application supervision switches so tests and smoke stacks can disable custom module loading, internal fetch initialization, background migrators, streamer registry, and all-HTTP-pool startup without compile-time environment branches.
- Kept Unfathomably's broader Misskey-family quote compatibility by retaining `_misskey_quote` emission alongside `quoteUri`, despite upstream Pleroma later dropping that extra field.
- Matched Pleroma's final media-host-validation state by not retaining the intermediate uploaded-media Host header check, avoiding breakage for alternate media-domain and reverse-proxy deployments while preserving signed media URL/path checks and sandbox headers.
- Corrected the upstream report-notification demotion audit to follow Pleroma's final query-side visibility guard instead of retaining the reverted notification-deletion hook.
- Backported Pleroma's object fetcher bang-helper cleanup so remote object normalization uses the explicit non-bang fetch result path while preserving Unfathomably's quieter transient fetch logging.
- Removed the stale `Quack.Logger` admin-config suggestion now that the Quack backend has been removed from the dependency set and ConfigDB migration path.
- Filled out Mastodon-compatible instance metadata and OpenAPI descriptions for URL character reservation, pinned-status limits, featured-tag limits, and card image descriptions.
- Tightened the default Content-Security-Policy script source so unsafe eval and wasm eval are only emitted when `:http_security, :allow_unsafe_eval` is explicitly enabled.
- Filled out Mastodon-compatible v2 instance metadata with registration URL, status URL, featured-tag limits, supported-media placeholders, and existing VAPID/translation details.
- Moved new-user digest cron work onto the background Oban queue and removed the obsolete `new_users_digest` queue entry, matching upstream Pleroma queue consolidation.
- Followed upstream Pleroma's later full revert of uploaded-media Host-header validation, avoiding alternate-domain and reverse-proxy media breakage while retaining path-safe media handling.
- Followed upstream's row-14128 revert of the temporary slow-query telemetry branch, removing the disabled-by-default hook added during the previous audit slice instead of carrying a feature upstream backed out.
- Regenerated `docs/UPSTREAM_PLEROMA_FULL_MANIFEST.md` as a compact one-row-per-upstream-commit ledger with explicit reviewed ranges, removing duplicated audit-note blocks so future Pleroma backport passes resume from a stable next-row cursor.
- Replaced stale Prometheus metrics documentation for the old `prometheus_ex` `/api/pleroma/app_metrics` path with the current PromEx `/api/metrics` endpoint and bearer-token setup.
- Kept the default source-install database pool size aligned with PostgreSQL
  limits instead of forcing the historical Soapbox dangerzone pool override
  from the shared Unfathomably defaults.

### Fixed
- Made incoming-federation regression suites explicitly enable federation so
  randomized and isolated release-test batches cannot depend on configuration
  leaked by another module.
- Fixed the admin configuration OpenAPI schema to accept floating-point JSON
  values, aligned anonymous admin tests with the 401 authentication contract,
  and refreshed admin account fixtures for alias and move metadata.
- Fixed remote ActivityPub Update side effects so omitted local-delivery
  metadata is treated as remote instead of raising during quote-authorization
  reconciliation.
- Preserved PieFed PollVote audiences on both the generated Create activity and
  its Answer object so valid audience-bearing votes pass strict addressing
  validation.
- Fixed account unfollow cleanup when a compatibility follow relationship has
  no stored `Follow` activity, so cleanup succeeds instead of returning a 500
  after removing the relationship.
- Fixed ActivityPub actor content negotiation on bare profile URLs so ActivityPub
  clients requesting actor JSON no longer receive frontend HTML.
- Fixed ActivityPub object fetches for deleted local objects so peers receive a
  `410 Gone` Tombstone response instead of a generic 404 while processing
  federated Delete activities.
- Fixed outgoing local group-root post compatibility with Discourse category
  actors by emitting Article objects for known Discourse groups while preserving
  Page objects for Threadiverse-style group peers.
- Cleaned formatting, alias ordering, numeric literal style, and line-ending
  drift so strict compile, format, and Credo validation stays clean under the
  current OTP 28 and Elixir 1.20 toolchain.
- Fixed frontend archive installation on OTP 27.1+ by skipping archive entries that resolve to directories instead of trying to write them as files.
- Removed UTF-8 BOMs from Elixir source/config files and restored corrupted controller sources that newer Elixir releases rejected or warned about during live compilation.
- Backported Pleroma's poll notification streaming improvements so completed poll notifications are created without duplicate immediate delivery and then streamed/pushed by the poll worker.
- Backported Pleroma's stricter VAPID configuration check and web-push user loading fix so push delivery no longer treats partial key configuration as enabled or requires a preloaded notification user.
- Backported Pleroma's media-proxy whitelist fallback, strict API request-path logging, `prune_code_paths: false` mix option, and PNG metadata stripping hardening.
- Removed stale MediaProxyWarmingPolicy ConcurrentLimiter configuration and synchronous test-only branching so media warming follows the upstream pool-refactor shape.
- Backported Pleroma DNSRBL, Web Push, IDNA, OAuth token, database search, and upload-filter type/spec cleanups from the May 2024 dialyzer pass.
- Backported Pleroma IPFS uploader hardening so multipart uploads use the upload HTTP pool, parse Tesla `status` correctly on delete, and report malformed gateway responses cleanly.
- Backported Pleroma's GenerateUnsetUserKeys migration safety fix so the historical migration uses a migration-local user schema instead of depending on the current Pleroma.User schema.
- Backported Pleroma's Repo.exists?-based rule validation helper so report rule_ids can be checked without loading every referenced rule.
- Fixed media proxy preview and helper fetches to respect configured HTTP client options instead of bypassing per-pool proxy settings.
- Fixed reverse proxy streaming compatibility so Cowboy-backed responses can preserve content length while other adapters keep safe chunked semantics.
- Fixed strict ApiSpec validation logging and documented missing admin notification API types for easier client/debug compatibility work.
- Fixed fake-activity notification fallback helpers to return empty receiver lists in the same shape upstream expects.
- Backported Pleroma's `pleroma_ctl` portability fix to use `realpath` instead of GNU-specific `readlink -f`.
- Stripped internal `actor` copies from outbound ActivityPub object payloads before federation, matching upstream Pleroma compatibility hardening while preserving local object storage.
- Fixed notification domain-block filtering so the relationship helper filters on the joined user actor instead of the raw activity actor binding.
- Backported Pleroma's OAuth authorization template handle rendering through `User.full_nickname/1`.
- Restored corrupted `Pleroma.Web` module references in the admin instance-document and Mastodon domain-block controllers.
- Completed object-fetch atomization for HTTP 404/410 responses by returning :not_found and keeping affected remote user/follow-counter logging at debug level.
- Completed runtime support for :activitypub, :authorized_fetch_mode_exceptions so controlled CIDR/IP exceptions are honored before unsigned ActivityPub fetches are rejected.
- Removed the stale Exiftool ReadDescription filter spec that no longer matched the upload filter callback shape.
- Fixed cached public-key helper lookups and optimistic inbox retry enqueue priority so cached users are matched correctly and Oban receives supported priorities.
- Backported Pleroma's concurrent quoteUrl object-index migration safety by disabling the migration transaction and creating the index concurrently.
- Removed stale startup checks requiring ImageMagick `mogrify` and `convert` for AnalyzeMetadata; the filter now only requires `ffprobe` in the application requirement check.
- Backported Pleroma's MRF policy module-loading guard before policy filtering and config-description introspection.
- Finished the scrobble/listen `externalLink` backport so new listens store `externalLink`, legacy `url` inputs still work, and responses expose both fields for compatibility.
- Improved chat message posting, mascot uploads, admin activation responses, and profile-directory auth skipping after the upstream Dialyzer/controller pass so client failures return explicit errors instead of opaque controller misses.
- Fixed multiple Admin, Pleroma, Twitter, and Mastodon API controllers to accept string-keyed OpenAPI-cast request bodies for affected JSON and multipart endpoints, preventing valid requests from falling through to function-clause errors.
- Fixed HTTP signature key-id fallback actor resolution so WebFinger results are matched against the current `{:ok, result}` return shape.
- Improved ActivityPub Delete side-effect diagnostics by distinguishing object deletion failures, missing deleted-object actors, and actor IDs that cannot resolve to local users.
- Hardened announcement changeset handling by backporting Pleroma's changeset entrypoint and safely accepting missing or string-keyed announcement data maps without crashing.
- Backported Pleroma's background migrator fault-rate cleanup so no-failure migration stats report 0 instead of :error.
- Fixed quote posting so quoting a status no longer implicitly mentions the
  original poster.
- Fixed server-generated frontend metadata so fallback-rendered pages advertise
  the configured favicon and /manifest.json PWA manifest.
- Backported Pleroma status language rendering so Mastodon API statuses return `null` for undetermined ActivityPub language values instead of exposing `"und"`.
- Backported Pleroma's notification enum down-migration fix so rollback recreates both `poll` and `update` notification values correctly.
- Updated rel=me metadata generation to match Pleroma's final profile-field behavior by appending profile field HTML to the bio before parsing, so profile-field rel=me links use the same selector path as bio links.
- Confirmed Pleroma's Delete side-effect notification suppression is already present, while preserving Unfathomably's intentional group and event Join notifications.
- Backported Pleroma's outbound publisher 401 handling so permanently unauthorized inbox deliveries discard cleanly instead of retrying as transient failures.
- Backported Pleroma's QTFastStart bitstring-match hardening so malformed video atoms abort fast-start rewriting and fall back to the original binary instead of raising.
- Fixed Rich Media TTL handling for Amazon URLs without query parameters so nil queries do not raise during signed-URL detection.- Corrected the remote-fetcher reachability backport so explicit remote fetch jobs can retry hosts marked unreachable while deterministic terminal misses still cancel cleanly.
- Backported Pleroma config-permission and reverse-proxy header hardening so release config checks follow symlinks and proxied responses do not forward stale upstream content-length headers.
- Backported Pleroma atom-leak fixes for PBKDF2 digest selection and import background workers by resolving only existing atoms.
- Backported Pleroma notification filtering and ReceiverWorker error wrapping fixes so notification block checks use the joined actor row and non-ok incoming federation results cannot be treated as success.
- Expanded ActivityPub empty-value filtering to drop empty lists and maps when repairing object defaults, matching newer upstream cleanup behavior.
- Cached failed media-helper framegrab URLs briefly so repeated broken video preview attempts do not keep spawning ffmpeg work.
- Backported additional Pleroma remote-fetch terminal handling so max-depth, forbidden, deleted, and deterministic remote object misses cancel cleanly, while explicit remote-fetch jobs can still probe hosts currently marked unreachable.
- Backported Pleroma signed-inbox inactive actor guards so deactivated recipients or senders receive clear bad-request responses instead of risking with-clause failures.
- Backported Pleroma account-rendering self-check behavior so hidden follow counters stay visible to the account owner even after profile HTML sanitization.
- Backported Pleroma MRF and emoji edge-case fixes for invalid subdomain regex diagnostics and extensionless stolen remote emoji filenames.
- Backported Pleroma OAuthPlug cached-user lookup cleanup so bearer-token authentication no longer performs an unused user preload before reading the cached user record.
- Backported Pleroma's Mastodon-compatible account lookup behavior so `/api/v1/accounts/lookup` skips auth and account visibility checks while retaining Unfathomably's remote group/source-aware lookup fallback.
- Backported Pleroma's StatusView stream-rendering guard so activities whose object is not loaded return `nil` through the existing safe-render path instead of crashing websocket/event rendering.
- Restored the legacy `chat:public` shout channel module behind a disabled-by-default `:shout` configuration so the existing socket route is complete without unexpectedly enabling the old public shoutbox.
- Fixed instance metadata background-image URL rendering so `/api/v1/instance` and `/api/v2/instance` preserve absolute configured URLs while still expanding local relative paths.
- Fixed AP C2S Note length validation so the configured character limit is inclusive, matching Mastodon/Pleroma expectations while still rejecting over-limit posts.
- Backported Pleroma chat-index hardening so chats whose recipient user has been deleted are filtered before rendering, matching the existing deleted-recipient regression coverage and preventing nil account rendering crashes.
- Removed fragile compile-time imports and module-plug compile dependencies from ActivityPub validators, webhook notification dispatch, and controllers so clean production compiles do not trip dependency cycles after source promotion.
- Normalized account registration reasons through the User registration changeset so all registration paths strip HTML before pending-account review storage.
- Fixed the API scope translator module so gettext placeholder macros compile without warnings under the current Elixir toolchain.
- Added actor_account_id as a deprecated alias for chat message account_id, matching older Pleroma chat API clients without changing the current response shape.
- Restored the deprecated /api/statusnet/config(.json) compatibility endpoint and legacy NodeInfo metadata.characterLimit / metadata.vapidPublicKey aliases for older Pleroma-style clients.
- Backported Pleroma's RemoteIp-aware rate-limiter fallback so missing forwarded client IP metadata disables that limiter path with a clear warning instead of rate-limiting all proxied visitors as localhost.
- Backported Pleroma's localhost/socket rate-limiter bypass so deployments bound
  to loopback without `RemoteIp` do not throttle every client behind the reverse
  proxy.
- Cleaned a stale API spec gettext require so production compilation stays
  warning-free after the rate-limiter backport.
- Fixed direct-conversation read acknowledgements so marking a conversation as
  read no longer refreshes its `updated_at` timestamp or moves it to the top of
  the conversation list.
- Backported Pleroma's ActivityPub content-type helper cleanup for local group featured and moderators collections so JSON content types keep the expected charset handling.
- Backported Pleroma's default `:instance, :chat_limit` configuration and ConfigDB description so local chat-message length enforcement always has a safe default.
- Fixed addressed inbox handling for servers that send the ActivityPub actor as an embedded object instead of a bare actor URI.
- Fixed WebFinger resolution for leading-`@` group and feed handles, and preserved actor outbox URLs for source previews discovered through WebFinger.
- Stopped feed list rendering from performing synchronous NodeInfo refreshes for hosts whose cached instance metadata is blank.
- Fixed OpenTranslate requests for posts with unknown source languages by using provider auto-detection instead of an empty source language, and by pre-detecting obvious non-Latin scripts before OpenTranslate can misread HTML as English.
- Hardened Kocaptcha validation so missing or malformed answer data returns an invalid captcha result instead of raising.
- Fixed lingering incoming federation retries from uncached object-action
  context normalization and remote featured-collection pin-limit failures so
  the receiver worker and Oban janitor classify them as terminal instead of
  retrying stale jobs.
- Fixed VAPID web-push enabled detection so valid runtime configuration is not
  mistaken for missing keys when ConfigDB or runtime loading changes keyword
  ordering or representation.
- Fixed FEP-e232 quote discovery for the specification's optional-`rel` form
  while keeping unrelated ActivityPub object links out of quote handling.
- Kept the remote post-size compatibility limit from rejecting valid local
  posts, which already pass through the instance's local character limit.
- Stopped canonicalized ActivityPub input aliases such as GoToSocial's legacy
  `approvedBy` from being restored by generic extension preservation.
- Preserved distinct Event group attribution through normalization so
  Mobilizon-style service actors can attribute events to valid same-host Group
  actors without allowing cross-host or ordinary-account claims.
- Allowed a Create actor to match a validated object's explicit actor when the
  object separately names a safe attribution, completing service-owned Event
  delivery without loosening ordinary status ownership checks.

### Security
- Wired the InboxGuard-style ActivityPub inbox guard into the runtime inbox pipeline, rejecting unsupported activity types early and limiting unsigned unknown-actor first contact to a narrow allowlist that still preserves Unfathomably group/source compatibility.
- Removed Logger runtime configuration from ConfigDB/AdminFE-facing descriptions and added a cleanup migration for persisted `:logger` ConfigDB rows, matching upstream Pleroma's hardening against live logger reconfiguration.
- Backported Pleroma's XML entity-resolution hardening by explicitly disabling entity expansion during XML parsing.
- Hardened PromEx metrics access so `/api/metrics` fails closed unless an explicit bearer token is configured, uses safe token comparison, and preserves unauthenticated metrics only as a deliberate source-config opt-in for trusted private deployments.

## [2.6.51] - 2026-06-25

### Fixed
- Reduced incoming federation retry noise by acknowledging Friendica-style `View` and `Read` receipt activities as no-op receipts.
- Fixed event API rendering so event banners and attachment links reuse the already-rendered media-proxied attachment data instead of exposing raw remote image URLs to the frontend.
- Fixed group and source list rendering so list pages use cached group counters and skip unused per-row interaction-score queries.
- Fixed remote group detail timelines so cached posts render without a synchronous remote collection refresh, embedded status group cards skip per-status interaction score queries, and uncached remote backfill work is capped to avoid minute-long page stalls.
- Fixed media proxy image failures so dead remote images can render a short-lived local placeholder instead of redirecting browsers to the original remote URL or producing noisy failed image loads.

### Changed
- Refreshed release metadata for the quiet backend compatibility, federation-health, and janitor work since 2.6.50.
- Added offset handling to federated group/source listing helpers so clients can page large source lists instead of requesting everything at once.
- Added `/api/v1/feeds` and `/api/v1/timelines/feeds` aliases for the source APIs and tightened feed classification so ordinary remote profiles stay in normal social timelines instead of the feed surface.

## [2.6.50] - 2026-06-23

### Added
- Introduced Unfathomably backend branding, package metadata, documentation links, and GitHub repository links.
- Added first-class group and source APIs for federated targets that do not behave like ordinary user accounts.
- Added group and source preview/feed support for Threadiverse-style and media-source actors.
- Added RSS and Atom feed following through synthetic source actors and scheduled refresh workers, so read-only feed entries can appear as posts that local users can boost or quote.
- Added local group membership support and group moderation surfaces.
- Added Mastodon-compatible websocket streaming support and broader streaming tests.
- Added remote replies collection refresh jobs for public remote posts, including debounced refreshes when known ancestors receive remote replies.
- Added ActivityPub alternate discovery from HTTP `Link` headers and HTML `rel="alternate"` links when object fetches land on human-readable pages.
- Added Ed25519 HTTP Signature verification for remote actors that publish W3C Multikey `publicKeyMultibase` keys or OKP `publicKeyJwk` verification methods.
- Added Mbin-compatible group collection metadata for remote and local group actors, including outbox, moderators, featured/pinned items, indexability, and moderator-only posting hints.
- Added cached remote group moderator counts from Mbin-style `attributedTo` moderator collections and exposed them in the group API.
- Added a local ActivityPub moderators collection endpoint for group actors that advertise `attributedTo`.
- Added first-class handling for Mbin-style `Lock` activities so remote software can close and reopen discussion threads.
- Added authorized Mbin-style moderator collection handling for local groups, so valid `Add`/`Remove` activities can update local group moderator roles.
- Improved Threadiverse group audience detection so public posts addressed through `audience`, `cc`, nested objects, or PeerTube-style `attributedTo` group arrays can be associated with the right local group.
- Added OpenTranslate/LibreTranslate-style translation provider documentation and Polish model coverage notes.
- Added a complete source installation guide covering Unfathomably BE, Unfathomably FE, nginx, OpenTranslate, and optional Meilisearch.
- Added a rehearsed upgrade guide for moving source installs from Rebased/Soapbox or Pleroma to Unfathomably BE and FE.
- Added Meilisearch indexing and cleanup integration for post search.
- Added janitor workers for stale remote group discussions, stale remote posts, old Oban jobs, and dormant remote-host reachability checks.

### Changed
- Updated project metadata to publish as `unfathomably-be` while retaining Pleroma-compatible module and OTP application names where clients and release tooling depend on them.
- Updated ActivityPub follower and following collection rendering to use cached counters and SQL pagination instead of loading whole collections for page rendering.
- Improved HTTP Signature key resolution for multi-key actors, separate key documents, and `verificationMethod`/`assertionMethod` style actor documents while preserving the existing RSA PEM path.
- Scoped HTTP-only fetch-origin behavior to development and test use so public production deployments keep secure fetch-origin defaults.
- Improved static-fe styling so backend-rendered post pages follow the configured site theme more closely.
- Reworked NodeInfo compatibility so Mastodon-style consumers do not need to rely on fallback behavior.

### Fixed
- Fixed remote group and source display paths that could fall back to local profile timelines.
- Fixed remote group and source item behavior so comments, likes, shares, and supported interactions can be exposed where the remote software allows them.
- Fixed remote reply discovery for group discussions where comments existed remotely but were not visible locally.
- Fixed incoming signature actor mapping for key IDs that point at separate key documents rather than the actor URL itself.
- Fixed duplicate follow insertion handling so cached follow counters are not recalculated unnecessarily.
- Fixed browser-facing issues around static asset MIME types, stale composer drafts, duplicate form IDs, and unsupported Permissions-Policy feature names.
- Fixed profile and refresh-route handling that could return server errors on deep frontend routes.
- Fixed incoming ActivityPub retry noise by treating permanent validation changeset failures as cancelled jobs and giving remote-context fetches a longer receiver timeout.
- Fixed Oban janitor cleanup for terminal incoming federation retries caused by unreachable ActivityPub objects, HTML responses, duplicate inserts, or unsafe remote update actors.
- Fixed remote object fetch races where concurrent fetches could log duplicate object insert warnings instead of returning the already-cached object.
- Fixed wrapped opaque incoming federation failures so dead remote Undo activities are cancelled instead of retrying as `{:error, :error}` forever.
- Fixed remote follow-counter refresh for NodeBB-style idless ActivityPub collections and slow partial collection responses such as Minds.
- Fixed federated target platform hints for Discourse AP actors, WordPress ActivityPub inboxes, Friendica forums, Gancio federation actors, and Lotide/Narwhal communities so working remote groups and sources keep their expected UI shape.
- Fixed Mbin HTML fallback previews to use the canonical ActivityPub thread URL as the object ID, allowing previewed magazine posts to resolve as interactable statuses when the remote serves ActivityPub JSON.
- Fixed Mbin-style group `Announce` handling so wrapped Create, Add, Remove, Like, Dislike, Undo, and Lock activities are treated as the underlying group operation rather than ordinary boosts.
- Fixed Mbin-style group `Announce` handling for wrapped Update activities.
- Fixed incoming `commentsEnabled` preservation so remote group software can accurately expose locked or open discussion threads to clients.
- Fixed stale remote actor refreshes that return an ActivityPub `Tombstone` so cached remote actors are deactivated locally instead of staying active with failed refresh noise.
- Fixed malformed cached remote public keys so signature validation fails cleanly and can fall into the retry/refresh path instead of raising from PEM decoding.
- Improved remote actor key rotation handling by preserving a bounded history of previous valid public keys and trying them as a fallback for stale signed requests.
- Reduced group/source feed query overhead by reusing cached follow lists for blocked-domain visibility checks.
- Fixed preview status resolution for remote thread mirrors whose human URL negotiates to ActivityPub with a different canonical object ID, including a guarded synthetic Create fallback for object-only previews.
- Fixed source/feed platform hints for WriteFreely collections, GoToSocial `gts.*` hosts, snac actors, verified Iceshrimp instances with opaque actor URLs, Owncast federation users, and Calckey/Misskey-family actors, allowed signed collection fetch fallback for protected source outboxes, and added cached actor-card fallback when a known profile source cannot expose preview items.
## 2.6.0

### Security

- Preload: Make generated JSON html-safe. It already was html safe because it only consists of config data that is base64 encoded, but this will keep it safe it that ever changes.
- CommonAPI: Prevent users from accessing media of other users by creating a status with reused attachment ID
- Disable XML entity resolution completely to fix a dos vulnerability

### Added

- Support for Image activities, namely from Hubzilla
- Add OAuth scope descriptions
- Allow lang attribute in status text
- OnlyMedia Upload Filter
- Implement MRF policy to reject or delist according to emojis
- (hardening) Add no_new_privs=yes to OpenRC service files
- Implement quotes
- Add unified streaming endpoint

### Fixed

- rel="me" was missing its cache
- MediaProxy responses now return a sandbox CSP header
- Filter context activities using Visibility.visible_for_user?
- UploadedMedia: Add missing disposition_type to Content-Disposition
- fix not being able to fetch flash file from remote instance
- Fix abnormal behaviour when refetching a poll
- Allow non-HTTP(s) URIs in "url" fields for compatibility with "FEP-fffd: Proxy Objects"
- Fix opengraph and twitter card meta tags
- ForceMentionsInContent: fix double mentions for Mastodon/Misskey posts
- OEmbed HTML tags are now filtered
- Restrict attachments to only uploaded files only
- Fix error 404 when deleting status of a banned user
- Fix config ownership in dockerfile to pass restriction test
- Fix user fetch completely broken if featured collection is not in a supported form
- Correctly handle the situation when a poll has both "anyOf" and "oneOf" but one of them being empty
- Fix handling report from a deactivated user
- Prevent using the .json format to bypass authorized fetch mode
- Fix mentioning punycode domains when using Markdown
- Show more informative errors when profile exceeds char limits

### Removed

- BREAKING: Support for passwords generated with `crypt(3)` (Gnu Social migration artifact)
- remove BBS/SSH feature, replaced by an external bridge.
- Remove a few unused indexes.
- Cleanup OStatus-era user upgrades and ap_enabled indicator
- Deprecate Pleroma's audio scrobbling

## 2.5.4

## Security

- Fix XML External Entity (XXE) loading vulnerability allowing to fetch arbitrary files from the server's filesystem

## 2.5.3

### Security

- Emoji pack loader sanitizes pack names
- Reduced permissions of config files and directories, distros requiring greater permissions like group-read need to pre-create the directories

## 2.5.5

## Security

- Prevent users from accessing media of other users by creating a status with reused attachment ID

## 2.5.4

## Security

- Fix XML External Entity (XXE) loading vulnerability allowing to fetch arbitrary files from the server's filesystem

## 2.5.3

### Security

- Emoji pack loader sanitizes pack names
- Reduced permissions of config files and directories, distros requiring greater permissions like group-read need to pre-create the directories

## 2.5.2

### Security

- `/proxy` endpoint now sets a Content-Security-Policy (sandbox)
- WebSocket endpoint now respects unauthenticated restrictions for streams of public posts
- OEmbed HTML tags are now filtered

### Changed

- docs: Be more explicit about the level of compatibility of OTP releases
- Set default background worker timeout to 15 minutes

### Fixed

- Atom/RSS formatting (HTML truncation, published, missing summary)
- Remove `static_fe` pipeline for `/users/:nickname/feed`
- Stop oban from retrying if validating errors occur when processing incoming data
- Make sure object refetching as used by already received polls follows MRF rules

### Removed

- BREAKING: Support for passwords generated with `crypt(3)` (Gnu Social migration artifact)

## 2.5.1

### Added

- Allow customizing instance languages

### Fixed

- Security: uploading HTTP endpoint can no longer create directories in the upload dir (internal APIs, like backup, still can do it.)
- ~ character in urls in Markdown posts are handled properly
- Exiftool upload filter will now ignore SVG files
- Fix `block_from_stranger` setting
- Fix rel="me"
- Docker images will now run properly
- Fix improper content being cached in report content
- Notification filter on object content will not operate on the ones that inherently have no content
- ZWNJ and double dots in links are parsed properly for Plain-text posts
- OTP releases will work on systems with a newer libcrypt
- Errors when running Exiftool.ReadDescription filter will not be filled into the image description

## 2.5.0 - 2022-12-23

### Removed

- MastoFE
- Quack, the logging backend that pushes to Slack channels

### Changed

- **Breaking:** Elixir >=1.11 is now required (was >= 1.9)
- Allow users to remove their emails if instance does not need email to register
- Uploadfilter `Pleroma.Upload.Filter.Exiftool` has been renamed to `Pleroma.Upload.Filter.Exiftool.StripLocation`
- **Breaking**: `/api/v1/pleroma/backups` endpoints now requires `read:backups` scope instead of `read:accounts`
- Updated the recommended pleroma.vcl configuration for Varnish to target Varnish 7.0+
- Set timeout values for Oban queues. The default is infinity and some operations may not time out on their own.
- Delete activities are federated at lowest priority
- CSP now includes wasm-unsafe-eval

### Added

- `activeMonth` and `activeHalfyear` fields in NodeInfo usage.users object
- Experimental support for Finch. Put `config :tesla, :adapter, {Tesla.Adapter.Finch, name: MyFinch}` in your secrets file to use it. Reverse Proxy will still use Hackney.
- `ForceMentionsInPostContent` MRF policy
- PleromaAPI: Add remote follow API endpoint at `POST /api/v1/pleroma/remote_interaction`
- MastoAPI: Add `GET /api/v1/accounts/lookup`
- MastoAPI: Profile Directory support
- MastoAPI: Support v2 Suggestions (handpicked accounts only)
- Ability to log slow Ecto queries by configuring `:pleroma, :telemetry, :slow_queries_logging`
- Added Phoenix LiveDashboard at `/phoenix/live_dashboard`
- Added `/manifest.json` for progressive web apps.
- MastoAPI: Support for `birthday` and `show_birthday` field in `/api/v1/accounts/update_credentials`.
- Configuration: Add `birthday_required` and `birthday_min_age` settings to provide a way to require users to enter their birth date.
- PleromaAPI: Add `GET /api/v1/pleroma/birthdays` API endpoint
- Make backend-rendered pages translatable. This includes emails. Pages returned as a HTTP response are translated using the language specified in the `userLanguage` cookie, or the `Accept-Language` header. Emails are translated using the `language` field when registering. This language can be changed by `PATCH /api/v1/accounts/update_credentials` with the `language` field.
- Add fine grained options to provide privileges to moderators and admins (e.g. delete messages, manage reports...)
- Uploadfilter `Pleroma.Upload.Filter.Exiftool.ReadDescription` returns description values to the FE so they can pre fill the image description field
- Added move account API
- Enable remote users to interact with posts
- Possibility to discover users like `user@example.org`, while Pleroma is working on `pleroma.example.org`. Additional configuration required.

### Fixed

- Subscription(Bell) Notifications: Don't create from Pipeline Ingested replies
- Handle Reject for already-accepted Follows properly
- Display OpenGraph data on alternative notice routes.
- Fix replies count for remote replies
- Fixed hashtags disappearing from the end of lines when Markdown is enabled
- ChatAPI: Add link headers
- Limited number of search results to 40 to prevent DoS attacks
- ActivityPub: fixed federation of attachment dimensions
- Fixed benchmarks
- Elixir 1.13 support
- Fixed crash when pinned_objects is nil
- Fixed slow timelines when there are a lot of deactivated users
- Fixed account deletion API
- Fixed lowercase HTTP HEAD method in the Media Proxy Preview code
- Removed useless notification call on Delete activities
- Improved performance for filtering out deactivated and invisible users
- RSS and Atom feeds for users work again
- TwitterCard meta tags conformance

## 2.4.5 - 2022-11-27

## Fixed

- Image `class` attributes not being scrubbed, allowing to exploit frontend special classes [!3792](https://git.pleroma.social/pleroma/pleroma/-/merge_requests/3792)
- Delete report notifs when demoting from superuser [!3642](https://git.pleroma.social/pleroma/pleroma/-/merge_requests/3642)
- Validate `mediaType` only by it's format rather than using a list [!3597](https://git.pleroma.social/pleroma/pleroma/-/merge_requests/3597)
- Pagination: Make mutes and blocks lists behave the same as other lists [!3693](https://git.pleroma.social/pleroma/pleroma/-/merge_requests/3693)
- Compatibility with Elixir 1.14 [!3740](https://git.pleroma.social/pleroma/pleroma/-/merge_requests/3740)
- Frontend installer: FediFE build URL [!3736](https://git.pleroma.social/pleroma/pleroma/-/merge_requests/3736)
- Streaming: Don't stream ChatMessage into the home timeline [!3738](https://git.pleroma.social/pleroma/pleroma/-/merge_requests/3738)
- Streaming: Stream local-only posts in the local timeline [!3738](https://git.pleroma.social/pleroma/pleroma/-/merge_requests/3738)
- Signatures: Fix `keyId` lookup for GoToSocial [!3725](https://git.pleroma.social/pleroma/pleroma/-/merge_requests/3725)
- Validator: Fix `replies` handling for GoToSocial [!3725](https://git.pleroma.social/pleroma/pleroma/-/merge_requests/3725)

## 2.4.4 - 2022-08-19

### Security

- Streaming API sessions will now properly disconnect if the corresponding token is revoked

## 2.4.3 - 2022-05-06

### Security

- Private `/objects/` and `/activities/` leaking if cached by authenticated user
- SweetXML library DTD bomb

## 2.4.2 - 2022-01-10

### Fixed

- Federation issues caused by HTTP pool checkout timeouts
- Compatibility with Elixir 1.13

### Upgrade notes

1. Restart Pleroma

## 2.4.1 - 2021-08-29

### Changed

- Make `mix pleroma.database set_text_search_config` run concurrently and indefinitely

### Added

- AdminAPI: Missing configuration description for StealEmojiPolicy

### Fixed

- MastodonAPI: Stream out Create activities
- MRF ObjectAgePolicy: Fix pattern matching on "published"
- TwitterAPI: Make `change_password` and `change_email` require params on body instead of query
- Subscription(Bell) Notifications: Don't create from Pipeline Ingested replies
- AdminAPI: Fix rendering reports containing a `nil` object
- Mastodon API: Activity Search fallbacks on status fetching after a DB Timeout/Error
- Mastodon API: Fix crash in Streamer related to reblogging
- AdminAPI: List available frontends when `static/frontends` folder is missing
- Make activity search properly use language-aware GIN indexes
- AdminAPI: Fix suggestions for MRF Policies

## 2.4.0 - 2021-08-08

### Changed

- **Breaking:** Configuration: `:chat, enabled` moved to `:shout, enabled` and `:instance, chat_limit` moved to `:shout, limit`
- **Breaking** Entries for simple_policy, transparency_exclusions and quarantined_instances now list both the instance and a reason.
- Support for Erlang/OTP 24
- The `application` metadata returned with statuses is no longer hardcoded. Apps that want to display these details will now have valid data for new posts after this change.
- HTTPSecurityPlug now sends a response header to opt out of Google's FLoC (Federated Learning of Cohorts) targeted advertising.
- Email address is now returned if requesting user is the owner of the user account so it can be exposed in client and FE user settings UIs.
- Improved Twittercard and OpenGraph meta tag generation including thumbnails and image dimension metadata when available.
- AdminAPI: sort users so the newest are at the top.
- ActivityPub Client-to-Server(C2S): Limitation on the type of Activity/Object are lifted as they are now passed through ObjectValidators
- MRF (`AntiFollowbotPolicy`): Bot accounts are now also considered followbots. Users can still allow bots to follow them by first following the bot.

### Added

- MRF (`FollowBotPolicy`): New MRF Policy which makes a designated local Bot account attempt to follow all users in public Notes received by your instance. Users who require approving follower requests or have #nobot in their profile are excluded.
- Return OAuth token `id` (primary key) in POST `/oauth/token`.
- AdminAPI: return `created_at` date with users.
- AdminAPI: add DELETE `/api/v1/pleroma/admin/instances/:instance` to delete all content from a remote instance.
- `AnalyzeMetadata` upload filter for extracting image/video attachment dimensions and generating blurhashes for images. Blurhashes for videos are not generated at this time.
- Attachment dimensions and blurhashes are federated when available.
- Mastodon API: support `poll` notification.
- Pinned posts federation

### Fixed

- Don't crash so hard when email settings are invalid.
- Checking activated Upload Filters for required commands.
- Remote users can no longer reappear after being deleted.
- Deactivated users may now be deleted.
- Deleting an activity with a lot of likes/boosts no longer causes a database timeout.
- Mix task `pleroma.database prune_objects`
- Fixed rendering of JSON errors on ActivityPub endpoints.
- Linkify: Parsing crash with URLs ending in unbalanced closed paren, no path separator, and no query parameters
- Try to save exported ConfigDB settings (migrate_from_db) in the system temp directory if default location is not writable.
- Uploading custom instance thumbnail via AdminAPI/AdminFE generated invalid URL to the image
- Applying ConcurrentLimiter settings via AdminAPI
- User login failures if their `notification_settings` were in a NULL state.
- Mix task `pleroma.user delete_activities` query transaction timeout is now :infinity
- MRF (`SimplePolicy`): Embedded objects are now checked. If any embedded object would be rejected, its parent is rejected. This fixes Announces leaking posts from blocked domains.
- Fixed some Markdown issues, including trailing slash in links.

### Removed

- **Breaking**: Remove deprecated `/api/qvitter/statuses/notifications/read` (replaced by `/api/v1/pleroma/notifications/read`)

## [2.3.0] - 2021-03-01

### Security

- Fixed client user agent leaking through MediaProxy

### Removed

- `:auth, :enforce_oauth_admin_scope_usage` configuration option.

### Changed

- **Breaking**: Changed `mix pleroma.user toggle_confirmed` to `mix pleroma.user confirm`
- **Breaking**: Changed `mix pleroma.user toggle_activated` to `mix pleroma.user activate/deactivate`
- **Breaking:** NSFW hashtag is no longer added on sensitive posts
- Polls now always return a `voters_count`, even if they are single-choice.
- Admin Emails: The ap id is used as the user link in emails now.
- Improved registration workflow for email confirmation and account approval modes.
- Search: When using Postgres 11+, Pleroma will use the `websearch_to_tsvector` function to parse search queries.
- Emoji: Support the full Unicode 13.1 set of Emoji for reactions, plus regional indicators.
- Deprecated `Pleroma.Uploaders.S3, :public_endpoint`. Now `Pleroma.Upload, :base_url` is the standard configuration key for all uploaders.
- Improved Apache webserver support: updated sample configuration, MediaProxy cache invalidation verified with the included sample script
- Improve OAuth 2.0 provider support. A missing `fqn` field was added to the response, but does not expose the user's email address.
- Provide redirect of external posts from `/notice/:id` to their original URL
- Admins no longer receive notifications for reports if they are the actor making the report.
- Improved Mailer configuration setting descriptions for AdminFE.
- Updated default avatar to look nicer.

<details>
  <summary>API Changes</summary>

- **Breaking:** AdminAPI changed User field `confirmation_pending` to `is_confirmed`
- **Breaking:** AdminAPI changed User field `approval_pending` to `is_approved`
- **Breaking**: AdminAPI changed User field `deactivated` to `is_active`
- **Breaking:** AdminAPI `GET /api/pleroma/admin/users/:nickname_or_id/statuses` changed response format and added the number of total users posts.
- **Breaking:** AdminAPI `GET /api/pleroma/admin/instances/:instance/statuses` changed response format and added the number of total users posts.
- Admin API: Reports now ordered by newest
- Pleroma API: `GET /api/v1/pleroma/chats` is deprecated in favor of `GET /api/v2/pleroma/chats`.
- Pleroma API: Reroute `/api/pleroma/*` to `/api/v1/pleroma/*`

</details>
- Improved hashtag timeline performance (requires a background migration).

### Added

- Reports now generate notifications for admins and mods.
- Support for local-only statuses.
- Support pagination of blocks and mutes.
- Account backup.
- Configuration: Add `:instance, autofollowing_nicknames` setting to provide a way to make accounts automatically follow new users that register on the local Pleroma instance.
- `[:activitypub, :blockers_visible]` config to control visibility of blockers.
- Ability to view remote timelines, with ex. `/api/v1/timelines/public?instance=lain.com` and streams `public:remote` and `public:remote:media`.
- The site title is now injected as a `title` tag like preloads or metadata.
- Password reset tokens now are not accepted after a certain age.
- Mix tasks to help with displaying and removing ConfigDB entries. See `mix pleroma.config`.
- OAuth form improvements: users are remembered by their cookie, the CSS is overridable by the admin, and the style has been improved.
- OAuth improvements and fixes: more secure session-based authentication (by token that could be revoked anytime), ability to revoke belonging OAuth token from any client etc.
- Ability to set ActivityPub aliases for follower migration.
- Configurable background job limits for RichMedia (link previews) and MediaProxyWarmingPolicy
- Ability to define custom HTTP headers per each frontend
- MRF (`NoEmptyPolicy`): New MRF Policy which will deny empty statuses or statuses of only mentions from being created by local users
- New users will receive a simple email confirming their registration if no other emails will be dispatched. (e.g., Welcome, Confirmation, or Approval Required)

<details>
  <summary>API Changes</summary>
- Admin API: (`GET /api/pleroma/admin/users`) filter users by `unconfirmed` status and `actor_type`.
- Admin API: OpenAPI spec for the user-related operations
- Pleroma API: `GET /api/v2/pleroma/chats` added. It is exactly like `GET /api/v1/pleroma/chats` except supports pagination.
- Pleroma API: Add `idempotency_key` to the chat message entity that can be used for optimistic message sending.
- Pleroma API: (`GET /api/v1/pleroma/federation_status`) Add a way to get a list of unreachable instances.
- Mastodon API: User and conversation mutes can now auto-expire if `expires_in` parameter was given while adding the mute.
- Admin API: An endpoint to manage frontends.
- Streaming API: Add follow relationships updates.
- WebPush: Introduce `pleroma:chat_mention` and `pleroma:emoji_reaction` notification types.
- Mastodon API: Add monthly active users to `/api/v1/instance` (`pleroma.stats.mau`).
- Mastodon API: Home, public, hashtag & list timelines accept `only_media`, `remote` & `local` parameters for filtration.
- Mastodon API: `/api/v1/accounts/:id` & `/api/v1/mutes` endpoints accept `with_relationships` parameter and return filled `pleroma.relationship` field.
- Mastodon API: Endpoint to remove a conversation (`DELETE /api/v1/conversations/:id`).
- Mastodon API: `expires_in` in the scheduled post `params` field on `/api/v1/statuses` and `/api/v1/scheduled_statuses/:id` endpoints.
</details>

### Fixed

- Users with `is_discoverable` field set to false (default value) will appear in in-service search results but be hidden from external services (search bots etc.).
- Streaming API: Posts and notifications are not dropped, when CLI task is executing.
- Creating incorrect IPv4 address-style HTTP links when encountering certain numbers.
- Reblog API Endpoint: Do not set visibility parameter to public by default and let CommonAPI to infer it from status, so a user can reblog their private status without explicitly setting reblog visibility to private.
- Tag URLs in statuses are now absolute
- Removed duplicate jobs to purge expired activities
- File extensions of some attachments were incorrectly changed. This feature has been disabled for now.
- Mix task pleroma.instance creates missing parent directories if the configuration or SQL output paths are changed.

<details>
  <summary>API Changes</summary>
  - Mastodon API: Current user is now included in conversation if it's the only participant.
  - Mastodon API: Fixed last_status.account being not filled with account data.
  - Mastodon API: Fix not being able to add or remove multiple users at once in lists.
  - Mastodon API: Fixed own_votes being not returned with poll data.
  - Mastodon API: Fixed creation of scheduled posts with polls.
  - Mastodon API: Support for expires_in/expires_at in the Filters.
</details>

## [2.2.2] - 2021-01-18

### Fixed

- StealEmojiPolicy creates dir for emojis, if it doesn't exist.
- Updated `elixir_make` to a non-retired version

### Upgrade notes

1. Restart Pleroma

## [2.2.1] - 2020-12-22

### Changed

- Updated Pleroma FE

### Fixed

- Config generation: rename `Pleroma.Upload.Filter.ExifTool` to `Pleroma.Upload.Filter.Exiftool`.
- S3 Uploads with Elixir 1.11.
- Mix task pleroma.user delete_activities for source installations.
- Search: RUM index search speed has been fixed.
- Rich Media Previews sometimes showed the wrong preview due to a bug following redirects.
- Fixes for the autolinker.
- Forwarded reports duplication from Pleroma instances.
- Emoji Reaction activity filtering from blocked and muted accounts.

- <details>
    <summary>API</summary>
  - Statuses were not displayed for Mastodon forwarded reports.
  </details>

### Upgrade notes

1. Restart Pleroma

## [2.2.0] - 2020-11-12

### Security

- Fixed the possibility of using file uploads to spoof posts.

### Changed

- **Breaking** Requires `libmagic` (or `file`) to guess file types.
- **Breaking:** App metrics endpoint (`/api/pleroma/app_metrics`) is disabled by default, check `docs/API/prometheus.md` on enabling and configuring.
- **Breaking:** Pleroma Admin API: emoji packs and files routes changed.
- **Breaking:** Sensitive/NSFW statuses no longer disable link previews.
- Search: Users are now findable by their urls.
- Renamed `:await_up_timeout` in `:connections_pool` namespace to `:connect_timeout`, old name is deprecated.
- Renamed `:timeout` in `pools` namespace to `:recv_timeout`, old name is deprecated.
- The `discoverable` field in the `User` struct will now add a NOINDEX metatag to profile pages when false.
- Users with the `is_discoverable` field set to false will not show up in searches ([bug](https://git.pleroma.social/pleroma/pleroma/-/issues/2301)).
- Minimum lifetime for ephmeral activities changed to 10 minutes and made configurable (`:min_lifetime` option).
- Introduced optional dependencies on `ffmpeg`, `ImageMagick`, `exiftool` software packages. Please refer to `docs/installation/optional/media_graphics_packages.md`.
- <details>
  <summary>API Changes</summary>
- API: Empty parameter values for integer parameters are now ignored in non-strict validaton mode.
</details>

### Removed

- **Breaking:** `Pleroma.Workers.Cron.StatsWorker` setting from Oban `:crontab` (moved to a simpler implementation).
- **Breaking:** `Pleroma.Workers.Cron.ClearOauthTokenWorker` setting from Oban `:crontab` (moved to scheduled jobs).
- **Breaking:** `Pleroma.Workers.Cron.PurgeExpiredActivitiesWorker` setting from Oban `:crontab` (moved to scheduled jobs).
- Removed `:managed_config` option. In practice, it was accidentally removed with 2.0.0 release when frontends were
  switched to a new configuration mechanism, however it was not officially removed until now.

### Added

- Media preview proxy (requires `ffmpeg` and `ImageMagick` to be installed and media proxy to be enabled; see `:media_preview_proxy` config for more details).
- Mix tasks for controlling user account confirmation status in bulk (`mix pleroma.user confirm_all` and `mix pleroma.user unconfirm_all`)
- Mix task for sending confirmation emails to all unconfirmed users (`mix pleroma.email resend_confirmation_emails`)
- Mix task option for force-unfollowing relays
- App metrics: ability to restrict access to specified IP whitelist.

<details>
  <summary>API Changes</summary>

- Admin API: Importing emoji from a zip file
- Pleroma API: Importing the mutes users from CSV files.
- Pleroma API: Pagination for remote/local packs and emoji.

</details>

### Fixed

- Add documented-but-missing chat pagination.
- Allow sending out emails again.
- Allow sending chat messages to yourself
- OStatus / static FE endpoints: fixed inaccessibility for anonymous users on non-federating instances, switched to handling per `:restrict_unauthenticated` setting.
- Fix remote users with a whitespace name.

### Upgrade notes

1. Install libmagic and development headers (`libmagic-dev` on Ubuntu/Debian, `file-dev` on Alpine Linux)
2. Run database migrations (inside Pleroma directory):

- OTP: `./bin/pleroma_ctl migrate`
- From Source: `mix ecto.migrate`

3. Restart Pleroma

## [2.1.2] - 2020-09-17

### Security

- Fix most MRF rules either crashing or not being applied to objects passed into the Common Pipeline (ChatMessage, Question, Answer, Audio, Event).

### Fixed

- Welcome Chat messages preventing user registration with MRF Simple Policy applied to the local instance.
- Mastodon API: the public timeline returning an error when the `reply_visibility` parameter is set to `self` for an unauthenticated user.
- Mastodon Streaming API: Handler crashes on authentication failures, resulting in error logs.
- Mastodon Streaming API: Error logs on client pings.
- Rich media: Log spam on failures. Now the error is only logged once per attempt.

### Changed

- Rich Media: A HEAD request is now done to the url, to ensure it has the appropriate content type and size before proceeding with a GET.

### Upgrade notes

1. Restart Pleroma

## [2.1.1] - 2020-09-08

### Security

- Fix possible DoS in Mastodon API user search due to an error in match clauses, leading to an infinite recursion and subsequent OOM with certain inputs.
- Fix metadata leak for accounts and statuses on private instances.
- Fix possible DoS in Admin API search using an atom leak vulnerability. Authentication with admin rights was required to exploit.

### Changed

- **Breaking:** The metadata providers RelMe and Feed are no longer configurable. RelMe should always be activated and Feed only provides a <link> header tag for the actual RSS/Atom feed when the instance is public.
- Improved error message when cmake is not available at build stage.

### Added

- Rich media failure tracking (along with `:failure_backoff` option).

<details>
  <summary>Admin API Changes</summary>

- Add `PATCH /api/pleroma/admin/instance_document/:document_name` to modify the Terms of Service and Instance Panel HTML pages via Admin API
</details>

### Fixed

- Default HTTP adapter not respecting pool setting, leading to possible OOM.
- Fixed uploading webp images when the Exiftool Upload Filter is enabled by skipping them
- Mastodon API: Search parameter `following` now correctly returns the followings rather than the followers
- Mastodon API: Timelines hanging for (`number of posts with links * rich media timeout`) in the worst case.
  Reduced to just rich media timeout.
- Mastodon API: Cards being wrong for preview statuses due to cache key collision.
- Password resets no longer processed for deactivated accounts.
- Favicon scraper raising exceptions on URLs longer than 255 characters.

## [2.1.0] - 2020-08-28

### Changed

- **Breaking:** The default descriptions on uploads are now empty. The old behavior (filename as default) can be configured, see the cheat sheet.
- **Breaking:** Added the ObjectAgePolicy to the default set of MRFs. This will delist and strip the follower collection of any message received that is older than 7 days. This will stop users from seeing very old messages in the timelines. The messages can still be viewed on the user's page and in conversations. They also still trigger notifications.
- **Breaking:** Elixir >=1.9 is now required (was >= 1.8)
- **Breaking:** Configuration: `:auto_linker, :opts` moved to `:pleroma, Pleroma.Formatter`. Old config namespace is deprecated.
- **Breaking:** Configuration: `:instance, welcome_user_nickname` moved to `:welcome, :direct_message, :sender_nickname`, `:instance, :welcome_message` moved to `:welcome, :direct_message, :message`. Old config namespace is deprecated.
- **Breaking:** LDAP: Fallback to local database authentication has been removed for security reasons and lack of a mechanism to ensure the passwords are synchronized when LDAP passwords are updated.
- **Breaking** Changed defaults for `:restrict_unauthenticated` so that when `:instance, :public` is set to `false` then all `:restrict_unauthenticated` items be effectively set to `true`. If you'd like to allow unauthenticated access to specific API endpoints on a private instance, please explicitly set `:restrict_unauthenticated` to non-default value in `config/prod.secret.exs`.
- In Conversations, return only direct messages as `last_status`
- Using the `only_media` filter on timelines will now exclude reblog media
- MFR policy to set global expiration for all local Create activities
- OGP rich media parser merged with TwitterCard
- Configuration: `:instance, rewrite_policy` moved to `:mrf, policies`, `:instance, :mrf_transparency` moved to `:mrf, :transparency`, `:instance, :mrf_transparency_exclusions` moved to `:mrf, :transparency_exclusions`. Old config namespace is deprecated.
- Configuration: `:media_proxy, whitelist` format changed to host with scheme (e.g. `http://example.com` instead of `example.com`). Domain format is deprecated.

<details>
  <summary>API Changes</summary>

- **Breaking:** Pleroma API: The routes to update avatar, banner and background have been removed.
- **Breaking:** Image description length is limited now.
- **Breaking:** Emoji API: changed methods and renamed routes.
- **Breaking:** Notification Settings API for suppressing notifications has been simplified down to `block_from_strangers`.
- **Breaking:** Notification Settings API option for hiding push notification contents has been renamed to `hide_notification_contents`.
- MastodonAPI: Allow removal of avatar, banner and background.
- Streaming: Repeats of a user's posts will no longer be pushed to the user's stream.
- Mastodon API: Added `pleroma.metadata.fields_limits` to /api/v1/instance
- Mastodon API: On deletion, returns the original post text.
- Mastodon API: Add `pleroma.unread_count` to the Marker entity.
- Mastodon API: Added `pleroma.metadata.post_formats` to /api/v1/instance
- Mastodon API (legacy): Allow query parameters for `/api/v1/domain_blocks`, e.g. `/api/v1/domain_blocks?domain=badposters.zone`
- Mastodon API: Make notifications about statuses from muted users and threads read automatically
- Pleroma API: `/api/pleroma/captcha` responses now include `seconds_valid` with an integer value.

</details>

<details>
  <summary>Admin API Changes</summary>

- **Breaking** Changed relay `/api/pleroma/admin/relay` endpoints response format.
- Status visibility stats: now can return stats per instance.
- Mix task to refresh counter cache (`mix pleroma.refresh_counter_cache`)

</details>

### Removed

- **Breaking:** removed `with_move` parameter from notifications timeline.

### Added

- Frontends: Add mix task to install frontends.
- Frontends: Add configurable frontends for primary and admin fe.
- Configuration: Added a blacklist for email servers.
- Chats: Added `accepts_chat_messages` field to user, exposed in APIs and federation.
- Chats: Added support for federated chats. For details, see the docs.
- ActivityPub: Added support for existing AP ids for instances migrated from Mastodon.
- Instance: Add `background_image` to configuration and `/api/v1/instance`
- Instance: Extend `/api/v1/instance` with Pleroma-specific information.
- NodeInfo: `pleroma:api/v1/notifications:include_types_filter` to the `features` list.
- NodeInfo: `pleroma_emoji_reactions` to the `features` list.
- Configuration: `:restrict_unauthenticated` setting, restrict access for unauthenticated users to timelines (public and federate), user profiles and statuses.
- Configuration: Add `:database_config_whitelist` setting to whitelist settings which can be configured from AdminFE.
- Configuration: `filename_display_max_length` option to set filename truncate limit, if filename display enabled (0 = no limit).
- New HTTP adapter [gun](https://github.com/ninenines/gun). Gun adapter requires minimum OTP version of 22.2 otherwise Pleroma won’t start. For hackney OTP update is not required.
- Mix task to create trusted OAuth App.
- Mix task to reset MFA for user accounts
- Notifications: Added `follow_request` notification type.
- Added `:reject_deletes` group to SimplePolicy
- MRF (`EmojiStealPolicy`): New MRF Policy which allows to automatically download emojis from remote instances
- Support pagination in emoji packs API (for packs and for files in pack)
- Support for viewing instances favicons next to posts and accounts
- Added Pleroma.Upload.Filter.Exiftool as an alternate EXIF stripping mechanism targeting GPS/location metadata.
- "By approval" registrations mode.
- Configuration: Added `:welcome` settings for the welcome message to newly registered users. You can send a welcome message as a direct message, chat or email.
- Ability to hide favourites and emoji reactions in the API with `[:instance, :show_reactions]` config.

<details>
  <summary>API Changes</summary>

- Mastodon API: Add pleroma.parent_visible field to statuses.
- Mastodon API: Extended `/api/v1/instance`.
- Mastodon API: Support for `include_types` in `/api/v1/notifications`.
- Mastodon API: Added `/api/v1/notifications/:id/dismiss` endpoint.
- Mastodon API: Add support for filtering replies in public and home timelines.
- Mastodon API: Support for `bot` field in `/api/v1/accounts/update_credentials`.
- Mastodon API: Support irreversible property for filters.
- Mastodon API: Add pleroma.favicon field to accounts.
- Admin API: endpoints for create/update/delete OAuth Apps.
- Admin API: endpoint for status view.
- OTP: Add command to reload emoji packs
</details>

### Fixed

- Fix list pagination and other list issues.
- Support pagination in conversations API
- **Breaking**: SimplePolicy `:reject` and `:accept` allow deletions again
- Fix follower/blocks import when nicknames starts with @
- Filtering of push notifications on activities from blocked domains
- Resolving Peertube accounts with Webfinger
- `blob:` urls not being allowed by connect-src CSP
- Mastodon API: fix `GET /api/v1/notifications` not returning the full result set
- Rich Media Previews for Twitter links
- Admin API: fix `GET /api/pleroma/admin/users/:nickname/credentials` returning 404 when getting the credentials of a remote user while `:instance, :limit_to_local_content` is set to `:unauthenticated`
- Fix CSP policy generation to include remote Captcha services
- Fix edge case where MediaProxy truncates media, usually caused when Caddy is serving content for the other Federated instance.
- Emoji Packs could not be listed when instance was set to `public: false`
- Fix whole_word always returning false on filter get requests
- Migrations not working on OTP releases if the database was connected over ssl
- Fix relay following

## [2.0.7] - 2020-06-13

### Security

- Fix potential DoSes exploiting atom leaks in rich media parser and the `UserAllowListPolicy` MRF policy

### Fixed

- CSP: not allowing images/media from every host when mediaproxy is disabled
- CSP: not adding mediaproxy base url to image/media hosts
- StaticFE missing the CSS file

### Upgrade notes

1. Restart Pleroma

## [2.0.6] - 2020-06-09

### Security

- CSP: harden `image-src` and `media-src` when MediaProxy is used

### Fixed

- AP C2S: Fix pagination in inbox/outbox
- Various compilation errors on OTP 23
- Mastodon API streaming: Repeats from muted threads not being filtered

### Changed

- Various database performance improvements

### Upgrade notes

1. Run database migrations (inside Pleroma directory):

- OTP: `./bin/pleroma_ctl migrate`
- From Source: `mix ecto.migrate`

2. Restart Pleroma

## [2.0.5] - 2020-05-13

### Security

- Fix possible private status leaks in Mastodon Streaming API

### Fixed

- Crashes when trying to block a user if block federation is disabled
- Not being able to start the instance without `erlang-eldap` installed
- Users with bios over the limit getting rejected
- Follower counters not being updated on incoming follow accepts

### Upgrade notes

1. Restart Pleroma

## [2.0.4] - 2020-05-10

### Security

- AP C2S: Fix a potential DoS by creating nonsensical objects that break timelines

### Fixed

- Peertube user lookups not working
- `InsertSkeletonsForDeletedUsers` migration failing on some instances
- Healthcheck reporting the number of memory currently used, rather than allocated in total
- LDAP not being usable in OTP releases
- Default apache configuration having tls chain issues

### Upgrade notes

#### Apache only

1. Remove the following line from your config:

```
    SSLCertificateFile      /etc/letsencrypt/live/${servername}/cert.pem
```

#### Everyone

1. Restart Pleroma

## [2.0.3] - 2020-05-02

### Security

- Disallow re-registration of previously deleted users, which allowed viewing direct messages addressed to them
- Mastodon API: Fix `POST /api/v1/follow_requests/:id/authorize` allowing to force a follow from a local user even if they didn't request to follow
- CSP: Sandbox uploads

### Fixed

- Notifications from blocked domains
- Potential federation issues with Mastodon versions before 3.0.0
- HTTP Basic Authentication permissions issue
- Follow/Block imports not being able to find the user if the nickname started with an `@`
- Instance stats counting internal users
- Inability to run a From Source release without git
- ObjectAgePolicy didn't filter out old messages
- `blob:` urls not being allowed by CSP

### Added

- NodeInfo: ObjectAgePolicy settings to the `federation` list.
- Follow request notifications
<details>
  <summary>API Changes</summary>
- Admin API: `GET /api/pleroma/admin/need_reboot`.
</details>

### Upgrade notes

1. Restart Pleroma
2. Run database migrations (inside Pleroma directory):

- OTP: `./bin/pleroma_ctl migrate`
- From Source: `mix ecto.migrate`

3. Reset status visibility counters (inside Pleroma directory):

- OTP: `./bin/pleroma_ctl refresh_counter_cache`
- From Source: `mix pleroma.refresh_counter_cache`

## [2.0.2] - 2020-04-08

### Added

- Support for Funkwhale's `Audio` activity
- Admin API: `PATCH /api/pleroma/admin/users/:nickname/update_credentials`

### Fixed

- Blocked/muted users still generating push notifications
- Input textbox for bio ignoring newlines
- OTP: Inability to use PostgreSQL databases with SSL
- `user delete_activities` breaking when trying to delete already deleted posts
- Incorrect URL for Funkwhale channels

### Upgrade notes

1. Restart Pleroma

## [2.0.1] - 2020-03-15

### Security

- Static-FE: Fix remote posts not being sanitized

### Fixed

- Rate limiter crashes when there is no explicitly specified ip in the config
- 500 errors when no `Accept` header is present if Static-FE is enabled
- Instance panel not being updated immediately due to wrong `Cache-Control` headers
- Statuses posted with BBCode/Markdown having unnecessary newlines in Pleroma-FE
- OTP: Fix some settings not being migrated to in-database config properly
- No `Cache-Control` headers on attachment/media proxy requests
- Character limit enforcement being off by 1
- Mastodon Streaming API: hashtag timelines not working

### Changed

- BBCode and Markdown formatters will no longer return any `\n` and only use `<br/>` for newlines
- Mastodon API: Allow registration without email if email verification is not enabled

### Upgrade notes

#### Nginx only

1. Remove `proxy_ignore_headers Cache-Control;` and `proxy_hide_header  Cache-Control;` from your config.

#### Everyone

1. Run database migrations (inside Pleroma directory):

- OTP: `./bin/pleroma_ctl migrate`
- From Source: `mix ecto.migrate`

2. Restart Pleroma

## [2.0.0] - 2019-03-08

### Security

- Mastodon API: Fix being able to request enormous amount of statuses in timelines leading to DoS. Now limited to 40 per request.

### Removed

- **Breaking**: Removed 1.0+ deprecated configurations `Pleroma.Upload, :strip_exif` and `:instance, :dedupe_media`
- **Breaking**: OStatus protocol support
- **Breaking**: MDII uploader
- **Breaking**: Using third party engines for user recommendation
<details>
  <summary>API Changes</summary>

- **Breaking**: AdminAPI: migrate_from_db endpoint
</details>

### Changed

- **Breaking:** Pleroma won't start if it detects unapplied migrations
- **Breaking:** Elixir >=1.8 is now required (was >= 1.7)
- **Breaking:** `Pleroma.Plugs.RemoteIp` and `:rate_limiter` enabled by default. Please ensure your reverse proxy forwards the real IP!
- **Breaking:** attachment links (`config :pleroma, :instance, no_attachment_links` and `config :pleroma, Pleroma.Upload, link_name`) disabled by default
- **Breaking:** OAuth: defaulted `[:auth, :enforce_oauth_admin_scope_usage]` setting to `true` which demands `admin` OAuth scope to perform admin actions (in addition to `is_admin` flag on User); make sure to use bundled or newer versions of AdminFE & PleromaFE to access admin / moderator features.
- **Breaking:** Dynamic configuration has been rearchitected. The `:pleroma, :instance, dynamic_configuration` setting has been replaced with `config :pleroma, configurable_from_database`. Please backup your configuration to a file and run the migration task to ensure consistency with the new schema.
- **Breaking:** `:instance, no_attachment_links` has been replaced with `:instance, attachment_links` which still takes a boolean value but doesn't use double negative language.
- Replaced [pleroma_job_queue](https://git.pleroma.social/pleroma/pleroma_job_queue) and `Pleroma.Web.Federator.RetryQueue` with [Oban](https://github.com/sorentwo/oban) (see [`docs/config.md`](docs/config.md) on migrating customized worker / retry settings)
- Introduced [quantum](https://github.com/quantum-elixir/quantum-core) job scheduler
- Enabled `:instance, extended_nickname_format` in the default config
- Add `rel="ugc"` to all links in statuses, to prevent SEO spam
- Extract RSS functionality from OStatus
- MRF (Simple Policy): Also use `:accept`/`:reject` on the actors rather than only their activities
- OStatus: Extract RSS functionality
- Deprecated `User.Info` embedded schema (fields moved to `User`)
- Store status data inside Flag activity
- Deprecated (reorganized as `UserRelationship` entity) User fields with user AP IDs (`blocks`, `mutes`, `muted_reblogs`, `muted_notifications`, `subscribers`).
- Rate limiter is now disabled for localhost/socket (unless remoteip plug is enabled)
- Logger: default log level changed from `warn` to `info`.
- Config mix task `migrate_to_db` truncates `config` table before migrating the config file.
- Allow account registration without an email
- Default to `prepare: :unnamed` in the database configuration.
- Instance stats are now loaded on startup instead of being empty until next hourly job.
<details>
  <summary>API Changes</summary>

- **Breaking** EmojiReactions: Change endpoints and responses to align with Mastodon
- **Breaking** Admin API: `PATCH /api/pleroma/admin/users/:nickname/force_password_reset` is now `PATCH /api/pleroma/admin/users/force_password_reset` (accepts `nicknames` array in the request body)
- **Breaking:** Admin API: Return link alongside with token on password reset
- **Breaking:** Admin API: `PUT /api/pleroma/admin/reports/:id` is now `PATCH /api/pleroma/admin/reports`, see admin_api.md for details
- **Breaking:** `/api/pleroma/admin/users/invite_token` now uses `POST`, changed accepted params and returns full invite in json instead of only token string.
- **Breaking** replying to reports is now "report notes", endpoint changed from `POST /api/pleroma/admin/reports/:id/respond` to `POST /api/pleroma/admin/reports/:id/notes`
- Mastodon API: stopped sanitizing display names, field names and subject fields since they are supposed to be treated as plaintext
- Admin API: Return `total` when querying for reports
- Mastodon API: Return `pleroma.direct_conversation_id` when creating a direct message (`POST /api/v1/statuses`)
- Admin API: Return link alongside with token on password reset
- Admin API: Support authentication via `x-admin-token` HTTP header
- Mastodon API: Add `pleroma.direct_conversation_id` to the status endpoint (`GET /api/v1/statuses/:id`)
- Mastodon API: `pleroma.thread_muted` to the Status entity
- Mastodon API: Mark the direct conversation as read for the author when they send a new direct message
- Mastodon API, streaming: Add `pleroma.direct_conversation_id` to the `conversation` stream event payload.
- Admin API: Render whole status in grouped reports
- Mastodon API: User timelines will now respect blocks, unless you are getting the user timeline of somebody you blocked (which would be empty otherwise).
- Mastodon API: Favoriting / Repeating a post multiple times will now return the identical response every time. Before, executing that action twice would return an error ("already favorited") on the second try.
- Mastodon API: Limit timeline requests to 3 per timeline per 500ms per user/ip by default.
- Admin API: `PATCH /api/pleroma/admin/users/:nickname/credentials` and `GET /api/pleroma/admin/users/:nickname/credentials`
</details>

### Added

- `:chat_limit` option to limit chat characters.
- `cleanup_attachments` option to remove attachments along with statuses. Does not affect duplicate files and attachments without status. Enabling this will increase load to database when deleting statuses on larger instances.
- Refreshing poll results for remote polls
- Authentication: Added rate limit for password-authorized actions / login existence checks
- Static Frontend: Add the ability to render user profiles and notices server-side without requiring JS app.
- Mix task to re-count statuses for all users (`mix pleroma.count_statuses`)
- Mix task to list all users (`mix pleroma.user list`)
- Mix task to send a test email (`mix pleroma.email test`)
- Support for `X-Forwarded-For` and similar HTTP headers which used by reverse proxies to pass a real user IP address to the backend. Must not be enabled unless your instance is behind at least one reverse proxy (such as Nginx, Apache HTTPD or Varnish Cache).
- MRF: New module which handles incoming posts based on their age. By default, all incoming posts that are older than 2 days will be unlisted and not shown to their followers.
- User notification settings: Add `privacy_option` option.
- Support for custom Elixir modules (such as MRF policies)
- User settings: Add _This account is a_ option.
- A new users admin digest email
- OAuth: admin scopes support (relevant setting: `[:auth, :enforce_oauth_admin_scope_usage]`).
- Add an option `authorized_fetch_mode` to require HTTP signatures for AP fetches.
- ActivityPub: support for `replies` collection (output for outgoing federation & fetching on incoming federation).
- Mix task to refresh counter cache (`mix pleroma.refresh_counter_cache`)
<details>
  <summary>API Changes</summary>

- Job queue stats to the healthcheck page
- Admin API: Add ability to fetch reports, grouped by status `GET /api/pleroma/admin/grouped_reports`
- Admin API: Add ability to require password reset
- Mastodon API: Account entities now include `follow_requests_count` (planned Mastodon 3.x addition)
- Pleroma API: `GET /api/v1/pleroma/accounts/:id/scrobbles` to get a list of recently scrobbled items
- Pleroma API: `POST /api/v1/pleroma/scrobble` to scrobble a media item
- Mastodon API: Add `upload_limit`, `avatar_upload_limit`, `background_upload_limit`, and `banner_upload_limit` to `/api/v1/instance`
- Mastodon API: Add `pleroma.unread_conversation_count` to the Account entity
- OAuth: support for hierarchical permissions / [Mastodon 2.4.3 OAuth permissions](https://docs.joinmastodon.org/api/permissions/)
- Metadata Link: Atom syndication Feed
- Mix task to re-count statuses for all users (`mix pleroma.count_statuses`)
- Mastodon API: Add `exclude_visibilities` parameter to the timeline and notification endpoints
- Admin API: `/users/:nickname/toggle_activation` endpoint is now deprecated in favor of: `/users/activate`, `/users/deactivate`, both accept `nicknames` array
- Admin API: Multiple endpoints now require `nicknames` array, instead of singe `nickname`:
  - `POST/DELETE /api/pleroma/admin/users/:nickname/permission_group/:permission_group` are deprecated in favor of: `POST/DELETE /api/pleroma/admin/users/permission_group/:permission_group`
  - `DELETE /api/pleroma/admin/users` (`nickname` query param or `nickname` sent in JSON body) is deprecated in favor of: `DELETE /api/pleroma/admin/users` (`nicknames` query array param or `nicknames` sent in JSON body)
- Admin API: Add `GET /api/pleroma/admin/relay` endpoint - lists all followed relays
- Pleroma API: `POST /api/v1/pleroma/conversations/read` to mark all conversations as read
- ActivityPub: Support `Move` activities
- Mastodon API: Add `/api/v1/markers` for managing timeline read markers
- Mastodon API: Add the `recipients` parameter to `GET /api/v1/conversations`
- Configuration: `feed` option for user atom feed.
- Pleroma API: Add Emoji reactions
- Admin API: Add `/api/pleroma/admin/instances/:instance/statuses` - lists all statuses from a given instance
- Admin API: Add `/api/pleroma/admin/users/:nickname/statuses` - lists all statuses from a given user
- Admin API: `PATCH /api/pleroma/users/confirm_email` to confirm email for multiple users, `PATCH /api/pleroma/users/resend_confirmation_email` to resend confirmation email for multiple users
- ActivityPub: Configurable `type` field of the actors.
- Mastodon API: `/api/v1/accounts/:id` has `source/pleroma/actor_type` field.
- Mastodon API: `/api/v1/update_credentials` accepts `actor_type` field.
- Captcha: Support native provider
- Captcha: Enable by default
- Mastodon API: Add support for `account_id` param to filter notifications by the account
- Mastodon API: Add `emoji_reactions` property to Statuses
- Mastodon API: Change emoji reaction reply format
- Notifications: Added `pleroma:emoji_reaction` notification type
- Mastodon API: Change emoji reaction reply format once more
- Configuration: `feed.logo` option for tag feed.
- Tag feed: `/tags/:tag.rss` - list public statuses by hashtag.
- Mastodon API: Add `reacted` property to `emoji_reactions`
- Pleroma API: Add reactions for a single emoji.
- ActivityPub: `[:activitypub, :note_replies_output_limit]` setting sets the number of note self-replies to output on outgoing federation.
- Admin API: `GET /api/pleroma/admin/stats` to get status count by visibility scope
- Admin API: `GET /api/pleroma/admin/statuses` - list all statuses (accepts `godmode` and `local_only`)
</details>

### Fixed

- Report emails now include functional links to profiles of remote user accounts
- Not being able to log in to some third-party apps when logged in to MastoFE
- MRF: `Delete` activities being exempt from MRF policies
- OTP releases: Not being able to configure OAuth expired token cleanup interval
- OTP releases: Not being able to configure HTML sanitization policy
- OTP releases: Not being able to change upload limit (again)
- Favorites timeline now ordered by favorite date instead of post date
- Support for cancellation of a follow request
<details>
  <summary>API Changes</summary>

- Mastodon API: Fix private and direct statuses not being filtered out from the public timeline for an authenticated user (`GET /api/v1/timelines/public`)
- Mastodon API: Inability to get some local users by nickname in `/api/v1/accounts/:id_or_nickname`
- AdminAPI: If some status received reports both in the "new" format and "old" format it was considered reports on two different statuses (in the context of grouped reports)
- Admin API: Error when trying to update reports in the "old" format
- Mastodon API: Marking a conversation as read (`POST /api/v1/conversations/:id/read`) now no longer brings it to the top in the user's direct conversation list
</details>

## [1.1.9] - 2020-02-10

### Fixed

- OTP: Inability to set the upload limit (again)
- Not being able to pin polls
- Streaming API: incorrect handling of reblog mutes
- Rejecting the user when field length limit is exceeded
- OpenGraph provider: html entities in descriptions

## [1.1.8] - 2020-01-10

### Fixed

- Captcha generation issues
- Returned Kocaptcha endpoint to configuration
- Captcha validity is now 5 minutes

## [1.1.7] - 2019-12-13

### Fixed

- OTP: Inability to set the upload limit
- OTP: Inability to override node name/distribution type to run 2 Pleroma instances on the same machine

### Added

- Integrated captcha provider

### Changed

- Captcha enabled by default
- Default Captcha provider changed from `Pleroma.Captcha.Kocaptcha` to `Pleroma.Captcha.Native`
- Better `Cache-Control` header for static content

### Bundled Pleroma-FE Changes

#### Added

- Icons in the navigation panel

#### Fixed

- Improved support unauthenticated view of private instances

#### Removed

- Whitespace hack on empty post content

## [1.1.6] - 2019-11-19

### Fixed

- Not being able to log into to third party apps when the browser is logged into mastofe
- Email confirmation not being required even when enabled
- Mastodon API: conversations API crashing when one status is malformed

### Bundled Pleroma-FE Changes

#### Added

- About page
- Meme arrows

#### Fixed

- Image modal not closing unless clicked outside of image
- Attachment upload spinner not being centered
- Showing follow counters being 0 when they are actually hidden

## [1.1.5] - 2019-11-09

### Fixed

- Polls having different numbers in timelines/notifications/poll api endpoints due to cache desyncronization
- Pleroma API: OAuth token endpoint not being found when ".json" suffix is appended

### Changed

- Frontend bundle updated to [044c9ad0](https://git.pleroma.social/pleroma/pleroma-fe/commit/044c9ad0562af059dd961d50961a3880fca9c642)

## [1.1.4] - 2019-11-01

### Fixed

- Added a migration that fills up empty user.info fields to prevent breakage after previous unsafe migrations.
- Failure to migrate from pre-1.0.0 versions
- Mastodon API: Notification stream not including follow notifications

## [1.1.3] - 2019-10-25

### Fixed

- Blocked users showing up in notifications collapsed as if they were muted
- `pleroma_ctl` not working on Debian's default shell

## [1.1.2] - 2019-10-18

### Fixed

- `pleroma_ctl` trying to connect to a running instance when generating the config, which of course doesn't exist.

## [1.1.1] - 2019-10-18

### Fixed

- One of the migrations between 1.0.0 and 1.1.0 wiping user info of the relay user because of unexpected behavior of postgresql's `jsonb_set`, resulting in inability to post in the default configuration. If you were affected, please run the following query in postgres console, the relay user will be recreated automatically:

```
delete from users where ap_id = 'https://your.instance.hostname/relay';
```

- Bad user search matches

## [1.1.0] - 2019-10-14

**Breaking:** The stable branch has been changed from `master` to `stable`. If you want to keep using 1.0, the `release/1.0` branch will receive security updates for 6 months after 1.1 release.

**OTP Note:** `pleroma_ctl` in 1.0 defaults to `master` and doesn't support specifying arbitrary branches, making `./pleroma_ctl update` fail. To fix this, fetch a version of `pleroma_ctl` from 1.1 using the command below and proceed with the update normally:

```
curl -Lo ./bin/pleroma_ctl 'https://git.pleroma.social/pleroma/pleroma/raw/develop/rel/files/bin/pleroma_ctl'
```

### Security

- Mastodon API: respect post privacy in `/api/v1/statuses/:id/{favourited,reblogged}_by`

### Removed

- **Breaking:** GNU Social API with Qvitter extensions support
- Emoji: Remove longfox emojis.
- Remove `Reply-To` header from report emails for admins.
- ActivityPub: The `/objects/:uuid/likes` endpoint.

### Changed

- **Breaking:** Configuration: A setting to explicitly disable the mailer was added, defaulting to true, if you are using a mailer add `config :pleroma, Pleroma.Emails.Mailer, enabled: true` to your config
- **Breaking:** Configuration: `/media/` is now removed when `base_url` is configured, append `/media/` to your `base_url` config to keep the old behaviour if desired
- **Breaking:** `/api/pleroma/notifications/read` is moved to `/api/v1/pleroma/notifications/read` and now supports `max_id` and responds with Mastodon API entities.
- Configuration: added `config/description.exs`, from which `docs/config.md` is generated
- Configuration: OpenGraph and TwitterCard providers enabled by default
- Configuration: Filter.AnonymizeFilename added ability to retain file extension with custom text
- Federation: Return 403 errors when trying to request pages from a user's follower/following collections if they have `hide_followers`/`hide_follows` set
- NodeInfo: Return `skipThreadContainment` in `metadata` for the `skip_thread_containment` option
- NodeInfo: Return `mailerEnabled` in `metadata`
- Mastodon API: Unsubscribe followers when they unfollow a user
- Mastodon API: `pleroma.thread_muted` key in the Status entity
- AdminAPI: Add "godmode" while fetching user statuses (i.e. admin can see private statuses)
- Improve digest email template
  – Pagination: (optional) return `total` alongside with `items` when paginating
- The `Pleroma.FlakeId` module has been replaced with the `flake_id` library.

### Fixed

- Following from Osada
- Favorites timeline doing database-intensive queries
- Metadata rendering errors resulting in the entire page being inaccessible
- `federation_incoming_replies_max_depth` option being ignored in certain cases
- Mastodon API: Handling of search timeouts (`/api/v1/search` and `/api/v2/search`)
- Mastodon API: Misskey's endless polls being unable to render
- Mastodon API: Embedded relationships not being properly rendered in the Account entity of Status entity
- Mastodon API: Notifications endpoint crashing if one notification failed to render
- Mastodon API: `exclude_replies` is correctly handled again.
- Mastodon API: Add `account_id`, `type`, `offset`, and `limit` to search API (`/api/v1/search` and `/api/v2/search`)
- Mastodon API, streaming: Fix filtering of notifications based on blocks/mutes/thread mutes
- Mastodon API: Fix private and direct statuses not being filtered out from the public timeline for an authenticated user (`GET /api/v1/timelines/public`)
- Mastodon API: Ensure the `account` field is not empty when rendering Notification entities.
- Mastodon API: Inability to get some local users by nickname in `/api/v1/accounts/:id_or_nickname`
- Mastodon API: Blocks are now treated consistently between the Streaming API and the Timeline APIs
- Rich Media: Parser failing when no TTL can be found by image TTL setters
- Rich Media: The crawled URL is now spliced into the rich media data.
- ActivityPub S2S: sharedInbox usage has been mostly aligned with the rules in the AP specification.
- ActivityPub C2S: follower/following collection pages being inaccessible even when authentifucated if `hide_followers`/ `hide_follows` was set
- ActivityPub: Deactivated user deletion
- ActivityPub: Fix `/users/:nickname/inbox` crashing without an authenticated user
- MRF: fix ability to follow a relay when AntiFollowbotPolicy was enabled
- ActivityPub: Correct addressing of Undo.
- ActivityPub: Correct addressing of profile update activities.
- ActivityPub: Polls are now refreshed when necessary.
- Report emails now include functional links to profiles of remote user accounts
- Existing user id not being preserved on insert conflict
- Pleroma.Upload base_url was not automatically whitelisted by MediaProxy. Now your custom CDN or file hosting will be accessed directly as expected.
- Report email not being sent to admins when the reporter is a remote user
- Reverse Proxy limiting `max_body_length` was incorrectly defined and only checked `Content-Length` headers which may not be sufficient in some circumstances

### Added

- Expiring/ephemeral activities. All activities can have expires_at value set, which controls when they should be deleted automatically.
- Mastodon API: in post_status, the expires_in parameter lets you set the number of seconds until an activity expires. It must be at least one hour.
- Mastodon API: all status JSON responses contain a `pleroma.expires_at` item which states when an activity will expire. The value is only shown to the user who created the activity. To everyone else it's empty.
- Configuration: `ActivityExpiration.enabled` controls whether expired activities will get deleted at the appropriate time. Enabled by default.
- Conversations: Add Pleroma-specific conversation endpoints and status posting extensions. Run the `bump_all_conversations` task again to create the necessary data.
- MRF: Support for priming the mediaproxy cache (`Pleroma.Web.ActivityPub.MRF.MediaProxyWarmingPolicy`)
- MRF: Support for excluding specific domains from Transparency.
- MRF: Support for filtering posts based on who they mention (`Pleroma.Web.ActivityPub.MRF.MentionPolicy`)
- Mastodon API: Support for the [`tagged` filter](https://github.com/tootsuite/mastodon/pull/9755) in [`GET /api/v1/accounts/:id/statuses`](https://docs.joinmastodon.org/api/rest/accounts/#get-api-v1-accounts-id-statuses)
- Mastodon API, streaming: Add support for passing the token in the `Sec-WebSocket-Protocol` header
- Mastodon API, extension: Ability to reset avatar, profile banner, and background
- Mastodon API: Add support for `fields_attributes` API parameter (setting custom fields)
- Mastodon API: Add support for categories for custom emojis by reusing the group feature. <https://github.com/tootsuite/mastodon/pull/11196>
- Mastodon API: Add support for muting/unmuting notifications
- Mastodon API: Add support for the `blocked_by` attribute in the relationship API (`GET /api/v1/accounts/relationships`). <https://github.com/tootsuite/mastodon/pull/10373>
- Mastodon API: Add support for the `domain_blocking` attribute in the relationship API (`GET /api/v1/accounts/relationships`).
- Mastodon API: Add `pleroma.deactivated` to the Account entity
- Mastodon API: added `/auth/password` endpoint for password reset with rate limit.
- Mastodon API: /api/v1/accounts/:id/statuses now supports nicknames or user id
- Mastodon API: Improve support for the user profile custom fields
- Mastodon API: Add support for `fields_attributes` API parameter (setting custom fields)
- Mastodon API: Added an endpoint to get multiple statuses by IDs (`GET /api/v1/statuses/?ids[]=1&ids[]=2`)
- Admin API: Return users' tags when querying reports
- Admin API: Return avatar and display name when querying users
- Admin API: Allow querying user by ID
- Admin API: Added support for `tuples`.
- Admin API: Added endpoints to run mix tasks pleroma.config migrate_to_db & pleroma.config migrate_from_db
- Added synchronization of following/followers counters for external users
- Configuration: `enabled` option for `Pleroma.Emails.Mailer`, defaulting to `false`.
- Configuration: Pleroma.Plugs.RateLimiter `bucket_name`, `params` options.
- Configuration: `user_bio_length` and `user_name_length` options.
- Addressable lists
- Twitter API: added rate limit for `/api/account/password_reset` endpoint.
- ActivityPub: Add an internal service actor for fetching ActivityPub objects.
- ActivityPub: Optional signing of ActivityPub object fetches.
- Admin API: Endpoint for fetching latest user's statuses
- Pleroma API: Add `/api/v1/pleroma/accounts/confirmation_resend?email=<email>` for resending account confirmation.
- Pleroma API: Email change endpoint.
- Admin API: Added moderation log
- Web response cache (currently, enabled for ActivityPub)
- Reverse Proxy: Do not retry failed requests to limit pressure on the peer

### Changed

- Configuration: Filter.AnonymizeFilename added ability to retain file extension with custom text
- Admin API: changed json structure for saving config settings.
- RichMedia: parsers and their order are configured in `rich_media` config.
- RichMedia: add the rich media ttl based on image expiration time.

## [1.0.7] - 2019-09-26

### Fixed

- Broken federation on Erlang 22 (previous versions of hackney http client were using an option that got deprecated)

### Changed

- ActivityPub: The first page in inboxes/outboxes is no longer embedded.

## [1.0.6] - 2019-08-14

### Fixed

- MRF: fix use of unserializable keyword lists in describe() implementations
- ActivityPub S2S: POST requests are now signed with `(request-target)` pseudo-header.

## [1.0.5] - 2019-08-13

### Fixed

- Mastodon API: follower/following counters not being nullified, when `hide_follows`/`hide_followers` is set
- Mastodon API: `muted` in the Status entity, using author's account to determine if the thread was muted
- Mastodon API: return the actual profile URL in the Account entity's `url` property when appropriate
- Templates: properly style anchor tags
- Objects being re-embedded to activities after being updated (e.g faved/reposted). Running 'mix pleroma.database prune_objects' again is advised.
- Not being able to access the Mastodon FE login page on private instances
- MRF: ensure that subdomain_match calls are case-insensitive
- Fix internal server error when using the healthcheck API.

### Added

- **Breaking:** MRF describe API, which adds support for exposing configuration information about MRF policies to NodeInfo.
  Custom modules will need to be updated by adding, at the very least, `def describe, do: {:ok, %{}}` to the MRF policy modules.
- Relays: Added a task to list relay subscriptions.
- MRF: Support for filtering posts based on ActivityStreams vocabulary (`Pleroma.Web.ActivityPub.MRF.VocabularyPolicy`)
- MRF (Simple Policy): Support for wildcard domains.
- Support for wildcard domains in user domain blocks setting.
- Configuration: `quarantined_instances` support wildcard domains.
- Mix Tasks: `mix pleroma.database fix_likes_collections`
- Configuration: `federation_incoming_replies_max_depth` option

### Removed

- Federation: Remove `likes` from objects.
- **Breaking:** ActivityPub: The `accept_blocks` configuration setting.

## [1.0.4] - 2019-08-01

### Fixed

- Invalid SemVer version generation, when the current branch does not have commits ahead of tag/checked out on a tag

## [1.0.3] - 2019-07-31

### Security

- OStatus: eliminate the possibility of a protocol downgrade attack.
- OStatus: prevent following locked accounts, bypassing the approval process.
- TwitterAPI: use CommonAPI to handle remote follows instead of OStatus.

## [1.0.2] - 2019-07-28

### Fixed

- Not being able to pin unlisted posts
- Mastodon API: represent poll IDs as strings
- MediaProxy: fix matching filenames
- MediaProxy: fix filename encoding
- Migrations: fix a sporadic migration failure
- Metadata rendering errors resulting in the entire page being inaccessible
- Federation/MediaProxy not working with instances that have wrong certificate order
- ActivityPub S2S: remote user deletions now work the same as local user deletions.

### Changed

- Configuration: OpenGraph and TwitterCard providers enabled by default
- Configuration: Filter.AnonymizeFilename added ability to retain file extension with custom text

## [1.0.1] - 2019-07-14

### Security

- OStatus: fix an object spoofing vulnerability.

## [1.0.0] - 2019-06-29

### Security

- Mastodon API: Fix display names not being sanitized
- Rich media: Do not crawl private IP ranges

### Added

- Digest email for inactive users
- Add a generic settings store for frontends / clients to use.
- Explicit addressing option for posting.
- Optional SSH access mode. (Needs `erlang-ssh` package on some distributions).
- [MongooseIM](https://github.com/esl/MongooseIM) http authentication support.
- LDAP authentication
- External OAuth provider authentication
- Support for building a release using [`mix release`](https://hexdocs.pm/mix/master/Mix.Tasks.Release.html)
- A [job queue](https://git.pleroma.social/pleroma/pleroma_job_queue) for federation, emails, web push, etc.
- [Prometheus](https://prometheus.io/) metrics
- Support for Mastodon's remote interaction
- Mix Tasks: `mix pleroma.database bump_all_conversations`
- Mix Tasks: `mix pleroma.database remove_embedded_objects`
- Mix Tasks: `mix pleroma.database update_users_following_followers_counts`
- Mix Tasks: `mix pleroma.user toggle_confirmed`
- Mix Tasks: `mix pleroma.config migrate_to_db`
- Mix Tasks: `mix pleroma.config migrate_from_db`
- Federation: Support for `Question` and `Answer` objects
- Federation: Support for reports
- Configuration: `poll_limits` option
- Configuration: `pack_extensions` option
- Configuration: `safe_dm_mentions` option
- Configuration: `link_name` option
- Configuration: `fetch_initial_posts` option
- Configuration: `notify_email` option
- Configuration: Media proxy `whitelist` option
- Configuration: `report_uri` option
- Configuration: `email_notifications` option
- Configuration: `limit_to_local_content` option
- Pleroma API: User subscriptions
- Pleroma API: Healthcheck endpoint
- Pleroma API: `/api/v1/pleroma/mascot` per-user frontend mascot configuration endpoints
- Admin API: Endpoints for listing/revoking invite tokens
- Admin API: Endpoints for making users follow/unfollow each other
- Admin API: added filters (role, tags, email, name) for users endpoint
- Admin API: Endpoints for managing reports
- Admin API: Endpoints for deleting and changing the scope of individual reported statuses
- Admin API: Endpoints to view and change config settings.
- AdminFE: initial release with basic user management accessible at /pleroma/admin/
- Mastodon API: Add chat token to `verify_credentials` response
- Mastodon API: Add background image setting to `update_credentials`
- Mastodon API: [Scheduled statuses](https://docs.joinmastodon.org/api/rest/scheduled-statuses/)
- Mastodon API: `/api/v1/notifications/destroy_multiple` (glitch-soc extension)
- Mastodon API: `/api/v1/pleroma/accounts/:id/favourites` (API extension)
- Mastodon API: [Reports](https://docs.joinmastodon.org/api/rest/reports/)
- Mastodon API: `POST /api/v1/accounts` (account creation API)
- Mastodon API: [Polls](https://docs.joinmastodon.org/api/rest/polls/)
- ActivityPub C2S: OAuth endpoints
- Metadata: RelMe provider
- OAuth: added support for refresh tokens
- Emoji packs and emoji pack manager
- Object pruning (`mix pleroma.database prune_objects`)
- OAuth: added job to clean expired access tokens
- MRF: Support for rejecting reports from specific instances (`mrf_simple`)
- MRF: Support for stripping avatars and banner images from specific instances (`mrf_simple`)
- MRF: Support for running subchains.
- Configuration: `skip_thread_containment` option
- Configuration: `rate_limit` option. See `Pleroma.Plugs.RateLimiter` documentation for details.
- MRF: Support for filtering out likely spam messages by rejecting posts from new users that contain links.
- Configuration: `ignore_hosts` option
- Configuration: `ignore_tld` option
- Configuration: default syslog tag "Pleroma" is now lowercased to "pleroma"

### Changed

- **Breaking:** bind to 127.0.0.1 instead of 0.0.0.0 by default
- **Breaking:** Configuration: move from Pleroma.Mailer to Pleroma.Emails.Mailer
- Thread containment / test for complete visibility will be skipped by default.
- Enforcement of OAuth scopes
- Add multiple use/time expiring invite token
- Restyled OAuth pages to fit with Pleroma's default theme
- Link/mention/hashtag detection is now handled by [auto_linker](https://git.pleroma.social/pleroma/auto_linker)
- NodeInfo: Return `safe_dm_mentions` feature flag
- Federation: Expand the audience of delete activities to all recipients of the deleted object
- Federation: Removed `inReplyToStatusId` from objects
- Configuration: Dedupe enabled by default
- Configuration: Default log level in `prod` environment is now set to `warn`
- Configuration: Added `extra_cookie_attrs` for setting non-standard cookie attributes. Defaults to ["SameSite=Lax"] so that remote follows work.
- Timelines: Messages involving people you have blocked will be excluded from the timeline in all cases instead of just repeats.
- Admin API: Move the user related API to `api/pleroma/admin/users`
- Admin API: `POST /api/pleroma/admin/users` will take list of users
- Pleroma API: Support for emoji tags in `/api/pleroma/emoji` resulting in a breaking API change
- Mastodon API: Support for `exclude_types`, `limit` and `min_id` in `/api/v1/notifications`
- Mastodon API: Add `languages` and `registrations` to `/api/v1/instance`
- Mastodon API: Provide plaintext versions of cw/content in the Status entity
- Mastodon API: Add `pleroma.conversation_id`, `pleroma.in_reply_to_account_acct` fields to the Status entity
- Mastodon API: Add `pleroma.tags`, `pleroma.relationship{}`, `pleroma.is_moderator`, `pleroma.is_admin`, `pleroma.confirmation_pending`, `pleroma.hide_followers`, `pleroma.hide_follows`, `pleroma.hide_favorites` fields to the User entity
- Mastodon API: Add `pleroma.show_role`, `pleroma.no_rich_text` fields to the Source subentity
- Mastodon API: Add support for updating `no_rich_text`, `hide_followers`, `hide_follows`, `hide_favorites`, `show_role` in `PATCH /api/v1/update_credentials`
- Mastodon API: Add `pleroma.is_seen` to the Notification entity
- Mastodon API: Add `pleroma.local` to the Status entity
- Mastodon API: Add `preview` parameter to `POST /api/v1/statuses`
- Mastodon API: Add `with_muted` parameter to timeline endpoints
- Mastodon API: Actual reblog hiding instead of a dummy
- Mastodon API: Remove attachment limit in the Status entity
- Mastodon API: Added support max_id & since_id for bookmark timeline endpoints.
- Deps: Updated Cowboy to 2.6
- Deps: Updated Ecto to 3.0.7
- Don't ship finmoji by default, they can be installed as an emoji pack
- Hide deactivated users and their statuses
- Posts which are marked sensitive or tagged nsfw no longer have link previews.
- HTTP connection timeout is now set to 10 seconds.
- Respond with a 404 Not implemented JSON error message when requested API is not implemented
- Rich Media: crawl only https URLs.

### Fixed

- Follow requests don't get 'stuck' anymore.
- Added an FTS index on objects. Running `vacuum analyze` and setting a larger `work_mem` is recommended.
- Followers counter not being updated when a follower is blocked
- Deactivated users being able to request an access token
- Limit on request body in rich media/relme parsers being ignored resulting in a possible memory leak
- Proper Twitter Card generation instead of a dummy
- Deletions failing for users with a large number of posts
- NodeInfo: Include admins in `staffAccounts`
- ActivityPub: Crashing when requesting empty local user's outbox
- Federation: Handling of objects without `summary` property
- Federation: Add a language tag to activities as required by ActivityStreams 2.0
- Federation: Do not federate avatar/banner if set to default allowing other servers/clients to use their defaults
- Federation: Cope with missing or explicitly nulled address lists
- Federation: Explicitly ensure activities addressed to `as:Public` become addressed to the followers collection
- Federation: Better cope with actors which do not declare a followers collection and use `as:Public` with these semantics
- Federation: Follow requests from remote users who have been blocked will be automatically rejected if appropriate
- MediaProxy: Parse name from content disposition headers even for non-whitelisted types
- MediaProxy: S3 link encoding
- Rich Media: Reject any data which cannot be explicitly encoded into JSON
- Pleroma API: Importing follows from Mastodon 2.8+
- Twitter API: Exposing default scope, `no_rich_text` of the user to anyone
- Twitter API: Returning the `role` object in user entity despite `show_role = false`
- Mastodon API: `/api/v1/favourites` serving only public activities
- Mastodon API: Reblogs having `in_reply_to_id` - `null` even when they are replies
- Mastodon API: Streaming API broadcasting wrong activity id
- Mastodon API: 500 errors when requesting a card for a private conversation
- Mastodon API: Handling of `reblogs` in `/api/v1/accounts/:id/follow`
- Mastodon API: Correct `reblogged`, `favourited`, and `bookmarked` values in the reblog status JSON
- Mastodon API: Exposing default scope of the user to anyone
- Mastodon API: Make `irreversible` field default to `false` [`POST /api/v1/filters`]
- Mastodon API: Replace missing non-nullable Card attributes with empty strings
- User-Agent is now sent correctly for all HTTP requests.
- MRF: Simple policy now properly delists imported or relayed statuses

## Removed

- Configuration: `config :pleroma, :fe` in favor of the more flexible `config :pleroma, :frontend_configurations`

## [0.9.99999] - 2019-05-31

### Security

- Mastodon API: Fix lists leaking private posts

## [0.9.9999] - 2019-04-05

### Security

- Mastodon API: Fix content warnings skipping HTML sanitization

## [0.9.999] - 2019-03-13

Frontend changes only.

### Added

- Added floating action button for posting status on mobile

### Changed

- Changed user-settings icon to a pencil

### Fixed

- Keyboard shortcuts activating when typing a message
- Gaps when scrolling down on a timeline after showing new

## [0.9.99] - 2019-03-08

### Changed

- Update the frontend to the 0.9.99 tag

### Fixed

- Sign the date header in federation to fix Mastodon federation.

## [0.9.9] - 2019-02-22

This is our first stable release.
