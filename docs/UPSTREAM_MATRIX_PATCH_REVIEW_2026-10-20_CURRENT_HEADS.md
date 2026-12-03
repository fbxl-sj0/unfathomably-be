# Upstream matrix current-head review: 2026-10-20

## Inventory and remaining work

- The behavior matrix contains 52 lanes: 51 source-backed repositories and one behavior-only lane.
- The latest workload snapshot records 1,412 unreconciled commit rows across 33 streams. This head-focused pass does not subtract from that historical ledger because the commits reviewed here have not yet been matched to its row identities.
- The same snapshot records 206 API/UI entries as open, but those entries are stale and need revalidation; they are not 206 confirmed defects.
- The prior source-head refresh baseline was 36 of 52. The subsequent current-head pass produced 50 concrete source results; Pleroma's official Forgejo listing confirms `687fa6e1b2` from 2026-10-04. The remaining repository endpoint is microblog.pub on SourceHut, whose direct log request returned HTTP 418. Do not report a clean 51/51 reconciliation until its source mapping and the head-result set are matched explicitly.

## Current-head patch dispositions

- BookWyrm `167fbe0c5814dbfd64ebba8c236ddaa6bb32a931`: reviewed its actorless Series collection and ordered SeriesBook relationships. Current source already projects cached SeriesBook membership onto Work records in BE reading discovery; the FE lists Series entries in published order and links each entry to its Work. The focused FE card test passes 5/5. Added a BE regression for the cached Work/SeriesBook projection; BE ExUnit remains unqualified because the Windows `majic` dependency requires unavailable POSIX `arpa/inet.h`. Treat the workflow as implemented in source, not fully qualified on all layers.
- Misskey `76820f73954169dbe83d6875c095e2f46b50f476`: applied the transferable description-sanitizing lesson by routing metadata summaries through the existing content-aware HTML-to-text conversion. A focused regression covers script/style contents.
- Hollo `e1523e6f9971b35dbff27017fb4d8a2bfc9b1081`: reviewed the transport and reverse-proxy boundary. Its streaming server replacement and worker lifecycle are architectural, not a safe local cherry-pick. The local BE does not consume forwarded host/protocol headers; retain the operational requirement that the trusted reverse proxy controls forwarded headers if that configuration changes.
- Mastodon `16524aaba202d60c63419d81175ab4a9cf30ac0e`: admin notification i18n cleanup only; no corresponding defect found in our FE from this diff.
- NodeBB `73334d7bbee9e262e6eb030b8c8397023589e3e8`: guest default-settings behavior is specific to NodeBB's ACP and has no compatible server-side analogue here.
- NeoDB `7c834971285b2cd243ae68ef6ccda018e267289b`: recommendations can be filtered by origin and dismissed recommendations can be restored/listed. Our shared discovery surfaces do not currently implement NeoDB's opt-in recommendation model, so do not mirror its account-specific API without a product design for federated recommendations.
- Pleroma: current official repository head is `687fa6e1b2`, a documentation change; no BE behavior change to backport from the head itself.
- Gancio and Mitra current-head windows have completed patch-review records.
- Forgejo's Oct 20 20-commit current-head window is patch-reviewed; see its dated review record. No direct BE/FE port was justified.

## Source change in this pass

Remote-derived metadata descriptions now use `Pleroma.HTML.strip_non_content/1` instead of tag-only stripping. This reuses the BE's existing parsed-HTML handling and avoids exposing hidden or non-content fragments in metadata summaries. The new focused test checks retained prose and excluded script/style content.

The same Misskey lesson is now applied to the remote BookWyrm catalogue
description fallback. Its previous tag-only conversion could retain the text
inside `<script>` and `<style>` nodes. The fallback now uses
`strip_non_content/1`, with a discovery regression asserting that authored
summary text survives and script/style payloads do not. This is an additional
application of the already-reviewed Misskey commit, not an additional matrix
head or a claim that the BookWyrm Series workflow is complete.

## Next bounded pass

1. Reconcile the current 51-repository source-head set against the source index and settle the SourceHut endpoint for microblog.pub.
2. Resolve the remaining microblog.pub SourceHut head mapping, then patch-review any current head whose exact commit body has not been fetched.
3. Reconcile the 1,412 open commit rows to concrete SHAs before changing its denominator; continue easiest-first across dependency/documentation-only rows, then behavior fixes, then architectural changes.
4. Revalidate the 206 stale API/UI entries against current source and runtime evidence instead of treating them as defects.
5. Finish BE qualification for the existing BookWyrm SeriesBook-to-Work projection. The FE ordered-entry navigation is covered by a passing focused test; the new BE regression has not been executed on this Windows toolchain.

## Reconciliation update, 2026-10-20

- The official Gancio head and recent window described in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_DISCOURSE_GANCIO.md` have a complete
  patch disposition. Keep the separate patch-review record authoritative for
  that window; only a newer unreviewed Gancio commit should reopen it.
- Mitra's current head and seven-day window are dispositioned in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_MITRA_MASTODON.md`. Forgejo remains
  unresolved because the Codeberg patch content was unavailable.
- The 50-head result is a lookup count, not a clean repository mapping or
  patch-review count. Keep the microblog.pub SourceHut crosswalk open until
  the source identity and result set are joined explicitly.
- Mastodon commit `23068bd741dbd960590ea51609ae946c75f2b81a` now has a complete
  no-port disposition in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_MASTODON_MODERATION_SUBSCRIPTIONS.md`.
- Forgejo's patch endpoints are no longer an open item for the Oct 20
  window: the official API yielded the diff content, now dispositioned in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_FORGEJO_CURRENT_HEAD.md`.
