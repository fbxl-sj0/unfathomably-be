# Native API/UI patch review: Pixelfed merge #7451

Project: Unfathomably BE
File: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_PIXELFED_MERGE_7451.md`
Purpose: Record the native code review of Pixelfed's large staging merge.
Responsibilities: Pin the upstream patch, compare its runtime changes with native owners, and record the no-port boundary.
This review intentionally does not import Pixelfed or Laravel source into Pleroma.

Review date: 2026-10-23

Upstream commit: [pixelfed/pixelfed@a4b4fb3a583c4de5f603fa03092d580336d208c3](https://github.com/pixelfed/pixelfed/commit/a4b4fb3a583c4de5f603fa03092d580336d208c3)

Downloaded primary diff: 965,141 bytes, SHA-256 `1476c2de7a74e835c9cc047d3841ee7798a05c39c209935eeb85ad7e79265f61`.

The merge changes 305 files: 175 PHP files, 125 Markdown files, four JSON files, and one lockfile. The Markdown, assistant configuration, and locale additions do not create native runtime contracts. The PHP changes are Pixelfed application code, not shared libraries.

## Review result

No direct source port is warranted. The harder-pass areas map to distinct native owners or to features the native service does not implement. The patch's Eloquent, Laravel session, morph-type, storage-driver, and Redis sorted-set assumptions do not transfer to Pleroma's schemas and APIs.

| Upstream area | Native owner and evidence | Disposition |
| --- | --- | --- |
| Password confirmation, sudo lockout, OIDC usernames, disabled-account token revocation | Current-password checks use the `Authenticator` contract. `Pleroma.User` removes OAuth tokens and closes streams before slow account cleanup. The native service has no Pixelfed cookie-based sudo middleware or remote OIDC provisioning flow. | Keep native auth and deletion owners; no compatible code to port. |
| Account and status deletion, edit history, reply counters, quote authorization | Native deletion is handled by ActivityPub side effects and `Pleroma.User`; quote grants for deleted local targets are handled by `QuoteAuthorizationTargetDeleteWorker`. Relevant coverage is in `test/pleroma/web/activity_pub/side_effects/delete_test.exs`, `test/pleroma/quote_authorization_revocation_test.exs`, and `test/pleroma/workers/delete_cleanup_integrity_test.exs`. Laravel `chunkById`, soft-delete paging, and legacy morph aliases are schema-specific. | Preserve native lifecycle and quote-revocation implementation; no direct port. |
| Remote sensitive edits and spam moderation | Native moderation state has its own lock and visibility contract in `test/pleroma/web/admin_api/moderation_response_state_contract_test.exs`. Pixelfed autospam appeals and `ModLog` row layout are not the native moderation data model. | No direct port. |
| Media fetch, previews, blurhash, storage moves | Native media proxy enforces remote-preview policy and can emit browser-compatible JPEG XL previews. Evidence owners include `test/pleroma/web/media_proxy/remote_preview_policy_test.exs` and `test/pleroma/web/media_proxy/jpegxl_preview_test.exs`. Pixelfed cloud migration commands and Laravel disk settings have no matching native storage contract. | Keep the bounded native media-proxy owner; no Pixelfed storage code to port. |
| Instagram import, mixed albums, Stories | No native Instagram import or Story runtime/test owner exists in the current BE tree. These are Pixelfed product features. | No native API/UI surface to port. |
| Timeline cursors, followed hashtags, discovery | Native timelines use ID cursor predicates and have explicit `min_id`/`since_id` coverage in `test/pleroma/web/mastodon_api/controllers/timeline_controller_test.exs`. Hashtag caps and cursor boundaries are covered by `hashtag_follow_boundary_test.exs` and `hashtag_cursor_contract_test.exs`. The Pixelfed Redis score and Laravel paginator changes do not apply to these query owners. | Preserve native cursor contracts; no direct port. |
| Inbox and federation handling | Native signed ActivityPub admission, quote authorization, delete side effects, and moderation updates have dedicated controller, validator, worker, and wire tests. The independently screened NodeInfo cooldown, delivery-host cache, redirect-origin, retry classification, and media-fallback signals remain scoped to their existing owners. | No additional compatible behavior found in this bundle. |
| Admin settings, config cache, directories, custom filters, notifications | These paths depend on Pixelfed's Laravel config cache, Eloquent model layout, autospam, directory, and notification transformers. Native handlers and serializers are separate owners; no shared package or wire contract is introduced by this merge. | No direct port. |

## Qualification

This is a source comparison, not a test receipt. The candidate's relevant native regression suites will be run from the refreshed BE capture that includes the approved shared `group_cursor_scope_test.exs` at SHA-256 `32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d`. No source or live-node change was made for this candidate.

## Disposition update - 2026-10-24

The earlier qualification paragraph described a planned refreshed-capture test. This full source review selected no native implementation. Accordingly, no candidate-specific test receipt or source qualification is claimed for this no-port disposition; the cited tests document existing native owners only.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_PIXELFED_MERGE_7451.md -->
