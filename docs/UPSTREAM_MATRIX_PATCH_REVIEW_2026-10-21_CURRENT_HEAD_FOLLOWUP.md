# Upstream matrix current-head follow-up: 2026-10-21

This receipt records exact-head dispositions from the continuing matrix pass.
It is not a claim that every matrix project has been patch-reviewed.

## Reviewed heads

- Hollo, `fedify-dev/hollo`, head `e1523e6f9971b35dbff27017fb4d8a2bfc9b1081`: the static-file and HTTP-server update exposed a local media symlink-boundary gap. The BE guard, regression test, and changelog entry are recorded in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_HOLLO_STATIC_MEDIA.md`.
- Mutual-aid Shape Trees, `reconnexion/mutual-aid.app`, head `4071d5de07a7919fe61b39eea823df98f9793ee7`: client-side listing-photo compression is already covered by the FE `resize-image` helper used by media, group-avatar, and profile-image flows, with upload-size tests. No duplicate compression layer was added.
- WAFRN, `wafrn/wafrn`, head `eb538e20402244b9335f6548369cb658d8beb9da`: the merged PR contains a large commit series. Its latest code patch, `d6a64fc0a7aecbf08aba01e45d6c1fbabc9fa013`, orders poll-question associations by their stored index. Unfathomably stores ActivityPub poll choices as ordered `oneOf`/`anyOf` embedded arrays and renders those arrays directly, so this database-association fix has no local equivalent to port. The WAFRN custom retry patch `369f62f6386ee64cc9bd713ce00a51acb98ec3bc` was screened; current BE retries are worker-specific and bounded by attempt counts, so no global retry policy was copied without evidence of synchronized retry bursts.
- Ibis, `Nutomic/ibis`, head `4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5`: documentation links were moved into the repository; no federation behavior change.
- ZenPub, `dyne/zenpub`, head `52b22b120cdb8e60ad27c3f29188bbf144edd6f2`: the head is dated 2020 and only changes the Docker base from Elixir 1.10.4 to 1.11; no current transferable behavior.
- FediGroups, `MightyPork/group-actor`, matrix snapshot head `131a59b3b365bc037d7a6eeadc0d3fb6ba542ee0`: the official Git host returned an Anubis proof-of-work page for both API and patch requests. The current patch was not available for review; the HTML challenge was not treated as source.

## Scope and qualification

The canonical head snapshot contains 53 rows across 52 unique projects because
Streams tracks both `release` and `dev`. The separate historical window CSV
contains 1,412 commit rows. No canonical CSV ledger with 206 entries was
identified; that count must not be presented as current-head coverage.

The Hollo-derived source change is in canonical BE but is not yet test-qualified
or deployed. Windows Mix compilation stops in the existing `:majic` dependency
because `arpa/inet.h` is unavailable; WSL is not installed, and the pinned
Midcom SSH probe timed out. No production node was changed.
