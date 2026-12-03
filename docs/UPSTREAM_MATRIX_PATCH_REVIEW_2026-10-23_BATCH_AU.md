# Upstream patch review - Batch AU

Date: 2026-10-23
Scope: Pixelfed candidate d243555 from the 2026-10-01 ledger window.

## Candidate d243555

Upstream commit: https://github.com/pixelfed/pixelfed/commit/d2435551fd62b1139facdd79dc590f18f862ad1c
Primary diff SHA256: f02fd61a17619a3ec408eed48e364b8e0d33969e9072688467b9bd7b7b366f4a

The patch makes Pixelfed's media hashtag feed tolerate incomplete status arrays: it drops entries without a status or account ID, filters blocked accounts, and retains only entries with media attachments. It adds no response fields or new route.

The native hashtag timeline builds a typed `Create` activity query, passes the reader's block and mute context into `ActivityPub.fetch_public_activities`, and supports the media-only filter. The status serializer omits a status when its object or author cannot be resolved; boosted statuses also require their original object, author and visibility to be valid. On the FE, `makeGetStatus` waits for a status account ID and, for boosts, a complete original and author. `NativeDiscoveryArticle` then hydrates that status and keeps the native catalogue entry available when a post is incomplete or unavailable. This preserves valid text-only and catalogue records while preventing partial social status data from reaching the normal Status renderer.

The native route uses database-backed Activity records rather than Pixelfed's raw nested status arrays, so the PHP array-offset guard does not have a direct code port. The equivalent data-readiness, block/mute, visibility and media boundaries are already owned by the BE and FE paths described above.

## Current source and qualification

The relevant current files match the refreshed BE r5 and FE captures byte-for-byte:

| Surface | File | SHA256 |
| --- | --- | --- |
| BE | `lib/pleroma/web/mastodon_api/controllers/timeline_controller.ex` | `575493093d0d3cbdd679677930ea07b51f0ddb202f7d50ca091d0e65657187f9` |
| BE | `test/pleroma/web/mastodon_api/controllers/timeline_controller_test.exs` | `8d19e0b645a818ed9609866050ae7b1012f232157d0df970c09547d2d8a7f8d1` |
| BE | `lib/pleroma/web/activity_pub/activity_pub.ex` | `c15e29c1d077f76140abb8c1a1d993d0d05984d94aeab96b8a9515d4526c993c` |
| BE | `lib/pleroma/web/mastodon_api/views/status_view.ex` | `3667aec16a81f2e26ec526d1212a5850a73cef0d27120345b0992c1057d2b12c` |
| BE | `test/pleroma/web/mastodon_api/views/status_view_test.exs` | `30f0769e61a66475fd5ca540974a4c1b06ccab0fe38b1d9cbe7e85f794525003` |
| FE | `src/api/hooks/discovery/nativeDiscoveryStatus.ts` | `a48c314dab6f08a5046632f9bfa271ee49c4599b03a6c0118662927931aaca87` |
| FE | `src/selectors/index.ts` | `3434ae666298095b0ef5292027df269c523ba27043af6602dac267425e6a85f8` |
| FE | `src/selectors/status-hydration.test.ts` | `0d422887cb713e18056e6204a42ffbf43b8926bee59db04ea016d215c9a9bf80` |
| FE | `src/features/native-federation/native-discovery-article.tsx` | `7d3041c7aed9f7aee2516b462cd11d13d2d3443349fdefce2e6118b41ae1d226` |
| FE | `src/features/native-federation/native-discovery-hydration.workflow.test.tsx` | `e6380730f64de87741255c1fed59cb83ab58f7c579c7e354f24c28021b555358` |

The existing test sources cover hashtag local/remote and media filtering, missing status authors, incomplete boosts, and the fallback for standalone catalogue results. This review did not rerun candidate-specific tests. The BE r5 capture remains globally non-green at 12,604/12,623 passed, 19 failures and 107 excluded on OTP 29.0 versus pinned 29.1.1; the FE capture's aggregate tests and production build passed, while strict dependency validation remains open on the Node version mismatch. This closes the source comparison only; consolidated release and HA qualification remain pending. No product source, changelog, build artifact, or live node changed in this review.
