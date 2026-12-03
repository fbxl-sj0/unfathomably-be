# Upstream matrix patch review: Mitra, Fedigroup, Postmarks

Review date: 2026-10-21

This is a patch-level review of the currently visible upstream history for
three remaining matrix projects. It records candidate relevance, not local
implementation or qualification.

## Mitra

Repository: `silverpill/mitra` on Codeberg. The accessible mirror was synced
2026-10-20 and showed `10c06f787a4ebe5574985d8c09c76fd3b0221941` at the head.

- `69e6dbff4bc68ab65641ab302e131818df014598` changes embedded collection-item
  identifiers from canonical `HttpUri` parsing to `NonCanonicalUri` before
  dereferencing them. Mitra classifies this as a security fix to the collection
  fetcher's embedded-object origin check. This is the strongest candidate in
  this pass: map the check to Unfathomably's collection dereference path and
  ensure identifier preservation cannot bypass origin validation. Not yet
  ported; local source mapping and regression coverage remain required.
- `b80bc3a00ebe49e22e9ca5677028409dd92fcfa1` permits remote FEP-1b12
  moderator collections containing local actors. The implementation consumes
  typed collection items, distinguishing IDs from already-trusted embedded
  objects before actor resolution. Candidate for cross-instance group
  moderator interoperability; do not accept arbitrary embedded actor data
  without proving its trust and signature/origin path.
- `77c073e2e42dd04cc80030d6b558355db2574e3b` suppresses a repost when the
  announcing actor is an affiliated FEP-1b12 group, avoiding duplicate repost
  semantics for group announcements. Compare against Unfathomably's special
  handling of wrapped group Announce activities before changing behavior.
- `5f15cd6eb71313db06bd8208041bc461c2af6a35` includes followed-group top-level
  posts in Mitra's home timeline, excluding replies in that SQL branch. This
  is not automatically equivalent to the dedicated Groups feed; preserve the
  intentional distinction between home and group timelines.
- `1f94a61e7b2654caa70933753ee942dc80134941` locks post-table deletion
  selection to prevent concurrent parent/reply deletion from drifting counters,
  accounts for group-owned posts when deleting profiles, and protects groups
  that still contain conversations from orphan cleanup. This is relevant to
  our race/janitor work, but a table-wide lock must not be copied without
  checking our transaction boundaries, row counts, and contention profile.
- `41abffc6f5fa11f1598026530d652f89e6d372c7` fixes incorrect profile post
  counts; the immediately preceding deletion-accounting changes provide the
  context. Treat the exact fix as part of the concurrency/accounting review,
  not a standalone counter patch.
- `10c06f787a4ebe5574985d8c09c76fd3b0221941` advertises the NodeInfo software
  name `mastodon` for Forgejo requests. This is a deliberate client-compatibility
  workaround, not a protocol capability signal to copy generally.
- `069b86838b` silently drops `View` activities. This is low-value as a port
  unless our logs demonstrate a concrete failure or retry amplification.

## Postmarks

Repository: `ckolderup/postmarks`. The latest API result was
`3437b8ee99cccd5f508f444d454540272efb368d` (2026-05-15), following
`b32b845c3977d9bdb4091e59df7a38986d94be04` (2026-05-14).

- `b32b845c3977d9bdb4091e59df7a38986d94be04` hardens the post-login
  `sendTo` redirect. It requires a root-relative path, rejects `//` and `/\\`
  prefixes, decodes once under error handling, then repeats those checks before
  using the value as a `Location`. This prevents protocol-relative and
  malformed encoded redirects. Strong security candidate for any equivalent
  frontend or backend redirect parameter; local call-site mapping is pending.
- `3437b8ee99cccd5f508f444d454540272efb368d` is a formatting-only lint fix
  for the above change.

## Fedigroup

Repository: `guysoft/fedigroup`. The GitHub API's newest entries end at
`dffaa991170b2d20929f6a58a6c1898fa351f303` (2023-08-07), whose change wraps
per-recipient boost delivery in exception handling so one failed recipient
does not abort processing for the rest. The repository describes itself as an
alpha group server and lists search, pagination, attachment display, posting,
reactions, deletion, editing, and moderation as incomplete. No recent upstream
patches were found to port; its matrix value is still as a group-federation
behavior target, not as a source of current implementation patterns.

## Disposition and remaining work

- No BE or FE source was changed in this review. The findings above need
  call-site mapping before implementation; the review does not establish that
  equivalent protections are absent locally.
- Next, map the Mitra embedded-object origin check and Postmarks redirect
  validation to the canonical sources, then add focused regression coverage
  for any confirmed gap. Also compare Mitra's group-announcement and deletion
  behaviors to our existing group-feed and janitor contracts before porting.
- Upstream-only evidence is not a substitute for local qualification. No build,
  lint, test, or deployment was run in this review.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_MITRA_FEDIGROUP_POSTMARKS.md -->
