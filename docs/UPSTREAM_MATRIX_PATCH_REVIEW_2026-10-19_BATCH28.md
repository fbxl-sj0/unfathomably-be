# Upstream Matrix Patch Review: Batch 28

Date: 2026-10-19
Review window: upstream commits observed from 2026-10-12 through 2026-10-19, plus the latest available Flohmarkt commits
Scope: NeoDB, Owncast, Wanderer, and Flohmarkt

## NeoDB

Observed current `main` head: `5a6fd10bd628707299cfefbab74d55f4c6faaadd`.

- `a945c3fa09b6a69e20daceb345d2de36700987b0` changes remote identity refresh during account migration to a signed GET and adds tests for the request signature and preservation of aliases after an unauthorized response.
- `46d9c4251f98cd04ccf616518190903d54bcae9f` ignores malformed timestamp cursors on the podcast episode list instead of passing invalid cursor text into the query.
- The cursor repair is specific to NeoDB's podcast pagination; no corresponding Unfathomably failure was established in this batch.
- The NeoDB signed actor-refresh candidate is closed by the canonical call chain: `UserRefreshWorker` calls `User.fetch_by_ap_id`, which reaches `ActivityPub.make_user_from_ap_id` and `Fetcher.fetch_and_contain_remote_object_from_id`. The bounded remote fetch uses the configured signer, and canonical BE enables `sign_object_fetches` by default. No second signed retry or broader 401/403 retry is justified; terminal authentication and authorization failures remain terminal.

Primary patches: [signed actor refresh](https://github.com/neodb-social/neodb/commit/a945c3fa09b6a69e20daceb345d2de36700987b0), [malformed cursor handling](https://github.com/neodb-social/neodb/commit/46d9c4251f98cd04ccf616518190903d54bcae9f).

## Owncast

Observed current `develop` head: `68fac96cf70cbb45d472de1e242e3fb063c657da`.

- The current head updates `kin-openapi` as a security dependency update. Other commits in the observed week update Go/gRPC dependencies.
- These are dependency-maintenance changes specific to Owncast's Go stack. No application behavior or portable federation fix was identified; no dependency was changed here.

Primary patch: [Owncast kin-openapi security update](https://github.com/owncast/owncast/commit/68fac96cf70cbb45d472de1e242e3fb063c657da).

## Wanderer

Observed current `dev` head: `298d33693548` (2026-10-17).

- `0f29311ce049` keeps single attachments serialized as arrays for older peers and accepts a bare attachment object on import. Local inbound attachment normalization already has tests for both map and list forms, and the custom-object presentation test covers a Wanderer-style GPX attachment. No new code change was justified. The outbound one-element-array wire contract should remain a future explicit interop assertion if a failing peer or missing test is found.
- `319a6d415122` adds a warning when a verified ActivityPub activity fails processing and distinguishes notification-email delivery failures while retaining the successful HTTP acknowledgement. This is a useful logging pattern, but this batch did not establish an analogous missing diagnostic in Unfathomably, so it is recorded for a targeted log-path comparison rather than copied speculatively.
- `6a5c578ca344` bounds plugin synchronization item counts and reference lookups. Unfathomably does not expose the same remote plugin-sync surface, so this implementation is not portable as-is.
- `298d33693548` removes a PocketBase month filter that hid notifications for part of the year. That backend-specific query defect has no matching local defect demonstrated here.
- Wanderer's security history also highlights private-record authorization on ActivityPub item endpoints. That is a worthwhile comparison target for Unfathomably's Worlds routes, but this batch did not complete that endpoint-by-endpoint audit and makes no claim that it did.

Primary patches: [attachment wire normalization](https://github.com/open-wanderer/wanderer/commit/0f29311ce049), [inbox failure diagnostics](https://github.com/open-wanderer/wanderer/commit/319a6d415122), [bounded plugin sync](https://github.com/open-wanderer/wanderer/commit/6a5c578ca344), [year-round notifications](https://github.com/open-wanderer/wanderer/commit/298d33693548). Security reference: [Wanderer security advisories](https://github.com/open-wanderer/wanderer/security).

## Flohmarkt

Observed `master` commit feed had no commits in the 2026-10-12 through 2026-10-19 window. The newest listed commits were from 2026-09-10:

- `87ac2c47de3eb2152b48bad1cb87e8b259c3d446`: fixes tag-cloud availability during item tag updates (`templates/item.html`).
- `66d6025ecfdc92292cfd31e486185fee9087241c`: fixes an undefined variable in `update_item()`.

The repository API exposed the file and commit metadata, but not the patch body through its commit endpoint. The available descriptions indicate application bug fixes, not a new federation behavior. No Unfathomably change was taken from these commits. A deeper patch review is still open if Flohmarkt becomes the next active compatibility target.

## Batch disposition

- Four upstream matrix projects reviewed in this batch.
- Zero production source changes were proven necessary.
- No tests, lint, build, or deployment were run because no source code was modified.
- NeoDB signed actor refresh is covered by the default signed, bounded actor-fetch path; no duplicate retry was added.
- The Wanderer private-record comparison was completed in Batch33. Its scoped review found visibility and owner checks on the inspected ActivityPub object, marketplace, route-preview, and private workspace-state paths; it did not claim every Worlds controller was audited.
- The 52-project aggregate audit count remains unreconciled. Do not infer a completion percentage from batch numbers or prior overlapping counts.
- The existing `erl_crash.dump` and all migration, guardian, and supervisor state were preserved and left untouched.
