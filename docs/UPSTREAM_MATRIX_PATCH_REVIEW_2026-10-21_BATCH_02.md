# Upstream Matrix Patch Review, Batch 02

Reviewed 2026-10-21. This is a continuation of the matrix audit, not a claim
that the full matrix is complete. Head screening and patch review are recorded
separately; blocked or unresolved repository access is not counted as reviewed.

## Concrete dispositions

| Project and commit | Review depth | Finding and disposition |
| --- | --- | --- |
| Misskey `8802b29c1336a29c39dfcdd98a1045b9bdef36e6` | Patch | The streaming work caps WebSocket payloads at 1 MiB, disables per-message compression, tracks active connections per user, and publishes packed notes to antenna streams. These are useful resource-safety ideas. No port was made: the local server uses a different Cowboy/Elixir transport, so its frame and connection lifecycle settings need a dedicated local mapping before changing behavior. |
| snac2 `b987757ecfdba0346a4f3b80c6f19175ead8d916` | Patch | Removes a prior special case that treated `video/mp4` ActivityPub attachments as playable media. Preserve the revert; do not add that special case without a PeerTube interoperability reproduction. |
| snac2 `7c36898eb20484149627fd31bd8b05aebad342d9` | Patch | Makes `RE:` quote-link parsing accept either zero or one following space and trims the extracted URL. Potential text-normalization lesson only; no local equivalent confirmed in this pass. |
| NeoDB `7c834971285b2cd243ae68ef6ccda018e267289b` | Patch | Adds recommendation-source filtering and a paginated dismissed-items view. This is product-local discovery behavior, not an ActivityPub interoperability fix; defer as a separate Worlds UX feature rather than porting NeoDB's model/API. |
| NeoDB `dc8ea89b88e451737c950d0594ba4289683fd6d6` | Patch | Adds a CSRF-protected mark-all-conversations-read action and fixes button sizing. The conversation model and page are specific to NeoDB; no direct port identified. |
| Ghost `11af3e13fdd310492ec6988585f2ed64be7a54ed` | Patch | Uses a typed password-hash field for reset-token invalidation and adds focused reset tests. The invariant is valuable, but this package-specific API change is not portable. A local password-reset token audit remains separate work. |

## Latest-head screening

- PiFed: `51adbcb55f8d321faaf7d8c178ee6311acb20c99` updates passkey packages;
  immediately preceding image/certificate commits refresh the container CA
  bundle and `certifi`. These reinforce the already-applied BE minimum CA
  package-version safeguard motivated by the compromised eMudhra roots.
- Akkoma: `a69f0b9e328dd6c12bf4a308892041035408d03a` removes end-of-life Debian
  Bullseye release support. This is packaging lifecycle maintenance; no local
  Bullseye target was identified for a port in this pass.
- Iceshrimp: `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` is a release; adjacent
  SDK/build commits include an eMudhra preload path correction. No ActivityPub
  behavior change was identified in these head commits.
- Iceshrimp.NET: `6ec06d40161368f358826e81621e5398a87aa09f` updates CA
  certificates for non-CI builds, reinforcing that certificate remediation
  must cover the runtime image, not only a build/test stage.
- PeerTube: latest retrieved commits were translation updates; no protocol
  behavior change was identified in that head sample.
- NodeBB: `acca7f3471abd1c9ad1748a982b2408afa9dda73` refactors topic tag storage;
  not an ActivityPub behavior change.
- BookWyrm: latest retrieved commits were locale updates; no protocol behavior
  change was identified in that head sample.
- WordPress ActivityPub: latest retrieved commits adjust the Reaction Counts
  block styling. This is a WordPress theme/UI feature, not a federation change.
- Funkwhale: latest retrieved commits were translation/changelog updates; no
  protocol behavior change was identified in that head sample.

## Still unresolved in this batch

- Misskey's latest streaming patch has not been compared against the exact local
  Cowboy/WebSocket options and per-user activity-update lifecycle.
- The local password-reset token invalidation invariant has not been verified
  against Ghost's tests.
- Pleroma's current official commit feed/API could not be retrieved from the
  attempted URL; that lane remains open rather than counted as reviewed.
- Bonfire's GitLab feed returned a Cloudflare challenge, and the guessed
  ForgeFed Codeberg path returned 404. Neither lane is counted as reviewed.
- Head screening does not substitute for patch review. The matrix-wide roster
  and reviewed-count ledger still require reconciliation before reporting a
  completion percentage.
