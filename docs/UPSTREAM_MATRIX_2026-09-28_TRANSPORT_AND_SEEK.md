# Recent WordPress ActivityPub and Fedify review

This note records a focused review of recent commits in two matrix projects. It
does not close the broader matrix audit.

## WordPress ActivityPub

- [f77484487b](https://github.com/Automattic/wordpress-activitypub/commit/f77484487b)
  retains the original DNS, TLS, or timeout error when an HTTP request has no
  response status. Unfathomably already returns the adapter's error tuple;
  `test/pleroma/http_test.exs` now protects the DNS-error case from accidental
  replacement by an uninformative generic error.
- [286cd4855f](https://github.com/Automattic/wordpress-activitypub/commit/286cd4855f)
  adds item seeking to ActivityPub collections. This remains an open candidate
  for Unfathomably. A useful implementation must seek under the same filtering,
  ordering, and visibility rules as normal collection pages, without revealing
  membership in hidden follower or following collections.
- [03ea777efe](https://github.com/Automattic/wordpress-activitypub/commit/03ea777efe)
  makes remote-target replies retain their `inReplyTo` target through WordPress
  storage and federation. Unfathomably has its own remote-reply path; this commit
  is a test-design reference, not a direct backport.

## Fedify

- [21fca6b11f](https://github.com/fedify-dev/fedify/commit/21fca6b11f)
  includes the ActivityStreams profile in JSON-LD Accept headers. The shared
  `Pleroma.Constants.activity_json_accept_header/0` already includes that
  profile and is used by remote object fetching, so no behavior change is needed.
- Fedify's portable-object and gateway commits require a separate trust and
  identity design review before adoption. A gateway URL must not be mistaken
  for an authenticated actor or object identity.

<!-- end of UPSTREAM_MATRIX_2026-09-28_TRANSPORT_AND_SEEK.md -->
