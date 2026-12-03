# Mastodon seven-day patch review

Review window: 2026-10-16 18:36:04 UTC through 2026-10-23 18:36:04 UTC
Repository: `mastodon/mastodon`, branch `main`
Commits in window: 96
Disposition: all 96 screened by subject; nine behavior/security candidates
received patch-level review. No new runtime patch was justified by this lane.

## Patch-level dispositions

- [`b994c2e6e64a569fdbbcb1b32fe4c51a39275eb3`](https://github.com/mastodon/mastodon/commit/b994c2e6e64a569fdbbcb1b32fe4c51a39275eb3), UTS #58 URL and mention parsing: already represented in the FE by `@agulbra/uts58`, including Unicode domain and mention handling. Existing URL counter coverage uses the same extraction semantics. No duplicate port.
- [`4c724894e4e3ca89d0ab0eb54edc97b95297654e`](https://github.com/mastodon/mastodon/commit/4c724894e4e3ca89d0ab0eb54edc97b95297654e), ML-DSA-44 HTTP Message Signatures: defer. This adds a new post-quantum signature algorithm and the upstream test context was skipped pending newer Ubuntu runners. Do not select or emit it until OTP/OpenSSL support and interoperability vectors are qualified.
- [`8d79a28e564195a145b342686943185db9db0c1e`](https://github.com/mastodon/mastodon/commit/8d79a28e564195a145b342686943185db9db0c1e), partial attachment metadata: already handled by optional metadata reads and finite media-gallery fallbacks, with malformed metadata boundary coverage.
- [`043b0cca5689467626c07d3da2b2a5866d862f21`](https://github.com/mastodon/mastodon/commit/043b0cca5689467626c07d3da2b2a5866d862f21), preserve Shift-click boost behavior in a menu: no matching Mastodon reblog-menu interaction in the Soapbox FE; no behavior to transplant.
- [`9d7ab532917765467208d3dd9768fe2c70c9f4ea`](https://github.com/mastodon/mastodon/commit/9d7ab532917765467208d3dd9768fe2c70c9f4ea), optimize hashtag timeline cursor filtering: the patch filters Mastodon’s `statuses_tags` relation before merging scopes. That ActiveRecord/query shape does not map to Pleroma’s ActivityPub query path; integer keyset pagination is already handled locally. No schema-specific rewrite.
- [`a9a92ba433b220de5baabb03f2e90ff210f55500`](https://github.com/mastodon/mastodon/commit/a9a92ba433b220de5baabb03f2e90ff210f55500) and [`7bf5136e4e21a1f92ed65ec8c0853d0dbafdda2d`](https://github.com/mastodon/mastodon/commit/7bf5136e4e21a1f92ed65ec8c0853d0dbafdda2d), persisted ServerCheck runners and admin health page: useful as a product pattern, but not a direct patch. Unfathomably already has node-local DB-pool and job-queue health reporting, search-backend health checks, HA authority monitoring, rate-limited admin DMs, and janitors. The Mastodon implementation adds a separate persisted status/dashboard subsystem and a storage-specific upload-listing probe; duplicating it without a demonstrated local exposure or operator workflow would add state and alarm surface rather than repair a proven gap. Revisit the media-listing invariant if an actual storage endpoint/config is identified.
- [`8b6f338d5e3df03d05e5ad1797ca8fb553747b85`](https://github.com/mastodon/mastodon/commit/8b6f338d5e3df03d05e5ad1797ca8fb553747b85), remove the legacy account `private_key` column: no direct migration. Pleroma keeps key material in its separately migrated, redacted `users.keys` column and exposes public material separately; the reviewed Mastodon change removes a redundant Rails account column while adopting a keypair-table model. Do not conflate the storage models or remove local signing material.
- [`ee95264639c27a2476edbcb05ee3acee3ffab26f`](https://github.com/mastodon/mastodon/commit/ee95264639c27a2476edbcb05ee3acee3ffab26f), display status results in search: already covered in the FE by the non-empty status-results rendering branch and `search-results.test.tsx` regression case.

## Outcome and limits

- No source, dependency, changelog, database, or deployment changes were made for this lane.
- No tests or builds were run during this review.
- The 96-commit subject screen is not a claim that all 96 patches were individually reviewed; the nine candidates above received targeted patch-level disposition.
- The global current-head matrix remains 47/53. This seven-day window is a separate peer-commit audit and does not advance the exact-head ledger.

## ML-DSA-44 follow-up

A focused recheck of Mastodon commit `4c724894e4e3ca89d0ab0eb54edc97b95297654e` found that current canonical BE source already implements the relevant inbound RFC 9421 profile, so no duplicate code change is appropriate. `Pleroma.HTTP.MessageSignatures` binds the exact `ml-dsa-44` algorithm label to 1,312-byte public keys and 2,420-byte signatures and delegates verification to OTP `:crypto.verify(:mldsa44, ...)`. `Pleroma.Keys` decodes the C2SP multicodec `0x9024` from base64url/base58btc multibase and bounds the encoded material. Focused tests cover valid generated signatures, assertion-key authorization, wrong algorithm labels, and truncated key/signature sizes when the runtime exposes ML-DSA support.

Qualification limit: `mix test test/pleroma/http/message_signatures_test.exs` did not reach ExUnit. Windows `make` failed while `erlang.mk` attempted `uname -s` and `uname -o`; this environment has no `uname.exe`. This is a test-environment failure, not evidence of a source defect. The Mastodon-specific PEM/vector path was not independently exercised here, and runtime/OpenSSL capability was not established. The upstream commit's own integration context is skipped pending newer Ubuntu runners. Disposition: existing implementation found; no patch/deployment; qualification remains open pending a supported OTP/OpenSSL test runner and cross-implementation vector.
