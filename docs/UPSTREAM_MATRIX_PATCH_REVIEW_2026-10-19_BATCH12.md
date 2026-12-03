# Upstream Matrix Patch Review, Forgejo Federation Security, 2026-10-19

This batch follows the release-level review with three direct Forgejo source
diffs retrieved from the official Codeberg API. No Git clone or workspace
checkout was used.

## Reviewed changes

- `540551acf2eb847cb042aaa9ce6333b27cf7b6e9`, “federation: protect against
  SSRF attacks”: binds ActivityPub client requests to the expected federation
  host and validates the key/actor host relationship. Its integration coverage
  exercises host mismatch cases and private/loopback rejection.
- `da8d5a8aef80f4caa10e3ad153881039817a8b78`, “activitypub: restrict HTTP
  redirects”: refuses redirects in the ActivityPub client, including signed
  mailbox requests.
- `5c105c2e06d36fdf8cf23fcfc32289155a5e5991`, “fix(federation): fix
  hostmatcher patterns”: avoids injecting default ports into reconstructed
  federation URIs and matches both normalized and explicitly port-qualified
  host patterns.

## Comparison with Unfathomably BE

- Shared-key admission already requires an HTTPS key URI and the same HTTPS
  origin as the asserted actor URI. Remote document requests use the
  public-only network policy and a shared finite request/redirect/byte budget.
- The document-fetch path permits redirects only for GET and HEAD. POST bodies
  are not redirected through that path. Tests already assert that private
  redirect targets never reach the HTTP adapter, including when callers try
  to override the public-only option.
- This is a deliberate compatibility-preserving alternative to Forgejo's
  blanket redirect ban for document GETs, while retaining the security
  properties of private-address rejection, finite redirect count, bounded
  response size, and no redirected POST in the document client.
- The generic `Pleroma.HTTP` builder defaults to Tesla redirect middleware.
  This batch has not established whether every signed outbound ActivityPub
  inbox POST overrides that default. Treat that call path as an open security
  audit item; do not claim outbound POST redirect safety until the publisher
  callsite and a regression test prove it.
- Forgejo's default-port regression is a useful test idea for custom-port
  actors and key IDs. No mismatch was demonstrated in the current Unfathomably
  URI/key handling, so no normalization change was made.

## Disposition

- No behavior change was made in this batch because the safe redirect and host
  binding policies are distributed across existing Unfathomably components,
  and the outbound publisher redirect question needs a precise callsite review
  before a patch can be safely scoped.
- Next action: inspect the signed outbound ActivityPub delivery call path and
  add a regression that proves a 307/308 inbox response cannot replay the
  signed body to another origin. If it can, disable redirects specifically
  for signed federation writes without removing compatible GET redirects.
- The ForgeFed lane remains experimental. This security review does not prove
  full Forgejo project/issue compatibility.

## Sources

- https://codeberg.org/forgejo/forgejo/commit/540551acf2eb847cb042aaa9ce6333b27cf7b6e9.patch
- https://codeberg.org/forgejo/forgejo/commit/da8d5a8aef80f4caa10e3ad153881039817a8b78.patch
- https://codeberg.org/forgejo/forgejo/commit/5c105c2e06d36fdf8cf23fcfc32289155a5e5991.patch
