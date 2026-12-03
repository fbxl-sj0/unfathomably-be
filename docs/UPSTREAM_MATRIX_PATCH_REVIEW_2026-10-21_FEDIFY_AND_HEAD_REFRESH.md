# Matrix current-head refresh: Fedify, Manyfold, BookWyrm, WordPress ActivityPub

Date: 2026-10-21

Commit heads were refreshed from the projects' public GitHub API. This is a
bounded refresh of four matrix projects, not a completion claim for the full
matrix.

## Fedify

- Current head: `756933d07ed00530bfadf73e176563dcdeb4a7ed` (2026-10-17).
- `ae36326a317b3782fcc80497610dadcbecab9ffe` fixes JSON-LD context replayability when a context document supplies another context through its HTTP `Link` header. It resolves references against the requested context URL, matching jsonld.js behavior.
- The merged inbox-authentication work in PR #1299 refuses to queue an activity whose verified JSON-LD interpretation cannot be replayed in a worker. It processes that activity immediately while the verified interpretation is still available. This protects against cross-process cache gaps and context changes between authentication and delivery.
- `2014cb035afcc09e8de7520ee55f8dc04215ebee` adds opt-in WebFinger failure classifications (`not_found`, `invalid`, `network_error`, and `error`) and rejects successful JSON responses whose body is not an object, including literal `null` and arrays.
- Disposition: high-priority backend review candidate. The consistency invariant is applicable to signed ActivityPub processing, but this pass did not trace the canonical Elixir inbox queue and JSON-LD normalization path far enough to make a safe local code change. No backend behavior is claimed fixed.

## Manyfold

- Current head: `16887d2bc5c0a6eabe43aeaa17cc7a879f54b197` (2026-10-21).
- The current merge changes `Gemfile.lock` for the `nanoid` dependency. No federation behavior change was present in the inspected file list.
- Disposition: dependency maintenance; no direct local port identified.

## BookWyrm

- Current head: `45c86b12d3475e1a0a52ccd25d40b1973a41f367` (2026-10-21).
- The current merge updates locale catalogs and one manual-merge template. No ActivityPub or books workflow behavior change was present in the inspected file list.
- Disposition: localization maintenance; no direct local port identified.

## WordPress ActivityPub

- Current head: `2a33276649075281711ba992a3d1990952fa0555` (2026-10-21).
- The reaction-count block now supports the theme link color. This is presentation-only and does not alter federation.
- Disposition: no protocol change to port. It is WordPress-theme-specific styling and does not map to the FE's existing theme-token model.

## Source evidence

- [Fedify linked-context replayability fix](https://github.com/fedify-dev/fedify/commit/ae36326a317b3782fcc80497610dadcbecab9ffe)
- [Fedify WebFinger diagnostics change](https://github.com/fedify-dev/fedify/commit/2014cb035afcc09e8de7520ee55f8dc04215ebee)
- [Manyfold current head](https://github.com/manyfold3d/manyfold/commit/16887d2bc5c0a6eabe43aeaa17cc7a879f54b197)
- [BookWyrm current head](https://github.com/bookwyrm-social/bookwyrm/commit/45c86b12d3475e1a0a52ccd25d40b1973a41f367)
- [WordPress ActivityPub current head](https://github.com/Automattic/wordpress-activitypub/commit/2a33276649075281711ba992a3d1990952fa0555)

No tests, builds, or deployment were run for this review note.
