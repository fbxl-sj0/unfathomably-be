# Upstream matrix patch review: Flohmarkt and Wanderer

Date: 2026-10-19

This batch records current-head refreshes and focused patch review for two
existing federation-matrix sources. It is not a complete history audit for
either project.

## Progress accounting

- Refreshed source heads: 24 of 52 behavior lanes; 28 remain.
- The source census has 53 entries because one behavior lane can have more than
  one source. FediGroups remains the one lane whose source mapping is not
  resolved.
- Head refreshes, subject screening, patch-level review, implemented findings,
  and verified fixes are tracked separately. This batch made no product-code
  change and adds no changelog entry.

## Flohmarkt

Source: [flohmarkt/flohmarkt](https://codeberg.org/flohmarkt/flohmarkt)

Current main head observed for this review: `87ac2c47de3eb2152b48bad1cb87e8b259c3d446`
(2026-09-10), “tag-cloud element has to exist for updating an item by adding a
tag.” The preceding reviewed fix is
[`66d6025ecfdc92292cfd31e486185fee9087241c`](https://codeberg.org/flohmarkt/flohmarkt/commit/66d6025ecfdc92292cfd31e486185fee9087241c).

Patch findings:

- Keep the tag-cloud DOM target present when an item has no tags, so a later
  tag addition can update the existing view.
- Build update notifications from the newly persisted item rather than the
  stale pre-update value.
- Avoid rendering an empty instance-rules section and explain the public
  visibility of the administrator identity during setup.

Disposition: these are focused marketplace UI and persistence-consistency
repairs. They do not expose a matching Unfathomably BE/FE defect or a reusable
federation behavior change, so nothing was copied. This review does not claim
that the full Flohmarkt create, search, offer, and conversation workflows have
passed interoperability tests.

## Wanderer

Source: [open-wanderer/wanderer](https://github.com/open-wanderer/wanderer)

Current `main` head observed: `298d3369354862d96bd1f769880a047ca90e2b2e`
(2026-10-17). The reviewed federation patch
[`0f29311ce049079284965f72432aaf3b25ff08b7`](https://github.com/open-wanderer/wanderer/commit/0f29311ce049079284965f72432aaf3b25ff08b7)
keeps single GPX/photo/avatar attachments represented as arrays on the wire
while accepting either an array or a bare attachment object on import.

Other reviewed changes include follower fanout query consolidation, bounded
remote actor documents, request timeouts, size limits for plugin sync results,
and improved diagnostics when federation processing fails. The latter still
acknowledges a failed activity with HTTP 200; that behavior was not copied,
because it could hide failed processing from a sender that relies on retries.

Local comparison and disposition:

- Incoming ActivityPub attachment normalization already accepts a map or list
  and normalizes it through the existing transmogrifier path. The object view
  delegates representation to the existing object-preparation path. This is
  not proof that every outgoing single-attachment shape is covered by a wire
  regression test, so that exact outbound edge remains open rather than being
  marked equivalent.
- Existing remote-object fetches have response-size bounds, and the media proxy
  has URL/host validation with private-address coverage. The Wanderer
  trail-download route is a different endpoint and its redirect, DNS-rebinding,
  and connection-time destination guarantees were not proven equivalent here.
  No generic fetch-security patch was copied without that boundary review.
- Wanderer disclosed an unauthenticated IDOR affecting private trail and
  comment ActivityPub endpoints in v0.19.3, and later hardened federation and
  outbound URL fetching in v0.20.0. This is a high-priority comparison target,
  not evidence by itself that Unfathomably has the same defect. The local object
  renderer alone cannot establish route authorization; controller-level access
  parity remains unresolved and must not be reported as cleared.

No confirmed local defect was safe to patch from this comparison alone.

Primary sources:

- [Wanderer attachment interoperability patch](https://github.com/open-wanderer/wanderer/commit/0f29311ce049079284965f72432aaf3b25ff08b7)
- [Wanderer releases and security notes](https://github.com/open-wanderer/wanderer/releases)
- [Wanderer security advisories](https://github.com/open-wanderer/wanderer/security)

## Next audit actions

1. Audit Unfathomably's ActivityPub object-route authorization against private
   status visibility, including unauthenticated requests and collection paths.
2. Confirm single-attachment outbound JSON-array behavior with a focused wire
   test before calling it equivalent to Wanderer's compatibility fix.
3. Review remote fetch redirect and resolved-address enforcement at the actual
   connection boundary, not only URL parsing.
4. Continue the remaining 28 source-head refreshes without conflating them
   with commits screened, patches reviewed, or fixes qualified.
