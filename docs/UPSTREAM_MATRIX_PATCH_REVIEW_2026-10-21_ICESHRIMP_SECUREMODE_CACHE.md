# Iceshrimp secure-mode response-cache review

- Upstream: Iceshrimp commit
  [`feee759dc4e8b54c96917a82da654589f490c5cb`](https://iceshrimp.dev/iceshrimp/iceshrimp/commit/feee759dc4e8b54c96917a82da654589f490c5cb), present in the current `dev` history ending at `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`.
- Exact behavior: changed ActivityPub actor, object, and collection responses
  from conditional `secureMode/privateMode` cache headers to
  `private, max-age=0, must-revalidate`; the instance actor signing-key response
  remains explicitly public-cacheable.
- Local finding: authentication-specific cache headers existed for requests
  assigned a local user, and essential-mode actor redactions were private, but
  there was no shared response-cache rule at the ActivityPub service pipeline
  for every authorized-fetch mode.
- Disposition: actionable. Added a common ActivityPub response plug that marks
  responses `private, no-store` only while authorized fetch is enabled. This
  prevents shared reuse of responses to signed remote requests while retaining
  the existing cache policy when authorized fetch is disabled.
- Regression: added focused tests for all supported enabled modes and for
  preserving an existing public cache header in disabled mode.
- Qualification: tests were not run in this batch.

<!-- end of review -->
