# Matrix implementation batch, 2026-10-22

## WordPress ActivityPub remote-follow admission

- Upstream commit: Automattic/wordpress-activitypub@f526c581ee3bbc312dd2188f23cfe43eebcf564c
- Reviewed behavior: the remote-follow endpoint accepts caller-selected targets and can trigger outbound WebFinger or object-fetch work. The upstream patch applies its normal per-caller-IP request limit to this endpoint.
- Local gap: the remote-follow GET path had no equivalent request admission. Existing BE Cachex buckets are node-local, so using them alone would permit the two application nodes to spend independent budgets.
- Implemented in canonical BE: a dedicated remote-follow plug, PostgreSQL atomic fixed-window upsert, HMAC-SHA256 caller keys derived from the shared Endpoint secret, fail-closed behavior for untrusted IP or unavailable storage, compatible RateLimit headers, and cleanup in batches of at most 500 rows every five minutes.
- Default policy: 10 requests per caller IP per minute; configurable under :rate_limit, :remote_follow.
- Changed source/config/test files: config/config.exs, config/description.exs, lib/pleroma/web/twitter_api/controllers/remote_follow_controller.ex, lib/pleroma/web/plugs/remote_follow_rate_limiter.ex, lib/pleroma/web/plugs/rate_limiter/shared_counter.ex, lib/pleroma/workers/cron/shared_rate_limit_cleanup_worker.ex, priv/repo/migrations/20261022170000_create_shared_rate_limit_counters.exs, test/pleroma/web/plugs/remote_follow_rate_limiter_test.exs, and CHANGELOG.md.
- Qualification: not run. The Windows host has no Elixir executable. The isolated CT133 runner has no Elixir/Mix and Debian 13 packages offer Elixir 1.18/OTP 27, while the BE pins Elixir 1.20.1/OTP 29. CT136 also exposes neither mix nor elixir on PATH. No mismatched runtime was installed and no production node was used for tests.
- Deployment: not run. Live cluster discovery reports Proxmox2 offline, with social-b CT130 recorded on that node. The inventory's running label is not direct health evidence.
- Status: implemented in canonical BE, unqualified, not deployed. FE unchanged.

## eMudhra outbound TLS guard

- Canonical BE already contains Pleroma.HTTP.TLSKeyBlocklist, its eight-intermediate-key regression coverage, and Security changelog entries. The active pleroma/ checkout does not contain this guard.
- Mozilla's incident report concerns private-key compromise of eight intermediate certificates; this is not evidence that the root private keys were compromised. eMudhra separately describes distrust involving selected intermediates and one root CA.
- Live deployment status remains unverified and must not be inferred from canonical source presence.

## Matrix progress boundary

- This batch implemented one previously accepted matrix finding; it does not close a behavior lane or certify the full matrix.
- The last recorded current-head refresh was 28 of 52 lanes, leaving 24 due at that checkpoint. Refresh those heads against current upstream state before presenting a current total.
- The 206 Native API/UI open/revalidation count is a view over the same 1,412-row historical SHA window. It and the 52 behavior lanes overlap and must not be added into one backlog total.
## Latest-head continuation - 2026-10-22

- Refreshed the compatibility inventory through host APIs without cloning or
  running Git. The saved coverage CSV contains 53 project rows and expands to
  54 branch refs because Streams tracks both release and dev. After correcting
  Friendica Addons and Pleroma to their Gitea/Forgejo APIs, 52 of 54 branch
  lookups resolve. Excluding the FediGroups behavior-only row leaves 52 of 53
  source-backed refs resolved; microblog.pub's canonical SourceHut ref remains
  unavailable (403). The current inventory counts still conflict with the
  progress document's 52 behavior lanes / 51 source-backed lanes and need
  exact reconciliation.
- Five current heads advanced beyond the saved 2026-10-21 snapshot:
  Discourse 224e31bc757037f482682ee130fd948947947871, Forgejo
  ab174f856a30864668f0d3446e3b61c9f3103f98, Misskey
  fbd637afce6321294c3fcc289adad622c0722780, NeoDB
  3cee2101a0cbef4c9b66920cf39df91519db3c87, and PieFed
  b9c026a9f4683dc3931d6da3fdb0d494deaea9f7.
- Exact current patch dispositions were recorded for Discourse, Flohmarkt,
  Forgejo, Friendica Addons, Misskey, Mobilizon, NeoDB, PieFed, and Pleroma.
  Discourse adds user-gated custom-filter unread topic/reply tracking; the
  required per-user topic-state backend has no direct equivalent here.
  Flohmarkt's always-present tag container has no matching FE DOM hook.
  Forgejo's change isolates synthetic OIDC test URLs; no analogous local test
  server was found. Friendica Addons avoids returning a stored WebDAV password
  to its form; our generic scoped ConfigDB API has no field-level secret
  contract, so no broad redaction change was made. Misskey updates
  sanitize-html, which is absent from our FE/BE manifests; FE uses DOMPurify.
  Mobilizon is release metadata/snapshot-only. PieFed changes its legacy
  Markdown link helper, which has no matching FE helper. Pleroma's head is
  documentation-only for mise/asdf installation guidance.
- Applied the NeoDB orientation-failure lesson to our confined media metadata
  driver. EXIF orientation now determines displayed dimensions even if preview
  generation fails, and only the private scratch thumbnail is auto-oriented;
  uploaded bytes remain unchanged. Added regression cases for all eight
  ImageMagick orientation names and preview failure. Focused driver tests pass
  3/3 under Python 3.14.8.
- Updated the BE Unreleased changelog. No FE change was indicated by this
  patch batch. No live node was changed or deployment performed.
- The current SHA reference-index report has 221 unique entries, 11 with
  repository identity, 210 without, and 29 without a patch-review document.
  These are evidence-index gaps, not counts of unreviewed defects.
- Remaining: obtain the canonical SourceHut v2 head/diff; reconcile the
  coverage CSV against the documented lane denominator; audit exact current
  review receipts instead of inferring from head screens; qualify the image
  change on the supported Linux/ImageMagick runtime before any deployment.

### Iceshrimp JS current-head/security reconciliation (2026-10-22)

- The official repository page currently reports `dev` at `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` (`Release: v2026.5.5`, 2026-10-21), matching the saved 2026-10-21 head snapshot. The earlier search-index result naming `feee759dc4` was stale and is not treated as current-head evidence.
- The official tree page lists `69e727e0cbbb29bb973ebc08cdcf96018e1d0885` as `[backend] Require token with admin permission for admin endpoints` (under `locales`). The commit detail, `.patch`, and API endpoints return the sign-in HTML rather than source, so the exact diff is not reviewed and this item remains open for patch-level review.
- Local comparison found admin-role middleware on the Pleroma Admin API route group and action-specific `admin:*` OAuth scopes on the Pleroma and Mastodon admin controllers. This is evidence of an existing analogous guard, not proof that every admin route is covered; no speculative authorization edit was made.
- Matrix refresh disposition remains 52/54 branch refs resolved (52/53 when excluding behavior-only FediGroups); microblog.pub's canonical SourceHut ref remains unavailable (HTTP 403). Five refs advanced from the saved snapshot: Discourse, Forgejo, Misskey, NeoDB, and PieFed. All five were patch-reviewed; NeoDB orientation handling yielded one implemented backend repair, and the other four had no safe direct port identified.

- Follow-up on Iceshrimp admin-token lead: `Pleroma.Web.OAuth.Scopes.validate_user_scopes/2` rejects administrative scopes unless the account is active staff; the active staff predicate requires an active administrator or moderator. The `/api/v1/pleroma/admin` route group additionally passes through `:require_admin`, which uses `UserIsAdminPlug`. The Mastodon admin controllers declare action-specific admin scopes. No local non-staff token-scope path was established, so no authorization change was justified from the inaccessible upstream diff.

### Additional exact current-head reviews (2026-10-22)

- BookWyrm `45c86b12d3475e1a0a52ccd25d40b1973a41f367` (`main`, 2026-10-21): locale merge and Django `{% blocktrans trimmed %}` on the admin manual-merge title/header. This is template whitespace/localization behavior, with no analogous shared BE/FE defect identified.
- Manyfold `16887d2bc5c0a6eabe43aeaa17cc7a879f54b197` (`main`, 2026-10-21): Ruby `nanoid` lock entry moves 2.0.0 to 2.0.1. BE does not use that Ruby gem; FE's `nanoid` 3.3.20 is a separate JavaScript package. No dependency change is justified.
- Bonfire `83910578d155566bd6f57689cbe4c0bd0b29ae9b` (`main`, 2026-10-21): generated translation-context URL comments only; no runtime change.
- Takahē `d45f22c9c2f5e4feec9f9692c36b8385d51ec981` (`main`, 2024-08-28): Python development-environment adjustments, including Windows-specific memcached packages. No federation behavior or dependency mapping to our Elixir/TypeScript services.
- WordPress ActivityPub `2a33276649075281711ba992a3d1990952fa0555` (`trunk`, 2026-10-21): enables theme link-color support and hover underline for its reaction-count block. Our FE renders post interaction counts as buttons that open interaction lists; the WordPress anchor/CSS workaround is not an appropriate port, and the FE already delegates color to its theme styling.

This brings the exact current-head patch-review count in this pass to 14/54 branch refs. Forty refs remain for patch-level disposition; the Iceshrimp admin-token commit is a separate unresolved exact-diff item because its official commit/API pages require sign-in. The last full matrix ref refresh remains the 2026-10-21 snapshot; the five repositories above were independently refreshed through the official GitHub API for this continuation.

### Current-head refresh correction - 2026-10-22T205820Z

The preceding `14/54` figure is a historical count for the head set reviewed
before this refresh, not a current completion numerator. The new HTTP-based
receipt resolves 52 of 54 branch refs and reports 20 heads changed from the
2026-10-21T2151Z snapshot. Reconcile prior receipts against exact current SHAs
before publishing a current total; unresolved API refs remain explicit rather
than being counted as reviewed.

The refreshed Iceshrimp.JS release head `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`
was also recovered through a bounded public smart-HTTP pack. That release
commit changes only `CHANGELOG.md` and `package.json`; its release notes mention
the backend initialization typo fix, but the release commit itself contains no
source patch to port. The separate admin-token permission commit remains an
unresolved exact-diff review item.
