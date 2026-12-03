# Live matrix head review batch 2

This receipt records patch-level screens of current upstream heads and nearby
behavior commits. It does not claim the full 52-project matrix is complete.
The current-head snapshots from earlier batches conflict, so these eight
project observations must not be added to an older total until their exact refs
are reconciled.

## GoToSocial

- Current `main` head: `311cecaeb6e302509c847d20e21185a7ec41d28d`.
- The upstream patch checks host consistency while dereferencing status and
  account identifiers, URLs, authorship fields, and the final response.
- A blanket copy would break Unfathomably's tested canonical-host migration
  path, which only accepts a host change after a verified redirect. The review
  also found that the existing origin comparator lowercased raw DNS text but
  did not equate Unicode IDNs with their punycode form. A narrow IDNA
  normalization was added to the existing scheme/effective-port origin check.
  IPv4 and IPv6 literals are normalized separately. Regression cases cover
  equivalent Unicode/punycode hosts and malformed A-label rejection.
- The BE formatter check returned success. The focused ExUnit test was not run:
  the Windows dependency build is blocked by `majic` requiring POSIX
  `arpa/inet.h`, and the existing Linux QA container was previously observed
  with nearly full swap. No production build or deployment was attempted.
- Detailed disposition is also recorded in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_GOTOSOCIAL_SAME_HOST.md`.

## NeoDB

- Current `main` head: `7c834971285b2cd243ae68ef6ccda018e267289b`.
- The patch adds `self` versus `following` recommendation sources and a
  paginated, newest-first dismissed-items view. These depend on NeoDB's own
  recommendation and dismissal model, which Unfathomably does not implement;
  no endpoint was copied.
- The same patch corrects page-count arithmetic when the requested page size
  differs from the default. The closest Unfathomably API views only echo the
  actual page size and do not compute page counts, so that defect has no local
  counterpart.

## Bonfire

- Current `main` head: `83910578d155566bd6f57689cbe4c0bd0b29ae9b`.
- The commit only adds source URL comments to localization catalog entries.
  It contains no runtime or federation behavior to port.

## WordPress ActivityPub

- Current `trunk` head: `2a33276649075281711ba992a3d1990952fa0555`.
- The change enables theme link colors for the WordPress Reactions block and
  underlines its count-style links on hover. This is Gutenberg block styling,
  not a federation behavior change; no backend port was selected.

## Gancio

- Current `main` head: `f7526eadb3545d4f7e3ff58e9c7b5d2f7efc1a8f`.
- The head changes contact documentation and adds a beta signature pointer.
  No product behavior changes.
- The latest nearby implementation commit reviewed was
  `39df056da13810450ef2a212ae7444ccf452dccf`; it corrects a Sequelize inverse
  association and foreign-key declaration. Ecto has no equivalent association
  metadata to copy, and no analogous defect was identified.

## Mobilizon

- Current `main` head: `f2590486f6ee056f01fa05412a16f9a08c65357e`; this is a
  release-candidate version update.
- Nearby commit `1bf5107a027066fddb4117c60fd5850c643ae2fb` pins a dependency,
  updates dependency locks, and changes a fixture to exercise missing actor
  media. Its diff contains no runtime source change to port.

## snac2

- Current `master` head: `b987757ecfdba0346a4f3b80c6f19175ead8d916`.
- The commit removes a special-case parser for `video/mp4` attachments after
  the previous PeerTube workaround made behavior worse. Unfathomably's native
  PeerTube video serializer is a separate outbound path that requires explicit
  media metadata; the reverted snac2 heuristic was not copied.

## Flohmarkt

- Current `master` head: `87ac2c47de3eb2152b48bad1cb87e8b259c3d446`.
- The template now always renders its tag-cloud container so Flohmarkt's
  client-side item update can find the target even when the item starts with
  no tags. No matching server-rendered tag-edit workflow was identified in
  this pass.

## Refs still open

- Funkwhale's official commit API returned 502 and its commits page was
  inaccessible during this pass; it remains unreviewed.
- Manyfold's latest merge head is
  `16887d2bc5c0a6eabe43aeaa17cc7a879f54b197`, but the commit-details API
  returned 422. It remains unreviewed rather than being inferred from its
  Dependabot merge title.
- Pleroma and Wanderer current refs were not resolved from the attempted API
  endpoints. Those lanes remain open; endpoint errors are not treated as
  evidence that their commits contain no applicable changes.

## Qualification and synchronization

- One backend source fix was applied for GoToSocial's IDNA lesson. The focused
  runtime test remains unqualified because of the runner constraints above.
- No FE behavior changed, so the FE tree and FE changelog were not modified.
- This receipt is a partial batch only; no matrix-wide completion or
  deployment claim is made.
