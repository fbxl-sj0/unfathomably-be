# Streams patch review, 2026-10-19

## Source and scope

The official Codeberg API reports `dev` at
[`d7cf0472b7fef9052600d6f20ed8822c2dc51735`](https://codeberg.org/streams/streams/commit/d7cf0472b7fef9052600d6f20ed8822c2dc51735)
from 2026-08-23 and `release` at
[`02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e`](https://codeberg.org/streams/streams/commit/02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e)
from 2026-08-14. No Streams commit was dated 2026-10-12 through 2026-10-19.
This closes the older patch comparisons left open in the 2026-10-18
continuation; it is not a new seven-day source-head advance.

## Patch dispositions

- [`9f29a244418277eece8c87f813babb1648c39728`](https://codeberg.org/streams/streams/commit/9f29a244418277eece8c87f813babb1648c39728)
  avoids redirecting Stream AJAX loading/updating requests when a channel or
  access list is invalid. This is Streams' own route and client lifecycle; no
  corresponding ActivityPub receiver behavior was identified.
- [`2ad155be6b7f142df740d5665cbba25cdde9c798`](https://codeberg.org/streams/streams/commit/2ad155be6b7f142df740d5665cbba25cdde9c798)
  changes `text/bbcode` and `text/x-multicode` source handling, including cache
  behavior and preservation of authoring text. The same patch logs complete
  input and converted content at `LOGGER_DATA`; that logging is unsafe to copy
  because content can be private. Unfathomably renders incoming ActivityPub
  `content` as sanitized HTML and does not convert the Streams-specific
  `text/x-multicode` source through its BBCode parser. This may limit source
  round-tripping, but no loss of the rendered remote post was established.
- [`ea4959137e17921cdaac5840efe31a02bb4bf7dc`](https://codeberg.org/streams/streams/commit/ea4959137e17921cdaac5840efe31a02bb4bf7dc)
  normalizes Friendica's unclosed BBCode list and table markup before Streams'
  parser runs. The local BBCode parser requires balanced block tags, but the
  reviewed remote ActivityPub display path consumes HTML `content`, not raw
  BBCode `source`. Adding a second remote BBCode execution/rendering path would
  need its own safe format contract and fixtures, so no parser relaxation was
  added based only on this patch.
- [`d7cf0472b7fef9052600d6f20ed8822c2dc51735`](https://codeberg.org/streams/streams/commit/d7cf0472b7fef9052600d6f20ed8822c2dc51735)
  preserves array-valued verbs but reduces array-valued objects to the first
  entry. Selecting index zero can silently discard additional objects; it is
  not a safe general collection rule and was not copied.

## Result

The four patch diffs are reviewed. No production BE or FE change was justified.
The matrix-wide unique refreshed-head count is unchanged by this lane and
remains governed by the reconciliation ledger, not by summing review batches.
