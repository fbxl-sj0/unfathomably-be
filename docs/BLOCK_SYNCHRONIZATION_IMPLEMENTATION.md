# Block synchronization implementation boundary

The retained FEP-070c draft and Pixelfed audit identify a repair path for lost
Block and Undo Block deliveries. The implementation is default-off and remains
unadvertised pending stock-peer acceptance and safe deployment. Private
qualification now covers signed disclosure, outgoing hints, authenticated inbox
admission, durable periodic jobs and conditional native reconciliation.

This is not a claim of a completed stock-peer exchange or production rollout.

## Explicit operator consent

Configure the full module key through the normal instance configuration:

```elixir
config :pleroma, Pleroma.Web.ActivityPub.BlockSynchronization.Policy,
  enabled: false,
  disclose: false,
  receive: false,
  managed_origin: nil,
  peer_allowlist: [],
  max_items: 10_000
```

Enabling requires instance federation and a root managed_origin matching the
configured endpoint, for example https://social.example. Disclosure and receive
are independent opt-ins. Peer entries are full origins such as
https://peer.example, not actor URLs or bare domains. The allowlist accepts at
most 256 entries; an explicit wildcard permits other origins but never overrides
reject, accept-list or quarantine policy. Malformed settings fail closed.

The operator is trusting a managed server to describe blocks by its accounts,
not merely trusting a single remote person. A selected verified key ID, its
owner and the advertised collection must share their exact scheme, host and
port. Person, Group and Application roles are supported; an Application role
is not mandatory. Cookies, payload actors and software names do not grant trust.

## Wire and disclosure

The Block-Synchronization field carries a collection URL and a digest hint.
Parsing is bounded to 2 KiB, rejects duplicates and control characters, and
accepts quoted parameters without rewriting actor IDs. Pair digests XOR the
SHA-256 of exact UTF-8 actor ID, one ASCII space and exact object ID. Duplicate
pairs do not cancel each other out.

GET /federation/block-sync independently authenticates its requester. It returns
only active local-to-remote blocks for that destination, never imported blocks.
Disabled service returns 404, unsigned or unverifiable requests 401, and denied
signed requests 403. Denial is never an empty collection. Over-budget disclosure
returns 503 rather than a truncated complete set. Responses are private/no-store;
authentication and policy checks precede destination-specific conditional ETags.

Outgoing hints use the same scoped SQL selector. Both legacy and RFC 9421
signatures cover the actual header bytes, including format fallback. A separate
1,000-entry, 60-second hint cache is rechecked against current policy; Block and
embedded Undo Block publication invalidate its peer hint. Optional hint failures
do not prevent ordinary activity delivery.

## Authenticated inbox admission

Shared and addressed inboxes admit hints only after successful durable primary
handoff. Intake reuses the selected verified request and signing-key owner. The
singleton extension must be covered by that selected signature; another valid
but unselected signature cannot lend coverage. GET disclosure still performs
fresh cryptographic verification rather than trusting existing assigns.

A dedicated Cachex intake cache admits at most 1,000 origins per node. Accepted
hints have a ten-minute cooldown; queue failures are negative-cached for one
minute. Cold admission never waits behind another hint. Cachex 4 entry writes
use the expire option, not the obsolete ttl option. The two HA nodes can each
admit a peer within that window; this is not a cross-node rate-limit claim.

Optional repair failure cannot reverse a primary durable ACK. Typed telemetry
and cooldown-limited structured warnings retain operational signal without
logging private activity bodies or block pairs.

## Bounded fetching and actor resolution

One signed document budget spans at most 30 seconds, 20 pages, 8 MiB per response
and 16 MiB in aggregate. Only the peer origin is followed; redirects are disabled
and public-address admission remains enabled. Typed page descriptors are fetched,
inline data is consumed, and malformed references are not silently omitted.

The fetched collection must provide its own digest, including supported compact
or expanded JSON-LD names. The signed header digest is only a fetch hint: it
cannot replace missing fetched metadata or invalidate a newer consistent set.
Page parent, total and digest metadata must agree. Partial responses, duplicate
items, loops, budget exhaustion or unresolved actors forbid all removals while
retaining valid additions.

Only the confirmed bounded failed-signature authentication diagnostic permits
one alternate signature format. Generic 401 and all 403 responses remain
terminal; this does not escalate to a different signing identity.

Each worker pass resolves at most four unknown remote source actors through
five-second owned lookups. Local target accounts are never fetched. A separate
resolution cursor prevents a failing prefix from monopolizing those lookups.
Unknown-source convergence timing and diagnostics remain integration acceptance
items; some unknown-only sets currently use the ordinary periodic interval.

## Durable scheduling and reconciliation

One incomplete job per peer remains unique through available, scheduled,
executing, retryable and suspended states. Fresh hints preserve progress while
refreshing generation and destination. Explicit scheduled_at changes wake delayed
jobs; suspended jobs stay suspended. Global admission is bounded to 1,000 peer
jobs using non-waiting PostgreSQL transaction locks. Each node allows two repair
workers, with a 120-second worker timeout.

Jobs poll every 15 minutes, continue deferred mutation work after two minutes,
and expire 24 hours after the last accepted hint. Failure delays increase from
one minute to a one-hour ceiling without cycling. Progress is stored in guarded
job arguments: Oban 2.24 snoozes write the executor's original metadata and would
otherwise lose newly stored cursors. Incoming hints preserve that progress.

Revision capture precedes network work. Before applying changes, a peer lock
binds reconciliation to the current job generation, policy and destination.
Changed or cancelled work cannot authorize stale removals. Mutations use native
User.block/unblock under directional pair locks, not synthetic notifications.

Each pass checks captured revisions and current relationship identity/timestamps,
protects changes younger than ten minutes, and attempts at most 100 mutations.
A stable continuation cursor prevents a recent changing prefix from starving
older work. Only a complete consistent snapshot with complete actor resolution
permits removals.

## Revision journal and rollout safety

Ordinary remote-to-local block mutations, including an Undo with no remaining
relationship, record a UUID revision in the same transaction. This remains
independent of feature flags so toggling configuration cannot lose concurrent
changes. UUIDs avoid an ABA match after marker pruning and recreation.

Migration 20261017213000_create_block_synchronization_states.exs must run before
either production node activates the updated User hooks, even if synchronization
is disabled. Coordinate with the owner of any protected migration and use a
bounded lock budget. A code rollback may retain the additive table; never drop
it while updated hooks are running. The migration has only been exercised in
private qualification so far.

The hourly marker janitor retains 30 days and deletes at most 5,000 expired
markers per pass with a bounded query timeout. It does not delete actual blocks,
and repeats its age check when deleting candidates.

## Acceptance boundary

Private tests cover real legacy/RFC RSA and Ed25519 signatures, selected-label
isolation, scoped disclosure, pagination, native block lifecycle, revision races,
job uniqueness, actual Oban snooze acknowledgements and routed inbox delivery.
An independent physical PostgreSQL connection proves a held peer lock does not
block or reject an already-durable primary ACK. Sequential in-flight fixtures
also cover Undo, destination replacement and cancellation.

Stock Pixelfed commit b9437e00e4346f8dc8a2a7d1c84bb00120af8dbc now passes
real signed empty and nonempty snapshots, naturally learned peer hints, and
dropped Block and Undo recovery in both directions. Its native periodic
command discovers the learned Unfathomably instance; Unfathomably's already
admitted periodic job discovers the peer state. Neither side's repair test
inserts a synthetic Block envelope or produces posts or notifications.

A fresh native Undo also removes a repaired relationship whose original Block
envelope is absent. The authenticated remote actor, local target and activity
origins remain bound; existing stored envelopes retain authority. The wire
case completed with a 21-second-old revision marker, rather than waiting for
the ten-minute recent-change guard to expire.

Receipts native3667, native3668, native3678 and native3679 cover the four
dropped-delivery cases; native3681 covers the fresh Undo. Each restored its
private proxy fault gate. This evidence does not yet establish a reproducible
canonical matrix lane for block synchronization or unknown-source convergence.

Still required: canonical fault-harness integration, broader network/SQL
interleavings, unknown-source convergence acceptance, safe migration handoff
and rolling HA delivery. These private results do not replace global release
gates or the requested complete browser soak audit. No production content was
created to obtain them, and the feature has not been enabled in production.

<!-- end of BLOCK_SYNCHRONIZATION_IMPLEMENTATION.md -->

## Reproducible stock-peer image preparation

The Pixelfed smoke harness accepts PIXELFED_SOURCE_ARCHIVE,
PIXELFED_ARCHIVE_SHA256 and PIXELFED_SOURCE_REVISION for an immutable official
source archive without a Git checkout. The stock-image helper checks SHA-256,
the exact revision root, required files, archive paths, entry types and bounded
inflation before extracting. Existing directories are never silently reused.
Cached images require matching revision, archive checksum and build-profile
labels; mismatched cache provenance requires a new tag or explicit rebuild.

PIXELFED_BUILD_PROFILE defaults to official. The separate protocol profile
uses unchanged peer application code with distribution-provided media libraries
instead of recompiling FFmpeg and libvips. It is intended for signed block
collection/repair acceptance, not proof of the stock custom codec build or
photograph UX. Image preparation alone is not a completed federation exchange.

The standalone stock-image test checks archive rejection boundaries without
Docker or network access. Smoke-token model selection supports both current
App\Models\User and legacy App\User namespaces; PHP-layout fixtures do not
stand in for a full stock application token-minting test.
