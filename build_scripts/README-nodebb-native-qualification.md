# Owned stock NodeBB qualification

Use real public HTTPS origins and an immutable official NodeBB image. The
`CI` environment variable must be absent: NodeBB suppresses outbound delivery
when that variable exists, even if its value is `false` or empty. Keep ordinary
TLS validation and private-address protection enabled. Do not mount the local
transport-rewrite plugin into a public qualification fixture.

Private fixtures must also omit `CI`; private transport permission is not a
reason to disable the stock sender or retry worker. Their explicit transport
plugin remains private-only. The shared backend bootstrap accepts
`SMOKE_ERL_FLAGS` and otherwise uses a bounded scheduler budget rather than the
Proxmox host's apparent CPU topology.

Private fixtures now default to `NODEBB_PRIVATE_TLS=1`. The TLS helper creates a
short-lived fixture CA and certificate for three reserved `.test` names. Both
servers trust that CA normally; the edge routes HTTPS to the raw containers
without rewriting actor or key URLs. No verification-disable flag is permitted.
The legacy HTTP mode is retained only for isolated configuration tests: stock
NodeBB permits HTTP key URLs under CI, which also disables its sender.

NodeBB sender workers own separate SSRF module instances and do not execute app
plugin hooks. The private-only `unfathomably-nodebb-private-hosts.cjs` preload
initializes the stock exact-host Set in the app and inherited worker threads.
It requires explicit private mode and exactly three distinct `.test` hosts;
other private addresses remain blocked. The public fixture mounts no preload,
private CA or transport plugin. The worker regression runs against stock SSRF
code, including worker inheritance, unrelated private addresses and invalid
allowances. A green setup or worker test is not a local protocol pass; retain
the actual strict local dispatcher result separately from public evidence.

## Native workflows

- Follow the NodeBB category from Unfathomably and require an accepted membership.
- Follow the local Unfathomably Group from the native NodeBB category API.
- Publish directly into the followed NodeBB category from Unfathomably.
- Preserve a followed Unfathomably Group as its own remote category in NodeBB.
- Prove native database delivery before API lookup; a resolving search is not
  proof that an inbox delivery succeeded.
- Use ordinary NodeBB state deletes, not permanent administrative purge.
- Check topic deletion on the topic record, not its main post's deletion flag.
- Exercise browser composing, discussion replies, streaming, edits, reactions,
  deletes, concurrent federated delivery, and both unfollow directions.
- For retry qualification, observe the exact native payload in the stock retry
  queue after an owned QA outage, then prove delivery and deletion after recovery.

NodeBB's local posting delay applies to native API authors too. Concurrent
federated delivery can be tested without disabling that ordinary anti-spam policy.

The browser authoring check binds the successful HTTP request to a fresh full
status on the authenticated stream, including author, category and reply parent,
then requires its content to be visible. It does not depend on Chromium retaining
an HTTP response-body resource across the composer transition, repeat the POST,
or substitute a resolving API read. Normal browser, HTTP and stream failures
remain qualification failures.

## Evidence binding

`unfathomably-nodebb-public-companion.py` consumes successful, measured phase
receipts. It does not execute peers or turn incomplete runs into successes.
Provide `--protocol-run`, `--browser-run`, `--edits-run`, `--retry-run`,
`--concurrency-run`, `--follows-run`, `--audit-run`, and `--stock-run`, together
with the original `--protocol-log`, public JSON `--audit`, explicit `--base-url`,
category `--identifier`, and `--candidate-sha256`. The output `--directory` must
be new and empty.

The stock attestation binds the mounted source hashes, official image, absence
of CI and transport rewrites, verified public TLS, and actual protocol script.
A retained-fixture run remains labelled as such; it is not a fresh-bootstrap
claim. Preserve failed attempts separately. Never copy credential-bearing
launch scripts or tokens into public evidence bundles.

## Known protocol ambiguity

Stock NodeBB 4.16.7 reuses an identical, timestamp-free Like identifier after
Undo. Its actor and post documents do not advertise a public liked/likes
collection that could confirm a new vote. A new user action and a delayed old
delivery are therefore indistinguishable on that wire representation.

Unfathomably retains its stale-Like replay protection. For imported posts whose
native `pid` is the exact canonical object URI, `RemoteLikeState` can reconcile
the ambiguity through the peer's public native `/api/v3/posts/:pid/voters` API.
It binds the deterministic Like ID and `/uid/:id` actor to a local numeric voter,
first verifies the native post identity, and requires fresh, bounded anonymous
HTTPS reads without redirects or borrowed credentials. A visible current voter
can prove presence; only a complete identifiable list can prove absence.

Private, partial, malformed, unavailable, or differently addressed native posts
keep the conservative replay behavior. A late Undo is ignored only when an
earlier Undo exists and current public state proves the later vote still exists.
The companion evidence writer does not perform these HTTP reads or repair votes.
Backend generation tests and the owned native Like/Undo/re-Like/final-Undo cycle
qualify the behavior separately. NodeBB also lacks Threadiverse remote group
moderation and modlogs.

<!-- end of README-nodebb-native-qualification.md -->
