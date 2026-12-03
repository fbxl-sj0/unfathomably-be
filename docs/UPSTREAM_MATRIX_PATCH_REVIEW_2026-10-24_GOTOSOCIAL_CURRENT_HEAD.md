# GoToSocial current-head review

Review date: 2026-10-24

Current upstream head from the synchronized Codeberg mirror: [4c6e0a72e1b8d10c0b18fbe2d804656c73c7cfc7](https://codeberg.org/superseriousbusiness/gotosocial/commit/4c6e0a72e1b8d10c0b18fbe2d804656c73c7cfc7).

## Changes reviewed

- [311cecaeb6e302509c847d20e21185a7ec41d28d](https://codeberg.org/superseriousbusiness/gotosocial/commit/311cecaeb6e302509c847d20e21185a7ec41d28d) requires related status/account URIs to share an IDNA-normalized host during dereferencing.
- [4c6e0a72e1b8d10c0b18fbe2d804656c73c7cfc7](https://codeberg.org/superseriousbusiness/gotosocial/commit/4c6e0a72e1b8d10c0b18fbe2d804656c73c7cfc7) keeps poll option `name` values as plain text rather than HTML.

## Disposition

The poll-name invariant is already implemented in the BE. Question and Answer option names share `Pleroma.Web.ActivityPub.ObjectValidators.PollOption`: harmless entities are decoded, while actual markup is rejected before storage. No duplicate sanitization change is needed.

The dereference patch overlaps existing protection: `Pleroma.Object.Containment` normalizes DNS hosts with IDNA and checks the fetched object actor against the requested object's origin; the Question and Article/Note/Page validators also run host-match validation. GoToSocial additionally requires canonical URLs and every `attributedTo` URI to share that host. That extra restriction was not ported: custom profile URLs and cross-host attribution may be valid here, and this review found no demonstrated local exploit requiring that compatibility tradeoff.

No BE/FE source or changelog change, test run, or deployment was made for these already-covered or unproven differences. The broader GoToSocial current-head audit remains open.
