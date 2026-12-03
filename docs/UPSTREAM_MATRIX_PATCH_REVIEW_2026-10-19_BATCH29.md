# Upstream Matrix Patch Review: Batch 29

Date: 2026-10-19
Review window: upstream commits observed from 2026-10-12 through 2026-10-19
Scope: snac2 and WordPress ActivityPub

## snac2

Observed `master` head: `0c4f33b24c41` (2026-10-17).

- `8ff34e4fd24d` allows quoting one's own post only after fetching the referenced object and confirming its `attributedTo` actor matches the local actor. This is a snac-specific UI/workflow improvement; no local restriction was established.
- `f4d4718b3533` changes a Mastodon API vote parser from `atoi()` to snac's typed numeric accessor. The issue is specific to snac's C/JSON representation and has no Elixir analogue.
- `eada63b66f00` purges old token JSON files only when the stored user ID is missing or empty. Unfathomably stores tokens in PostgreSQL and has an existing per-token expiry worker. Its OAuth `user_id` association is nullable, so deleting all old rows with no user would be unsafe without proving those rows are invalid. No such database evidence was gathered in this commit audit.
- `8c0e4bc69c04` makes the cached RSS file inaccessible from outside; this is a file-serving boundary specific to snac's cache layout, not a portable code change here.
- `49c0e102337b` fixes C `fseek()` argument order; not portable.
- `461eb10b9bc0` fixes deletion of a notification-email setting by deleting the JSON config key. No equivalent local settings defect was established.

Primary code references: [self-quote](https://codeberg.org/grunfink/snac2/commit/8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e), [vote parser](https://codeberg.org/grunfink/snac2/commit/f4d4718b3533ef28b7570d1299f3eb4dd55a9df3), [incomplete token cleanup](https://codeberg.org/grunfink/snac2/commit/eada63b66f00a376424c2ff55918e028d5c870ec).

## WordPress ActivityPub

Observed `trunk` head: `aa65a64a683a4b97899fdf110d9d92d7ab16f099` (2026-10-19).

- `aa65a64a683a` handles attachment/image fields represented as a scalar, object, or list; rejects unusable/non-HTTP(S) URLs; distinguishes image/audio/video/document; and bounds candidate inspection. The canonical BE normalizer already accepts a singleton object and filters invalid URLs/types, but previously traversed an unbounded list. This batch adds a 100-candidate normalization cap in `lib/pleroma/web/activity_pub/transmogrifier.ex`, a focused regression test in `test/pleroma/web/activity_pub/transmogrifier/attachment_limit_test.exs`, and an Unreleased changelog entry.
- `b9ba47b1b029` restricts FeatureRequest approval to the requester's own collection. The local `Pleroma.FeatureAuthorization` path already checks the fetched collection's canonical ID and requires exactly one `attributedTo` actor equal to the requester. Existing tests cover another owner, mismatched collection aliases, multiple owners, and unavailable fetches.
- `cbe134209a48` restricts quote-request approval to the requesting post's owner. The local QuoteRequest validator checks the canonical fetched instrument ID and author attribution; existing tests cover mismatched IDs, wrong attribution, co-authorship, and mismatched consent responses. No additional authorization patch was justified.
- `1092ffbf5538` adds Unicode WebFinger handles and IDNA canonicalization. The local WebFinger code already accepts Unicode nickname letters/marks, decodes percent-encoded nicknames, and converts domains to ASCII IDNA form. No additional change was justified.
- `dc3aa666763d` fixes WordPress `Read more` and Details-block summary behavior, which depends on Gutenberg rendering and has no direct local equivalent established here.
- `3e0c07e5a096` renders federated objects as logged-out WordPress visitors to avoid plugin-dependent private views. No comparable per-user plugin-rendering context was established in the local BE.

Primary patches: [bounded remote attachments](https://github.com/Automattic/wordpress-activitypub/commit/aa65a64a683a4b97899fdf110d9d92d7ab16f099), [FeatureRequest ownership](https://github.com/Automattic/wordpress-activitypub/commit/b9ba47b1b029), [QuoteRequest ownership](https://github.com/Automattic/wordpress-activitypub/commit/cbe134209a48), [Unicode WebFinger](https://github.com/Automattic/wordpress-activitypub/commit/1092ffbf5538).

## Qualification and disposition

- Two additional matrix projects received dispositions in this batch.
- One production BE hardening change was made: remote attachment normalization stops after the first 100 candidates.
- The focused ExUnit test did not run. The initial Windows attempt lacked `uname`; after using an existing Git-for-Windows utility and a temporary drive mapping to avoid the checkout path's spaces, compilation stopped in the existing `majic` dependency because `arpa/inet.h` is unavailable. The test is unqualified, not passed.
- No FE change or server deployment was made. Do not deploy the attachment cap until it is qualified in a supported Linux build environment.
- The overall 52-project audit count remains unreconciled. Do not infer completion from batch numbers.
- No dump, guardian, migration, or supervisor state was changed.
