# Matrix Latest-Head Review, 2026-10-21

## Refresh status

- Checked 31 GitHub branch feeds, 12 accessible Forgejo branch APIs, and six
  GitLab branch APIs against the recorded 53-ref matrix snapshot. Friendica
  add-ons and Pleroma refs were also checked through their current Forgejo API
  after the snapshot's GitLab-style endpoint returned 404.
- Confirmed 51 matrix refs at their recorded heads. The sourcehut
  microblog.pub ref was confirmed only through the `git.jon-e.net` v2 mirror;
  the recorded sourcehut API path returned 404. The `git.ondrovo.com` FediGroups
  branch is still blocked by its Anubis challenge, so its head remains
  unverified.
- The Bonfire SHA in the snapshot is 39 characters. The live 40-character SHA
  is `83910578d155566bd6f57689cbe4c0bd0b29ae9b`; it is the same branch head,
  but the frozen snapshot should be corrected in a separate ledger repair.
- The separate GitHub Friendica add-ons `2026.08-rc` branch is at
  `ca420749a8df9cb47182476bc3d71578886886b6`, while the matrix's Friendica
  Forgejo branch remains at `ce153ff6fe43bd21f08972acdd25e504bb6e2959`.
  The GitHub commit restores a large optional OpenID Connect login add-on and
  is not a direct federation improvement for this backend.

## Patch findings

- Discourse head `3d9c0f69102ca88a524620e0fe0e56ff0514345e` authorizes access to
  a requested raw post revision against the revision's visibility range. The
  local status-history controller already checks visibility of the current
  activity. Discourse's additional hidden-revision model has no direct local
  counterpart, so this patch was not copied without equivalent revision-level
  moderation state.
- GoToSocial head `311cecaeb6e302509c847d20e21185a7ec41d28d` verifies that
  dereferenced actor/status identifiers, URLs, authorship, and the requested
  URI agree on host. The backend already has IDNA-aware same-origin containment
  and final-response-origin checks. A broader URL-host restriction was not
  added because canonical aliases and specialized actors need a compatibility
  audit before tightening acceptance.
- Friendica head `faf0ce587f0d8a289efd84b6ab997d956ccd0ea9` bounds image decode
  memory from declared dimensions before invoking GD. The same protection is
  already present in `priv/media_image.py` through a pixel ceiling, axis
  ceiling, ImageMagick memory limits, and a working-memory reserve.
- WAFRN head `eb538e20402244b9335f6548369cb658d8beb9da` includes a bounded
  jittered remote retry strategy. The actor-collection refresh worker used a
  deterministic linear delay, so this batch added 20% bounded jitter while
  retaining its existing five-minute ceiling.
- Fedify PR 1299 adds authenticated actorless FeatureRequest handling and
  request-scoped JSON-LD interpretation snapshots. This is a substantial
  security-sensitive feature path; no partial actorless acceptance was added
  without porting its authenticated-principal and context-binding invariants.
- snac2 head `b987757ecfdba0346a4f3b80c6f19175ead8d916` removes a special case
  that treated an MP4 Link as a media attachment. The local matching ingestion
  path was not established in this review slice, so no behavior change was
  inferred from that revert.

## Remaining review work

This is a head refresh and a partial patch review, not completion of the
matrix-wide latest-commit audit. The remaining current-head commits still need
patch-level review, and the FediGroups and sourcehut origin refs need reliable
head access before they can be called fully audited.
