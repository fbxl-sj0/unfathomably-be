# Upstream Matrix Current-Head Follow-up: Discourse and Remaining Refs

Date: 2026-10-24

## Scope

This is a supplemental receipt for the current-patch audit lane. It does not
modify or replace the frozen provider CSV or the separate historical commit
ledger. The provider snapshot currently records 54 refs across 53 projects,
while older freshness receipts use different counts. That denominator mismatch
remains unresolved; no rows were rewritten to make the totals appear
consistent.

## Discourse ActivityPub plugin

Repository: `discourse/discourse-activity-pub`

Current head: `d89d1b0131bbce4dc4102b1409f797be39b41961` (2026-10-19).
The head commit updates translations. The latest behavior change in the
inspected window is `7d2ef6f1be31a63dbbba33a8167b801c70fe280d` (2026-09-22),
which corrects a polymorphic attachment association.

Security changes in the same current history were reviewed individually:

- `c4da09efac7a2335b2408fe98557bd26791c8278` restricts delegated Announce
  signatures to nested Create activities. The local
  `standard_object_extensions_test.exs` already exercises the important
  boundary: a group Announce cannot vouch for another actor's embedded Update.
  No blanket behavior change is proposed; broader delegation remains limited
  to the nested activity types the local validators explicitly authorize.
- `84568f292a071f1b4cb7c3479a291f0341a67001` and
  `f99854b1b4267fb94aa01daa562cddeaa0836fd2` bind HTTP signature key IDs to the
  resolved actor and its advertised key authority, including `acct:` key IDs.
  Existing local signature identity-binding and document-authority tests cover
  mismatched actor/key authority. No duplicate patch is proposed from this
  comparison.
- `b323945b009f9128fce476783dead04ece86a1c8` prevents a forged Accept from
  creating a trusted Follow row for an actor that did not issue the accepted
  Follow. The local `AcceptRejectValidator` resolves the referenced stored
  activity and requires the Accept actor to be the followed actor (or the
  explicitly authorized library owner). The incoming Accept path additionally
  checks the local follower, remote followed actor, signer identity, and
  pending relationship before accepting an embedded Follow. This is an
  existing equivalent protection; no duplicate source patch is proposed.
- `e7de0dc0ba6230d959d3281956166e3fbf7f2e0e` re-checks current visibility and
  publishability when exposing or publishing previously-created topic
  activities. The local ActivityPub outbox fetches page items with the current
  reading user and counts through the reader-visible activity query; the count
  cache is also separated by reader identity. This supports current
  visibility-aware filtering rather than relying only on creation-time state.
  No outbox content leak was demonstrated. Added
  `test/pleroma/web/activity_pub/outbox_visibility_recheck_test.exs` to verify
  that a previously visible followers-only outbox item disappears after the
  reader unfollows. This is regression coverage for current-reader visibility,
  not a runtime source fix; the new test remains unqualified.

No Discourse-derived source patch was made in this receipt.

## Other previously missing current-head refs

- Castling.club, `stephank/castling.club`, current head
  `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` (2026-06-09): dependency and
  Nix/package metadata updates only; no behavior to port.
- Ibis, `Nutomic/ibis`, current head
  `4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5` (2026-10-16): moves documentation
  into the repository and updates links; no runtime behavior to port.
- ZenPub, `dyne/zenpub`, current head
  `52b22b120cdb8e60ad27c3f29188bbf144edd6f2` (2020-12-05): no recent
  implementation activity was found, so there is no current behavior change
  to integrate.
- Friendica Addons, `friendica/friendica-addons`, current head
  `ca420749a8df9cb47182476bc3d71578886886b6` (2026-08-05): adds an OpenID
  Connect add-on. This is an optional identity-provider integration, not a
  federation behavior change; no port is proposed.
- Hubzilla Addons, Framagit `hubzilla/addons`, current add-on head
  `d8d774098c61af126df4d29564555033b6749a23` (2026-09-08): avoids a PHP fatal
  error by skipping non-string values in an incoming `to` list. This is a
  useful malformed-input hardening signal, but a string-only audience filter
  would discard valid embedded actor objects and collection forms. No
  speculative filter is proposed; a local crash-shaped input would be needed
  to justify a targeted guard and regression case.
- Iceshrimp.js, current project tip
  `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` (2026-10-21): recent history
  includes `813af67` restricting the Bull job dashboard to administrators and
  `89e6665` correcting a security-preload path. The remote commit detail was
  not accessible through its public API during review. The local dashboard
  anonymous probe returned 403, so the dashboard change does not demonstrate a
  local exposure. The backend already has eMudhra compromised-root rejection
  work; the inaccessible path-only change is insufficient evidence for a new
  patch.

## Repository availability limits

- FediGroups is an operating group service with public usage documentation, but
  no public implementation repository or current commit history was identified
  in this pass. Its group-help page describes mention-based distribution of
  public posts and opt-in group controls. This is a live interoperability
  target, not a source-commit audit target until an authoritative source becomes
  available.
- No authoritative current source repository was identified for the
  mutual-aid / Shape Trees matrix entry. Do not mark its source history reviewed
  based on standards or ecosystem discussion pages.

## Next review actions

1. Add a focused regression for visibility revocation on an already-stored
   group item if the outbox contract tests do not already cover that transition.
2. Continue current-head review from the provider snapshot without editing its
   frozen rows or merging this lane with the historical ledger.
3. Qualify the earlier ML-DSA forwarded-proof fix in a Linux build environment;
   the Windows dependency compile stopped before ExUnit and is not a passing
   test receipt.
