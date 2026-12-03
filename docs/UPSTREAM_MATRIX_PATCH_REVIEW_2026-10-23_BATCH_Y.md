# Upstream Matrix Patch Review, 2026-10-23, Batch Y

## Wanderer rolling window, Oct 16-22

The official GitHub API returned 14 commits. Several relevant SHAs already have canonical dispositions in earlier Wanderer receipts; this batch adds only the three new exact-SHA reviews below and does not claim a complete review of all 14.

### New exact-SHA reviews

- `9f7e10912005700770bf9d9abbb9919ef4890154`, `fix(hooks): forward visitor IPs to PocketBase`: SvelteKit resolves the visitor address and supplies it as `X-Forwarded-For` for the app's internal PocketBase calls. The upstream change documents the essential trust boundary: the backend must not be publicly reachable, and any public proxy must overwrite client-supplied forwarding headers. This is specific to Wanderer's SvelteKit/PocketBase topology; Unfathomably has no PocketBase hop, so no code port is indicated. Do not weaken or bypass the existing RemoteIp/Caddy trust configuration.
- `89559a9e4a3e7a6a3c482147fcaf2f63c67e1881`, `fix(web): exclude listed trails in the list editor search itself`: the trail picker excludes already-selected IDs in its search filter and raises the candidate limit. This improves Wanderer's trail-list workflow, but its entity/query contract is not the Mastodon account-list API. Unfathomably's existing list membership add is duplicate-safe; no direct port is selected.
- `3413d91795d13f0e7a3dcf410d65a1708957e4e9`, `fix(web): save signup language and strengthen browser tests`: the registration flow resolves the newly authenticated user's settings explicitly before storing the language preference, avoiding a race with layout invalidation. The focused FE search found no equivalent registration-to-user-settings mutation in the current frontend paths; do not transplant the PocketBase-specific flow without identifying a matching local API contract.

Previously reviewed Wanderer SHAs are not reopened here: attachment-array shape `0f29311ce049079284965f72432aaf3b25ff08b7`, GPX segment preservation `4414f7948c67690b5a60fef7cc71e56c2f3f530d`, plugin lookup bounds `6a5c578ca3441233800cb333c16e0b98f1a81a04`, post-ack diagnostic handling `319a6d4151227d33616dfeec50145661d713c922`, and release head `decc55787ba063216bc5068bc1c525c8c0dfd826` all have prior receipts.

No source, changelog, test, build, or deployment change was made.

Sources:

- <https://github.com/open-wanderer/wanderer/commit/9f7e10912005700770bf9d9abbb9919ef4890154>
- <https://github.com/open-wanderer/wanderer/commit/89559a9e4a3e7a6a3c482147fcaf2f63c67e1881>
- <https://github.com/open-wanderer/wanderer/commit/3413d91795d13f0e7a3dcf410d65a1708957e4e9>
