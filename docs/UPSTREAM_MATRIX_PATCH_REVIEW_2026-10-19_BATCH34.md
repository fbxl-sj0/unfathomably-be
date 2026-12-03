# Upstream matrix patch review: batch 34

Date: 2026-10-19

This batch follows current upstream heads for Wanderer, BookWyrm, Mobilizon,
and NeoDB, and records where the evidence supports a port, where the local
equivalent already exists, and what remains open.

## Wanderer attachment wire format

Current head:
[`298d3369354862d96bd1f769880a047ca90e2b2e`](https://github.com/open-wanderer/wanderer/commit/298d3369354862d96bd1f769880a047ca90e2b2e),
2026-10-17. The federation change
[`0f29311ce049079284965f72432aaf3b25ff08b7`](https://github.com/open-wanderer/wanderer/commit/0f29311ce049079284965f72432aaf3b25ff08b7)
forces single outgoing attachments to remain JSON arrays and accepts either a
bare attachment object or an array when importing trails, lists, and summit
logs.

The local Note validator has a regression case for a single attachment object,
and route-preview URL extraction wraps map and list shapes. However, the
outbound ActivityPub attachment wire shape was not proved in this batch. Keep
that check open; do not infer serialization behavior from the input tests.

## BookWyrm

Current head:
[`67adbe9d5a98f271975753a6f38fdc6624cda7bb`](https://github.com/bookwyrm-social/bookwyrm/commit/67adbe9d5a98f271975753a6f38fdc6624cda7bb),
2026-10-18. The reviewed changes add `last_edited_by` provenance to book/series
editing and move expensive duplicate-object checks to a dedicated Celery
`dedupe` queue with queue-depth visibility. Edit provenance does not map to
Unfathomably's user-owned book progress, and a queue split should be based on
observed contention in our Oban queues rather than copied from Celery without
evidence. Neither change was ported.

## Mobilizon

The current Framagit head observed was
[`f2590486f6ee056f01fa05412a16f9a08c65357e`](https://framagit.org/kaihuri/mobilizon/-/commit/f2590486f6ee056f01fa05412a16f9a08c65357e),
2026-09-30. Relevant recent changes were:

- [`b00757c22341e829270de39673cc4df52e7b1c20`](https://framagit.org/kaihuri/mobilizon/-/commit/b00757c22341e829270de39673cc4df52e7b1c20)
  increases remote-media timeouts and adds five retries with a three-second
  delay. This increases the resource lifetime for media downloads; it is not a
  safe general federation retry policy and was not copied.
- [`1bf5107a027066fddb4117c60fd5850c643ae2fb`](https://framagit.org/kaihuri/mobilizon/-/commit/1bf5107a027066fddb4117c60fd5850c643ae2fb)
  pins `tz_world` and changes a Mastodon fixture's missing icon/header URLs to
  null. The inspected diff contains no production code change despite its
  timeout-related subject, so it does not establish an implementation to port.
- [`ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4`](https://framagit.org/kaihuri/mobilizon/-/commit/ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4)
  stops a migration from removing Mobilizon-specific `todos_url` data because
  its removal breaks federation. This is specific to that actor extension and
  does not justify adding the field to Unfathomably.

## NeoDB / Takahē

Current head observed:
[`5a6fd10bd628707299cfefbab74d55f4c6faaadd`](https://github.com/neodb-social/neodb/commit/5a6fd10bd628707299cfefbab74d55f4c6faaadd),
2026-10-16. The concrete signed-refresh fix is
[`a945c3fa09b6a69e20daceb345d2de36700987b0`](https://github.com/neodb-social/neodb/commit/a945c3fa09b6a69e20daceb345d2de36700987b0): account-migration alias refresh now uses a signed GET and has a test verifying the signature and preserving aliases after a 401.

Unfathomably already has configurable signed object fetches and tests for
signed query strings and non-default ports. Its refresh worker still treats
401 as terminal. The inspected evidence did not prove whether the actor refresh
call enables signed fetches, so changing the worker's retry or authentication
policy now would be speculative. Keep the call-path audit open; if changed,
prefer signing the actor refresh request itself over retrying every 401 or
403.

## Scope

No runtime source or product changelog changes were justified by this batch.
The Wanderer outbound attachment wire-shape check and NeoDB signed actor-refresh
call path remain open. No tests, builds, or deployment were performed.
