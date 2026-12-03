# Upstream matrix current-head review: Batch BM

Date: 2026-10-23

## Scope and accounting

This batch reviewed ten saved repository-head patches from the 54-reference snapshot.
The patch-review count moves from 13 to 23 of 54 saved references; 31 remain
unreviewed. Patch review is separate from source-head corroboration. The saved
snapshot contains a Friendica-addons candidate SHA, but its branch-tip identity
is still uncorroborated. The 1,412-row historical ledger is a separate task and
was not changed in this batch.

## Exact saved-head dispositions

- Ibis `4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5`: moves project and Markdown
  help links into repository documentation. Documentation-only; no product
  behavior to port.
- Mbin `9597a5d3685e0e79e538a61fb0b69816da9c852a`: introduces reusable
  layout utility classes and applies spacing/layout changes to Twig list,
  message, moderation-log, and notification rows. This is coupled to Mbin's
  Sass/Twig presentation layer; Unfathomably FE already has its own React and
  utility-class system. No direct port identified.
- Misskey `fbd637afce6321294c3fcc289adad622c0722780`: security dependency
  update from `sanitize-html` 2.18.0 to 2.18.1 in backend and frontend, with a
  pnpm override. Neither canonical BE nor FE declares or locks `sanitize-html`;
  the FE sanitizer is different. No dependency change is appropriate.
- PeerTube `1e499b13d1ef16d1be2b2707b3e09f750764c43f`: translation refresh
  across locale files. No runtime change to port.
- Mobilizon `f2590486f6ee056f01fa05412a16f9a08c65357e`: release preparation
  updates version strings and snapshots from 5.2.4 to 5.2.5-RC1. No behavior
  change to port.
- Mutual-aid Shape Trees `4071d5de07a7919fe61b39eea823df98f9793ee7`:
  compresses large uploaded images. The FE already runs its shared image
  resizer against the server-advertised media size limit before upload, then
  rejects files that remain over limit. No second compressor is needed.
- NeoDB `3cee2101a0cbef4c9b66920cf39df91519db3c87`: avoids inconsistent
  stored dimensions when Pillow's in-place EXIF transpose rotates pixels but
  then fails rewriting metadata. Our BE does not rewrite the source image in
  place: it reads orientation and dimensions from the original, and generates
  an isolated optional blurhash thumbnail with `-auto-orient`. The failure
  path retains the dimensions derived from the original. No equivalent
  mutation/failure path was found.
- NodeBB `de3e7731ba8eb49d4d055f9e3b61553baec4f85f`: updates `body-parser`
  from 2.3.0 to 2.4.0 for security. `body-parser` is absent from the BE and FE
  manifests and lockfiles; no package change is appropriate.
- Official Nostr NIPs `d47a2ec8aacb9d01ac00e6294ae77582f483ff68`: heading
  style changes in NIP-A3 only. No protocol change.
- Gancio `77d593e1cd63bf3b8c6dfd3e1cad325baab2eb6f`: generated changelog
  update only. No source behavior in this saved head.

## Follow-up candidate outside the saved-head numerator

Gancio subcommit `537baeb29da48d1d30129f8528be79c00177afb2` hides edit,
delete, cancel, and author-assignment controls on externally sourced events,
and uses the source event URL as the canonical page URL. This subcommit is not
one of the 54 saved head SHAs. Unfathomably FE has no `original_url` equivalent
in its event UI search; event actions are actor-scoped, but the complete
remote-event ownership path has not been requalified in this batch. Keep this
as a targeted follow-up rather than claim a port or a defect.

## Source-access blockers

- Iceshrimp JS `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`: the saved SHA is
  known, but anonymous patch and API requests redirect to the forge sign-in
  page. The patch is not reviewed and is not included in 23/54.
- Vervis `08ce4d8018a88d85618cde70a524dc5a2b3bb567`: the official API returned
  404 and the commit page was unavailable through the web reader. The patch is
  not reviewed and is not included in 23/54.
- Friendica addons still has no corroborated exact branch-tip SHA. The candidate
  hash in the saved snapshot is not treated as verified current-head evidence.

## Outcome

No BE or FE source changes were justified in this batch. No changelog, tests,
build, deployment, or live-system operation was required or performed. The
legacy ledger remains a distinct task and is unchanged.