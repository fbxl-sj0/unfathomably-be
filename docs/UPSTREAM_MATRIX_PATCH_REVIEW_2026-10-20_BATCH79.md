# Upstream matrix patch review, 2026-10-20, batch 79

This pass records patch-level dispositions for the current NodeBB and
WordPress ActivityPub candidates. It follows the separate Misskey streaming
change documented in batch 78.

## Implemented progress

- Batch 78 transferred Misskey's slow-client resource-safety lesson into the
  Mastodon-compatible WebSocket handler: the handler mailbox is bounded and a
  persistently lagging socket is closed so its subscriptions can be released.
  This bounds the server process mailbox, not the Cowboy transport byte buffer.

## Reviewed patches

- NodeBB `740511cf0d30547e8aa4969721442e127ff91ab7`: single-object ActivityPub
  `tag` values must still expose custom Emoji metadata. Unfathomably already
  handles a single Emoji map in `Transmogrifier.fix_emoji/1`, and the
  `note_handling_test.exs` suite already covers that input and malformed
  variants. No duplicate source change is needed.
- WordPress ActivityPub `64be4face5610b4535f4eb38fe0536779af85182`: excludes
  replies to remote posts from WordPress's own comments feed and recent-comment
  widgets. This is site-comment presentation behavior, not ActivityPub
  delivery or a matching local feed behavior; no equivalent port was identified.
- WordPress ActivityPub `aa65a64a683a4b97899fdf110d9d92d7ab16f099`: rejects
  unusable remote attachments and bounds candidate inspection. Unfathomably's
  incoming attachment normalizer already caps candidates at 100, accepts the
  supported single/list URL shapes, validates absolute HTTP(S) URLs, and drops
  malformed entries before client rendering. The differing cap is deliberate
  to preserve specialized objects with larger attachment sets; no defect was
  established by this patch.
- WordPress ActivityPub `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1`: applies
  WordPress block-excerpt and `<!--more-->` behavior to generated federated
  summaries. That behavior depends on WordPress's block/excerpt model; no
  matching summary-generation defect was established in the reviewed
  Unfathomably path.

## Remaining work, with non-additive counts

These counts describe separate queues and must not be summed as though they
were unique commits:

- Matrix scope: 52 behavior lanes, consisting of 51 source-backed lanes and
  one behavior-only lane.
- Current-head mapping: 50 concrete mappings and one unresolved
  microblog.pub/SourceHut mapping. Mapping is not patch review.
- Historical corpus: 1,412 rows across 33 project streams. The unique open SHA
  count is not yet calculated, so this is not a claim that 1,412 distinct
  commits remain.
- Mastodon, Oct 13-20 snapshot: 103 rows; 7 fully reviewed, 1 partial, 95
  untouched. New current-head work has not been joined to this snapshot by SHA.
- Mastodon 2025: 119 rows; 6 patch-reviewed, 113 open.
- PeerTube seven-day slice: 19 substantive dispositions; 13 translation-only
  rows screened separately.
- Hubzilla seven-day slice: 8 of 9 code/config diffs reviewed; one URL-encoding
  diff remains inaccessible.
- The historical API/UI inventory of 206 items is stale and unvalidated; it is
  not counted as 206 confirmed defects.

## Next audit action

Build the SHA-deduplicated open-commit manifest from the 33 streams, preserve
the per-platform source mapping, and then continue the ordered easiest-to-
hardest patch review. Until deduplication is complete, report the 1,412-row
corpus size and the known reviewed slices separately rather than inventing a
single remaining-commit total.

No build, test, lint, deployment, or runtime verification was performed in
this review pass.
