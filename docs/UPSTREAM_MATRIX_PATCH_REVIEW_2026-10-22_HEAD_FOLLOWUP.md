# Upstream matrix current-head follow-up, 2026-10-22

## Scope

This pass completed exact patch review for seven refreshed matrix refs after
the previous 15/54 fully reviewed current-ref checkpoint. The refs reviewed
here are Forgejo, Gancio, PieFed, Discourse, NeoDB, Misskey, and NIPs.

## Dispositions

- Forgejo `ab174f856a30864668f0d3446e3b61c9f3103f98`, compared with the
  previous reviewed head `203e5bc6ef6f8fcdb9e279a5c8249a48a3493340`: the
  range changes integration-test isolation, Git-backed release/tag page
  performance, PR review-thread replies, and localization of team invitations.
  These are test-only, forge-specific, or have no local team-invitation
  counterpart. No direct port was identified.
- Gancio `f7526eadb3545d4f7e3ff58e9c7b5d2f7efc1a8f`: the reviewed changes
  update a documentation contact schedule and add a release-signature pointer.
  No runtime or federation change was found.
- PieFed `b9c026a9f4683dc3931d6da3fdb0d494deaea9f7`: its legacy Markdown
  toolbar removes the email-link action and makes normal/quick link syntax
  visible in the menu. This is editor-specific; no matching local defect was
  established, so no code was copied.
- Discourse `224e31bc757037f482682ee130fd948947947871`: adds an optional,
  query-scoped New navigator with topic/reply subsets, live tracking counts,
  pagination preservation, and `aria-pressed` state. The behavior depends on
  Discourse's topic-tracking model and does not map directly to the local
  groups-feed contract, which intentionally keeps its default view to
  top-level posts. No direct port was identified.
- NeoDB `3cee2101a0cbef4c9b66920cf39df91519db3c87`: keeps image dimensions
  consistent when EXIF rewriting fails. The BE changelog already records the
  local EXIF-rotated upload metadata/blurhash repair; no additional source
  change was justified by this patch.
- Misskey `fbd637afce6321294c3fcc289adad622c0722780`: updates its direct
  `sanitize-html` dependency from 2.18.0 to 2.18.1. That package is not a
  direct dependency in the canonical FE or BE root manifests/lockfiles, so no
  direct dependency edit was made. This does not assert that no transitive
  copy exists.
- NIPs `7b5ea85479c0b4efce3c246abefa1dae8f8f91e4`: adds NIP-CD slash
  commands as a draft optional proposal with optional client support. It is
  not mature enough to impose a protocol behavior or UI on local clients; no
  implementation was selected.

## Related implementation and security check

- The Friendica response-size lesson is implemented in the canonical BE Gun
  adapter: an over-limit response chunk is rejected before concatenation with
  the accumulated body. The BE changelog now records the allocation-bound
  behavior. Qualification and deployment have not been performed.
- The eMudhra SPKI blocklist is present in `Pleroma.HTTP.TLSKeyBlocklist` and
  is wired into outbound HTTP adapter options and mailer TLS options. The
  current BE changelog also requires an eMudhra-remediated Docker trust store.

## Progress and limits

- Fully patch-reviewed current refs: 22/54, using the prior 15/54 checkpoint
  plus these seven exact current-ref reviews.
- Current refs not yet patch-reviewed: 32/54.
- The separately tracked 1,412-row historical commit corpus and the Native
  API/UI ledger overlap this head audit and must not be added to its count.
- No FE code changed. No tests, build, lint, or deployment were run in this
  pass; the Gun response-size change remains unqualified and undeployed.
- The user reported a brief Proxmox 1/2 interruption. No inference about
  application health was made from that report, and no HA controls were
  changed.

## Audit correction and additional head review (2026-10-22)

The earlier aggregate claim of 22/54 patch-reviewed heads is withdrawn. Five of the seven SHAs added in that follow-up already had exact review receipts, and the previous baseline itself conflicts (14, 15, and 18 reported). Gancio and NIPs were not found in the three narrowly searched receipts, but that is not a complete receipt crosswalk. Do not use a replacement aggregate count until every matrix SHA is mapped to a unique review disposition.

Additional exact review: Discourse 02e1115201f01cf33427b1adec96674e8010bb2b. It unifies in-app and full-load permalink resolution for Discourse topic/category slug routes, uses router replacement for internal targets, and guards deleted-topic slug lookup and visibility. Not a direct port: Unfathomably's status links use opaque IDs and the FE search found no equivalent slug-permalink resolver. No source change selected.

Iceshrimp.NET 6ec06d40161368f358826e81621e5398a87aa09f is not patch-reviewed in this pass. The public repository page exposed its subject, but the commit/API routes returned a sign-in page or inaccessible response, so no diff-based conclusion or code change is claimed.