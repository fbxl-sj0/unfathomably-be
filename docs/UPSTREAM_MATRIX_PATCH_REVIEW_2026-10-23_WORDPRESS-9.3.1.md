# WordPress ActivityPub 9.3.1 Patch Review

Review date: 2026-10-23

Scope: three merged upstream changes included in the WordPress ActivityPub
9.3.1 release. This is a patch-level review receipt, not a reconciliation of
the current-head snapshot or the historical CSV ledger.

## Reviewed patches

### HTTP signature original-host binding

- Upstream: [PR #3719](https://github.com/Automattic/wordpress-activitypub/pull/3719)
- Merge commit: `5453fe737a6351d001aab5b0a47d87a338a2701c`
- Disposition: already covered; no port.
- Upstream issue: the Draft Cavage verifier could use client-supplied
  `X-Original-Host` when constructing the signed host component. WordPress now
  accepts that override only for configured site hosts or explicitly filtered
  aliases.
- Local comparison: `Pleroma.Web.Plugs.HTTPSignaturePlug` verifies the request
  signature from the request and its signed headers. The local code inspected
  here does not consume `X-Original-Host`. After signature verification,
  `Pleroma.Web.Plugs.EnsureHostMatchesPlug` checks the actual `Host` against
  `Endpoint.url/0`, rejects duplicate or absent Host headers, and rejects
  mismatches. Adding WordPress's separate override allowlist would introduce a
  trust input that the local path does not need.

### Reader feed owner authorization

- Upstream: [PR #3717](https://github.com/Automattic/wordpress-activitypub/pull/3717)
- Merge commit: `ba9f18017d9815b22bcef5fe32e640079ea2d2f4`
- Disposition: platform-specific; no port identified.
- Upstream issue: an anonymous WordPress caller with user ID zero could match
  the blog actor, also represented by zero, and pass a shared feed-owner check.
  The fix requires an authenticated user before comparing ownership.
- Local comparison: the inspected code has no equivalent WordPress Reader feed
  owner predicate or blog actor represented by the anonymous-user sentinel.
  This patch does not map to the local ActivityPub timeline authorization
  contract; no broad authentication rule was inferred from it.

### Actor-list URL scheme validation

- Upstream: [PR #3718](https://github.com/Automattic/wordpress-activitypub/pull/3718)
- Merge commit: `562072c71f60ffdc30b788184e98672fd2c3e49a`
- Disposition: no equivalent UI path found in the inspected FE; no port.
- Upstream issue: server-rendered follower/following entries validated actor
  links, but the paginated client-rendered path did not. The client now applies
  the same safe-URL check and leaves unsafe entries unlinked.
- Local comparison: the inspected FE applies `isSafeUrl` to account website
  links. The searched component/page paths did not expose a matching paginated
  actor-list renderer, so this particular server/client rendering divergence
  is not present in the identified surface. This receipt does not claim a
  repository-wide URL-safety audit.

## Result

No product source or changelog change was warranted by these three patches.
No tests, builds, deployments, or production mutations were performed in this
review slice. These upstream PRs have not been joined to a current-head matrix
snapshot and must not be counted as historical CSV dispositions.
