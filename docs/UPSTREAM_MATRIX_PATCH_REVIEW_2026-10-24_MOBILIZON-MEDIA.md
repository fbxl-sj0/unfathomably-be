# Mobilizon media timeout and media-less actor review

- Commits: `1bf5107a027066fddb4117c60fd5850c643ae2fb` and
  `b00757c22341e829270de39673cc4df52e7b1c20`
- Review scope: optional actor icon/header URLs and remote-media retry budgets.
- Historical ledger rows: 555 and 556.

## Media-less actor behavior

ActivityPub actor parsing passes `icon` and `image` through the existing image
normalizer. Missing, null, and unsupported shapes resolve to `nil`; the user
fetch path does not eagerly download profile images. Added a focused regression
to `test/pleroma/web/activity_pub/activity_pub_test.exs` that imports an actor
with null image fields and only permits the actor-document request. Any
unexpected media request fails the mock.

## Timeout and retry policy

Mobilizon's patch raises media receive and request timeouts and retries failed
downloads repeatedly. That policy is not copied: it increases total worker
occupancy and duplicate remote transfer cost, while this project already uses
short per-operation media budgets and deterministic negative-cache handling.
No incident evidence in this review justifies a global retry increase. Any
future retry change should be isolated to a reproducible transient media
failure and bounded by a single total job budget.

The local media path is structurally different: original media is streamed on
demand through `Pleroma.ReverseProxy`, rather than downloaded by a background
ingestion job. The proxy caps cumulative body-read time at 30 seconds by default,
uses a 60-second failed-request cache, and serializes requests for a throttled
origin. Added a slow-stream regression to `test/pleroma/reverse_proxy_test.exs`
to ensure the configured read budget prevents another upstream chunk request.
This closes the retry-policy comparison without importing Mobilizon's longer
retry loop.

The `tz_world` downgrade in the other Mobilizon commit is also not copied; it is
not a substitute for qualifying the local timezone data source.

## Qualification

The focused BE test could not be executed in this Windows environment. The
native `majic` dependency requires POSIX `arpa/inet.h`, which is unavailable to
the installed Windows compiler. No runtime implementation or production node
was changed. The frozen CSV remains unchanged, and the corresponding rows stay
open until the focused test and timezone/media-budget evidence are qualified in
a supported Linux environment.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_MOBILIZON-MEDIA.md -->
