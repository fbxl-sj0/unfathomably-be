# Iceshrimp.JS matrix continuation, 2026-10-21

## Source identity

- Official repository: <https://iceshrimp.dev/iceshrimp/iceshrimp>
- Official API branch: `dev`
- Current head observed during this review: `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`.
- The older receipt recorded `1aac2e5b620e188ee86ed1d090a390f55b06c82c` as the current head. The Forgejo HTML commit route redirects to sign-in, but the public API exposes commit history and file contents; do not use the stale HTML page as a current-head receipt.

## Exact changes compared

- `544c6e46d9b72ba202e9b5ef7f5401bfb465edc8` caps decoded image work at 64 megapixels in addition to its per-axis limit. Unfathomably's `priv/media_image.py` already limits images to 40 megapixels and 16,384 pixels per axis before attempting thumbnail conversion. No port is indicated; the local budget is stricter.
- `3f8e0b781ba00b1b024cb0b8b70e9bc41526441d` suppresses notifications when either the recipient or sender has blocked the other. The local shared participant path previously filtered only recipient-side blocks, and only for `Create` activities. Canonical BE now applies the check to all ordinary notification activities, preserves `Flag` report notifications for authorized moderators, and also rejects when the sender explicitly blocked the recipient. A focused regression was added for a blocked-author mention.
- `89e666506e82bdff47d104794476dffd970e984f` corrects the Node preload-module path in the Iceshrimp backend package manifest. The local BE is an Elixir release and has no equivalent Node launch path.
- `f279120128f7d58f18de9b887e92db584512d6ce` adds a `tsup` configuration file for the Iceshrimp SDK after a reported build failure. The local FE does not build that SDK and has no matching package target.
- `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` and `1aac2e5b620e188ee86ed1d090a390f55b06c82c` are release metadata changes in the changelog and root package manifest; no federation behavior is exposed by their changed-file inventory.

## Remaining review scope

The official `dev` history window also contains security changes for admin-token permissions, sign-in enumeration, authentication rate limits, XML escaping, private-page rendering, and authenticator verification. Their exact patches and local counterparts remain to be reviewed. This receipt closes only the two exact behavior comparisons above and the intervening build/release-file triage; it does not close the entire Iceshrimp lane or the wider matrix queues.

The 2026-10-21 work snapshots remain separate: the 52 behavior lanes, current-head SHA receipt reconciliation, the 1,412-row historical commit window, the 206-entry Native API/UI snapshot, and the older Mastodon windows are overlapping scopes, not additive defect counts.
