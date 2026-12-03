# Current-head review: Mastodon and PeerTube

Reviewed 2026-10-20 against official Git refs.

## Mastodon

- Head: `2c540e458d6bb99ecb7729aec82078fc3dd2e175`
- Parent: `ff9c250ca6fa7acdf73330f8824c4f9b35d89582`
- Subject: `Remove GH actions from weekly renovate schedule (#41204)`
- Exact changed path: `.github/renovate.json5`.
- The patch removes GitHub Actions from a weekly Renovate manager group and removes the digest-pinning helper from a major-update group. This is repository-specific automation policy, not runtime behavior. No Unfathomably BE/FE source port is indicated; do not copy the digest-pin removal as a security improvement.

## PeerTube

- Head: `1e499b13d1ef16d1be2b2707b3e09f750764c43f`
- Parent: `5805fac6f9dafed79d40e97491fb4bd1d61aa971`
- Subject: `Update translations`.
- The changed-path list contains 104 client/server locale resources only. The filtered fetch did not provide every translation blob, so this is a file-scope disposition, not a review of each translated string. No federation or runtime code changed; no generic BE/FE port is warranted.

## Scope

These dispositions cover the two observed current heads only. Misskey's observed `8802b29c1336a29c39dfcdd98a1045b9bdef36e6` ref matches the already-recorded head and was not re-reviewed. This batch does not reconcile the matrix-wide freshness or patch-review counters.
