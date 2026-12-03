# Unfathomably current matrix patch review: Batch BN (2026-10-23)

This is the current-head patch queue. It is independent of the historical legacy ledger (1,412 entries); these denominators must not be combined.

Saved current-head references patch-reviewed: 29/54. Remaining saved-head references: 25. This batch does not advance the historical ledger.

## Reviewed references and dispositions

- Mitra, 94f86de087ed287cdca364af8e24fadcd8010dc5: documentation-only federation guide update; no runtime change to port.
- Streams release, 02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e: release merge/version metadata plus ActivityStreams JSON-storage sanitization/serialization changes specific to Streams' ASObjectStorage layer; no equivalent Pleroma storage path or safe direct port identified.
- Streams dev, d7cf0472b7fef9052600d6f20ed8822c2dc51735: repairs array-valued activity verbs and maps object arrays to their first value. Unfathomably already normalizes bounded activity type arrays and recognized embedded-object type arrays at the ActivityPub boundary. It deliberately unwraps only singleton object arrays and preserves multiple values; adopting first-element truncation would discard protocol data. No change made.
- Postmarks, 3437b8ee99cccd5f508f444d454540272efb368d: lint/style-only restructuring around an existing safe relative redirect check; no behavior change.
- Mastodon, 559688e153ce3a50b26e327bfe488743da99f3dc: warning-preset action category gets a non-null default and corresponding migration/test changes. This backend has no analogous warning-preset model or field; no direct feature to port.
- WriteFreely, 5d1bc057e86aafb6888bf301376b46ea5e0620e7: blocks IPv4 transition-address SSRF bypasses and validates redirects at connection time. Unfathomably's public-address policy already rejects mapped/translated IPv4, IPv4-compatible, 6to4, Teredo, NAT64 private mappings, and special-use targets; outbound transport pins validated addresses and rechecks redirect destinations. Focused policy and wire-level redirect tests cover the boundary, including an IPv6 transition-address redirect. No additional repair needed.

## Still pending / not counted as reviewed

- WAFRN, eb538e20402244b9335f6548369cb658d8beb9da: exact saved patch is a 1,199,418-character, 248-file change. Path enumeration shows broad backend, frontend, ActivityPub, AT Protocol, WebSocket, media and migration changes. This was not semantically reviewed as a whole and is not counted in 29/54; split into topical review slices before disposition.
- Pleroma, 256c493ec6935ccc9994d4c3b1126cba779bce12: saved GitLab commit endpoint returned 404 during this pass; patch not retrieved or reviewed.
- Forgejo, b021976fb1a87ec18543c3a5586ecfabcc1c06e7: saved Codeberg commit endpoint returned HTTP 429; patch not retrieved or reviewed.

No product source, FE, product changelog, test, build, or deployment was changed in this batch. The historical ledger remains untouched.
