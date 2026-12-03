# PieFed gallery feed review, 2026-10-24

## Upstream findings

- PieFed PR [#1925](https://codeberg.org/rimu/pyfedi/pulls/1925), merged 2026-10-16, changes RSS feed language handling and reverts a gallery-thumbnail condition. Its description says gallery posts have no `post.url`, so a thumbnail should not be emitted as though it were the post URL.
- Follow-up commit [`b457e6c`](https://codeberg.org/rimu/pyfedi/commit/b457e6c478ccf127dff463882e7ee61aac298177) restores primary-image metadata when the post URL actually is the image source. The patch concerns PieFed's RSS publisher, not its ActivityPub delivery.

## Unfathomably comparison

- Unfathomably feed items serialize ActivityPub attachment arrays directly rather than deriving media from a separate `post.url` field.
- RSS emits `media:content` for each attachment. Atom emits an enclosure for every attachment. The RSS template selects one attachment for the conventional RSS `enclosure` element while still emitting all media items through Media RSS.
- Therefore the PieFed empty-gallery / nullable-URL condition does not exist in this implementation, and the relevant media is not suppressed by that condition.

## Disposition

No source change is warranted for this commit. It is a PieFed RSS-publisher correction with no corresponding missing gallery guard in Unfathomably's feed templates. This review does not claim that every RSS reader presents multiple images identically; it closes only the specific upstream behavior reviewed here.

## Qualification state

- Source changes: none.
- Changelog changes: none; no behavior changed.
- Tests: existing feed view and templates inspected; not rerun in this review batch.
- Deployment: none.
