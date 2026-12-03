# GoToSocial current-head patch review

- Upstream repository: `superseriousbusiness/gotosocial` on Codeberg.
- Current head: `311cecaeb6e302509c847d20e21185a7ec41d28d`, dated 2026-10-21. The public Codeberg API reports the commit as unsigned; the commit records review in PR #5069. The Pleroma-hosted mirror independently exposed the same SHA and described itself as synced from upstream on 2026-10-22.
- Five latest commits were patch-reviewed from the upstream `.patch` endpoint: #5069, #5066, #5062, #5061, and #5060.

## Dispositions

- `311cecaeb6e302509c847d20e21185a7ec41d28d` (#5069), require the requested, initial, final, JSON-LD ID, URL, and attributed-to URIs involved in account/status dereferencing to share a normalized host: substantially covered in the relevant BE trust boundaries, but not copied as a blanket rule. `Pleroma.Object.Containment.same_origin?/2` normalizes DNS through IDNA and compares scheme, host, and effective port. ActivityPub object validators apply host matching to object ID and actor for Notes/Articles, Events, media objects, and Polls. The remote object fetcher separately guards final response origin and object identity. Its tests intentionally retain verified canonical redirects, including IDNA-equivalent origins. A blanket constraint on every `url` and every `attributedTo` value could reject canonical mirrors, external source links, or multi-author/group metadata; no narrower failing case was established in this review.
- `d02dc1533a89aa71aed9235ececfc6676795693f` (#5062), catch malformed JSON from the GoToSocial admin AP-URL diagnostic and show the raw body instead: no equivalent AP-URL diagnostic view exists in the canonical FE/BE search, so no port.
- `0be6d0eb85fae22c2d8f1e078849c02fe0fa0e47` (#5060), use `net.JoinHostPort` for GoToSocial's built-in Let's Encrypt HTTP listener on IPv6: no port; public TLS termination belongs to the separate Caddy layer in this deployment, not an embedded BE ACME listener.
- `ca33d8f86c94fc1a9211be2527af7876c07b2f73` (#5066), bump GoToSocial's Go version, Alpine image, and project-specific build container: no source port; these toolchain versions are not Unfathomably BE dependencies or build images.
- `fad24a7789c516eb4831c7465eb03839f8d94e3a` (#5061), log before a potentially long database migration empties a GoToSocial-specific `mentions` column: useful operational pattern, but not portable as-is. No corresponding silent, long-running BE migration was identified in this scoped review; the existing background migrator already exposes migration progress and fault-rate state.

## Evidence and limits

- Upstream current-head API: `https://codeberg.org/api/v1/repos/superseriousbusiness/gotosocial/commits?limit=5`.
- Exact upstream patches: `https://codeberg.org/superseriousbusiness/gotosocial/commit/311cecaeb6e302509c847d20e21185a7ec41d28d.patch` and the four neighboring SHA `.patch` endpoints.
- Local source evidence: `Pleroma.Object.Containment.same_origin?/2`, `Pleroma.Web.ActivityPub.ObjectValidators.CommonValidations.validate_host_match/2`, object-fetch identity/origin tests, and a focused FE/BE search for the AP-URL diagnostic.
- No product source changed. No test/build/deployment/live check ran for this upstream review.
- These five SHAs have patch-level dispositions, but the aggregate matrix count stays unchanged until they are joined to the exact predecessor-head receipt.

<!-- end of GoToSocial current-head patch review -->
