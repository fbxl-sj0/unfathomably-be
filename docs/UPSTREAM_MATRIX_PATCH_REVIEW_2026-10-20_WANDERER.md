# Wanderer matrix patch review - 2026-10-20

## Source window

Reviewed the current `open-wanderer/wanderer` development changes available
through October 18, including:

- `0f29311ce049`: preserve ActivityPub attachment arrays on send and accept
  either a singleton object or an array on receive.
- `6a5c578ca344`: reject plugin sync batches larger than the advertised
  `maxItems` limit and bound provider-category lookups.
- `319a6d415122`: log inbox processing and notification-delivery failures with
  useful actor/type context while retaining successful inbox acknowledgements.
- `4414f7948c67`: preserve GPX route segment boundaries.

The v0.19.3 release also fixes authorization checks for private trail/comment
ActivityPub reads and stored XSS in waypoint rendering. The official project
history is available at <https://github.com/open-wanderer/wanderer> and its
release notes at <https://github.com/open-wanderer/wanderer/releases>.

## Local comparison and disposition

Unfathomably already accepts the singleton attachment representation. The
shared Article/Note/Page validator casts `attachment` as an embedded collection,
and `ArticleNotePageValidatorTest` explicitly proves that a bare attachment
object becomes a one-item list. The validator also drops malformed attachment
entries and applies the existing bounded media-URL validation. Added a focused
regression assertion that JSON encoding the validated object keeps that single
attachment in an array. No behavior or URL-safety rules were relaxed.

The outgoing model stores attachments as an embedded collection, so its
in-memory shape is already a list. This review does not claim a full federation
round-trip against Wanderer; it adds the serialization invariant test but does
not run it in this batch.

The plugin batch limit and provider-category lookup are specific to Wanderer's
plugin sync contract; no matching local plugin-sync endpoint was established,
so no analogous limit was added blindly. GPX route-segment preservation has no
matching native route model in the current Unfathomably worlds workflow. The
private-record authorization and waypoint-XSS fixes were already reviewed in
the earlier Wanderer lane; this commit window did not justify duplicating
those changes in unrelated ActivityPub object paths.

## Remaining qualification

- Focused `ArticleNotePageValidatorTest` qualification remains pending.
- No BE runtime behavior changed and no deployment was made.
- The full matrix audit remains in progress.
