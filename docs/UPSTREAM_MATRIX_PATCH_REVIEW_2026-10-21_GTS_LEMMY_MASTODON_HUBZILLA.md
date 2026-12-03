# GoToSocial, Lemmy, Mastodon, and Hubzilla Head Review (2026-10-21)

## Refreshed refs

- GoToSocial current head: `311cecaeb6e302509c847d20e21185a7ec41d28d` (2026-10-21).
- Lemmy current head: `c863b1605468662a3aaeae966e57447f9c90c35a` (2026-10-21).
- Mastodon current head: `9390d7d2f285926260c3c5c0b4fd06c726aebc70` (2026-10-21).
- Hubzilla `dev`: `51fe563846e9aa028f921f1b7dd80bc7230ea40c` (2026-10-21).
- Hubzilla stable `master`: `95a57660bf2a51077140b067067ac32973dee9c9` (2026-10-20).

Hubzilla documents `master` as stable and `dev` as experimental; both refs were inspected. Its stable change only increments the release version. The current `dev` head regenerates Composer autoload/install metadata after a `composer install --no-dev` workflow change; neither is a portable application behavior patch.

## Patch dispositions

### GoToSocial

`311cecaeb6e302509c847d20e21185a7ec41d28d` validates that the requested, initial, canonical, URL, and `attributedTo` URIs involved in account/status dereferencing share one punycode-normalized host. This rejects mismatched-identity documents rather than allowing related fields to point at different hosts. It is the highest-priority security/federation candidate in this batch. No local patch is made without a fresh source-level mapping of every corresponding account/status dereference path and its existing migration/proxy exceptions.

### Lemmy

- `c863b1605468662a3aaeae966e57447f9c90c35a` removes a custom TLS verifier that accepted every PostgreSQL server certificate and uses a trusted root store for `sslmode=require`. This is a valuable database-transport security invariant, but the local deployment's configured database TLS mode must be mapped before changing defaults; no configuration change is made here.
- `75c14a94fe4aaad58d534491ab488b983b49f48b` marks personalized front-page, notification, and moderator-log RSS responses `Cache-Control: private`, leaving public feeds cacheable. This is a directly useful privacy pattern if a local authenticated feed route is exposed; no equivalent route was established in this patch review.
- `f4ad406226c27ed16bcd98c9b6408934c9f00f00` moves vote policy into community settings and federates it. This is a potentially useful group workflow feature, but requires an explicit local capability model and migration plan rather than a shallow field copy.

### Mastodon

- `9390d7d2f285926260c3c5c0b4fd06c726aebc70` removes a nested scroll container around search results, keeps `data-nosnippet` on the actual scrolling element, and hides horizontal overflow in the media modal. The single-scroll-owner pattern is a good candidate for FE pages with nested list/modal scrollers.
- `b527e2fc3bd8e988c25c53a42db7ee618da0bc73` moves the mark-all-as-read action out of the notifications column menu. This is a discoverability/usability pattern, but its redesign-specific layout is not copied without a local UI counterpart check.
- `aa7c52ab836f1ffe8455c7c49069c63cd9711427` removes a narrow-container `flex-basis: 100%` rule that forced the composer toolbar onto an extra line. Keep as a responsive-layout candidate, not a generic CSS rule.

## Result and next action

This batch makes no runtime source change: the GoToSocial URI consistency and Lemmy personalized-feed cache rules need exact local call-site confirmation, while the Mastodon patches require checking the corresponding FE scroll and notification components. Do not count these commits as implemented. Prioritize a focused local mapping of the GoToSocial account/status dereference boundary first, then the private-feed cache boundary; preserve the more extensive per-community voting model as a separate feature candidate.
