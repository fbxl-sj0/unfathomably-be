# Upstream Matrix Patch Review, 2026-10-23, Batch AA

## Fedify security fixes after the October 1 matrix snapshot

Reviewed upstream runtime commits:

- `c969356f4bbbf7e0de2b75dd84574934c7427cc1`, "Bind activity IDs to actor origins".
- `91c67cf68d133e9fdbe30fb769a83e78bfd6f4f1`, "Reject document URLs containing credentials".
- `b0d79c594a2d1a5548d011f1e5631f791d59bf1a`, "Bind fetched actor documents to the requested actor ID".

Primary patches:

- https://github.com/fedify-dev/fedify/commit/c969356f4bbbf7e0de2b75dd84574934c7427cc1
- https://github.com/fedify-dev/fedify/commit/91c67cf68d133e9fdbe30fb769a83e78bfd6f4f1
- https://github.com/fedify-dev/fedify/commit/b0d79c594a2d1a5548d011f1e5631f791d59bf1a

### Activity IDs must belong to their actor origin

Fedify's inbox fix rejects a signed activity whose ID has a different origin
from its actor before routing or idempotency handling. The local backend
already enforces this in `Pleroma.Web.Plugs.InboxGuardPlug.require_activity_origin/1`.
The inbox routes run through that plug after signature negotiation and before
the controller can enqueue a receiver job. Existing tests reject foreign
origins, scheme changes, and effective-port changes, while preserving id-less
legacy deliveries. No duplicate patch was needed.

### Credential-bearing document URLs

Fedify now rejects URL userinfo in document URLs, redirects, and alternate
links regardless of private-address opt-in. The local ActivityPub ID and key
ID parsers reject URL userinfo, the shared-key document resolver only accepts
safe HTTPS identities, and the HTTP public-address boundary rejects parsed
URIs with userinfo. Existing signature coverage verifies credential-bearing
key IDs are rejected before actor discovery. No broader allowance was found
that would justify a source change in this batch.

### Bind a fetched actor document to the exact requested ID

The local shared-key document resolver already compares the fetched actor's
identity to the requested actor URI and has a regression for a same-origin
wrong actor ID. The ordinary actor-key path, however, accepted the `User`
returned by `get_or_fetch_by_ap_id/1` without a final equality check at the
signature trust boundary. Added that check and a regression which supplies a
different actor row for the requested actor and proves its public key is not
accepted. This keeps a redirect, alternate representation, or mis-served actor
document from lending its key to the requested identity even if an upstream
fetch path changes later.

### Qualification and scope

- Added focused regression coverage in `test/pleroma/signature_test.exs`.
- The focused test was not run in this batch. The saved qualification receipt
  records the local Mix dependency/build blocker; no dependency was fetched or
  replaced to work around it.
- No FE source, live server, or deployment was changed.
- This closes only the three Fedify security comparisons above. The Fedify
  current-head interval and the broader matrix remain open; continue from the
  next exact current-head commit, not from the October 1 release tag.
