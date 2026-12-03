# Iceshrimp secure-mode enforcement and queue access review

## Secure-mode enforcement

- Upstream: Iceshrimp commit
  [`feee759dc4e8b54c96917a82da654589f490c5cb`](https://iceshrimp.dev/iceshrimp/iceshrimp/commit/feee759dc4e8b54c96917a82da654589f490c5cb).
- The patch removes the persisted/admin-editable `secureMode` setting and its
  migration column. `check-fetch.ts` no longer skips signature verification
  when both secure and private modes are off. Most ActivityPub responses are
  also made non-publicly cacheable; the instance actor key document remains
  public-cacheable.
- Local disposition: do not remove the configurable
  `authorized_fetch_mode` or force it on by default. Local interoperability
  intentionally supports unsigned peers through disabled/essential modes, and
  strict mode can reject peers that do not sign GET requests. The adjacent
  cache-privacy gap is addressed separately by
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_ICESHRIMP_SECUREMODE_CACHE.md`:
  responses become private and non-cacheable when local authorized fetch is
  enabled.

## Queue dashboard access

- Upstream: Iceshrimp commit
  `813af67eb876f2457ad57e32bb83245789d71afb`.
- The Bull dashboard changes from allowing admins or moderators to allowing
  admins only, while keeping dashboard responses private/revalidated.
- Local disposition: no source change yet. A focused test search found no
  Oban dashboard authorization regression in the relevant web-test tree, and
  the exact local route guard still needs direct mapping before claiming this
  behavior is already covered or introducing a second authorization layer.

<!-- end of review -->
