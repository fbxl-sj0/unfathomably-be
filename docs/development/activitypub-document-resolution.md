<!--
Project: Unfathomably federation qualification
File: activitypub-document-resolution.md
Purpose: Document the shared fetch budget and reusable private HTTP peer.
Responsibilities: Scope, ownership, limits and reproducible native controls.
Does not establish portable identity trust or certify a production release.
-->

# Bounded ActivityPub document discovery

One lookup worker owns the complete redirect/alternate resolution attempt.
Its private ETS table holds a visited set, a deadline and monotonically
increasing counters. There is no named table or process-global fetch state.
When the caller disappears or the deadline expires, the worker is retired;
its ETS state and sockets disappear with their owning process.

The default bounds are 30 seconds, 20 document transitions, 96 physical
requests and 32 MiB of aggregate response bodies. The existing adapter's
16 MiB per-response bound remains in force. Source configuration may shorten
`config :pleroma, :http, document_timeout: 15_000`; invalid values use the
30-second hard ceiling. Confirmed signer retries share this same deadline.
HTML discovery inspects at most
1 MiB, 128 response headers and 16 KiB per Link header. Smaller bounds can
be supplied to the standalone document driver by qualification callers.

HTTP redirects, ActivityPub Link/HTML alternates, content negotiation and
the narrowly permitted relay-signer retry share those limits. A TLS retry
may replay only its own already-visited request prefix; it does not reset
the counters. Relative alternates use the final request URL. Link headers
use cowlib's parser rather than splitting quoted commas by hand. Links with
an anchor that changes context are not treated as discovery authority.

The document driver discovers bytes, not identities. The native Fetcher
still checks JSON safety, requested and returned identifiers, final-response
and object origins, actor containment, validation and MRF. Every actual hop
still passes the public-address middleware and rebuilds its request-bound
signature. Generic permission refusals never trigger another signer.

Loop, transition, request and byte exhaustion are deterministic outcomes:
queued work cancels and the existing failure cache applies its long TTL.
Deadlines remain ordinary bounded transport retries, not permanent refusals.
None of these controls promise cancellation of an operating-system DNS call
that has escaped its BEAM process, or portable gateway/proof-document trust.

## Reusable native controls

- `test/pleroma/http/document_budget_test.exs` exercises ownership, ETS
  teardown, independent callers, retry prefixes and finite counters.
- `test/pleroma/http/activitypub_document_test.exs` uses the real HTTP driver,
  redirect middleware and object/worker paths against the owned wire peer.
- `test/support/native_document_peer.ex` provides bounded request capture and
  actual socket-close evidence without contacting a public peer.

The fixture adapter maps the public literal 8.8.8.8 on a unique fixture port
to its owned loopback listener. That mapping is test-only and is not evidence
for real public DNS, certificate verification or stock software compatibility.
HTTPS-shaped fixture requests also use plaintext transport. Keep DNS, TLS,
portable-key authority and stock-peer qualification as separate controls.

Reuse the existing private source/dependency/build/database tree. Transfer
only declared changed owners, pin its source manifest, enumerate exact test
cases and retain an original-runtime negative control before claiming a
comparison closed. Passing these focused cases is not a release certificate.

<!-- end of activitypub-document-resolution.md -->

## Shared authentication key documents

`Pleroma.HTTP.SharedKeyDocument` carries one owned lifetime and response budget
through key discovery and the actor delegation request. It checks coherent
identity aliases, every advertised controller origin, exact media types and all
matching embedded public-key material before the signature cache can use it.
Bare URI references remain valid; same-origin shared server owners remain valid.

This resolver does not grant portable gateway authority. The surrounding
signature fallback/refetch policy is separate from the resolver lifetime.

The native JCS proof fixtures treat contexts as signed data, not network loader
callbacks. They prove context-prefix integrity, immutable operation results and
assertion-purpose separation; they do not qualify RDF/legacy LD signature suites,
portable gateway proofs or complete inbox mutation behavior.

## Owned worker integration and reusable trust controls

The bounded lookup guardian still owns cancellation, failure isolation and its
absolute deadline. Each worker inherits the standard `$callers` chain and Logger
metadata for process-local clients and diagnostics. The full process dictionary,
lookup counters and any authentication outcome are not copied or shared.

The reusable cohort inventories 47 new controls: 25 shared-key authority cases,
18 JSON-proof/context cases and four worker-integration cases. Together with
149 retained signature, DNS, worker, cache and document-budget controls, there
are 196 distinct cases. Repeated executions are not additional regressions.

Original-source overlays must fail their required controls, restore exact source
bytes, and be followed by current-source qualification. Use one private source,
dependency tree, build and PostgreSQL installation. These fixtures do not certify
real TLS, native OS DNS cancellation, portable gateway authority or a release.

## Proof purpose and completion-time validity

HTTP shared-key cache entries authenticate transport requests only. Native
object proofs fetch the actor document and require its exact assertion key;
neither positive HTTP cache entries nor a previous proof result supplies that
authority. A failed proof or lookup does not poison another proof purpose.

The proof envelope rejects invalid dates before actor discovery. Verification
checks dates again after actor resolution and cryptography, since a real
lookup can consume the proof's remaining lifetime. Persistent proofs without
an explicit expiry do not acquire the short HTTP replay window. Cached
FEP-c390 presentation still checks the original signed expiry on read.

`qualification-key-purpose-inventory.json` contains 211 distinct controls: the
196 retained key/document/DNS/cancellation cases and 15 purpose/lifetime cases.
The latter reuse the owned HTTP peer and independent Ed25519/JCS fixtures,
including real signed expiry and a monotonic fixture watchdog. They do not
establish FEP-ef61 portable gateway authority or RDF signature support.

<!-- end of activitypub-document-resolution.md -->
