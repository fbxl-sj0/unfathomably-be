# Upstream Matrix Patch Review, 2026-10-19, Batch 14

## Takahē

- The official GitHub API's default-branch history ends at
  `d45f22c9c2f5e4feec9f9692c36b8385d51ec981` (2024-08-28). There are no newer
  upstream commits to screen in this checkout's current matrix window.

## snac2

- Reviewed the October 17 self-quote commit `8ff34e4`. It recognizes a literal
  `RE:` URL in a post and only emits quote fields for the author's own object.
  This storage/content convention is not a safe substitute for Unfathomably's
  structured quote action and authorization checks, so it was not ported.
- Reviewed the October 16 poll-vote fix `f4d4718`. It replaces C `atoi()` on a
  JSON value with snac2's typed numeric accessor. Unfathomably's Mastodon vote
  endpoint runs through `CastAndValidate`, with `choices` defined as an array
  of integers, so the input-type defect does not apply.
- Reviewed the October 16 index seek fix `49c0e10`. Its `fseek()` argument
  order is specific to snac2's file-backed index; Unfathomably uses PostgreSQL
  for these objects and has no matching code path.
- Reviewed the October 11 incomplete-token cleanup `eada63b`. It removes old
  file-backed token records with no user ID. Unfathomably already expires OAuth
  tokens through per-token cleanup and removes abandoned OAuth apps after a
  grace period. A nil user ID is not by itself a safe deletion criterion for
  our token model, so no equivalent sweep was added.

## BookWyrm follow-up dispositions

- PR #4097's IP blocklist change takes the first `X-Forwarded-For` value
  directly. That is unsafe without a trusted-proxy boundary; Unfathomably keeps
  its existing trusted `RemoteIp` handling instead of copying the shortcut.
- PR #4101 exempts BookWyrm search routes from its optional signed-GET
  middleware. That middleware policy does not correspond to Unfathomably's
  ActivityPub authorized-fetch behavior, so no route exemption was added.
- PR #4057 remains the actionable port recorded in Batch 13. Its BE regression
  test is blocked before assertions by the local Windows dependency toolchain;
  see that batch's qualification note.

## Qualification status

- No additional source changes were needed for this batch.
- No tests or deployments were run for this batch.
