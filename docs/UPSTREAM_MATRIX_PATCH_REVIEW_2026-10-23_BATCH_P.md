# Upstream matrix patch review: Batch P

This batch continues exact-head review from the current 54-ref receipt. It does
not close the full matrix audit or any of the separate historical ledgers.

## Implemented

- Pleroma head `256c493ec6935ccc9994d3c3b1126cba779bce12` merges PR #7969,
  which removes the orphaned `activities_id_seq`, `chats_id_seq`, and
  `users_id_seq`. Local migration history explicitly drops the ID defaults
  while moving those tables to Flake IDs. The corresponding BE cleanup is in
  `priv/repo/migrations/20261023030000_delete_legacy_id_sequences.exs`; it
  leaves IDs and defaults unchanged and tolerates absent sequences. The
  migration is not run or qualified in this batch.

## Reviewed with no additional port

- Friendica `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604` resolves an unknown
  remote target before showing the follow flow. The local remote-follow path
  already uses `User.get_or_fetch/1`, so this behavior is present.
- NodeBB `de3e7731ba8eb49d4d055f9e3b61553baec4f85f` updates `body-parser` to
  address a security advisory. Neither canonical BE nor FE manifests/lockfiles
  contain `body-parser`; no dependency port applies.
- WordPress ActivityPub
  `ff52d8db8dab4c2227b4b031ed0375f5e4073999` improves placeholder layout for
  reaction kinds without an action in its WordPress block. That component has
  no direct counterpart in our status action bar.
- ActivityPods, Castling.club, Mutual-aid, Postmarks, ZenPub, Mastodon,
  Misskey, BookWyrm, Manyfold, Loops, Mobilizon, PeerTube, and Mbin exact heads
  were screened in this slice. Their changes were image handling already
  covered locally, dependency/base-image or FFmpeg bumps, locale/lint updates,
  or platform-specific styling/schema work without a demonstrated local gap.
- Gancio, NeoDB, WriteFreely, and Friendica addons retain the Batch O
  dispositions. Iceshrimp JS and WAFRN patch details remain blocked by their
  source endpoints; Vervis' live head is confirmed but its patch endpoint
  remains inaccessible.

## Coverage and qualification

- Current head receipt: `UPSTREAM_MATRIX_HEADS_20261023T023415Z_RESUME.csv`;
  54 refs resolved. The Pleroma branch API independently confirmed the exact
  SHA in that receipt. The older search-index page was stale.
- No current-head or historical audit denominator is reduced by this note.
- `DeleteLegacyIdSequencesTest` covers present and absent sequences, rollback
  recreation, and unchanged ID defaults. Deployment and live PostgreSQL
  behavior remain unqualified. The earlier ConfigDB secret redaction also
  remains unqualified, including its existing response-test expectation.
- No FE changes or live service changes were made.
