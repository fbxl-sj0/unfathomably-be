# Mastodon malformed WebFinger subject review

- Upstream: Mastodon commit `be62bb07b306b17b2cd7298f5008d9886e337cfb`,
  "Fix error handling for malformed webfinger subjects."
- Local gap: `ActivityPub.make_user_from_nickname/1` accepted a non-nil actor
  URL and any subject beginning with `acct:`, then passed the remainder as the
  fetched actor's nickname without requiring a nonblank username and domain.
- Disposition: implemented a nonempty actor-URL check and require exactly one
  `@` with nonblank account and domain components before actor hydration.
- Regression coverage: added
  `test/pleroma/web/web_finger_malformed_subject_test.exs` to assert malformed
  discovery does not proceed to actor hydration.
- Qualification: test added but not run in this Windows environment. The
  previous focused BE run could not compile the `majic` dependency because the
  available C toolchain lacks POSIX `arpa/inet.h`.
- Count handling: this exact SHA now has a patch disposition, but the Mastodon
  2025 corpus membership join is still pending, so the aggregate open count is
  unchanged until that join is reconciled.
