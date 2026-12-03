# Current-head matrix review: Fedify, Funkwhale, Misskey, and Bonfire

Date: 2026-10-24

This note records patch-level comparisons for the current-head changes reviewed
in this batch. It is separate from the frozen historical ledger and current-head
CSV.

## Fedify outbound request hardening

Fedify's recent outbound-delivery work hardens inbox and redirect validation and
pins resolved addresses to prevent DNS rebinding. The BE already applies the
equivalent policy to federation, rich-media, and media pools: it validates every
redirect destination, resolves public addresses, pins the selected address in
the Hackney adapter, retains the original Host and TLS SNI, and disables
adapter-level automatic redirects. No additional source port was justified.

## Funkwhale multi-link audio uploads

Funkwhale commit `d4c31c9400c1d372aa08e51d1b6acfa8ce499662` changed Audio upload
objects to accept a list of ActivityStreams links and select a playable audio
link. Unfathomably's Worlds audio discovery already normalizes multiple `url`
candidates, selects direct media by MIME type, bounds the number of sources,
and has regression coverage for multiple remote audio links.

### Follow-up: status attachment rendering

The ordinary Mastodon status renderer was a separate path: it selected the
first valid attachment URL even when the attachment declared a different media
type. It now prefers a candidate URL from the same MIME family, while retaining
the original first-valid fallback for older peers that omit MIME metadata. A
regression covers an HTML landing link preceding the playable audio URL. The
focused test has not yet run on the supported BE toolchain.

## Misskey percent-encoded URL moderation

Misskey commit `fa478ce762a8b55ab14ed90f7b04f803a289a006` adds moderation checks
for prohibited terms encoded in URL paths and query strings. Unfathomably's
keyword policy already creates percent-decoded URL matching variants without
rewriting the federated object. No source port was justified.

## Bonfire FEP-8b32 proof forwarding

Bonfire's current federation documentation distinguishes an embedded object
proof from the HTTP signer and preserves the origin author's proof when a group
relays the activity. Unfathomably already verifies forwarded proof keys against
the actor's exact assertion method and requires a matching canonical activity
from the origin before applying it. The comparison did reveal that the
forwarding layer dispatched EdDSA proofs but omitted the already-supported
`mldsa44-jcs-2024` suite. The dispatch and regression coverage were added in this
batch; qualification is pending.

## Other advanced current-head ranges

- BookWyrm's current changes are a Pillow dependency update; the BE has no
  corresponding Python image-processing dependency.
- Discourse's reviewed fixes target interactive OAuth through API keys, its
  AI tag tool's visibility filtering, and its polymorphic public-chat filter.
  No analogous MCP tool, API-key auth path, or polymorphic chat query surfaced
  in the local backend scan.
- dokieli's reviewed changes are document-editor behavior and accessibility;
  Manyfold's change is specific to its F3D model renderer. Neither maps to an
  equivalent BE behavior in this patch window.
- Forgejo's reviewed changes concern forge dashboard/editor behavior and
  commit-status presentation, not ActivityPub federation.
- Hollo upgraded Fedify for SSRF protection; the local outbound HTTP layer
  already validates redirect hops and pins resolved public addresses.
- Lemmy's latest commit in this snapshot interval is dependency-only. No
  additional Lemmy behavior change was selected for a port in this pass.

## Qualification status

The focused regression was attempted but ExUnit was not reached. After using
the existing Git-for-Windows tools and a temporary drive alias to avoid path
splitting, dependency compilation stopped because the Windows C toolchain lacks
`arpa/inet.h` for `majic`. The temporary alias was removed. No deployment was
made; this change remains unqualified.
